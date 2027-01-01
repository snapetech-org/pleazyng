// SPDX-License-Identifier: GPL-3.0-or-later
// C implementation used by the embedded FFmpeg video decoder. Input is one
// access unit per packet, with nested HEVC in Dolby's UNSPEC63 NALs.
#pragma once
#include <libavcodec/avcodec.h>
#include <libavutil/dovi_meta.h>
#include <math.h>
#include <pthread.h>
#include "dv_output.h"
#include <string.h>
#include <immintrin.h>
#include <libavutil/cpu.h>
// FFmpeg 7.1.1's internal slice pool. It is linked by the pinned static build
// but slicethread.h is not installed by FFmpeg's make install.
typedef struct AVSliceThread AVSliceThread;
extern int avpriv_slicethread_create(AVSliceThread **,void *,void (*)(void *,int,int,int,int),void (*)(void *),int);
extern void avpriv_slicethread_free(AVSliceThread **);
extern void avpriv_slicethread_execute(AVSliceThread *,int,int);
// Borrowed only during the synchronous slice job. A separate Cr plane
// distinguishes planar FFmpeg references from native interleaved UV.
typedef struct {
    const uint8_t *luma,*chroma;
    int y_stride,uv_stride;
    const uint8_t *cr;
    int cr_stride;
} plz_main10_view;

static inline int plz_nv12_10_valid(const plz_main10_view *v,int w,int h){
    return v && v->luma && v->chroma && !v->cr &&
           w>0 && w<=4096 && h>0 && h<=2160 && !((w|h)&1) &&
           v->y_stride>=2*w && v->uv_stride>=2*w &&
           !(((uintptr_t)v->chroma|v->uv_stride)&1);
}

typedef struct {
    AVFrame *b,*e;
    void *tables;
    int fast;
    uint16_t *opponent;
    const plz_main10_view *native;
} plz_job;


// The main player's software fallback defaults to four HEVC frame
// workers. At UHD allow three more base pictures in flight, still within
// the EL queue. Leave live/slice, pane and nondefault settings alone.
static inline int plz_base_threads(int width,int height,int requested,int type){
    return requested==4 && type==FF_THREAD_FRAME && (int64_t)width*height>1920*1080?7:requested;
}

// The decoder owner alone drains frames and updates the PTS queue. One
// owned nested packet can be in avcodec_send_packet while the owner maps
// an earlier, uniquely matched EL. Never call receive, flush or close on
// that context until the send has finished. No extra frame-thread delay.
typedef struct {
    pthread_t worker;
    pthread_mutex_t lock;
    pthread_cond_t changed;
    AVCodecContext *ctx;
    AVPacket *packet;
    int stop,result;
} plz_el_sender;

static void *plz_send_loop(void *opaque){
    plz_el_sender *s=opaque;
    pthread_mutex_lock(&s->lock);
    for(;;){
        while(!s->packet && !s->stop)pthread_cond_wait(&s->changed,&s->lock);
        if(s->stop)break;
        AVPacket *packet=s->packet;
        pthread_mutex_unlock(&s->lock);
        int result=avcodec_send_packet(s->ctx,packet);
        pthread_mutex_lock(&s->lock);
        s->result=result;
        av_packet_free(&s->packet);
        pthread_cond_signal(&s->changed);
    }
    pthread_mutex_unlock(&s->lock);
    return NULL;
}
static plz_el_sender *plz_sender_open(AVCodecContext *ctx){
    plz_el_sender *s=av_mallocz(sizeof(*s));
    if(!s)return NULL;
    s->ctx=ctx;
    if(pthread_mutex_init(&s->lock,NULL))goto fail;
    if(pthread_cond_init(&s->changed,NULL))goto mutex;
    if(!pthread_create(&s->worker,NULL,plz_send_loop,s))return s;
    pthread_cond_destroy(&s->changed);
mutex:
    pthread_mutex_destroy(&s->lock);
fail:
    av_free(s);
    return NULL;
}
static int plz_send_wait(plz_el_sender *s){
    pthread_mutex_lock(&s->lock);
    while(s->packet)pthread_cond_wait(&s->changed,&s->lock);
    int result=s->result;
    pthread_mutex_unlock(&s->lock);
    return result;
}
static void plz_sender_close(plz_el_sender *s){
    plz_send_wait(s);
    pthread_mutex_lock(&s->lock);
    s->stop=1;
    pthread_cond_signal(&s->changed);
    pthread_mutex_unlock(&s->lock);
    pthread_join(s->worker,NULL);
    pthread_cond_destroy(&s->changed);
    pthread_mutex_destroy(&s->lock);
    av_free(s);
}

typedef struct {
    int enabled, length_bytes, count, preview;
    int auto_output,auto_attempted;
    enum AVChromaLocation native_chroma;
    AVCodecContext *ctx;
    AVFrame *queue[16];
    plz_el_sender *sender;
    int pending,unresolved;
    int64_t stamps[16];
    AVSliceThread *workers;
    plz_job job;
    plz_dv_slice pack;
    void *packJob;
    uint16_t *scratch;
    size_t scratchBytes;
    void *curveStorage;
    AVBufferPool *displayPool;
    size_t displayBytes;
    // Only a presenter with atomic DV signalling may bind this at open.
    plz_dv_stream *output;
    uint64_t probeToken,frameToken;
} plz_fel;

static void plz_fel_reset(plz_fel *f,int close){
    if(f->sender){
        plz_sender_close(f->sender);
        f->sender=NULL;
    }
    f->pending=f->unresolved=f->auto_attempted=0;
    if(f->probeToken)pleazyng_dv_revoke(f->probeToken);
    f->probeToken=f->frameToken=0;
    av_freep(&f->scratch);
    av_freep(&f->curveStorage);
    f->scratchBytes=0;
    av_buffer_pool_uninit(&f->displayPool);
    f->displayBytes=0;
    if(f->output)pleazyng_dv_flush(f->output);
    while(f->count)av_frame_free(&f->queue[--f->count]);
    if(close){
        avcodec_free_context(&f->ctx);
        if(f->workers)avpriv_slicethread_free(&f->workers);
        memset(f,0,sizeof(*f));
    }else if(f->ctx)avcodec_flush_buffers(f->ctx);
}

static int plz_start(const uint8_t *p,int len,int at){
    for(int i=at;i<=len-3;i++)
        if(!p[i] && !p[i+1] && p[i+2]==1)return i;
    return len;
}

static AVPacket *plz_el_packet(const uint8_t *p,int size,int bytes){
    if(!p || size<5 || size>(32<<20) || bytes<0 || bytes>4)return NULL;
    AVPacket *out=NULL;
    int off=bytes?0:plz_start(p,size,0),used=0;
    while(off<size){
        int first,end;
        if(bytes){
            if(size-off<bytes)goto bad;
            unsigned n=0;
            for(int j=0;j<bytes;++j)n=(n<<8)|p[off++];
            if(n>(unsigned)(size-off))goto bad;
            first=off;end=off+(int)n;
        }else{
            first=off+3;end=plz_start(p,size,first);
        }
        off=end;
        if(end-first<2)goto bad;
        if((p[first]&0xfe)!=126)continue;
        first+=2;
        if(end-first<3 || (p[first]&128) || !(p[first+1]&7))goto bad;
        if(!out){
            out=av_packet_alloc();
            if(!out || av_new_packet(out,size+size/4)<0)goto bad;
        }
        if(out->size-used-4<end-first)goto bad;
        memcpy(out->data+used,"\0\0\0\1",4);
        memcpy(out->data+used+4,p+first,end-first);
        used+=4+end-first;
    }
    if(out)av_shrink_packet(out,used);
    return out;
bad:
    av_packet_free(&out);return NULL;
}

