// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

struct pz_hevc_hdr_picture {
  const uint8_t* data[3];
  int stride[3];
  uint32_t id;
  int width, height, semi_planar, chroma_left;
};

void* mpv_pleazyng_hevc_hdr_open(int width, int height);
int mpv_pleazyng_hevc_hdr_send(void*, const uint8_t*, size_t, uint32_t id);
int mpv_pleazyng_hevc_hdr_receive(void*, struct pz_hevc_hdr_picture*);
void mpv_pleazyng_hevc_hdr_close(void*);

#ifdef __cplusplus
}
#endif
