// SPDX-License-Identifier: GPL-3.0-or-later
// Portable nested HEVC decoder. No PS5 services, HDMI metadata or x86 intrinsics.
#pragma once
#include <stdbool.h>
#if defined(__ARM_NEON) && defined(__AARCH64EL__)
#include <arm_neon.h>
#endif
#include "portable_fel.h"
#include "dv_base.h"

typedef struct {
    AVCodecContext *decoder;
    AVFrame *picture[16];
    int count, enabled, lengths, threads;
    int64_t last;
    unsigned late;
    unsigned long long composed;
    plz_curve tables[3];
    uint16_t *scratch;
    size_t scratch_count;
} PlzLayers;

static void plz_layers_clear(PlzLayers *s) {
    avcodec_free_context(&s->decoder);
    while (s->count) av_frame_free(&s->picture[--s->count]);
    av_freep(&s->scratch);
    s->scratch_count = 0;
    s->last = AV_NOPTS_VALUE;
    s->late = 0;
    s->composed = 0;
}

static void plz_layers_suspend(PlzLayers *s) {
    plz_layers_clear(s);
    s->enabled = 0;
}

// One video stream, one nested access unit per packet. Retain the timestamps
// in the demuxer's time base. A second video track is never guessed to be EL.
static void plz_layers_send(PlzLayers *s, const AVPacket *base, AVRational timebase) {
    if (!s->enabled) return;
    AVPacket *unit = NULL;
    if (base) {
        if (base->pts == AV_NOPTS_VALUE) return;
        unit = plz_el_from_packet(base, s->lengths);
        if (!unit) return;
        if (!s->decoder) {
            const AVCodec *codec = avcodec_find_decoder(AV_CODEC_ID_HEVC);
            if (!codec || !(s->decoder = avcodec_alloc_context3(codec))) goto fail;
            s->decoder->max_pixels = 4096 * 2160;
            s->decoder->pkt_timebase = timebase;
            s->decoder->thread_type = FF_THREAD_SLICE;
            s->decoder->thread_count = s->threads > 0 ? (s->threads > 4 ? 4 : s->threads) : 2;
            if (avcodec_open2(s->decoder, codec, NULL) < 0) goto fail;
        }
    }
    if (!s->decoder) return;
    if (avcodec_send_packet(s->decoder, unit) < 0) goto fail;
    av_packet_free(&unit);
    for (;;) {
        AVFrame *frame = av_frame_alloc();
        if (!frame) goto fail;
        int result = avcodec_receive_frame(s->decoder, frame);
        if (result < 0) {
            av_frame_free(&frame);
            if (result == AVERROR(EAGAIN) || result == AVERROR_EOF) return;
            goto fail;
        }
        // Decode-only pictures can be references during preroll. They
        // must not consume a presentation slot or advance the last PTS.
        if (frame->flags & AV_FRAME_FLAG_DISCARD) {
            av_frame_free(&frame);
            continue;
        }
        if (s->count == 16 || frame->pts == AV_NOPTS_VALUE ||
            (s->last != AV_NOPTS_VALUE && frame->pts <= s->last)) {
            av_frame_free(&frame);
            goto fail;
        }
        s->last = frame->pts;
        s->picture[s->count++] = frame;
    }
fail:
    av_packet_free(&unit);
    plz_layers_suspend(s);
}

// The same chroma siting and 1/8-pixel weights as plz_expand in ps5/native/fel.hpp.
static void plz_expand_row(uint16_t *out, AVFrame *e, int plane, int y, enum AVChromaLocation bl) {
    int sub = plane ? 1 : 0;
    int w = e->width >> sub, h = e->height >> sub;
    int dx = plane ? plz_site_x(bl) - 2 * plz_site_x(e->chroma_location) : 0;
    int dy = (plane ? plz_site_y(bl) - 2 * plz_site_y(e->chroma_location) - 1 : -2) + 4 * (y & 1);
    int n = y / 2, other = n + (dy < 0 ? -1 : 1), wy = abs(dy);
    uint16_t *p = plz_row(e, plane, n), *q = plz_row(e, plane, other < 0 || other >= h ? n : other);
    for (int i = 0; i < w; i++) {
        int r = i + 1 < w ? i + 1 : i, l = dx < 0 ? (i ? i - 1 : i) : r;
        int center = (8 - wy) * p[i] + wy * q[i];
        int a = (8 - wy) * p[l] + wy * q[l], b = (8 - wy) * p[r] + wy * q[r];
        out[2*i] = (8*center + abs(dx)*(a-center) + 32) >> 6;
        out[2*i+1] = (8*center + (dx+4)*(b-center) + 32) >> 6;
    }
}