// Nested pictures inherit the access unit's presentation eligibility.
// Still send preroll packets so later pictures can reference them.
static AVPacket *plz_el_from_packet(const AVPacket *base,int bytes){
    // A corrupt access unit cannot establish a reliable residual, even
    // when the nested NAL headers still parse.
    if(base->flags&AV_PKT_FLAG_CORRUPT)return NULL;
    AVPacket *unit=plz_el_packet(base->data,base->size,bytes);
    if(unit){
        unit->pts=base->pts;
        unit->dts=base->dts;
        unit->flags|=base->flags&AV_PKT_FLAG_DISCARD;
        if(base->pts==AV_NOPTS_VALUE)unit->flags|=AV_PKT_FLAG_DISCARD;
    }
    return unit;
}

static void plz_fel_drain(plz_fel *f,int sent){
    if(sent<0){f->unresolved=-1;return;}
    for(;;){
        AVFrame *a=av_frame_alloc();
        if(!a || avcodec_receive_frame(f->ctx,a)<0){av_frame_free(&a);break;}
        // Decode-only inputs may produce no output. Never retire a visible
        // stamp for preroll, even if a later picture reuses its timestamp.
        if(a->pts==AV_NOPTS_VALUE || (a->flags&AV_FRAME_FLAG_DISCARD)){
            av_frame_free(&a);continue;
        }
        // Retain undecoded input stamps across B-frame reordering. If
        // correspondence is lost, use synchronous decoding until reset.
        if(f->unresolved>=0){
            int i=0;
            while(i<f->unresolved && f->stamps[i]!=a->pts)++i;
            if(i==f->unresolved)f->unresolved=-1;
            else f->stamps[i]=f->stamps[--f->unresolved];
        }
        if(a->decode_error_flags || (a->flags&AV_FRAME_FLAG_CORRUPT)){
            av_frame_free(&a);continue;
        }
        if(f->count==16){
            av_frame_free(&f->queue[0]);
            memmove(f->queue,f->queue+1,15*sizeof(a));--f->count;
        }
        f->queue[f->count++]=a;
    }
}
static void plz_fel_sync(plz_fel *f){
    if(f->pending){
        f->pending=0;
        plz_fel_drain(f,plz_send_wait(f->sender));
    }
}

static void plz_fel_feed(plz_fel *f,const AVPacket *packet){
    if(!f->enabled)return;
    plz_fel_sync(f);
    AVPacket *el=NULL;
    if(packet){
        el=plz_el_from_packet(packet,f->length_bytes);
        if(!el)return;
        if(!f->ctx){
            const AVCodec *hevc=avcodec_find_decoder(AV_CODEC_ID_HEVC);
            if(!hevc || !(f->ctx=avcodec_alloc_context3(hevc)))goto done;
            f->ctx->pkt_timebase=(AVRational){1,1000000};
            f->ctx->thread_count=2;
            f->ctx->thread_type=FF_THREAD_SLICE;
            f->ctx->max_pixels=4096*2304;
            if(avcodec_open2(f->ctx,hevc,NULL)<0){
                avcodec_free_context(&f->ctx);goto done;
            }
        }
    }
    if(!f->ctx)goto done;
    if(el && !(el->flags&AV_PKT_FLAG_DISCARD) && f->unresolved>=0){
        if(f->unresolved==16)f->unresolved=-1;
        else f->stamps[f->unresolved++]=el->pts;
    }
    // No lookahead on low-delay streams, previews or an EOS drain.
    if(el && !f->preview && f->count && f->unresolved>0){
        if(!f->sender)f->sender=plz_sender_open(f->ctx);
        plz_el_sender *s=f->sender;
        if(s){
            pthread_mutex_lock(&s->lock);
            s->packet=el;
            f->pending=1;
            pthread_cond_signal(&s->changed);
            pthread_mutex_unlock(&s->lock);
            return;
        }
        f->unresolved=-1;
    }
    plz_fel_drain(f,avcodec_send_packet(f->ctx,el));
done:
    av_packet_free(&el);
}

static AVFrame *plz_fel_take(plz_fel *f,int64_t pts){
    AVFrame *a=NULL;
    if(f->pending){
        int ready=0;
        for(int i=0;i<f->count;i++)if(f->queue[i]->pts==pts)ready=1;
        // A second picture with this timestamp might still be in the
        // decoder. Collect its output before applying ambiguity checks.
        for(int i=0;i<f->unresolved;i++)if(f->stamps[i]==pts)ready=0;
        if(!ready)plz_fel_sync(f);
    }
    int keep=0,matches=0;
    for(int i=0;i<f->count;i++){
        AVFrame *item=f->queue[i];
        if(item->pts>pts)f->queue[keep++]=item;
        else if(pts!=AV_NOPTS_VALUE && item->pts==pts && ++matches==1)a=item;
        else av_frame_free(&item);
    }
    // Multiple pictures with one PTS cannot be disambiguated by decode order.
    if(matches>1)av_frame_free(&a);
    // A duplicate already submitted but held in the reorder buffer also
    // makes this match ambiguous.
    for(int i=0;a && i<f->unresolved;i++)if(f->stamps[i]==pts)av_frame_free(&a);
    f->count=keep;
    return a;
}

typedef struct {
    float mapped[1024],residual[1024],denom;
    uint16_t single[1024];
    int plain,identity,low[3],high[3];
    int8_t mmr[1024];
    float coeff[3][7];
    const AVDOVIReshapingCurve *curve;
} plz_curve;

static int plz_mapping_tables(const AVDOVIMetadata *md,plz_curve *table,int profile){
    if(!md)return 0;
    const AVDOVIRpuDataHeader *h=av_dovi_get_header(md);
    const AVDOVIDataMapping *m=av_dovi_get_mapping(md);
    if((profile!=0 && profile!=5 && profile!=7 && profile!=8) || h->bl_bit_depth!=10 || h->coef_log2_denom>32)return 0;
    if(profile!=5 && av_dovi_get_color(md)->signal_color_space==2)return 0;
    if(profile==5 && (h->vdr_rpu_profile!=0 || !h->bl_video_full_range_flag ||
       av_dovi_get_color(md)->signal_color_space!=2))return 0;
    if((profile==5 || profile==8) ? !h->disable_residual_flag : (h->disable_residual_flag || h->el_bit_depth!=10 ||
       m->nlq_method_idc!=AV_DOVI_NLQ_LINEAR_DZ))return 0;
    const float unit=1.f/(1ULL<<h->coef_log2_denom);
    int active=0;
    for(int c=0;c<3;c++){
        plz_curve *t=&table[c];
        const AVDOVIReshapingCurve *cv=t->curve=m->curves+c;
        const AVDOVINLQParams *n=m->nlq+c;
        if(cv->num_pivots<2 || cv->num_pivots>9 || n->nlq_offset>1023)return 0;
        if(profile==7 && (n->nlq_offset || n->linear_deadzone_slope || n->linear_deadzone_threshold ||
            n->vdr_in_max!=(UINT64_C(1)<<h->coef_log2_denom)))return 0;
        if(n->linear_deadzone_slope || n->linear_deadzone_threshold)active=1;
        t->denom=unit;
        for(int j=1;j<cv->num_pivots;j++)
            if(cv->pivots[j]<=cv->pivots[j-1] || cv->pivots[j]>1023)return 0;
        // Every MMR input has its own pivot interval.
        for(int k=0;k<3;k++){
            table[k].low[c]=cv->pivots[0];
            table[k].high[c]=cv->pivots[cv->num_pivots-1];
        }
        t->plain=1;
        int s=0;
        for(int i=0;i<1024;i++){
            int code=i<t->low[c]?t->low[c]:i>t->high[c]?t->high[c]:i;
            while(s+2<cv->num_pivots && code>=cv->pivots[s+1])s++;
            // The Dolby mapping domain divides by two to the bit depth.
            float x=code/1024.f;
            if(cv->mapping_idc[s]==AV_DOVI_MAPPING_POLYNOMIAL && cv->poly_order[s]<=2){
                const int64_t *p=cv->poly_coef[s];
                t->mapped[i]=unit*(p[0]+x*(p[1]+x*(cv->poly_order[s]==2?p[2]:0)));
                t->mmr[i]=-1;
            }else if(cv->mapping_idc[s]==AV_DOVI_MAPPING_MMR && cv->mmr_order[s]>=1 && cv->mmr_order[s]<=3){
                t->plain=0;
                t->mmr[i]=(int8_t)s;
                t->mapped[i]=cv->mmr_constant[s]*unit;
            }else return 0;
            if(profile){t->residual[i]=0;continue;}
            int r=i-(int)n->nlq_offset;
            float mag=(fabsf((float)r)-.5f)*n->linear_deadzone_slope+n->linear_deadzone_threshold;
            t->residual[i]=(r==0?0:r<0?-unit:unit)*fminf(mag,(float)n->vdr_in_max);
        }
        if(!t->plain && cv->num_pivots==2){
            for(int j=0;j<3;j++)for(int k=0;k<7;k++)
                t->coeff[j][k]=j<cv->mmr_order[0]?(float)cv->mmr_coef[0][j][k]:0;
        }
    }
    return profile!=0 || active;
}
static int plz_fel_tables(const AVDOVIMetadata *md,plz_curve *table){
    return plz_mapping_tables(md,table,0);
}

