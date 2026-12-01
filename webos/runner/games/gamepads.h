// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <array>
#include <atomic>
#include <cstdint>
#include <functional>
#include <thread>

namespace plezy::webos {
class Gamepads {
 public:
  using Report = std::function<void(unsigned, const std::array<int16_t, 6>&, uint32_t)>;
  Gamepads(unsigned count, Report report);
  ~Gamepads();
  void enabled(bool value) { enabled_ = value; }

 private:
  void poll();
  const unsigned count_;
  const Report report_;
  std::atomic<bool> running_{true}, enabled_{false};
  std::thread worker_;
};
}