// Ownership of an exact timestamp match passes to the caller.
static AVFrame *plz_layers_take(PlzLayers *s, AVFrame *b) {
    if (!s->enabled || b->pts == AV_NOPTS_VALUE ||
        (b->best_effort_timestamp != AV_NOPTS_VALUE && b->best_effort_timestamp != b->pts)) return NULL;
    AVFrame *e = NULL;
    int n = 0;
    for (int i = 0; i < s->count; ++i) {
        AVFrame *frame = s->picture[i];
        if (frame->pts < b->pts) av_frame_free(&frame);
        else if (frame->pts == b->pts) e = frame;
        else s->picture[n++] = frame;
    }
    s->count = n;
    return e;
}

// A Dolby sample entry without a configuration record does not establish
// a usable base. In particular, its PQ tags cannot rule out Profile 5.
static inline int plz_dolby_sample_entry(uint32_t tag) {
    for (unsigned shift=0; shift<32; shift+=8) {
        unsigned ch=(tag>>shift)&255;
        if (ch>='A' && ch<='Z') tag |= 32u<<shift;
    }
    return tag==MKTAG('d','v','h','e') || tag==MKTAG('d','v','h','1') ||
           tag==MKTAG('d','v','a','v') || tag==MKTAG('d','v','a','1') ||
           tag==MKTAG('d','a','v','1');
}

static inline int plz_profile5(const AVDOVIDecoderConfigurationRecord *dv) {
    return dv && dv->dv_profile==5 && dv->rpu_present_flag && dv->bl_present_flag &&
           !dv->el_present_flag && !dv->dv_bl_signal_compatibility_id;
}

static const AVDOVIMetadata *plz_metadata(const AVFrame *frame) {
    const AVFrameSideData *sd=av_frame_get_side_data(frame,AV_FRAME_DATA_DOVI_METADATA);
    if(!sd || !sd->data || sd->size<sizeof(AVDOVIMetadata))return NULL;
    const AVDOVIMetadata *md=(const AVDOVIMetadata *)sd->data;
    if(sd->size<sizeof(AVDOVIRpuDataHeader) || md->header_offset>sd->size-sizeof(AVDOVIRpuDataHeader) ||
       sd->size<sizeof(AVDOVIDataMapping) || md->mapping_offset>sd->size-sizeof(AVDOVIDataMapping) ||
       sd->size<sizeof(AVDOVIColorMetadata) || md->color_offset>sd->size-sizeof(AVDOVIColorMetadata))return NULL;
    return md;
}

// 1 = genuine residual, 2 = RPU-only (P5, P7 MEL or P8.1), 0 = no transform.
// Never mistake a missing FEL picture for MEL. plz_mapping_tables validates NLQ.
static int plz_frame_tables(AVFrame *b,AVFrame *e,int profile,plz_curve *t) {
    const AVDOVIMetadata *md=plz_metadata(b);
    if(!md || !plz_fel_pair_valid(b,b) || b->pts==AV_NOPTS_VALUE ||
       (b->best_effort_timestamp!=AV_NOPTS_VALUE && b->pts!=b->best_effort_timestamp))return 0;
    if(profile==7 && e && plz_fel_pair_valid(b,e) && plz_fel_tables(md,t))return 1;
    if(profile!=5 && profile!=7 && profile!=8)return 0;
    return plz_mapping_tables(md,t,profile)?2:0;
}

// A packed destination lets the SDR presenter consume reconstructed samples
// without making an extra writable 10-bit reference or a second packing pass.
// Pitch is in samples for both formats. Store P010 explicitly little-endian
// so GLES can interpolate both bytes in normalized, filterable textures.
static inline void plz_store_code(uint8_t *dst,ptrdiff_t i,uint16_t v,int wide) {
    if(wide) {
        dst[2*i]=(uint8_t)(v<<6);
        dst[2*i+1]=(uint8_t)(v>>2);
    } else dst[i]=(uint8_t)(v>>2);
}