static inline float plz_input(const plz_curve *t,int c,int code){
    code&=1023;
    return (code<t->low[c]?t->low[c]:code>t->high[c]?t->high[c]:code)/1024.f;
}
static inline float plz_unquantized(const plz_curve *t,int bl,int el,int y,int u,int v){
    bl&=1023;
    float result=t->mapped[bl];
    int piece=t->mmr[bl];
    if(piece>=0){
        const AVDOVIReshapingCurve *cv=t->curve;
        float a=plz_input(t,0,y),b=plz_input(t,1,u),c=plz_input(t,2,v);
        float basis[]={a,b,c,a*b,a*c,b*c,a*b*c};
        for(int j=0;j<cv->mmr_order[piece];j++){
            float dot=0;
            for(int k=0;k<7;k++){
                float x=basis[k];
                dot+=cv->mmr_coef[piece][j][k]*(j==0?x:j==1?x*x:x*x*x);
            }
            result+=t->denom*dot;
        }
    }
    float low=t->curve->pivots[0]/1024.f;
    float high=t->curve->pivots[t->curve->num_pivots-1]/1024.f;
    result=(result<low?low:result>high?high:result)+t->residual[el&1023];
    return result<=0?0:result>=1?1:result;
}
static inline uint16_t plz_code(float value,unsigned scale){
    unsigned code=(unsigned)(value*scale+.5f);
    return (uint16_t)(code<scale?code:scale-1);
}
static inline uint16_t plz_sample(const plz_curve *t,int bl,int el,int y,int u,int v){
    return plz_code(plz_unquantized(t,bl,el,y,u,v),1024);
}
static inline uint16_t plz_both(const plz_curve *t,int bl,int el,int y,int u,int v,uint16_t *full){
    float x=plz_unquantized(t,bl,el,y,u,v);
    *full=plz_code(x,4096);
    return plz_code(x,1024);
}
static inline uint16_t *plz_row(AVFrame *a,int c,int y){
    return (uint16_t *)(a->data[c]+(ptrdiff_t)y*a->linesize[c]);
}

static inline __m128 plz_values(const uint16_t *row){
    __m128i samples=_mm_unpacklo_epi16(_mm_loadl_epi64((const __m128i*)row),_mm_setzero_si128());
    return _mm_cvtepi32_ps(samples);
}
static inline __m128 plz_normal(const uint16_t *row){
    return plz_values(row)*_mm_set1_ps(1.f/1024);
}

// Four 10-bit luma samples. Clamp the polynomial once when preparing the table.
static inline __m128 plz_four(const float *lut,const uint16_t *p){
    return _mm_set_ps(lut[p[3]&1023],lut[p[2]&1023],lut[p[1]&1023],lut[p[0]&1023]);
}
static inline __m128i plz_four_luma(const plz_curve *t,const uint16_t *a,const uint16_t *e){
    __m128 x=plz_four(t->mapped,a)+plz_four(t->residual,e);
    return _mm_cvttps_epi32(x*_mm_set1_ps(1024)+_mm_set1_ps(.5f));
}
static inline void plz_luma(const plz_curve *t,uint16_t *a,const uint16_t *e){
    __m128i v=_mm_packs_epi32(plz_four_luma(t,a,e),plz_four_luma(t,a+4,e+4));
    _mm_storeu_si128((__m128i*)a,_mm_min_epi16(_mm_set1_epi16(1023),_mm_max_epi16(_mm_setzero_si128(),v)));
}

