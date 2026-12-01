// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "tv_mpv_plugin.h"
#include "../../native/games/moonlight/embedded/tizen_stream.h"

namespace pleazyng_tv {
class TizenMoonlightPlugin final : public flutter::Plugin {
  using Channel = flutter::MethodChannel<Value>;
  using Call = flutter::MethodCall<Value>;
  using Reply = flutter::MethodResult<Value>;

  // DSO is verified by the packager. Keep it mapped while read callbacks or
  // the transport may still run.
  struct Transport {
    void* library = dlopen("libpleazyng_moonlight.so", RTLD_NOW | RTLD_LOCAL);
    template <typename T> T load(const char* symbol) {
      return library ? reinterpret_cast<T>(dlsym(library, symbol)) : nullptr;
    }
#define PZ_METHOD(name) decltype(&pz_game_stream_##name) name = load<decltype(&pz_game_stream_##name)>("pz_game_stream_" #name)
    PZ_METHOD(version);
    PZ_METHOD(start);
    PZ_METHOD(stop);
    PZ_METHOD(state);
    PZ_METHOD(read);
    PZ_METHOD(cancel);
    PZ_METHOD(presented);
    PZ_METHOD(input);
    PZ_METHOD(key);
    PZ_METHOD(button);
    PZ_METHOD(axis);
    PZ_METHOD(mouse);
    PZ_METHOD(wheel);
#undef PZ_METHOD
    bool ready() const {
      return version && version() == 1 && start && stop && state && read && cancel && presented &&
             input && key && button && axis && mouse && wheel;
    }
    ~Transport() { if (library) dlclose(library); }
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
      player.reset();
    }
    void finish() {
      if (!stream) return;
      api.stop(stream);
      stream = nullptr;
    }
    bool stopping = false;
    bool inputEnabled = false;
    Transport& api;
    pz_game_stream* stream = nullptr;
    std::unique_ptr<Session> player;
    std::unique_ptr<Channel> channel;
  };

