// SPDX-License-Identifier: GPL-3.0-or-later
// C implementation used by the embedded FFmpeg video decoder. Input is one
// access unit per packet, with nested HEVC in Dolby's UNSPEC63 NALs.
#pragma once
#include <libavcodec/avcodec.h>
#include <libavutil/dovi_meta.h>
#include <math.h>
#include "dv_output.h"
#include <string.h>
#include <emmintrin.h>
// FFmpeg 7.1.1's internal slice pool. It is linked by the pinned static build
// but slicethread.h is not installed by FFmpeg's make install.
typedef struct AVSliceThread AVSliceThread;
extern int avpriv_slicethread_create(AVSliceThread **,void *,void (*)(void *,int,int,int,int),void (*)(void *),int);
extern void avpriv_slicethread_free(AVSliceThread **);
extern void avpriv_slicethread_execute(AVSliceThread *,int,int);
typedef struct {
    AVFrame *b,*e;
    void *tables;
    int fast;
    uint16_t *opponent;
} plz_job;


typedef struct {
    int enabled, length_bytes, count;
    AVCodecContext *ctx;
    AVFrame *queue[16];
    AVSliceThread *workers;
    plz_job job;
    // Only a presenter with atomic DV signalling may bind this at open.
    plz_dv_stream *output;
    uint64_t probeToken,frameToken;
} plz_fel;