// The half-resolution enhancement grid is left-sited. Apply each
// chroma plane's own position in addition to the layer displacement.
// Track eighths of a sample and round only after both passes.
static inline int plz_site_x(enum AVChromaLocation p){
    return p==AVCHROMA_LOC_CENTER || p==AVCHROMA_LOC_TOP || p==AVCHROMA_LOC_BOTTOM;
}
static inline int plz_site_y(enum AVChromaLocation p){
    if(p==AVCHROMA_LOC_TOPLEFT || p==AVCHROMA_LOC_TOP)return 0;
    return p==AVCHROMA_LOC_BOTTOMLEFT || p==AVCHROMA_LOC_BOTTOM?2:1;
}
static inline __m128i plz_mix8(__m128i a,__m128i b,int weight){
    return _mm_add_epi16(_mm_slli_epi16(a,3),_mm_mullo_epi16(_mm_sub_epi16(b,a),_mm_set1_epi16(weight)));
}
static inline __m128i plz_vertical(const uint16_t *p,const uint16_t *q,int weight){
    return plz_mix8(_mm_loadu_si128((const __m128i*)p),_mm_loadu_si128((const __m128i*)q),weight);
}
#ifdef __clang__
#define PLZ_WIDE __attribute__((target("avx2")))
#else
#define PLZ_WIDE __attribute__((target("avx2"),optimize("fp-contract=off")))
#endif
// Full-width integer path for aligned horizontal sample sites. Reuse
// each vertical result as the next iteration's left neighbour. All
// intermediates fit in 16 bits. Only the final output is rounded.
PLZ_WIDE static inline __m256i plz_vertical16(const uint16_t *p,const uint16_t *q,int weight){
    const __m256i a=_mm256_loadu_si256((const __m256i*)p);
    const __m256i b=_mm256_loadu_si256((const __m256i*)q);
    return _mm256_add_epi16(_mm256_slli_epi16(a,3),
                           _mm256_mullo_epi16(_mm256_sub_epi16(b,a),_mm256_set1_epi16(weight)));
}
PLZ_WIDE static int plz_expand16(uint16_t *dst,const uint16_t *p,const uint16_t *q,int w,int weight){
    if(w<32)return 0;
    int i=0;
    __m256i a=plz_vertical16(p,q,weight);
    for(;i+32<=w;i+=16){
        const __m256i b=plz_vertical16(p+i+16,q+i+16,weight);
        // PALIGNR operates within each 128-bit lane. Supply sample 8 to
        // the low lane and sample 16 to the high lane, including the seam.
        const __m256i next=_mm256_alignr_epi8(_mm256_permute2x128_si256(a,b,0x21),a,2);
        const __m256i left=_mm256_srli_epi16(_mm256_add_epi16(a,_mm256_set1_epi16(4)),3);
        const __m256i right=_mm256_srli_epi16(_mm256_add_epi16(
            _mm256_add_epi16(a,next),_mm256_set1_epi16(8)),4);
        const __m256i first=_mm256_unpacklo_epi16(left,right);
        const __m256i last=_mm256_unpackhi_epi16(left,right);
        _mm256_storeu_si256((__m256i*)(dst+2*i),_mm256_permute2x128_si256(first,last,0x20));
        _mm256_storeu_si256((__m256i*)(dst+2*i+16),_mm256_permute2x128_si256(first,last,0x31));
        a=b;
    }
    return i;
}
static inline void plz_expand(uint16_t *dst,AVFrame *e,int plane,int y,enum AVChromaLocation bl,int wide){
    int w=e->width>>!!plane,h=e->height>>!!plane;
    int dx=plane?plz_site_x(bl)-2*plz_site_x(e->chroma_location):0;
    int dy=(plane?plz_site_y(bl)-2*plz_site_y(e->chroma_location)-1:-2)+4*(y&1);
    int n=y/2,other=n+(dy<0?-1:1),wy=abs(dy);
    uint16_t *p=plz_row(e,plane,n),*q=plz_row(e,plane,other<0||other>=h?n:other);
    int i=wide && !dx?plz_expand16(dst,p,q,w,wy):0;
    // At zero horizontal offset the two positions are exactly the
    // vertical sample and its midpoint with the next. Round only once.
    if(!dx)for(;i+8<w;i+=8){
        __m128i a=plz_vertical(p+i,q+i,wy),next=plz_vertical(p+i+1,q+i+1,wy);
        __m128i left=_mm_srli_epi16(_mm_add_epi16(a,_mm_set1_epi16(4)),3);
        __m128i right=_mm_srli_epi16(_mm_add_epi16(_mm_add_epi16(a,next),_mm_set1_epi16(8)),4);
        _mm_storeu_si128((__m128i*)(dst+2*i),_mm_unpacklo_epi16(left,right));
        _mm_storeu_si128((__m128i*)(dst+2*i+8),_mm_unpackhi_epi16(left,right));
    }
    for(;i<w;i++){
        int l=dx<0?(i?i-1:i):(i+1<w?i+1:i),r=i+1<w?i+1:i;
        if(i && i+8<w){
            __m128i a=plz_vertical(p+i,q+i,wy),rounding=_mm_set1_epi16(32);
            __m128i next=plz_vertical(p+i+1,q+i+1,wy);
            __m128i first=dx?plz_mix8(a,dx<0?plz_vertical(p+l,q+l,wy):next,abs(dx)):_mm_slli_epi16(a,3);
            __m128i second=plz_mix8(a,next,dx+4);
            // 1023 * 64 + 32 fits in an unsigned 16-bit lane.
            __m128i left=_mm_srli_epi16(_mm_add_epi16(first,rounding),6);
            __m128i right=_mm_srli_epi16(_mm_add_epi16(second,rounding),6);
            _mm_storeu_si128((__m128i*)(dst+2*i),_mm_unpacklo_epi16(left,right));
            _mm_storeu_si128((__m128i*)(dst+2*i+8),_mm_unpackhi_epi16(left,right));
            i+=7;
        }else{
            int center=(8-wy)*p[i]+wy*q[i];
            int first=(8-wy)*p[l]+wy*q[l],second=(8-wy)*p[r]+wy*q[r];
            dst[2*i]=(8*center+abs(dx)*(first-center)+32)>>6;
            dst[2*i+1]=(8*center+(dx+4)*(second-center)+32)>>6;
        }
    }
}

// Quantize twice from the same reconstructed samples. Deriving either
// output from the other loses residual detail near rounding boundaries.
static inline __m128i plz_codes(__m128 value,float scale){
    __m128 codes=value*_mm_set1_ps(scale)+_mm_set1_ps(.5f);
    return _mm_cvttps_epi32(_mm_min_ps(_mm_set1_ps(scale-1),codes));
}
static inline __m128 plz_fel_clamp_unit4(__m128 x){
    return _mm_min_ps(_mm_set1_ps(1),_mm_max_ps(_mm_setzero_ps(),x));
}
static inline void plz_dual_luma(const plz_curve *t,uint16_t *a,const uint16_t *e,uint16_t *full){
    __m128 l=plz_fel_clamp_unit4(plz_four(t->mapped,a)+plz_four(t->residual,e));
    __m128 r=plz_fel_clamp_unit4(plz_four(t->mapped,a+4)+plz_four(t->residual,e+4));
    if(full)_mm_storeu_si128((__m128i*)full,_mm_packs_epi32(plz_codes(l,4096),plz_codes(r,4096)));
    _mm_storeu_si128((__m128i*)a,_mm_packs_epi32(plz_codes(l,1024),plz_codes(r,1024)));
}
// A polynomial on each plane has no cross-channel inputs. Its clamped
// lookup can be shared between display and independent carrier rounding.
static inline void plz_plain_row(const plz_curve *t,uint16_t *a,const uint16_t *e,uint16_t *full,int w){
    int x=0;
    for(;x+8<=w;x+=8)plz_dual_luma(t,a+x,e+x,full?full+x:NULL);
    for(;x<w;x++){
        float v=t->mapped[a[x]&1023]+t->residual[e[x]&1023];
        v=v<=0?0:v>=1?1:v;
        a[x]=plz_code(v,1024);
        if(full)full[x]=plz_code(v,4096);
    }
}
static inline void plz_chroma(const plz_curve *t,uint16_t *out,const uint16_t *el,
                              const __m128 *basis,uint16_t *full){
    // Use the scalar summation order for all outputs so arming the carrier
    // never changes compatibility pixels near rounding boundaries.
    __m128 v=_mm_set1_ps(t->mapped[0]);
    for(int j=0;j<t->curve->mmr_order[0];j++){
        __m128 dot=_mm_setzero_ps();
        for(int k=0;k<7;k++){
            __m128 x=basis[k];
            __m128 power=x;
            if(j>0)power*=x;
            if(j>1)power*=x;
            dot+=_mm_set1_ps((float)t->curve->mmr_coef[0][j][k])*power;
        }
        v+=_mm_set1_ps(t->denom)*dot;
    }
    v=_mm_min_ps(_mm_set1_ps(1023.f/1024),_mm_max_ps(_mm_setzero_ps(),v));
    if(el)v=plz_fel_clamp_unit4(v+plz_four(t->residual,el));
    if(full){
        __m128i hi=plz_codes(v,4096);
        _mm_storel_epi64((__m128i*)full,_mm_packs_epi32(hi,hi));
    }
    if(out){
        __m128i lo=plz_codes(v,1024);
        _mm_storel_epi64((__m128i*)out,_mm_packs_epi32(lo,lo));
    }
}

// Populate exactly two luma rows and their shared chroma row. Do this in
// the worker that consumes them so we never serialize a second whole-frame
// pass over the display surface. The UV stride can include decoder padding.
static inline void plz_load_main10_pair(const plz_main10_view *src,int w,int y,
                                        uint16_t *top,uint16_t *bottom,uint16_t *u,uint16_t *v){
    const uint8_t *first=src->luma+(ptrdiff_t)y*src->y_stride;
    memcpy(top,first,w*2);
    memcpy(bottom,first+src->y_stride,w*2);
    const uint16_t *uv=(const uint16_t*)(src->chroma+(ptrdiff_t)(y/2)*src->uv_stride);
    if(src->cr){
        memcpy(u,uv,w);
        memcpy(v,src->cr+(ptrdiff_t)(y/2)*src->cr_stride,w);
        return;
    }
    int x=0;
    for(;x+8<=w/2;x+=8){
        __m128i lo=_mm_loadu_si128((const __m128i*)(uv+2*x));
        __m128i hi=_mm_loadu_si128((const __m128i*)(uv+2*x+8));
        // Sign-extend each 16-bit word so signed packing preserves all bits.
        __m128i a=_mm_srai_epi32(_mm_slli_epi32(lo,16),16);
        __m128i b=_mm_srai_epi32(_mm_slli_epi32(hi,16),16);
        _mm_storeu_si128((__m128i*)(u+x),_mm_packs_epi32(a,b));
        _mm_storeu_si128((__m128i*)(v+x),_mm_packs_epi32(_mm_srai_epi32(lo,16),_mm_srai_epi32(hi,16)));
    }
    for(;x<w/2;x++){u[x]=uv[2*x];v[x]=uv[2*x+1];}
}

