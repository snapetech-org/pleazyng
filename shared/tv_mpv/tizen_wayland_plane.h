// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <dlfcn.h>
#include <flutter_tizen.h>

#include <cstdint>
#include <cstring>
#include <memory>

namespace pleazyng_tv {
// The pinned Flutter TV embedder uses Ecore_Wl2. Resolve the public Ecore
// accessors and standard Wayland requests at runtime for older TV firmware.
class TizenWaylandPlane {
 public:
  static std::unique_ptr<TizenWaylandPlane> create(FlutterDesktopPluginRegistrarRef registrar) {
    const auto handle = reinterpret_cast<decltype(&FlutterDesktopViewGetNativeHandle)>(
        dlsym(RTLD_DEFAULT, "FlutterDesktopViewGetNativeHandle"));
    Dl_info provider{};
    if (!registrar || !handle || !dladdr(reinterpret_cast<void*>(handle), &provider) || !provider.dli_fname ||
        std::strstr(provider.dli_fname, "_tcore"))
      return nullptr;
    auto view = FlutterDesktopPluginRegistrarGetView(registrar);
    if (!view) return nullptr;
    auto plane = std::unique_ptr<TizenWaylandPlane>(new TizenWaylandPlane());
    if (!plane->open(handle(view))) return nullptr;
    return plane;
  }

  ~TizenWaylandPlane() {
    destroy(subsurface_);
    destroy(surface_);
    destroy(subcompositor_);
    if (changedAlpha_) alphaSet_(window_, previousAlpha_);
    if (window_ && display_ && flush_) flush_(display_);
    if (wayland_) dlclose(wayland_);
    if (ecore_) dlclose(ecore_);
  }

  void* display() const { return display_; }
  void* surface() const { return surface_; }

  bool bufferScale(int scale) {
    if (scale < 1 || scale > 8) return false;
    if (scale == buffer_scale_) return true;
    const auto version = symbol<uint32_t (*)(void*)>(wayland_, "wl_proxy_get_version");
    if (!version || version(surface_) < 3) return false;
    marshal_(surface_, 8u /* wl_surface.set_buffer_scale */, scale);
    marshal_(surface_, kSurfaceCommit);
    buffer_scale_ = scale;
    return true;
  }

  void position(int x, int y, bool visible) {
    if (!subsurface_) return;
    if (visible && !changedAlpha_) {
      previousAlpha_ = alphaGet_(window_);
      if (!previousAlpha_) {
        alphaSet_(window_, 1);
        changedAlpha_ = true;
      }
    }
    // Role geometry is committed with the parent. An offstage pane is placed
    // outside the screen, without attaching a second buffer to the swapchain.
    marshal_(subsurface_, kSubsurfaceSetPosition, visible ? x : kHidden, visible ? y : kHidden);
    commit_(window_, 1);
  }

 private:
  struct Interface;
  struct RegistryListener {
    void (*global)(void*, void*, uint32_t, const char*, uint32_t);
    void (*remove)(void*, void*, uint32_t);
  };

  // Opcodes from the Wayland core protocol.
  static constexpr uint32_t kDisplayGetRegistry = 1, kDestroy = 0, kRegistryBind = 0, kCompositorCreateSurface = 0;
  static constexpr uint32_t kCompositorCreateRegion = 1, kSubcompositorGetSubsurface = 1;
  static constexpr uint32_t kSurfaceSetInputRegion = 5, kSurfaceCommit = 6;
  static constexpr uint32_t kSubsurfaceSetPosition = 1, kSubsurfacePlaceBelow = 3, kSubsurfaceSetDesync = 5;
  static constexpr int kHidden = -16384;

  template <typename T>
  static T symbol(void* library, const char* name) {
    return library ? reinterpret_cast<T>(dlsym(library, name)) : nullptr;
  }

