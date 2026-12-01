// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "steam_h26x.h"
#include "steam_hevc_hdr.h"
#include "steam_vulkan_sink.h"

#include <dlfcn.h>
#include <deque>
#include <thread>

namespace plezy::steam {
// HEVC Main10 shares the Pyrowave compositor. The bounded worker decodes
// conventional video without delaying transport input or the audio pipe.
class TizenHevcHdrSink final : public Sink {
 public:
  TizenHevcHdrSink(std::shared_ptr<VulkanSink> plane, std::function<void(uint32_t)> drop,
                  std::function<void()> fail)
      : plane_(std::move(plane)), drop_(std::move(drop)), fail_(std::move(fail)) {}
  ~TizenHevcHdrSink() override {
    {
      std::lock_guard lock(mutex_);
      stopping_ = true;
    }
    wake_.notify_one();
    if (worker_.joinable()) worker_.join();
    if (decoder_) close_(decoder_);
    if (library_) dlclose(library_);
  }
  bool probe(int width, int height) {
    library_ = dlopen("libpleazyng_tv_mpv.so", RTLD_NOW | RTLD_LOCAL);
    if (!library_) return false;
    open_ = symbol<decltype(open_)>("mpv_pleazyng_hevc_hdr_open");
    send_ = symbol<decltype(send_)>("mpv_pleazyng_hevc_hdr_send");
    receive_ = symbol<decltype(receive_)>("mpv_pleazyng_hevc_hdr_receive");
    close_ = symbol<decltype(close_)>("mpv_pleazyng_hevc_hdr_close");
    if (!open_ || !send_ || !receive_ || !close_) return false;
    auto* test = open_(width, height);
    if (!test) return false;
    close_(test);
    return true;
  }
  bool video(int codec, int width, int height, const uint8_t* extra, size_t length) override {
    std::lock_guard lock(mutex_);
    if (codec_ && codec != codec_) return false;
    codec_ = codec;
    if (codec != IHS_StreamVideoCodecHEVC) return plane_->video(codec, width, height, extra, length);
    if (decoder_) {
      needsKey_ = true;
      return width == width_ && height == height_ && parser_.configure(codec, extra, length);
    }
    if (!parser_.configure(codec, extra, length)) return false;
    decoder_ = open_(width, height);
    if (!decoder_) return false;
    width_ = width;
    height_ = height;
    worker_ = std::thread([this] {
      try {
        if (decode()) return;
      } catch (...) {
      }
      fail_();
    });
    return true;
  }
  bool frame(const uint8_t* bytes, size_t length, uint32_t id, bool key) override {
    if (codec_ != IHS_StreamVideoCodecHEVC) return plane_->frame(bytes, length, id, key);
    if (!bytes || !length || length > 8 * 1024 * 1024) return false;
    std::lock_guard lock(mutex_);
    if (!decoder_ || stopping_ || queue_.size() >= 3 || (needsKey_ && !key)) {
      needsKey_ = true;
      return false;
    }
    std::vector<uint8_t> unit;
    if (!parser_.annexB(bytes, length, unit) || unit.empty() || unit.size() > 8 * 1024 * 1024) {
      needsKey_ = true;
      return false;
    }
    needsKey_ = false;
    queue_.push_back({std::move(unit), id});
    wake_.notify_one();
    return true;
  }
  bool audio(int channels, int rate) override { return plane_->audio(channels, rate); }
  void samples(const int16_t* pcm, size_t count) override { plane_->samples(pcm, count); }
  void audioUnavailable() override { plane_->audioUnavailable(); }

 private:
  template <typename T>
  T symbol(const char* name) { return reinterpret_cast<T>(dlsym(library_, name)); }
  bool decode() {
    for (;;) {
      Frame frame;
      {
        std::unique_lock lock(mutex_);
        wake_.wait(lock, [&] { return stopping_ || !queue_.empty(); });
        if (stopping_) return true;
        frame = std::move(queue_.front());
        queue_.pop_front();
      }
      if (!send_(decoder_, frame.bytes.data(), frame.bytes.size(), frame.id)) return false;
      for (;;) {
        pz_hevc_hdr_picture decoded{};
        const int result = receive_(decoder_, &decoded);
        if (result < 0) return false;
        if (result == 0) break;
        P010Frame frame{uint32_t(decoded.width), uint32_t(decoded.height), decoded.id, {},
                        decoded.chroma_left != 0};
        if (decoded.semi_planar) {
          if (!copyP010Planes(frame, decoded.data[0], decoded.stride[0], decoded.data[1], decoded.stride[1]))
            return false;
        } else {
          frame.planes.resize(size_t(frame.width) * frame.height * 3 / 2);
          auto* output = frame.planes.data();
          for (int plane = 0; plane < 3; ++plane) {
            const int width = plane == 0 ? decoded.width : decoded.width / 2;
            const int height = plane == 0 ? decoded.height : decoded.height / 2;
            const auto* data = decoded.data[plane];
            const int stride = decoded.stride[plane];
            if (!data || stride < width * 2 || stride > 32768) return false;
            for (int row = 0; row < height; ++row) {
              for (int column = 0; column < width; ++column) {
                const auto* pixel = data + size_t(row) * stride + column * 2;
                *output++ = uint16_t((pixel[0] | uint16_t(pixel[1]) << 8) << 6);
              }
            }
          }
        }
        if (!plane_->presentHdr(std::move(frame))) drop_(decoded.id);
      }
    }
  }
  struct Frame { std::vector<uint8_t> bytes; uint32_t id; };
  std::shared_ptr<VulkanSink> plane_;
  std::function<void(uint32_t)> drop_;
  std::function<void()> fail_;
  void* library_ = nullptr;
  void* decoder_ = nullptr;
  decltype(&mpv_pleazyng_hevc_hdr_open) open_ = nullptr;
  decltype(&mpv_pleazyng_hevc_hdr_send) send_ = nullptr;
  decltype(&mpv_pleazyng_hevc_hdr_receive) receive_ = nullptr;
  decltype(&mpv_pleazyng_hevc_hdr_close) close_ = nullptr;
  H26xParser parser_;
  std::mutex mutex_;
  std::condition_variable wake_;
  std::deque<Frame> queue_;
  std::thread worker_;
  std::atomic<int> codec_{0};
  int width_ = 0, height_ = 0;
  bool needsKey_ = true, stopping_ = false;
};
}  // namespace plezy::steam
