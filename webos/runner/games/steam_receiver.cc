// SPDX-License-Identifier: GPL-3.0-or-later
#include "steam_receiver.h"

#include <flutter/standard_method_codec.h>

#include <cerrno>
#include <charconv>
#include <fcntl.h>
#include <unistd.h>
#include <stdexcept>

#include "game_plane.h"
#include "gamepads.h"
#include "steam_alsa_microphone.h"
#include "steam_input.h"
#include "steam_metrics_wire.h"
#include "steam_tv_pyrowave.h"
#include "../../../shared/tv_mpv/tv_mpv_plugin.h"
#include "transport.h"

namespace plezy::webos {
namespace {
using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Channel = flutter::MethodChannel<EncodableValue>;
using Call = flutter::MethodCall<EncodableValue>;
using Reply = flutter::MethodResult<EncodableValue>;
using namespace steam;

const EncodableMap kEmpty;
const EncodableMap& map(const EncodableValue* value) {
  const auto* parsed = value ? std::get_if<EncodableMap>(value) : nullptr;
  return parsed ? *parsed : kEmpty;
}
const EncodableValue* get(const EncodableMap& args, const char* key) {
  const auto found = args.find(EncodableValue(key));
  return found == args.end() ? nullptr : &found->second;
}
template <typename T>
T read(const EncodableMap& args, const char* key, T fallback = T{}) {
  const auto* value = get(args, key);
  const auto* field = value ? std::get_if<T>(value) : nullptr;
  return field ? *field : fallback;
}
int64_t integer(const EncodableValue* value) {
  if (!value) return 0;
  if (const auto* wide = std::get_if<int64_t>(value)) return *wide;
  if (const auto* narrow = std::get_if<int32_t>(value)) return *narrow;
  return 0;
}
uint64_t decimal(const std::string& value) {
  uint64_t number = 0;
  const auto* end = value.data() + value.size();
  const auto result = std::from_chars(value.data(), end, number);
  if (result.ec != std::errc{} || result.ptr != end) throw std::invalid_argument("identifier");
  return number;
}
Host hostFrom(const EncodableMap& args) {
  auto address = read<std::string>(args, "address");
  const auto port = integer(get(args, "port"));
  const auto id = decimal(read<std::string>(args, "hostId"));
  if (address.empty() || address.size() > 64 || port < 1 || port > 65535 || !id)
    throw std::invalid_argument("host");
  Host host{std::move(address), static_cast<uint16_t>(port), id};
  for (size_t i = 0; i < host.relayPorts.size(); ++i) {
    const auto relay = integer(get(args, ("relayPort" + std::to_string(i)).c_str()));
    if (relay < 0 || relay > 65535) throw std::invalid_argument("relay port");
    host.relayPorts[i] = static_cast<uint16_t>(relay);
  }
  if (!host.validRelay()) throw std::invalid_argument("relay route");
  return host;
}
EncodableValue val(const char* value) { return EncodableValue(std::string(value)); }
void put(EncodableMap& map, const char* key, EncodableValue value) {
  map.emplace(val(key), std::move(value));
}
void randomBytes(void* bytes, size_t size) {
  const int source = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
  if (source < 0) throw std::runtime_error("entropy");
  auto* next = static_cast<uint8_t*>(bytes);
  while (size) {
    const auto count = ::read(source, next, size);
    if (count < 0 && errno == EINTR) continue;
    if (count <= 0) break;
    next += count;
    size -= count;
  }
  close(source);
  if (size) throw std::runtime_error("entropy");
}

struct Pairing {
  Runtime runtime;
  Credentials trust;
  std::atomic<int> status{0};
  bool cancelled = false;
  std::thread worker;
  Pairing(Host host, std::string pin) {
    randomBytes(&trust.device, sizeof(trust.device));
    randomBytes(trust.key.data(), trust.key.size());
    if (!trust.device) throw std::runtime_error("entropy");
    worker = std::thread([this, host = std::move(host), pin = std::move(pin)] {
      try { status = runtime.pair(host, trust, pin) == 0 ? 1 : -1; }
      catch (...) { status = -1; }
    });
  }
  ~Pairing() {
    runtime.cancel();
    worker.join();
  }
};

class PyrowaveTexture {
 public:
  using Complete = std::function<void(uint32_t, bool)>;
  PyrowaveTexture(FlutterDesktopTextureRegistrarRef textures, Complete done)
      : textures_(textures), complete_(std::make_shared<Callback>()) {
    complete_->done = std::move(done);
    key_ = pleazyng_tv::WebosPictureSlots::add(slot_);
    FlutterDesktopTextureInfo info{};
    info.type = kFlutterDesktopPixelBufferTexture;
    info.pixel_buffer_config.callback = pleazyng_tv::WebosPictureSlots::copy;
    info.pixel_buffer_config.user_data = reinterpret_cast<void*>(key_);
    id_ = FlutterDesktopTextureRegistrarRegisterExternalTexture(textures_, &info);
  }
  ~PyrowaveTexture() {
    {
      std::lock_guard lock(complete_->mutex);
      complete_->done = {};
    }
    pleazyng_tv::WebosPictureSlots::remove(key_);
    if (id_ >= 0) FlutterDesktopTextureRegistrarUnregisterExternalTexture(textures_, id_);
  }
  bool publish(std::vector<uint8_t> bgra, int width, int height, uint32_t id) {
    if (id_ < 0 || bgra.size() != size_t(width) * height * 4) return false;
    auto picture = std::make_shared<pleazyng_tv::Picture>(width, height);
    for (size_t offset = 0; offset < bgra.size(); offset += 4) {
      picture->rgba.get()[offset] = bgra[offset + 2];
      picture->rgba.get()[offset + 1] = bgra[offset + 1];
      picture->rgba.get()[offset + 2] = bgra[offset];
      picture->rgba.get()[offset + 3] = bgra[offset + 3];
    }
    picture->completion = std::make_shared<pleazyng_tv::TextureFrameCompletion>(
        [weak = std::weak_ptr(complete_), id](bool read) {
          if (auto callback = weak.lock()) {
            std::lock_guard lock(callback->mutex);
            if (callback->done) callback->done(id, read);
          }
        });
    {
      std::lock_guard lock(slot_->mutex);
      slot_->picture = std::move(picture);
    }
    selected_ = true;
    if (FlutterDesktopTextureRegistrarMarkExternalTextureFrameAvailable(textures_, id_)) return true;
    // The published frame owns its one-shot completion even when the notice
    // cannot be sent. Retire the frame rather than completing it twice.
    {
      std::lock_guard lock(slot_->mutex);
      slot_->picture.reset();
    }
    return true;
  }
  int64_t id() const { return id_; }
  bool selected() const { return selected_; }

