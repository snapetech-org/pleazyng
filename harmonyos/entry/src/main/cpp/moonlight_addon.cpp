// SPDX-License-Identifier: GPL-3.0-or-later
#include <napi/native_api.h>

#include "control.h"
#include "harmony_sink.h"
#include "steam_input.h"

#include <charconv>
#include <functional>
#include <stdexcept>
#include <variant>

namespace {
namespace gs = plezy::moonlight::direct;
using plezy::moonlight::Transport;

enum class Operation { inspect, pair, games, forget, start };
using Result = std::variant<std::monostate, gs::Host, std::vector<gs::Game>, int>;
struct ScreenSession {
  explicit ScreenSession(int sessionId) : id(sessionId) {}
  int id;
  Transport transport;
  plezy::steam::BasicInputState<Transport> input{1};
  std::atomic<int> phase{0};
  std::atomic<bool> finished{false};
  void stop() { input.enabled(transport, false); transport.cancel(); }
};
std::mutex sessionMutex;
std::shared_ptr<ScreenSession> active;
std::atomic<uint64_t> epoch{0};
int lastSession = 0;
bool opening = false;  // Protected by sessionMutex.

struct Work {
  Operation type;
  gs::Computer pc;
  std::string dir, host, pin, game, surface;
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
  if (parsed.ec != std::errc{} || parsed.ptr != end || surface == 0)
    throw std::runtime_error("Moonlight video surface is unavailable");
  {
    std::lock_guard lock(sessionMutex);
    if (opening || (active && !active->finished)) throw std::runtime_error("Close the current game stream first");
    if (work.generation != epoch) throw std::runtime_error("Moonlight connection cancelled");
    opening = true;
  }
  struct Release {
    ~Release() { std::lock_guard lock(sessionMutex); opening = false; }
  } release;
  auto launch = gs::launch(work.pc, work.dir, work.host, work.game, 1920, 1080, 60, 15000);
  std::lock_guard lock(sessionMutex);
  if (work.generation != epoch) throw std::runtime_error("Moonlight connection cancelled");
  if (lastSession == INT32_MAX) lastSession = 0;
  auto session = std::make_shared<ScreenSession>(++lastSession);
  auto sink = std::make_shared<pleazy::harmony::Sink>(surface, session->transport, [session] {
    int expecting = 0;
    session->phase.compare_exchange_strong(expecting, 1);
  });
  std::thread([session, sink = std::move(sink), launch]() mutable {
    int status = -1;
    try { status = session->transport.run(launch, sink); } catch (...) {}
    session->phase = sink->failed() ? -1 : status == 0 || status == -2 ? 2 : -1;
    sink.reset();
    session->finished = true;
  }).detach();
  active = session;
  return session->id;
}

void execute(napi_env, void* opaque) {
  auto& w = *static_cast<Work*>(opaque);
  try {
    switch (w.type) {
      case Operation::inspect: w.result = gs::inspect(w.pc, w.dir); break;
      case Operation::pair: gs::pair(w.pc, w.dir, w.pin, w.host); break;
      case Operation::games: w.result = gs::games(w.pc, w.dir, w.host); break;
      case Operation::forget: gs::forget(w.dir, w.host); break;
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
    if (data->type != Operation::forget) {
      data->pc.address = string(env, field(env, args, "address"), 253);
      data->pc.port = number(env, field(env, args, "port"));
    }
    if (data->type != Operation::inspect) data->host = string(env, field(env, args, "host"), 64);
    if (data->type == Operation::pair) data->pin = string(env, field(env, args, "pin"), 4);
    if (data->type == Operation::start) {
      data->game = string(env, field(env, args, "game"), 10);
      data->surface = string(env, field(env, args, "surface"), 20);
      data->generation = epoch.load();
    }
    napi_value promise;
    check(napi_create_promise(env, &data->deferred, &promise));
    const auto label = jsString(env, "Pleazyng Moonlight");
    check(napi_create_async_work(env, nullptr, label, execute, complete, data.get(), &data->work));
    if (napi_queue_async_work(env, data->work) != napi_ok) {
      napi_delete_async_work(env, data->work);
      throw std::runtime_error("Moonlight request could not be scheduled");
    }
    data.release();
    return promise;
  } catch (const std::exception& error) { napi_throw_error(env, nullptr, error.what()); return nullptr; }
}

enum class Action { state, stop, button, axis, key, reset };
napi_value session(napi_env env, napi_callback_info info) {
  try {
    size_t argc = 3;
    napi_value args[3];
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
    if (action == Action::state) return jsNumber(env, current ? current->phase.load() : 2);
    if (current) {
      if (action == Action::stop) current->stop();
      else if (current->phase == 1 && !current->finished) {
        current->input.enabled(current->transport, true);
        if (action == Action::reset) current->input.reset(current->transport);
        if (argc == 3 && action == Action::axis) {
          double axis;
          check(napi_get_value_double(env, args[2], &axis));
          current->input.axis(current->transport, 0, string(env, args[1], 32), axis);
        }
        if (argc == 3 && (action == Action::button || action == Action::key)) {
          bool down;
          check(napi_get_value_bool(env, args[2], &down));
          if (action == Action::button) current->input.button(current->transport, 0, string(env, args[1], 32), down);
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

napi_value registerModule(napi_env env, napi_value exports) {
#define ENTRY(name, fn, code) {name, nullptr, fn, nullptr, nullptr, nullptr, napi_default, reinterpret_cast<void*>(uintptr_t(code))}
  const napi_property_descriptor methods[] = {
      ENTRY("inspect", submit, Operation::inspect), ENTRY("pair", submit, Operation::pair),
      ENTRY("games", submit, Operation::games), ENTRY("forget", submit, Operation::forget),
      ENTRY("start", submit, Operation::start), ENTRY("state", session, Action::state),
      ENTRY("stop", session, Action::stop), ENTRY("button", session, Action::button),
      ENTRY("axis", session, Action::axis), ENTRY("key", session, Action::key),
      ENTRY("reset", session, Action::reset), ENTRY("pin", pin, 0)};
#undef ENTRY
  napi_define_properties(env, exports, std::size(methods), methods);
  return exports;
}
napi_module module = {1, 0, nullptr, registerModule, "pleazyng_games", nullptr, {0}};
__attribute__((constructor)) void registerGames() { napi_module_register(&module); }
}