static inline void plz_read_main10_pair(const plz_main10_view *src,AVFrame *dst,int y){
    plz_load_main10_pair(src,dst->width,y,plz_row(dst,0,y),plz_row(dst,0,y+1),
                         plz_row(dst,1,y/2),plz_row(dst,2,y/2));
}

// An eight-sample chroma group consumes two 16-sample luma rows. The
// nonlinear terms are identical for Cb and Cr, even when their MMR orders
// differ. Share the products, preserving the scalar dot-product order and
// rounding to ten and twelve bits independently. No FMA contraction.
PLZ_WIDE static inline __m256i plz_indices8(const uint16_t *src){
    __m128i code=_mm_and_si128(_mm_loadu_si128((const __m128i*)src),_mm_set1_epi16(1023));
    return _mm256_cvtepu16_epi32(code);
}
PLZ_WIDE static inline __m256 plz_lookup8(const float *table,const uint16_t *src){
    return _mm256_i32gather_ps(table,plz_indices8(src),4);
}
PLZ_WIDE static inline void plz_store8(uint16_t *dst,__m256 x,int scale){
    __m256 rounded=x*_mm256_set1_ps((float)scale)+_mm256_set1_ps(.5f);
    __m256i code=_mm256_cvttps_epi32(_mm256_min_ps(rounded,_mm256_set1_ps((float)(scale-1))));
    _mm_storeu_si128((__m128i*)dst,_mm_packs_epi32(_mm256_castsi256_si128(code),_mm256_extracti128_si256(code,1)));
}
PLZ_WIDE static inline void plz_finish8(const plz_curve *t,__m256 value,const uint16_t *el,
                                         uint16_t *display,uint16_t *full){
    value=_mm256_min_ps(_mm256_max_ps(value,_mm256_setzero_ps()),_mm256_set1_ps(1023.f/1024));
    if(el)value=_mm256_min_ps(_mm256_set1_ps(1),_mm256_max_ps(_mm256_setzero_ps(),
                       value+plz_lookup8(t->residual,el)));
    if(display)plz_store8(display,value,1024);
    if(full)plz_store8(full,value,4096);
}
PLZ_WIDE static inline void plz_wide_luma(const plz_curve *t,uint16_t *a,const uint16_t *e,uint16_t *full){
    for(int offset=0;offset<16;offset+=8){
        __m256 value=plz_lookup8(t->mapped,a+offset)+plz_lookup8(t->residual,e+offset);
        value=_mm256_min_ps(_mm256_set1_ps(1),_mm256_max_ps(_mm256_setzero_ps(),value));
        if(full)plz_store8(full+offset,value,4096);
        plz_store8(a+offset,value,1024);
    }
}
// Letterbox bars and flat graphics often repeat whole groups. Only
// reuse a result within this row pair, after comparing every input word,
// including both expanded residual rows. No temporal or RPU cache.
static inline int plz_periodic(const uint16_t *row,int pitch){
    return row[0]==row[pitch] && row[pitch-1]==row[8*pitch-1] &&
           !memcmp(row,row+pitch,7*pitch*sizeof(*row));
}
PLZ_WIDE static inline void plz_repeat_group(uint16_t *row,int pitch){
    if(pitch==16){
        __m256i v=_mm256_loadu_si256((const __m256i*)row);
        for(int i=1;i<8;++i)_mm256_storeu_si256((__m256i*)(row+i*16),v);
    }else{
        __m128i v=_mm_loadu_si128((const __m128i*)row);
        for(int i=1;i<8;++i)_mm_storeu_si128((__m128i*)(row+i*8),v);
    }
}
PLZ_WIDE static void plz_plain_wide(const plz_curve *t,uint16_t *a,const uint16_t *e,uint16_t *full,int w){
    int x=0;
    for(;x+16<=w;x+=16){
        // Independent curves need only this plane and its residual.
        // Compare before overwriting the base, and retain both roundings.
        const int repeat=!(x&127) && x+128<=w && plz_periodic(a+x,16) && plz_periodic(e+x,16);
        plz_wide_luma(t,a+x,e+x,full?full+x:NULL);
        if(repeat){
            plz_repeat_group(a+x,16);
            if(full)plz_repeat_group(full+x,16);
            x+=112;
        }
    }
    if(x<w)plz_plain_row(t,a+x,e+x,full?full+x:NULL,w-x);
}
PLZ_WIDE static int plz_wide_row(const plz_curve *t,int width,uint16_t *a,uint16_t *d,
    uint16_t *u,uint16_t *v,const uint16_t *ea,const uint16_t *ed,const uint16_t *eu,const uint16_t *ev,
    uint16_t *first,uint16_t *second,uint16_t *cb,uint16_t *cr){
#ifdef __clang__
#pragma clang fp contract(off)
#endif
    const int nu=t[1].curve->mmr_order[0],nv=t[2].curve->mmr_order[0];
    const int order=nu>nv?nu:nv;
    const __m256 unit=_mm256_set1_ps(1.f/1024);
    const __m256 denom=_mm256_set1_ps(t->denom);
    const __m256 lo=_mm256_set1_ps(t->low[0]/1024.f),hi=_mm256_set1_ps(t->high[0]/1024.f);
    int x=0;
    for(;x+16<=width;x+=16){
        const int i=x/2;
        int repeat=!(x&127) && x+128<=width && plz_periodic(a+x,16) &&
            plz_periodic(d+x,16) && plz_periodic(u+i,8) && plz_periodic(v+i,8) &&
            (!ea || (plz_periodic(ea+x,16) && plz_periodic(ed+x,16) &&
                     plz_periodic(eu+i,8) && plz_periodic(ev+i,8)));
        __m256i top=_mm256_loadu_si256((const __m256i*)(a+x));
        __m256i bottom=_mm256_loadu_si256((const __m256i*)(d+x));
        __m256i sum=_mm256_madd_epi16(_mm256_add_epi16(top,bottom),_mm256_set1_epi16(1));
        __m256 l=_mm256_cvtepi32_ps(_mm256_srli_epi32(_mm256_add_epi32(sum,_mm256_set1_epi32(2)),2))*unit;
        l=_mm256_min_ps(hi,_mm256_max_ps(lo,l));
        __m256 p=_mm256_cvtepi32_ps(plz_indices8(u+i))*unit,q=_mm256_cvtepi32_ps(plz_indices8(v+i))*unit;
        __m256 u1=_mm256_setzero_ps(),v1=u1,u2=u1,v2=u1,u3=u1,v3=u1;
        // Specialize cubic MMR, keeping each channel's original addition order.
        if(order==3){
#define PLZ_CUBIC_TERM(k,x) do { \
            const __m256 base=(x),square=base*base,cube=square*base; \
            u1+=_mm256_set1_ps(t[1].coeff[0][k])*base; \
            v1+=_mm256_set1_ps(t[2].coeff[0][k])*base; \
            u2+=_mm256_set1_ps(t[1].coeff[1][k])*square; \
            v2+=_mm256_set1_ps(t[2].coeff[1][k])*square; \
            u3+=_mm256_set1_ps(t[1].coeff[2][k])*cube; \
            v3+=_mm256_set1_ps(t[2].coeff[2][k])*cube; \
        }while(0)
            PLZ_CUBIC_TERM(0,l);PLZ_CUBIC_TERM(1,p);PLZ_CUBIC_TERM(2,q);
            PLZ_CUBIC_TERM(3,l*p);PLZ_CUBIC_TERM(4,l*q);PLZ_CUBIC_TERM(5,p*q);PLZ_CUBIC_TERM(6,l*p*q);
#undef PLZ_CUBIC_TERM
        }else{
            __m256 basis[]={l,p,q,l*p,l*q,p*q,l*p*q};
            for(int k=0;k<7;k++){
                __m256 base=basis[k];
                u1+=_mm256_set1_ps(t[1].coeff[0][k])*base;
                v1+=_mm256_set1_ps(t[2].coeff[0][k])*base;
                if(order<2)continue;
                __m256 square=base*base;
                u2+=_mm256_set1_ps(t[1].coeff[1][k])*square;
                v2+=_mm256_set1_ps(t[2].coeff[1][k])*square;
            }
        }
        __m256 blue=_mm256_set1_ps(t[1].mapped[0])+denom*u1;
        __m256 red=_mm256_set1_ps(t[2].mapped[0])+denom*v1;
        if(nu>=2)blue+=denom*u2;
        if(nv>=2)red+=denom*v2;
        if(nu==3)blue+=denom*u3;
        if(nv==3)red+=denom*v3;
        plz_finish8(t+1,blue,eu?eu+i:NULL,eu?u+i:NULL,cb?cb+i:NULL);
        plz_finish8(t+2,red,ev?ev+i:NULL,ev?v+i:NULL,cr?cr+i:NULL);
        if(ea){
            plz_wide_luma(t,a+x,ea+x,first?first+x:NULL);
            plz_wide_luma(t,d+x,ed+x,second?second+x:NULL);
        }
        if(repeat){
            if(ea){
                plz_repeat_group(a+x,16);plz_repeat_group(d+x,16);
                plz_repeat_group(u+i,8);plz_repeat_group(v+i,8);
                if(first){plz_repeat_group(first+x,16);plz_repeat_group(second+x,16);}
            }
            // A single-layer carrier has already filled the luma plane.
            if(cb){plz_repeat_group(cb+i,8);plz_repeat_group(cr+i,8);}
            x+=112;
        }
    }
    return x;
}
#undef PLZ_WIDE

