#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>
#include <sys/stat.h>

#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <mpv/client.h>
#include <mpv/render_gl.h>

#define WIDTH 1280
#define HEIGHT 720

static void *get_proc(void *opaque, const char *name) {
  (void)opaque;
  return (void *)eglGetProcAddress(name);
}

static void wakeup(void *opaque) {
  (void)opaque;
}

static int option(mpv_handle *mpv, const char *name, const char *value) {
  int err = mpv_set_option_string(mpv, name, value);
  if (err < 0) fprintf(stderr, "%s: %s\n", name, mpv_error_string(err));
  return err >= 0;
}

static int write_ppm(const char *path, const unsigned char *rgba) {
  FILE *file = fopen(path, "wb");
  if (!file) return 0;
  if (fprintf(file, "P6\n%d %d\n255\n", WIDTH, HEIGHT) < 0) {
    fclose(file);
    return 0;
  }
  for (int y = HEIGHT - 1; y >= 0; --y) {
    for (int x = 0; x < WIDTH; ++x) {
      const unsigned char *pixel = rgba + ((size_t)y * WIDTH + x) * 4;
      if (fwrite(pixel, 1, 3, file) != 3) {
        fclose(file);
        return 0;
      }
    }
  }
  return fclose(file) == 0;
}

int main(int argc, char **argv) {
  if (argc < 4 || argc > 8) {
    fprintf(stderr,
            "usage: %s input-video output.ppm|output-dir log-file [capture-seconds=20.5] [hwdec=no] [step-frames=0] [dv-base-layer-only=no]\n",
            argv[0]);
    return 2;
  }
  char *end = NULL;
  double capture_at = argc >= 5 ? strtod(argv[4], &end) : 20.5;
  if (!isfinite(capture_at) || capture_at < 0.5 ||
      (argc >= 5 && (!end || *end != '\0'))) {
    fprintf(stderr, "capture-seconds must be a finite number of at least 0.5\n");
    return 2;
  }
  const char *hwdec = argc >= 6 ? argv[5] : "no";
  char *frame_end = NULL;
  long step_frames = argc >= 7 ? strtol(argv[6], &frame_end, 10) : 0;
  if (step_frames < 0 || step_frames > 240 ||
      (argc >= 7 && (!frame_end || *frame_end != '\0'))) {
    fprintf(stderr, "step-frames must be from 0 through 240\n");
    return 2;
  }
  const char *base_layer_only = argc >= 8 ? argv[7] : "no";
  if (strcmp(base_layer_only, "yes") != 0 && strcmp(base_layer_only, "no") != 0) {
    fprintf(stderr, "dv-base-layer-only must be yes or no\n");
    return 2;
  }
  char start_at[32];
  snprintf(start_at, sizeof(start_at), "%.6f", step_frames ? 0.0 : capture_at - 0.5);
  int result = 1;
  EGLDisplay display = EGL_NO_DISPLAY;
  EGLContext context = EGL_NO_CONTEXT;
  EGLSurface surface = EGL_NO_SURFACE;
  mpv_handle *mpv = NULL;
  mpv_render_context *renderer = NULL;
  GLuint texture = 0, framebuffer = 0;
  unsigned char *pixels = NULL;

  display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
  if (display == EGL_NO_DISPLAY || !eglInitialize(display, NULL, NULL) ||
      !eglBindAPI(EGL_OPENGL_ES_API)) goto cleanup;
  const EGLint config_attrs[] = {
      EGL_SURFACE_TYPE, EGL_PBUFFER_BIT,
      EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT,
      EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8,
      EGL_ALPHA_SIZE, 8, EGL_NONE};
  EGLConfig config;
  EGLint count = 0;
  if (!eglChooseConfig(display, config_attrs, &config, 1, &count) || count != 1) goto cleanup;
  const EGLint context_attrs[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
  const EGLint surface_attrs[] = {EGL_WIDTH, WIDTH, EGL_HEIGHT, HEIGHT, EGL_NONE};
  context = eglCreateContext(display, config, EGL_NO_CONTEXT, context_attrs);
  surface = eglCreatePbufferSurface(display, config, surface_attrs);
  if (context == EGL_NO_CONTEXT || surface == EGL_NO_SURFACE ||
      !eglMakeCurrent(display, surface, surface, context)) goto cleanup;
  printf("GL renderer: %s; %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION));

  glGenTextures(1, &texture);
  glBindTexture(GL_TEXTURE_2D, texture);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, WIDTH, HEIGHT, 0, GL_RGBA,
               GL_UNSIGNED_BYTE, NULL);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
  glGenFramebuffers(1, &framebuffer);
  glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D,
                         texture, 0);
  if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) goto cleanup;

  mpv = mpv_create();
  if (!mpv || !option(mpv, "config", "no") ||
      !option(mpv, "load-scripts", "no") || !option(mpv, "vo", "libmpv") ||
      !option(mpv, "hwdec", hwdec) || !option(mpv, "audio", "no") ||
      !option(mpv, "keep-open", "yes") || !option(mpv, "terminal", "yes") ||
      !option(mpv, "start", start_at) ||
      (step_frames && !option(mpv, "pause", "yes")) || !option(mpv, "msg-level",
          "all=info,demux=debug,vd=debug") ||
      !option(mpv, "log-file", argv[3]) || mpv_initialize(mpv) < 0) goto cleanup;
  mpv_opengl_init_params init = {.get_proc_address = get_proc};
  int advanced_control = 1;
  mpv_render_param create_params[] = {
      {MPV_RENDER_PARAM_API_TYPE, (void *)MPV_RENDER_API_TYPE_OPENGL_NEXT},
      {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &init},
      {MPV_RENDER_PARAM_ADVANCED_CONTROL, &advanced_control}, {0, NULL}};
  int err = mpv_render_context_create(&renderer, mpv, create_params);
  if (err < 0) {
    fprintf(stderr, "opengl-next context creation failed: %s\n", mpv_error_string(err));
    goto cleanup;
  }
  mpv_render_context_set_update_callback(renderer, wakeup, NULL);
  if (strcmp(base_layer_only, "yes") == 0) {
    int property_error = mpv_set_property_string(mpv, "dv-base-layer-only", "yes");
    if (property_error < 0) {
      fprintf(stderr, "dv-base-layer-only: %s\n", mpv_error_string(property_error));
      goto cleanup;
    }
    const char *filter_args[] = {
        "vf", "add", "@pleazy-dv-base:format=dolbyvision=no", NULL};
    int filter_error = mpv_command(mpv, filter_args);
    if (filter_error < 0) {
      fprintf(stderr, "base-layer metadata filter: %s\n",
              mpv_error_string(filter_error));
      goto cleanup;
    }
  }
  const char *load[] = {"loadfile", argv[1], NULL};
  if (mpv_command(mpv, load) < 0) goto cleanup;

  mpv_opengl_fbo fbo = {
      .fbo = (int)framebuffer, .w = WIDTH, .h = HEIGHT,
      .internal_format = GL_RGBA8};
  int depth = 8;
  int flip_y = 1;
  mpv_render_param render_params[] = {
      {MPV_RENDER_PARAM_OPENGL_FBO, &fbo},
      {MPV_RENDER_PARAM_FLIP_Y, &flip_y},
      {MPV_RENDER_PARAM_DEPTH, &depth}, {0, NULL}};
  pixels = calloc((size_t)WIDTH * HEIGHT, 4);
  if (!pixels) goto cleanup;

  double position = -1.0;
  int captured = 0;
  int step_captured = 0;
  double last_step_position = -1.0;
  int stopping = 0;
  for (int attempt = 0; attempt < 30000; ++attempt) {
    mpv_event *event = mpv_wait_event(mpv, 0.01);
    if (event->event_id == MPV_EVENT_END_FILE) {
      mpv_event_end_file *end = event->data;
      if (end && end->reason == MPV_END_FILE_REASON_ERROR) {
        fprintf(stderr, "mpv ended with error: %s\n", mpv_error_string(end->error));
        break;
      }
      if (stopping) break;
    }
    if (stopping) continue;
    if (!(mpv_render_context_update(renderer) & MPV_RENDER_UPDATE_FRAME)) continue;
    mpv_render_frame_info frame_info = {0};
    mpv_render_param info_param = {
        MPV_RENDER_PARAM_NEXT_FRAME_INFO, &frame_info};
    if (mpv_render_context_get_info(renderer, info_param) < 0) break;
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    if (mpv_render_context_render(renderer, render_params) < 0) break;
    if (mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &position) < 0) {
      if (!step_frames) continue;
      // libmpv may not publish time-pos until the first explicit frame-step
      // when paused at startup. The accepted presentation-order frame count
      // remains a deterministic timestamp fallback for this diagnostic.
      position = (double)step_captured * 1001.0 / 24000.0;
    }
    // mpv can leave another framebuffer bound; restore the capture target.
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    if (step_frames &&
        (!(frame_info.flags & MPV_RENDER_FRAME_INFO_PRESENT) ||
         (frame_info.flags & (MPV_RENDER_FRAME_INFO_REDRAW | MPV_RENDER_FRAME_INFO_REPEAT)))) {
      mpv_render_context_report_swap(renderer);
      continue;
    }
    if (step_frames && step_captured < step_frames &&
        (last_step_position < 0 || position > last_step_position + 0.0005)) {
      char output_path[4096];
      snprintf(output_path, sizeof(output_path), "%s/frame-%03d.ppm",
               argv[2], step_captured);
      glFinish();
      glPixelStorei(GL_PACK_ALIGNMENT, 1);
      glReadPixels(0, 0, WIDTH, HEIGHT, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
      if (glGetError() != GL_NO_ERROR || !write_ppm(output_path, pixels)) break;
      printf("FRAME index=%d time-pos=%.9f flags=0x%llx hwdec=%s path=%s\n",
             step_captured, position, (unsigned long long)frame_info.flags,
             hwdec, output_path);
      last_step_position = position;
      ++step_captured;
      if (step_captured < step_frames) {
        const char *frame_step[] = {"frame-step", NULL};
        if (mpv_command(mpv, frame_step) < 0) break;
      } else {
        captured = 1;
        result = 0;
      }
    } else if (!step_frames && !captured && position >= capture_at) {
      glFinish();
      glPixelStorei(GL_PACK_ALIGNMENT, 1);
      glReadPixels(0, 0, WIDTH, HEIGHT, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
      if (glGetError() != GL_NO_ERROR || !write_ppm(argv[2], pixels)) break;
      printf("Embedded opengl-next rendered and read back at %.6f s with hwdec=%s: %s\n",
             position, hwdec, argv[2]);
      captured = 1;
      result = 0;
    }
    mpv_render_context_report_swap(renderer);
    if (captured) {
      if (step_frames) break;
      const char *stop[] = {"stop", NULL};
      if (mpv_command(mpv, stop) < 0) {
        result = 1;
        break;
      }
      stopping = 1;
    }
  }

  if (step_frames && step_captured != step_frames) {
    fprintf(stderr, "Captured %d of %ld requested frame steps\n", step_captured, step_frames);
    result = 1;
  }

cleanup:
  if (result) fprintf(stderr, "Embedded P7 render failed (EGL error 0x%x)\n", eglGetError());
  free(pixels);
  if (renderer) mpv_render_context_free(renderer);
  if (mpv) mpv_terminate_destroy(mpv);
  if (context != EGL_NO_CONTEXT) {
    if (framebuffer) glDeleteFramebuffers(1, &framebuffer);
    if (texture) glDeleteTextures(1, &texture);
    eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
    eglDestroyContext(display, context);
  }
  if (surface != EGL_NO_SURFACE) eglDestroySurface(display, surface);
  if (display != EGL_NO_DISPLAY) eglTerminate(display);
  return result;
}
