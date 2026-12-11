// SPDX-License-Identifier: GPL-3.0-or-later
// Internal native HDR output after decoding/filtering. MPV owns clock/audio/seek.
#include "hdr_video.h"
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <string.h>
#include <libavutil/pixfmt.h>
#include "common/msg.h"
#include "osdep/timer.h"
#include "video/fmt-conversion.h"
#include "video/mp_image.h"
#include "video/out/vo.h"
#include "sub/osd.h"
#include "sub/draw_bmp.h"
#define PUBLIC __attribute__((visibility("default")))
static pthread_mutex_t owner_lock = PTHREAD_MUTEX_INITIALIZER;
static struct pz_hdr_video_callbacks owner;
static _Atomic int status;
PUBLIC int mpv_pleazyng_hdr_acquire(const struct pz_hdr_video_callbacks *callbacks) {
    if (!callbacks || callbacks->version != 1 || !callbacks->context || !callbacks->start ||
        !callbacks->stop || !callbacks->present || !callbacks->overlay) return 0;
    pthread_mutex_lock(&owner_lock);
    int accepted = owner.context == NULL;
    if (accepted) { owner = *callbacks; atomic_store(&status, 0); }
    pthread_mutex_unlock(&owner_lock);
    return accepted;
}
PUBLIC int mpv_pleazyng_hdr_status(void *context) {
    pthread_mutex_lock(&owner_lock);
    int result = owner.context == context && context ? atomic_load(&status) : -1;
    pthread_mutex_unlock(&owner_lock);
    return result;
}
PUBLIC void mpv_pleazyng_hdr_release(void *context) {
    pthread_mutex_lock(&owner_lock);
    if (owner.context == context) { owner = (struct pz_hdr_video_callbacks){0}; atomic_store(&status, 0); }
    pthread_mutex_unlock(&owner_lock);
}
struct output {
    struct pz_hdr_video_callbacks callbacks;
    struct mp_image *pending;
    struct mp_draw_sub_cache *subtitles;
    int64_t subtitle_change;
    int64_t retry_at;
    bool started, subtitle_visible;
};
static void draw_subtitles(struct vo *vo, struct mp_image *frame) {
    struct output *out = vo->priv;
    struct mp_osd_res res = osd_res_from_image_params(&frame->params);
    double scale = fmin(1.0, fmin(1920.0 / res.w, 1080.0 / res.h));
    res.w = MPMAX(1, (int)(res.w * scale)); res.h = MPMAX(1, (int)(res.h * scale));
    struct sub_bitmap_list *list = osd_render(vo->osd, res, frame->pts, OSD_DRAW_SUB_ONLY, mp_draw_sub_formats);
    if (list->change_id != out->subtitle_change || vo->want_redraw) {
        out->subtitle_change = list->change_id;
        bool visible = false;
        if (list->num_items) {
            if (!out->subtitles) out->subtitles = mp_draw_sub_alloc(out, vo->global);
            struct mp_rect active, dirty; int active_count, dirty_count;
            struct mp_image *image = mp_draw_sub_overlay(out->subtitles, list, &active, 1, &active_count,
                                                         &dirty, 1, &dirty_count);
            if (image && active_count) {
                out->callbacks.overlay(out->callbacks.context, image->planes[0], image->stride[0], res.w, res.h);
                visible = true;
            }
        }
        if (!visible && out->subtitle_visible) out->callbacks.overlay(out->callbacks.context, NULL, 0, 0, 0);
        out->subtitle_visible = visible;
    }
    talloc_free(list);
}
static int query(struct vo *vo, int format) {
    return imgfmt2pixfmt(format) == AV_PIX_FMT_YUV420P10;
}
static int config(struct vo *vo, struct mp_image_params *params) {
    if (!query(vo, params->imgfmt) || params->w < 2 || params->h < 2 || params->w > 3840 || params->h > 2160 ||
        (params->w & 1) || (params->h & 1) || params->color.transfer != PL_COLOR_TRC_PQ ||
        params->color.primaries != PL_COLOR_PRIM_BT_2020 || params->repr.sys != PL_COLOR_SYSTEM_BT_2020_NC ||
        params->repr.levels != PL_COLOR_LEVELS_LIMITED || params->rotate || params->p_w != params->p_h ||
        (params->chroma_location != PL_CHROMA_UNKNOWN && params->chroma_location != PL_CHROMA_LEFT &&
         params->chroma_location != PL_CHROMA_CENTER)) {
        atomic_store(&status, -1);
        return -1;
    }
    const struct mp_rect crop = params->crop;
    if ((crop.x0 || crop.y0 || crop.x1 || crop.y1) && (crop.x0 < 0 || crop.y0 < 0 || crop.x1 > params->w || crop.y1 > params->h ||
        crop.x0 >= crop.x1 || crop.y0 >= crop.y1 || ((crop.x0 | crop.y0 | crop.x1 | crop.y1) & 1))) {
        atomic_store(&status, -1);
        return -1;
    }
    return 0;
}
static int start(struct vo *vo) {
    struct output *out = vo->priv;
    pthread_mutex_lock(&owner_lock);
    out->callbacks = owner;
    pthread_mutex_unlock(&owner_lock);
    out->started = out->callbacks.context && out->callbacks.start(out->callbacks.context);
    if (!out->started) atomic_store(&status, -1);
    return out->started ? 0 : -1;
}
static bool draw(struct vo *vo, struct vo_frame *frame) {
    struct output *out = vo->priv;
    mp_image_unrefp(&out->pending);
    out->retry_at = 0;
    if (frame->current) {
        if (frame->current->dovi || config(vo, &frame->current->params) < 0) {
            atomic_store(&status, -1);
            return false;
        }
        out->pending = mp_image_new_ref(frame->current);
    }
    return true;
}
static void flip(struct vo *vo) {
    struct output *out = vo->priv;
    struct mp_image *frame = out->pending;
    if (!frame || atomic_load(&status) < 0) { out->retry_at = 0; return; }
    struct mp_image cropped = *frame;
    const struct mp_rect crop = frame->params.crop;
    if (crop.x1 && crop.y1) {
        mp_image_crop(&cropped, crop.x0, crop.y0, crop.x1, crop.y1);
        frame = &cropped;
    }
    const struct pl_hdr_metadata *hdr = &frame->params.color.hdr;
    struct pz_hdr_video_frame picture = {
        .data = {frame->planes[0], frame->planes[1], frame->planes[2]},
        .stride = {frame->stride[0], frame->stride[1], frame->stride[2]},
        .width = frame->w, .height = frame->h,
        .chroma_left = frame->params.chroma_location != PL_CHROMA_CENTER,
        .mastering = {hdr->prim.red.x, hdr->prim.red.y, hdr->prim.green.x, hdr->prim.green.y,
                      hdr->prim.blue.x, hdr->prim.blue.y, hdr->prim.white.x, hdr->prim.white.y,
                      hdr->min_luma, hdr->max_luma, hdr->max_cll, hdr->max_fall},
    };
    int result = out->callbacks.present(out->callbacks.context, &picture);
    if (result < 0) atomic_store(&status, -1);
    else if (result > 0) { atomic_store(&status, 1); draw_subtitles(vo, frame); }
    // MPV retains the current frame while paused. Retry through its interruptible
    // event wait, rather than asking for an immediate redraw: before a display
    // FPS is measured, MPV has no redraw throttle and a zero WSI extent would
    // otherwise spin without ever reaching vkAcquireNextImageKHR's timeout.
    out->retry_at = result == 0 ? mp_time_ns() + MP_TIME_MS_TO_NS(16) : 0;
    mp_image_unrefp(&out->pending);
}
static void wait_events(struct vo *vo, int64_t until_time) {
    struct output *out = vo->priv;
    if (out->retry_at) until_time = MPMIN(until_time, out->retry_at);
    vo_wait_default(vo, until_time);
}
static int control(struct vo *vo, uint32_t request, void *data) {
    struct output *out = vo->priv;
    if (request == VOCTRL_CHECK_EVENTS) {
        if (out->retry_at && mp_time_ns() >= out->retry_at) {
            out->retry_at = 0;
            vo->want_redraw = true;
        }
        return VO_TRUE;
    }
    if (request == VOCTRL_RESET) {
        out->retry_at = 0;
        mp_image_unrefp(&out->pending);
        out->subtitle_change = -1;
        if (out->subtitle_visible) out->callbacks.overlay(out->callbacks.context, NULL, 0, 0, 0);
        out->subtitle_visible = false;
        return VO_TRUE;
    }
    return VO_NOTIMPL;
}
static void close_output(struct vo *vo) {
    struct output *out = vo->priv;
    out->retry_at = 0;
    mp_image_unrefp(&out->pending);
    if (out->started) out->callbacks.stop(out->callbacks.context);
    out->started = false;
}
const struct vo_driver video_out_pleazyng_hdr = {
    .name="pleazyng-hdr", .description="Internal native PQ 10-bit video plane",
    .preinit=start, .query_format=query, .reconfig=config, .control=control,
    .draw_frame=draw, .flip_page=flip, .wait_events=wait_events,
    .uninit=close_output, .priv_size=sizeof(struct output),
};
