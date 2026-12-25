// SPDX-License-Identifier: GPL-3.0-or-later
// Packed desktop ANVIL inference at source resolution.
// Model data is read once per decoder. All feature buffers have zero halos.
#pragma once
#include <libavutil/cpu.h>
#include <libavutil/mem.h>
#include <libavutil/time.h>
#include <immintrin.h>
#include <stdio.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

typedef struct AVSliceThread AVSliceThread;
extern int avpriv_slicethread_create(AVSliceThread **,void *,void (*)(void *,int,int,int,int),void (*)(void *),int);
extern void avpriv_slicethread_free(AVSliceThread **);
extern void avpriv_slicethread_execute(AVSliceThread *,int,int);

#include "anvil_spec.h"
#include "anvil_graph.hpp"
// Drive the graph with complete rows at the original width. Each producer
// runs once per output row. Keep its rows until the last direct consumer
// (including residual and U-Net skip edges) has used them.
enum {PLZ_STRIP=64,PLZ_STEPS=64};
typedef struct {int offset,pitch,height,lines;} plz_lines;

typedef struct {
    float *model,*arena,*transforms,*scratch,*win[48];
    const plz_layer *layer;
    int64_t deadline;
    AVSliceThread *pool;
    void (*phase)(void*,int,int);
    void *phase_data;
    const plz_spec *spec;
    plz_layer bound[48];
    int w,h,output,step,steps;
    plz_lines lines[49];
    int stop[PLZ_STEPS+1][49];
    unsigned capacity;
} plz_anvil;
static inline float *plz_anvil_row(plz_anvil *a,int id,int y){
    const plz_lines *b=&a->lines[id];
    int row=(unsigned)y<(unsigned)b->height?1+y%b->lines:0;
    return a->arena+b->offset+row*b->pitch;
}

// Producers initialize only the halo of each row they write. The planner
// keeps its interior live until all consumers have used it.
static inline float *plz_anvil_write_row(plz_anvil *a,int id,int y,int channels){
    float *row=plz_anvil_row(a,id,y);
    memset(row,0,channels*sizeof(*row));
    memset(row+a->lines[id].pitch-channels,0,channels*sizeof(*row));
    return row;
}

static void plz_anvil_free(plz_anvil *a){
    if(a->pool)avpriv_slicethread_free(&a->pool);
    av_free(a->transforms);av_free(a->arena);av_free(a->model);*a=(plz_anvil){0};
}

#include "winograd.hpp"

static int plz_anvil_expired(int64_t deadline){
    return deadline && av_gettime_relative()>=deadline;
}

