// SPDX-License-Identifier: GPL-3.0-or-later
#include "steam_vulkan_sink.h"

#include <deque>
#include <thread>
namespace plezy::steam {
struct VulkanSink::Impl {
  std::shared_ptr<Sink> fallback;
  Prepare prepare;
  Complete complete;
  Selected selected;
  std::function<void()> failed;
  std::mutex mutex;
  std::condition_variable changed;
  struct Frame {
    std::vector<uint8_t> bytes;
    uint32_t id;
    P010Frame hdr;
  };
  std::deque<Frame> frames;
  std::vector<uint8_t> extra;
  int width = 0, height = 0;
  uint64_t epoch = 0;
  bool stopping = false, initialized = false, available = false;
  const bool exclusiveWindow;
  std::atomic<bool> pyro{false}, hdrSupported{false}, hdrActive{false}, pyroSupported{false};
  std::atomic<bool> nativeSelected{false};
  std::atomic<int> chroma{0};
  std::thread worker;
  Impl(
      std::shared_ptr<Sink> f, GpuWindow window, bool hdr, Prepare p, Complete c, Selected s,
      std::function<void()> failure, bool usePyrowave, bool exclusive)
      : fallback(std::move(f)),
        prepare(std::move(p)),
        complete(std::move(c)),
        selected(std::move(s)),
        failed(std::move(failure)),
        exclusiveWindow(exclusive) {
    worker = std::thread([this, window, hdr, usePyrowave] {
      try {
        run(window, hdr, usePyrowave);
      } catch (...) {
        {
          std::lock_guard<std::mutex> lock(mutex);
          available = false;
          initialized = true;
          stopping = true;
          frames.clear();
        }
        changed.notify_all();
        // Runtime cancellation settles every remaining frame ticket.
        try {
          failed();
        } catch (...) {
        }
      }
    });
  }
  ~Impl() { close(); }
  void close() {
    {
      std::lock_guard<std::mutex> lock(mutex);
      stopping = true;
    }
    changed.notify_all();
    if (worker.joinable()) worker.join();
  }
  void selectNative(bool value) {
    if (nativeSelected.exchange(value) != value) selected(value);
  }
  void run(GpuWindow window, bool hdr, bool usePyrowave) {
    VulkanPresenter renderer;
    pyroSupported = usePyrowave && renderer.open(window, hdr);
    const bool opened = pyroSupported || (hdr && renderer.open(window, true, false));
    {
      std::lock_guard<std::mutex> lock(mutex);
      available = opened;
      initialized = true;
      hdrSupported = opened && renderer.supportsHdr10();
    }
    changed.notify_all();
    if (!opened) return;
    uint64_t configured = 0;
    int w = 0, h = 0;
    for (;;) {
      Frame frame;
      std::vector<uint8_t> config;
      uint64_t revision;
      {
        std::unique_lock<std::mutex> lock(mutex);
        changed.wait(lock, [&] { return stopping || !frames.empty(); });
        if (stopping) break;
        frame = std::move(frames.front());
        frames.pop_front();
        revision = epoch;
        if (configured != revision) {
          config = extra;
          w = width;
          h = height;
        }
      }
      PyrowaveFrameInfo info;
      const bool p010 = !frame.hdr.planes.empty();
      bool valid;
      if (p010) {
        info.width = frame.hdr.width;
        info.height = frame.hdr.height;
        info.hdr10 = true;
        valid = hdrSupported;
      } else {
        valid = configured == revision || renderer.configure(w, h, config.data(), config.size());
        configured = revision;
        valid = valid && parsePyrowaveFrame(frame.bytes.data(), frame.bytes.size(), w, h, info, true, hdrSupported);
      }
      Target target;
      if (valid) target = prepare(info);
      valid = valid && target.valid;
      auto result = PyrowaveDecodeStatus::pending;
      if (valid && target.permitted) {
        result = p010 ? renderer.presentP010(frame.hdr, target.width, target.height)
                      : renderer.present(frame.bytes.data(), frame.bytes.size(), target.width, target.height);
        valid = result != PyrowaveDecodeStatus::invalid;
        if (result == PyrowaveDecodeStatus::frame) {
          hdrActive = renderer.hdr10Active();
          chroma = info.chroma444 ? 2 : 1;
        }
      }
      complete(frame.id, int(info.width), int(info.height), valid && result == PyrowaveDecodeStatus::frame, target.permitted);
      if (!valid) {
        failed();
        break;
      }
    }
    std::deque<Frame> abandoned;
    {
      std::lock_guard<std::mutex> lock(mutex);
      available = false;
      stopping = true;
      abandoned.swap(frames);
    }
    for (auto& frame : abandoned) complete(frame.id, w, h, false, false);
  }
};
VulkanSink::VulkanSink(
    std::shared_ptr<Sink> fallback, GpuWindow window, bool hdr, Prepare p, Complete c, Selected s,
    std::function<void()> failed, bool pyrowave, bool exclusiveWindow)
    : impl_(std::make_unique<Impl>(
          std::move(fallback), window, hdr, std::move(p), std::move(c), std::move(s), std::move(failed), pyrowave, exclusiveWindow)) {}
VulkanSink::~VulkanSink() = default;
bool VulkanSink::ready() {
  std::unique_lock<std::mutex> lock(impl_->mutex);
  return impl_->changed.wait_for(lock, std::chrono::seconds(5), [&] { return impl_->initialized; }) && impl_->available;
}
bool VulkanSink::supportsHdr10() const { return impl_->hdrSupported; }
bool VulkanSink::supportsPyrowave() const { return impl_->pyroSupported; }
bool VulkanSink::presentHdr(P010Frame&& frame) {
  if (!frame.valid() || !impl_->hdrSupported || impl_->pyro) return false;
  impl_->selectNative(true);
  {
    std::lock_guard<std::mutex> lock(impl_->mutex);
    if (!impl_->available || impl_->stopping || impl_->frames.size() >= 2) return false;
    const auto id = frame.id;
    impl_->frames.push_back({{}, id, std::move(frame)});
  }
  impl_->changed.notify_one();
  return true;
}
bool VulkanSink::hdr10Active() const { return impl_->hdrActive; }
int VulkanSink::chromaFormat() const { return impl_->chroma; }
bool VulkanSink::video(int codec, int width, int height, const uint8_t* bytes, size_t length) {
  const bool pyro = codec == 9;
  if (pyro && !impl_->pyroSupported) return false;
  impl_->selectNative(pyro);
  impl_->pyro = pyro;
  if (!pyro) {
    if (impl_->exclusiveWindow) {
      impl_->close();
      impl_->pyroSupported = false;
    }
    return impl_->fallback->video(codec, width, height, bytes, length);
  }
  if (width < 2 || height < 2 || width > 3840 || height > 2160 || (width & 1) || (height & 1) || length > 65536 ||
      (length && !bytes))
    return false;
  std::deque<Impl::Frame> abandoned;
  {
    std::lock_guard<std::mutex> lock(impl_->mutex);
    if (!impl_->available || impl_->stopping) return false;
    impl_->width = width;
    impl_->height = height;
    ++impl_->epoch;
    impl_->extra.clear();
    if (length) impl_->extra.assign(bytes, bytes + length);
    abandoned.swap(impl_->frames);
  }
  for (auto& frame : abandoned) impl_->complete(frame.id, width, height, false, false);
  return true;
}
bool VulkanSink::frame(const uint8_t* bytes, size_t length, uint32_t id, bool key) {
  if (!impl_->pyro) return impl_->fallback->frame(bytes, length, id, key);
  if (!bytes || !length || length > 8 * 1024 * 1024) return false;
  std::lock_guard<std::mutex> lock(impl_->mutex);
  if (impl_->stopping || !impl_->available || impl_->frames.size() >= 4) return false;
  impl_->frames.push_back({std::vector<uint8_t>(bytes, bytes + length), id, {}});
  impl_->changed.notify_all();
  return true;
}
bool VulkanSink::audio(int channels, int rate) { return impl_->fallback->audio(channels, rate); }
void VulkanSink::samples(const int16_t* data, size_t count) { impl_->fallback->samples(data, count); }
void VulkanSink::audioUnavailable() { impl_->fallback->audioUnavailable(); }
void VulkanSink::close() { impl_->close(); }
}  // namespace plezy::steam