static void plz_fel_reset(plz_fel *f,int close){
    if(f->probeToken)pleazyng_dv_revoke(f->probeToken);
    f->probeToken=f->frameToken=0;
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

static void plz_fel_feed(plz_fel *f,const AVPacket *packet){
    if(!f->enabled)return;
    AVPacket *el=NULL;
    if(packet){
        el=plz_el_packet(packet->data,packet->size,f->length_bytes);
        if(!el)return;
        el->pts=packet->pts;el->dts=packet->dts;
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
    if(!f->ctx || avcodec_send_packet(f->ctx,el)<0)goto done;
    for(;;){
        AVFrame *a=av_frame_alloc();
        if(!a || avcodec_receive_frame(f->ctx,a)<0){av_frame_free(&a);break;}
        if(a->pts==AV_NOPTS_VALUE || a->decode_error_flags || (a->flags&AV_FRAME_FLAG_CORRUPT)){
            av_frame_free(&a);continue;
        }
        if(f->count==16){
            av_frame_free(&f->queue[0]);
            memmove(f->queue,f->queue+1,15*sizeof(a));--f->count;
        }
        f->queue[f->count++]=a;
    }
done:
    av_packet_free(&el);
}

static AVFrame *plz_fel_take(plz_fel *f,int64_t pts){
    AVFrame *a=NULL;
    int keep=0;
    for(int i=0;i<f->count;i++){
        AVFrame *item=f->queue[i];
        if(item->pts>pts)f->queue[keep++]=item;
        else if(pts!=AV_NOPTS_VALUE && item->pts==pts && !a)a=item;
        else av_frame_free(&item);
    }
    f->count=keep;
    return a;
}

typedef struct {
    float mapped[1024],residual[1024],denom;
    float co[7][3];
    int plain;
    int8_t mmr[1024];
    const AVDOVIReshapingCurve *curve;
} plz_curve;

static int plz_fel_tables(const AVDOVIMetadata *md,plz_curve *table){
    if(!md)return 0;
    const AVDOVIRpuDataHeader *h=av_dovi_get_header(md);
    const AVDOVIDataMapping *m=av_dovi_get_mapping(md);
    if(h->disable_residual_flag || h->bl_bit_depth!=10 || h->el_bit_depth!=10 ||
       h->coef_log2_denom>32 || m->nlq_method_idc!=AV_DOVI_NLQ_LINEAR_DZ)return 0;
    const float unit=1.f/(1ULL<<h->coef_log2_denom);
    int active=0;
    for(int c=0;c<3;c++){
        plz_curve *t=&table[c];
        const AVDOVIReshapingCurve *cv=t->curve=m->curves+c;
        const AVDOVINLQParams *n=m->nlq+c;
        if(cv->num_pivots<2 || cv->num_pivots>9 || n->nlq_offset>1023)return 0;
        if(n->linear_deadzone_slope || n->linear_deadzone_threshold)active=1;
        t->denom=unit;
        for(int j=1;j<cv->num_pivots;j++)
            if(cv->pivots[j]<=cv->pivots[j-1] || cv->pivots[j]>1023)return 0;
        t->plain=1;
        int s=0;
        for(int i=0;i<1024;i++){
            while(s+2<cv->num_pivots && i>=cv->pivots[s+1])s++;
            float x=i/1023.f;
            if(cv->mapping_idc[s]==AV_DOVI_MAPPING_POLYNOMIAL && cv->poly_order[s]<=2){
                const int64_t *p=cv->poly_coef[s];
                t->mapped[i]=unit*(p[0]+x*(p[1]+x*(cv->poly_order[s]==2?p[2]:0)));
                t->mmr[i]=-1;
            }else if(cv->mapping_idc[s]==AV_DOVI_MAPPING_MMR && cv->mmr_order[s]>=1 && cv->mmr_order[s]<=3){
                t->plain=0;
                if(!i)for(int k=0;k<7;++k)for(int j=0;j<3;++j)
                    t->co[k][j]=j<cv->mmr_order[0]?unit*cv->mmr_coef[0][j][k]:0;
                t->mmr[i]=(int8_t)s;
                t->mapped[i]=cv->mmr_constant[s]*unit;
            }else return 0;
            int r=i-(int)n->nlq_offset;
            float mag=(fabsf((float)r)-.5f)*n->linear_deadzone_slope+n->linear_deadzone_threshold;
            t->residual[i]=(r==0?0:r<0?-unit:unit)*fminf(mag,(float)n->vdr_in_max);
        }
    }
    return active;
}

static inline float plz_unquantized(const plz_curve *t,int bl,int el,int y,int u,int v){
    bl&=1023;
    float result=t->mapped[bl];
    int piece=t->mmr[bl];
    if(piece>=0){
        const AVDOVIReshapingCurve *cv=t->curve;
        float a=y/1023.f,b=u/1023.f,c=v/1023.f;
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
    float low=t->curve->pivots[0]/1023.f;
    float high=t->curve->pivots[t->curve->num_pivots-1]/1023.f;
    result=(result<low?low:result>high?high:result)+t->residual[el&1023];
    return result<=0?0:result>=1?1:result;
}
static inline uint16_t plz_sample(const plz_curve *t,int bl,int el,int y,int u,int v){
    return (uint16_t)(plz_unquantized(t,bl,el,y,u,v)*1023.f+.5f);
}
static inline uint16_t plz_both(const plz_curve *t,int bl,int el,int y,int u,int v,uint16_t *full){
    float x=plz_unquantized(t,bl,el,y,u,v);
    *full=(uint16_t)(x*4095.f+.5f);
    return (uint16_t)(x*1023.f+.5f);
}
static inline uint16_t *plz_row(AVFrame *a,int c,int y){
    return (uint16_t *)(a->data[c]+(ptrdiff_t)y*a->linesize[c]);
}

static inline __m128 plz_values(const uint16_t *row){
    __m128i samples=_mm_unpacklo_epi16(_mm_loadl_epi64((const __m128i*)row),_mm_setzero_si128());
    return _mm_cvtepi32_ps(samples);
}
static inline __m128 plz_normal(const uint16_t *row){
    return plz_values(row)*_mm_set1_ps(1.f/1023);
}

// Four 10-bit luma samples. Clamp the polynomial once when preparing the table.
static inline __m128 plz_four(const float *lut,const uint16_t *p){
    return _mm_set_ps(lut[p[3]&1023],lut[p[2]&1023],lut[p[1]&1023],lut[p[0]&1023]);
}
static inline __m128i plz_four_luma(const plz_curve *t,const uint16_t *a,const uint16_t *e){
    __m128 x=plz_four(t->mapped,a)+plz_four(t->residual,e);
    return _mm_cvttps_epi32(x*_mm_set1_ps(1023)+_mm_set1_ps(.5f));
}
static inline void plz_luma(const plz_curve *t,uint16_t *a,const uint16_t *e){
    __m128i v=_mm_packs_epi32(plz_four_luma(t,a,e),plz_four_luma(t,a+4,e+4));
    _mm_storeu_si128((__m128i*)a,_mm_min_epi16(_mm_set1_epi16(1023),_mm_max_epi16(_mm_setzero_si128(),v)));
}

// Bilinear 2x with edge extension. For each output pair the horizontal
// weights are (1,3) then (3,1). Round once after both axes.
static inline __m128i plz_vertical(const uint16_t *p,const uint16_t *q){
    __m128i v=_mm_loadu_si128((const __m128i*)p);
    return _mm_add_epi16(_mm_add_epi16(v,_mm_slli_epi16(v,1)),_mm_loadu_si128((const __m128i*)q));
}
static inline void plz_expand(uint16_t *dst,AVFrame *e,int plane,int y){
    int w=e->width>>!!plane,h=e->height>>!!plane;
    int n=y/2,other=n+((y&1)?1:-1);
    uint16_t *p=plz_row(e,plane,n),*q=plz_row(e,plane,other<0||other>=h?n:other);
    int i=0;
    for(;i<w;i++){
        if(i && i+8<w){
            __m128i a=plz_vertical(p+i,q+i);
            __m128i center=_mm_add_epi16(_mm_add_epi16(a,_mm_slli_epi16(a,1)),_mm_set1_epi16(8));
            __m128i left=_mm_srli_epi16(_mm_add_epi16(center,plz_vertical(p+i-1,q+i-1)),4);
            __m128i right=_mm_srli_epi16(_mm_add_epi16(center,plz_vertical(p+i+1,q+i+1)),4);
            _mm_storeu_si128((__m128i*)(dst+2*i),_mm_unpacklo_epi16(left,right));
            _mm_storeu_si128((__m128i*)(dst+2*i+8),_mm_unpackhi_epi16(left,right));
            i+=7;
        }else{
            int l=i?i-1:i,r=i+1<w?i+1:i;
            int center=3*(3*p[i]+q[i])+8;
            dst[2*i]=(center+3*p[l]+q[l])>>4;
            dst[2*i+1]=(center+3*p[r]+q[r])>>4;
        }
    }
}

static inline void plz_chroma(const plz_curve *t,uint16_t *out,const uint16_t *el,const __m128 *basis){
    __m128 v=_mm_set1_ps(t->mapped[0]),one=_mm_set1_ps(1),zero=_mm_setzero_ps();
    for(int k=0;k<7;k++){
        __m128 a=basis[k];
        v+=a*(_mm_set1_ps(t->co[k][0])+a*(_mm_set1_ps(t->co[k][1])+a*_mm_set1_ps(t->co[k][2])));
    }
    __m128 r=_mm_set_ps(t->residual[el[3]&1023],t->residual[el[2]&1023],t->residual[el[1]&1023],t->residual[el[0]&1023]);
    v=_mm_min_ps(one,_mm_max_ps(zero,v))+r;
    v=_mm_min_ps(one,_mm_max_ps(zero,v))*_mm_set1_ps(1023)+_mm_set1_ps(.5f);
    __m128i result=_mm_cvttps_epi32(v);
    _mm_storel_epi64((__m128i*)out,_mm_packs_epi32(result,result));
}

// Quantize twice from the same reconstructed samples. Deriving either
// output from the other loses residual detail near rounding boundaries.
static inline __m128i plz_codes(__m128 value,float scale){
    return _mm_cvttps_epi32(value*_mm_set1_ps(scale)+_mm_set1_ps(.5f));
}
static inline __m128 plz_fel_clamp_unit4(__m128 x){
    return _mm_min_ps(_mm_set1_ps(1),_mm_max_ps(_mm_setzero_ps(),x));
}
static inline void plz_dual_luma(const plz_curve *t,uint16_t *a,const uint16_t *e,uint16_t *full){
    __m128 l=plz_fel_clamp_unit4(plz_four(t->mapped,a)+plz_four(t->residual,e));
    __m128 r=plz_fel_clamp_unit4(plz_four(t->mapped,a+4)+plz_four(t->residual,e+4));
    _mm_storeu_si128((__m128i*)full,_mm_packs_epi32(plz_codes(l,4095),plz_codes(r,4095)));
    _mm_storeu_si128((__m128i*)a,_mm_packs_epi32(plz_codes(l,1023),plz_codes(r,1023)));
}
static inline void plz_dual_chroma(const plz_curve *t,uint16_t *out,const uint16_t *el,
                                   const __m128 *basis,uint16_t *full){
    // Keep the scalar MMR summation order and normalization. The faster
    // Horner form used for compatibility alone can change a 12-bit code.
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
    v=plz_fel_clamp_unit4(plz_fel_clamp_unit4(v)+plz_four(t->residual,el));
    __m128i hi=plz_codes(v,4095),lo=plz_codes(v,1023);
    _mm_storel_epi64((__m128i*)full,_mm_packs_epi32(hi,hi));
    _mm_storel_epi64((__m128i*)out,_mm_packs_epi32(lo,lo));
}

static void plz_rows(void *opaque,int job,int thread,int jobs,int threads){
    (void)thread;(void)threads;
    plz_job *j=opaque;
    AVFrame *b=j->b,*e=j->e;
    plz_curve *t=j->tables;
    uint16_t temp[3*4096];
    for(int y=(b->height/2*job/jobs)*2;y<(b->height/2*(job+1)/jobs)*2;y+=2){
        uint16_t *u=plz_row(b,1,y/2),*v=plz_row(b,2,y/2);
        uint16_t *a=plz_row(b,0,y),*d=plz_row(b,0,y+1);
        uint16_t *ea,*ed,*eu,*ev;
        if(e->width!=b->width){
            ea=temp;ed=ea+b->width;eu=ed+b->width;ev=eu+b->width/2;
            plz_expand(ea,e,0,y);plz_expand(ed,e,0,y+1);
            plz_expand(eu,e,1,y/2);plz_expand(ev,e,2,y/2);
        }else{
            eu=plz_row(e,1,y/2);ev=plz_row(e,2,y/2);
            ea=plz_row(e,0,y);ed=plz_row(e,0,y+1);
        }
        int x=0;
        if(j->opponent){
            const int pixels=b->width*b->height;
            uint16_t *first=j->opponent+y*b->width,*second=first+b->width;
            uint16_t *cb=j->opponent+pixels+(y/2)*(b->width/2),*cr=cb+pixels/4;
            if(j->fast)for(;x+8<=b->width;x+=8){
                int i=x/2;
                __m128i y0=_mm_loadu_si128((const __m128i*)(a+x)),y1=_mm_loadu_si128((const __m128i*)(d+x));
                __m128i sum=_mm_madd_epi16(_mm_add_epi16(y0,y1),_mm_set1_epi16(1));
                __m128 divisor=_mm_set1_ps(1023);
                __m128 l=_mm_cvtepi32_ps(_mm_srli_epi32(_mm_add_epi32(sum,_mm_set1_epi32(2)),2))/divisor;
                __m128 p=plz_values(u+i)/divisor,q=plz_values(v+i)/divisor;
                __m128 basis[]={l,p,q,l*p,l*q,p*q,l*p*q};
                plz_dual_chroma(t+1,u+i,eu+i,basis,cb+i);
                plz_dual_chroma(t+2,v+i,ev+i,basis,cr+i);
                plz_dual_luma(t,a+x,ea+x,first+x);
                plz_dual_luma(t,d+x,ed+x,second+x);
            }
            for(;x<b->width;x+=2){
                int i=x/2,p=u[i],q=v[i],l=(a[x]+a[x+1]+d[x]+d[x+1]+2)/4;
                for(int k=x;k<x+2;k++){
                    a[k]=plz_both(t,a[k],ea[k],a[k],p,q,first+k);
                    d[k]=plz_both(t,d[k],ed[k],d[k],p,q,second+k);
                }
                u[i]=plz_both(t+1,p,eu[i],l,p,q,cb+i);
                v[i]=plz_both(t+2,q,ev[i],l,p,q,cr+i);
            }
            continue;
        }
        if(j->fast)for(;x+8<=b->width;x+=8){
            const int i=x/2;
            __m128i y0=_mm_loadu_si128((const __m128i*)(a+x)),y1=_mm_loadu_si128((const __m128i*)(d+x));
            __m128i sum=_mm_madd_epi16(_mm_add_epi16(y0,y1),_mm_set1_epi16(1));
            __m128 l=_mm_mul_ps(_mm_cvtepi32_ps(_mm_srli_epi32(_mm_add_epi32(sum,_mm_set1_epi32(2)),2)),_mm_set1_ps(1.f/1023));
            __m128 p=plz_normal(u+i),q=plz_normal(v+i);
            __m128 basis[]={l,p,q,l*p,l*q,p*q,l*p*q};
            plz_chroma(t+1,u+i,eu+i,basis);
            plz_chroma(t+2,v+i,ev+i,basis);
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
       e->decode_error_flags || (e->flags&AV_FRAME_FLAG_CORRUPT) ||
       b->width<=0 || b->height<=0 || b->format!=AV_PIX_FMT_YUV420P10LE || e->format!=b->format ||
       (b->width|b->height)&1 || b->width>4096 || b->height>2160 ||
       b->decode_error_flags || (b->flags&AV_FRAME_FLAG_CORRUPT))return 0;
    for(int i=0;i<3;i++){
        if(!b->data[i] || !e->data[i] || b->linesize[i]<2*(b->width>>!!i) ||
           e->linesize[i]<2*(e->width>>!!i) ||
           (((uintptr_t)b->data[i]|(uintptr_t)e->data[i]|b->linesize[i]|e->linesize[i])&1))return 0;
    }
    if(b->width==e->width && b->height==e->height)return 1;
    return b->width==e->width*2 && b->height==e->height*2 && !((e->width|e->height)&1);
}

static int plz_compose_planes(plz_fel *f,AVFrame *b,AVFrame *e,const AVDOVIMetadata *md,uint16_t *opponent){
    if(!plz_fel_pair_valid(b,e))return 0;
    plz_curve *t=av_malloc(sizeof(*t)*3);
    if(!t || !plz_fel_tables(md,t)){av_free(t);return 0;}
    int ok=0;
    if(av_frame_make_writable(b)<0)goto done;
    int fast=t[0].plain && !t[1].plain && !t[2].plain;
    for(int c=0;c<3;c++){
        const AVDOVIReshapingCurve *cv=t[c].curve;
        if(cv->pivots[0] || cv->pivots[cv->num_pivots-1]!=1023 || (c && cv->num_pivots!=2))fast=0;
    }
    if(fast)for(int k=0;k<1024;k++)t->mapped[k]=fminf(1.f,fmaxf(0.f,t->mapped[k]));
    if(!f->workers && b->width>=960)
        avpriv_slicethread_create(&f->workers,&f->job,plz_rows,NULL,4);
    f->job=(plz_job){b,e,t,fast,opponent};
    if(f->workers)avpriv_slicethread_execute(f->workers,12,0);
    else plz_rows(&f->job,0,0,1,1);
    f->job=(plz_job){0};
    ok=1;
done:
    av_free(t);return ok;
}

static inline int plz_compose(plz_fel *f,AVFrame *b,AVFrame *e,const AVDOVIMetadata *md){
    return plz_compose_planes(f,b,e,md,NULL);
}

static inline int plz_compose_timed(plz_fel *f,AVFrame *b,AVFrame *e,const AVDOVIMetadata *md,int64_t pts){
    // Leave the carrier test armed until a valid timestamp-matched pair
    // arrives. Invalid surfaces also skip the full-resolution allocation.
    if(!e || pts==AV_NOPTS_VALUE || e->pts!=pts || !plz_fel_pair_valid(b,e))return 0;
    f->frameToken=0;
    int probe=pleazyng_dv_claim();
    if(!probe && !f->output)return plz_compose(f,b,e,md);
    uint64_t epoch=f->output?pleazyng_dv_epoch(f->output):0;
    uint16_t *full=av_malloc((size_t)b->width*b->height*3);
    int composed=plz_compose_planes(f,b,e,md,full);
    if(probe)f->probeToken=f->frameToken=pleazyng_dv_finish(composed?md:NULL,full,b->width,b->height,pts);
    if(f->output && composed && full)
        pleazyng_dv_queue(f->output,epoch,md,full,(size_t)b->width*b->height*3/2,b->width,b->height,pts);
    else av_free(full);
    return composed;
}
