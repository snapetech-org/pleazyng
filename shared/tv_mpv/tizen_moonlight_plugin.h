// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <array>
#include <charconv>

#include "../../native/games/moonlight/embedded/tizen_stream.h"
#include "tizen_wayland_plane.h"
#include "tv_mpv_plugin.h"

namespace pleazyng_tv {
class TizenGameStreamingPlugin final : public flutter::Plugin {
  using Channel = flutter::MethodChannel<Value>;
  using Call = flutter::MethodCall<Value>;
  using Reply = flutter::MethodResult<Value>;

  // DSO is verified by the packager. Keep it mapped while read callbacks or
  // the transport may still run.
  struct Transport {
    void* library = dlopen("libpleazyng_moonlight.so", RTLD_NOW | RTLD_LOCAL);
    template <typename T>
    T load(const char* symbol) {
      return library ? reinterpret_cast<T>(dlsym(library, symbol)) : nullptr;
    }
#define PZ_METHOD(name) \
  decltype(&pz_game_stream_##name) name = load<decltype(&pz_game_stream_##name)>("pz_game_stream_" #name)
    PZ_METHOD(version);
    PZ_METHOD(hdr_available);
    PZ_METHOD(native_plane);
    PZ_METHOD(resize_plane);
    PZ_METHOD(microphone_available);
    PZ_METHOD(microphone_state);
    PZ_METHOD(microphone_enable);
    PZ_METHOD(start);
    PZ_METHOD(start_steam);
    PZ_METHOD(pair);
    PZ_METHOD(pair_result);
    PZ_METHOD(pair_cancel);
    PZ_METHOD(pair_destroy);
    PZ_METHOD(stop);
    PZ_METHOD(state);
    PZ_METHOD(read);
    PZ_METHOD(cancel);
    PZ_METHOD(presented);
    PZ_METHOD(error);
    PZ_METHOD(metrics);
    PZ_METHOD(input);
    PZ_METHOD(key);
    PZ_METHOD(button);
    PZ_METHOD(axis);
    PZ_METHOD(reset);
    PZ_METHOD(disconnect_pad);
    PZ_METHOD(mapping);
    PZ_METHOD(feedback);
    PZ_METHOD(motion);
    PZ_METHOD(text);
    PZ_METHOD(mouse);
    PZ_METHOD(wheel);
#undef PZ_METHOD
    bool ready() const {
      return version && version() == 7 && hdr_available && native_plane && resize_plane && microphone_available &&
             microphone_state && microphone_enable && start && start_steam && pair && pair_result && pair_cancel &&
             pair_destroy && stop && state && read && cancel && presented && error && metrics && input && key &&
             button && axis && reset && disconnect_pad && mapping && feedback && motion && text && mouse && wheel;
    }
    ~Transport() {
      if (library) dlclose(library);
    }
  };

  struct Active {
    explicit Active(Transport& transport) : api(transport) {}
    ~Active() {
      if (channel) channel->SetMethodCallHandler(nullptr);
      cancel();
      finish();
    }
    void cancel() {
      if (!stream || stopping) return;
      stopping = true;
      api.input(stream, 0);
      api.cancel(stream);  // Wake libmpv's blocking custom-stream read first.
      if (plane) plane->position(0, 0, false);
      player.reset();
    }
    void finish() {
      if (!stream) return;
      api.stop(stream);
      stream = nullptr;
      plane.reset();
    }
    bool stopping = false;
    Transport& api;
    pz_game_stream* stream = nullptr;
    std::unique_ptr<TizenWaylandPlane> plane;
    std::unique_ptr<Session> player;
    std::unique_ptr<Channel> channel;
  };

