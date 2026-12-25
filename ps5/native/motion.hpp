// SPDX-License-Identifier: GPL-3.0-or-later
// CPU midpoint interpolation with optional full or reduced-resolution ANVIL residuals.
#pragma once
#include <libavutil/frame.h>
#include <libavutil/pixfmt.h>
#include <stdlib.h>
#include "motion_weights.hpp"
#include "anvil.hpp"
#include "anvil_compute.h"

#ifndef PLZ_ANVIL_PATH
#define PLZ_ANVIL_PATH "/app0/assets/pleazyng/anvil-s.bin"
#endif
#ifndef PLZ_ANVIL_M_PATH
#define PLZ_ANVIL_M_PATH "/app0/assets/pleazyng/anvil-m.bin"
#endif

typedef struct { int8_t dx,dy; uint16_t confidence; } plz_flow;
typedef struct {
    plz_anvil net;
    plz_flow field[256*135];
    int16_t *delta;
    unsigned capacity;
    int16_t expanded[8][2][4096];
} plz_refinement;

static float plz_unit(float x){return x<0?0:x>1?1:x;}

// Fast modes average prealigned boxes inside one motion tile. Power-of-two
// divisors keep every box on the same displacement, even in chroma.
static int plz_anvil_factor(int quality,int w,int h){
    int factor=1;
    if(quality>=3)while(factor<16 && (w>256*factor || h>144*factor) &&
        w>=64*factor && h>=64*factor)factor*=2;
    return factor;
}
static int plz_anvil_extent(int size,int factor){
    return ((size+factor-1)/factor+1)&~1;
}

static int plz_box(const uint8_t *p,int stride,int w,int h,int ten){
    if(w==8 || w==16){
        __m128i sum=_mm_setzero_si128();
        for(int j=0;j<h;j++){
            const uint8_t *row=p+j*stride;
            if(ten){
                sum=_mm_add_epi16(sum,_mm_loadu_si128((const __m128i*)row));
                if(w==16)sum=_mm_add_epi16(sum,_mm_loadu_si128((const __m128i*)(row+16)));
            }else{
                __m128i bytes=w==16?_mm_loadu_si128((const __m128i*)row):_mm_loadl_epi64((const __m128i*)row);
                sum=_mm_add_epi16(sum,_mm_sad_epu8(bytes,_mm_setzero_si128()));
            }
        }
        // At most 32 ten-bit samples per lane. Widen before reducing.
        sum=_mm_madd_epi16(sum,_mm_set1_epi16(1));
        sum=_mm_add_epi32(sum,_mm_srli_si128(sum,8));
        return _mm_cvtsi128_si32(_mm_add_epi32(sum,_mm_srli_si128(sum,4)));
    }
    int sum=0;
    for(int j=0;j<h;j++){
        const uint8_t *row=p+j*stride;
        if(ten){
            const uint16_t *v=(const uint16_t*)row;
            for(int i=0;i<w;i++)sum+=v[i];
        }else for(int i=0;i<w;i++)sum+=row[i];
    }
    return sum;
}

static int plz_box_sample(const AVFrame *f,int c,int x,int y,int factor,int side,plz_flow v,int ten){
    int sub=!!c,stride=f->linesize[c],size=factor>>sub;
    int dx=side*(v.dx/(1<<sub)),dy=side*(v.dy/(1<<sub));
    int w=(f->width-x)>>sub,h=(f->height-y)>>sub;
    if(w>size)w=size;
    if(h>size)h=size;
    const uint8_t *row=f->data[c]+(y>>sub)*stride+(x>>sub)*(1+ten);
    int still=plz_box(row,stride,w,h,ten);
    int warp=v.confidence && (dx || dy)?plz_box(row+dy*stride+dx*(1+ten),stride,w,h,ten):still;
    return (still*(256-v.confidence)+warp*v.confidence+w*h/2)/(w*h);
}

