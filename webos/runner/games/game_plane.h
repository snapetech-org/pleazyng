// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "steam_runtime.h"

#include <functional>
#include <thread>

namespace plezy::webos {
class GamePlane final : public steam::Sink {
 public:
  using FrameDone = std::function<void(uint32_t, bool)>;
  GamePlane(std::string window, FrameDone done);
  ~GamePlane() override;
  static bool available();

  bool video(int codec, int width, int height, const uint8_t* extra, size_t size) override;
  bool frame(const uint8_t* bytes, size_t size, uint32_t id, bool key) override;
  bool audio(int channels, int rate) override;
  void samples(const int16_t* pcm, size_t count) override;
  void audible(bool enabled);
  void stop();
  bool failed() const { return failed_; }

 private:
  struct Packet {
    std::vector<uint8_t> bytes;
    uint32_t id;
    bool key;
  };
  void render();

  const std::string window_;
  const FrameDone done_;
  std::mutex mutex_;
  std::condition_variable ready_;
  steam::H26xParser parser_;
  std::vector<uint8_t> av1_;
  std::vector<Packet> frames_;
  std::vector<int16_t> audio_;
  int width_ = 0, height_ = 0, codec_ = 0, channels_ = 0;
  bool stopping_ = false, haveKey_ = false, audible_ = false;
  std::atomic<bool> failed_{false};
  std::thread renderer_;
};
}  // namespace plezy::webos