 public:
  TizenGameStreamingPlugin(
      FlutterDesktopPluginRegistrarRef registrar, flutter::PluginRegistrar* plugin, List (*hardwareCodecs)())
      : channel_(
            plugin->messenger(), "com.plezy/games/moonlight_receiver", &flutter::StandardMethodCodec::GetInstance()),
        steam_(plugin->messenger(), "com.plezy/games/steam_receiver", &flutter::StandardMethodCodec::GetInstance()),
        registrar_(registrar),
        plugin_(plugin),
        hardwareCodecs_(hardwareCodecs) {
    channel_.SetMethodCallHandler([this](const Call& call, std::unique_ptr<Reply> reply) {
      try {
        if (call.method_name() == "available") {
          reply->Success(Value(available()));
        } else if (call.method_name() == "moonlightCapabilities") {
          const auto& data = std::get<Map>(*call.arguments());
          const auto codecs = hardwareCodecs_ ? hardwareCodecs_() : List{};
          const bool hevc = std::find(codecs.begin(), codecs.end(), Value("hevc")) != codecs.end();
          const bool av1 = std::find(codecs.begin(), codecs.end(), Value("av1")) != codecs.end();
          const auto width = integer(data, "streamWidth"), height = integer(data, "streamHeight");
          if ((width && (width < 640 || width > 3840)) || (height && (height < 360 || height > 2160)))
            throw std::invalid_argument("Stream dimensions");
          auto plane = available() && hevc && flag(data, "allowHdr") ? TizenWaylandPlane::create(registrar_) : nullptr;
          const bool hdr =
              plane && api_.hdr_available(
                           width ? int(width) : 1920, height ? int(height) : 1080, plane->display(), plane->surface());
          reply->Success(Value(
              Map{{Value("available"), Value(available())},
                  {Value("hevc"), Value(hevc)},
                  {Value("av1"), Value(av1)},
                  {Value("hdr10"), Value(hdr)},
                  {Value("maxWidth"), Value(3840)},
                  {Value("maxHeight"), Value(2160)},
                  {Value("maxFps"), Value(120)},
                  {Value("audioChannels"), Value(List{Value(2), Value(4), Value(6), Value(8)})}}));
        } else if (call.method_name() == "createMoonlight") {
          open(call, *reply, false);
        } else {
          reply->NotImplemented();
        }
      } catch (const std::exception&) {
        reply->Error("UNAVAILABLE");
      }
    });
    steam_.SetMethodCallHandler([this](const Call& call, std::unique_ptr<Reply> reply) {
      try {
        steamMethod(call, *reply);
      } catch (...) {
        reply->Error("UNAVAILABLE");
      }
    });
  }
  ~TizenGameStreamingPlugin() override {
    channel_.SetMethodCallHandler(nullptr);
    steam_.SetMethodCallHandler(nullptr);
    active_.reset();
    if (pair_) api_.pair_destroy(pair_);
  }

 private:
  static const Value& field(const Map& map, const char* key) {
    static const Value absent;
    auto found = map.find(Value(key));
    return found == map.end() ? absent : found->second;
  }

  static double num(const Value& value) {
    if (auto number = std::get_if<double>(&value)) return std::isfinite(*number) ? *number : 0;
    return value.IsNull() ? 0 : static_cast<double>(value.LongValue());
  }

  static bool flag(const Map& map, const char* key) {
    auto value = std::get_if<bool>(&field(map, key));
    return value && *value;
  }
  static int64_t integer(const Map& map, const char* key) {
    const auto& value = field(map, key);
    return value.IsNull() ? 0 : value.LongValue();
  }
  static const std::string& string(const Map& map, const char* key, size_t limit) {
    const auto& value = std::get<std::string>(field(map, key));
    if (value.size() > limit || value.find('\0') != std::string::npos) throw std::invalid_argument("Stream text");
    return value;
  }
  static uint64_t decimal(const Map& map, const char* key) {
    const auto& text = string(map, key, 20);
    uint64_t number = 0;
    const auto end = text.data() + text.size();
    const auto parsed = std::from_chars(text.data(), end, number);
    if (parsed.ec != std::errc{} || parsed.ptr != end) throw std::invalid_argument("Steam identifier");
    return number;
  }
  static pz_steam_host host(const Map& map) {
    const auto port = integer(map, "port");
    if (port < 1 || port > 65535) throw std::invalid_argument("Steam port");
    pz_steam_host host{string(map, "address", 64).c_str(), decimal(map, "hostId"), uint16_t(port), {}};
    const char* keys[] = {"relayPort0", "relayPort1", "relayPort2", "relayPort3", "relayPort4", "relayPort5"};
    for (size_t index = 0; index < std::size(keys); ++index) {
      const auto relay = integer(map, keys[index]);
      if (relay < 0 || relay > 65535) throw std::invalid_argument("Steam relay port");
      host.relay[index] = uint16_t(relay);
    }
    return host;
  }

