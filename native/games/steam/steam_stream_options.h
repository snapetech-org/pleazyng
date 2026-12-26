// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

namespace plezy::steam {
struct StreamOptions {
  int width = 1920, height = 1080, fps = 60, bitrateKbps = 30000;
  int controllerCount = 1;
  int audioChannels = 2;
  bool hdr10 = false;  // Actual qualified native output, not merely a preference.
  bool motionController = false;  // Explicit PS4-compatible virtual profile; Xbox remains the default.
  bool microphone = true;  // Native capture availability; consent is separate.
  bool controllerOnly = false;  // Receive controller input without video or audio.
  bool hevcHdr10 = false;  // Qualified conventional HEVC HDR output.
  bool av1 = false;  // Qualified AV1 decoder.
  // Current request bounds, not the decoder's theoretical limits.
  bool valid() const {
    return width >= 640 && width <= 3840 && height >= 360 && height <= 2160 && width % 2 == 0 && height % 2 == 0 &&
           fps >= 15 && fps <= 120 && bitrateKbps >= 1000 && bitrateKbps <= 100000 && controllerCount >= 1 &&
           controllerCount <= 4 && (audioChannels == 2 || audioChannels == 4 || audioChannels == 6 || audioChannels == 8);
  }
};

// Feature state carried between bounded connection attempts. AV1 is not tried
// while HEVC HDR is requested, so a failed HDR output mode must leave AV1
// available for the next negotiation.
struct StreamCodecRetryState {
  bool hevc = false;
  bool hevcHdr10 = false;
  bool av1 = false;

  void hevcHdrFailure() noexcept { hevcHdr10 = false; }
  void hevcFailure() noexcept {
    hevc = false;
    hevcHdr10 = false;
  }
  void av1Failure() noexcept { av1 = false; }
};
}  // namespace plezy::steam
