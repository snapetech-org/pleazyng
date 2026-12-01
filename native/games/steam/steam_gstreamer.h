// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <functional>

#include "steam_pixels.h"
#include "steam_p010.h"
#include "steam_runtime.h"

namespace plezy::steam {
// A dedicated games decoder. No media-library player, file URI, external
// process or user-provided pipeline is involved. All queues are bounded.
class GStreamerSink final : public Sink {
 public:
  using Present = std::function<bool(DecodedPixels&&)>;
  using PresentHdr = std::function<bool(P010Frame&&)>;
  using Complete = std::function<void(uint32_t, bool)>;
  using Failed = std::function<void(bool audio)>;
  GStreamerSink(Present, Complete, Failed, bool testAudio = false, PresentHdr = {});
  ~GStreamerSink() override;
  static bool supported(bool hevc = false);
  static bool supportsCodec(int codec);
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
