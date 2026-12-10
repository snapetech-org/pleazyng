// SPDX-License-Identifier: GPL-3.0-or-later
// Includes the maintained VO; link with --gc-sections to test its admission
// and ownership functions without a device or the unrelated renderer symbols.
#include <assert.h>
#include "hdr_video.c"
static int started, stopped;
static int begin(void *context) { assert(context); ++started; return 1; }
static void end(void *context) { assert(context); ++stopped; }
static int present(void *context, const struct pz_hdr_video_frame *frame) { return 0; }
static void overlay(void *context, const uint8_t *bytes, int stride, int w, int h) {}
enum AVPixelFormat imgfmt2pixfmt(int format) { return format == 1 ? AV_PIX_FMT_YUV420P10 : AV_PIX_FMT_YUV420P; }
void mp_image_unrefp(struct mp_image **image) { assert(!*image); }
int main(void) {
    int identity, wrong;
    struct pz_hdr_video_callbacks callbacks = {1, &identity, begin, end, present, overlay};
    assert(!mpv_pleazyng_hdr_acquire(NULL));
    assert(mpv_pleazyng_hdr_acquire(&callbacks));
    assert(!mpv_pleazyng_hdr_acquire(&callbacks));
    mpv_pleazyng_hdr_release(&wrong);
    assert(mpv_pleazyng_hdr_status(&identity) == 0);
    assert(mpv_pleazyng_hdr_status(&wrong) == -1);
    struct output output = {0};
    struct vo vo = {.priv = &output};
    assert(start(&vo) == 0 && started == 1);
    struct mp_image_params params = {.imgfmt = 1, .w = 3840, .h = 1600,
        .color = {.transfer = PL_COLOR_TRC_PQ, .primaries = PL_COLOR_PRIM_BT_2020},
        .repr = {.sys = PL_COLOR_SYSTEM_BT_2020_NC, .levels = PL_COLOR_LEVELS_LIMITED}};
    assert(config(&vo, &params) == 0);
    params.crop = (struct mp_rect){0, 0, 3840, 1600};
    assert(config(&vo, &params) == 0);
    params.crop = (struct mp_rect){20, 4, 3820, 1596};
    assert(config(&vo, &params) == 0);
    params.crop.x0 = 21;
    assert(config(&vo, &params) < 0);
    params.crop = (struct mp_rect){0, 0, 3840, 1602};
    assert(config(&vo, &params) < 0);
    params.crop = (struct mp_rect){2, 0, 0, 0};
    assert(config(&vo, &params) < 0);
    params.crop = (struct mp_rect){0};
    params.p_w = 4; params.p_h = 3;
    assert(config(&vo, &params) < 0);
    params.p_w = params.p_h = 1;
    params.color.transfer = PL_COLOR_TRC_HLG;
    assert(config(&vo, &params) < 0 && mpv_pleazyng_hdr_status(&identity) == -1);
    params.color.transfer = PL_COLOR_TRC_PQ; params.repr.sys = PL_COLOR_SYSTEM_DOLBYVISION;
    assert(config(&vo, &params) < 0);
    params.repr.sys = PL_COLOR_SYSTEM_BT_2020_NC; params.repr.levels = PL_COLOR_LEVELS_FULL;
    assert(config(&vo, &params) < 0);
    params.repr.levels = PL_COLOR_LEVELS_LIMITED; params.w = 8192;
    assert(config(&vo, &params) < 0);
    params.w = 3840; params.imgfmt = 2;
    assert(config(&vo, &params) < 0);
    close_output(&vo); assert(stopped == 1);
    close_output(&vo); assert(stopped == 1);
    mpv_pleazyng_hdr_release(&identity);
    assert(mpv_pleazyng_hdr_acquire(&callbacks));
    assert(mpv_pleazyng_hdr_status(&identity) == 0);
    mpv_pleazyng_hdr_release(&identity);
    puts("Native HDR VO: exclusive ownership, source color/size/depth admission, failure state and teardown passed");
}