// D-nomv takes six channels from the two prealigned source images.
// Sample the same displacement and confidence as the base midpoint.
static void plz_align(plz_refinement *r,const AVFrame *f,int side,float kr,float kb,
                      float yscale,float cscale,float black,int top,int end,plz_compute *gpu,int factor){
    int pitch=(f->width+15)/16,ten=f->format==AV_PIX_FMT_YUV420P10LE;
    int cols=(f->width+factor-1)/factor,rows=(f->height+factor-1)/factor;
    float divisor=ten?1024.f:256.f;
    for(int row=top;row<end;row++){
        int width=gpu?gpu->width:r->net.w;
        float *input=gpu?gpu->input+(size_t)row*width*8:
            (side<0?plz_anvil_write_row(&r->net,0,row,6):plz_anvil_row(&r->net,0,row))+6;
        if(side>0)input+=3;
        for(int col=0;col<width;col++){
            int x=plz_reflect(col,cols)*factor,y=plz_reflect(row,rows)*factor;
            plz_flow v=r->field[(y/16)*pitch+x/16];
            int value[3];
            for(int c=0;c<3;c++){
                if(factor>1){
                    value[c]=plz_box_sample(f,c,x,y,factor,side,v,ten);
                    continue;
                }
                int sub=!!c,step=f->linesize[c];
                int dx=side*(v.dx/(1<<sub)),dy=side*(v.dy/(1<<sub));
                const uint8_t *line=f->data[c]+(y>>sub)*step;
                if(ten){
                    const uint16_t *p=(const uint16_t*)line+(x>>sub);
                    value[c]=p[0]*256+v.confidence*(p[dy*(step/2)+dx]-p[0]);
                }else{
                    const uint8_t *p=line+(x>>sub);
                    value[c]=p[0]*256+v.confidence*(p[dy*step+dx]-p[0]);
                }
            }
            float l=(value[0]/divisor-black)/yscale;
            float u=(value[1]/divisor-128)/cscale,cr=(value[2]/divisor-128)/cscale;
            float red=l+2*(1-kr)*cr,blue=l+2*(1-kb)*u;
            float *pixel=input+col*(gpu?8:6);
            if(gpu && side>0)pixel[3]=pixel[4]=0;
            pixel[0]=plz_unit(red);
            pixel[1]=plz_unit((l-kr*red-kb*blue)/(1-kr-kb));
            pixel[2]=plz_unit(blue);
        }
    }
}

static int16_t plz_delta(float x,int scale){
    return (int16_t)lrintf((x>16?16:x< -16?-16:x)*scale);
}

typedef struct {
    plz_refinement *r;
    const AVFrame *a,*b;
    AVFrame *m;
    float kr,kb,yscale,cscale,black;
    int scale,first,count,invalid[8],factor,width,height;
    plz_compute *gpu;
} plz_refine_job;

static void plz_prepare_pair(void *arg,int job,int jobs){
    plz_refine_job *p=arg;
    int first=p->first+p->count*job/jobs,end=p->first+p->count*(job+1)/jobs;
    plz_align(p->r,p->a,-1,p->kr,p->kb,p->yscale,p->cscale,p->black,first,end,p->gpu,p->factor);
    plz_align(p->r,p->b, 1,p->kr,p->kb,p->yscale,p->cscale,p->black,first,end,p->gpu,p->factor);
}

// A job owns whole pairs of rows, including the shared chroma samples.
// Record invalid output separately so that no partial correction is visible.
static void plz_residual(void *arg,int job,int jobs){
    plz_refine_job *p=arg;
    plz_refinement *r=p->r;
    int w=p->width,h=p->height,last=r->net.output,scale=p->scale;
    float kr=p->kr,kb=p->kb,yscale=p->yscale,cscale=p->cscale;
    int first=p->first+2*(p->count*job/jobs),end=p->first+2*(p->count*(job+1)/jobs);
    for(int y=first;y<end;y+=2){
        const float *lines[2];
        for(int j=0;j<2;j++)
            lines[j]=p->gpu?p->gpu->output+(size_t)(y+j)*p->gpu->width*4:
                           plz_anvil_row(&r->net,last,y+j)+3;
        for(int x=0;x<w;x+=2){
            float u=0,v=0;
            for(int j=0;j<2;j++)for(int i=0;i<2;i++){
                const float *raw=lines[j]+(x+i)*(p->gpu?4:3);
                float l=kr*raw[0]+(1-kr-kb)*raw[1]+kb*raw[2];
                if(!isfinite(l)){p->invalid[job]=1;return;}
                r->delta[(y+j)*w+x+i]=plz_delta(l*yscale,scale);
                u+=raw[2]-l;v+=raw[0]-l;
            }
            if(!isfinite(u)||!isfinite(v)){p->invalid[job]=1;return;}
            int uv=w*h+(y/2)*(w/2)+x/2;
            r->delta[uv]=plz_delta(u*cscale/(8*(1-kb)),scale);
            r->delta[uv+w*h/4]=plz_delta(v*cscale/(8*(1-kr)),scale);
        }
    }
}

