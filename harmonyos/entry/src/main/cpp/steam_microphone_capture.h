// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "steam_runtime.h"

#include <ohaudio/native_audiocapturer.h>
#include <thread>

namespace pleazy::harmony {
class SteamMicrophoneCapture {
 public:
  explicit SteamMicrophoneCapture(plezy::steam::Runtime& runtime) : runtime_(runtime) {}
  ~SteamMicrophoneCapture();
  bool start();
  void mute();

 private:
  static int32_t read(OH_AudioCapturer*, void*, void*, int32_t);
  static int32_t interrupt(OH_AudioCapturer*, void*, OH_AudioInterrupt_ForceType, OH_AudioInterrupt_Hint);
  static int32_t error(OH_AudioCapturer*, void*, OH_AudioStream_Result);
  void run(plezy::steam::MicrophoneLease lease);
  void retire();

  plezy::steam::Runtime& runtime_;
  std::mutex mutex_;
  std::condition_variable ready_;
  std::atomic<bool> finished_{true};
  std::atomic<bool> stopping_{true};
  std::array<int16_t, 4800> pending_{};
  size_t size_ = 0;
  std::thread worker_;
};
}