// Preserve the base picture's low bits through the same P010 texture path
// when no enhancement was applied. Pitch is measured in luma samples.
static inline bool plz_pack_main10(const AVFrame *f,uint8_t *luma,uint8_t *uv,int pitch) {
    if(!luma || !uv || !plz_fel_pair_valid(f,f) || pitch<f->width)return false;
    for(int y=0;y<f->height;y++) {
        const uint16_t *row=(const uint16_t *)(f->data[0]+(ptrdiff_t)y*f->linesize[0]);
        uint8_t *dst=luma+(ptrdiff_t)y*pitch*2;
        int x=0;
#if defined(__ARM_NEON) && defined(__AARCH64EL__)
        for(;x+8<=f->width;x+=8)
            vst1q_u8(dst+2*x,vreinterpretq_u8_u16(vshlq_n_u16(vld1q_u16(row+x),6)));
#endif
        for(;x<f->width;x++)plz_store_code(dst,x,row[x],1);
    }
    for(int y=0;y<f->height/2;y++) {
        const uint16_t *u=(const uint16_t *)(f->data[1]+(ptrdiff_t)y*f->linesize[1]);
        const uint16_t *v=(const uint16_t *)(f->data[2]+(ptrdiff_t)y*f->linesize[2]);
        uint8_t *dst=uv+(ptrdiff_t)y*pitch*2;
        int x=0;
#if defined(__ARM_NEON) && defined(__AARCH64EL__)
        for(;x+8<=f->width/2;x+=8) {
            uint16x8x2_t pairs=vzipq_u16(vshlq_n_u16(vld1q_u16(u+x),6),vshlq_n_u16(vld1q_u16(v+x),6));
            vst1q_u8(dst+4*x,vreinterpretq_u8_u16(pairs.val[0]));
            vst1q_u8(dst+4*x+16,vreinterpretq_u8_u16(pairs.val[1]));
        }
#endif
        for(;x<f->width/2;x++) {
            plz_store_code(dst,2*x,u[x],1);
            plz_store_code(dst,2*x+1,v[x],1);
        }
    }
    return true;
}