// Centre the correction on each box. Expand horizontally once per
// input row and reuse both neighbours for the following output rows.
static void plz_expand_row(int16_t *out,const int16_t *in,int width,int samples,int factor){
    for(int x=0;x<width;x++){
        int pos=x-factor/2;
        int left=pos<0?0:pos/factor;
        int right=left+1<samples?left+1:left;
        int weight=pos<0?0:2*(pos%factor)+1;
        out[x]=(int16_t)(in[left]*(2*factor-weight)+in[right]*weight);
    }
}

static void plz_commit_fast(void *arg,int job,int jobs){
    plz_refine_job *ctx=arg;
    AVFrame *m=ctx->m;
    int w=ctx->width,h=ctx->height,f=ctx->factor;
    int16_t (*lines)[4096]=ctx->r->expanded[job];
    for(int c=0;c<3;c++){
        int width=m->width>>!!c,rows=m->height>>!!c,sw=w>>!!c;
        // The even model extent can contain a reflected luma row or
        // column. Clamp the interpolation to actual source boxes.
        int cols=(width+f-1)/f,sh=(rows+f-1)/f;
        const int16_t *d=ctx->r->delta+(c?w*h+(c-1)*w*h/4:0);
        int loaded=-1;
        for(int y=rows*job/jobs;y<rows*(job+1)/jobs;y++){
            int pos=y-f/2,top=pos<0?0:pos/f;
            int bottom=top+1<sh?top+1:top;
            int weight=pos<0?0:2*(pos%f)+1;
            for(int i=top;i<=bottom;i++)if(i>loaded){
                plz_expand_row(lines[i&1],d+i*sw,width,cols,f);
                loaded=i;
            }
            const int16_t *a=lines[top&1],*b=lines[bottom&1];
            uint8_t *p=m->data[c]+y*m->linesize[c];
            int shift=2+2*__builtin_ctz((unsigned)f);
            __m128i weights=_mm_set1_epi32((weight<<16)|(2*f-weight));
            __m128i round=_mm_set1_epi32(2*f*f),bits=_mm_cvtsi32_si128(shift);
            int x=0;
            for(;x+8<=width;x+=8){
                __m128i u=_mm_loadu_si128((const __m128i*)(a+x)),v=_mm_loadu_si128((const __m128i*)(b+x));
                __m128i lo=_mm_madd_epi16(_mm_unpacklo_epi16(u,v),weights);
                __m128i hi=_mm_madd_epi16(_mm_unpackhi_epi16(u,v),weights);
                __m128i delta=_mm_packs_epi32(_mm_sra_epi32(_mm_add_epi32(lo,round),bits),
                                              _mm_sra_epi32(_mm_add_epi32(hi,round),bits));
                __m128i zero=_mm_setzero_si128();
                if(ctx->scale==4){
                    __m128i z=_mm_add_epi16(_mm_loadu_si128((const __m128i*)(p+2*x)),delta);
                    _mm_storeu_si128((__m128i*)(p+2*x),_mm_min_epi16(_mm_max_epi16(z,zero),_mm_set1_epi16(1023)));
                }else{
                    __m128i z=_mm_unpacklo_epi8(_mm_loadl_epi64((const __m128i*)(p+x)),zero);
                    _mm_storel_epi64((__m128i*)(p+x),_mm_packus_epi16(_mm_add_epi16(z,delta),zero));
                }
            }
            for(;x<width;x++){
                int correction=(a[x]*(2*f-weight)+b[x]*weight+2*f*f)>>shift;
                if(ctx->scale==4){
                    int z=((uint16_t*)p)[x]+correction;
                    ((uint16_t*)p)[x]=z<0?0:z>1023?1023:z;
                }else{
                    int z=p[x]+correction;
                    p[x]=z<0?0:z>255?255:z;
                }
            }
        }
    }
}

