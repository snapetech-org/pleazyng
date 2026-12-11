// Decode a local clip, read back its matching Dolby Vision frame and pack the
// same carrier Pleazyng sends to DRM. No compositor or display is required.
#include <epoxy/egl.h>
#include <epoxy/gl.h>
#include <mpv/client.h>
#include <mpv/render_gl.h>

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <string_view>
#include <vector>

#include "../../linux/runner/mpv/standard_dv_frame.h"

namespace {

void check(bool ok, const char* message) {
  if (!ok) {
    std::fprintf(stderr, "%s\n", message);
    std::exit(1);
  }
}

void* get_proc(void*, const char* name) { return reinterpret_cast<void*>(eglGetProcAddress(name)); }

}  // namespace

int main(int argc, char** argv) {
  check(argc == 3, "Usage: standard-dv-smoke <local video> <v1|cm4|fel|fallback>");
  const std::string_view expected = argv[2];
  check(
      expected == "v1" || expected == "cm4" || expected == "fel" || expected == "fallback",
      "Expected v1, cm4, fel or fallback");
  check(std::filesystem::is_regular_file(argv[1]), "Input must be a local video file");
  const auto display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
  check(eglInitialize(display, nullptr, nullptr), "EGL initialize");
  check(eglBindAPI(EGL_OPENGL_ES_API), "EGL bind OpenGL ES");
  const EGLint config_attrs[] = {EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_NONE};
  EGLConfig config;
  EGLint configs;
  check(eglChooseConfig(display, config_attrs, &config, 1, &configs) && configs, "EGL config");
  const EGLint context_attrs[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
  const auto context = eglCreateContext(display, config, EGL_NO_CONTEXT, context_attrs);
  const EGLint surface_attrs[] = {EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE};
  const auto surface = eglCreatePbufferSurface(display, config, surface_attrs);
  check(eglMakeCurrent(display, surface, surface, context), "EGL current");
  check(epoxy_has_gl_extension("GL_EXT_texture_norm16"), "GL_EXT_texture_norm16 missing");

  auto* player = mpv_create();
  check(player, "mpv_create");
  for (const auto* name : {"config", "audio", "terminal"}) check(mpv_set_option_string(player, name, "no") == 0, name);
  check(!mpv_set_option_string(player, "hwdec", "no"), "hwdec");
  check(!mpv_set_option_string(player, "vo", "libmpv"), "vo");
  check(!mpv_set_option_string(player, "pause", "yes"), "pause");
  check(!mpv_initialize(player), "mpv initialize");
  auto* identity = mpv_get_property_string(player, "pleazyng-standard-dv-engine");
  check(identity, "missing Standard DV ABI");
  const std::string_view engine = identity;
  const bool use_v2 = expected != "v1" && engine == "pleazyng-standard-dv-frame-v2";
  check(engine == "pleazyng-standard-dv-frame-v1" || engine == "pleazyng-standard-dv-frame-v2", "Unknown frame ABI");
  check(use_v2 || (expected != "cm4" && expected != "fel"), "The test requires a v2 engine");
  std::printf("Engine %s\n", identity);
  mpv_free(identity);
  mpv_request_log_messages(player, "warn");
  mpv_opengl_init_params init{get_proc, nullptr};
  char api[] = "opengl-next";
  mpv_render_param init_args[] = {{MPV_RENDER_PARAM_API_TYPE, api}, {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &init}, {}};
  mpv_render_context* renderer = nullptr;
  check(!mpv_render_context_create(&renderer, player, init_args), "opengl-next");
  const char* loadfile[] = {"loadfile", argv[1], nullptr};
  check(!mpv_command(player, loadfile), "load source");

  int64_t w = 0, h = 0;
  bool ready = false;
  for (int i = 0; i < 200 && !ready; ++i) {
    auto* event = mpv_wait_event(player, 0.05);
    if (event->event_id == MPV_EVENT_LOG_MESSAGE) {
      const auto* log = static_cast<mpv_event_log_message*>(event->data);
      std::fprintf(stderr, "mpv[%s]: %s", log->prefix, log->text);
    }
    ready = event->event_id == MPV_EVENT_VIDEO_RECONFIG &&
            mpv_get_property(player, "width", MPV_FORMAT_INT64, &w) == 0 &&
            mpv_get_property(player, "height", MPV_FORMAT_INT64, &h) == 0 && w > 0 && w <= 4096 && w % 2 == 0 &&
            h > 0 && h <= 2160;
  }
  check(ready, "decoded video dimensions unavailable");
  std::printf("Source %lld x %lld\n", static_cast<long long>(w), static_cast<long long>(h));
  GLuint texture, framebuffer;
  glGenTextures(1, &texture);
  glBindTexture(GL_TEXTURE_2D, texture);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA16, w, h, 0, GL_RGBA, GL_UNSIGNED_SHORT, nullptr);
  glBindTexture(GL_TEXTURE_2D, 0);
  glGenFramebuffers(1, &framebuffer);
  glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, texture, 0);
  check(glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE, "GL_RGBA16 framebuffer");
  glBindFramebuffer(GL_FRAMEBUFFER, 0);

  mpv_opengl_fbo fbo{static_cast<int>(framebuffer), static_cast<int>(w), static_cast<int>(h), GL_RGBA16};
  pleazyng_standard_dv_frame_v2 record{};
  auto& frame = record.frame;
  mpv_render_param params[] = {
      {MPV_RENDER_PARAM_OPENGL_FBO, &fbo},
      {static_cast<mpv_render_param_type>(PLEAZYNG_MPV_RENDER_PARAM_STANDARD_DV_FRAME), &frame},
      {}};
  int result = MPV_ERROR_GENERIC;
  const auto deadline =
      std::chrono::steady_clock::now() + (expected == "fallback" ? std::chrono::seconds(2) : std::chrono::seconds(10));
  while (std::chrono::steady_clock::now() < deadline) {
    mpv_render_context_update(renderer);
    record = {};
    frame.size = use_v2 ? sizeof(record) : sizeof(frame);
    result = mpv_render_context_render(renderer, params);
    if (result >= 0 && frame.version) break;
    auto* event = mpv_wait_event(player, 0.04);
    if (event->event_id == MPV_EVENT_LOG_MESSAGE) {
      const auto* log = static_cast<mpv_event_log_message*>(event->data);
      std::fprintf(stderr, "mpv[%s]: %s", log->prefix, log->text);
    }
  }
  if (expected == "fallback") {
    check(result < 0 && frame.version == 0, "Unsupported picture received a Standard DV record");
    mpv_render_param ordinary[] = {{MPV_RENDER_PARAM_OPENGL_FBO, &fbo}, {}};
    check(mpv_render_context_render(renderer, ordinary) == 0, "Ordinary rendering failed after DV rejection");
    std::puts("Standard DV rejected the picture and ordinary rendering resumed");
  } else {
    check(result == 0 && frame.version != 0, "Frame adapter rejected the decoded source");
    check(frame.width == w && frame.height == h, "Rendered carrier dimensions differ from the decoded picture");
    check(expected != "cm4" || record.block_count > 0, "Missing authored CM 4.0 metadata");
    const bool require_fel = expected == "fel";
    mpv::StandardDvFrameAdapter adapter;
    auto prepared = use_v2 ? adapter.Prepare(record, require_fel) : adapter.Prepare(frame, require_fel);
    check(prepared.has_value(), "Carrier metadata or expected FEL composition was rejected");
    std::vector<uint16_t> rgba(w * h * 4);
    std::vector<uint32_t> packed(w * h);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    glReadPixels(0, 0, w, h, GL_RGBA, GL_UNSIGNED_SHORT, rgba.data());
    check(glGetError() == GL_NO_ERROR && rgba[3] == UINT16_MAX, "Exact RGBA16 readback failed");
    check(
        adapter.Pack(frame, *prepared, rgba.data(), w * 4, rgba.size(), packed.data(), w, packed.size()),
        "Carrier packing failed");
    std::printf(
        "PASS ABI v%u, %u extended blocks, %zu packets, FEL=%s\n", frame.version, record.block_count,
        prepared->packets.count, prepared->fel_composed ? "composed" : "absent");
  }
  mpv_render_context_free(renderer);
  mpv_terminate_destroy(player);
  glDeleteFramebuffers(1, &framebuffer);
  glDeleteTextures(1, &texture);
  eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
  eglDestroySurface(display, surface);
  eglDestroyContext(display, context);
  eglTerminate(display);
}