  bool available() const {
    if (!api_.ready()) return false;
    try {
      return Session::supportsGameStream();
    } catch (...) {
      return false;
    }
  }

  void steamMethod(const Call& call, Reply& reply) {
    const auto& name = call.method_name();
    if (name == "available") {
      reply.Success(Value(available()));
      return;
    }
    if (!api_.ready()) {
      reply.Error("UNAVAILABLE");
      return;
    }
    if (name == "create") {
      open(call, reply, true);
      return;
    }
    if (name == "pair") {
      if (pair_ && pairCancelled_ && api_.pair_result(pair_, nullptr)) {
        api_.pair_destroy(pair_);
        pair_ = nullptr;
      }
      if (pair_) {
        reply.Error("BUSY");
        return;
      }
      const auto& data = std::get<Map>(*call.arguments());
      const auto computer = host(data);
      pair_ = api_.pair(&computer, string(data, "pin", 4).c_str());
      pairCancelled_ = false;
      if (!pair_) {
        reply.Error("PAIRING_REQUIRED");
        return;
      }
    } else if (name == "cancelPair") {
      if (pair_) {
        pairCancelled_ = true;
        api_.pair_cancel(pair_);
      }
    } else if (name == "pairResult") {
      if (!pair_ || pairCancelled_) {
        reply.Error("CANCELLED");
        return;
      }
      pz_steam_trust trust{};
      const auto state = api_.pair_result(pair_, &trust);
      if (!state) {
        reply.Success();
        return;
      }
      api_.pair_destroy(pair_);
      pair_ = nullptr;
      if (state < 0) {
        reply.Error("PAIRING_REQUIRED");
        return;
      }
      std::vector<uint8_t> key(std::begin(trust.key), std::end(trust.key));
      wipe(trust.key, sizeof(trust.key));
      reply.Success(Value(
          Map{{Value("device"), Value(std::to_string(trust.device))},
              {Value("user"), Value(std::to_string(trust.user))},
              {Value("key"), Value(std::move(key))}}));
      return;
    } else {
      reply.NotImplemented();
      return;
    }
    reply.Success();
  }

  static void wipe(uint8_t* bytes, size_t length) {
    volatile uint8_t* erase = bytes;
    for (size_t i = 0; i < length; ++i) erase[i] = 0;
  }

  pz_game_stream* openSteam(const Map& data, bool inputOnly, const TizenWaylandPlane* plane) const {
    const auto& trust = std::get<Map>(field(data, "trust"));
    const auto& key = std::get<std::vector<uint8_t>>(field(trust, "key"));
    pz_steam_launch launch{};
    if (key.size() != sizeof(launch.trust.key)) throw std::invalid_argument("Steam trust");
    auto limit = [&](const char* name, int low, int high, int fallback) {
      auto value = integer(data, name);
      return value == 0 ? fallback : int(std::clamp(value, int64_t(low), int64_t(high)));
    };
    launch.host = host(data);
    launch.game = decimal(data, "appId");
    launch.width = limit("streamWidth", 640, 1920, 1920) & ~1;
    launch.height = limit("streamHeight", 360, 1080, 1080) & ~1;
    launch.fps = limit("streamFps", 15, 60, 60);
    launch.bitrate = limit("streamBitrateKbps", 1000, 25000, 15000);
    launch.controllers = limit("controllerCount", 1, 4, 1);
    launch.motion = flag(data, "motionController");
    launch.pyrowave = !inputOnly && flag(data, "pyrowave");
    if (plane) {
      launch.hdr10 = true;
      launch.display = plane->display();
      launch.surface = plane->surface();
    }
    launch.input_only = inputOnly;
    const auto channels = integer(data, "audioChannels");
    launch.audio_channels = !inputOnly && (channels == 4 || channels == 6) ? int(channels) : 2;
    if (!inputOnly && flag(data, "allowHevc") && hardwareCodecs_) {
      const auto codecs = hardwareCodecs_();
      launch.hevc = std::find(codecs.begin(), codecs.end(), Value("hevc")) != codecs.end();
    }
    launch.trust.device = decimal(trust, "device");
    launch.trust.user = decimal(trust, "user");
    std::copy(key.begin(), key.end(), launch.trust.key);
    auto* stream = api_.start_steam(&launch);
    wipe(launch.trust.key, sizeof(launch.trust.key));
    return stream;
  }