static void plz_commit_pair(void *arg,int job,int jobs){
    plz_refine_job *ctx=arg;
    AVFrame *m=ctx->m;
    int w=m->width,h=m->height,scale=ctx->scale;
    for(int c=0;c<3;c++){
        int rows=h>>!!c,top=rows*job/jobs,limit=rows*(job+1)/jobs;
        const int16_t *d=ctx->r->delta+(c?w*h+(c-1)*w*h/4:0)+top*(w>>!!c);
        for(int y=top;y<limit;y++){
            uint8_t *p=m->data[c]+y*m->linesize[c];
            for(int x=0;x<(w>>!!c);x++,d++){
                if(scale==4){
                    int z=((uint16_t*)p)[x]+*d;
                    ((uint16_t*)p)[x]=z<0?0:z>1023?1023:z;
                }else{
                    int z=p[x]+*d;
                    p[x]=z<0?0:z>255?255:z;
                }
            }
        }
    }
}

static int plz_refine(plz_refinement *r,const AVFrame *a,const AVFrame *b,AVFrame *m,int64_t deadline,plz_compute *gpu,int factor){
    const int w=plz_anvil_extent(m->width,factor),h=plz_anvil_extent(m->height,factor);
    const int pw=(w+15)&~15,ph=(h+15)&~15;
    if(plz_anvil_expired(deadline))return PLZ_REFINE_DEADLINE;
    if(!gpu && !plz_anvil_size(&r->net,pw,ph))return PLZ_REFINE_UNAVAILABLE;
    if(plz_anvil_expired(deadline))return PLZ_REFINE_DEADLINE;
    av_fast_malloc(&r->delta,&r->capacity,(size_t)w*h*3/2*sizeof(*r->delta));
    if(!r->delta)return PLZ_REFINE_UNAVAILABLE;
    int full=b->color_range==AVCOL_RANGE_JPEG,scale=b->format==AV_PIX_FMT_YUV420P10LE?4:1;
    int hd=b->colorspace==AVCOL_SPC_BT709 || (b->colorspace==AVCOL_SPC_UNSPECIFIED && b->height>=720);
    float kr=hd?.2126f:.299f,kb=hd?.0722f:.114f,yscale=full?255:219,cscale=full?255:224;
    plz_refine_job job={.r=r,.a=a,.b=b,.m=m,.kr=kr,.kb=kb,.yscale=yscale,.cscale=cscale,
                        .black=full?0:16,.scale=scale,.gpu=gpu,.width=w,.height=h,.factor=factor};
    if(gpu){
        if(!r->net.pool && ph>=480)
            avpriv_slicethread_create(&r->net.pool,&r->net,plz_anvil_rows,NULL,8);
        job.count=ph;
        plz_anvil_phase(&r->net,plz_prepare_pair,&job,ph);
        if(plz_anvil_expired(deadline))return PLZ_REFINE_DEADLINE;
        int result=gpu->run(gpu,deadline,av_gettime_relative);
        if(plz_anvil_expired(deadline) || result==PLZ_REFINE_DEADLINE)return PLZ_REFINE_DEADLINE;
        if(result!=PLZ_REFINE_APPLIED)return PLZ_REFINE_UNAVAILABLE;
        job.count=h/2;
        plz_anvil_phase(&r->net,plz_residual,&job,job.count);
        for(int i=0;i<8;i++)if(job.invalid[i])return PLZ_REFINE_UNAVAILABLE;
    }else for(int step=1;step<=r->net.steps;step++){
        if(plz_anvil_expired(deadline))return PLZ_REFINE_DEADLINE;
        const int *begin=r->net.stop[step-1],*end=r->net.stop[step];
        job.first=begin[0];job.count=end[0]-job.first;
        plz_anvil_phase(&r->net,plz_prepare_pair,&job,job.count);
        if(!plz_anvil_run(&r->net,step,deadline) || plz_anvil_expired(deadline))
            return PLZ_REFINE_DEADLINE;
        int last=r->net.output;
        job.first=begin[last];
        job.count=((end[last]<h?end[last]:h)-job.first)/2;
        plz_anvil_phase(&r->net,plz_residual,&job,job.count);
        for(int i=0;i<8;i++)if(job.invalid[i])return PLZ_REFINE_UNAVAILABLE;
    }
    // Commit all planes together. An interrupted graph leaves the
    // confidence midpoint untouched and its scratch is reused next time.
    if(plz_anvil_expired(deadline))return PLZ_REFINE_DEADLINE;
    plz_anvil_phase(&r->net,factor==1?plz_commit_pair:plz_commit_fast,&job,m->height/2);
    return PLZ_REFINE_APPLIED;
}

