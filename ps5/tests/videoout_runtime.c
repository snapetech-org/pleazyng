// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the prepared renderer itself with a scripted display port.
// Unused console entry points are discarded at link time.
#include "media/src/evo_agc_runtime.c"
#include <assert.h>

static uint64_t completed;
static int result,observations,revocations;

int32_t sceVideoOutGetFlipStatus(int32_t handle,void *status){
    assert(handle==42);
    ((uint64_t*)status)[3]=completed;
    return result;
}
void evo_boot_log(const char *fmt,...){(void)fmt;}
void pleazyng_dv_observe_flip(uint64_t token,int64_t pts){
    assert(token==27 && pts==191);
    ++observations;
}
void pleazyng_dv_revoke(uint64_t token){
    assert(token==31);
    ++revocations;
}

// Validate against the renderer's own independent scanout reader. It flushes
// the complete last tile, including padding past the active picture.
static void readback(int w,int h){
    size_t n=(size_t)w*h;
    uint32_t *pixels=malloc(n*sizeof(*pixels)),*decoded=calloc(n,sizeof(*decoded));
    uint32_t *surface=calloc(1,EVO_AGC_SCANOUT_STRIDE);
    assert(surface && pixels && decoded);
    for(size_t i=0;i<n;++i)pixels[i]=0xff000000u|(uint32_t)(i*113u);
    assert(plz_tile_carrier(PS5_tilemap,pixels,w,h,surface,EVO_AGC_SCANOUT_STRIDE/4));
    g_agc_dev.initialized=1;
    g_agc_dev.width=w;
    g_agc_dev.height=h;
    g_agc_dev.scanout_buffers[1]=(uint8_t*)surface;
    evo_agc_runtime_read_scanout(decoded,w,h);
    assert(!memcmp(pixels,decoded,n*sizeof(*pixels)));
    g_agc_dev.scanout_buffers[1]=NULL;
    free(surface);free(decoded);free(pixels);
}

int main(void){
    readback(1920,1080);
    readback(3840,2160);
    g_agc_dev.video_handle=42;
    g_agc_dev.mode_switch_what="test";
    plz_flip_sent(&plz_vo,UINT64_C(0x100000037),27,191);
    completed=0x37;
    assert(!plz_poll_flip());
    completed=plz_vo.marker;
    result=-1;
    assert(!plz_poll_flip());
    plz_flip_timeout(&plz_vo);
    assert(g_agc_dev.mode_switch_what && !observations);
    result=0;
    assert(plz_poll_flip() && plz_poll_flip());
    assert(!g_agc_dev.mode_switch_what && observations==1);
    plz_flip_stats stats=pleazyng_flip_stats();
    assert(stats.submitted==1 && stats.retired==1 && stats.timeouts==1 && stats.late==1);

    g_agc_dev.active_backbuffer=1;
    g_agc_dev.frame_active=1;
    g_agc_dev.video_pts[0]=88;
    g_agc_dev.video_pts[1]=99;
    plz_frame_probe=31;
    plz_drop_frame();
    assert(!g_agc_dev.frame_active && !plz_frame_probe && revocations==1);
    assert(g_agc_dev.active_backbuffer==1 && g_agc_dev.ui_dirty[1]);
    assert(g_agc_dev.video_pts[0]==88 && g_agc_dev.video_pts[1]==INT64_MIN);
    puts("Prepared VideoOut renderer completion and failed-frame recovery passed");
}
