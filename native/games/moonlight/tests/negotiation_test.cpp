// SPDX-License-Identifier: GPL-3.0-or-later
#include "../stream_negotiation.h"
#include "../controller_feedback.h"

#include <cassert>
#include <limits>

int main() {
  using namespace plezy::moonlight;
  const int host = SCM_H264 | SCM_HEVC | SCM_HEVC_MAIN10 | SCM_AV1_MAIN8 | SCM_AV1_MAIN10;
  assert(videoFormats(host, false, false, false) == VIDEO_FORMAT_H264);
  assert(videoFormats(host, true, true, false) == (VIDEO_FORMAT_H264 | VIDEO_FORMAT_H265 | VIDEO_FORMAT_AV1_MAIN8));
  assert(videoFormats(host, true, true, true) == (VIDEO_FORMAT_H264 | VIDEO_FORMAT_H265 | VIDEO_FORMAT_H265_MAIN10));
  assert(videoFormats(SCM_H264, true, true, true) == VIDEO_FORMAT_H264);
  assert(videoFormats(SCM_AV1_MAIN8, false, true, false) == VIDEO_FORMAT_AV1_MAIN8);
  assert(videoFormats(SCM_AV1_MAIN10, true, true, true) == 0);  // No unsupported AV1 HDR claim.
  assert(audioConfiguration(3) == 0);
  assert(SURROUNDAUDIOINFO_FROM_AUDIO_CONFIGURATION(audioConfiguration(2)) == 196610);
  assert(SURROUNDAUDIOINFO_FROM_AUDIO_CONFIGURATION(audioConfiguration(6)) == 4128774);
  assert(SURROUNDAUDIOINFO_FROM_AUDIO_CONFIGURATION(audioConfiguration(8)) == 104792072);

  OPUS_MULTISTREAM_CONFIGURATION surround{48000, 6, 4, 2, 240, {0, 4, 1, 5, 2, 3}};
  assert(validAudioConfiguration(surround));
  surround.mapping[5] = 2;
  assert(!validAudioConfiguration(surround));  // Duplicate speakers are not a valid layout.
  surround.mapping[5] = 3;
  surround.samplesPerFrame = 5761;
  assert(!validAudioConfiguration(surround));

  ControllerFeedback feedback;
  auto now = ControllerFeedback::Time{} + std::chrono::seconds(10);
  feedback.rumble(0, 1000, 2000);
  assert(feedback.take(now) == (std::array<int64_t, 8>{}));
  feedback.ownership(true);
  feedback.rumble(0, 1000, 2000);
  auto effects = feedback.take(now);
  assert(effects[0] == 7 && effects[1] == 1000 && effects[2] == 2000 && effects[3] == 750);
  assert(feedback.take(now + std::chrono::milliseconds(20))[0] == 0);
  assert(feedback.take(now + std::chrono::milliseconds(500))[0] == 1);  // Sustained host rumble is renewed.
  feedback.rumble(0, 0, 0);
  effects = feedback.take(now + std::chrono::milliseconds(501));
  assert(effects[0] == 1 && effects[1] == 0 && effects[2] == 0 && effects[3] == 0);

  std::array<double, 6> motion{1, 0, -1, 0, 9.80665, 0};
  std::array<float, 6> output{};
  assert(feedback.motion(motion, output, now) == 0);  // Sensors require the host's request.
  feedback.motionRate(1, 1000);
  assert(feedback.take(now)[7] == 1);
  assert(feedback.motion(motion, output, now) == 2);
  assert(std::abs(output[0] - 57.29578f) < 0.0001f);  // rad/s to deg/s.
  assert(feedback.motion(motion, output, now + std::chrono::milliseconds(5)) == 0);
  assert(feedback.motion(motion, output, now + std::chrono::milliseconds(20)) == 2);
  feedback.motionRate(0, 25);
  assert(feedback.motion(motion, output, now + std::chrono::milliseconds(21)) == 1);
  assert(std::abs(output[4] - 9.80665f) < 0.0001f);
  motion[0] = std::numeric_limits<double>::quiet_NaN();
  assert(feedback.motion(motion, output, now + std::chrono::seconds(1)) == 0);
  feedback.motionRate(0, 0);
  feedback.motionRate(1, 0);
  assert(feedback.take(now)[7] == 0);
  feedback.ownership(false);
  feedback.rumble(1, 1000, 2000);
  assert(feedback.take(now) == (std::array<int64_t, 8>{}));
}