typedef struct {
    const AVFrame *a,*b;
    AVFrame *m;
    plz_refinement *r;
    int tiles[8],poor[8];
} plz_flow_job;

typedef struct {
    plz_flow_job work;
    plz_compute *compute;
    int enabled, queued, anvil_used, anvil_deadline, anvil_cooldown, quality, backoff, anvil_skipped;
    AVSliceThread *workers;
    plz_refinement *refine;
    AVFrame *previous,*middle;
    int64_t last;
} plz_motion;

static void plz_motion_reset(plz_motion *s){
    if(s->workers)avpriv_slicethread_free(&s->workers);
    av_frame_free(&s->previous);av_frame_free(&s->middle);
    if(s->refine){
        plz_anvil_free(&s->refine->net);
        av_free(s->refine->delta);
        av_freep(&s->refine);
    }
    s->compute=NULL;
    s->queued=s->anvil_skipped=s->anvil_used=s->anvil_deadline=s->anvil_cooldown=s->backoff=0;
}

static unsigned plz_weight(int zero,int best,int second,int motion){
    const float x[]={zero/1024.f,best/1024.f,second/1024.f,motion/8.f};
    float sum=plz_offset[0];
    for(int i=0;i<12;i++){
        float z=plz_bias[i];
        for(int j=0;j<4;j++)z+=x[j]*plz_inputs[4*i+j];
        if(z>0)sum+=plz_outputs[i]*z;
    }
    return sum<0?0:sum>=1?256:(unsigned)(sum*256+.5f);
}

static inline int plz_sad(const AVFrame *a,const AVFrame *b,int x,int y,int dx,int dy){
    int sad=0;
    if(b->format==AV_PIX_FMT_YUV420P10LE){
        for(int j=2;j<16;j+=4){
            const uint16_t *p=(const uint16_t*)(a->data[0]+(y+j-dy)*a->linesize[0])+x-dx;
            const uint16_t *q=(const uint16_t*)(b->data[0]+(y+j+dy)*b->linesize[0])+x+dx;
            for(int i=2;i<16;i+=4)sad+=abs(p[i]-q[i]);
        }
        return (sad+2)>>2;
    }
    for(int j=2;j<16;j+=4){
        const uint8_t *p=a->data[0]+(y+j-dy)*a->linesize[0]+x-dx;
        const uint8_t *q=b->data[0]+(y+j+dy)*b->linesize[0]+x+dx;
        for(int i=2;i<16;i+=4)sad+=abs(p[i]-q[i]);
    }
    return sad;
}

