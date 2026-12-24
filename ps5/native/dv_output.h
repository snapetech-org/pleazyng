// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stdint.h>
#include <stddef.h>
#include "videoout_tiles.h"
#ifdef __cplusplus
extern "C" {
#endif
enum {
    PLZ_DV_IDLE, PLZ_DV_ARMED, PLZ_DV_PROCESSING, PLZ_DV_NO_MEMORY,
    PLZ_DV_NO_PAIR, PLZ_DV_UNSUPPORTED_METADATA, PLZ_DV_INVALID_FRAME,
    PLZ_DV_PACKED
};
typedef struct { int state,width,height,packets,probeVic; } plz_dv_report;
// VideoOut replies with a block count followed by up to four EDID blocks.
enum { PLZ_VIDEOOUT_EDID_BYTES=513 };
enum { PLZ_EDID_UNAVAILABLE, PLZ_EDID_READ_FAILED, PLZ_EDID_READ };
int pleazyng_read_videoout_edid(uint8_t reply[PLZ_VIDEOOUT_EDID_BYTES]);
// The embedded presenter owns the channel through decoder shutdown.
// Queue consumes the av_malloc allocation even when it declines a frame.
typedef struct plz_dv_stream plz_dv_stream;
uint64_t pleazyng_dv_epoch(plz_dv_stream *);
void pleazyng_dv_flush(plz_dv_stream *);
int pleazyng_dv_queue(plz_dv_stream *,uint64_t epoch,const void *metadata,
                      uint16_t *yuv,size_t words,int width,int height,int64_t pts);
typedef struct {
    unsigned submitted,retired,rejected,timeouts,late,fenceTimeouts;
} plz_flip_stats;
plz_flip_stats pleazyng_flip_stats(void);
// Install the renderer's process-lifetime tile table, never a scanout address.
void pleazyng_dv_set_tilemap(const plz_tile_row *map);
int pleazyng_dv_tiled(void);
void pleazyng_dv_request(void);
plz_dv_report pleazyng_dv_status(void);
int pleazyng_dv_claim(void);
// A probe token tracks the compatibility picture only. It is never
// authorization to put a Dolby carrier on the ordinary swap chain.
void pleazyng_dv_observe_flip(uint64_t token,int64_t pts);
void pleazyng_dv_revoke(uint64_t token);
int pleazyng_dv_observed(void);
uint64_t pleazyng_dv_finish(const void *metadata,const uint16_t *yuv,int width,int height,int64_t pts);
#ifdef __cplusplus
}
#endif
