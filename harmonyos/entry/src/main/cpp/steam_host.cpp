// SPDX-License-Identifier: GPL-3.0-or-later
#include "steam_host.h"

#include <algorithm>
#include <arpa/inet.h>
#include <cerrno>
#include <charconv>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <netdb.h>
#include <random>
#include <stdexcept>
#include <sys/stat.h>
#include <unistd.h>

namespace pleazy::harmony::steam {
namespace {
struct File {
  int fd;
  ~File() { if (fd >= 0) close(fd); }
};

struct Record {
  // Version, host ID, receiver ID, Steam user ID, 32-byte shared key.
  std::array<uint8_t, 57> data{};
  ~Record() {
    volatile uint8_t* bytes = data.data();
    for (size_t index = 0; index < data.size(); ++index) bytes[index] = 0;
  }
  void put(size_t offset, uint64_t number) {
    for (size_t index = 0; index < 8; ++index) data[offset + index] = uint8_t(number >> (index * 8));
  }
  uint64_t get(size_t offset) const {
    uint64_t number = 0;
    for (size_t index = 0; index < 8; ++index) number |= uint64_t(data[offset + index]) << (index * 8);
    return number;
  }
  void transfer(int fd, bool save) {
    for (size_t offset = 0; offset < data.size();) {
      const auto count = save ? write(fd, data.data() + offset, data.size() - offset)
                              : read(fd, data.data() + offset, data.size() - offset);
      if (count < 0 && errno == EINTR) continue;
      if (count <= 0) throw std::runtime_error("Steam pairing storage is unavailable");
      offset += count;
    }
  }
};

std::string path(const std::string& dir, uint64_t host) {
  if (dir.empty() || dir.front() != '/' || !host) throw std::invalid_argument("Invalid Steam pairing location");
  return dir + "/steam-" + std::to_string(host) + ".trust";
}

uint64_t deviceId() {
  std::random_device random;
  uint64_t id = 0;
  do { id = (uint64_t(random()) << 32) | random(); } while (!id);
  return id;
}
struct Discovery {
  IHS_IPAddress address{};
  uint16_t port = 0;
  std::mutex mutex;
  std::condition_variable signal;
  uint64_t id = 0;
};
}

uint64_t identifier(const std::string& text) {
  uint64_t number = 0;
  const auto end = text.data() + text.size();
  const auto parsed = std::from_chars(text.data(), end, number);
  if (parsed.ec != std::errc{} || parsed.ptr != end) throw std::invalid_argument("Invalid Steam identifier");
  return number;
}

Host target(const gs::Computer& computer, uint64_t id) {
  if (computer.address.empty() || computer.port < 1 || computer.port > 65535)
    throw std::invalid_argument("Invalid Steam computer");
  addrinfo hints{};
  hints.ai_family = AF_INET;
  hints.ai_socktype = SOCK_DGRAM;
  addrinfo* found = nullptr;
  if (getaddrinfo(computer.address.c_str(), nullptr, &hints, &found) != 0 || !found)
    throw std::runtime_error("Steam computer address could not be resolved");
  std::unique_ptr<addrinfo, decltype(&freeaddrinfo)> addresses(found, freeaddrinfo);
  const auto& ipv4 = reinterpret_cast<const sockaddr_in*>(found->ai_addr)->sin_addr;
  char ip[INET_ADDRSTRLEN];
  const auto numeric = ntohl(ipv4.s_addr);
  if (!numeric || numeric >= 0xe0000000 || !inet_ntop(AF_INET, &ipv4, ip, sizeof(ip)))
    throw std::runtime_error("Enter a unicast Steam computer address");
  return {ip, static_cast<uint16_t>(computer.port), id};
}

gs::Host inspect(const gs::Computer& computer, const std::string& dir, const std::string& manualId) {
  const auto host = target(computer, manualId.empty() ? 0 : identifier(manualId));
  auto id = host.id;
  auto name = computer.address;
  if (!id) {
    Runtime initialize;
    const std::array<uint8_t, 32> secret{};
    const IHS_ClientConfig config{deviceId(), secret.data(), "Pleazyng"};
    auto* client = IHS_ClientCreate(&config);
    if (!client) throw std::runtime_error("Steam discovery is unavailable");
    Discovery discovery;
    IHS_IPAddressFromString(&discovery.address, host.address.c_str());
    discovery.port = host.port;
    const IHS_ClientDiscoveryCallbacks callbacks{[](IHS_Client*, const IHS_HostInfo* found, void* data) {
      auto& lookup = *static_cast<Discovery*>(data);
      if (!found->clientId || found->address.port != lookup.port ||
          IHS_IPAddressCompare(&found->address.ip, &lookup.address)) return;
      std::lock_guard lock(lookup.mutex);
      if (!lookup.id) {
        lookup.id = found->clientId;
        lookup.signal.notify_one();
      }
    }};
    IHS_ClientSetDiscoveryCallbacks(client, &callbacks, &discovery);
    if (IHS_ClientStartDiscovery(client, 500)) {
      std::unique_lock lock(discovery.mutex);
      discovery.signal.wait_for(lock, std::chrono::seconds(4), [&] { return discovery.id != 0; });
      lock.unlock();
      IHS_ClientStopDiscovery(client);
    }
    IHS_ClientStop(client);
    IHS_ClientThreadedJoin(client);
    IHS_ClientDestroy(client);
    id = discovery.id;
    if (!id) throw std::runtime_error("Steam computer was not found. Enable Remote Play or enter its host ID.");
  }
  bool trusted = false;
  try { (void)readTrust(dir, id); trusted = true; } catch (const std::runtime_error&) {}
  return {std::to_string(id), std::move(name), trusted};
}

Credentials readTrust(const std::string& dir, uint64_t id) {
  File file{open(path(dir, id).c_str(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)};
  Record record;
  struct stat info{};
  if (file.fd < 0 || fstat(file.fd, &info) || !S_ISREG(info.st_mode) || info.st_uid != geteuid() ||
      (info.st_mode & 077) || info.st_size != static_cast<off_t>(record.data.size()))
    throw std::runtime_error("Pair this Steam computer first");
  record.transfer(file.fd, false);
  Credentials result;
  result.device = record.get(9);
  result.user = record.get(17);
  if (record.data.front() != 1 || record.get(1) != id || !result.device || !result.user)
    throw std::runtime_error("Steam pairing record is invalid");
  std::copy_n(record.data.begin() + 25, result.key.size(), result.key.begin());
  return result;
}

void pair(Runtime& runtime, const gs::Computer& computer, const std::string& dir, const std::string& id,
          const std::string& pin) {
  const auto host = target(computer, identifier(id));
  const auto destination = path(dir, host.id);
  Credentials trust;
  trust.device = deviceId();
  std::random_device random;
  for (auto& byte : trust.key) byte = static_cast<uint8_t>(random());
  if (runtime.pair(host, trust, pin) != 0 || !trust.user) throw std::runtime_error("Steam pairing failed");
  Record record;
  record.data[0] = 1;
  record.put(1, host.id);
  record.put(9, trust.device);
  record.put(17, trust.user);
  std::copy(trust.key.begin(), trust.key.end(), record.data.begin() + 25);
  auto temporary = destination + ".XXXXXX";
  File file{mkstemp(temporary.data())};
  if (file.fd < 0) throw std::runtime_error("Steam pairing storage is unavailable");
  try {
    if (fcntl(file.fd, F_SETFD, FD_CLOEXEC) == -1) throw std::runtime_error("Steam pairing storage is unavailable");
    record.transfer(file.fd, true);
    if (fsync(file.fd) != 0 || rename(temporary.c_str(), destination.c_str()) != 0)
      throw std::runtime_error("Steam pairing could not be saved");
  } catch (...) {
    unlink(temporary.c_str());
    throw;
  }
}

void forget(const std::string& dir, uint64_t id) {
  if (unlink(path(dir, id).c_str()) != 0 && errno != ENOENT)
    throw std::runtime_error("Steam pairing could not be removed");
}
}