// Compare dx=-4..3 in parallel. A advances in the opposite direction
// to B, so reverse its eight samples before accumulating the SAD. The
// final column stays scalar to avoid reads outside tightly packed rows.
static inline void plz_sad_row(const AVFrame *a,const AVFrame *b,int x,int y,int dy,uint16_t costs[9]){
    int ten=b->format==AV_PIX_FMT_YUV420P10LE;
    __m128i sum=_mm_setzero_si128();
    for(int j=2;j<16;j+=4){
        const uint8_t *p=a->data[0]+(y+j-dy)*a->linesize[0];
        const uint8_t *q=b->data[0]+(y+j+dy)*b->linesize[0];
        for(int i=x+2;i<x+16;i+=4){
            __m128i left,right;
            if(ten){
                left=_mm_loadu_si128((const __m128i*)(p+2*(i-3)));
                right=_mm_loadu_si128((const __m128i*)(q+2*(i-4)));
            }else{
                left=_mm_unpacklo_epi8(_mm_loadl_epi64((const __m128i*)(p+i-3)),_mm_setzero_si128());
                right=_mm_unpacklo_epi8(_mm_loadl_epi64((const __m128i*)(q+i-4)),_mm_setzero_si128());
            }
            left=_mm_shufflelo_epi16(left,0x1b);
            left=_mm_shufflehi_epi16(left,0x1b);
            left=_mm_shuffle_epi32(left,_MM_SHUFFLE(1,0,3,2));
            __m128i diff=_mm_sub_epi16(left,right);
            sum=_mm_add_epi16(sum,_mm_max_epi16(diff,_mm_sub_epi16(_mm_setzero_si128(),diff)));
        }
    }
    // Sixteen differences of at most 1023 fit in each lane.
    if(ten)sum=_mm_srli_epi16(_mm_add_epi16(sum,_mm_set1_epi16(2)),2);
    _mm_storeu_si128((__m128i*)costs,sum);
    costs[8]=plz_sad(a,b,x,y,4,dy);
}

// Pair the two predictions for each pixel and accumulate in 32 bits.
// One final rounding step gives the same result as the scalar path.
static inline __m128i plz_blend8(__m128i still,__m128i warp,unsigned weight){
    __m128i factors=_mm_set1_epi32((weight<<16)|(256-weight));
    __m128i lo=_mm_madd_epi16(_mm_unpacklo_epi16(still,warp),factors);
    __m128i hi=_mm_madd_epi16(_mm_unpackhi_epi16(still,warp),factors);
    __m128i round=_mm_set1_epi32(256);
    return _mm_packs_epi32(_mm_srli_epi32(_mm_add_epi32(lo,round),9),
                           _mm_srli_epi32(_mm_add_epi32(hi,round),9));
}