 public:
  explicit TizenMoonlightPlugin(flutter::PluginRegistrar* plugin)
      : channel_(plugin->messenger(), "com.plezy/games/moonlight_receiver",
                 &flutter::StandardMethodCodec::GetInstance()), plugin_(plugin) {
    channel_.SetMethodCallHandler([this](const Call& call, std::unique_ptr<Reply> reply) {
      try {
        if (call.method_name() == "available") {
          reply->Success(Value(available()));
        } else if (call.method_name() == "createMoonlight") {
          open(call, *reply);
        } else {
          reply->NotImplemented();
        }
      } catch (const std::exception&) { reply->Error("UNAVAILABLE"); }
    });
  }
  ~TizenMoonlightPlugin() override {
    channel_.SetMethodCallHandler(nullptr);
    active_.reset();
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

  bool available() const {
    if (!api_.ready()) return false;
    try { return Session::supportsGameStream(); } catch (...) { return false; }
  }

  void open(const Call& call, Reply& reply) {
    if (!available()) { reply.Error("UNAVAILABLE"); return; }
    if (active_ && active_->stream) {
      if (!active_->stopping || api_.state(active_->stream) == 0 || api_.state(active_->stream) == 1) {
        reply.Error("BUSY");
        return;
      }
    }
    active_.reset();
    const auto& data = std::get<Map>(*call.arguments());
    const auto& params = std::get<Map>(field(data, "launch"));
    auto text = [](const Map& source, const char* name, size_t max) {
      const auto& value = std::get<std::string>(field(source, name));
      if (value.size() > max || value.find('\0') != std::string::npos) throw std::invalid_argument("Stream text");
      return value.c_str();
    };
    const auto& key = std::get<std::vector<uint8_t>>(field(params, "key"));
    const auto& iv = std::get<std::vector<uint8_t>>(field(params, "iv"));
    if (key.size() != 16 || iv.size() != 4) throw std::invalid_argument("Stream keys");
    pz_game_stream_launch launch{};
    launch.address = text(data, "address", 253);
    launch.version = text(params, "appVersion", 32);
    launch.gfe_version = text(params, "gfeVersion", 64);
    launch.rtsp = text(params, "rtsp", 1024);
    launch.server_codecs = field(params, "serverCodecs").LongValue();
    launch.width = field(data, "streamWidth").LongValue();
    launch.height = field(data, "streamHeight").LongValue();
    launch.fps = field(data, "streamFps").LongValue();
    launch.bitrate = field(data, "streamBitrateKbps").LongValue();
    std::copy(key.begin(), key.end(), launch.key);
    std::copy(iv.begin(), iv.end(), launch.iv);
    auto next = std::make_unique<Active>(api_);
    next->stream = api_.start(&launch);
    volatile uint8_t* erase = launch.key;
    for (size_t i = 0; i < sizeof(launch.key); ++i) erase[i] = 0;
    if (!next->stream) throw std::runtime_error("GameStream startup");
    next->player = std::make_unique<Session>(plugin_->texture_registrar(), nullptr);
    const auto texture = next->player->openGame(
        next.get(), [](void* data, char* buffer, uint64_t length) {
          auto* player = static_cast<Active*>(data);
          return player->api.read(player->stream, buffer, length);
        });
    if (texture < 0) throw std::runtime_error("Game texture unavailable");
    const auto id = ++last_id_;
    auto* session = next.get();
    next->channel = std::make_unique<Channel>(plugin_->messenger(), "com.plezy/games/steam_stream/" + std::to_string(id),
                                            &flutter::StandardMethodCodec::GetInstance());
    next->channel->SetMethodCallHandler([this, session](const Call& call, std::unique_ptr<Reply> reply) {
      try { handle(*session, call, *reply); } catch (...) { reply->Error("UNAVAILABLE"); }
    });
    active_ = std::move(next);
    reply.Success(Value(Map{{Value("id"), Value(id)}, {Value("textureId"), Value(texture)}}));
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
      if (!stream || active.stopping) { reply.Success(Value("disconnected")); return; }
      const auto video = active.player->state();
      if (flag(video, "ready") && flag(video, "frame")) api_.presented(stream);
      const auto state = api_.state(stream);
      const bool failed = flag(video, "failed");
      if (failed) api_.cancel(stream);
      reply.Success(Value(failed ? "failed:video" : state < 0 ? "failed" : state == 2 ? "disconnected" :
                          state == 1 ? "playing" : "connecting"));
      return;
    }
    if (name == "getVideoSize" && stream && !active.stopping) {
      auto video = active.player->state();
      // This channel's Dart poll expects an int for each dimension.
      reply.Success(Value(Map{{Value("width"), Value(int32_t(num(field(video, "width"))))},
                              {Value("height"), Value(int32_t(num(field(video, "height"))))}}));
      return;
    }
    if (name == "getNativePresentation") { reply.Success(Value(false)); return; }
    if (name == "getMicrophoneState") { reply.Success(Value(int32_t(0))); return; }
    if (name == "setMicrophoneEnabled") { reply.Success(Value(!flag(map, "enabled"))); return; }
    if (name == "setControllerMapping") { reply.Success(Value(false)); return; }
    if (name == "readControllerFeedback") { reply.Success(Value(List{})); return; }
    if (!stream || active.stopping) { reply.Success(); return; }
    if (name == "setAudioEnabled") active.player->set("mute", flag(map, "enabled") ? "no" : "yes");
    else if (name == "setInputEnabled") api_.input(stream, flag(map, "enabled") && api_.state(stream) == 1);
    else if (name == "resetInput" || name == "disconnectController" || name == "releaseTouchControls") {
      api_.input(stream, 0);
      api_.input(stream, api_.state(stream) == 1 && active.inputEnabled);
    } else if (name == "inputKey") {
      auto usage = num(field(map, "usage"));
      if (usage >= 4 && usage <= 231) api_.key(stream, static_cast<int>(usage), flag(map, "down"));
    } else if (name == "releasePointer") api_.mouse(stream, 0, 0, -1, 0);
    else if (name == "inputMouse") api_.mouse(stream, num(field(map, "x")), num(field(map, "y")),
        num(field(map, "button")), flag(map, "down"));
    else if (name == "inputWheel") api_.wheel(stream, num(field(map, "direction")));
    else if (name == "setControllerDeviceState" || name == "setTouchControllerState") {
      if (const auto* buttons = std::get_if<Map>(&field(map, "buttons")))
        for (const auto& [key, value] : *buttons)
          api_.button(stream, std::get<std::string>(key).c_str(), std::get<bool>(value));
      if (const auto* axes = std::get_if<Map>(&field(map, "axes")))
        for (const auto& [key, value] : *axes)
          api_.axis(stream, std::get<std::string>(key).c_str(), num(value));
    } else { reply.NotImplemented(); return; }
    if (name == "setInputEnabled") active.inputEnabled = flag(map, "enabled");
    reply.Success();
  }

  Transport api_;
  Channel channel_;
  flutter::PluginRegistrar* plugin_;
  int64_t last_id_ = 0;
  std::unique_ptr<Active> active_;
};
}