// A Profile 8.4 luma curve can start above zero and end below 1023.
// MMR clips the rounded 2x2 average, not the four individual samples.
static inline __m128 plz_mmr_luma(const plz_curve *t,__m128i sum){
    __m128 l=_mm_cvtepi32_ps(_mm_srli_epi32(_mm_add_epi32(sum,_mm_set1_epi32(2)),2))*_mm_set1_ps(1.f/1024);
    return _mm_min_ps(_mm_set1_ps(t->high[0]/1024.f),_mm_max_ps(_mm_set1_ps(t->low[0]/1024.f),l));
}

// Many HDR10-compatible and MEL curves preserve the input codes. Only
// select the shift when all 1024 entries agree at the requested precision.
static inline void plz_single_row(const plz_curve *t,const uint16_t *src,uint16_t *dst,int width,int full){
    int x=0;
    if(t->identity){
        for(;x+8<=width;x+=8){
            __m128i v=_mm_and_si128(_mm_loadu_si128((const __m128i*)(src+x)),_mm_set1_epi16(1023));
            if(full)v=_mm_slli_epi16(v,2);
            _mm_storeu_si128((__m128i*)(dst+x),v);
        }
    }
    for(;x<width;x++)dst[x]=t->single[src[x]&1023];
}

static void plz_rows(void *opaque,int job,int thread,int jobs,int threads){
    (void)thread;(void)threads;
    plz_job *j=opaque;
    AVFrame *b=j->b,*e=j->e;
    plz_curve *t=j->tables;
    uint16_t temp[3*4096];
    // An SDR pane needs a mapped opponent picture without a carrier.
    // Single-layer tables have zero residual at every code.
    if(!e && !j->opponent)memset(temp,0,b->width*sizeof(*temp));
    for(int y=(b->height/2*job/jobs)*2;y<(b->height/2*(job+1)/jobs)*2;y+=2){
        uint16_t *a,*d,*u,*v;
        if(j->native && !e && j->opponent){
            // No residual or display write. Reuse the worker's EL scratch
            // for one NV12 pair, leaving the decoder reference untouched.
            a=temp;d=a+b->width;u=d+b->width;v=u+b->width/2;
            plz_load_main10_pair(j->native,b->width,y,a,d,u,v);
        }else{
            if(j->native)plz_read_main10_pair(j->native,b,y);
            u=plz_row(b,1,y/2);v=plz_row(b,2,y/2);
            a=plz_row(b,0,y);d=plz_row(b,0,y+1);
        }
        uint16_t *ea=NULL,*ed=NULL,*eu=NULL,*ev=NULL;
        if(e && e->width!=b->width){
            ea=temp;ed=ea+b->width;eu=ed+b->width;ev=eu+b->width/2;
            plz_expand(ea,e,0,y,b->chroma_location,j->fast==2);plz_expand(ed,e,0,y+1,b->chroma_location,j->fast==2);
            plz_expand(eu,e,1,y/2,b->chroma_location,j->fast==2);plz_expand(ev,e,2,y/2,b->chroma_location,j->fast==2);
        }else if(e){
            eu=plz_row(e,1,y/2);ev=plz_row(e,2,y/2);
            ea=plz_row(e,0,y);ed=plz_row(e,0,y+1);
        }else if(!j->opponent)ea=ed=eu=ev=temp;
        if(!e && !j->opponent && t[0].plain && t[1].plain && t[2].plain){
            plz_single_row(t,a,a,b->width,0);
            plz_single_row(t,d,d,b->width,0);
            plz_single_row(t+1,u,u,b->width/2,0);
            plz_single_row(t+2,v,v,b->width/2,0);
            continue;
        }
        if(e && t[0].plain && t[1].plain && t[2].plain && j->fast){
            int w=b->width,n=w*b->height;
            uint16_t *first=j->opponent?j->opponent+y*w:NULL;
            uint16_t *cb=j->opponent?j->opponent+n+(y/2)*(w/2):NULL;
            void (*map)(const plz_curve*,uint16_t*,const uint16_t*,uint16_t*,int)=
                j->fast==2?plz_plain_wide:plz_plain_row;
            map(t,a,ea,first,w);
            map(t,d,ed,first?first+w:NULL,w);
            map(t+1,u,eu,cb,w/2);
            map(t+2,v,ev,cb?cb+n/4:NULL,w/2);
            continue;
        }
        int x=0;
        if(j->opponent){
            const int pixels=b->width*b->height;
            uint16_t *first=j->opponent+y*b->width,*second=first+b->width;
            uint16_t *cb=j->opponent+pixels+(y/2)*(b->width/2),*cr=cb+pixels/4;
            // For MEL and single-layer streams, only write the 12-bit buffer.
            // Plain curves depend on one channel and can be quantized once.
            if(!e && t[0].plain){
                plz_single_row(t,a,first,b->width,1);
                plz_single_row(t,d,second,b->width,1);
                if(t[1].plain && t[2].plain){
                    plz_single_row(t+1,u,cb,b->width/2,1);
                    plz_single_row(t+2,v,cr,b->width/2,1);
                    continue;
                }
            }
            if(j->fast==2)x=plz_wide_row(t,b->width,a,d,u,v,ea,ed,eu,ev,first,second,cb,cr);
            if(j->fast)for(;x+8<=b->width;x+=8){
                int i=x/2;
                __m128i y0=_mm_loadu_si128((const __m128i*)(a+x)),y1=_mm_loadu_si128((const __m128i*)(d+x));
                __m128i sum=_mm_madd_epi16(_mm_add_epi16(y0,y1),_mm_set1_epi16(1));
                __m128 divisor=_mm_set1_ps(1024);
                __m128 l=plz_mmr_luma(t,sum);
                __m128 p=plz_values(u+i)/divisor,q=plz_values(v+i)/divisor;
                __m128 basis[]={l,p,q,l*p,l*q,p*q,l*p*q};
                if(!e){
                    plz_chroma(t+1,NULL,NULL,basis,cb+i);
                    plz_chroma(t+2,NULL,NULL,basis,cr+i);
                    continue;
                }
                plz_chroma(t+1,u+i,eu+i,basis,cb+i);
                plz_chroma(t+2,v+i,ev+i,basis,cr+i);
                plz_dual_luma(t,a+x,ea+x,first+x);
                plz_dual_luma(t,d+x,ed+x,second+x);
            }
            for(;x<b->width;x+=2){
                int i=x/2,p=u[i],q=v[i],l=(a[x]+a[x+1]+d[x]+d[x+1]+2)/4;
                if(!e){
                    if(!t->plain)for(int k=x;k<x+2;k++){
                        plz_both(t,a[k],0,a[k],p,q,first+k);
                        plz_both(t,d[k],0,d[k],p,q,second+k);
                    }
                    plz_both(t+1,p,0,l,p,q,cb+i);
                    plz_both(t+2,q,0,l,p,q,cr+i);
                    continue;
                }
                for(int k=x;k<x+2;k++){
                    a[k]=plz_both(t,a[k],ea[k],a[k],p,q,first+k);
                    d[k]=plz_both(t,d[k],ed[k],d[k],p,q,second+k);
                }
                u[i]=plz_both(t+1,p,eu[i],l,p,q,cb+i);
                v[i]=plz_both(t+2,q,ev[i],l,p,q,cr+i);
            }
            continue;
        }
        if(j->fast==2)x=plz_wide_row(t,b->width,a,d,u,v,ea,ed,eu,ev,NULL,NULL,NULL,NULL);
        if(j->fast)for(;x+8<=b->width;x+=8){
            const int i=x/2;
            __m128i y0=_mm_loadu_si128((const __m128i*)(a+x)),y1=_mm_loadu_si128((const __m128i*)(d+x));
            __m128i sum=_mm_madd_epi16(_mm_add_epi16(y0,y1),_mm_set1_epi16(1));
            __m128 l=plz_mmr_luma(t,sum);
            __m128 p=plz_normal(u+i),q=plz_normal(v+i);
            __m128 basis[]={l,p,q,l*p,l*q,p*q,l*p*q};
            plz_chroma(t+1,u+i,eu+i,basis,NULL);
            plz_chroma(t+2,v+i,ev+i,basis,NULL);
            plz_luma(t,a+x,ea+x);
            plz_luma(t,d+x,ed+x);
        }
        for(;x<b->width;x+=2){
            int i=x/2,p=u[i],q=v[i],l=(a[x]+a[x+1]+d[x]+d[x+1]+2)/4;
            for(int k=x;k<x+2;k++){
                a[k]=plz_sample(t,a[k],ea[k],a[k],p,q);
                d[k]=plz_sample(t,d[k],ed[k],d[k],p,q);
            }
            u[i]=plz_sample(t+1,p,eu[i],l,p,q);
            v[i]=plz_sample(t+2,q,ev[i],l,p,q);
        }
    }
}

