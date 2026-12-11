// SPDX-License-Identifier: GPL-3.0-or-later
// Includes the maintained VO; link with --gc-sections to test its admission
// and ownership functions without a device or the unrelated renderer symbols.
#include <assert.h>
#ifndef PLEAZYNG_HDR_VO_SOURCE
#define PLEAZYNG_HDR_VO_SOURCE "hdr_video.c"
#endif
#include PLEAZYNG_HDR_VO_SOURCE
static int started, stopped, result, presentations, references, subtitles;
static int64_t now_ns = INT64_C(1000000000), wait_until_ns;
int64_t mp_time_ns(void) { return now_ns; }
void vo_wait_default(struct vo *vo, int64_t until) { wait_until_ns = until; }
static int begin(void *context) { assert(context); ++started; return 1; }
static void end(void *context) { assert(context); ++stopped; }
static int present(void *context, const struct pz_hdr_video_frame *frame) {
    assert(context && frame && frame->width == 2 && frame->height == 2);
    ++presentations;
    return result;
}
static void overlay(void *context, const uint8_t *bytes, int stride, int w, int h) {}
enum AVPixelFormat imgfmt2pixfmt(int format) { return format == 1 ? AV_PIX_FMT_YUV420P10 : AV_PIX_FMT_YUV420P; }
struct mp_image *mp_image_new_ref(struct mp_image *image) {
    struct mp_image *copy = malloc(sizeof(*copy));
    assert(copy);
    *copy = *image;
    ++references;
    return copy;
}
void mp_image_unrefp(struct mp_image **image) {
    if (*image) { free(*image); --references; }
    *image = NULL;
    assert(references >= 0);
}
void mp_image_crop(struct mp_image *image, int x0, int y0, int x1, int y1) { abort(); }
struct mp_osd_res osd_res_from_image_params(const struct mp_image_params *params) {
    return (struct mp_osd_res){.w = params->w, .h = params->h};
}
const bool mp_draw_sub_formats[SUBBITMAP_COUNT] = {false};
struct sub_bitmap_list *osd_render(struct osd_state *osd, struct mp_osd_res res, double pts,
                                  int flags, const bool formats[SUBBITMAP_COUNT]) {
    ++subtitles;
    return calloc(1, sizeof(struct sub_bitmap_list));
}
void ta_free(void *data) { free(data); }
struct mp_draw_sub_cache *mp_draw_sub_alloc(void *parent, struct mpv_global *global) { abort(); }
struct mp_image *mp_draw_sub_overlay(struct mp_draw_sub_cache *cache, struct sub_bitmap_list *list,
                                     struct mp_rect *active, int active_max, int *active_count,
                                     struct mp_rect *dirty, int dirty_max, int *dirty_count) { abort(); }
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
    assert(start(&vo) == 0 && started == 2);
    struct mp_image image = {.w = 2, .h = 2, .params = {
        .imgfmt = 1, .w = 2, .h = 2,
        .color = {.transfer = PL_COLOR_TRC_PQ, .primaries = PL_COLOR_PRIM_BT_2020},
        .repr = {.sys = PL_COLOR_SYSTEM_BT_2020_NC, .levels = PL_COLOR_LEVELS_LIMITED}}};
    struct vo_frame frame = {.current = &image, .still = true};
    result = 0;
    assert(draw(&vo, &frame) && references == 1);
    flip(&vo);
    assert(presentations == 1 && references == 0 && subtitles == 0);
    assert(!vo.want_redraw && mpv_pleazyng_hdr_status(&identity) == 0);
    assert(video_out_pleazyng_hdr.wait_events);
    for (int attempt = 0; attempt < 32; ++attempt) {
        // Repeated instant pending results (e.g. unmapped WSI) must sleep until
        // the retry deadline even if MPV has not measured a display interval.
        assert(control(&vo, VOCTRL_CHECK_EVENTS, NULL) == VO_TRUE && !vo.want_redraw);
        video_out_pleazyng_hdr.wait_events(&vo, now_ns + MP_TIME_MS_TO_NS(1000));
        const int64_t deadline = wait_until_ns;
        assert(deadline == now_ns + MP_TIME_MS_TO_NS(16));
        // Core wakeups and earlier event deadlines are preserved.
        video_out_pleazyng_hdr.wait_events(&vo, now_ns + MP_TIME_MS_TO_NS(8));
        assert(wait_until_ns == now_ns + MP_TIME_MS_TO_NS(8));
        now_ns = deadline - 1;
        assert(control(&vo, VOCTRL_CHECK_EVENTS, NULL) == VO_TRUE && !vo.want_redraw);
        now_ns = deadline;
        assert(control(&vo, VOCTRL_CHECK_EVENTS, NULL) == VO_TRUE && vo.want_redraw);
        vo.want_redraw = false;
        if (attempt < 31) { assert(draw(&vo, &frame)); flip(&vo); }
    }
    assert(presentations == 32 && references == 0 && subtitles == 0);
    // MPV retains/repeats this same frame while paused when want_redraw is set.
    result = 1;
    assert(draw(&vo, &frame));
    flip(&vo);
    assert(presentations == 33 && references == 0 && subtitles == 1);
    assert(!vo.want_redraw && mpv_pleazyng_hdr_status(&identity) == 1);
    video_out_pleazyng_hdr.wait_events(&vo, now_ns + MP_TIME_MS_TO_NS(1000));
    assert(wait_until_ns == now_ns + MP_TIME_MS_TO_NS(1000));
    result = 0;
    assert(draw(&vo, &frame));
    flip(&vo);
    assert(presentations == 34 && !vo.want_redraw);
    assert(control(&vo, VOCTRL_RESET, NULL) == VO_TRUE && references == 0);
    video_out_pleazyng_hdr.wait_events(&vo, now_ns + MP_TIME_MS_TO_NS(1000));
    assert(wait_until_ns == now_ns + MP_TIME_MS_TO_NS(1000));
    now_ns += MP_TIME_MS_TO_NS(17);
    assert(control(&vo, VOCTRL_CHECK_EVENTS, NULL) == VO_TRUE && !vo.want_redraw);
    assert(draw(&vo, &frame) && references == 1);
    assert(control(&vo, VOCTRL_RESET, NULL) == VO_TRUE && references == 0);
    flip(&vo);
    assert(presentations == 34);
    result = -1;
    assert(draw(&vo, &frame));
    flip(&vo);
    assert(presentations == 35 && references == 0 && subtitles == 1);
    assert(!vo.want_redraw && mpv_pleazyng_hdr_status(&identity) == -1);
    close_output(&vo);
    close_output(&vo);
    assert(stopped == 2 && references == 0);
    mpv_pleazyng_hdr_release(&identity);
    puts("Native HDR VO: ownership/admission, paced paused first-frame retry, wakeup deadlines, presentation status, reset and teardown passed");
}