  pz_game_stream* openMoonlight(const Map& data, const TizenWaylandPlane* plane) const {
    const auto& params = std::get<Map>(field(data, "launch"));
    const auto& key = std::get<std::vector<uint8_t>>(field(params, "key"));
    const auto& iv = std::get<std::vector<uint8_t>>(field(params, "iv"));
    if (key.size() != 16 || iv.size() != 4) throw std::invalid_argument("Stream keys");
    pz_game_stream_launch launch{};
    launch.address = string(data, "address", 253).c_str();
    launch.version = string(params, "appVersion", 32).c_str();
    launch.gfe_version = string(params, "gfeVersion", 64).c_str();
    launch.rtsp = string(params, "rtsp", 1024).c_str();
    launch.server_codecs = integer(params, "serverCodecs");
    launch.width = integer(data, "streamWidth");
    launch.height = integer(data, "streamHeight");
    launch.fps = integer(data, "streamFps");
    launch.bitrate = integer(data, "streamBitrateKbps");
    launch.controllers = integer(data, "controllerCount");
    launch.audio_channels = integer(data, "audioChannels");
    launch.motion = flag(data, "motionController");
    const auto codecs = hardwareCodecs_ ? hardwareCodecs_() : List{};
    launch.hevc = flag(data, "allowHevc") && std::find(codecs.begin(), codecs.end(), Value("hevc")) != codecs.end();
    launch.av1 = flag(data, "allowAv1") && std::find(codecs.begin(), codecs.end(), Value("av1")) != codecs.end();
    if (plane) {
      launch.hdr10 = flag(data, "allowHdr");
      launch.display = plane->display();
      launch.surface = plane->surface();
    }
    std::copy(key.begin(), key.end(), launch.key);
    std::copy(iv.begin(), iv.end(), launch.iv);
    auto* stream = api_.start(&launch);
    wipe(launch.key, sizeof(launch.key));
    return stream;
  }

