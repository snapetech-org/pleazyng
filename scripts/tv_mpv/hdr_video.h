// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
// The VO verifies PQ/BT.2020 non-constant-luminance, limited-range planar
// 10-bit 4:2:0 before this ABI. Data is borrowed until present returns.
struct pz_hdr_video_frame {
  const uint8_t *data[3];
  int stride[3];
  int width, height, chroma_left;
  // Rxy, Gxy, Bxy, Wxy, min/max mastering luminance, MaxCLL, MaxFALL.
  float mastering[12];
};
struct pz_hdr_video_callbacks {
  uint32_t version;
  void *context;
  int (*start)(void *);
  void (*stop)(void *);
  int (*present)(void *, const struct pz_hdr_video_frame *);
  void (*overlay)(void *, const uint8_t *, int, int, int);
};
int mpv_pleazyng_hdr_acquire(const struct pz_hdr_video_callbacks *);
int mpv_pleazyng_hdr_status(void *context);
void mpv_pleazyng_hdr_release(void *context);

// App-side presenter exported by the embedded native runtime. All Vulkan
// lifetime operations run on the MPV VO thread; geometry is posted by Flutter.
int pz_tv_hdr_video_available(void *display, void *surface);
void *pz_tv_hdr_video_create(void *display, void *surface);
int pz_tv_hdr_video_start(void *);
void pz_tv_hdr_video_stop(void *);
int pz_tv_hdr_video_present(void *, const struct pz_hdr_video_frame *);
void pz_tv_hdr_video_resize(void *, int width, int height);
void pz_tv_hdr_video_framing(void *, int cover, float zoom);
void pz_tv_hdr_video_destroy(void *);
#ifdef __cplusplus
}
#endif
