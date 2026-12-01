// SPDX-License-Identifier: GPL-3.0-or-later
#include "gamepads.h"

#include <SDL2/SDL.h>
#include <dlfcn.h>
#include <algorithm>
#include <chrono>

namespace plezy::webos {
namespace {
struct Sdl {
  void* lib = dlopen("libSDL2-2.0.so.0", RTLD_NOW | RTLD_LOCAL);
  template <typename T> T load(const char* name) {
    return lib ? reinterpret_cast<T>(dlsym(lib, name)) : nullptr;
  }
#define GAMEPAD_FN(name) decltype(&SDL_##name) name = load<decltype(&SDL_##name)>("SDL_" #name)
  GAMEPAD_FN(SetHint);
  GAMEPAD_FN(InitSubSystem);
  GAMEPAD_FN(QuitSubSystem);
  GAMEPAD_FN(GameControllerUpdate);
  GAMEPAD_FN(NumJoysticks);
  GAMEPAD_FN(JoystickGetDeviceInstanceID);
  GAMEPAD_FN(IsGameController);
  GAMEPAD_FN(GameControllerOpen);
  GAMEPAD_FN(GameControllerClose);
  GAMEPAD_FN(GameControllerGetAttached);
  GAMEPAD_FN(GameControllerGetButton);
  GAMEPAD_FN(GameControllerGetAxis);
#undef GAMEPAD_FN
  bool available() const {
    return InitSubSystem && QuitSubSystem && GameControllerUpdate && NumJoysticks && JoystickGetDeviceInstanceID &&
           IsGameController && GameControllerOpen && GameControllerClose && GameControllerGetAttached &&
           GameControllerGetButton && GameControllerGetAxis;
  }
  ~Sdl() { if (lib) dlclose(lib); }
};
struct Pad {
  SDL_GameController* controller = nullptr;
  SDL_JoystickID id = -1;
  std::array<int16_t, 6> axes{};
  uint32_t buttons = 0;
};
}

Gamepads::Gamepads(unsigned count, Report report)
    : count_(std::clamp(count, 1u, 4u)), report_(std::move(report)), worker_(&Gamepads::poll, this) {}
Gamepads::~Gamepads() {
  running_ = false;
  worker_.join();
}
void Gamepads::poll() {
  Sdl sdl;
  if (!sdl.available()) return;
  if (sdl.SetHint) sdl.SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
  if (sdl.InitSubSystem(SDL_INIT_GAMECONTROLLER) != 0) return;
  std::array<Pad, 4> pads{};
  constexpr SDL_GameControllerButton buttons[] = {
      SDL_CONTROLLER_BUTTON_A, SDL_CONTROLLER_BUTTON_B, SDL_CONTROLLER_BUTTON_X, SDL_CONTROLLER_BUTTON_Y,
      SDL_CONTROLLER_BUTTON_BACK, SDL_CONTROLLER_BUTTON_GUIDE, SDL_CONTROLLER_BUTTON_START,
      SDL_CONTROLLER_BUTTON_LEFTSTICK, SDL_CONTROLLER_BUTTON_RIGHTSTICK, SDL_CONTROLLER_BUTTON_LEFTSHOULDER,
      SDL_CONTROLLER_BUTTON_RIGHTSHOULDER, SDL_CONTROLLER_BUTTON_DPAD_UP, SDL_CONTROLLER_BUTTON_DPAD_DOWN,
      SDL_CONTROLLER_BUTTON_DPAD_LEFT, SDL_CONTROLLER_BUTTON_DPAD_RIGHT,
  };
  bool hadInput = false;
  unsigned discover = 0;
  while (running_) {
    const bool enabled = enabled_;
    sdl.GameControllerUpdate();
    if (enabled && (discover++ % 25 == 0 || !hadInput)) {
      for (int device = 0, devices = sdl.NumJoysticks(); device < devices; ++device) {
        const auto id = sdl.JoystickGetDeviceInstanceID(device);
        if (id < 0 || !sdl.IsGameController(device) ||
            std::any_of(pads.begin(), pads.end(), [id](const Pad& pad) { return pad.id == id; })) continue;
        auto seat = std::find_if(pads.begin(), pads.begin() + count_, [](const Pad& pad) { return !pad.controller; });
        if (seat != pads.begin() + count_) {
          if (auto* controller = sdl.GameControllerOpen(device)) *seat = Pad{controller, id};
        }
      }
    }
    for (unsigned seat = 0; seat < count_; ++seat) {
      auto& pad = pads[seat];
      if (!pad.controller) continue;
      if (!sdl.GameControllerGetAttached(pad.controller)) {
        report_(seat, {}, 0);
        sdl.GameControllerClose(pad.controller);
        pad = {};
        continue;
      }
      if (!enabled) {
        if (hadInput) report_(seat, {}, 0);
        continue;
      }
      uint32_t mask = 0;
      for (unsigned i = 0; i < std::size(buttons); ++i)
        if (sdl.GameControllerGetButton(pad.controller, buttons[i])) mask |= 1u << i;
      std::array<int16_t, 6> axes;
      for (unsigned i = 0; i < axes.size(); ++i)
        axes[i] = sdl.GameControllerGetAxis(pad.controller, static_cast<SDL_GameControllerAxis>(i));
      if (!hadInput || mask != pad.buttons || axes != pad.axes) {
        pad.axes = axes;
        pad.buttons = mask;
        report_(seat, axes, mask);
      }
    }
    hadInput = enabled;
    std::this_thread::sleep_for(std::chrono::milliseconds(8));
  }
  for (const auto& pad : pads) if (pad.controller) sdl.GameControllerClose(pad.controller);
  sdl.QuitSubSystem(SDL_INIT_GAMECONTROLLER);
}
}