 private:
  struct Callback { std::mutex mutex; Complete done; };
  FlutterDesktopTextureRegistrarRef textures_;
  std::shared_ptr<Callback> complete_;
  std::shared_ptr<pleazyng_tv::PictureSlot> slot_ = std::make_shared<pleazyng_tv::PictureSlot>();
  uintptr_t key_;
  int64_t id_;
  std::atomic<bool> selected_{false};
};

class SessionLifetime {
 public:
  virtual ~SessionLifetime() = default;
  virtual bool released() const = 0;
};

template <typename Transport>
class Session final : public SessionLifetime {
 public:
  using Run = std::function<int(Transport&, std::shared_ptr<Sink>, bool)>;
  Session(flutter::BinaryMessenger* messenger, int64_t id, std::string window, StreamOptions options, Run run,
          FlutterDesktopTextureRegistrarRef textures = nullptr)
      : channel_(messenger, "com.plezy/games/steam_stream/" + std::to_string(id),
                 &flutter::StandardMethodCodec::GetInstance()),
        input_(options.controllerCount),
        plane_(options.controllerOnly ? nullptr : std::make_shared<GamePlane>(std::move(window), [this](uint32_t id, bool shown) {
          runtime_.frameComplete(id, shown);
          if (shown) presented_ = true;
        })),
        pads_(options.controllerCount, [this](unsigned seat, const auto& axes, uint32_t buttons) {
          runtime_.padSeat(seat, axes, buttons);
        }) {
    if constexpr (std::is_same_v<Transport, Runtime>) {
      if (options.microphone) microphone_ = std::make_unique<AlsaMicrophone>(runtime_);
      if (textures && plane_) {
        texture_ = std::make_unique<PyrowaveTexture>(textures, [this](uint32_t id, bool shown) {
          runtime_.frameComplete(id, shown);
          if (shown) presented_ = true;
        });
      }
    }
    channel_.SetMethodCallHandler([this](const Call& call, std::unique_ptr<Reply> result) {
      try { method(call, *result); }
      catch (...) { result->Error("INVALID_ARGUMENT"); }
    });
    worker_ = std::thread([this, run = std::move(run)] {
      try {
        if (texture_ && texture_->id() >= 0 && PyrowaveDecoder::probe(true)) {
          std::atomic<bool> decodeFailed{false};
          auto sink = std::make_shared<TvPyrowaveSink>(
              plane_,
              [this](auto pixels, int width, int height, uint32_t id) {
                return texture_->publish(std::move(pixels), width, height, id);
              },
              [this](uint32_t id, bool shown) { runtime_.frameComplete(id, shown); },
              [&] { decodeFailed = true; runtime_.cancel(); });
          status_ = run(runtime_, sink, true);
          sink.reset();
          if (decodeFailed) status_ = -4;
        } else {
          status_ = run(runtime_, plane_, false);
        }
      } catch (...) { status_ = -1; }
      if (plane_) plane_->stop();
      finished_ = true;
    });
  }
  ~Session() override {
    channel_.SetMethodCallHandler(nullptr);
    runtime_.cancel();
    worker_.join();
    texture_.reset();
    plane_.reset();
  }
  int64_t textureId() const { return texture_ ? texture_->id() : -1; }
  bool released() const override { return finished_ && stopping_; }