  void open(const Call& call, Reply& reply, bool steam) {
    if (!available()) {
      reply.Error("UNAVAILABLE");
      return;
    }
    if (active_ && active_->stream) {
      if (!active_->stopping || api_.state(active_->stream) == 0 || api_.state(active_->stream) == 1) {
        reply.Error("BUSY");
        return;
      }
    }
    active_.reset();
    const auto& data = std::get<Map>(*call.arguments());
    const bool inputOnly = steam && flag(data, "controllerOnly");
    auto next = std::make_unique<Active>(api_);
    if (!inputOnly && ((steam && flag(data, "pyrowave")) || flag(data, "allowHevc")) && flag(data, "allowHdr"))
      next->plane = TizenWaylandPlane::create(registrar_);
    next->stream = steam ? openSteam(data, inputOnly, next->plane.get()) : openMoonlight(data, next->plane.get());
    if (!next->stream) throw std::runtime_error("GameStream startup");
    Map result;
    if (!inputOnly) {
      next->player = std::make_unique<Session>(plugin_->texture_registrar(), nullptr);
      const auto texture = next->player->openGame(
          next.get(),
          [](void* data, char* buffer, uint64_t length) {
            auto* player = static_cast<Active*>(data);
            return player->api.read(player->stream, buffer, length);
          },
          [](void* data, int64_t timestamp) {
            auto* player = static_cast<Active*>(data);
            player->api.presented(player->stream, timestamp);
          });
      if (texture < 0) throw std::runtime_error("Game texture unavailable");
      result.emplace(Value("textureId"), Value(texture));
    }
    const auto id = ++last_id_;
    auto* session = next.get();
    next->channel = std::make_unique<Channel>(
        plugin_->messenger(), "com.plezy/games/steam_stream/" + std::to_string(id),
        &flutter::StandardMethodCodec::GetInstance());
    next->channel->SetMethodCallHandler([this, session](const Call& call, std::unique_ptr<Reply> reply) {
      try {
        handle(*session, call, *reply);
      } catch (...) {
        reply->Error("UNAVAILABLE");
      }
    });
    if (next->plane) result.emplace(Value("nativePlane"), Value(true));
    active_ = std::move(next);
    result.emplace(Value("id"), Value(id));
    reply.Success(Value(std::move(result)));
  }

