// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "steam_runtime.h"
#include "controller_feedback.h"
#include <opus_multistream.h>

namespace plezy::moonlight {
struct Launch {
  std::string address, version, gfeVersion, rtsp;
  int serverCodecs = 1;
  bool hevc = false;
  std::array<uint8_t, 16> key{}, iv{};
  steam::StreamOptions options;
  ~Launch() { volatile uint8_t* p = key.data(); for (size_t i = 0; i < key.size(); ++i) p[i] = 0; }
};

// Moonlight Common C is process-global. A lease covers setup, callbacks,
// cancellation and teardown, including callbacks on its decoder threads.
class Transport {
 public:
  int run(const Launch&, std::shared_ptr<steam::Sink>);
  void cancel();
  bool connected();
  void frameComplete(uint32_t, bool presented);
  steam::StreamMetrics metrics();
  void padSeat(unsigned seat, const std::array<int16_t, 6>&, uint32_t buttons);
  void key(uint32_t usage, bool down);
  void mouse(float x, float y, int button, bool down);
  void mouseWheel(int direction);
  bool text(const std::string&);
  void muteMicrophone() {}
  void controllerFeedbackEnabled(bool);
  void resetControllerFeedback(unsigned);
  std::array<int64_t, 8> controllerFeedback(unsigned);
  bool controllerMotion(unsigned, const std::array<double, 6>&);
  bool controllerMapping(unsigned, const std::vector<int64_t>&);

 private:
  std::mutex life_, lock_;
  std::condition_variable changed_;
  bool cancelled_ = false, started_ = false, pending_ = false, presented_ = false, ended_ = false, needKey_ = true;
  int connectionError_ = -1;
  int setupFailure_ = 0;  // Preserve media setup failures for codec/audio recovery.
  unsigned seatCount_ = 1;
  bool motionController_ = false;
  unsigned arrived_ = 0;
  std::array<ControllerFeedback, 4> feedback_{};
  std::array<steam::ControllerMapping, 4> mappings_{};
  steam::StreamMetrics metrics_{};
  std::shared_ptr<steam::Sink> sink_;
  OpusMSDecoder* decoder_ = nullptr;
  int samples_ = 0;
  int channels_ = 0, videoFormats_ = 0, maxWidth_ = 0, maxHeight_ = 0;
  std::vector<int16_t> pcm_;
  uint32_t frame_ = 0;
};
}