 private:
  bool ready() {
    if (plane_) return presented_;
    if constexpr (std::is_same_v<Transport, Runtime>) return runtime_.isConnected();
    return false;
  }

  const char* state() {
    if (stopping_) return "disconnected";
    if (plane_ && plane_->failed()) {
      pads_.enabled(false);
      runtime_.cancel();
      return "failed:video";
    }
    if (finished_) return status_ == 0 ? "disconnected" : streamFailureState(status_, false, false);
    return ready() ? "playing" : "connecting";
  }

  void method(const Call& call, Reply& reply) {
    const auto& name = call.method_name();
    const auto& args = map(call.arguments());
    const auto enabled = read<bool>(args, "enabled");
    if (name == "disconnect") {
      if (!stopping_) {
        stopping_ = true;
        pads_.enabled(false);
        input_.enabled(runtime_, false);
        if (plane_) plane_->audible(false);
        runtime_.cancel();
      }
      reply.Success(EncodableValue(finished_.load()));
    } else if (name == "getSessionState") {
      reply.Success(val(state()));
    } else if (name == "getVideoSize") {
      const auto metrics = runtime_.metrics();
      reply.Success(EncodableValue(EncodableMap{
        {val("width"), EncodableValue(int32_t(metrics.width))}, {val("height"), EncodableValue(int32_t(metrics.height))}
      }));
    } else if (name == "getNativePresentation") {
      reply.Success(EncodableValue(plane_ && (!texture_ || !texture_->selected())));
    } else if (name == "getMicrophoneState") {
      reply.Success(EncodableValue(int32_t(microphone_ ? microphone_->state() : 0)));
    } else if (name == "requestMicrophonePermission") {
      reply.Success(EncodableValue(microphone_ != nullptr && input_.isEnabled()));
    } else if (name == "setMicrophoneEnabled") {
      if (microphone_ && !enabled) microphone_->mute();
      reply.Success(EncodableValue(!enabled || (microphone_ && input_.isEnabled() && ready() &&
                                                !finished_ && !stopping_ && microphone_->start())));
    } else if (name == "setAudioEnabled") {
      if (plane_) plane_->audible(enabled && !stopping_);
      reply.Success();
    } else if (name == "setInputEnabled") {
      const bool ownsInput = enabled && ready() && !finished_ && !stopping_;
      pads_.enabled(ownsInput);
      input_.enabled(runtime_, ownsInput);
      reply.Success();
    } else if (name == "resetInput") {
      input_.reset(runtime_);
      reply.Success();
    } else if (name == "releasePointer") {
      input_.releasePointer(runtime_);
      reply.Success();
    } else if (name == "releaseTouchControls") {
      input_.releaseAssistance(runtime_);
      reply.Success();
    } else if (name == "setControllerMapping") {
      std::vector<int64_t> mapping;
      for (const auto& entry : read<EncodableList>(args, "mapping")) mapping.push_back(integer(&entry));
      input_.reset(runtime_);
      reply.Success(EncodableValue(runtime_.controllerMapping(integer(get(args, "seat")), mapping)));
    } else if (name == "readControllerFeedback") {
      EncodableList rows;
      for (const auto& row : input_.feedback(runtime_)) {
        EncodableList values;
        for (const auto value : row) values.emplace_back(value);
        rows.emplace_back(std::move(values));
      }
      reply.Success(EncodableValue(std::move(rows)));
    } else if (name == "setControllerMotion") {
      std::array<double, 6> values{};
      unsigned index = 0;
      for (const auto* key : {"gx", "gy", "gz", "ax", "ay", "az"}) values[index++] = read<double>(args, key);
      reply.Success(EncodableValue(input_.motion(runtime_, integer(get(args, "deviceId")), values)));
    } else if (name == "inputKey") {
      if (const auto usage = integer(get(args, "usage")); usage >= 4 && usage <= 231)
        input_.hidKey(runtime_, static_cast<uint32_t>(usage), read<bool>(args, "down"));
      else
        input_.key(runtime_, read<std::string>(args, "key"), read<bool>(args, "down"));
      reply.Success();
    } else if (name == "setControllerDeviceState" || name == "setTouchControllerState" || name == "disconnectController") {
      const auto device = integer(get(args, "deviceId"));
      if (name == "disconnectController") input_.disconnect(runtime_, device);
      else {
        const bool assistance = name == "setTouchControllerState";
        for (const auto& [key, value] : map(get(args, "buttons"))) {
          const auto* n = std::get_if<std::string>(&key);
          const auto* down = std::get_if<bool>(&value);
          if (n && down) input_.button(runtime_, device, *n, *down, assistance);
        }
        for (const auto& [key, value] : map(get(args, "axes"))) {
          const auto* n = std::get_if<std::string>(&key);
          const auto* axis = std::get_if<double>(&value);
          if (n && axis) input_.axis(runtime_, device, *n, *axis, assistance);
        }
      }
      reply.Success();
    } else if (name == "inputMouse") {
      input_.mouse(runtime_, read<double>(args, "x"), read<double>(args, "y"),
                     integer(get(args, "button")), read<bool>(args, "down"));
      reply.Success();
    } else if (name == "inputWheel") {
      input_.wheel(runtime_, integer(get(args, "direction")));
      reply.Success();
    } else if (name == "inputText") {
      const auto bytes = read<std::vector<uint8_t>>(args, "text");
      reply.Success(EncodableValue(!bytes.empty() && bytes.size() <= 512 &&
          input_.text(runtime_, std::string(bytes.begin(), bytes.end()))));
    } else if (name == "getStreamMetrics") {
      EncodableMap result;
      streamMetricsFields(runtime_.metrics(), [&](const char* name, uint64_t value) {
        put(result, name, EncodableValue(int64_t(value)));
      });
      reply.Success(EncodableValue(std::move(result)));
    } else {
      reply.NotImplemented();
    }
  }

