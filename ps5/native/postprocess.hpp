// SPDX-License-Identifier: GPL-3.0-or-later
// Both decoders pass through this stage after processing the EL and RPU.
#pragma once
#include "motion.hpp"
#include "fel.hpp"
#include "playback_stats.h"
#include "pp_frame.h"
#include "evo_dovi.h"
#include <string.h>

typedef struct {
    plz_motion motion;
    plz_compute compute;
    AVFrame *surface[2];
    int index,has_dovi,skip;
    int64_t last_input,elapsed,budget;
    int samples;
    int64_t midpoint_us,interval_us;
    plz_anvil_stats metrics;
    evo_dovi_params metadata,midpoint_metadata;
} plz_post;

static void plz_measure(plz_post *s,int w,int h){
    plz_anvil_stats *m=&s->metrics;
    if(m->quality!=s->motion.quality || m->width!=w || m->height!=h)
        *m=(plz_anvil_stats){.width=w,.height=h,.quality=s->motion.quality};
    if(s->motion.anvil_skipped){
        ++m->skipped;
        if(s->motion.pixel_used){
            ++m->pixel_recovery;
            if(s->midpoint_us>s->interval_us)++m->pixel_recovery_late;
        }
        return;
    }
    // The adaptive policy may already have changed for the next frame.
    int factor=s->motion.anvil_factor?s->motion.anvil_factor:plz_anvil_factor(m->quality,w,h);
    m->graph_width=(plz_anvil_extent(w,factor)+15)&~15;
    m->graph_height=(plz_anvil_extent(h,factor)+15)&~15;
    if(s->motion.anvil_unavailable){++m->unavailable;return;}
    if(s->motion.pixel_used){
        m->graph_width=w;m->graph_height=h;
        ++m->cpu_applied;
    }else if(s->motion.anvil_used){
        if(s->motion.anvil_gpu)++m->gpu_applied;
        else ++m->cpu_applied;
    }
    m->latest=s->midpoint_us;m->interval=s->interval_us;
    ++m->frames;
    if(s->motion.anvil_deadline)++m->aborted;
    if(m->latest>m->interval)++m->late;
    if(m->latest>m->maximum)m->maximum=m->latest;
    m->total+=m->latest;m->budget+=m->interval;
}

static void plz_post_reset(plz_post *s){
    plz_agc_compute_detach(&s->compute);
    plz_motion_reset(&s->motion);
    for(int i=0;i<2;i++)av_frame_free(&s->surface[i]);
    *s=(plz_post){0};
}

typedef struct {
    const pp_frame *src;
    AVFrame *dst;
    int nv,ten;
} plz_snapshot_job;

static void plz_snapshot_rows(void *opaque,int job,int jobs){
    const plz_snapshot_job *copy=opaque;
    const pp_frame *src=copy->src;
    AVFrame *f=copy->dst;
    int w=f->width,h=f->height,nv=copy->nv,ten=copy->ten,bytes=1+ten;
    // Assign each chroma row and its two luma rows to the same worker.
    int first=2*((h/2)*job/jobs),end=2*((h/2)*(job+1)/jobs);
    if(nv && ten){
        plz_main10_view view={src->planes[0],src->planes[1],src->strides[0],src->strides[1],NULL,0};
        for(int y=first;y<end;y+=2)plz_read_main10_pair(&view,f,y);
    }else{
        for(int c=0;c<(nv?1:3);c++)for(int y=first>>!!c;y<(end>>!!c);y++)
            memcpy(f->data[c]+y*f->linesize[c],src->planes[c]+(ptrdiff_t)y*src->strides[c],bytes*(w>>!!c));
        if(nv)for(int y=first/2;y<end/2;y++){
            const uint8_t *uv=src->planes[1]+(ptrdiff_t)y*src->strides[1];
            uint8_t *u=f->data[1]+y*f->linesize[1],*v=f->data[2]+y*f->linesize[2];
            int x=0;
            for(;x+16<=w/2;x+=16){
                __m128i lo=_mm_loadu_si128((const __m128i*)(uv+2*x));
                __m128i hi=_mm_loadu_si128((const __m128i*)(uv+2*x+16));
                __m128i mask=_mm_set1_epi16(255);
                _mm_storeu_si128((__m128i*)(u+x),_mm_packus_epi16(_mm_and_si128(lo,mask),_mm_and_si128(hi,mask)));
                _mm_storeu_si128((__m128i*)(v+x),_mm_packus_epi16(_mm_srli_epi16(lo,8),_mm_srli_epi16(hi,8)));
            }
            for(;x<w/2;x++){u[x]=uv[2*x];v[x]=uv[2*x+1];}
        }
    }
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
    plz_snapshot_job copy={src,f,nv,ten};
    plz_motion_stage(&s->motion,h,plz_snapshot_rows,&copy);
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
    const evo_dovi_params *incoming=(const evo_dovi_params*)out->dovi;
    if(s->has_dovi!=!!incoming || (incoming &&
       (s->metadata.plz_base_trc!=incoming->plz_base_trc ||
        memcmp(&s->metadata,incoming,offsetof(evo_dovi_params,plz_probe_token)))))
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
    if(m->quality!=PLZ_PIXEL_QUALITY && !s->compute.owner)plz_agc_compute_attach(&s->compute);
    m->compute=s->compute.owner?&s->compute:NULL;
    if(!plz_interpolate(m,b,pts,start))return 0;
    s->midpoint_us=av_gettime_relative()-start;
    s->interval_us=(int64_t)gap;
    // A single late worker wakeup is common during a seek or decoder
    // startup. Back off only for sustained overruns of the lighter path.
    if(m->pixel_used || m->anvil_used || m->anvil_deadline || m->anvil_skipped || m->anvil_unavailable)plz_measure(s,b->width,b->height);
    if(!m->anvil_used && !m->anvil_deadline){
        s->budget+=(int64_t)gap;
        s->elapsed+=s->midpoint_us;
        if(++s->samples==8){
            if(s->elapsed>s->budget)s->skip=1000000/gap;
            s->samples=0;s->elapsed=s->budget=0;
        }
    }
    plz_export_frame(s,out,m->middle,m->middle->pts);
    // A synthesized midpoint can reuse the transform, never a source scanout ticket.
    if(s->has_dovi && (s->metadata.plz_probe_token || s->metadata.plz_reconstructed ||
                       s->metadata.plz_fel_profile7)){
        s->midpoint_metadata=s->metadata;
        s->midpoint_metadata.plz_probe_token=0;
        s->midpoint_metadata.plz_reconstructed=0;
        s->midpoint_metadata.plz_fel_profile7=0;
        s->midpoint_metadata.plz_fel_session=0;
        s->midpoint_metadata.plz_fel_picture=0;
        out->dovi=&s->midpoint_metadata;
    }
    m->queued=1;
    return 1;
}