static int plz_fel_pair_valid(const AVFrame *b,const AVFrame *e){
    if(!b || !e || e->width<=0 || e->height<=0 || e->width>4096 || e->height>2160 ||
       e->decode_error_flags || (e->flags&(AV_FRAME_FLAG_CORRUPT|AV_FRAME_FLAG_DISCARD)) ||
       b->width<=0 || b->height<=0 || b->format!=AV_PIX_FMT_YUV420P10LE || e->format!=b->format ||
       (b->width|b->height)&1 || b->width>4096 || b->height>2160 ||
       b->decode_error_flags || (b->flags&(AV_FRAME_FLAG_CORRUPT|AV_FRAME_FLAG_DISCARD)))return 0;
    // The queue matched the EL by packet PTS. A conflicting decoder
    // timestamp can put that residual on the wrong base picture. Calls
    // with a single surface only check its pixel layout.
    if(b!=e && e->best_effort_timestamp!=AV_NOPTS_VALUE &&
       e->best_effort_timestamp!=e->pts)return 0;
    for(int i=0;i<3;i++){
        if(!b->data[i] || !e->data[i] || b->linesize[i]<2*(b->width>>!!i) ||
           e->linesize[i]<2*(e->width>>!!i) ||
           (((uintptr_t)b->data[i]|(uintptr_t)e->data[i]|b->linesize[i]|e->linesize[i])&1))return 0;
    }
    if(b->width==e->width && b->height==e->height)return 1;
    return b->width==e->width*2 && b->height==e->height*2 && !((e->width|e->height)&1);
}

static void plz_worker(void *opaque,int job,int thread,int jobs,int threads){
    plz_fel *f=opaque;
    if(f->pack)f->pack(f->packJob,job,jobs);
    else plz_rows(&f->job,job,thread,jobs,threads);
}
static void plz_dispatch(void *opaque,plz_dv_slice slice,void *job,int count){
    plz_fel *f=opaque;
    if(!f->workers){slice(job,0,1);return;}
    f->packJob=job;
    f->pack=slice;
    avpriv_slicethread_execute(f->workers,count,0);
    f->pack=NULL;
    f->packJob=NULL;
}
// Both presentation paths synchronously pack the planes into a separate
// raster. Retain one scratch buffer across frames, never across a seek.
static uint16_t *plz_opponent_buffer(plz_fel *f,size_t bytes){
    if(f->scratchBytes!=bytes){
        av_freep(&f->scratch);
        f->scratch=av_malloc(bytes);
        f->scratchBytes=f->scratch?bytes:0;
    }
    return f->scratch;
}

static void plz_map_rows(plz_fel *f,AVFrame *b,AVFrame *e,plz_curve *t,uint16_t *opponent,
                         const plz_main10_view *native){
    if(!e)for(int c=0;c<3;c++)if(t[c].plain){
        t[c].identity=1;
        for(int k=0;k<1024;k++){
            uint16_t hi,lo=plz_both(t+c,k,0,0,0,0,&hi);
            t[c].single[k]=opponent?hi:lo;
            if(t[c].single[k]!=k*(opponent?4:1))t[c].identity=0;
        }
    }
    int fast=t[0].plain && !t[1].plain && !t[2].plain;
    for(int c=1;c<3;c++){
        const AVDOVIReshapingCurve *cv=t[c].curve;
        if(cv->num_pivots!=2 || cv->pivots[0] || cv->pivots[1]!=1023)fast=0;
    }
    int independent=e && t[0].plain && t[1].plain && t[2].plain;
    if(independent)fast=1;
    if(fast)for(int c=0;c<(independent?3:1);c++){
        const float low=t->low[c]/1024.f,high=t->high[c]/1024.f;
        for(int k=0;k<1024;k++)t[c].mapped[k]=fminf(high,fmaxf(low,t[c].mapped[k]));
    }
    if(fast && b->width>=16 && (av_get_cpu_flags()&AV_CPU_FLAG_AVX2))fast=2;
    if(!f->workers && b->width>=960)
        avpriv_slicethread_create(&f->workers,f,plz_worker,NULL,4);
    f->job=(plz_job){b,e,t,fast,opponent,native};
    if(f->workers)avpriv_slicethread_execute(f->workers,12,0);
    else plz_rows(&f->job,0,0,1,1);
    f->job=(plz_job){0};
}