  Channel channel_;
  Transport runtime_;
  std::unique_ptr<AlsaMicrophone> microphone_;
  BasicInputState<Transport> input_;
  std::shared_ptr<GamePlane> plane_;
  std::unique_ptr<PyrowaveTexture> texture_;
  std::atomic<bool> presented_{false}, finished_{false};
  bool stopping_ = false;
  std::atomic<int> status_{-1};
  Gamepads pads_;
  std::thread worker_;
};

class Manager final : public flutter::Plugin {
 public:
  Manager(flutter::BinaryMessenger* messenger, FlutterDesktopTextureRegistrarRef textures)
      : messenger_(messenger), textures_(textures),
        control_(messenger, "com.plezy/games/webos_steam", &flutter::StandardMethodCodec::GetInstance()),
        receiver_(messenger, "com.plezy/games/steam_receiver", &flutter::StandardMethodCodec::GetInstance()) {
    auto handle = [this](const Call& call, std::unique_ptr<Reply> reply) {
      try { method(call, *reply); }
      catch (...) { reply->Error("UNAVAILABLE"); }
    };
    control_.SetMethodCallHandler(handle);
    receiver_.SetMethodCallHandler(handle);
  }
  ~Manager() override {
    control_.SetMethodCallHandler(nullptr);
    receiver_.SetMethodCallHandler(nullptr);
  }

