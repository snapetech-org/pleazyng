// SPDX-License-Identifier: GPL-3.0-or-later
#include "tizen_stream.h"
#include "tizen_hevc_hdr.h"
#include "matroska.h"
#include "steam_alsa_microphone.h"
#include "steam_h26x.h"
#include "steam_av1_config.h"
#include "steam_input.h"
#include "steam_metrics_wire.h"
#include "steam_tv_pyrowave.h"
#include "steam_vulkan_sink.h"
#include "transport.h"

#include <algorithm>
#include <cstring>
#include <deque>
#include <random>
#include <thread>

namespace {
using namespace plezy;
using Clock = std::chrono::steady_clock;
using moonlight::matroska::Bytes;

class Stream final : public steam::Sink {
 public:
  explicit Stream(int channels) : outputChannels_(channels) {}
  bool video(int codec, int width, int height, const uint8_t* extra, size_t length) override {
    std::lock_guard lock(mutex_);
    if (width <= 0 || height <= 0 || width > 3840 || height > 2160 ||
        (initialized_ && codec != codec_)) return false;
    codec_ = codec;
    width_ = width;
    height_ = height;
    needsKey_ = true;
    return codec == IHS_StreamVideoCodecAV1
        ? steam::readAv1Config(extra, length, width, height, true, av1Config_) != steam::Av1ConfigResult::invalid
        : parser_.configure(codec, extra, length);
  }

  bool frame(const uint8_t* data, size_t length, uint32_t id, bool key) override {
    std::lock_guard lock(mutex_);
    if (closed_ || !data || !length || length > kMaxBytes) return false;
    Bytes payload;
    bool changed = false;
    if (codec_ == IHS_StreamVideoCodecAV1) {
      const auto status = steam::readAv1Config(data, length, width_, height_, false, av1Config_);
      if (status == steam::Av1ConfigResult::invalid || av1Config_.empty()) return false;
      payload.assign(data, data + length);
    } else if (!parser_.accessUnit(data, length, payload, changed) || !parser_.ready() || payload.empty()) {
      return false;
    }
    if (!initialized_) {
      if (!key) return false;
      const auto& params = parser_.parameters();
      const bool hevc = codec_ == IHS_StreamVideoCodecHEVC;
      const auto config = codec_ == IHS_StreamVideoCodecAV1 ? av1Config_ : hevc ? moonlight::matroska::hevcConfiguration(params) :
          moonlight::matroska::avcConfiguration(params[0], params[1]);
      if (config.empty()) return false;
      append(moonlight::matroska::header(width_, height_, config, hevc, outputChannels_, false, codec_ == IHS_StreamVideoCodecAV1));
      initialized_ = true;
      start_ = Clock::now();
    }
    if (queued_ + payload.size() > kMaxBytes || frames_.size() >= 64 || (needsKey_ && !key)) {
      needsKey_ = true;
      return false;
    }
    if (codec_ != IHS_StreamVideoCodecAV1 && (changed || needsKey_) && key) {
      Bytes config;
      const auto& params = parser_.parameters();
      for (unsigned index = 0; index < params.size() && !params[index].empty(); ++index) {
        const auto n = uint32_t(params[index].size());
        moonlight::matroska::append(config, {uint8_t(n >> 24), uint8_t(n >> 16), uint8_t(n >> 8), uint8_t(n)});
        moonlight::matroska::append(config, params[index]);
      }
      moonlight::matroska::append(config, payload);
      payload = std::move(config);
    }
    needsKey_ = false;
    const auto timestamp = std::max<int64_t>(ms(), lastTimestamp_ + 1);
    lastTimestamp_ = timestamp;
    append(moonlight::matroska::packet(timestamp, 1, key, payload));
    frames_.emplace_back(timestamp, id);
    return true;
  }

