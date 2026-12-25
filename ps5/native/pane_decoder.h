// SPDX-License-Identifier: GPL-3.0-or-later
// Included in the native decoder translation unit after the regular open,
// send, receive and close functions. Preserve normal movie reordering.
// The native backend tracks one watchdog call at a time. Serialize only
// its open/send/close operations. Reordering, FEL, colour conversion and
// display run independently on the owning worker. Each extra slot has
// its own queue, bitstream filter, DPB and output surfaces.
#include <libavutil/time.h>
enum { PLZ_PANES=4 };
static struct {
    struct dec_slot extra;
    evo_vdec_native *owner;
} plz_panes[PLZ_PANES];
static int plz_pane_count;

static int plz_pane_lock(void){
    // A device stall must not trap other feeds behind a stuck driver.
    for(int i=0;i<2000;i++){
        if(!pthread_mutex_trylock(&plz_slots))return 1;
        if(evo_vdec_native_hung())break;
        av_usleep(1000);
    }
    return 0;
}

void *pleazyng_pane_open(AVCodecParameters *par){
    if(!par || (par->codec_id!=AV_CODEC_ID_HEVC && par->codec_id!=AV_CODEC_ID_H264) ||
       par->width<3000 || par->width>4096 || par->height<1600 || par->height>2160 ||
       ((par->width|par->height)&1) || par->extradata_size<=0 || !par->extradata)return NULL;
    if(!plz_pane_lock())return NULL;
    // An already active game, movie or poster owns the native path.
    if(!plz_pane_count)for(int i=0;i<NAT_CODEC_COUNT;i++)if(g_dec[i].owned){
        pthread_mutex_unlock(&plz_slots);
        return NULL;
    }
    int index=0;
    while(index<PLZ_PANES && plz_panes[index].owner)++index;
    if(index==PLZ_PANES || evo_vdec_native_hung()){
        pthread_mutex_unlock(&plz_slots);
        return NULL;
    }
    evo_vdec_open_params p={.backend=EVO_VDEC_BACKEND_NATIVE,.codec_id=par->codec_id,
        .width=par->width,.height=par->height,.avctx_params=par,.extradata=par->extradata,
        .extradata_size=par->extradata_size};
    struct dec_slot *extra=&plz_panes[index].extra;
    evo_vdec_native *v=plz_open_slot(&p,extra);
    if(v){
        plz_panes[index].owner=v;
        ++plz_pane_count;
    }else if(!evo_vdec_native_hung())slot_teardown(extra);
    pthread_mutex_unlock(&plz_slots);
    return v;
}

int pleazyng_pane_send(void *handle,const uint8_t *data,int size,int64_t pts){
    if(!handle || !plz_pane_lock())return -1;
    int rc=evo_vdec_native_hung()?-1:evo_vdec_native_send(handle,data,size,pts);
    pthread_mutex_unlock(&plz_slots);
    return rc;
}

// Borrow only until the next call. Main10 is low-aligned NV12, not P010.
int pleazyng_pane_receive(void *handle,AVFrame *frame,int direct10){
    evo_vdec_native *v=handle;
    pp_frame s={0};
    int result=evo_vdec_native_receive(v,&s);
    if(result!=1)return result;
    if(!s.width || !s.height || s.width>4096 || s.height>2160 ||
       ((s.width|s.height)&1) || s.pts_us==INT64_MIN)return -1;
    av_frame_unref(frame);
    // The worker consumes both borrowed planes before the next decoder
    // call. Do not mark this as P010, which would shift samples by six bits.
    if(s.format==PP_FRAME_NV12_10 && direct10 && !(s.width%32)){
        for(int c=0;c<2;c++){
            if(!s.planes[c] || s.strides[c]<2*(int)s.width || s.strides[c]>(1<<20))return -1;
            frame->data[c]=(uint8_t*)s.planes[c];frame->linesize[c]=s.strides[c];
        }
        frame->format=AV_PIX_FMT_NONE;frame->width=s.width;frame->height=s.height;
        frame->pts=s.pts_us;frame->color_trc=s.color_trc;
        return 2;
    }
    if(s.format==PP_FRAME_NV12_10){
        if(!plz_copy_main10(&v->display,&s))return -1;
        for(int c=0;c<3;c++){
            frame->data[c]=v->display->data[c];
            frame->linesize[c]=v->display->linesize[c];
        }
        frame->format=AV_PIX_FMT_YUV420P10LE;
    }else{
        int semi=s.format==PP_FRAME_NV12,ten=s.format==PP_FRAME_YUV420P10;
        if(!semi && !ten && s.format!=PP_FRAME_YUV420P)return -1;
        for(int c=0;c<(semi?2:3);c++){
            int row=(int)s.width*(ten?2:1)/(c && !semi?2:1);
            if(!s.planes[c] || s.strides[c]<row)return -1;
            frame->data[c]=(uint8_t*)s.planes[c];frame->linesize[c]=s.strides[c];
        }
        frame->format=semi?AV_PIX_FMT_NV12:ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
    }
    frame->width=s.width;frame->height=s.height;
    frame->pts=s.pts_us;frame->color_trc=s.color_trc;
    return 1;
}

void pleazyng_pane_close(void *handle){
    if(!handle)return;
    while(!plz_pane_lock())if(evo_vdec_native_hung())return;
    for(int i=0;i<PLZ_PANES;i++)if(handle==plz_panes[i].owner){
        if(!evo_vdec_native_hung()){
            plz_close_slot(plz_panes[i].owner);
            slot_teardown(&plz_panes[i].extra);
            plz_panes[i].owner=NULL;
            --plz_pane_count;
        }
        break;
    }
    pthread_mutex_unlock(&plz_slots);
}