 private:
  void method(const Call& call, Reply& reply) {
    const auto& name = call.method_name();
    const auto& args = map(call.arguments());
    if (name == "available") {
      reply.Success(EncodableValue(GamePlane::available()));
    } else if (name == "moonlightCapabilities") {
      const auto codecs = read<EncodableList>(args, "decoderCodecs");
      const auto has = [&](const char* codec) {
        return std::find(codecs.begin(), codecs.end(), EncodableValue(std::string(codec))) != codecs.end();
      };
      reply.Success(EncodableValue(EncodableMap{
          {val("available"), EncodableValue(GamePlane::available())}, {val("hevc"), EncodableValue(has("hevc"))},
          {val("av1"), EncodableValue(has("av1"))}, {val("hdr10"), EncodableValue(read<bool>(args, "displayHdr10"))},
          {val("maxWidth"), EncodableValue(3840)}, {val("maxHeight"), EncodableValue(2160)},
          {val("maxFps"), EncodableValue(120)},
          {val("audioChannels"), EncodableValue(EncodableList{EncodableValue(2), EncodableValue(4), EncodableValue(6), EncodableValue(8)})}
      }));
    } else if (name == "pair") {
      if (pairing_ && pairing_->status && pairing_->cancelled) pairing_.reset();
      if (pairing_) {
        reply.Error("BUSY");
        return;
      }
      const auto pin = read<std::string>(args, "pin");
      if (pin.size() != 4 || pin.find_first_not_of("0123456789") != std::string::npos)
        throw std::invalid_argument("pin");
      pairing_ = std::make_unique<Pairing>(hostFrom(args), pin);
      reply.Success();
    } else if (name == "pairResult") {
      if (!pairing_) { reply.Error("CANCELLED"); return; }
      if (!pairing_->status) { reply.Success(); return; }
      if (pairing_->status != 1) {
        pairing_.reset();
        reply.Error("PAIRING_REQUIRED");
        return;
      }
      EncodableMap trust;
      put(trust, "device", EncodableValue(std::to_string(pairing_->trust.device)));
      put(trust, "user", EncodableValue(std::to_string(pairing_->trust.user)));
      put(trust, "key", EncodableValue(std::vector<uint8_t>(pairing_->trust.key.begin(), pairing_->trust.key.end())));
      pairing_.reset();
      reply.Success(EncodableValue(std::move(trust)));
    } else if (name == "cancelPair") {
      if (pairing_) {
        pairing_->cancelled = true;
        pairing_->runtime.cancel();
      }
      reply.Success();
    } else if (name == "create" || name == "createMoonlight") {
      if (session_ && session_->released()) session_.reset();
      if (session_) { reply.Error("BUSY"); return; }
      if (!GamePlane::available() || next_ == INT64_MAX) { reply.Error("UNAVAILABLE"); return; }
      const auto window = read<std::string>(args, "windowId");
      const bool steam = name == "create";
      const bool controllerOnly = steam && read<bool>(args, "controllerOnly");
      if ((!controllerOnly && window.empty()) || window.size() > 512) throw std::invalid_argument("window");
      auto limit = [&](const char* field, int64_t fallback, int64_t min, int64_t max) {
        const auto v = integer(get(args, field));
        return int(v ? std::clamp(v, min, max) : fallback);
      };
      StreamOptions options{limit("streamWidth", 1920, 640, 3840) & ~1,
                            limit("streamHeight", 1080, 360, 2160) & ~1,
                            limit("streamFps", 60, 15, 120),
                            limit("streamBitrateKbps", 30000, 1000, 100000)};
      options.controllerCount = limit("controllerCount", 1, 1, 4);
      options.microphone = steam && !controllerOnly && AlsaMicrophone::available();
      options.controllerOnly = controllerOnly;
      const auto id = ++next_;
      int64_t textureId = -1;
      if (name == "createMoonlight") {
        options.audioChannels = limit("audioChannels", 2, 2, 8);
        options.motionController = read<bool>(args, "motionController");
        options.av1 = read<bool>(args, "allowAv1");
        options.hevcHdr10 = read<bool>(args, "allowHevc") && read<bool>(args, "allowHdr") && read<bool>(args, "displayHdr10");
        if (!options.valid()) throw std::invalid_argument("GameStream options");
        moonlight::Launch launch;
        launch.hevc = read<bool>(args, "allowHevc");
        launch.address = read<std::string>(args, "address");
        const auto& data = map(get(args, "launch"));
        launch.version = read<std::string>(data, "appVersion");
        launch.gfeVersion = read<std::string>(data, "gfeVersion");
        launch.rtsp = read<std::string>(data, "rtsp");
        launch.serverCodecs = integer(get(data, "serverCodecs"));
        launch.options = options;
        const auto key = read<std::vector<uint8_t>>(data, "key");
        const auto iv = read<std::vector<uint8_t>>(data, "iv");
        if (key.size() != launch.key.size() || iv.size() != 4 ||
            launch.address.empty() || launch.address.size() > 253 || launch.version.empty() || launch.version.size() > 32 ||
            launch.gfeVersion.size() > 64 || launch.rtsp.empty() || launch.rtsp.size() > 1024)
          throw std::invalid_argument("GameStream launch");
        std::copy(key.begin(), key.end(), launch.key.begin());
        std::copy(iv.begin(), iv.end(), launch.iv.begin());
        session_ = std::make_unique<Session<moonlight::Transport>>(messenger_, id, window, options,
            [launch](moonlight::Transport& runtime, std::shared_ptr<Sink> sink, bool) {
              return runtime.run(launch, std::move(sink));
            });
      } else {
        const bool hevc = !controllerOnly && read<bool>(args, "allowHevc");
        const auto channels = integer(get(args, "audioChannels"));
        options.hevcHdr10 = hevc && read<bool>(args, "allowHdr") && read<bool>(args, "displayHdr10");
        // NDL's HEVC input consumes the host's SPS and HDR SEI in-band.
        options.av1 = hevc && !options.hevcHdr10;
        options.audioChannels = !controllerOnly && (channels == 4 || channels == 6) ? int(channels) : 2;
        options.motionController = read<bool>(args, "motionController");
        Credentials trust;
        const auto& data = map(get(args, "trust"));
        trust.device = decimal(read<std::string>(data, "device"));
        trust.user = decimal(read<std::string>(data, "user"));
        const auto key = read<std::vector<uint8_t>>(data, "key");
        if (!trust.device || !trust.user || key.size() != trust.key.size()) throw std::invalid_argument("Steam trust");
        std::copy(key.begin(), key.end(), trust.key.begin());
        const auto host = hostFrom(args);
        const auto app = decimal(read<std::string>(args, "appId"));
        auto stream = std::make_unique<Session<Runtime>>(messenger_, id, window, options,
            [host, trust, app, hevc, options](Runtime& runtime, std::shared_ptr<Sink> sink, bool pyrowave) mutable {
              if (pyrowave) {
                options.width = std::min(options.width, 1280);
                options.height = std::min(options.height, 720);
                options.fps = std::min(options.fps, 30);
              }
              return runtime.run(host, trust, app, hevc, pyrowave, std::move(sink), options);
            }, !controllerOnly && read<bool>(args, "pyrowave") ? textures_ : nullptr);
        textureId = stream->textureId();
        session_ = std::move(stream);
      }
      EncodableMap result{{val("id"), EncodableValue(id)}};
      if (textureId >= 0) put(result, "textureId", EncodableValue(textureId));
      reply.Success(EncodableValue(std::move(result)));
    } else {
      reply.NotImplemented();
    }
  }

  flutter::BinaryMessenger* messenger_;
  FlutterDesktopTextureRegistrarRef textures_;
  Channel control_, receiver_;
  int64_t next_ = 0;
  std::unique_ptr<Pairing> pairing_;
  std::unique_ptr<SessionLifetime> session_;
};
}  // namespace

std::unique_ptr<flutter::Plugin> RegisterSteamReceiver(
    flutter::BinaryMessenger* messenger, FlutterDesktopTextureRegistrarRef textures) {
  return std::make_unique<Manager>(messenger, textures);
}
}  // namespace plezy::webos
