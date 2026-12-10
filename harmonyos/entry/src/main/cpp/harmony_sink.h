// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "transport.h"
#include "steam_h26x.h"

#include <deque>
#include <functional>
#include <native_window/external_window.h>
#include <multimedia/player_framework/native_avcodec_videodecoder.h>
#include <ohaudio/native_audiorenderer.h>
#include <ohaudio/native_audiostreambuilder.h>
#include <thread>

namespace pleazy::harmony {
class Sink final : public plezy::steam::Sink {
 public:
  Sink(uint64_t surface, plezy::steam::Runtime& transport, bool hdr10, std::function<void()> firstFrame);
  ~Sink() override;
  static bool hardwareVideo(int codec, int width, int height, int fps);
  static bool hardwareHdr10(int width, int height, int fps);
  bool video(int codec, int width, int height, const uint8_t*, size_t) override;
  bool frame(const uint8_t*, size_t, uint32_t, bool) override;
  bool audio(int channels, int rate) override;
  void audioUnavailable() override;
  void samples(const int16_t*, size_t) override;
  void frameComplete(uint32_t id, bool shown);
  bool failed() const { return failed_; }
  bool audioFailed() const { return audioFailed_; }
 private:
  struct Buffer { uint32_t index; OH_AVBuffer* data; };
  struct Packet { std::vector<uint8_t> bytes; uint32_t frame; bool key; };
  static void onError(OH_AVCodec*, int32_t, void*);
  static void onFormat(OH_AVCodec*, OH_AVFormat*, void*);
  static void onInput(OH_AVCodec*, uint32_t, OH_AVBuffer*, void*);
  static void onOutput(OH_AVCodec*, uint32_t, OH_AVBuffer*, void*);
  static int32_t audioCallback(OH_AudioRenderer*, void*, void*, int32_t);
  void feed();
  void failedStream();

  const uint64_t surface_;
  const bool requestHdr10_;
  const std::function<void()> firstFrame_;
  plezy::steam::Runtime& transport_;
  plezy::steam::H26xParser parser_;
  int videoCodec_ = 0;
  std::vector<uint8_t> av1Config_;
  OHNativeWindow* window_ = nullptr;
  OH_AVCodec* decoder_ = nullptr;
  OH_AudioRenderer* renderer_ = nullptr;
  std::atomic<unsigned> audioChannels_{0};
  std::atomic<bool> closing_{false}, failed_{false}, presented_{false};
  std::atomic<bool> audioFailed_{false};
  std::atomic<bool> verifyHdr10_{false}, verifiedHdr10_{false};
  std::mutex videoLock_, audioLock_;
  std::condition_variable ready_;
  std::deque<Buffer> buffers_;
  std::deque<Packet> packets_;
  std::deque<int16_t> audio_;
  std::thread worker_;
};
}
