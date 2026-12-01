// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <deque>
#include <functional>
#include <thread>

#include "steam_runtime.h"

namespace plezy::steam {
// TV texture compatibility path. Vulkan decodes the stream and the worker
// reads back bounded SDR 4:2:0 frames for the platform renderer.
class TvPyrowaveSink final : public Sink {
 public:
  using Picture = std::function<bool(std::vector<uint8_t>, int, int, uint32_t)>;
  using Complete = std::function<void(uint32_t, bool)>;

  TvPyrowaveSink(std::shared_ptr<Sink> fallback, Picture picture, Complete complete, std::function<void()> fail)
      : fallback_(std::move(fallback)), picture_(std::move(picture)), complete_(std::move(complete)),
        fail_(std::move(fail)), worker_(&TvPyrowaveSink::decode, this) {}

  ~TvPyrowaveSink() override {
    {
      std::lock_guard lock(mutex_);
      stopped_ = true;
    }
    wake_.notify_one();
    worker_.join();
  }

  bool video(int codec, int width, int height, const uint8_t* extra, size_t size) override {
    if (codec != IHS_StreamVideoCodecPyrowave) {
      if (pyrowave_) return false;
      if (!fallback_->video(codec, width, height, extra, size)) return false;
      conventional_ = true;
      return true;
    }
    if (conventional_) return false;
    if (width < 16 || height < 16 || width > 1280 || height > 720 || (width & 1) || (height & 1) ||
        size > 65536 || (size && !extra)) return false;
    std::lock_guard lock(mutex_);
    if (pyrowave_) return width == width_ && height == height_;
    width_ = width;
    height_ = height;
    if (size) extra_.assign(extra, extra + size);
    pyrowave_ = true;
    return true;
  }

  bool frame(const uint8_t* data, size_t size, uint32_t id, bool key) override {
    if (!pyrowave_) return fallback_->frame(data, size, id, key);
    if (!data || !size || size > 4 * 1024 * 1024) return false;
    std::lock_guard lock(mutex_);
    if (failed_ || stopped_ || frames_.size() >= 2) return false;
    frames_.push_back({std::vector<uint8_t>(data, data + size), id});
    wake_.notify_one();
    return true;
  }

  bool audio(int channels, int rate) override { return fallback_->audio(channels, rate); }
  void samples(const int16_t* pcm, size_t count) override { fallback_->samples(pcm, count); }
  void audioUnavailable() override { fallback_->audioUnavailable(); }

 private:
  struct Frame { std::vector<uint8_t> bytes; uint32_t id = 0; };
  void decode() {
    try {
      PyrowaveDecoder decoder;
      bool configured = false;
      for (;;) {
        Frame frame;
        {
          std::unique_lock lock(mutex_);
          wake_.wait(lock, [&] { return stopped_ || !frames_.empty(); });
          if (stopped_) return;
          frame = std::move(frames_.front());
          frames_.pop_front();
        }
        if (!configured) {
          if (!decoder.start(width_, height_, extra_.data(), extra_.size())) break;
          configured = true;
        }
        std::vector<uint8_t> bgra;
        const auto state = decoder.decode(frame.bytes.data(), frame.bytes.size(), bgra);
        if (state == PyrowaveDecodeStatus::invalid) break;
        if (state == PyrowaveDecodeStatus::pending || !picture_(std::move(bgra), width_, height_, frame.id))
          complete_(frame.id, false);
      }
    } catch (...) {}
    // Cancellation settles this and any other outstanding runtime frame IDs.
    failed_ = true;
    fail_();
  }

  std::shared_ptr<Sink> fallback_;
  const Picture picture_;
  const Complete complete_;
  const std::function<void()> fail_;
  std::mutex mutex_;
  std::condition_variable wake_;
  std::deque<Frame> frames_;
  std::vector<uint8_t> extra_;
  int width_ = 0, height_ = 0;
  std::atomic<bool> pyrowave_{false}, failed_{false}, conventional_{false};
  bool stopped_ = false;
  std::thread worker_;
};
}  // namespace plezy::steam
