// SPDX-License-Identifier: GPL-3.0-or-later
#include "steam_runtime.h"
#include <opus_multistream.h>

#include "steam_av1.h"

#ifdef PLEZY_STEAM_WITH_MOONLIGHT
#include "control.h"
#endif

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
using Clock = std::chrono::steady_clock;

uint32_t get32(const uint8_t* bytes) {
  return uint32_t(bytes[0]) | uint32_t(bytes[1]) << 8 | uint32_t(bytes[2]) << 16 | uint32_t(bytes[3]) << 24;
}
void append32(Bytes& bytes, uint32_t value) {
  for (unsigned shift = 0; shift <= 24; shift += 8) bytes.push_back(uint8_t(value >> shift));
}
void append64(Bytes& bytes, uint64_t value) {
  append32(bytes, uint32_t(value));
  append32(bytes, uint32_t(value >> 32));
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
  BrowserSink(bool pcmAudio, bool timed, int codec, int channels)
      : pcmAudio_(pcmAudio), timed_(timed), codec_(codec), channels_(channels) {}
  bool video(int codec, int w, int h, const uint8_t* bytes, std::size_t size) override {
    if (codec != codec_ || w < 1 || w > 1280 || h < 1 || h > 720 || size > 65536 || (size && !bytes))
      return false;
    std::lock_guard lock(videoMutex_);
    if (codec != IHS_StreamVideoCodecAV1) return parser_.configure(codec, bytes, size);
    av1Config_.clear();
    if (size) av1Config_.assign(bytes, bytes + size);
    return true;
  }
  bool frame(const uint8_t* bytes, std::size_t size, uint32_t id, bool key) override {
    if (!bytes || !size || size > maxUnit) return false;
    const auto arrival = timeUs();
    Bytes normalized;
    {
      std::lock_guard lock(videoMutex_);
      if (codec_ == IHS_StreamVideoCodecAV1) {
        normalized = av1TemporalUnit(Bytes(bytes, bytes + size), av1Config_, key);
      } else if (!parser_.annexB(bytes, size, normalized)) {
        return false;
      }
      if (normalized.empty() || normalized.size() > maxUnit) return false;
    }
    std::lock_guard lock(mutex_);
    if (closing_ || queue_.size() >= 16 || queuedBytes_ + normalized.size() > maxUnit * 2) return false;
    Bytes packet;
    packet.reserve((timed_ ? 18 : 10) + normalized.size());
    append32(packet, uint32_t((timed_ ? 14 : 6) + normalized.size()));
    packet.push_back(timed_ ? 'v' : 'V');
    append32(packet, id);
    packet.push_back(uint8_t(key));
    if (timed_) append64(packet, arrival);
    packet.insert(packet.end(), normalized.begin(), normalized.end());
    queuedBytes_ += packet.size();
    queue_.push_back(std::move(packet));
    ready_.notify_one();
    return true;
  }
  bool audio(int channels, int rate) override {
    std::lock_guard lock(opusMutex_);
    if (encoder_) opus_multistream_encoder_destroy(encoder_);
    encoder_ = nullptr;
    pcm_.clear();
    audioReady_ = rate == 48000 && (channels == 2 || channels == channels_);
    inputChannels_ = channels;
    if (pcmAudio_ || !audioReady_) return audioReady_;
    constexpr unsigned char stereo[] = {0, 1};
    // WebRTC multiopus uses the Opus family 1 order FL, FC, FR, RL, RR, LFE.
    constexpr unsigned char surround[] = {0, 4, 1, 2, 3, 5};
    int error = 0;
    encoder_ = opus_multistream_encoder_create(rate, channels_, channels_ == 6 ? 4 : 1,
        channels_ == 6 ? 2 : 1, channels_ == 6 ? surround : stereo, OPUS_APPLICATION_RESTRICTED_LOWDELAY, &error);
    if (!encoder_ || error != OPUS_OK) return false;
    opus_multistream_encoder_ctl(encoder_, OPUS_SET_BITRATE(channels_ == 6 ? 256000 : 96000));
    opus_multistream_encoder_ctl(encoder_, OPUS_SET_COMPLEXITY(3));
    return true;
  }
  void samples(const int16_t* pcm, std::size_t count) override {
    std::lock_guard lock(opusMutex_);
    if (!audioReady_ || (!pcmAudio_ && !encoder_) || !pcm || count > 5760 * size_t(inputChannels_) ||
        count % inputChannels_) return;
    if (pcm_.empty()) pcmTime_ = timeUs();
    if (channels_ == 2) {
      pcm_.insert(pcm_.end(), pcm, pcm + count);
    } else {
      constexpr int familyOne[] = {0, 2, 1, 4, 5, 3};
      for (std::size_t offset = 0; offset < count; offset += inputChannels_)
        for (int channel : familyOne)
          pcm_.push_back(channel < inputChannels_ ? pcm[offset + channel] : 0);
    }
    const auto samples = size_t(960 * channels_);
    while (pcm_.size() >= samples) {
      Bytes packet;
      if (pcmAudio_) {
        append32(packet, (timed_ ? 9 : 1) + uint32_t(samples * 2));
        packet.push_back(timed_ ? 'p' : 'P');
        if (timed_) append64(packet, pcmTime_);
        pcmTime_ += 20000;
        for (size_t i = 0; i < samples; ++i) {
          const auto sample = uint16_t(pcm_[i]);
          packet.push_back(uint8_t(sample));
          packet.push_back(uint8_t(sample >> 8));
        }
      } else {
        std::array<uint8_t, 1200> opus{};
        const auto length = opus_multistream_encode(encoder_, pcm_.data(), 960, opus.data(), opus.size());
        if (length > 0) {
          append32(packet, uint32_t(1 + length));
          packet.push_back('A');
          packet.insert(packet.end(), opus.begin(), opus.begin() + length);
        }
      }
      pcm_.erase(pcm_.begin(), pcm_.begin() + samples);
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
    if (encoder_) opus_multistream_encoder_destroy(encoder_);
  }

 private:
  uint64_t timeUs() const {
    return 1 + uint64_t(std::chrono::duration_cast<std::chrono::microseconds>(Clock::now() - start_).count());
  }
  const Clock::time_point start_ = Clock::now();
  uint64_t pcmTime_ = 0;
  H26xParser parser_;
  Bytes av1Config_;
  std::mutex mutex_, opusMutex_, videoMutex_;
  std::condition_variable ready_;
  bool closing_ = false;
  std::deque<Bytes> queue_;
  std::size_t queuedBytes_ = 0;
  OpusMSEncoder* encoder_ = nullptr;
  const bool pcmAudio_, timed_;
  const int codec_, channels_;
  int inputChannels_ = 0;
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

template <class Receive>
int stream(Runtime& runtime, bool pcmAudio, bool timed, int codec, int channels, Receive receive) {
  const int flags = fcntl(STDOUT_FILENO, F_GETFL, 0);
  if (flags < 0 || fcntl(STDOUT_FILENO, F_SETFL, flags | O_NONBLOCK) < 0)
    throw std::runtime_error("Could not configure the media pipe");
  auto sink = std::make_shared<BrowserSink>(pcmAudio, timed, codec, channels);
  std::atomic<bool> running{true};
  std::thread output([&] { sink->drain(runtime); });
  std::thread controls([&] { input(runtime, running); });
  int result = -1;
  try {
    result = receive(sink);
  } catch (...) {
    runtime.cancel();
  }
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
      std::cout << "stream-pcm\nstream-codecs-v1\nstream-pcm-clock\n";
#ifdef PLEZY_STEAM_WITH_MOONLIGHT
      std::cout << "moonlight-pcm-v1\nmoonlight-stream-v1\n";
#endif
      return 0;
    }
    if (mode == "discover" && argc == 2) {
      Runtime discoveryRuntime;
      discover();
      return 0;
    }
#ifdef PLEZY_STEAM_WITH_MOONLIGHT
    namespace game = plezy::moonlight::direct;
    const bool moonlightStream = mode == "moonlight-pcm" || mode == "moonlight-stream";
    if (mode == "moonlight-pair" || mode == "moonlight-list" || moonlightStream) {
      if (argc != (moonlightStream ? 7 : 5))
        throw std::invalid_argument("moonlight-pair|moonlight-list HOST PORT TRUST_DIRECTORY or "
                                    "moonlight-stream|moonlight-pcm HOST PORT TRUST_DIRECTORY HOST_ID APP_ID");
      const auto port = number(argv[3]);
      if (!port || port > 65535) throw std::invalid_argument("Invalid Moonlight port");
      const game::Computer pc{argv[2], int(port)};
      const std::string directory = argv[4];
      if (mode == "moonlight-pair") {
        if (!isatty(STDIN_FILENO)) throw std::runtime_error("Pair from a local terminal");
        const auto host = game::inspect(pc, directory);
        if (host.paired) throw std::runtime_error("Moonlight host is already paired");
        const auto pin = game::pin();
        std::cerr << "Enter " << pin << " in the Moonlight host pairing screen.\n";
        game::pair(pc, directory, pin, host.id);
      } else if (mode == "moonlight-list") {
        const auto host = game::inspect(pc, directory);
        std::cout << "Host ID " << host.id << '\n';
        for (const auto& app : game::games(pc, directory, host.id)) std::cout << app.id << '\t' << app.title << '\n';
      } else {
        Runtime runtime(std::make_shared<plezy::moonlight::Transport>());
        auto launch = game::launch(pc, directory, argv[5], argv[6], 1280, 720, 30, 12000);
        const bool pcm = mode == "moonlight-pcm";
        return stream(runtime, pcm, pcm, IHS_StreamVideoCodecH264, 2,
                      [&](const auto& sink) { return runtime.runMoonlight(launch, sink); });
      }
      return 0;
    }
#endif
    const bool advanced = mode == "stream-codec";
    const bool timed = mode == "stream-pcm-clock";
    const bool playing = advanced || timed || mode == "stream" || mode == "stream-pcm";
    if ((playing && argc != (advanced ? 9 : 7)) || (mode == "pair" && argc != 6) || (!playing && mode != "pair")) {
      std::cerr << "usage: plezy-steam-worker discover | pair|stream|stream-pcm|stream-pcm-clock "
                   "IPv4 PORT HOST_ID TRUST_FILE [APP_ID] | stream-codec IPv4 PORT HOST_ID TRUST_FILE "
                   "APP_ID CODEC CHANNELS\n";
      return 2;
    }
    const auto port = number(argv[3]);
    if (!port || port > 65535) throw std::invalid_argument("Invalid port");
    const Host host{argv[2], uint16_t(port), number(argv[4])};
    if (!host.id) throw std::invalid_argument("Invalid host ID");
    Runtime runtime;
    if (playing) {
      int codec = IHS_StreamVideoCodecH264, channels = 2;
      bool hdr10 = false;
      if (advanced) {
        const std::string video = argv[7];
        if (video == "hevc" || video == "hevc-hdr10") codec = IHS_StreamVideoCodecHEVC;
        else if (video == "av1") codec = IHS_StreamVideoCodecAV1;
        else if (video != "h264") throw std::invalid_argument("Invalid codec");
        hdr10 = video == "hevc-hdr10";
        const auto count = number(argv[8]);
        if (count != 2 && count != 6) throw std::invalid_argument("Invalid channel count");
        channels = int(count);
      }
      const auto credentials = loadTrust(argv[5], host.id);
      const auto app = number(argv[6]);
      StreamOptions options{1280, 720, 30, 12000};
      options.microphone = false;
      options.audioChannels = channels;
      options.hevcHdr10 = hdr10;
      options.av1 = codec == IHS_StreamVideoCodecAV1;
      return stream(runtime, timed || mode == "stream-pcm", timed, codec, channels, [&](const auto& sink) {
        return runtime.run(host, credentials, app, codec == IHS_StreamVideoCodecHEVC, false, sink, options);
      });
    }
    pair(runtime, host, argv[5]);
    return 0;
  } catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
  }
}