  void handle(Active& active, const Call& call, Reply& reply) {
    const auto& name = call.method_name();
    const auto stream = active.stream;
    const Map empty;
    const auto* args = call.arguments() ? std::get_if<Map>(call.arguments()) : nullptr;
    const auto& map = args ? *args : empty;
    if (name == "disconnect") {
      active.cancel();
      const auto phase = stream ? api_.state(stream) : 2;
      const bool done = phase < 0 || phase == 2;
      if (done) active.finish();
      reply.Success(Value(done));
      return;
    }
    if (name == "getSessionState") {
      if (!stream || active.stopping) {
        reply.Success(Value("disconnected"));
        return;
      }
      const auto video = active.player ? active.player->state() : Map{};
      const auto state = api_.state(stream);
      const bool failed = flag(video, "failed");
      if (failed) api_.cancel(stream);
      reply.Success(Value(
          failed       ? "failed:video"
          : state < 0  ? api_.error(stream)
          : state == 2 ? "disconnected"
          : state == 1 ? "playing"
                       : "connecting"));
      return;
    }
    const bool native = stream && !active.stopping && active.plane && api_.native_plane(stream);
    if (name == "getVideoSize" && stream && !active.stopping && active.player) {
      Map video;
      if (native) {
        api_.metrics(stream, &video, [](void* context, const char* field, uint64_t value) {
          static_cast<Map*>(context)->emplace(Value(field), Value(int64_t(value)));
        });
      } else {
        video = active.player->state();
      }
      reply.Success(Value(
          Map{{Value("width"), Value(int32_t(num(field(video, "width"))))},
              {Value("height"), Value(int32_t(num(field(video, "height"))))}}));
      return;
    }
    if (name == "getNativePresentation") {
      reply.Success(Value(native));
      return;
    }
    if (name == "setNativeRect") {
      if (stream && !active.stopping && active.plane) {
        const auto width = integer(map, "width"), height = integer(map, "height");
        const auto x = integer(map, "x"), y = integer(map, "y");
        const bool visible = native && width > 0 && width <= 16384 && height > 0 && height <= 16384 && x >= -16384 &&
                             x <= 16384 && y >= -16384 && y <= 16384;
        active.plane->position(visible ? int(x) : 0, visible ? int(y) : 0, visible);
        api_.resize_plane(stream, visible ? int(width) : 0, visible ? int(height) : 0);
      }
      reply.Success();
      return;
    }
    if (name == "getMicrophoneState") {
      reply.Success(Value(int32_t(stream && !active.stopping ? api_.microphone_state(stream) : 0)));
      return;
    }
    if (name == "requestMicrophonePermission") {
      reply.Success(Value(bool(stream && !active.stopping && api_.microphone_available())));
      return;
    }
    if (name == "setMicrophoneEnabled") {
      const bool enabled = flag(map, "enabled");
      reply.Success(Value(stream && !active.stopping ? bool(api_.microphone_enable(stream, enabled)) : !enabled));
      return;
    }
    if (!stream || active.stopping) {
      reply.Success();
      return;
    }
    const auto device = integer(map, "deviceId");
    if (name == "getStreamMetrics") {
      Map fields;
      api_.metrics(stream, &fields, [](void* context, const char* name, uint64_t value) {
        static_cast<Map*>(context)->emplace(Value(name), Value(int64_t(value)));
      });
      reply.Success(Value(std::move(fields)));
      return;
    } else if (name == "setControllerMapping") {
      const auto& values = std::get<List>(field(map, "mapping"));
      std::vector<int64_t> mapping;
      for (const auto& entry : values) mapping.push_back(entry.LongValue());
      reply.Success(Value(api_.mapping(stream, integer(map, "seat"), mapping.data(), mapping.size()) != 0));
      return;
    } else if (name == "readControllerFeedback") {
      int64_t feedback[4][9]{};
      const auto size = api_.feedback(stream, feedback, 4);
      List rows;
      for (size_t i = 0; i < size; ++i) rows.emplace_back(List(std::begin(feedback[i]), std::end(feedback[i])));
      reply.Success(Value(std::move(rows)));
      return;
    } else if (name == "setControllerMotion") {
      double values[] = {num(field(map, "gx")), num(field(map, "gy")), num(field(map, "gz")),
                         num(field(map, "ax")), num(field(map, "ay")), num(field(map, "az"))};
      reply.Success(Value(api_.motion(stream, device, values) != 0));
      return;
    } else if (name == "inputText") {
      const auto& text = std::get<std::vector<uint8_t>>(field(map, "text"));
      reply.Success(Value(api_.text(stream, reinterpret_cast<const char*>(text.data()), text.size()) != 0));
      return;
    } else if (name == "setAudioEnabled") {
      if (active.player) active.player->set("mute", flag(map, "enabled") ? "no" : "yes");
    } else if (name == "setInputEnabled")
      api_.input(stream, flag(map, "enabled") && api_.state(stream) == 1);
    else if (name == "resetInput")
      api_.reset(stream);
    else if (name == "disconnectController" || name == "releaseTouchControls")
      api_.disconnect_pad(stream, device, name == "releaseTouchControls");
    else if (name == "inputKey") {
      auto usage = num(field(map, "usage"));
      if (usage >= 4 && usage <= 231) api_.key(stream, static_cast<int>(usage), flag(map, "down"));
    } else if (name == "releasePointer")
      api_.mouse(stream, 0, 0, -1, 0);
    else if (name == "inputMouse")
      api_.mouse(stream, num(field(map, "x")), num(field(map, "y")), num(field(map, "button")), flag(map, "down"));
    else if (name == "inputWheel")
      api_.wheel(stream, num(field(map, "direction")));
    else if (name == "setControllerDeviceState" || name == "setTouchControllerState") {
      const bool assistance = name == "setTouchControllerState";
      if (const auto* buttons = std::get_if<Map>(&field(map, "buttons")))
        for (const auto& [key, value] : *buttons)
          api_.button(stream, device, std::get<std::string>(key).c_str(), std::get<bool>(value), assistance);
      if (const auto* axes = std::get_if<Map>(&field(map, "axes")))
        for (const auto& [key, value] : *axes)
          api_.axis(stream, device, std::get<std::string>(key).c_str(), num(value), assistance);
    } else {
      reply.NotImplemented();
      return;
    }
    reply.Success();
  }

  Transport api_;
  Channel channel_, steam_;
  FlutterDesktopPluginRegistrarRef registrar_;
  flutter::PluginRegistrar* plugin_;
  List (*hardwareCodecs_)();
  int64_t last_id_ = 0;
  std::unique_ptr<Active> active_;
  pz_steam_pair* pair_ = nullptr;
  bool pairCancelled_ = false;
};
}  // namespace pleazyng_tv
