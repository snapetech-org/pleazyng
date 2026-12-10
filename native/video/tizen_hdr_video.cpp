// SPDX-License-Identifier: GPL-3.0-or-later
#include "../../scripts/tv_mpv/hdr_video.h"
#include "../games/steam/steam_vulkan_presenter.h"
#include "hdr_video_copy.h"
#include <atomic>
#include <memory>
#include <mutex>
#include <new>
#include <thread>
#define PUBLIC __attribute__((visibility("default")))
namespace {
using namespace plezy::steam;
struct HdrVideo {
  explicit HdrVideo(void *display, void *surface) : window{GpuWindow::Kind::wayland, display, surface} {}
  GpuWindow window;
  std::unique_ptr<VulkanPresenter> renderer;
  P010Frame picture;
  std::mutex geometry;
  int width = 0, height = 0;
  bool resized = false;
  bool cover = false;
  float zoom = 1.0f;
};
}
extern "C" {
PUBLIC int pz_tv_hdr_video_available(void *display, void *surface) {
  if (!display || !surface) return 0;
  bool ready = false;
  try {
    std::thread probe([&] {
      try {
        VulkanPresenter renderer;
        ready = renderer.open({GpuWindow::Kind::wayland, display, surface}, true, false) && renderer.supportsHdr10();
      } catch (...) { ready = false; }
    });
    probe.join();
  } catch (...) { return 0; }
  return ready;
}
PUBLIC void *pz_tv_hdr_video_create(void *display, void *surface) {
  if (!display || !surface) return nullptr;
  try { return new HdrVideo(display, surface); } catch (...) { return nullptr; }
}
PUBLIC int pz_tv_hdr_video_start(void *opaque) {
  auto *video = static_cast<HdrVideo *>(opaque);
  if (!video || video->renderer) return 0;
  try {
    video->renderer = std::make_unique<VulkanPresenter>();
    if (video->renderer->open(video->window, true, false) && video->renderer->supportsHdr10()) return 1;
  } catch (...) {}
  video->renderer.reset();
  return 0;
}
PUBLIC void pz_tv_hdr_video_stop(void *opaque) {
  if (auto *video = static_cast<HdrVideo *>(opaque)) video->renderer.reset();
}
PUBLIC int pz_tv_hdr_video_present(void *opaque, const pz_hdr_video_frame *frame) {
  auto *video = static_cast<HdrVideo *>(opaque);
  if (!video || !video->renderer || !frame) return -1;
  try {
    auto& picture = video->picture;
    if (!pleazyng::video::copyHdrVideo(*frame, picture)) return -1;
    int width, height;
    bool cover;
    float zoom;
    {
      std::lock_guard<std::mutex> lock(video->geometry);
      width = video->resized ? video->width : frame->width;
      height = video->resized ? video->height : frame->height;
      cover = video->cover;
      zoom = video->zoom;
    }
    switch (video->renderer->presentP010(picture, width, height, cover, zoom)) {
      case PyrowaveDecodeStatus::frame: return video->renderer->hdr10Active() ? 1 : -1;
      case PyrowaveDecodeStatus::pending: return 0;
      case PyrowaveDecodeStatus::invalid: return -1;
    }
  } catch (...) {}
  return -1;
}
PUBLIC void pz_tv_hdr_video_resize(void *opaque, int width, int height) {
  auto *video = static_cast<HdrVideo *>(opaque);
  if (!video) return;
  std::lock_guard<std::mutex> lock(video->geometry);
  video->resized = true;
  video->width = width >= 0 && width <= 16384 ? width : 0;
  video->height = height >= 0 && height <= 16384 ? height : 0;
}
PUBLIC void pz_tv_hdr_video_destroy(void *opaque) {
  delete static_cast<HdrVideo *>(opaque);
}
PUBLIC void pz_tv_hdr_video_framing(void *opaque, int cover, float zoom) {
  auto *video = static_cast<HdrVideo *>(opaque);
  if (!video) return;
  std::lock_guard<std::mutex> lock(video->geometry);
  video->cover = cover != 0;
  video->zoom = std::isfinite(zoom) ? std::clamp(zoom, 0.5f, 2.0f) : 1.0f;
}
}