// Each worker owns complete rows and accumulates four spatial positions
// by sixteen output channels. For a transpose convolution each subpixel
// selects its own 1x1 kernel, since stride and kernel size are both two.
__attribute__((target("avx2,fma")))
static void plz_anvil_rows(void *arg,int job,int thread,int jobs,int threads){
    (void)threads;
    plz_anvil *a=arg;
    if(a->phase){a->phase(a->phase_data,job,jobs);return;}
    const plz_layer *l=a->layer;
    int w=l->w,ic=l->ic,oc=l->oc,up=l->k==2;
    int start=a->stop[a->step-1][l->dst],nrows=a->stop[a->step][l->dst]-start;
    const float *bias=a->model+l->weights,*filter=bias+oc;
    int begin=start+nrows*job/jobs,end=start+nrows*(job+1)/jobs;
    if(a->win[l->dst-1] && !(w&1)){
        int pairs=nrows/2;
        for(int i=pairs*job/jobs;i<pairs*(job+1)/jobs;i++){
            if(plz_anvil_expired(a->deadline))return;
            plz_tile_pair(a,l,start+i*2,thread);
        }
        if(!(nrows&1) || job)return;
        begin=start+nrows-1;end=begin+1;
    }
    for(int y=begin;y<end;y++){
        if(plz_anvil_expired(a->deadline))return;
        float *dst=plz_anvil_write_row(a,l->dst,y,oc)+oc;
        const float *skip=l->skip<0?NULL:plz_anvil_row(a,l->skip,y)+oc;
        if(l->k==1){
            const float *in=plz_anvil_row(a,l->src,y)+ic;
            for(int x=0;x<w;x++,in+=ic){
                for(int c=0;c<3;c++){
                    float v=bias[c];
                    for(int i=0;i<ic;i++)v+=in[i]*filter[3*i+c];
                    dst[x*3+c]=v;
                }
            }
            continue;
        }
        const int pitch=up?ic:ic*l->stride,cols=up?w/2:w;
        const float *rows[3];
        if(up)rows[0]=plz_anvil_row(a,l->src,y/2)+ic;
        else for(int j=0;j<3;j++)rows[j]=plz_anvil_row(a,l->src,y*l->stride-1+j);
        for(int parity=0;parity<=up;parity++){
            const int lane=up?((y&1)*2+parity):0;
            for(int c=0;c<oc;c+=16){
                const float *base=filter+(c*l->k*l->k+lane*16)*ic;
                for(int x=0;x<cols;x+=4){
                    int n=cols-x<4?cols-x:4;
                    __m256 lo0=_mm256_loadu_ps(bias+c),hi0=_mm256_loadu_ps(bias+c+8);
                    __m256 lo1=lo0,hi1=hi0,lo2=lo0,hi2=hi0,lo3=lo0,hi3=hi0;
                    const float *k=base;
                    for(int j=0;j<(up?1:3);j++){
                        const float *p0=rows[j]+x*pitch;
                        const float *p1=n>1?p0+pitch:p0,*p2=n>2?p1+pitch:p0,*p3=n>3?p2+pitch:p0;
                        for(int i=0;i<(up?ic:ic*3);i++,k+=16){
                            __m256 f=_mm256_loadu_ps(k),g=_mm256_loadu_ps(k+8);
                            #define PLZ_MAC(N) do { \
                                __m256 z=_mm256_broadcast_ss(p##N+i); \
                                lo##N=_mm256_fmadd_ps(z,f,lo##N);hi##N=_mm256_fmadd_ps(z,g,hi##N); \
                            } while(0)
                            PLZ_MAC(0);PLZ_MAC(1);PLZ_MAC(2);PLZ_MAC(3);
                            #undef PLZ_MAC
                        }
                    }
                    __m256 values[]={lo0,hi0,lo1,hi1,lo2,hi2,lo3,hi3};
                    for(int at=0;at<n;at++){
                        int off=((x+at)*(up+1)+parity)*oc+c;
                        for(int half=0;half<2;half++){
                            __m256 v=values[at*2+half];
                            int d=off+half*8;
                            if(skip)v=_mm256_add_ps(v,_mm256_loadu_ps(skip+d));
                            if(l->relu)v=_mm256_max_ps(v,_mm256_setzero_ps());
                            _mm256_storeu_ps(dst+d,v);
                        }
                    }
                }
            }
        }
    }
}
// Reuse the model workers between convolutions. FFmpeg joins all jobs
// before returning, so each phase may borrow a stack-owned row descriptor.
static void plz_anvil_phase(plz_anvil *a,void (*fn)(void*,int,int),void *ctx,int rows){
    if(rows<=0)return;
    if(!a->pool || rows<4){fn(ctx,0,1);return;}
    a->phase=fn;a->phase_data=ctx;
    avpriv_slicethread_execute(a->pool,rows<8?rows:8,0);
    a->phase=NULL;a->phase_data=NULL;
}

static int plz_anvil_open(plz_anvil *a,const plz_spec *spec,const char *path){
    if(!spec || spec->count<=0 || spec->count>48 || !path)return 0;
    if(a->spec==spec)return a->model!=NULL;
    plz_anvil_free(a);
    int required=AV_CPU_FLAG_AVX2|AV_CPU_FLAG_FMA3;
    if((av_get_cpu_flags()&required)!=required)return 0;
    FILE *f=fopen(path,"rb");
    if(!f)return 0;
    size_t size=spec->floats*sizeof(float);
    float *model=av_malloc(size);
    int ok=model && fread(model,1,size,f)==size && fgetc(f)==EOF && !ferror(f);
    fclose(f);
    if(!ok){av_free(model);return 0;}
    a->model=model;a->spec=spec;
    plz_winograd_weights(a);
    avpriv_slicethread_create(&a->pool,a,plz_anvil_rows,NULL,8);
    return 1;
}

