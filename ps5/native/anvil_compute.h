// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stddef.h>
#include <stdint.h>

enum {PLZ_REFINE_UNAVAILABLE,PLZ_REFINE_APPLIED,PLZ_REFINE_DEADLINE};

// Borrowed for one synchronous playback call. The owner keeps queue storage
// separate from these host spans, including after a fence timeout. The clock
// and deadline use the same monotonic microseconds as the decoder.
typedef struct plz_compute {
    int quality,width,height;
    float *input,*output;
    size_t input_bytes,output_bytes;
    void *context;
    int (*run)(struct plz_compute *,int64_t deadline,int64_t (*now)(void));
} plz_compute;

static inline int plz_compute_matches(const plz_compute *c,int quality,int w,int h){
    return c && c->run && c->quality==quality && c->width==w && c->height==h &&
           w>=16 && h>=16 && w<=4096 && h<=2160 && !((w|h)&15) &&
           c->input && c->output && c->input!=c->output &&
           c->input_bytes==(size_t)w*h*8*sizeof(float) &&
           c->output_bytes==(size_t)w*h*4*sizeof(float);
}