// HEVC references frequently remain in the decoder's picture buffer. Avoid
// allocating and copying a full reference on the decode thread. Each worker
// copies its own pair just before mapping it, while the old buffers are held.
// Replace only the video planes. Side data (including the live RPU), timing,
// colour and crop fields stay attached to the original AVFrame.
static int plz_map_display(plz_fel *f,AVFrame *b,AVFrame *e,plz_curve *t,uint16_t *opponent,
                           const plz_main10_view *native){
    if(av_frame_is_writable(b)){
        plz_map_rows(f,b,e,t,opponent,native);
        return 1;
    }
    if(!b->buf[0] || b->extended_data!=b->data || b->nb_extended_buf || b->hw_frames_ctx)return 0;
    const int ys=FFALIGN(2*b->width,64),cs=FFALIGN(b->width,64);
    const size_t ybytes=(size_t)ys*b->height+64,cbytes=(size_t)cs*(b->height/2)+64;
    const size_t bytes=ybytes+2*cbytes;
    if(f->displayBytes!=bytes){
        av_buffer_pool_uninit(&f->displayPool);
        f->displayBytes=bytes;
    }
    if(!f->displayPool)f->displayPool=av_buffer_pool_init(bytes,av_buffer_allocz);
    AVBufferRef *out=f->displayPool?av_buffer_pool_get(f->displayPool):NULL;
    if(!out)return 0;
    const plz_main10_view source={b->data[0],b->data[1],b->linesize[0],b->linesize[1],b->data[2],b->linesize[2]};
    AVBufferRef *previous[AV_NUM_DATA_POINTERS];
    memcpy(previous,b->buf,sizeof(previous));
    memset(b->buf,0,sizeof(b->buf));
    b->buf[0]=out;
    b->data[0]=out->data;
    b->data[1]=out->data+ybytes;
    b->data[2]=b->data[1]+cbytes;
    b->linesize[0]=ys;b->linesize[1]=b->linesize[2]=cs;
    for(int i=3;i<AV_NUM_DATA_POINTERS;i++){b->data[i]=NULL;b->linesize[i]=0;}
    plz_map_rows(f,b,e,t,opponent,native?native:&source);
    for(int i=0;i<AV_NUM_DATA_POINTERS;i++)av_buffer_unref(&previous[i]);
    return 1;
}

// Workers join before the next picture. Reuse storage, rebuilding all
// mapping and residual values from the current picture's metadata.
static plz_curve *plz_frame_curves(plz_fel *f){
    if(!f->curveStorage)f->curveStorage=av_malloc(3*sizeof(plz_curve));
    return (plz_curve*)f->curveStorage;
}

static int plz_compose_planes(plz_fel *f,AVFrame *b,AVFrame *e,const AVDOVIMetadata *md,uint16_t *opponent,
                              const plz_main10_view *native){
    if(!plz_fel_pair_valid(b,e))return 0;
    plz_curve *t=plz_frame_curves(f);
    if(!t || !plz_fel_tables(md,t))return 0;
    return plz_map_display(f,b,e,t,opponent,native);
}

static inline int plz_pts_match(const AVFrame *b,int64_t pts){
    if(!b || pts==AV_NOPTS_VALUE)return 0;
    int64_t stamp=b->best_effort_timestamp!=AV_NOPTS_VALUE?b->best_effort_timestamp:b->pts;
    return stamp==AV_NOPTS_VALUE || stamp==pts;
}

static inline int plz_compose(plz_fel *f,AVFrame *b,AVFrame *e,const AVDOVIMetadata *md){
    return plz_compose_planes(f,b,e,md,NULL,NULL);
}

// Once per foreground segment. A failed or manually stopped session
// must not keep rearming itself on every RPU. A seek starts a new segment.
static inline void plz_auto_output(plz_fel *f,int w,int h){
    if(!f->auto_output || f->auto_attempted || f->preview || f->output)return;
    // Decode can start before the renderer publishes its tile map or
    // display grant. Do not spend the segment's attempt on an absent port.
    if(pleazyng_dv_status().state==PLZ_DV_ARMED)f->auto_attempted=1;
    else if(pleazyng_dv_auto_ready()){
        f->auto_attempted=1;
        pleazyng_dv_auto_start(w,h);
    }
}

static inline int plz_compose_source_timed(plz_fel *f,AVFrame *b,AVFrame *e,const AVDOVIMetadata *md,
                                           int64_t pts,const plz_main10_view *native){
    // Leave the carrier test armed until a valid timestamp-matched pair
    // arrives. Invalid surfaces also skip the full-resolution allocation.
    f->frameToken=0;
    if(!e || !plz_pts_match(b,pts) || e->pts!=pts || !plz_fel_pair_valid(b,e))return 0;
    // An independent pane must never consume a foreground analyzer request.
    if(f->preview)return plz_compose_planes(f,b,e,md,NULL,native);
    plz_auto_output(f,b->width,b->height);
    int probe=pleazyng_dv_claim();
    if(!probe && !f->output)return plz_compose_planes(f,b,e,md,NULL,native);
    uint64_t epoch=f->output?pleazyng_dv_epoch(f->output):0;
    uint16_t *full=plz_opponent_buffer(f,(size_t)b->width*b->height*3);
    int composed=plz_compose_planes(f,b,e,md,full,native);
    if(probe)f->probeToken=f->frameToken=pleazyng_dv_finish_sliced(
        composed?md:NULL,full,b->width,b->height,pts,0,plz_dispatch,f);
    if(f->output && composed && full)
        pleazyng_dv_queue_borrowed(f->output,epoch,md,full,(size_t)b->width*b->height*3/2,
                                   b->width,b->height,pts,0,plz_dispatch,f);
    return composed;
}

static inline int plz_compose_timed(plz_fel *f,AVFrame *b,AVFrame *e,const AVDOVIMetadata *md,int64_t pts){
    return plz_compose_source_timed(f,b,e,md,pts,NULL);
}

// Keep the display's native 10-bit reference intact. Compute the 12-bit
// opponent picture directly from the source, including cross-channel MMR.
// Also called on the first eligible RPU for automatic output selection.
static inline int plz_single_wanted(const plz_fel *f){
    return !f->preview && (f->output || pleazyng_dv_status().state==PLZ_DV_ARMED ||
                           (f->auto_output && !f->auto_attempted && pleazyng_dv_auto_ready()));
}

// P5 has no usable compatible base. Its IPT conversion must remain active.
// For P7 and P8 an explicit Off selects the original transfer and suppresses
// both reshaping and the per-shot peak, except on a requested diagnostic.
static inline int plz_apply_rpu(const plz_fel *f,int profile){
    return profile==5 || f->auto_output || plz_single_wanted(f);
}
static inline uint64_t plz_single_source_carrier(plz_fel *f,AVFrame *src,const AVDOVIMetadata *md,
                                                 int profile,int64_t pts,const plz_main10_view *native){
    if(!md || !plz_pts_match(src,pts) || !plz_single_wanted(f) ||
       (profile!=5 && profile!=7 && profile!=8))return 0;
    if(native){
        if(!plz_nv12_10_valid(native,src->width,src->height))return 0;
    }else if(!plz_fel_pair_valid(src,src))return 0;
    plz_curve *t=plz_frame_curves(f);
    if(!t || !plz_mapping_tables(md,t,profile))return 0;
    plz_auto_output(f,src->width,src->height);
    const int probe=pleazyng_dv_claim();
    if(!probe && !f->output)return 0;
    const uint64_t epoch=f->output?pleazyng_dv_epoch(f->output):0;
    const int w=src->width,h=src->height;
    const size_t pixels=(size_t)w*h;
    uint16_t *full=plz_opponent_buffer(f,pixels*3);
    if(full)plz_map_rows(f,src,NULL,t,full,native);
    uint64_t token=0;
    if(probe){
        token=pleazyng_dv_finish_sliced(md,full,w,h,pts,profile,plz_dispatch,f);
        f->probeToken=token;
    }
    if(f->output && full)
        pleazyng_dv_queue_borrowed(f->output,epoch,md,full,pixels*3/2,w,h,pts,profile,plz_dispatch,f);
    return token;
}
static inline uint64_t plz_single_carrier(plz_fel *f,AVFrame *src,const AVDOVIMetadata *md,
                                           int profile,int64_t pts){
    return plz_single_source_carrier(f,src,md,profile,pts,NULL);
}
