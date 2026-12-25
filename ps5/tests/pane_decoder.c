// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the production slot adapter with a deterministic simulated
// Videodec2 session. Every compressed packet comes from the UHD fixture.
#include <assert.h>
#include <pthread.h>
#include "evo_vdec.h"
#include "../native/native_video.hpp"
typedef struct {
    struct dec_slot *slot;
    AVFrame *display;
    int64_t pts;
    int ready;
} evo_vdec_native;
static pthread_mutex_t plz_slots=PTHREAD_MUTEX_INITIALIZER;
enum { NAT_CODEC_COUNT=2 };
static struct dec_slot {int owned,allocated;} g_dec[NAT_CODEC_COUNT];
static int fail_after=-1,remaining,drains,closes,extras,deny,hung;
int evo_vdec_native_hung(void){return hung;}
static void slot_teardown(struct dec_slot* slot){
    assert(!slot->owned);
    if(slot->allocated){--extras;slot->allocated=0;}
}
static evo_vdec_native* plz_open_slot(const evo_vdec_open_params* p,struct dec_slot* extra){
    assert(p->backend==EVO_VDEC_BACKEND_NATIVE && p->width==3840 && p->height==2160);
    if(fail_after<0)return NULL;
    struct dec_slot *slot=&g_dec[p->codec_id==AV_CODEC_ID_H264];
    if(slot->owned){
        assert(!extra->owned && !extra->allocated);
        slot=extra;slot->allocated=1;++extras;
        if(deny)return NULL; // partially allocated queue
    }
    evo_vdec_native *v=calloc(1,sizeof *v);assert(v);
    slot->owned=1;v->slot=slot;remaining=fail_after;
    return v;
}
static void plz_close_slot(evo_vdec_native *v){
    assert(v->slot->owned);v->slot->owned=0;
    av_frame_free(&v->display);free(v);closes++;
}
static int evo_vdec_native_send(evo_vdec_native *v,const uint8_t *data,int size,int64_t pts){
    assert(v->slot->owned && !v->ready);
    if(!size){assert(!data);drains++;return 0;}
    assert(data && size>0 && pts>=0);
    if(!remaining--)return -1;
    v->ready=1;v->pts=pts;
    return 0;
}
static int evo_vdec_native_receive(evo_vdec_native *v,pp_frame *out){
    enum {Pitch=3840+32};
    static uint16_t y[Pitch*2160],uv[Pitch*1080];
    if(!v->ready)return 0;
    v->ready=0;
    y[Pitch]=519;uv[Pitch]=500;uv[Pitch+1]=503;
    *out=(pp_frame){.format=PP_FRAME_NV12_10,.pts_us=v->pts,.width=3840,.height=2160,
        .planes={(const uint8_t*)y,(const uint8_t*)uv},.strides={2*Pitch,2*Pitch}};
    return 1;
}
#include "../native/pane_decoder.h"
void pane_test_start(int count){
    assert(!plz_pane_count && !extras && !g_dec[0].owned);
    drains=closes=0;fail_after=count;
}
void pane_test_end(int expected_drain){
    assert(closes==1 && drains==expected_drain && !g_dec[0].owned && !plz_pane_count && !extras);
    fail_after=-1;
}
void pane_test_adapter(void){
    uint8_t config[]={1,2,3};
    AVCodecParameters par={.codec_id=AV_CODEC_ID_HEVC,.width=3840,.height=2160,
        .extradata=config,.extradata_size=sizeof config};
    pane_test_start(1);
    g_dec[1].owned=1;assert(!pleazyng_pane_open(&par));g_dec[1].owned=0;
    void* handle=pleazyng_pane_open(&par);
    assert(handle);
    deny=1;assert(!pleazyng_pane_open(&par) && !extras);deny=0;
    hung=1;assert(!pleazyng_pane_open(&par));hung=0;
    void *b=pleazyng_pane_open(&par), *c=pleazyng_pane_open(&par), *d=pleazyng_pane_open(&par);
    assert(b && c && d && extras==3 && !pleazyng_pane_open(&par));
    pleazyng_pane_close(c);assert(extras==2);
    par.codec_id=AV_CODEC_ID_H264;
    c=pleazyng_pane_open(&par);assert(c && g_dec[1].owned && extras==2);
    pleazyng_pane_close(c);pleazyng_pane_close(b);pleazyng_pane_close(d);
    assert(!extras && !g_dec[1].owned && closes==4 && plz_pane_count==1);
    closes=0;
    AVFrame *frame=av_frame_alloc();assert(frame);
    assert(!pleazyng_pane_send(handle,config,sizeof config,12345));
    assert(pleazyng_pane_receive(handle,frame,1)==2 && !((evo_vdec_native*)handle)->display);
    assert(frame->format==AV_PIX_FMT_NONE && !frame->data[2] && frame->pts==12345);
    assert(*(uint16_t*)(frame->data[1]+frame->linesize[1]+2)==503);
    remaining=1;
    assert(!pleazyng_pane_send(handle,config,sizeof config,12345));
    assert(pleazyng_pane_receive(handle,frame,0)==1);
    assert(frame->pts==12345 && frame->format==AV_PIX_FMT_YUV420P10LE);
    assert(*(uint16_t*)(frame->data[0]+frame->linesize[0])==519);
    assert(*(uint16_t*)(frame->data[1]+frame->linesize[1])==500);
    assert(*(uint16_t*)(frame->data[2]+frame->linesize[2])==503);
    av_frame_free(&frame);
    pleazyng_pane_close(handle);
    pane_test_end(0);
}