  bool rawPicture(Bytes pixels, int width, int height, uint32_t id) {
    std::lock_guard lock(mutex_);
    if (closed_ || (initialized_ && (width != width_ || height != height_)) ||
        pixels.size() != size_t(width) * height * 4 ||
        queued_ + pixels.size() > kMaxBytes || frames_.size() >= 64) return false;
    if (!initialized_) {
      width_ = width;
      height_ = height;
      append(moonlight::matroska::header(width, height, moonlight::matroska::bgraConfiguration(width, height),
                                        false, outputChannels_, true));
      initialized_ = true;
      start_ = Clock::now();
    }
    const auto timestamp = std::max<int64_t>(ms(), lastTimestamp_ + 1);
    lastTimestamp_ = timestamp;
    append(moonlight::matroska::packet(timestamp, 1, true, pixels));
    frames_.emplace_back(timestamp, id);
    return true;
  }

  bool startPlaneAudio() {
    std::lock_guard lock(mutex_);
    if (initialized_ || closed_) return false;
    append(moonlight::matroska::header(0, 0, {}, false, outputChannels_));
    start_ = Clock::now();
    initialized_ = true;
    return true;
  }

  bool audio(int channels, int rate) override {
    if (rate != 48000 || (channels != 2 && channels != 4 && channels != 6 && channels != 8) || channels > outputChannels_)
      return false;
    std::lock_guard lock(mutex_);
    inputChannels_ = channels;
    return true;
  }

  void samples(const int16_t* pcm, size_t count) override {
    std::lock_guard lock(mutex_);
    if (!pcm || closed_ || !initialized_ || !inputChannels_ || count % inputChannels_ ||
        count > 5760 * size_t(inputChannels_) || queued_ > kMaxBytes / 2) return;
    Bytes data;
    data.reserve(count / inputChannels_ * outputChannels_ * 2);
    for (size_t i = 0; i < count; i += inputChannels_) {
      for (int channel = 0; channel < outputChannels_; ++channel) {
        int index = channel;
        if (inputChannels_ == 4 && outputChannels_ >= 6 && channel >= 2) index = channel < 4 ? 4 : channel - 2;
        const auto sample = index < inputChannels_ ? uint16_t(pcm[i + index]) : 0;
        data.push_back(uint8_t(sample));
        data.push_back(uint8_t(sample >> 8));
      }
    }
    append(moonlight::matroska::packet(ms(), 2, true, data));
  }

  void close() {
    std::lock_guard lock(mutex_);
    closed_ = true;
    ready_.notify_all();
  }

  int64_t read(char* buffer, uint64_t length) {
    if (!length) return 0;
    std::unique_lock lock(mutex_);
    ready_.wait(lock, [&] { return closed_ || !queue_.empty(); });
    if (closed_ || queue_.empty()) return 0;
    const auto& first = queue_.front();
    const auto count = size_t(std::min<uint64_t>(length, first.size() - offset_));
    std::memcpy(buffer, first.data() + offset_, count);
    queued_ -= count;
    offset_ += count;
    if (offset_ == first.size()) {
      queue_.pop_front();
      offset_ = 0;
    }
    return int64_t(count);
  }

  size_t presented(int64_t timestamp, std::array<uint32_t, 64>& ids) {
    std::lock_guard lock(mutex_);
    size_t count = 0;
    while (!frames_.empty() && frames_.front().first <= timestamp) {
      ids[count++] = frames_.front().second;
      frames_.pop_front();
    }
    return count;
  }

 private:
  uint64_t ms() const { return std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - start_).count(); }
  void append(Bytes bytes) {
    queued_ += bytes.size();
    queue_.push_back(std::move(bytes));
    ready_.notify_one();
  }
  static constexpr size_t kMaxBytes = 16 * 1024 * 1024;
  std::mutex mutex_;
  std::condition_variable ready_;
  steam::H26xParser parser_;
  int codec_ = 0;
  Bytes av1Config_;
  std::deque<Bytes> queue_;
  std::deque<std::pair<int64_t, uint32_t>> frames_;
  size_t queued_ = 0, offset_ = 0;
  Clock::time_point start_;
  int64_t lastTimestamp_ = -1;
  int width_ = 0, height_ = 0;
  const int outputChannels_;
  int inputChannels_ = 0;
  bool initialized_ = false, closed_ = false, needsKey_ = false;
};
}