static inline int plz_render_picture(AVFrame *b,AVFrame *e,plz_curve *t,
                                     uint8_t *luma,uint8_t *chroma,int pitch,int wide,
                                     uint16_t **reuse,size_t *reuse_count) {
    if (luma && (!chroma || pitch<b->width))return 0;
    uint16_t *rows=NULL;
    int applied=0;
    bool owned_rows=false;
    if(e && b->width!=e->width) {
        // Four expanded rows: two luma rows at base width and two chroma rows
        // at half base width, one row beyond the old 3*width allocation.
        size_t need=(size_t)b->width*7/2;
        if(reuse && reuse_count) {
            if(*reuse_count<need) {
                uint16_t *grown=(uint16_t *)av_realloc(*reuse,need*sizeof(*grown));
                if(!grown)return 0;
                *reuse=grown;*reuse_count=need;
            }
            rows=*reuse;
        } else {
            rows=(uint16_t *)av_malloc(need*sizeof(*rows));
            if(!rows)return 0;
            owned_rows=true;
        }
    }
    const AVDOVIMetadata *md=NULL;
    uint16_t simple[3][1024];
    int polynomial=!e && t[0].plain && t[1].plain && t[2].plain;
    if(polynomial) {
        int identity=1;
        for(int c=0;c<3;++c)for(int k=0;k<1024;++k){
            simple[c][k]=plz_sample(t+c,k,0,0,0,0);
            if(simple[c][k]!=k)identity=0;
        }
        if(identity&&!luma)return 1;
    }
    // Never modify reference pictures in the HEVC decoder.
    if (!luma && av_frame_make_writable(b) < 0) goto done;
    // FFmpeg may relocate side data when copying a reference picture.
    md=plz_metadata(b);
    if(!md)goto done;
    for(int c=0;c<3;c++)t[c].curve=av_dovi_get_mapping(md)->curves+c;
    if(polynomial) {
        for(int c=0;c<3;c++)for(int y=0;y<(c?b->height/2:b->height);y++) {
            uint16_t *row=plz_row(b,c,y);
            if(luma) {
                uint8_t *dst=(c?chroma:luma)+(ptrdiff_t)y*pitch*(wide?2:1);
                for(int x=0;x<(c?b->width/2:b->width);x++)
                    plz_store_code(dst,c?2*x+c-1:x,simple[c][row[x]&1023],wide);
            } else {
                for(int x=0;x<(c?b->width/2:b->width);x++)row[x]=simple[c][row[x]&1023];
            }
        }
        return 1;
    }
    for (int y = 0; y < b->height; y += 2) {
        uint16_t *a = plz_row(b,0,y), *d = plz_row(b,0,y+1);
        uint16_t *u = plz_row(b,1,y/2), *v = plz_row(b,2,y/2);
        uint16_t *ea, *ed, *eu, *ev;
        if (!e) {
            ea=ed=eu=ev=NULL;
        } else if (rows) {
            ea = rows; ed = ea + b->width; eu = ed + b->width; ev = eu + b->width/2;
            plz_expand_row(ea,e,0,y,b->chroma_location);
            plz_expand_row(ed,e,0,y+1,b->chroma_location);
            plz_expand_row(eu,e,1,y/2,b->chroma_location);
            plz_expand_row(ev,e,2,y/2,b->chroma_location);
        } else {
            ea = plz_row(e,0,y); ed = plz_row(e,0,y+1);
            eu = plz_row(e,1,y/2); ev = plz_row(e,2,y/2);
        }
        for (int x = 0; x < b->width; x += 2) {
            int i = x/2, p = u[i], q = v[i], l = (a[x]+a[x+1]+d[x]+d[x+1]+2)/4;
            for (int k=x; k<x+2; k++) {
                uint16_t top=plz_sample(t,a[k],e?ea[k]:0,a[k],p,q);
                uint16_t bottom=plz_sample(t,d[k],e?ed[k]:0,d[k],p,q);
                if(luma) {
                    ptrdiff_t idx=(ptrdiff_t)y*pitch+k;
                    plz_store_code(luma,idx,top,wide);
                    plz_store_code(luma,idx+pitch,bottom,wide);
                } else {a[k]=top;d[k]=bottom;}
            }
            uint16_t cb=plz_sample(t+1,p,e?eu[i]:0,l,p,q);
            uint16_t cr=plz_sample(t+2,q,e?ev[i]:0,l,p,q);
            if(luma) {
                ptrdiff_t idx=(ptrdiff_t)(y/2)*pitch+x;
                plz_store_code(chroma,idx,cb,wide);
                plz_store_code(chroma,idx+1,cr,wide);
            } else {u[i]=cb;v[i]=cr;}
        }
    }
    applied = 1;
done:
    if(owned_rows)av_free(rows);
    return applied;
}

static inline int plz_map_picture(AVFrame *b,AVFrame *e,plz_curve *t) {
    return plz_render_picture(b,e,t,NULL,NULL,0,0,NULL,NULL);
}

static inline int plz_process_packed(PlzLayers *s,AVFrame *b,int profile,
                                 uint8_t *luma,uint8_t *chroma,int pitch,int wide) {
    AVFrame *e=plz_layers_take(s,b);
    int mode=plz_frame_tables(b,e,profile,s->tables);
    if(mode && !plz_render_picture(b,mode==1?e:NULL,s->tables,luma,chroma,pitch,wide,
                                   &s->scratch,&s->scratch_count))mode=0;
    if(mode==1)++s->composed;
    av_frame_free(&e);
    return mode;
}

// Drop the matching enhancement picture without reconstructing this base
// frame. Keeping the timestamp pairing intact lets a later frame recover.
static inline void plz_layers_skip(PlzLayers *s,AVFrame *b) {
    if(!s->enabled)return;
    AVFrame *e=plz_layers_take(s,b);
    av_frame_free(&e);
}
static inline int plz_process_to(PlzLayers *s,AVFrame *b,int profile,
                                 uint8_t *luma,uint8_t *chroma,int pitch) {
    return plz_process_packed(s,b,profile,luma,chroma,pitch,0);
}
static inline int plz_process_picture(PlzLayers *s,AVFrame *b,int profile) {
    return plz_process_to(s,b,profile,NULL,NULL,0);
}
static inline int plz_layers_apply(PlzLayers *s,AVFrame *b) {
    if(!s->enabled)return 0;
    return plz_process_picture(s,b,7);
}
