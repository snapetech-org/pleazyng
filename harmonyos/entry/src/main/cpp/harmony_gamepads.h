// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <atomic>
#include <cstdint>
#include <functional>

namespace pleazy::harmony {
// SDK21's GameControllerKit supplies device-specific buttons and axes. It has
// no physical-controller rumble or motion API; do not infer either from input.
class Gamepads {
 public:
  struct Callbacks {
    std::function<void(int64_t, const char*, bool)> button;
    std::function<void(int64_t, const char*, double)> axis;
    std::function<void(int64_t)> disconnect;
  };
  Gamepads(unsigned seats, Callbacks);
  ~Gamepads();
  static bool available();
  bool ready() const { return ready_; }
  void stop();

 private:
  std::atomic<bool> ready_{false};
  std::atomic<bool> stopped_{false};
};
}