struct pz_game_stream {
  pz_game_stream(bool moonlight, int controllers, bool only = false, int channels = 2)
      : runtime(moonlight ? std::make_shared<plezy::moonlight::Transport>() : nullptr),
        input(controllers), inputOnly(only), stream(std::make_shared<Stream>(channels)) {}
  steam::Runtime runtime;
  steam::AlsaMicrophone microphone{runtime};
  steam::BasicInputState<steam::Runtime> input;
  bool inputOnly;
  std::shared_ptr<Stream> stream;
  std::atomic<int> state = 0;
  std::atomic<int> result{-1};
  std::atomic<bool> nativePlane{false}, hdrPresented{false};
  std::atomic<uint64_t> planeSize{0};
  std::thread thread;

  ~pz_game_stream() {
    pz_game_stream_cancel(this);
    if (thread.joinable()) thread.join();
  }
};

struct pz_steam_pair {
  steam::Runtime runtime;
  steam::Credentials trust;
  std::atomic<int> state{0};
  std::thread thread;
  ~pz_steam_pair() {
    runtime.cancel();
    if (thread.joinable()) thread.join();
  }
};

namespace {
steam::Host steamHost(const pz_steam_host& raw) {
  if (!raw.address || !raw.id || !raw.port) throw std::invalid_argument("Steam host");
  steam::Host host{raw.address, raw.port, raw.id};
  std::copy_n(raw.relay, host.relayPorts.size(), host.relayPorts.begin());
  if (host.address.empty() || host.address.size() > 64 || !host.validRelay()) throw std::invalid_argument("Steam host");
  return host;
}

template <typename Run>
pz_game_stream* start(std::unique_ptr<pz_game_stream> stream, Run run) {
  auto* session = stream.get();
  session->thread = std::thread([session, run = std::move(run)]() mutable {
    int status = -1;
    try { status = run(*session); } catch (...) {}
    session->stream->close();
    session->result = status;
    session->state = status == -2 || status == 0 ? 2 : -1;
  });
  return stream.release();
}
}

