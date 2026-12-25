// SPDX-License-Identifier: GPL-3.0-or-later
// Both decoders pass through this stage after processing the EL and RPU.
#pragma once
#include "motion.hpp"
#include "playback_stats.h"
#include "pp_frame.h"
#include "evo_dovi.h"
#include <string.h>

typedef struct {
    plz_motion motion;
    AVFrame *surface[2];
    int index,has_dovi,skip;
    int64_t last_input,elapsed,budget;
    int samples;
    int64_t midpoint_us,interval_us;
    plz_anvil_stats metrics;
    evo_dovi_params metadata;
} plz_post;

static void plz_measure(plz_post *s,int w,int h){
    plz_anvil_stats *m=&s->metrics;
    if(m->quality!=s->motion.quality || m->width!=w || m->height!=h)
        *m=(plz_anvil_stats){.width=w,.height=h,.quality=s->motion.quality};
    int factor=plz_anvil_factor(m->quality,w,h);
    m->graph_width=(plz_anvil_extent(w,factor)+15)&~15;
    m->graph_height=(plz_anvil_extent(h,factor)+15)&~15;
    if(s->motion.anvil_skipped){++m->skipped;return;}
    m->latest=s->midpoint_us;m->interval=s->interval_us;
    ++m->frames;
    if(s->motion.anvil_deadline)++m->aborted;
    if(m->latest>m->interval)++m->late;
    if(m->latest>m->maximum)m->maximum=m->latest;
    m->total+=m->latest;m->budget+=m->interval;
}

static void plz_post_reset(plz_post *s){
    plz_motion_reset(&s->motion);
    for(int i=0;i<2;i++)av_frame_free(&s->surface[i]);
    *s=(plz_post){0};
}

// Decoder slots can be recycled at the very next send, including between
// a midpoint and the following original. Retain independent planar surfaces.
static AVFrame *plz_snapshot(plz_post *s,const pp_frame *src){
    int nv=src->format==PP_FRAME_NV12 || src->format==PP_FRAME_NV12_10;
    int ten=src->format==PP_FRAME_NV12_10 || src->format==PP_FRAME_YUV420P10;
    if(!nv && src->format!=PP_FRAME_YUV420P && src->format!=PP_FRAME_YUV420P10)return NULL;
    int w=src->width,h=src->height,bytes=ten?2:1;
    if(w<32 || w>4096 || h<32 || h>2160 || ((w|h)&1))return NULL;
    for(int c=0;c<(nv?2:3);c++){
        if(!src->planes[c] || src->strides[c]<bytes*(w>>(c && !nv)) ||
           (ten && (((uintptr_t)src->planes[c]|src->strides[c])&1)))return NULL;
    }
    AVFrame **slot=&s->surface[s->index^=1],*f=*slot;
    int fmt=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
    if(!f || f->width!=w || f->height!=h || f->format!=fmt){
        av_frame_free(slot);
        if(!(*slot=f=av_frame_alloc()))return NULL;
        f->width=w;f->height=h;f->format=fmt;
        if(av_frame_get_buffer(f,32)<0){av_frame_free(slot);return NULL;}
    }
    if(av_frame_make_writable(f)<0)return NULL;
    for(int c=0;c<(nv?1:3);c++)for(int y=0;y<(h>>!!c);y++)
        memcpy(f->data[c]+y*f->linesize[c],src->planes[c]+(ptrdiff_t)y*src->strides[c],bytes*(w>>!!c));
    if(nv)for(int y=0;y<h/2;y++){
        const uint8_t *uv=src->planes[1]+(ptrdiff_t)y*src->strides[1];
        uint8_t *u=f->data[1]+y*f->linesize[1],*v=f->data[2]+y*f->linesize[2];
        if(ten){
            const uint16_t *p=(const uint16_t*)uv;
            for(int x=0;x<w/2;x++){((uint16_t*)u)[x]=p[2*x];((uint16_t*)v)[x]=p[2*x+1];}
        }else{
            for(int x=0;x<w/2;x++){u[x]=uv[2*x];v[x]=uv[2*x+1];}
        }
    }
    f->color_trc=src->color_trc;
    return f;
}

static void plz_export_frame(plz_post *s,pp_frame *out,const AVFrame *frame,int64_t time){
    *out=(pp_frame){.width=frame->width,.height=frame->height,.pts_us=time,
        .format=frame->format==AV_PIX_FMT_YUV420P10LE?PP_FRAME_YUV420P10:PP_FRAME_YUV420P,
        .color_trc=frame->color_trc};
    for(int i=0;i<3;i++){out->planes[i]=frame->data[i];out->strides[i]=frame->linesize[i];}
    if(s->has_dovi){out->dovi=&s->metadata;out->dovi_size=sizeof(s->metadata);}
}

static int plz_post_pending(plz_post *s,pp_frame *out){
    if(!s->motion.queued)return 0;
    s->motion.queued=0;
    plz_export_frame(s,out,s->motion.previous,s->motion.last);
    return 1;
}

static int plz_post_frame(plz_post *s,pp_frame *out,const AVFrame *decoded){
    plz_motion *m=&s->motion;
    const int64_t pts=out->pts_us;
    if(pts==AV_NOPTS_VALUE || (out->dovi && out->dovi_size!=sizeof(s->metadata)) ||
       (decoded && (decoded->decode_error_flags || (decoded->flags&AV_FRAME_FLAG_CORRUPT)))){
        plz_post_reset(s);return 0;
    }
    // Do not keep copying 50/60 Hz surfaces or attempting very slow jobs.
    uint64_t gap=(uint64_t)pts-(uint64_t)s->last_input;
    s->last_input=pts;
    if((m->enabled && gap<32000) || s->skip){
        if(s->skip)--s->skip;
        av_frame_free(&m->previous);return 0;
    }
    int64_t start=av_gettime_relative();
    m->enabled=1;
    // Never interpolate between different Dolby transforms or peak mappings.
    if(s->has_dovi!=!!out->dovi || (out->dovi && memcmp(&s->metadata,out->dovi,offsetof(evo_dovi_params,plz_probe_token))))
        av_frame_free(&m->previous);
    s->has_dovi=!!out->dovi;
    if(s->has_dovi)memcpy(&s->metadata,out->dovi,sizeof(s->metadata));
    const AVFrame *b=decoded;
    if(!b || b->format==AV_PIX_FMT_NV12 || b->format==AV_PIX_FMT_YUVJ420P || (int)b->color_trc!=out->color_trc){
        AVFrame *surface=plz_snapshot(s,out);
        if(!surface){av_frame_free(&m->previous);return 0;}
        surface->colorspace=b?b->colorspace:AVCOL_SPC_UNSPECIFIED;
        surface->color_range=b?b->color_range:AVCOL_RANGE_UNSPECIFIED;
        b=surface;
    }
    if(!plz_interpolate(m,b,pts,start))return 0;
    s->midpoint_us=av_gettime_relative()-start;
    s->interval_us=(int64_t)gap;
    // A single late worker wakeup is common during a seek or decoder
    // startup. Back off only for sustained overruns of the lighter path.
    if(m->anvil_used || m->anvil_deadline || m->anvil_skipped)plz_measure(s,b->width,b->height);
    if(!m->anvil_used && !m->anvil_deadline){
        s->budget+=(int64_t)gap;
        s->elapsed+=s->midpoint_us;
        if(++s->samples==8){
            if(s->elapsed>s->budget)s->skip=1000000/gap;
            s->samples=0;s->elapsed=s->budget=0;
        }
    }
    plz_export_frame(s,out,m->middle,m->middle->pts);
    m->queued=1;
    return 1;
}
