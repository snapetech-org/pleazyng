// SPDX-License-Identifier: GPL-3.0-or-later
#include "steam_runtime.h"
#include <opus.h>

#include <cerrno>
#include <charconv>
#include <csignal>
#include <cstdlib>
#include <set>
#include <deque>
#include <sstream>
#include <iostream>
#include <poll.h>
#include <random>
#include <sys/stat.h>
#include <fcntl.h>
#include <thread>
#include <unistd.h>

namespace {
using namespace plezy::steam;
using Bytes = std::vector<uint8_t>;
constexpr std::size_t maxUnit = 8 * 1024 * 1024;

uint32_t get32(const uint8_t* bytes) {
  return uint32_t(bytes[0]) | uint32_t(bytes[1]) << 8 | uint32_t(bytes[2]) << 16 | uint32_t(bytes[3]) << 24;
}
void append32(Bytes& bytes, uint32_t value) {
  for (unsigned shift = 0; shift <= 24; shift += 8) bytes.push_back(uint8_t(value >> shift));
}
bool writeAll(int fd, const uint8_t* bytes, std::size_t size) {
  while (size != 0) {
    const auto wrote = write(fd, bytes, size);
    if (wrote < 0 && errno == EINTR) continue;
    if (wrote < 0 && errno == EAGAIN) {
      pollfd pending{fd, POLLOUT, 0};
      if (poll(&pending, 1, 1000) > 0 && (pending.revents & POLLOUT)) continue;
    }
    if (wrote <= 0) return false;
    bytes += wrote;
    size -= std::size_t(wrote);
  }
  return true;
}
uint64_t number(std::string_view input) {
  uint64_t value;
  const auto end = input.data() + input.size();
  const auto result = std::from_chars(input.data(), end, value);
  if (result.ec != std::errc{} || result.ptr != end) throw std::invalid_argument("Invalid numeric argument");
  return value;
}
std::string hex(const uint8_t* bytes, std::size_t size) {
  std::string out;
  out.reserve(size * 2);
  for (std::size_t i = 0; i < size; ++i) {
    constexpr char alphabet[] = "0123456789abcdef";
    out.push_back(alphabet[bytes[i] >> 4]);
    out.push_back(alphabet[bytes[i] & 15]);
  }
  return out;
}

Credentials loadTrust(const char* file, uint64_t hostId) {
  struct stat info{};
  int fd = open(file, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
  if (fd < 0 || fstat(fd, &info) != 0 || !S_ISREG(info.st_mode) || (info.st_mode & 077) ||
      info.st_uid != geteuid() || info.st_size <= 0 || info.st_size > 128) {
    if (fd >= 0) close(fd);
    throw std::runtime_error("Expected a private pairing record owned by the gateway user");
  }
  char buffer[129]{};
  const auto length = read(fd, buffer, sizeof(buffer) - 1);
  close(fd);
  if (length != info.st_size) throw std::runtime_error("Could not read the pairing record");
  std::istringstream record(std::string(buffer, std::size_t(length)));
  Credentials credentials;
  uint64_t savedHost = 0;
  std::string key, extra;
  if (!(record >> savedHost >> credentials.device >> credentials.user >> key) || record >> extra ||
      savedHost != hostId || !credentials.device || !credentials.user || key.size() != credentials.key.size() * 2)
    throw std::runtime_error("Invalid pairing record for this host");
  for (std::size_t i = 0; i < credentials.key.size(); ++i) {
    unsigned value = 0;
    const auto* begin = key.data() + i * 2;
    const auto parsed = std::from_chars(begin, begin + 2, value, 16);
    if (parsed.ec != std::errc{} || parsed.ptr != begin + 2) throw std::runtime_error("Invalid pairing key");
    credentials.key[i] = uint8_t(value);
  }
  return credentials;
}
void discover() {
  std::random_device random;
  const uint64_t device = (uint64_t(random()) << 32) | random();
  const std::array<uint8_t, 32> key{};
  IHS_ClientConfig config{device, key.data(), "Pleazyng"};
  IHS_Client* client = IHS_ClientCreate(&config);
  if (!client) throw std::runtime_error("Could not open Steam LAN discovery");
  std::set<uint64_t> found;
  const IHS_ClientDiscoveryCallbacks callbacks{[](IHS_Client*, const IHS_HostInfo* host, void* state) {
    if (!host->clientId) return;
    auto& listed = *static_cast<std::set<uint64_t>*>(state);
    if (!listed.insert(host->clientId).second) return;
    if (char* address = IHS_IPAddressToString(&host->address.ip)) {
      std::cout << address << ' ' << host->address.port << ' ' << host->clientId << '\n';
      std::free(address);
    }
  }};
  IHS_ClientSetDiscoveryCallbacks(client, &callbacks, &found);
  const bool started = IHS_ClientStartDiscovery(client, 1000);
  if (started) {
    std::this_thread::sleep_for(std::chrono::seconds(5));
    IHS_ClientStopDiscovery(client);
  }
  IHS_ClientStop(client);
  IHS_ClientThreadedJoin(client);
  IHS_ClientDestroy(client);
  if (!started) throw std::runtime_error("Could not start Steam LAN discovery");
}
void pair(Runtime& runtime, const Host& host, const char* file) {
  if (!isatty(STDIN_FILENO)) throw std::runtime_error("Pair from a local terminal");
  std::random_device random;
  Credentials credentials;
  credentials.device = (uint64_t(random()) << 32) | random();
  const std::string pin = std::to_string(1000 + random() % 9000);
  std::cerr << "Enter " << pin << " in Steam Remote Play → Pair Steam Link.\n";
  if (runtime.pair(host, credentials, pin) != 0) throw std::runtime_error("Steam pairing failed");
  const std::string record = std::to_string(host.id) + " " + std::to_string(credentials.device) + " " +
      std::to_string(credentials.user) + " " + hex(credentials.key.data(), credentials.key.size()) + "\n";
  const int fd = open(file, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0600);
  if (fd < 0) throw std::runtime_error("Cannot create pairing record. Choose a new private path");
  const bool written = writeAll(fd, reinterpret_cast<const uint8_t*>(record.data()), record.size()) && fsync(fd) == 0;
  close(fd);
  if (!written) throw std::runtime_error("Could not finish writing the new pairing record");
  std::cerr << "Paired.\n";
}

class BrowserSink final : public Sink {
 public:
  explicit BrowserSink(bool pcmAudio) : pcmAudio_(pcmAudio) {}
  bool video(int codec, int w, int h, const uint8_t* bytes, std::size_t size) override {
    if (codec != 4 || w < 1 || w > 1280 || h < 1 || h > 720 || size > 65536) return false;
    std::lock_guard lock(videoMutex_);
    return parser_.configure(codec, bytes, size);
  }
  bool frame(const uint8_t* bytes, std::size_t size, uint32_t id, bool key) override {
    if (size > maxUnit) return false;
    Bytes normalized;
    {
      std::lock_guard lock(videoMutex_);
      if (!parser_.annexB(bytes, size, normalized) || normalized.empty() || normalized.size() > maxUnit)
        return false;
    }
    std::lock_guard lock(mutex_);
    if (closing_ || queue_.size() >= 16 || queuedBytes_ + normalized.size() > maxUnit * 2) return false;
    Bytes packet;
    packet.reserve(10 + normalized.size());
    append32(packet, uint32_t(6 + normalized.size()));
    packet.push_back('V');
    append32(packet, id);
    packet.push_back(uint8_t(key));
    packet.insert(packet.end(), normalized.begin(), normalized.end());
    queuedBytes_ += packet.size();
    queue_.push_back(std::move(packet));
    ready_.notify_one();
    return true;
  }
  bool audio(int channels, int rate) override {
    std::lock_guard lock(opusMutex_);
    if (encoder_) opus_encoder_destroy(encoder_);
    encoder_ = nullptr;
    pcm_.clear();
    audioReady_ = channels == 2 && rate == 48000;
    if (pcmAudio_ || !audioReady_) return audioReady_;
    int error = 0;
    encoder_ = opus_encoder_create(rate, channels, OPUS_APPLICATION_RESTRICTED_LOWDELAY, &error);
    if (!encoder_ || error != OPUS_OK) return false;
    opus_encoder_ctl(encoder_, OPUS_SET_BITRATE(96000));
    opus_encoder_ctl(encoder_, OPUS_SET_COMPLEXITY(3));
    return true;
  }
  void samples(const int16_t* pcm, std::size_t count) override {
    std::lock_guard lock(opusMutex_);
    if (!audioReady_ || (!pcmAudio_ && !encoder_) || !pcm || count > 5760 * 2 || count % 2) return;
    pcm_.insert(pcm_.end(), pcm, pcm + count);
    while (pcm_.size() >= 1920) {
      Bytes packet;
      if (pcmAudio_) {
        append32(packet, 1 + 1920 * 2);
        packet.push_back('P');
        for (size_t i = 0; i < 1920; ++i) {
          const auto sample = uint16_t(pcm_[i]);
          packet.push_back(uint8_t(sample));
          packet.push_back(uint8_t(sample >> 8));
        }
      } else {
        std::array<uint8_t, 2048> opus{};
        const auto length = opus_encode(encoder_, pcm_.data(), 960, opus.data(), opus.size());
        if (length > 0) {
          append32(packet, uint32_t(1 + length));
          packet.push_back('A');
          packet.insert(packet.end(), opus.begin(), opus.begin() + length);
        }
      }
      pcm_.erase(pcm_.begin(), pcm_.begin() + 1920);
      if (packet.empty()) continue;
      std::lock_guard queueLock(mutex_);
      if (closing_ || queue_.size() >= 16 || queuedBytes_ + packet.size() > maxUnit * 2) continue;
      queuedBytes_ += packet.size();
      queue_.push_back(std::move(packet));
      ready_.notify_one();
    }
  }
  void drain(Runtime& runtime) {
    for (;;) {
      Bytes packet;
      {
        std::unique_lock lock(mutex_);
        ready_.wait(lock, [&] { return closing_ || !queue_.empty(); });
        if (closing_) return;
        packet = std::move(queue_.front());
        queue_.pop_front();
        queuedBytes_ -= packet.size();
      }
      if (!writeAll(STDOUT_FILENO, packet.data(), packet.size())) {
        runtime.cancel();
        return;
      }
    }
  }
  void stop() {
    std::lock_guard lock(mutex_);
    closing_ = true;
    ready_.notify_all();
  }
  ~BrowserSink() override {
    if (encoder_) opus_encoder_destroy(encoder_);
  }

 private:
  H26xParser parser_;
  std::mutex mutex_, opusMutex_, videoMutex_;
  std::condition_variable ready_;
  bool closing_ = false;
  std::deque<Bytes> queue_;
  std::size_t queuedBytes_ = 0;
  OpusEncoder* encoder_ = nullptr;
  const bool pcmAudio_;
  bool audioReady_ = false;
  std::vector<int16_t> pcm_;
};

void input(Runtime& runtime, const std::atomic<bool>& running) {
  // Control records are fixed size and small enough to write atomically to a pipe.
  std::array<uint8_t, 17> record{};
  std::size_t offset = 0;
  while (running) {
    pollfd fd{STDIN_FILENO, POLLIN, 0};
    const auto available = poll(&fd, 1, 100);
    if (available < 0 && errno == EINTR) continue;
    if (available < 0) break;
    if (!available) continue;
    const auto count = read(STDIN_FILENO, record.data() + offset, record.size() - offset);
    if (count < 0 && errno == EINTR) continue;
    if (count <= 0) break;
    offset += std::size_t(count);
    if (offset != record.size()) continue;
    offset = 0;
    switch (record[0]) {
      case 'V': runtime.frameComplete(get32(record.data() + 1), record[5] == 1); break;
      case 'P': {
        std::array<int16_t, 6> axes{};
        for (int i = 0; i < 6; ++i) axes[i] = int16_t(uint16_t(record[5 + 2*i]) | uint16_t(record[6 + 2*i]) << 8);
        runtime.pad(axes, get32(record.data() + 1) & 0x7fff);
        break;
      }
      case 'K': {
        const auto usage = get32(record.data() + 1);
        if (usage >= 4 && usage <= 231) runtime.key(usage, record[5] == 1);
        break;
      }
      default: runtime.cancel(); return;
    }
  }
  if (running) {
    runtime.pad({}, 0);
    runtime.cancel();
  }
}

int stream(Runtime& runtime, const Host& host, const char* file, uint64_t app, bool pcmAudio) {
  const auto credentials = loadTrust(file, host.id);
  const int flags = fcntl(STDOUT_FILENO, F_GETFL, 0);
  if (flags < 0 || fcntl(STDOUT_FILENO, F_SETFL, flags | O_NONBLOCK) < 0)
    throw std::runtime_error("Could not configure the media pipe");
  auto sink = std::make_shared<BrowserSink>(pcmAudio);
  std::atomic<bool> running{true};
  std::thread output([&] { sink->drain(runtime); });
  std::thread controls([&] { input(runtime, running); });
  StreamOptions options{1280, 720, 30, 12000};
  options.microphone = false;
  const auto result = runtime.run(host, credentials, app, false, false, sink, options);
  running = false;
  sink->stop();
  controls.join();
  output.join();
  return result == 0 || result == -2 ? 0 : 1;
}
}  // namespace

int main(int argc, const char** argv) {
  std::signal(SIGPIPE, SIG_IGN);
  try {
    const std::string mode = argc >= 2 ? argv[1] : "";
    if (mode == "capabilities" && argc == 2) {
      std::cout << "stream-pcm\n";
      return 0;
    }
    if (mode == "discover" && argc == 2) {
      Runtime discoveryRuntime;
      discover();
      return 0;
    }
    const bool playing = mode == "stream" || mode == "stream-pcm";
    if ((playing && argc != 7) || (mode == "pair" && argc != 6) || (!playing && mode != "pair")) {
      std::cerr << "usage: plezy-steam-worker discover | pair|stream|stream-pcm IPv4 PORT HOST_ID TRUST_FILE [APP_ID]\n";
      return 2;
    }
    const auto port = number(argv[3]);
    if (!port || port > 65535) throw std::invalid_argument("Invalid port");
    const Host host{argv[2], uint16_t(port), number(argv[4])};
    if (!host.id) throw std::invalid_argument("Invalid host ID");
    Runtime runtime;
    if (playing) return stream(runtime, host, argv[5], number(argv[6]), mode == "stream-pcm");
    pair(runtime, host, argv[5]);
    return 0;
  } catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
  }
}
