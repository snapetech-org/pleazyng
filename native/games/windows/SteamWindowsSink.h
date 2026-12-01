// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <functional>

#include "steam_pixels.h"
#include "steam_p010.h"
#include "steam_runtime.h"

namespace plezy::steam {
// Media Foundation receiver with SDR RGBA textures and bounded P010 native-plane output.
class WindowsSink final : public Sink {
 public:
  using Present = std::function<bool(DecodedPixels&&)>;
  using PresentHdr = std::function<bool(P010Frame&&)>;
  using Complete = std::function<void(uint32_t, bool)>;
  using Failed = std::function<void(bool audio)>;
  WindowsSink(Present, Complete, Failed, int fps = 60, PresentHdr = {});
  ~WindowsSink() override;
  static bool supported(bool hevc = false);
  static bool supportsCodec(int codec);
  static bool supportsHevcHdr10();
  bool video(int, int, int, const uint8_t*, size_t) override;
  bool frame(const uint8_t*, size_t, uint32_t, bool) override;
  bool audio(int, int) override;
  void audioUnavailable() override;
  void samples(const int16_t*, size_t) override;
  void volume(bool enabled);
  bool hardwareVideo() const;
  void enableHevcHdr10(bool);
  void close();

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};
}  // namespace plezy::steam