static void plz_motion_rows(void *arg,int job,int thread,int jobs,int threads){
    (void)thread;(void)threads;
    plz_flow_job *ctx=arg;
    const AVFrame *a=ctx->a,*b=ctx->b;
    AVFrame *m=ctx->m;
    plz_refinement *r=ctx->r;
    int tiles=0,poor=0;
    int rows=(b->height+15)/16;
    for(int y=16*(rows*job/jobs);y<16*(rows*(job+1)/jobs);y+=16)for(int x=0;x<b->width;x+=16){
        int dx=0,dy=0;
        unsigned w=0;
        if(x>=4 && y>=4 && x+20<=b->width && y+20<=b->height){
            int zero=plz_sad(a,b,x,y,0,0),best=zero,second=4096;
            if(zero>32){
                for(int u=-4;u<=4;u++){
                    uint16_t costs[9];
                    plz_sad_row(a,b,x,y,u,costs);
                    // Keep the original tie order and runner-up confidence.
                    for(int v=-4;v<=4;v++){
                        if(!u && !v)continue;
                        int err=costs[v+4];
                        if(err<best){second=best;best=err;dx=v;dy=u;}
                        else if(err<second)second=err;
                    }
                }
                w=plz_weight(zero,best,second,abs(dx)+abs(dy));
            }
            ++tiles;
            if(best>16*28)++poor;
        }
        if(r)r->field[(y/16)*((b->width+15)/16)+x/16]=(plz_flow){dx,dy,w};
        for(int c=0;c<3;c++){
            int sub=!!c;
            int ox=x>>sub,oy=y>>sub,maxx=b->width>>sub,maxy=b->height>>sub;
            int sx=dx/(1<<sub),sy=dy/(1<<sub),side=16>>sub;
            for(int j=oy;j<oy+side && j<maxy;j++){
                const uint8_t *p=a->data[c]+j*a->linesize[c],*q=b->data[c]+j*b->linesize[c];
                const uint8_t *l=p-sy*a->linesize[c],*r=q+sy*b->linesize[c];
                uint8_t *out=m->data[c]+j*m->linesize[c];
                int end=ox+side<maxx?ox+side:maxx;
                if(b->format==AV_PIX_FMT_YUV420P10LE){
                    const uint16_t *aa=(const uint16_t*)p,*bb=(const uint16_t*)q;
                    const uint16_t *al=(const uint16_t*)l,*br=(const uint16_t*)r;
                    uint16_t *dst=(uint16_t*)out;
                    int i=ox;
                    for(;i+8<=end;i+=8){
                        __m128i A=_mm_loadu_si128((const __m128i*)(aa+i));
                        __m128i B=_mm_loadu_si128((const __m128i*)(bb+i));
                        __m128i v=_mm_avg_epu16(A,B);
                        if(w && (sx || sy)){
                            __m128i L=_mm_loadu_si128((const __m128i*)(al+i-sx));
                            __m128i R=_mm_loadu_si128((const __m128i*)(br+i+sx));
                            v=plz_blend8(_mm_add_epi16(A,B),_mm_add_epi16(L,R),w);
                        }
                        _mm_storeu_si128((__m128i*)(dst+i),v);
                    }
                    for(;i<end;i++){
                        unsigned still=aa[i]+bb[i],warp=al[i-sx]+br[i+sx];
                        dst[i]=(still*(256-w)+warp*w+256)>>9;
                    }
                    continue;
                }
                int i=ox;
                for(;i+8<=end;i+=8){
                    __m128i A=_mm_loadl_epi64((const __m128i*)(p+i));
                    __m128i B=_mm_loadl_epi64((const __m128i*)(q+i));
                    __m128i v=_mm_avg_epu8(A,B);
                    if(w && (sx || sy)){
                        __m128i L=_mm_loadl_epi64((const __m128i*)(l+i-sx));
                        __m128i R=_mm_loadl_epi64((const __m128i*)(r+i+sx));
                        __m128i zero=_mm_setzero_si128();
                        __m128i still=_mm_add_epi16(_mm_unpacklo_epi8(A,zero),_mm_unpacklo_epi8(B,zero));
                        __m128i warp=_mm_add_epi16(_mm_unpacklo_epi8(L,zero),_mm_unpacklo_epi8(R,zero));
                        v=_mm_packus_epi16(plz_blend8(still,warp,w),zero);
                    }
                    _mm_storel_epi64((__m128i*)(out+i),v);
                }
                for(;i<end;i++){
                    unsigned still=p[i]+q[i],warp=l[i-sx]+r[i+sx];
                    out[i]=(uint8_t)((still*(256-w)+warp*w+256)>>9);
                }
            }
        }
    }
    ctx->tiles[job]=tiles;ctx->poor[job]=poor;
}