extern "C" {
int pz_game_stream_version() { return 7; }
int pz_game_stream_hdr_available(int width, int height, void* display, void* surface) {
  if (width < 640 || width > 3840 || height < 360 || height > 2160 || !display || !surface) return 0;
  try {
    auto plane = std::make_shared<steam::VulkanSink>(std::make_shared<Stream>(2),
        steam::GpuWindow{steam::GpuWindow::Kind::wayland, display, surface}, true,
        [](const steam::PyrowaveFrameInfo&) { return steam::VulkanSink::Target{}; },
        [](uint32_t, int, int, bool, bool) {}, [](bool) {}, [] {}, false, true);
    if (!plane->ready() || !plane->supportsHdr10()) return 0;
    steam::TizenHevcHdrSink probe(plane, [](uint32_t) {}, [] {});
    return probe.probe(width, height);
  } catch (...) { return 0; }
}
int pz_game_stream_native_plane(pz_game_stream* session) { return session->nativePlane; }
void pz_game_stream_resize_plane(pz_game_stream* session, int width, int height) {
  session->planeSize = width > 0 && height > 0 && width <= 16384 && height <= 16384
      ? (uint64_t(width) << 32) | uint64_t(height) : 0;
}

int pz_game_stream_microphone_available() { return steam::AlsaMicrophone::available(); }
int pz_game_stream_microphone_state(pz_game_stream* session) { return session->microphone.state(); }
int pz_game_stream_microphone_enable(pz_game_stream* session, int enabled) {
  if (!enabled) { session->microphone.mute(); return 1; }
  return !session->inputOnly && session->input.isEnabled() && session->microphone.start();
}

pz_game_stream* pz_game_stream_start(const pz_game_stream_launch* arg) {
  if (!arg || !arg->address || !arg->version || !arg->gfe_version || !arg->rtsp) return nullptr;
  try {
    moonlight::Launch launch;
    launch.address = arg->address;
    launch.version = arg->version;
    launch.gfeVersion = arg->gfe_version;
    launch.rtsp = arg->rtsp;
    launch.serverCodecs = arg->server_codecs;
    launch.options.width = arg->width;
    launch.options.height = arg->height;
    launch.options.fps = arg->fps;
    launch.options.bitrateKbps = arg->bitrate;
    launch.options.controllerCount = arg->controllers;
    launch.options.audioChannels = arg->audio_channels;
    launch.options.motionController = arg->motion != 0;
    launch.options.av1 = arg->av1 != 0;
    launch.hevc = arg->hevc != 0;
    if (!launch.options.valid()) return nullptr;
    auto result = std::make_unique<pz_game_stream>(true, launch.options.controllerCount, false, launch.options.audioChannels);
    std::copy_n(arg->key, 16, launch.key.data());
    std::copy_n(arg->iv, 4, launch.iv.data());
    launch.options.microphone = false;
    const bool wantHdr = launch.hevc && arg->hdr10 && arg->display && arg->surface;
    const steam::GpuWindow window{steam::GpuWindow::Kind::wayland, arg->display, arg->surface};
    return start(std::move(result), [launch, wantHdr, window](pz_game_stream& session) mutable {
      if (wantHdr) {
        std::atomic<bool> started{false}, failed{false};
        bool hadGeometry = false;
        auto firstFrame = Clock::time_point{};
        const auto fail = [&] {
          if (started) { failed = true; session.runtime.cancel(); }
        };
        auto plane = std::make_shared<steam::VulkanSink>(session.stream, window, true,
            [&](const steam::PyrowaveFrameInfo&) {
              const auto size = session.planeSize.load();
              hadGeometry = hadGeometry || size != 0;
              const auto now = Clock::now();
              if (firstFrame == Clock::time_point{}) firstFrame = now;
              return steam::VulkanSink::Target{int(size >> 32), int(uint32_t(size)), size != 0,
                  hadGeometry || now - firstFrame < std::chrono::seconds(5)};
            },
            [&](uint32_t id, int, int, bool shown, bool) {
              session.runtime.frameComplete(id, shown);
              if (shown) {
                session.hdrPresented = true;
                int connecting = 0;
                session.state.compare_exchange_strong(connecting, 1);
              }
            },
            [&](bool selected) {
              if (selected && !session.stream->startPlaneAudio()) { fail(); return; }
              session.nativePlane = selected;
            }, fail, false, true);
        if (plane->ready() && plane->supportsHdr10()) {
          auto conventional = std::make_shared<steam::TizenHevcHdrSink>(
              plane, [&](uint32_t id) { session.runtime.frameComplete(id, false); }, fail);
          if (conventional->probe(launch.options.width, launch.options.height)) {
            launch.options.hevcHdr10 = true;
            started = true;
            const auto status = session.runtime.runMoonlight(launch, conventional);
            conventional.reset();
            plane.reset();
            session.nativePlane = false;
            session.hdrPresented = false;
            return failed ? -4 : status;
          }
        }
      }
      return session.runtime.runMoonlight(launch, session.stream);
    });
  } catch (...) { return nullptr; }
}

pz_game_stream* pz_game_stream_start_steam(const pz_steam_launch* raw) {
  if (!raw || !raw->trust.device || !raw->trust.user) return nullptr;
  try {
    const auto host = steamHost(raw->host);
    steam::StreamOptions options{raw->width, raw->height, raw->fps, raw->bitrate, raw->controllers};
    options.audioChannels = raw->audio_channels;
    options.controllerOnly = raw->input_only != 0;
    options.motionController = raw->motion != 0;
    options.microphone = !options.controllerOnly && steam::AlsaMicrophone::available();
    if (!options.valid() || options.width > 1920 || options.height > 1080 || options.fps > 60) return nullptr;
    steam::Credentials trust;
    trust.device = raw->trust.device;
    trust.user = raw->trust.user;
    std::copy_n(raw->trust.key, trust.key.size(), trust.key.begin());
    auto session = std::make_unique<pz_game_stream>(false, options.controllerCount, options.controllerOnly,
                                                     options.audioChannels);
    const bool wantPyrowave = !options.controllerOnly && raw->pyrowave;
    const bool wantHdr = !options.controllerOnly && raw->hdr10 && raw->display && raw->surface;
    const steam::GpuWindow window{steam::GpuWindow::Kind::wayland, raw->display, raw->surface};
    return start(std::move(session), [host, trust, app = raw->game, hevc = raw->hevc != 0, options, wantPyrowave,
                                     wantHdr, window](pz_game_stream& session) mutable {
      if (wantHdr && (wantPyrowave || hevc)) {
        std::atomic<bool> started{false}, failed{false};
        bool hdrFrame = false, hadGeometry = false;  // Used only by the Vulkan worker.
        auto firstFrame = Clock::time_point{};
        const auto fail = [&] {
          if (started) {
            failed = true;
            session.runtime.cancel();
          }
        };
        auto plane = std::make_shared<steam::VulkanSink>(session.stream, window, true,
            [&](const steam::PyrowaveFrameInfo& info) {
              hdrFrame = info.hdr10;
              const auto size = session.planeSize.load();
              hadGeometry = hadGeometry || size != 0;
              const auto now = Clock::now();
              if (firstFrame == Clock::time_point{}) firstFrame = now;
              const bool valid = hadGeometry || now - firstFrame < std::chrono::seconds(5);
              return steam::VulkanSink::Target{int(size >> 32), int(uint32_t(size)), size != 0, valid};
            },
            [&](uint32_t id, int, int, bool shown, bool) {
              session.runtime.frameComplete(id, shown);
              if (shown) {
                session.hdrPresented = hdrFrame;
                int connecting = 0;
                session.state.compare_exchange_strong(connecting, 1);
              }
            },
            [&](bool selected) {
              if (selected && !session.stream->startPlaneAudio()) {
                fail();
                return;
              }
              session.nativePlane = selected;
            }, fail, wantPyrowave, true);
        if (plane->ready() && plane->supportsHdr10()) {
          auto conventional = std::make_shared<steam::TizenHevcHdrSink>(
              plane, [&](uint32_t id) { session.runtime.frameComplete(id, false); }, fail);
          options.hevcHdr10 = hevc && conventional->probe(options.width, options.height);
          options.hdr10 = wantPyrowave && plane->supportsPyrowave();
          if (options.hdr10 || options.hevcHdr10) {
            started = true;
            const auto status = session.runtime.run(host, trust, app, hevc, options.hdr10,
                options.hevcHdr10 ? std::static_pointer_cast<steam::Sink>(conventional) : plane, options);
            conventional.reset();
            plane.reset();
            session.nativePlane = false;
            session.hdrPresented = false;
            return failed ? -4 : status;
          }
        }
      }
      if (!wantPyrowave || !steam::PyrowaveDecoder::probe(true))
        return session.runtime.run(host, trust, app, hevc, false, session.stream, options);
      options.width = std::min(options.width, 1280);
      options.height = std::min(options.height, 720);
      options.fps = std::min(options.fps, 30);
      std::atomic<bool> failed{false};
      auto sink = std::make_shared<steam::TvPyrowaveSink>(session.stream,
          [&](Bytes pixels, int width, int height, uint32_t id) {
            return session.stream->rawPicture(std::move(pixels), width, height, id);
          },
          [&](uint32_t id, bool shown) { session.runtime.frameComplete(id, shown); },
          [&] { failed = true; session.runtime.cancel(); });
      const auto status = session.runtime.run(host, trust, app, hevc, true, sink, options);
      sink.reset();
      return failed ? -4 : status;
    });
  } catch (...) { return nullptr; }
}

pz_steam_pair* pz_game_stream_pair(const pz_steam_host* raw, const char* pin) {
  if (!raw || !pin) return nullptr;
  try {
    const auto host = steamHost(*raw);
    const std::string digits(pin);
    if (digits.size() != 4 || digits.find_first_not_of("0123456789") != std::string::npos) return nullptr;
    auto pair = std::make_unique<pz_steam_pair>();
    std::random_device random;
    do { pair->trust.device = (uint64_t(random()) << 32) | random(); } while (!pair->trust.device);
    for (auto& byte : pair->trust.key) byte = static_cast<uint8_t>(random());
    auto* work = pair.get();
    work->thread = std::thread([work, host, digits] {
      try { work->state = work->runtime.pair(host, work->trust, digits) == 0 ? 1 : -1; }
      catch (...) { work->state = -1; }
    });
    return pair.release();
  } catch (...) { return nullptr; }
}

int pz_game_stream_pair_result(pz_steam_pair* pair, pz_steam_trust* raw) {
  const auto state = pair->state.load();
  if (state == 1 && raw) {
    raw->device = pair->trust.device;
    raw->user = pair->trust.user;
    std::copy(pair->trust.key.begin(), pair->trust.key.end(), raw->key);
  }
  return state;
}
void pz_game_stream_pair_cancel(pz_steam_pair* pair) { pair->runtime.cancel(); }
void pz_game_stream_pair_destroy(pz_steam_pair* pair) { delete pair; }

void pz_game_stream_cancel(pz_game_stream* session) {
  session->stream->close();
  session->runtime.cancel();
}
void pz_game_stream_stop(pz_game_stream* session) { delete session; }
int pz_game_stream_state(pz_game_stream* session) {
  const auto state = session->state.load();
  return state == 0 && session->inputOnly && session->runtime.isConnected() ? 1 : state;
}
const char* pz_game_stream_error(pz_game_stream* session) {
  return steam::streamFailureState(session->result, false, false);
}
void pz_game_stream_metrics(pz_game_stream* session, void* context, void (*field)(void*, const char*, uint64_t)) {
  if (!field) return;
  steam::streamMetricsFields(session->runtime.metrics(), [&](const char* name, uint64_t value) {
    field(context, name, value);
  });
  field(context, "hdr10", session->hdrPresented ? 1 : 0);
  if (session->nativePlane) field(context, "decoderKind", 4);
}
int64_t pz_game_stream_read(pz_game_stream* session, char* data, uint64_t len) {
  return session->stream->read(data, len);
}
void pz_game_stream_presented(pz_game_stream* session, int64_t ms) {
  std::array<uint32_t, 64> ids{};
  const auto count = session->stream->presented(ms, ids);
  if (!count) return;
  for (size_t index = 0; index < count; ++index) session->runtime.frameComplete(ids[index], index + 1 == count);
  int connecting = 0;
  session->state.compare_exchange_strong(connecting, 1);
}
void pz_game_stream_input(pz_game_stream* s, int enabled) { s->input.enabled(s->runtime, enabled != 0); }
void pz_game_stream_key(pz_game_stream* s, int usage, int down) { s->input.hidKey(s->runtime, usage, down != 0); }
void pz_game_stream_button(pz_game_stream* s, int64_t device, const char* name, int down, int assistance) {
  s->input.button(s->runtime, device, name, down != 0, assistance != 0);
}
void pz_game_stream_axis(pz_game_stream* s, int64_t device, const char* name, double value, int assistance) {
  s->input.axis(s->runtime, device, name, value, assistance != 0);
}
void pz_game_stream_reset(pz_game_stream* s) { s->input.reset(s->runtime); }
void pz_game_stream_disconnect_pad(pz_game_stream* s, int64_t device, int assistance) {
  if (assistance) s->input.releaseAssistance(s->runtime);
  else s->input.disconnect(s->runtime, device);
}
int pz_game_stream_mapping(pz_game_stream* s, unsigned seat, const int64_t* values, size_t count) {
  if (!values || count > 32) return 0;
  s->input.reset(s->runtime);
  return s->runtime.controllerMapping(seat, {values, values + count});
}
size_t pz_game_stream_feedback(pz_game_stream* s, int64_t (*rows)[9], size_t count) {
  const auto feedback = s->input.feedback(s->runtime);
  count = std::min(count, feedback.size());
  for (size_t i = 0; i < count; ++i) std::copy(feedback[i].begin(), feedback[i].end(), rows[i]);
  return count;
}
int pz_game_stream_motion(pz_game_stream* s, int64_t device, const double* values) {
  std::array<double, 6> axes{};
  std::copy_n(values, axes.size(), axes.begin());
  return s->input.motion(s->runtime, device, axes);
}
int pz_game_stream_text(pz_game_stream* s, const char* text, size_t size) {
  return text && size && size <= 512 && s->input.text(s->runtime, {text, size});
}
void pz_game_stream_mouse(pz_game_stream* s, double x, double y, int button, int down) {
  if (button < 0) s->input.releasePointer(s->runtime);
  else s->input.mouse(s->runtime, x, y, button, down != 0);
}
void pz_game_stream_wheel(pz_game_stream* s, int direction) { s->input.wheel(s->runtime, direction); }
}