// For a stride-s 3x3 convolution output y reads through input s*y+1.
// A 2x2 stride-two transpose convolution consumes exactly one input row
// per pair of outputs. Advance a virtual frontier beyond the bottom edge
// to drain padding through the network without a last, oversized batch.
static int plz_anvil_plan(plz_anvil *a,int w,int h){
    const plz_spec *s=a->spec;
    a->lines[0]=(plz_lines){0,(w+2)*6,h,0};
    for(int i=0;i<s->count;i++){
        plz_layer l=s->layers[i];
        if(l.src<0 || l.src>i || l.skip>i || l.dst!=i+1 || l.stride<1 || l.w<1 || l.h<1)return 0;
        l.w=w/l.w;l.h=h/l.h;
        a->lines[i+1]=(plz_lines){0,(l.w+2)*l.oc,l.h,0};
        a->bound[i]=l;
    }
    memset(a->stop[0],0,sizeof a->stop[0]);
    // Small graphs fit in memory as one batch. This removes the extra
    // thread barriers between strips and the final padding-only passes.
    if(w<=256 && h<=160){
        for(int i=0;i<=s->count;i++)
            a->stop[1][i]=a->lines[i].lines=a->lines[i].height;
        a->steps=1;
        return 1;
    }
    for(int step=1;step<=PLZ_STEPS;step++){
        int frontier[49]={step*PLZ_STRIP},first[49];
        const int *prev=a->stop[step-1];
        int *end=a->stop[step];
        memcpy(first,prev,sizeof first);
        end[0]=frontier[0]<h?frontier[0]:h;
        for(int j=1;j<=s->count;j++){
            const plz_layer *l=&a->bound[j-1];
            int src=frontier[l->src],k=l->k,d=l->stride;
            int ready=k==2?src*2:(src+d-1-k/2)/d;
            if(l->skip>=0 && ready>frontier[l->skip])ready=frontier[l->skip];
            frontier[j]=ready>0?ready:0;
            end[j]=frontier[j]<l->h?frontier[j]:l->h;
            if(prev[j]==end[j])continue;
            int start=k==2?prev[j]/2:prev[j]*d-k/2;
            if(start<0)start=0;
            if(start<first[l->src])first[l->src]=start;
            if(l->skip>=0 && prev[j]<first[l->skip])first[l->skip]=prev[j];
        }
        // In one batch each ring must fit the new rows and the oldest row
        // still needed by any consumer, with no writes into the zero border.
        for(int i=0;i<=s->count;i++){
            int span=end[i]-first[i];
            if(span>a->lines[i].lines)a->lines[i].lines=span;
        }
        // The final YUV correction reduces each 2x2 set of RGB residuals
        // to one chroma sample. Never split that set between batches.
        if(end[s->count]&1)return 0;
        if(end[s->count]==h){a->steps=step;return 1;}
    }
    return 0;
}

static int plz_anvil_size(plz_anvil *a,int w,int h){
    const plz_spec *s=a->spec;
    if(!s || w<16 || h<16 || w>4096 || h>2160 || ((w|h)&15) ||
       s->count<=0 || s->count>48)return 0;
    if(a->w==w && a->h==h)return 1;
    a->w=a->h=0;
    if(!plz_anvil_plan(a,w,h))return 0;
    size_t total=0;
    for(int i=0;i<=s->count;i++){
        plz_lines *lines=&a->lines[i];
        if(lines->lines<1)return 0;
        lines->offset=(int)total;
        total+=(size_t)(lines->lines+1)*lines->pitch;
    }
    if(total>(512u<<20)/sizeof(float))return 0;
    av_fast_malloc(&a->arena,&a->capacity,total*sizeof(float));
    if(!a->arena)return 0;
    // Keep one immutable zero row for out-of-picture reads. Initialize
    // other rows on first use so a resize does not touch the full arena.
    for(int i=0;i<=s->count;i++){
        const plz_lines *lines=&a->lines[i];
        memset(a->arena+lines->offset,0,(size_t)lines->pitch*sizeof(float));
    }
    a->w=w;a->h=h;a->output=s->count;
    return 1;
}

static int plz_anvil_run(plz_anvil *a,int step,int64_t deadline){
    a->step=step;a->deadline=deadline;
    for(int i=0;i<a->spec->count;i++){
        int n=a->stop[step][i+1]-a->stop[step-1][i+1];
        if(!n)continue;
        if(plz_anvil_expired(deadline))return 0;
        a->layer=&a->bound[i];
        // Transformed convolutions use two rows per job and one private
        // scratch area per worker. The original direct kernel handles an
        // odd tail, small layers, or a failed scratch allocation.
        int jobs=a->win[i] && !(a->layer->w&1)?(n+1)/2:n;
        if(a->pool && jobs>=2)avpriv_slicethread_execute(a->pool,jobs,0);
        else plz_anvil_rows(a,0,0,1,1);
    }
    return !plz_anvil_expired(deadline);
}
static int plz_reflect(int x,int n){return x<n?x:2*n-2-x;}