static int plz_interpolate(plz_motion *s,const AVFrame *b,int64_t pts,int64_t started){
    s->anvil_skipped=s->anvil_used=s->anvil_deadline=0;
    if(!s->enabled)return 0;
    if(pts==AV_NOPTS_VALUE || (b->format!=AV_PIX_FMT_YUV420P && b->format!=AV_PIX_FMT_YUV420P10LE) ||
       b->width>4096 || b->height>2160 || b->width<32 || b->height<32 ||
       ((b->width|b->height)&1) || b->decode_error_flags || (b->flags&AV_FRAME_FLAG_CORRUPT)){
        plz_motion_reset(s);return 0;
    }
    AVFrame *a=s->previous;
    int64_t prev=s->last;
    s->previous=av_frame_clone(b);s->last=pts;
    int ok=0;
    if(!a || !s->previous || a->format!=b->format || a->color_trc!=b->color_trc ||
       a->color_range!=b->color_range || a->colorspace!=b->colorspace || a->width!=b->width || a->height!=b->height || pts<=prev ||
       (uint64_t)pts-(uint64_t)prev<32000 || (uint64_t)pts-(uint64_t)prev>51000){
        s->anvil_cooldown=s->backoff=0;
        goto done;
    }
    const int64_t deadline=started?started+(pts-prev):0;
    AVFrame *m=s->middle;
    if(!m || m->format!=b->format || m->width!=b->width || m->height!=b->height){
        av_frame_free(&s->middle);s->middle=m=av_frame_alloc();
        if(!m)goto done;
        m->format=b->format;m->width=b->width;m->height=b->height;
        if(av_frame_get_buffer(m,32)<0){av_frame_free(&s->middle);goto done;}
    }
    m->colorspace=b->colorspace;m->color_range=b->color_range;
    m->color_trc=b->color_trc;m->pts=prev+(pts-prev)/2;
    const int eligible=s->quality &&
        b->color_trc!=AVCOL_TRC_SMPTE2084 && b->color_trc!=AVCOL_TRC_ARIB_STD_B67 &&
        b->colorspace!=AVCOL_SPC_BT2020_NCL && b->colorspace!=AVCOL_SPC_BT2020_CL;
    const int try_anvil=eligible && !s->anvil_cooldown;
    if(try_anvil && !s->refine && !plz_anvil_expired(deadline))
        s->refine=av_mallocz(sizeof(*s->refine));
    // Both ANVIL models target SDR. Preserve HDR transfer and gamut
    // through the full-resolution motion confidence path.
    s->work=(plz_flow_job){.a=a,.b=b,.m=m,.r=try_anvil?s->refine:NULL};
    if(b->height>=480 && !s->workers)avpriv_slicethread_create(&s->workers,&s->work,plz_motion_rows,NULL,4);
    if(s->workers)avpriv_slicethread_execute(s->workers,8,0);
    else plz_motion_rows(&s->work,0,0,1,1);
    int tiles=0,poor=0;
    for(int i=0;i<8;i++){tiles+=s->work.tiles[i];poor+=s->work.poor[i];}
    // Treat a widespread matching failure as an edit, not a pan.
    ok=tiles && poor*3<tiles;
    if(ok && eligible && s->anvil_cooldown){
        --s->anvil_cooldown;
        s->anvil_skipped=1;
    }
    if(ok && try_anvil){
        int result=PLZ_REFINE_UNAVAILABLE;
        int medium=s->quality==2 || s->quality==4;
        int factor=plz_anvil_factor(s->quality,m->width,m->height);
        plz_refinement *r=s->refine;
        if(plz_anvil_expired(deadline))result=PLZ_REFINE_DEADLINE;
        else if(r){
            if(factor==1 && plz_compute_matches(s->compute,medium?2:1,(m->width+15)&~15,(m->height+15)&~15))
                result=plz_refine(r,a,b,m,deadline,s->compute,1);
            if(result==PLZ_REFINE_UNAVAILABLE && !plz_anvil_expired(deadline) &&
               plz_anvil_open(&r->net,medium?&plz_m:&plz_s,medium?PLZ_ANVIL_M_PATH:PLZ_ANVIL_PATH))
                result=plz_refine(r,a,b,m,deadline,NULL,factor);
        }
        s->anvil_used=result==PLZ_REFINE_APPLIED;
        s->anvil_deadline=result==PLZ_REFINE_DEADLINE;
        if(s->anvil_deadline || (s->anvil_used && plz_anvil_expired(deadline))){
            // Model loading can consume the first interval. Retry Fast
            // promptly, then back off on consecutive overruns.
            s->backoff=s->quality<3 || s->backoff>=12?24:s->backoff?2*s->backoff:1;
            s->anvil_cooldown=s->backoff;
        }else if(s->anvil_used)s->backoff=0;
    }
done:
    av_frame_free(&a);return ok;
}