  bool open(void* window) {
    if (!window) return false;
    ecore_ = dlopen("libecore_wl2.so.1", RTLD_NOW | RTLD_LOCAL);
    if (!ecore_) ecore_ = dlopen("libecore_wl2.so.0", RTLD_NOW | RTLD_LOCAL);
    wayland_ = dlopen("libwayland-client.so.0", RTLD_NOW | RTLD_LOCAL);
    if (!ecore_ || !wayland_) return false;
    const auto windowDisplay = symbol<void* (*)(const void*)>(ecore_, "ecore_wl2_window_display_get");
    const auto windowSurface = symbol<void* (*)(void*)>(ecore_, "ecore_wl2_window_surface_get");
    const auto display = symbol<void* (*)(void*)>(ecore_, "ecore_wl2_display_get");
    const auto compositor = symbol<void* (*)(void*)>(ecore_, "ecore_wl2_display_compositor_get");
    const auto queueCreate = symbol<void* (*)(void*)>(wayland_, "wl_display_create_queue");
    const auto queueDestroy = symbol<void (*)(void*)>(wayland_, "wl_event_queue_destroy");
    const auto queueRoundtrip = symbol<int (*)(void*, void*)>(wayland_, "wl_display_roundtrip_queue");
    const auto assignQueue = symbol<void (*)(void*, void*)>(wayland_, "wl_proxy_set_queue");
    const auto listen = symbol<int (*)(void*, void (**)(void), void*)>(wayland_, "wl_proxy_add_listener");
    const auto construct =
        symbol<void* (*)(void*, uint32_t, const Interface*, ...)>(wayland_, "wl_proxy_marshal_constructor");
    const auto registryType = symbol<const Interface*>(wayland_, "wl_registry_interface");
    const auto surfaceType = symbol<const Interface*>(wayland_, "wl_surface_interface");
    const auto regionType = symbol<const Interface*>(wayland_, "wl_region_interface");
    const auto subcompositorType = symbol<const Interface*>(wayland_, "wl_subcompositor_interface");
    const auto subsurfaceType = symbol<const Interface*>(wayland_, "wl_subsurface_interface");
    marshal_ = symbol<decltype(marshal_)>(wayland_, "wl_proxy_marshal");
    release_ = symbol<decltype(release_)>(wayland_, "wl_proxy_destroy");
    flush_ = symbol<decltype(flush_)>(wayland_, "wl_display_flush");
    commit_ = symbol<decltype(commit_)>(ecore_, "ecore_wl2_window_commit");
    alphaGet_ = symbol<decltype(alphaGet_)>(ecore_, "ecore_wl2_window_alpha_get");
    alphaSet_ = symbol<decltype(alphaSet_)>(ecore_, "ecore_wl2_window_alpha_set");
    if (!windowDisplay || !windowSurface || !display || !compositor || !queueCreate || !queueDestroy ||
        !queueRoundtrip || !assignQueue || !listen || !construct || !registryType || !surfaceType || !regionType ||
        !subcompositorType || !subsurfaceType || !marshal_ || !release_ || !flush_ || !commit_ || !alphaGet_ ||
        !alphaSet_)
      return false;

    auto owner = windowDisplay(window);
    auto parent = windowSurface(window);
    if (!owner || !parent) return false;
    auto comp = compositor(owner);
    display_ = display(owner);
    if (!comp || !display_) return false;

    // Use a private event queue. The Flutter engine owns its registry and
    // receives surface/window events independently of this discovery.
    auto queue = queueCreate(display_);
    if (!queue) return false;
    auto directory = construct(display_, kDisplayGetRegistry, registryType, nullptr);
    if (directory) {
      assignQueue(directory, queue);
      uint32_t name = 0;
      static RegistryListener callbacks{
          [](void* context, void*, uint32_t id, const char* interface, uint32_t version) {
            if (version && !std::strcmp(interface, "wl_subcompositor")) *static_cast<uint32_t*>(context) = id;
          },
          [](void*, void*, uint32_t) {}};
      if (listen(directory, reinterpret_cast<void (**)(void)>(&callbacks), &name) == 0 &&
          queueRoundtrip(display_, queue) >= 0 && name) {
        subcompositor_ = construct(directory, kRegistryBind, subcompositorType, name, "wl_subcompositor", 1u, nullptr);
        if (subcompositor_) assignQueue(subcompositor_, nullptr);
      }
      release_(directory);
    }
    queueDestroy(queue);
    if (!subcompositor_) return false;
    surface_ = construct(comp, kCompositorCreateSurface, surfaceType, nullptr);
    if (!surface_) return false;
    subsurface_ = construct(subcompositor_, kSubcompositorGetSubsurface, subsurfaceType, nullptr, surface_, parent);
    if (!subsurface_) return false;
    auto input = construct(comp, kCompositorCreateRegion, regionType, nullptr);
    if (!input) return false;
    marshal_(surface_, kSurfaceSetInputRegion, input);
    destroy(input);
    marshal_(subsurface_, kSubsurfacePlaceBelow, parent);
    marshal_(subsurface_, kSubsurfaceSetDesync);
    marshal_(surface_, kSurfaceCommit);
    window_ = window;
    position(0, 0, false);
    return true;
  }

  void destroy(void* proxy) {
    if (!proxy) return;
    marshal_(proxy, kDestroy);
    release_(proxy);
  }

  void* ecore_ = nullptr;
  void* wayland_ = nullptr;
  void* window_ = nullptr;
  void* display_ = nullptr;
  void* subcompositor_ = nullptr;
  void* surface_ = nullptr;
  void* subsurface_ = nullptr;
  void (*marshal_)(void*, uint32_t, ...) = nullptr;
  void (*release_)(void*) = nullptr;
  int (*flush_)(void*) = nullptr;
  void (*commit_)(void*, unsigned char) = nullptr;
  unsigned char (*alphaGet_)(void*) = nullptr;
  void (*alphaSet_)(void*, unsigned char) = nullptr;
  unsigned char previousAlpha_ = 0;
  bool changedAlpha_ = false;
  int buffer_scale_ = 1;
};
}  // namespace pleazyng_tv
