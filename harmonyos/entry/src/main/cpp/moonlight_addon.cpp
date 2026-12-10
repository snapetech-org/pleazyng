// SPDX-License-Identifier: GPL-3.0-or-later
#include <napi/native_api.h>

#include "control.h"
#include "harmony_sink.h"
#include "harmony_gamepads.h"
#include "steam_host.h"
#include "steam_input.h"
#include "steam_microphone_capture.h"
#include "steam_vulkan_sink.h"

#include <charconv>
#include <cmath>
#include <functional>
#include <stdexcept>
#include <variant>

namespace {
namespace gs = plezy::moonlight::direct;
namespace steam = pleazy::harmony::steam;
using plezy::moonlight::Transport;
using plezy::steam::Runtime;

enum class Operation { inspect, pair, games, forget, start };
using Result = std::variant<std::monostate, gs::Host, std::vector<gs::Game>, int>;
struct ScreenSession {
  ScreenSession(int sessionId, bool steam, bool controller, int controllers)
      : id(sessionId), controllerOnly(controller), transport(steam ? nullptr : std::make_shared<Transport>()),
        input(controllers) {}
  int id;
  bool controllerOnly;
  Runtime transport;
  pleazy::harmony::SteamMicrophoneCapture microphone{transport};
  plezy::steam::BasicInputState<Runtime> input;
  std::mutex inputMutex;
  std::unique_ptr<pleazy::harmony::Gamepads> gamepads;
  std::atomic<int> phase{0};
  std::atomic<bool> finished{false}, closing{false};
  int state() { return phase == 0 && controllerOnly && transport.isConnected() ? 1 : phase.load(); }
  void stop() {
    closing = true;
    if (gamepads) gamepads->stop();
    std::lock_guard lock(inputMutex);
    microphone.mute();
    input.enabled(transport, false);
    transport.cancel();
  }
};
std::mutex sessionMutex;
std::shared_ptr<ScreenSession> active;
std::atomic<uint64_t> epoch{0};
int lastSession = 0;
bool opening = false;  // Protected by sessionMutex.
std::mutex pairingMutex;
std::shared_ptr<Runtime> pairing;
uint64_t pairingEpoch = 0;

struct Work {
  Operation type;
  gs::Computer pc;
  std::string dir, host, pin, game, surface, codec = "automatic";
  bool steam = false;
  bool controllerOnly = false;
  bool compatibility = false;
  bool hdr10 = false;
  bool pyrowave = false;
  bool motion = false, playHostAudio = false;
  int width = 1920, height = 1080, fps = 60, bitrate = 30000, controllers = 1, audioChannels = 2;
  uint64_t generation = 0;
  Result result;
  std::string error;
  napi_async_work work = nullptr;
  napi_deferred deferred = nullptr;
};

void check(napi_status status) {
  if (status != napi_ok) throw std::runtime_error("Invalid Moonlight request");
}
napi_value field(napi_env env, napi_value object, const char* key) {
  napi_value value;
  check(napi_get_named_property(env, object, key, &value));
  return value;
}
std::string string(napi_env env, napi_value value, size_t maximum) {
  size_t size = 0;
  check(napi_get_value_string_utf8(env, value, nullptr, 0, &size));
  if (size > maximum) throw std::runtime_error("Invalid Moonlight request");
  std::string text(size + 1, '\0');
  check(napi_get_value_string_utf8(env, value, text.data(), text.size(), &size));
  text.resize(size);
  if (text.find('\0') != std::string::npos) throw std::runtime_error("Invalid Moonlight request");
  return text;
}
int number(napi_env env, napi_value value) {
  int32_t out;
  check(napi_get_value_int32(env, value, &out));
  return out;
}
napi_value jsString(napi_env env, const std::string& text) {
  napi_value value;
  check(napi_create_string_utf8(env, text.data(), text.size(), &value));
  return value;
}
napi_value jsNumber(napi_env env, int number) {
  napi_value value;
  check(napi_create_int32(env, number, &value));
  return value;
}
void set(napi_env env, napi_value object, const char* key, napi_value value) {
  check(napi_set_named_property(env, object, key, value));
}

int start(Work& work) {
  uint64_t surface = 0;
  auto end = work.surface.data() + work.surface.size();
  auto parsed = std::from_chars(work.surface.data(), end, surface);
  if (!work.controllerOnly && (parsed.ec != std::errc{} || parsed.ptr != end || surface == 0))
    throw std::runtime_error("Game video surface is unavailable");
  {
    std::lock_guard lock(sessionMutex);
    if (opening || (active && !active->finished)) throw std::runtime_error("Close the current game stream first");
    if (work.generation != epoch) throw std::runtime_error("Game connection cancelled");
    opening = true;
  }
  struct Release {
    ~Release() { std::lock_guard lock(sessionMutex); opening = false; }
  } release;
  std::function<int(Runtime&, std::shared_ptr<plezy::steam::Sink>, bool, bool)> run;
  const bool tryPyrowave = work.steam && work.pyrowave && !work.controllerOnly && !work.compatibility;
  bool advanced = false;
  bool hdr10 = false;
  if (work.steam) {
    const auto host = steam::target(work.pc, steam::identifier(work.host));
    const auto trust = steam::readTrust(work.dir, host.id);
    const auto app = steam::identifier(work.game);
    plezy::steam::StreamOptions options{work.width, work.height, work.fps, work.bitrate};
    options.controllerOnly = work.controllerOnly;
    options.microphone = !work.controllerOnly;
    options.controllerCount = work.controllers;
    options.audioChannels = work.audioChannels;
    options.motionController = work.motion;
    if (!options.valid() || options.audioChannels > 6) throw std::invalid_argument("Game stream quality is unavailable");
    auto supported = [&](int codec) {
      return !work.compatibility && !work.controllerOnly &&
          pleazy::harmony::Sink::hardwareVideo(codec, options.width, options.height, options.fps);
    };
    options.av1 = supported(IHS_StreamVideoCodecAV1);
    const bool hevc = supported(IHS_StreamVideoCodecHEVC);
    options.hevcHdr10 = hevc && work.hdr10 &&
        pleazy::harmony::Sink::hardwareHdr10(options.width, options.height, options.fps);
    hdr10 = options.hevcHdr10;
    advanced = hevc || options.av1 || options.width > 1920 || options.fps > 60;
    run = [host, trust, app, hevc, options](Runtime& runtime, std::shared_ptr<plezy::steam::Sink> sink,
                                          bool pyrowave, bool hdr) mutable {
      options.hdr10 = hdr;
      return runtime.run(host, trust, app, hevc, pyrowave, std::move(sink), options);
    };
  } else {
    plezy::steam::StreamOptions options{work.width, work.height, work.fps, work.bitrate};
    options.controllerCount = work.controllers;
    options.audioChannels = work.audioChannels;
    options.motionController = work.motion;
    options.microphone = false;
    if (!options.valid()) throw std::invalid_argument("Game stream quality is unavailable");
    if (work.codec != "automatic" && work.codec != "h264" && work.codec != "hevc" && work.codec != "av1")
      throw std::invalid_argument("Game stream codec is unavailable");
    const auto supported = [&](int codec) {
      return pleazy::harmony::Sink::hardwareVideo(codec, options.width, options.height, options.fps);
    };
    const bool hevc = !work.compatibility && (work.codec == "automatic" || work.codec == "hevc") &&
        supported(IHS_StreamVideoCodecHEVC);
    options.av1 = !work.compatibility && (work.codec == "automatic" || work.codec == "av1") &&
        supported(IHS_StreamVideoCodecAV1);
    if (!hevc && !options.av1 && !supported(IHS_StreamVideoCodecH264))
      throw std::invalid_argument("The hardware decoder does not support the selected dimensions and frame rate");
    options.hevcHdr10 = hevc && work.hdr10 &&
        pleazy::harmony::Sink::hardwareHdr10(options.width, options.height, options.fps);
    hdr10 = options.hevcHdr10;
    advanced = hevc || options.av1 || options.width > 1920 || options.fps > 60;
    const auto launch = gs::launch(work.pc, work.dir, work.host, work.game, options, hevc, work.playHostAudio);
    hdr10 = launch.options.hevcHdr10;
    run = [launch](Runtime& runtime, std::shared_ptr<plezy::steam::Sink> sink, bool, bool) {
      return runtime.runMoonlight(launch, std::move(sink));
    };
  }
  std::lock_guard lock(sessionMutex);
  if (work.generation != epoch) throw std::runtime_error("Game connection cancelled");
  if (lastSession == INT32_MAX) lastSession = 0;
  auto session = std::make_shared<ScreenSession>(++lastSession, work.steam, work.controllerOnly, work.controllers);
  session->transport.motionControllers(work.motion);
  const auto weak = std::weak_ptr(session);
  session->gamepads = std::make_unique<pleazy::harmony::Gamepads>(work.controllers, pleazy::harmony::Gamepads::Callbacks{
      [weak](int64_t device, const char* button, bool down) {
        if (const auto current = weak.lock()) {
          std::lock_guard lock(current->inputMutex);
          if (current->state() != 1 || current->closing || current->finished) return;
          if (!current->input.isEnabled()) current->input.enabled(current->transport, true);
          current->input.button(current->transport, device, button, down);
        }
      },
      [weak](int64_t device, const char* axis, double value) {
        if (const auto current = weak.lock()) {
          std::lock_guard lock(current->inputMutex);
          if (current->state() != 1 || current->closing || current->finished) return;
          if (!current->input.isEnabled()) current->input.enabled(current->transport, true);
          current->input.axis(current->transport, device, axis, value);
        }
      },
      [weak](int64_t device) {
        if (const auto current = weak.lock()) {
          std::lock_guard lock(current->inputMutex);
          current->input.disconnect(current->transport, device);
        }
      }});
  if (work.controllers > 1 && !session->gamepads->ready())
    throw std::runtime_error("Physical game controller input is unavailable");
  std::shared_ptr<pleazy::harmony::Sink> sink;
  if (!work.controllerOnly) {
    sink = std::make_shared<pleazy::harmony::Sink>(surface, session->transport, hdr10, [weak = std::weak_ptr(session)] {
      if (const auto current = weak.lock()) {
        int expecting = 0;
        current->phase.compare_exchange_strong(expecting, 1);
      }
    });
  }
  std::thread([session, sink = std::move(sink), run = std::move(run), surface, tryPyrowave,
               wantHdr = work.hdr10, advanced]() mutable {
    int status = -1;
    std::atomic<bool> gpuFailed{false}, usingGpu{false};
    bool pyrowave = false;
    try {
      OHNativeWindow* native = nullptr;
      if (tryPyrowave) OH_NativeWindow_CreateNativeWindowFromSurfaceId(surface, &native);
      std::unique_ptr<OHNativeWindow, decltype(&OH_NativeWindow_DestroyNativeWindow)> window(
          native, OH_NativeWindow_DestroyNativeWindow);
      std::shared_ptr<plezy::steam::VulkanSink> gpu;
      if (window) {
        using plezy::steam::GpuWindow;
        using plezy::steam::VulkanSink;
        gpu = std::make_shared<VulkanSink>(
            sink, GpuWindow{GpuWindow::Kind::ohos, nullptr, window.get()}, wantHdr,
            [](const auto& info) { return VulkanSink::Target{int(info.width), int(info.height), true, true}; },
            [&sink](uint32_t id, int, int, bool shown, bool) { sink->frameComplete(id, shown); },
            [](bool) {}, [&] {
              gpuFailed = true;
              if (usingGpu) session->transport.cancel();
            }, true, true);
        pyrowave = gpu->ready() && gpu->supportsPyrowave();
      }
      if (pyrowave) {
        usingGpu = true;
        status = run(session->transport, gpu, true, gpu->supportsHdr10());
      } else {
        gpu.reset();
        window.reset();
        gpuFailed = false;
        status = run(session->transport, sink, false, false);
      }
    } catch (...) {}
    const auto videoFailed = (sink && sink->failed()) || gpuFailed || status == -4;
    const auto audioFailed = (sink && sink->audioFailed()) || status == plezy::steam::kStreamAudioSetupFailed;
    const auto retry = gpuFailed || ((advanced || pyrowave) && session->phase == 0);
    sink.reset();
    session->stop();
    session->finished = true;
    session->phase = audioFailed ? plezy::steam::kStreamAudioSetupFailed :
        videoFailed ? (retry ? -3 : -1) : status == 0 || status == -2 ? 2 : -1;
  }).detach();
  active = session;
  return session->id;
}

void pairSteam(Work& work) {
  auto runtime = std::make_shared<Runtime>();
  {
    std::lock_guard lock(pairingMutex);
    if (pairing || work.generation != pairingEpoch) throw std::runtime_error("Steam pairing was cancelled or is busy");
    pairing = runtime;
  }
  struct Release {
    ~Release() { std::lock_guard lock(pairingMutex); pairing.reset(); }
  } release;
  steam::pair(*runtime, work.pc, work.dir, work.host, work.pin);
}

void execute(napi_env, void* opaque) {
  auto& w = *static_cast<Work*>(opaque);
  try {
    switch (w.type) {
      case Operation::inspect: w.result = w.steam ? steam::inspect(w.pc, w.dir, w.host) : gs::inspect(w.pc, w.dir); break;
      case Operation::pair:
        if (w.steam) pairSteam(w);
        else gs::pair(w.pc, w.dir, w.pin, w.host);
        break;
      case Operation::games:
        if (w.steam) {
          (void)steam::readTrust(w.dir, steam::identifier(w.host));
          w.result = std::vector<gs::Game>{{"0", "Steam Library"}};
        } else w.result = gs::games(w.pc, w.dir, w.host);
        break;
      case Operation::forget:
        if (w.steam) steam::forget(w.dir, steam::identifier(w.host));
        else gs::forget(w.dir, w.host);
        break;
      case Operation::start: w.result = start(w); break;
    }
  } catch (const std::exception& error) { w.error = error.what(); }
  catch (...) { w.error = "Moonlight request failed"; }
}

void complete(napi_env env, napi_status status, void* opaque) {
  std::unique_ptr<Work> data(static_cast<Work*>(opaque));
  napi_delete_async_work(env, data->work);
  try {
    if (status != napi_ok || !data->error.empty())
      throw std::runtime_error(data->error.empty() ? "Moonlight request cancelled" : data->error);
    napi_value value;
    if (const auto* host = std::get_if<gs::Host>(&data->result)) {
      check(napi_create_object(env, &value));
      set(env, value, "id", jsString(env, host->id));
      set(env, value, "name", jsString(env, host->name));
      napi_value paired;
      check(napi_get_boolean(env, host->paired, &paired));
      set(env, value, "paired", paired);
    } else if (const auto* games = std::get_if<std::vector<gs::Game>>(&data->result)) {
      check(napi_create_array_with_length(env, games->size(), &value));
      for (size_t i = 0; i < games->size(); ++i) {
        napi_value row;
        check(napi_create_object(env, &row));
        set(env, row, "id", jsString(env, games->at(i).id));
        set(env, row, "title", jsString(env, games->at(i).title));
        check(napi_set_element(env, value, i, row));
      }
    } else if (const auto* id = std::get_if<int>(&data->result)) {
      value = jsNumber(env, *id);
    } else check(napi_get_undefined(env, &value));
    check(napi_resolve_deferred(env, data->deferred, value));
  } catch (const std::exception& error) {
    napi_value message, value;
    if (napi_create_string_utf8(env, error.what(), NAPI_AUTO_LENGTH, &message) == napi_ok &&
        napi_create_error(env, nullptr, message, &value) == napi_ok)
      napi_reject_deferred(env, data->deferred, value);
  }
}

napi_value submit(napi_env env, napi_callback_info info) {
  try {
    size_t argc = 1;
    napi_value args;
    void* kind;
    check(napi_get_cb_info(env, info, &argc, &args, nullptr, &kind));
    if (argc != 1) throw std::runtime_error("Invalid Moonlight request");
    auto data = std::make_unique<Work>();
    data->type = static_cast<Operation>(reinterpret_cast<uintptr_t>(kind));
    data->dir = string(env, field(env, args, "directory"), 4096);
    napi_get_value_bool(env, field(env, args, "steam"), &data->steam);
    if (data->type != Operation::forget) {
      data->pc.address = string(env, field(env, args, "address"), 253);
      data->pc.port = number(env, field(env, args, "port"));
    }
    if (data->type != Operation::inspect || data->steam) data->host = string(env, field(env, args, "host"), 64);
    if (data->type == Operation::pair) {
      data->pin = string(env, field(env, args, "pin"), 4);
      if (data->steam) {
        std::lock_guard lock(pairingMutex);
        data->generation = pairingEpoch;
      }
    }
    if (data->type == Operation::start) {
      data->game = string(env, field(env, args, "game"), 10);
      data->surface = string(env, field(env, args, "surface"), 20);
      if (data->steam) {
        napi_get_value_bool(env, field(env, args, "controllerOnly"), &data->controllerOnly);
        napi_get_value_bool(env, field(env, args, "pyrowave"), &data->pyrowave);
      }
      napi_get_value_bool(env, field(env, args, "compatibility"), &data->compatibility);
      napi_get_value_bool(env, field(env, args, "hdr10"), &data->hdr10);
      napi_get_value_bool(env, field(env, args, "motion"), &data->motion);
      napi_get_value_bool(env, field(env, args, "playHostAudio"), &data->playHostAudio);
      auto optional = [&](const char* key, int& target) {
        auto value = field(env, args, key);
        napi_valuetype type;
        check(napi_typeof(env, value, &type));
        if (type == napi_undefined) return;
        double result;
        check(napi_get_value_double(env, value, &result));
        if (!std::isfinite(result) || result < INT32_MIN || result > INT32_MAX || std::floor(result) != result)
          throw std::invalid_argument("Invalid game stream option");
        target = static_cast<int>(result);
      };
      optional("width", data->width);
      optional("height", data->height);
      optional("fps", data->fps);
      optional("bitrate", data->bitrate);
      optional("controllers", data->controllers);
      optional("audioChannels", data->audioChannels);
      auto codec = field(env, args, "codec");
      napi_valuetype codecType;
      check(napi_typeof(env, codec, &codecType));
      if (codecType != napi_undefined) data->codec = string(env, codec, 16);
      data->generation = epoch.load();
    }
    napi_value promise;
    check(napi_create_promise(env, &data->deferred, &promise));
    const auto label = jsString(env, data->steam ? "Pleazyng Steam Remote Play" : "Pleazyng Moonlight");
    check(napi_create_async_work(env, nullptr, label, execute, complete, data.get(), &data->work));
    if (napi_queue_async_work(env, data->work) != napi_ok) {
      napi_delete_async_work(env, data->work);
      throw std::runtime_error("Moonlight request could not be scheduled");
    }
    data.release();
    return promise;
  } catch (const std::exception& error) { napi_throw_error(env, nullptr, error.what()); return nullptr; }
}

enum class Action { state, stop, button, axis, key, reset, microphoneState, microphone, disconnect, feedback, motion, streamInfo };
napi_value session(napi_env env, napi_callback_info info) {
  try {
    size_t argc = 4;
    napi_value args[4];
    void* method;
    check(napi_get_cb_info(env, info, &argc, args, nullptr, &method));
    if (!argc) throw std::runtime_error("Invalid Moonlight session");
    const int id = number(env, args[0]);
    const auto action = static_cast<Action>(reinterpret_cast<uintptr_t>(method));
    std::shared_ptr<ScreenSession> current;
    {
      std::lock_guard lock(sessionMutex);
      if (action == Action::stop && id == 0) ++epoch;  // Retire a request whose ID has not resolved.
      if (active && (active->id == id || (action == Action::stop && id == 0))) current = active;
    }
    if (action == Action::state) return jsNumber(env, current ? current->state() : 2);
    if (action == Action::streamInfo) {
      const auto metrics = current ? current->transport.metrics() : plezy::steam::StreamMetrics{};
      napi_value result;
      check(napi_create_object(env, &result));
      const auto value = [&](const char* key, double number) {
        napi_value item;
        check(napi_create_double(env, number, &item));
        set(env, result, key, item);
      };
      value("width", metrics.width);
      value("height", metrics.height);
      value("fps", metrics.fpsDenominator ? double(metrics.fpsNumerator) / metrics.fpsDenominator : 0);
      const char* codec = metrics.codec == IHS_StreamVideoCodecH264 ? "H.264" :
          metrics.codec == IHS_StreamVideoCodecHEVC ? "HEVC" :
          metrics.codec == IHS_StreamVideoCodecAV1 ? "AV1" :
          metrics.codec == IHS_StreamVideoCodecPyrowave ? "Pyrowave" : "unknown";
      set(env, result, "codec", jsString(env, codec));
      value("audioChannels", metrics.audioChannels);
      value("presentedFrames", metrics.presentedFrames);
      value("droppedFrames", metrics.droppedFrames);
      return result;
    }
    if (action == Action::feedback) {
      napi_value result;
      std::vector<std::array<int64_t, 9>> feedback;
      if (current && !current->finished) {
        std::lock_guard lock(current->inputMutex);
        feedback = current->input.feedback(current->transport);
      }
      check(napi_create_array_with_length(env, feedback.size(), &result));
      for (size_t row = 0; row < feedback.size(); ++row) {
        napi_value values;
        check(napi_create_array_with_length(env, 9, &values));
        for (size_t index = 0; index < 9; ++index) {
          napi_value value;
          check(napi_create_int64(env, feedback[row][index], &value));
          check(napi_set_element(env, values, index, value));
        }
        check(napi_set_element(env, result, row, values));
      }
      return result;
    }
    if (action == Action::microphoneState) return jsNumber(env, current ? current->transport.microphoneState() : 0);
    if (action == Action::microphone) {
      bool enabled = false;
      if (argc != 2) throw std::runtime_error("Invalid microphone request");
      check(napi_get_value_bool(env, args[1], &enabled));
      bool changed = false;
      if (current) {
        if (!enabled) { current->microphone.mute(); changed = true; }
        else if (current->state() == 1 && !current->finished) changed = current->microphone.start();
      }
      napi_value result;
      check(napi_get_boolean(env, changed, &result));
      return result;
    }
    if (current) {
      if (action == Action::stop) current->stop();
      else if (current->state() == 1 && !current->finished && !current->closing) {
        std::lock_guard lock(current->inputMutex);
        if (!current->input.isEnabled()) current->input.enabled(current->transport, true);
        if (action == Action::reset) current->input.reset(current->transport);
        const auto device = argc == 4 ? number(env, args[3]) : 0;
        if (argc == 2 && action == Action::disconnect)
          current->input.disconnect(current->transport, number(env, args[1]));
        if (argc == 3 && action == Action::motion) {
          std::array<double, 6> values{};
          uint32_t length;
          check(napi_get_array_length(env, args[2], &length));
          if (length != values.size()) throw std::invalid_argument("Invalid controller motion");
          for (size_t index = 0; index < values.size(); ++index) {
            napi_value value;
            check(napi_get_element(env, args[2], index, &value));
            check(napi_get_value_double(env, value, &values[index]));
          }
          current->input.motion(current->transport, number(env, args[1]), values);
        }
        if (argc >= 3 && action == Action::axis) {
          double axis;
          check(napi_get_value_double(env, args[2], &axis));
          current->input.axis(current->transport, device, string(env, args[1], 32), axis, argc == 3);
        }
        if (argc >= 3 && (action == Action::button || action == Action::key)) {
          bool down;
          check(napi_get_value_bool(env, args[2], &down));
          if (action == Action::button)
            current->input.button(current->transport, device, string(env, args[1], 32), down, argc == 3);
          else if (auto hid = number(env, args[1]); hid >= 4 && hid <= 231)
            current->input.hidKey(current->transport, static_cast<uint32_t>(hid), down);
        }
      }
    }
    napi_value result;
    check(napi_get_undefined(env, &result));
    return result;
  } catch (const std::exception& error) { napi_throw_error(env, nullptr, error.what()); return nullptr; }
}

napi_value pin(napi_env env, napi_callback_info) {
  try { return jsString(env, gs::pin()); }
  catch (const std::exception& error) { napi_throw_error(env, nullptr, error.what()); return nullptr; }
}

napi_value controllersAvailable(napi_env env, napi_callback_info) {
  napi_value result;
  napi_get_boolean(env, pleazy::harmony::Gamepads::available(), &result);
  return result;
}

napi_value cancelPairing(napi_env env, napi_callback_info) {
  {
    std::lock_guard lock(pairingMutex);
    ++pairingEpoch;
    if (pairing) pairing->cancel();
  }
  napi_value result;
  napi_get_undefined(env, &result);
  return result;
}

napi_value registerModule(napi_env env, napi_value exports) {
#define ENTRY(name, fn, code) {name, nullptr, fn, nullptr, nullptr, nullptr, napi_default, reinterpret_cast<void*>(uintptr_t(code))}
  const napi_property_descriptor methods[] = {
      ENTRY("inspect", submit, Operation::inspect), ENTRY("pair", submit, Operation::pair),
      ENTRY("games", submit, Operation::games), ENTRY("forget", submit, Operation::forget),
      ENTRY("start", submit, Operation::start), ENTRY("state", session, Action::state),
      ENTRY("streamInfo", session, Action::streamInfo),
      ENTRY("stop", session, Action::stop), ENTRY("button", session, Action::button),
      ENTRY("axis", session, Action::axis), ENTRY("key", session, Action::key),
      ENTRY("disconnectController", session, Action::disconnect), ENTRY("feedback", session, Action::feedback),
      ENTRY("motion", session, Action::motion),
      ENTRY("controllersAvailable", controllersAvailable, 0),
      ENTRY("reset", session, Action::reset), ENTRY("pin", pin, 0), ENTRY("cancelPairing", cancelPairing, 0),
      ENTRY("microphoneState", session, Action::microphoneState), ENTRY("setMicrophone", session, Action::microphone)};
#undef ENTRY
  napi_define_properties(env, exports, std::size(methods), methods);
  return exports;
}
napi_module module = {1, 0, nullptr, registerModule, "pleazyng_games", nullptr, {0}};
__attribute__((constructor)) void registerGames() { napi_module_register(&module); }
}
