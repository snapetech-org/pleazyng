// SPDX-License-Identifier: GPL-3.0-or-later
#include "harmony_gamepads.h"

#include <GameControllerKit/game_device.h>
#include <GameControllerKit/game_pad.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <string>

namespace pleazy::harmony {
namespace {
std::mutex lifecycle, mutex;
Gamepads* owner = nullptr;
Gamepads::Callbacks callbacks;
std::map<std::string, int64_t> devices;
unsigned seatCount = 0;
int64_t registeredAt = 0;
using Text = std::unique_ptr<char, decltype(&std::free)>;

int64_t device(const char* name) {
  if (!owner || !name || !*name || std::strlen(name) > 256) return 0;
  if (const auto found = devices.find(name); found != devices.end()) return found->second;
  if (devices.size() >= seatCount) return 0;
  for (unsigned id = 1; id <= seatCount; ++id) {
    if (std::none_of(devices.begin(), devices.end(), [id](const auto& entry) { return entry.second == id; })) {
      devices.emplace(name, id);
      return id;
    }
  }
  return 0;
}

template <unsigned Index>
void button(const GamePad_ButtonEvent* event) {
  try {
    constexpr const char* names[] = {"a", "b", "x", "y", "start", "guide", "leftBumper", "rightBumper",
        "leftTrigger", "rightTrigger", "leftStick", "rightStick", "dpadUp", "dpadDown", "dpadLeft", "dpadRight"};
    char* raw = nullptr;
    const auto status = OH_GamePad_ButtonEvent_GetDeviceId(event, &raw);
    Text name(raw, std::free);
    GamePad_Button_ActionType action;
    int64_t actionTime = 0;
    if (status != GAME_CONTROLLER_SUCCESS ||
        OH_GamePad_ButtonEvent_GetButtonAction(event, &action) != GAME_CONTROLLER_SUCCESS ||
        OH_GamePad_ButtonEvent_GetActionTime(event, &actionTime) != GAME_CONTROLLER_SUCCESS ||
        (action != DOWN && action != UP)) return;
    std::lock_guard lock(mutex);
    // The native monitor has no callback context. A callback already queued
    // for a retired registration must not deliver input to its replacement.
    // GameControllerKit reports Unix milliseconds, including on axis events.
    if (actionTime <= registeredAt) return;
    const auto id = device(name.get());
    if (id && callbacks.button) callbacks.button(id, names[Index], action == DOWN);
  } catch (...) {}
}

void axis(const GamePad_AxisEvent* event) {
  try {
    char* raw = nullptr;
    const auto status = OH_GamePad_AxisEvent_GetDeviceId(event, &raw);
    Text name(raw, std::free);
    GamePad_AxisSourceType source;
    int64_t actionTime = 0;
    if (status != GAME_CONTROLLER_SUCCESS ||
        OH_GamePad_AxisEvent_GetAxisSourceType(event, &source) != GAME_CONTROLLER_SUCCESS ||
        OH_GamePad_AxisEvent_GetActionTime(event, &actionTime) != GAME_CONTROLLER_SUCCESS) return;
    double x = 0, y = 0;
    GameController_ErrorCode xStatus, yStatus = GAME_CONTROLLER_SUCCESS;
    switch (source) {
      case LEFT_THUMBSTICK:
        xStatus = OH_GamePad_AxisEvent_GetXAxisValue(event, &x);
        yStatus = OH_GamePad_AxisEvent_GetYAxisValue(event, &y);
        break;
      case RIGHT_THUMBSTICK:
        xStatus = OH_GamePad_AxisEvent_GetZAxisValue(event, &x);
        yStatus = OH_GamePad_AxisEvent_GetRZAxisValue(event, &y);
        break;
      case DPAD:
        xStatus = OH_GamePad_AxisEvent_GetHatXAxisValue(event, &x);
        yStatus = OH_GamePad_AxisEvent_GetHatYAxisValue(event, &y);
        break;
      case LEFT_TRIGGER: xStatus = OH_GamePad_AxisEvent_GetBrakeAxisValue(event, &x); break;
      case RIGHT_TRIGGER: xStatus = OH_GamePad_AxisEvent_GetGasAxisValue(event, &x); break;
      default: return;
    }
    if (xStatus != GAME_CONTROLLER_SUCCESS || yStatus != GAME_CONTROLLER_SUCCESS ||
        !std::isfinite(x) || !std::isfinite(y)) return;
    std::lock_guard lock(mutex);
    if (actionTime <= registeredAt) return;
    const auto id = device(name.get());
    if (!id) return;
    if (source == DPAD) {
      if (callbacks.button) {
        callbacks.button(id, "dpadLeft", x < -.5);
        callbacks.button(id, "dpadRight", x > .5);
        callbacks.button(id, "dpadUp", y < -.5);
        callbacks.button(id, "dpadDown", y > .5);
      }
    } else if (callbacks.axis) {
      if (source == LEFT_THUMBSTICK || source == RIGHT_THUMBSTICK) {
        callbacks.axis(id, source == LEFT_THUMBSTICK ? "leftStickX" : "rightStickX", std::clamp(x, -1.0, 1.0));
        callbacks.axis(id, source == LEFT_THUMBSTICK ? "leftStickY" : "rightStickY", std::clamp(y, -1.0, 1.0));
      } else {
        callbacks.axis(id, source == LEFT_TRIGGER ? "leftTrigger" : "rightTrigger", std::clamp(x, 0.0, 1.0));
      }
    }
  } catch (...) {}
}

void changed(const GameDevice_DeviceEvent* event) {
  try {
    GameDevice_StatusChangedType status;
    if (OH_GameDevice_DeviceEvent_GetChangedType(event, &status) != GAME_CONTROLLER_SUCCESS || status != OFFLINE)
      return;
    GameDevice_DeviceInfo* info = nullptr;
    const auto infoStatus = OH_GameDevice_DeviceEvent_GetDeviceInfo(event, &info);
    char* raw = nullptr;
    const auto idStatus = infoStatus == GAME_CONTROLLER_SUCCESS
        ? OH_GameDevice_DeviceInfo_GetDeviceId(info, &raw) : infoStatus;
    if (info) OH_GameDevice_DestroyDeviceInfo(&info);
    Text name(raw, std::free);
    if (idStatus != GAME_CONTROLLER_SUCCESS || !name) return;
    std::lock_guard lock(mutex);
    const auto found = devices.find(name.get());
    if (found == devices.end()) return;
    if (owner && callbacks.disconnect) callbacks.disconnect(found->second);
    devices.erase(found);
  } catch (...) {}
}

struct ButtonMonitor {
  GameController_ErrorCode (*start)(GamePad_ButtonInputMonitorCallback);
  GameController_ErrorCode (*stop)();
  GamePad_ButtonInputMonitorCallback callback;
};
#define BUTTON(Name, Index) {OH_GamePad_##Name##_RegisterButtonInputMonitor, OH_GamePad_##Name##_UnregisterButtonInputMonitor, button<Index>}
const ButtonMonitor buttons[] = {
    BUTTON(ButtonA, 0), BUTTON(ButtonB, 1), BUTTON(ButtonX, 2), BUTTON(ButtonY, 3),
    BUTTON(ButtonMenu, 4), BUTTON(ButtonHome, 5), BUTTON(LeftShoulder, 6), BUTTON(RightShoulder, 7),
    BUTTON(LeftTrigger, 8), BUTTON(RightTrigger, 9), BUTTON(LeftThumbstick, 10), BUTTON(RightThumbstick, 11),
    BUTTON(Dpad_UpButton, 12), BUTTON(Dpad_DownButton, 13), BUTTON(Dpad_LeftButton, 14), BUTTON(Dpad_RightButton, 15)};
#undef BUTTON
struct AxisMonitor {
  GameController_ErrorCode (*start)(GamePad_AxisInputMonitorCallback);
  GameController_ErrorCode (*stop)();
};
#define AXIS(Name) {OH_GamePad_##Name##_RegisterAxisInputMonitor, OH_GamePad_##Name##_UnregisterAxisInputMonitor}
const AxisMonitor axes[] = {AXIS(LeftThumbstick), AXIS(RightThumbstick), AXIS(Dpad), AXIS(LeftTrigger), AXIS(RightTrigger)};
#undef AXIS

void unregister(Gamepads* source) {
  {
    std::lock_guard lock(mutex);
    if (owner != source) return;
    owner = nullptr;
    callbacks = {};
    devices.clear();
  }
  for (const auto& monitor : axes) monitor.stop();
  for (const auto& monitor : buttons) monitor.stop();
  OH_GameDevice_UnregisterDeviceMonitor();
}
}

bool Gamepads::available() {
  GameDevice_AllDeviceInfos* info = nullptr;
  const auto status = OH_GameDevice_GetAllDeviceInfos(&info);
  if (info) OH_GameDevice_DestroyAllDeviceInfos(&info);
  return status == GAME_CONTROLLER_SUCCESS;
}

Gamepads::Gamepads(unsigned seats, Callbacks target) {
  std::lock_guard life(lifecycle);
  {
    std::lock_guard lock(mutex);
    if (owner) return;
    owner = this;
    callbacks = std::move(target);
    seatCount = std::clamp(seats, 1u, 4u);
    registeredAt = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::system_clock::now().time_since_epoch()).count();
  }
  bool registered = OH_GameDevice_RegisterDeviceMonitor(changed) == GAME_CONTROLLER_SUCCESS;
  for (const auto& monitor : buttons) registered = monitor.start(monitor.callback) == GAME_CONTROLLER_SUCCESS && registered;
  for (const auto& monitor : axes) registered = monitor.start(axis) == GAME_CONTROLLER_SUCCESS && registered;
  if (!registered) unregister(this);
  ready_ = registered;
}
Gamepads::~Gamepads() { stop(); }
void Gamepads::stop() {
  if (stopped_.exchange(true)) return;
  ready_ = false;
  std::lock_guard life(lifecycle);
  unregister(this);
}
}
