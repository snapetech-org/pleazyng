// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdint>

namespace plezy::moonlight {
// Host effects persist until replaced. Physical effects use renewable short
// leases, so process loss or input ownership loss cannot leave a motor running.
struct ControllerFeedback {
  using Clock = std::chrono::steady_clock;
  using Time = Clock::time_point;
  bool enabled = false;
  unsigned dirty = 0;
  std::array<uint16_t, 4> motors{};
  std::array<uint16_t, 2> rates{};  // Accelerometer, gyroscope.
  std::array<Time, 2> motionAt{};
  Time renewed{};

  void ownership(bool value) {
    enabled = value;
    motors.fill(0);
    dirty = value ? 7 : 0;
    renewed = {};
    motionAt = {};
  }
  void rumble(unsigned pair, uint16_t low, uint16_t high) {
    if (!enabled || pair > 1) return;
    motors[2 * pair] = low;
    motors[2 * pair + 1] = high;
    dirty |= 1u << pair;
  }
  void motionRate(unsigned sensor, uint16_t hz) {
    if (sensor > 1) return;
    rates[sensor] = std::min<uint16_t>(hz, 50);
    motionAt[sensor] = {};
    dirty |= 4;
  }
  std::array<int64_t, 8> take(Time now = Clock::now()) {
    if (!enabled) return {};
    if (now - renewed >= std::chrono::milliseconds(500)) {
      for (unsigned pair = 0; pair < 2; ++pair)
        if (motors[2 * pair] || motors[2 * pair + 1]) dirty |= 1u << pair;
      renewed = now;
    }
    std::array<int64_t, 8> result{int64_t(dirty), motors[0], motors[1], motors[0] || motors[1] ? 750 : 0,
                                motors[2], motors[3], motors[2] || motors[3] ? 750 : 0,
                                rates[0] || rates[1] ? 1 : 0};
    dirty = 0;
    return result;
  }
  // The shared input API supplies rad/s and m/s². Moonlight uses deg/s and
  // m/s², both in SDL axes. Report only sensors requested by the host.
  unsigned motion(const std::array<double, 6>& values, std::array<float, 6>& output, Time now = Clock::now()) {
    if (!enabled) return 0;
    for (double value : values) if (!std::isfinite(value)) return 0;
    unsigned ready = 0;
    for (unsigned sensor = 0; sensor < 2; ++sensor) {
      if (!rates[sensor] || (motionAt[sensor] != Time{} &&
          now - motionAt[sensor] < std::chrono::microseconds(1000000 / rates[sensor]))) continue;
      motionAt[sensor] = now;
      ready |= 1u << sensor;
      const unsigned offset = sensor == 0 ? 3 : 0;
      for (unsigned axis = offset; axis < offset + 3; ++axis) {
        const auto limit = sensor == 0 ? 19.6133 : 34.90659;
        const auto scale = sensor == 0 ? 1.0 : 57.29577951308232;
        output[axis] = float(std::clamp(values[axis], -limit, limit) * scale);
      }
    }
    return ready;
  }
};
}  // namespace plezy::moonlight
