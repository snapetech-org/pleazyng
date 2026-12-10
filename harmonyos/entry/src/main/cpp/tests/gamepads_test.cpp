// SPDX-License-Identifier: GPL-3.0-or-later
#include "../harmony_gamepads.h"
#include <GameControllerKit/game_device.h>
#include <GameControllerKit/game_pad.h>

#include <cassert>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <map>
#include <string>
#include <tuple>
#include <thread>
#include <vector>

int64_t eventTime() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
      std::chrono::system_clock::now().time_since_epoch()).count() + 1;
}
struct GamePad_ButtonEvent {
  std::string device; GamePad_Button_ActionType action; int64_t time = eventTime();
};
struct GamePad_AxisEvent {
  std::string device; GamePad_AxisSourceType source; double x, y; int64_t time = eventTime();
};
struct GameDevice_DeviceEvent { std::string device; GameDevice_StatusChangedType status; };
struct GameDevice_DeviceInfo { std::string device; };
struct GameDevice_AllDeviceInfos {};

namespace {
std::map<std::string, GamePad_ButtonInputMonitorCallback> buttons;
std::map<std::string, GamePad_AxisInputMonitorCallback> axes;
GameDevice_DeviceMonitorCallback changed;
bool reject = false;
}

extern "C" {
#define BUTTON(Name) \
GameController_ErrorCode OH_GamePad_##Name##_RegisterButtonInputMonitor(GamePad_ButtonInputMonitorCallback callback) { \
  buttons[#Name] = callback; return reject ? GAME_CONTROLLER_MULTIMODAL_INPUT_ERROR : GAME_CONTROLLER_SUCCESS; } \
GameController_ErrorCode OH_GamePad_##Name##_UnregisterButtonInputMonitor() { buttons.erase(#Name); return GAME_CONTROLLER_SUCCESS; }
BUTTON(ButtonA) BUTTON(ButtonB) BUTTON(ButtonX) BUTTON(ButtonY) BUTTON(ButtonMenu) BUTTON(ButtonHome)
BUTTON(LeftShoulder) BUTTON(RightShoulder) BUTTON(LeftTrigger) BUTTON(RightTrigger)
BUTTON(LeftThumbstick) BUTTON(RightThumbstick) BUTTON(Dpad_UpButton) BUTTON(Dpad_DownButton)
BUTTON(Dpad_LeftButton) BUTTON(Dpad_RightButton)
#undef BUTTON
#define AXIS(Name) \
GameController_ErrorCode OH_GamePad_##Name##_RegisterAxisInputMonitor(GamePad_AxisInputMonitorCallback callback) { \
  axes[#Name] = callback; return GAME_CONTROLLER_SUCCESS; } \
GameController_ErrorCode OH_GamePad_##Name##_UnregisterAxisInputMonitor() { axes.erase(#Name); return GAME_CONTROLLER_SUCCESS; }
AXIS(LeftThumbstick) AXIS(RightThumbstick) AXIS(Dpad) AXIS(LeftTrigger) AXIS(RightTrigger)
#undef AXIS
GameController_ErrorCode OH_GamePad_ButtonEvent_GetDeviceId(const GamePad_ButtonEvent* event, char** id) {
  *id = strdup(event->device.c_str()); return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GamePad_ButtonEvent_GetButtonAction(const GamePad_ButtonEvent* event, GamePad_Button_ActionType* action) {
  *action = event->action; return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GamePad_ButtonEvent_GetActionTime(const GamePad_ButtonEvent* event, int64_t* time) {
  *time = event->time; return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GamePad_AxisEvent_GetDeviceId(const GamePad_AxisEvent* event, char** id) {
  *id = strdup(event->device.c_str()); return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GamePad_AxisEvent_GetAxisSourceType(const GamePad_AxisEvent* event, GamePad_AxisSourceType* source) {
  *source = event->source; return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GamePad_AxisEvent_GetActionTime(const GamePad_AxisEvent* event, int64_t* time) {
  *time = event->time; return GAME_CONTROLLER_SUCCESS;
}
#define VALUE(Name, Field) \
GameController_ErrorCode OH_GamePad_AxisEvent_Get##Name##AxisValue(const GamePad_AxisEvent* event, double* value) { \
  *value = event->Field; return GAME_CONTROLLER_SUCCESS; }
VALUE(X, x) VALUE(Y, y) VALUE(Z, x) VALUE(RZ, y) VALUE(HatX, x) VALUE(HatY, y) VALUE(Brake, x) VALUE(Gas, x)
#undef VALUE
GameController_ErrorCode OH_GameDevice_RegisterDeviceMonitor(GameDevice_DeviceMonitorCallback callback) {
  changed = callback; return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GameDevice_UnregisterDeviceMonitor() { changed = nullptr; return GAME_CONTROLLER_SUCCESS; }
GameController_ErrorCode OH_GameDevice_DeviceEvent_GetChangedType(const GameDevice_DeviceEvent* event, GameDevice_StatusChangedType* status) {
  *status = event->status; return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GameDevice_DeviceEvent_GetDeviceInfo(const GameDevice_DeviceEvent* event, GameDevice_DeviceInfo** info) {
  *info = new GameDevice_DeviceInfo{event->device}; return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GameDevice_DeviceInfo_GetDeviceId(const GameDevice_DeviceInfo* info, char** id) {
  *id = strdup(info->device.c_str()); return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GameDevice_DestroyDeviceInfo(GameDevice_DeviceInfo** info) {
  delete *info; *info = nullptr; return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GameDevice_GetAllDeviceInfos(GameDevice_AllDeviceInfos** info) {
  *info = new GameDevice_AllDeviceInfos; return GAME_CONTROLLER_SUCCESS;
}
GameController_ErrorCode OH_GameDevice_DestroyAllDeviceInfos(GameDevice_AllDeviceInfos** info) {
  delete *info; *info = nullptr; return GAME_CONTROLLER_SUCCESS;
}
}

int main() {
  using pleazy::harmony::Gamepads;
  assert(Gamepads::available());
  std::vector<std::tuple<int64_t, std::string, bool>> presses;
  std::vector<std::tuple<int64_t, std::string, double>> movement;
  std::vector<int64_t> removed;
  Gamepads pads(4, {
      [&](int64_t id, const char* name, bool down) { presses.emplace_back(id, name, down); },
      [&](int64_t id, const char* name, double value) { movement.emplace_back(id, name, value); },
      [&](int64_t id) { removed.push_back(id); }});
  assert(pads.ready() && buttons.size() == 16 && axes.size() == 5 && changed);
  for (int i = 0; i < 5; ++i) {
    const GamePad_ButtonEvent event{"pad" + std::to_string(i), DOWN};
    buttons.at("ButtonA")(&event);
  }
  assert(presses.size() == 4);
  for (int i = 0; i < 4; ++i) assert(presses[i] == std::make_tuple(int64_t(i + 1), std::string("a"), true));
  const GamePad_AxisEvent stick{"pad3", RIGHT_THUMBSTICK, -.25, .75};
  axes.at("RightThumbstick")(&stick);
  assert(movement[0] == std::make_tuple(int64_t(4), std::string("rightStickX"), -.25));
  assert(movement[1] == std::make_tuple(int64_t(4), std::string("rightStickY"), .75));
  const GamePad_AxisEvent trigger{"pad0", LEFT_TRIGGER, .5, 0};
  axes.at("LeftTrigger")(&trigger);
  assert(movement.back() == std::make_tuple(int64_t(1), std::string("leftTrigger"), .5));
  const GamePad_AxisEvent invalid{"pad0", LEFT_TRIGGER, std::numeric_limits<double>::quiet_NaN(), 0};
  axes.at("LeftTrigger")(&invalid);
  assert(movement.size() == 3);
  const GameDevice_DeviceEvent offline{"pad1", OFFLINE};
  changed(&offline);
  assert(removed == std::vector<int64_t>{2});
  const GamePad_ButtonEvent reconnected{"pad4", DOWN};
  buttons.at("ButtonB")(&reconnected);
  assert(presses.back() == std::make_tuple(int64_t(2), std::string("b"), true));
  auto late = buttons.at("ButtonA");
  auto lateAxis = axes.at("RightThumbstick");
  const auto before = presses.size();
  pads.stop();
  assert(!pads.ready());
  assert(buttons.empty() && axes.empty() && !changed);
  late(&reconnected);
  assert(presses.size() == before);
  reject = true;
  Gamepads unavailable(4, {});
  assert(!unavailable.ready() && buttons.empty() && axes.empty() && !changed);
  reject = false;
  std::this_thread::sleep_for(std::chrono::milliseconds(3));
  unsigned replacements = 0;
  Gamepads replacement(1, {
      [&](int64_t, const char*, bool) { ++replacements; },
      [&](int64_t, const char*, double) { ++replacements; }, {}});
  assert(replacement.ready());
  unavailable.stop();  // A retired owner cannot unregister its replacement.
  assert(!buttons.empty() && changed);
  late(&reconnected);
  lateAxis(&stick);
  assert(replacements == 0);  // Queued input from the previous session is ignored.
  const GamePad_ButtonEvent fresh{"pad0", DOWN};
  buttons.at("ButtonA")(&fresh);
  assert(replacements == 1);
}
