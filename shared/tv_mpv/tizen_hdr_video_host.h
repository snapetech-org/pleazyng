// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stdexcept>

#include "../../scripts/tv_mpv/hdr_video.h"
#include "tizen_wayland_plane.h"
namespace pleazyng_tv {
class TizenHdrVideoHost {
  struct Api {
    void* library = dlopen("libpleazyng_moonlight.so", RTLD_NOW | RTLD_LOCAL);
    template <typename T>
    T load(const char* name) {
      return library ? reinterpret_cast<T>(dlsym(library, name)) : nullptr;
    }
#define HDR_FN(name) \
  decltype(&pz_tv_hdr_video_##name) name = load<decltype(&pz_tv_hdr_video_##name)>("pz_tv_hdr_video_" #name)
    HDR_FN(available);
    HDR_FN(create);
    HDR_FN(start);
    HDR_FN(stop);
    HDR_FN(present);
    HDR_FN(resize);
    HDR_FN(framing);
    HDR_FN(destroy);
#undef HDR_FN
    bool ready() const { return available && create && start && stop && present && resize && framing && destroy; }
    // Keep the DSO loaded while MPV may have callbacks on its VO thread.
  };
  static Api& api() {
    static Api instance;
    return instance;
  }

 public:
  static bool available(FlutterDesktopPluginRegistrarRef registrar) {
    if (!api().ready()) return false;
    auto plane = TizenWaylandPlane::create(registrar);
    return plane && api().available(plane->display(), plane->surface());
  }
  bool open(FlutterDesktopPluginRegistrarRef registrar) {
    if (!api().ready()) return false;
    plane_ = TizenWaylandPlane::create(registrar);
    if (plane_) context_ = api().create(plane_->display(), plane_->surface());
    return context_ != nullptr;
  }
  ~TizenHdrVideoHost() {
    if (context_) api().destroy(context_);
  }
  int start() { return api().start(context_); }
  void stop() { api().stop(context_); }
  int present(const pz_hdr_video_frame* frame) { return api().present(context_, frame); }
  void framing(bool cover, float zoom) { api().framing(context_, cover, zoom); }
  void position(int x, int y, int width, int height, int scale) {
    if (!plane_->bufferScale(scale)) throw std::runtime_error("HDR surface buffer scale unavailable");
    bool visible = width > 0 && height > 0 && width <= 16384 && height <= 16384 && x >= -16384 && x <= 16384 &&
                   y >= -16384 && y <= 16384;
    api().resize(context_, visible ? width : 0, visible ? height : 0);
    plane_->position(x / scale, y / scale, visible);
  }

 private:
  std::unique_ptr<TizenWaylandPlane> plane_;
  void* context_ = nullptr;
};
}  // namespace pleazyng_tv
