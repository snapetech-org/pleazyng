// SPDX-License-Identifier: GPL-3.0-or-later
static const char *model_path;
#define PLZ_ANVIL_PATH model_path
#define PLZ_ANVIL_M_PATH model_path
#define PLZ_ANVIL_L_PATH model_path
#include "../native/motion.hpp"
#include <assert.h>
#include <stddef.h>
#include <string.h>

#include "anvil_uhd.h"

static AVFrame *picture(int offset){
    AVFrame *f=av_frame_alloc();
    f->format=AV_PIX_FMT_YUV420P;f->width=102;f->height=94;
    assert(av_frame_get_buffer(f,32)>=0);
    for(int c=0;c<3;c++)for(int y=0;y<(f->height>>!!c);y++)
        for(int x=0;x<(f->width>>!!c);x++)
            f->data[c][y*f->linesize[c]+x]=offset<0?0:c?128:pattern(x+offset,y);
    return f;
}
static int calls,finished;
static void finished_frame(plz_compute *frame){
    assert(frame->input && frame->output);
    ++finished;
}
static int prepare_calls,prepared_quality,prepared_width,prepared_height;
static int prepare_deadline(plz_compute *frame,int quality,int width,int height,
                            int64_t deadline,int64_t (*now)(void)){
    (void)frame;(void)deadline;
    assert(now()>0);
    ++prepare_calls;prepared_quality=quality;prepared_width=width;prepared_height=height;
    return PLZ_REFINE_DEADLINE;
}
static int reject(plz_compute *frame,int64_t deadline,int64_t (*now)(void)){
    (void)deadline;
    assert(now()>0);
    ++calls;
    for(int i=0;i<112*96;i++){
        for(int j=0;j<6;j++)assert(frame->input[i*6+j]>=0 && frame->input[i*6+j]<=1);
    }
    for(int i=0;i<112*96*3;i++)frame->output[i]=0.1f;
    if(calls==2)frame->output[plz_rgb_index(112,101,93,0)]=NAN;
    return calls==1?PLZ_REFINE_DEADLINE:PLZ_REFINE_APPLIED;
}

// Force dx=4 to win at both vertical extremes on the smallest valid
// search window. Neither decoder plane has a guard row or row padding.
static void check_search_edge(void){
    if(!(av_get_cpu_flags()&AV_CPU_FLAG_AVX2))return;
    for(int ten=0;ten<=1;ten++)for(int dy=-4;dy<=4;dy+=8){
        AVFrame f[2]={0};
        for(int k=0;k<2;k++){
            f[k].format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
            f[k].linesize[0]=24*(1+ten);
            f[k].data[0]=malloc(24*f[k].linesize[0]);
            assert(f[k].data[0]);
            for(int i=0;i<24*24;i++){
                int v=pattern(i%24+8-8*k,i/24+8-2*dy*k);
                if(ten)((uint16_t*)f[k].data[0])[i]=v*4+(v&3);
                else f[k].data[0][i]=v;
            }
        }
        int best=plz_sad(f,f+1,4,4,0,0),second=4096,x=0,y=0;
        plz_search_avx2(f,f+1,4,4,&best,&second,&x,&y);
        assert(best==0 && second>0 && x==4 && y==dy);
        free(f[0].data[0]);
        free(f[1].data[0]);
    }
}

static void check_search(void){
    for(int ten=0;ten<=1;ten++){
        // No right or bottom padding. Use distinct strides and exercise
        // both maximum differences and ties in the search window.
        uint8_t luma[2][2*44*36];
        AVFrame a={0},b={0};
        a.format=b.format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
        a.data[0]=luma[0];b.data[0]=luma[1];
        a.linesize[0]=36*(1+ten);b.linesize[0]=44*(1+ten);
        for(int seed=0;seed<15;seed++){
            for(int n=0;n<2;n++)for(int i=0;i<44*36;i++){
                int v=seed?pattern(i%44+seed,i/44+n):n*255;
                if(ten)((uint16_t*)luma[n])[i]=v*4+(seed?i%4:n*3);
                else luma[n][i]=v;
            }
            int zero=plz_sad(&a,&b,16,16,0,0);
            int best=zero,second=4096,vx=0,vy=0;
            for(int dy=-4;dy<=4;dy++){
                uint16_t cost[9];
                plz_sad_row(&a,&b,16,16,dy,cost);
                if(av_get_cpu_flags()&AV_CPU_FLAG_SSSE3){
                    uint16_t accelerated[9];
                    plz_sad_row_ssse3(&a,&b,16,16,dy,accelerated);
                    assert(!memcmp(cost,accelerated,sizeof(cost)));
                }
                if(av_get_cpu_flags()&AV_CPU_FLAG_AVX2){
                    uint16_t accelerated[9];
                    plz_sad_row_avx2(&a,&b,16,16,dy,accelerated);
                    assert(!memcmp(cost,accelerated,sizeof(cost)));
                }
                for(int dx=-4;dx<=4;dx++){
                    int err=plz_sad(&a,&b,16,16,dx,dy);
                    assert(cost[dx+4]==err);
                    if(!dx && !dy)continue;
                    if(err<best){second=best;best=err;vx=dx;vy=dy;}
                    else if(err<second)second=err;
                }
            }
            if(av_get_cpu_flags()&AV_CPU_FLAG_AVX2){
                int first=zero,next=4096,x=0,y=0;
                plz_search_avx2(&a,&b,16,16,&first,&next,&x,&y);
                assert(first==best && next==second && x==vx && y==vy);
            }
            for(int w=1;w<=16;w++)for(int h=1;h<=16;h++){
                int sum=0;
                for(int y=0;y<h;y++)for(int x=0;x<w;x++)
                    sum+=ten?((uint16_t*)luma[1])[y*44+x]:luma[1][y*44+x];
                assert(plz_box(luma[1],b.linesize[0],w,h,ten)==sum);
            }
        }
    }
}

static int pixel(int x,int y,int ten){
    return ten?4*pattern(x,y)+((x+y)&3):pattern(x,y);
}

static void check_adaptive_sampling(void){
    for(int n=1;n<=16;n++)for(int x=0;x<64;x++){
        int wanted=x;
        if(n==1)wanted=0;
        else while(wanted>=n)wanted=abs(2*n-2-wanted);
        assert(plz_reflect(x,n)==wanted);
    }
    for(int ten=0;ten<=1;ten++)for(int edge=0;edge<2;edge++){
        AVFrame f={.width=128-2*edge,.height=128-10*edge};
        plz_flow field[64]={0};
        for(int y=1;y<7;y++)for(int x=1;x<7;x++)
            field[8*y+x]=(plz_flow){x&1?-3:4,y&1?-2:4,(x==3 && y==3)?256:32+16*x+16*y};
        for(int c=0;c<3;c++){
            int d=c?2:1,w=f.width/d,h=f.height/d;
            f.linesize[c]=w*(ten+1);
            f.data[c]=malloc(h*f.linesize[c]);assert(f.data[c]);
            for(int y=0;y<h;y++)for(int x=0;x<w;x++){
                if(ten)((uint16_t*)f.data[c])[y*w+x]=pixel(x,y,ten);
                else f.data[c][y*w+x]=pixel(x,y,ten);
            }
            for(int factor=2;factor<=64;factor*=2)for(int side=-1;side<=1;side+=2)
                for(int y=0;y<h;y+=factor/d)for(int x=0;x<w;x+=factor/d){
                    int64_t sum=0;
                    int area=0;
                    for(int j=y;j<h && j<y+factor/d;j++)for(int i=x;i<w && i<x+factor/d;i++){
                        plz_flow v=field[(j*d/16)*8+i*d/16];
                        int warp=pixel(i+side*(v.dx/d),j+side*(v.dy/d),ten);
                        sum+=pixel(i,j,ten)*(256-v.confidence)+warp*v.confidence;
                        ++area;
                    }
                    int actual=plz_box_sample(&f,c,x*d,y*d,factor,side,field,ten);
                    assert(actual==(sum+area/2)/area);
                }
            free(f.data[c]);
        }
    }
}

// Reconstruct all six first-layer values from the packed integer planes.
// Compare with the independent RGB staging path, including clipping.
static void check_compact(plz_refine_job *j,const float *reference,int parts){
    plz_compute *gpu=j->gpu;
    int w=gpu->width,h=gpu->height;
    int ten=j->scale==4;
    gpu->pair_format=(j->kr==.2126f?PLZ_PAIR_709:PLZ_PAIR_601)|(ten?PLZ_TEN:0)|(j->black?0:PLZ_FULL);
    gpu->input_bytes=(size_t)w*h*6*sizeof(float);
    assert(plz_pair_bytes(gpu)==(size_t)w*h*(ten?7:6));
    memset(gpu->input,0xff,gpu->input_bytes);
    if(parts)for(int i=0;i<parts;i++)plz_prepare_pair(j,i,parts);
    else plz_prepare_input(j);
    for(int y=0;y<h;y++)for(int x=0;x<w;x++)for(int k=0;k<2;k++){
        int i=(y*w+x)*2+k;
        int cell=(y/2)*(w/2)+x/2,n=w*h;
        uint32_t high=0;
        if(ten)memcpy(&high,gpu->input+n+n/2+cell,4);
        float value[3];
        for(int c=0;c<3;c++){
            int pos=c?n+(c-1)*(n/4)+cell:y*w+x;
            int shift=c?12+4*c:(y%2)*8+(x%2)*4;
            uint32_t low;
            memcpy(&low,gpu->input+pos,4);
            unsigned code=((low>>(16*k))&65535)|(((high>>(shift+2*k))&3)<<16);
            value[c]=code/(256.f*j->scale);
        }
        float l=(value[0]-j->black)/j->yscale;
        float red=l+2*(1-j->kr)*((value[2]-128)/j->cscale);
        float blue=l+2*(1-j->kb)*((value[1]-128)/j->cscale);
        float green=(l-j->kr*red-j->kb*blue)/(1-j->kr-j->kb);
        assert(fabsf(plz_unit(red)-reference[i*3])<1e-6f);
        assert(fabsf(plz_unit(green)-reference[i*3+1])<1e-6f);
        assert(fabsf(plz_unit(blue)-reference[i*3+2])<1e-6f);
    }
    for(size_t i=plz_pair_bytes(gpu);i<gpu->input_bytes;i++)assert(((uint8_t*)gpu->input)[i]==255);
    gpu->pair_format=PLZ_PAIR_RGB;
}

// Compare the GPU staging kernels with the scalar formulas on unpadded
// decoder rows, including a two-pixel tail, chroma motion and reflection.
static void check_gpu_staging(int w,int h){
    const int pw=112,ph=96;
    plz_refinement *r=av_mallocz(sizeof(*r));assert(r);
    r->delta=av_malloc(3*w*h);assert(r->delta);
    plz_compute gpu={.width=pw,.height=ph,.input=av_malloc(pw*ph*6*sizeof(float)),
                     .output=av_malloc(pw*ph*3*sizeof(float))};
    float *expected=av_malloc(pw*ph*6*sizeof(float));
    assert(gpu.input && gpu.output && expected);
    for(int i=0;i<pw*ph*3;i++)gpu.output[i]=((i*31%257)-128)/512.f;
    for(int i=0;i<42;i++)if(i%7 && i%7<6 && i/7 && i/7<5)
        r->field[i]=(plz_flow){i%2?-3:4,i%3?2:-1,i==8?256:(i*67)%257};
    for(int ten=0;ten<=1;ten++){
        AVFrame f[2]={0};
        for(int k=0;k<2;k++){
            f[k].format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
            f[k].width=w;f[k].height=h;
            for(int c=0;c<3;c++){
                int size=(w>>!!c)*(h>>!!c);
                f[k].linesize[c]=(w>>!!c)*(1+ten);
                f[k].data[c]=malloc(size*(1+ten));assert(f[k].data[c]);
                for(int i=0;i<size;i++){
                    int code=(i*191+k*97+c*89)&(ten?1023:255);
                    if(ten)((uint16_t*)f[k].data[c])[i]=code;
                    else f[k].data[c][i]=code;
                }
            }
        }
        for(int full=0;full<=1;full++)for(int hd=0;hd<=1;hd++){
            plz_refine_job j={.r=r,.a=f,.b=f+1,.width=w,.height=h,.kr=hd?.2126f:.299f,
                .kb=hd?.0722f:.114f,.yscale=full?255:219,.cscale=full?255:224,
                .black=full?0:16,.factor=1,.count=ph,.scale=ten?4:1,.gpu=&gpu};
            float *actual=gpu.input;gpu.input=expected;
            for(int k=0;k<2;k++)plz_align(r,f+k,k?1:-1,j.kr,j.kb,j.yscale,j.cscale,j.black,0,ph,&gpu,1);
            gpu.input=actual;
            j.deadline=av_gettime_relative()-1;
            gpu.input[0]=gpu.input[(ph-1)*pw*6]=-1;
            r->delta[0]=INT16_MIN;
            plz_prepare_input(&j);
            assert(gpu.input[0]==-1 && gpu.input[(ph-1)*pw*6]==-1);
            j.count=h/2;
            plz_residual(&j,0,1);
            assert(r->delta[0]==INT16_MIN);
            j.deadline=0;j.count=ph;
            plz_prepare_input(&j);
            for(int i=0;i<pw*ph*6;i++)assert(fabsf(gpu.input[i]-expected[i])<1e-6f);
            if(w==pw && h==ph && (av_get_cpu_flags()&AV_CPU_FLAG_AVX2))
                check_compact(&j,expected,5);
            // Split at odd rows and include the reflected bottom rows.
            // A worker must never write the other half of a split pair.
            for(int i=0;i<pw*ph*6;i++)gpu.input[i]=-1;
            for(int part=0;part<5;part++){
                plz_prepare_pair(&j,part,5);
                int end=ph*(part+1)/5;
                if(end<ph)assert(gpu.input[end*pw*6]==-1);
            }
            for(int i=0;i<pw*ph*6;i++)assert(fabsf(gpu.input[i]-expected[i])<1e-6f);
            j.count=h/2;
            plz_residual(&j,0,1);
            assert(!j.invalid[0]);
            for(int y=0;y<h;y+=2)for(int x=0;x<w;x+=2){
                float u=0,v=0;
                for(int dy=0;dy<2;dy++)for(int dx=0;dx<2;dx++){
                    float s[3];
                    for(int c=0;c<3;c++)s[c]=gpu.output[plz_rgb_index(pw,x+dx,y+dy,c)];
                    float l=j.kr*s[0]+(1-j.kr-j.kb)*s[1]+j.kb*s[2];
                    assert(r->delta[(y+dy)*w+x+dx]==plz_delta(l*j.yscale,j.scale));
                    u+=s[2]-l;v+=s[0]-l;
                }
                int pos=w*h+(y/2)*(w/2)+x/2;
                assert(r->delta[pos]==plz_delta(u*j.cscale/(8*(1-j.kb)),j.scale));
                assert(r->delta[pos+w*h/4]==plz_delta(v*j.cscale/(8*(1-j.kr)),j.scale));
            }
            // Compare final clipping and plane offsets with the scalar path
            // using the same unpadded frame for both implementations.
            AVFrame copy=f[0];
            for(int c=0;c<3;c++){
                size_t bytes=(h>>!!c)*copy.linesize[c];
                copy.data[c]=malloc(bytes);assert(copy.data[c]);
                memcpy(copy.data[c],f[0].data[c],bytes);
            }
            j.m=&copy;
            plz_commit_pair(&j,0,1);
            for(int c=0;c<3;c++){
                int off=c?w*h+(c-1)*w*h/4:0;
                for(int n=0;n<(w>>!!c)*(h>>!!c);n++){
                    int old=ten?((uint16_t*)f[0].data[c])[n]:f[0].data[c][n];
                    int actual=ten?((uint16_t*)copy.data[c])[n]:copy.data[c][n];
                    int v=old+r->delta[off+n],peak=ten?1023:255;
                    assert(actual==(v<0?0:v>peak?peak:v));
                }
                free(copy.data[c]);
            }
            gpu.output[plz_rgb_index(pw,15,1,0)]=INFINITY;
            plz_residual(&j,0,1);assert(j.invalid[0]);
            gpu.output[plz_rgb_index(pw,15,1,0)]=0;j.invalid[0]=0;
            gpu.output[plz_rgb_index(pw,7,1,2)]=NAN;
            plz_residual(&j,0,1);assert(j.invalid[0]);
            gpu.output[plz_rgb_index(pw,7,1,2)]=0;
        }
        for(int k=0;k<2;k++)for(int c=0;c<3;c++)free(f[k].data[c]);
    }
    av_free(gpu.input);av_free(gpu.output);av_free(expected);av_free(r->delta);av_free(r);
}

static void check_reflected_input(void){
    AVFrame *a=picture(0),*b=picture(4);
    plz_refinement *r=av_mallocz(sizeof(*r));assert(r);
    for(int factor=1;factor<=64;factor*=2){
        int w=(plz_anvil_extent(a->width,factor)+15)&~15;
        int h=(plz_anvil_extent(a->height,factor)+15)&~15;
        int cols=(a->width+factor-1)/factor,rows=(a->height+factor-1)/factor;
        int pitch=(w+2)*6;
        r->net.w=w;r->net.h=h;
        r->net.lines[0]=(plz_lines){0,pitch,h,h};
        const size_t arenaBytes=(size_t)(h+1)*(size_t)pitch*sizeof(float);
        const size_t inputBytes=(size_t)w*(size_t)h*(size_t)6*sizeof(float);
        r->net.arena=av_malloc(arenaBytes);assert(r->net.arena);
        memset(r->net.arena,0xff,arenaBytes);
        plz_compute gpu={.width=w,.height=h,.input=av_malloc(inputBytes)};
        assert(gpu.input);memset(gpu.input,0xff,inputBytes);
        plz_refine_job job={.r=r,.a=a,.b=b,.kr=.299f,.kb=.114f,.yscale=219,.cscale=224,
                            .black=16,.factor=factor,.count=h};
        plz_prepare_input(&job);
        job.gpu=&gpu;plz_prepare_input(&job);
        for(int y=0;y<h;y++){
            float *row=plz_anvil_row(&r->net,0,y);
            for(int i=0;i<6;i++)assert(row[i]==0 && row[pitch-1-i]==0);
            for(int x=0;x<w;x++){
                float *cpu=row+(x+1)*6,*dev=gpu.input+(w*y+x)*6;
                float *original=plz_anvil_row(&r->net,0,plz_reflect(y,rows))+(plz_reflect(x,cols)+1)*6;
                for(int c=0;c<6;c++)assert(isfinite(cpu[c]) && cpu[c]==original[c] && cpu[c]==dev[c]);
            }
        }
        av_freep(&r->net.arena);av_free(gpu.input);
    }
    av_free(r);av_frame_free(&a);av_frame_free(&b);
}

static void check_expansion(void){
    plz_refinement *r=av_mallocz(sizeof(*r));assert(r);
    for(int ten=0;ten<=1;ten++)for(int factor=2;factor<=64;factor*=2){
        AVFrame *m=av_frame_alloc();assert(m);
        m->width=550;m->height=514;
        m->format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
        assert(av_frame_get_buffer(m,32)>=0);
        int w=plz_anvil_extent(m->width,factor),h=plz_anvil_extent(m->height,factor);
        int scale=ten?4:1,max=ten?1023:255;
        r->delta=av_malloc(w*h*3);assert(r->delta);
        for(int i=0;i<w*h*3/2;i++)r->delta[i]=(i%33-16)*scale;
        plz_refine_job job={.r=r,.m=m,.scale=scale,.factor=factor,.width=w,.height=h};
        for(int c=0;c<3;c++)for(int y=0;y<(m->height>>!!c);y++){
            uint8_t *row=m->data[c]+y*m->linesize[c];
            for(int x=0;x<(m->width>>!!c);x++){
                int v=(x%3)*(max/2);
                if(ten)((uint16_t*)row)[x]=v;else row[x]=v;
            }
        }
        for(int i=0;i<8;i++)plz_commit_fast(&job,i,8);
        for(int c=0;c<3;c++){
            const int16_t *d=r->delta+(c?w*h+(c-1)*w*h/4:0);
            int width=m->width>>!!c,height=m->height>>!!c;
            for(int y=0;y<height;y++)for(int x=0;x<width;x++){
                // Independent floating-point reference for pixel centres.
                double u=(x+.5)/factor-.5,v=(y+.5)/factor-.5;
                double z=0;
                for(int j=0;j<2;j++)for(int i=0;i<2;i++){
                    int col=(int)floor(u)+i,row=(int)floor(v)+j;
                    double weight=(1-fabs(col-u))*(1-fabs(row-v));
                    if(col<0)col=0;
                    if(row<0)row=0;
                    if(col*factor>=width)col=(width-1)/factor;
                    if(row*factor>=height)row=(height-1)/factor;
                    z+=weight*d[row*(w>>!!c)+col];
                }
                int expected=(x%3)*(max/2)+(int)floor(z+.5);
                const uint8_t *row=m->data[c]+y*m->linesize[c];
                int actual=ten?((const uint16_t*)row)[x]:row[x];
                assert(actual==(expected<0?0:expected>max?max:expected));
            }
        }
        av_freep(&r->delta);av_frame_free(&m);
    }
    av_free(r);
}

static int late_session(plz_compute *frame,int quality,int width,int height,
                        int64_t deadline,int64_t (*now)(void)){
    (void)quality;(void)width;(void)height;(void)deadline;(void)now;
    ++*(int*)frame->context;
    return PLZ_REFINE_SESSION_READY_LATE;
}

static void check_setup_retry(void){
    AVFrame *a=picture(-1);
    for(int quality=1;quality<=6;quality++){
        if(quality==PLZ_PIXEL_QUALITY)continue;
        int attempts=0;
        plz_compute compute={.prepare=late_session,.context=&attempts};
        plz_motion motion={.enabled=1,.quality=quality,.compute=&compute};
        assert(!plz_interpolate(&motion,a,0,0));
        if(plz_anvil_fast_mode(quality))motion.fast.on_time=119;
        assert(plz_interpolate(&motion,a,41666,0));
        assert(attempts==1 && motion.anvil_deadline && !motion.anvil_used &&
               !motion.anvil_gpu && !motion.anvil_cooldown && !motion.fast.factor && !motion.fast.on_time);
        int factor=motion.anvil_factor;
        assert(plz_interpolate(&motion,a,83332,0));
        assert(attempts==2 && motion.anvil_deadline && motion.anvil_factor==factor);
        if(!plz_anvil_fast_mode(quality))assert(motion.anvil_cooldown==24);
        else assert(motion.fast.factor==factor*2);
        assert(!plz_interpolate(&motion,a,1000000,0));
        assert(!motion.retried_setup && !motion.anvil_cooldown);
        plz_motion_reset(&motion);
    }
    av_frame_free(&a);
}

static int synthetic_residual(plz_compute *frame,int64_t deadline,int64_t (*now)(void)){
    (void)deadline;(void)now;
    if(frame->accepts_delta){
        if(frame->delta_flags){
            int8_t *codes=(int8_t *)frame->output;
            assert(plz_result_bytes(frame)==(size_t)frame->width*frame->height*3/2);
            memset(codes,0,plz_result_bytes(frame));
            memset(codes,(frame->pair_format&PLZ_TEN)?64:16,frame->width*frame->height);
            if(frame->context)codes[plz_result_bytes(frame)-1]=INT8_MIN;
        }else for(int i=0;i<frame->width*frame->height*3;i++)frame->output[i]=1.f;
        return PLZ_REFINE_APPLIED;
    }
    for(int i=0;i<frame->width*frame->height*3;i++)frame->output[i]=((i*17%253)-126)/512.f;
    if(frame->context)frame->output[plz_rgb_index(frame->width,111,93,2)]=NAN;
    return PLZ_REFINE_APPLIED;
}

// Check signed corrections independently of the RGB projection. The
// last vector of each chroma row has only eight samples at this width.
static void check_packed_rows(void){
    if(!(av_get_cpu_flags()&AV_CPU_FLAG_AVX2))return;
    enum { w=48,h=4,n=w*h };
    _Alignas(float) int8_t codes[n*3/2];
    plz_compute gpu={.output=(float *)(void *)codes};
    for(int ten=0;ten<=1;ten++){
        int scale=ten?4:1,peak=ten?1023:255;
        AVFrame *src=av_frame_alloc(),*dst=av_frame_alloc();
        assert(src && dst);
        src->width=dst->width=w;src->height=dst->height=h;
        src->format=dst->format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
        assert(av_frame_get_buffer(src,32)>=0 && av_frame_get_buffer(dst,32)>=0);
        plz_refine_job job={.width=w,.height=h,.m=src,.target=dst,.gpu=&gpu,.scale=scale};
        int k=0;
        for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++){
            uint8_t *row=src->data[c]+y*src->linesize[c];
            for(int x=0;x<(w>>!!c);x++,k++){
                int v=k*137&peak;
                if(ten)((uint16_t*)row)[x]=v;else row[x]=v;
                codes[k]=(k%33-16)*scale;
            }
        }
        for(int y=0;y<h;y+=2)assert(plz_apply_delta_rows(&job,y));
        k=0;
        for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++){
            uint8_t *row=dst->data[c]+y*dst->linesize[c];
            for(int x=0;x<(w>>!!c);x++,k++){
                int v=(k*137&peak)+codes[k];
                assert((ten?((uint16_t*)row)[x]:row[x])==(v<0?0:v>peak?peak:v));
                int8_t saved=codes[k];
                codes[k]=INT8_MIN;
                assert(!plz_apply_delta_rows(&job,c?2*y:y&~1));
                codes[k]=saved;
                assert(plz_apply_delta_rows(&job,c?2*y:y&~1));
            }
        }
        av_frame_free(&src);av_frame_free(&dst);
    }
}

// Exercise the same correction through the fused path and the separate
// delta/commit passes. A corrupt last sample must leave the source intact.
static void check_fused_correction(int ph){
    int flags=av_get_cpu_flags();
    if(!(flags&AV_CPU_FLAG_AVX2))return;
    plz_compute gpu={.quality=1,.width=112,.height=ph,.run=synthetic_residual,
        .input_bytes=112*ph*6*sizeof(float),.output_bytes=112*ph*3*sizeof(float)};
    gpu.input=av_malloc(gpu.input_bytes);gpu.output=av_malloc(gpu.output_bytes);
    assert(gpu.input && gpu.output);
    plz_motion owner={.refine=av_mallocz(sizeof(plz_refinement))};
    assert(owner.refine);
    for(int packed=0;packed<=1;packed++)for(int ten=0;ten<=1;ten++){
        if(!packed && ph!=96)continue;
        int height=packed?ph:94;
        gpu.accepts_yuv=gpu.accepts_delta=packed;
        AVFrame *src=av_frame_alloc();assert(src);
        src->format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
        src->width=112;src->height=height;src->color_range=ten?AVCOL_RANGE_JPEG:AVCOL_RANGE_MPEG;
        src->colorspace=ten?AVCOL_SPC_BT709:AVCOL_SPC_SMPTE170M;
        src->color_trc=AVCOL_TRC_BT709;src->pts=123456;
        assert(av_frame_get_buffer(src,32)>=0);
        for(int c=0;c<3;c++)for(int y=0;y<(height>>!!c);y++){
            uint8_t *row=src->data[c]+y*src->linesize[c];
            for(int x=0;x<(112>>!!c);x++){
                int v=(x*37+y*73+c*87)&255;
                if(ten)((uint16_t*)row)[x]=v*4+(v&3);else row[x]=v;
            }
        }
        AVFrame *ref=av_frame_clone(src),*out=av_frame_clone(src);
        assert(ref && out && av_frame_make_writable(ref)>=0 && av_frame_make_writable(out)>=0);
        AVFrame *original=out;
        gpu.context=&owner;
        assert(plz_refine(owner.refine,src,src,&out,0,&gpu,1,1)==PLZ_REFINE_UNAVAILABLE);
        if(ph>=480)assert(owner.refine->net.pool);
        assert(out==original);
        for(int c=0;c<3;c++)for(int y=0;y<(height>>!!c);y++)
            assert(!memcmp(out->data[c]+y*out->linesize[c],src->data[c]+y*src->linesize[c],
                           (size_t)(112>>!!c)*(size_t)(1+ten)));
        gpu.context=NULL;
        assert(plz_refine(owner.refine,src,src,&out,0,&gpu,1,1)==PLZ_REFINE_APPLIED);
        assert(out!=original && owner.refine->corrected==original);
        assert(out->pts==src->pts && out->color_range==src->color_range &&
               out->colorspace==src->colorspace && out->color_trc==src->color_trc);
        av_force_cpu_flags(flags&~AV_CPU_FLAG_AVX2);
        assert(plz_refine(owner.refine,src,src,&ref,0,&gpu,1,1)==PLZ_REFINE_APPLIED);
        av_force_cpu_flags(flags);
        for(int c=0;c<3;c++)for(int y=0;y<(height>>!!c);y++)
            assert(!memcmp(out->data[c]+y*out->linesize[c],ref->data[c]+y*ref->linesize[c],
                           (size_t)(112>>!!c)*(size_t)(1+ten)));
        av_frame_free(&src);av_frame_free(&ref);av_frame_free(&out);
    }
    plz_motion_reset(&owner);
    av_free(gpu.input);av_free(gpu.output);
}

static void check_fast_prepare(void){
    AVFrame *a=av_frame_alloc(),*b=av_frame_alloc();assert(a && b);
    for(int i=0;i<2;i++){
        AVFrame *f=i?b:a;
        f->format=AV_PIX_FMT_YUV420P;f->width=300;f->height=250;
        assert(av_frame_get_buffer(f,32)>=0);
        for(int c=0;c<3;c++)for(int y=0;y<(f->height>>!!c);y++)
            for(int x=0;x<(f->width>>!!c);x++)
                f->data[c][y*f->linesize[c]+x]=c?128:64;
    }
    plz_compute compute={.prepare=prepare_deadline};
    plz_motion motion={.enabled=1,.quality=3,.compute=&compute};
    assert(!plz_interpolate(&motion,a,0,0));
    assert(plz_interpolate(&motion,b,41666,0));
    assert(prepare_calls==1 && prepared_quality==1);
    // Quality 3 uses ANVIL-S at half resolution for this 300x250 source;
    // pad the resulting 150x126 inference extent to 16-pixel dispatch tiles.
    assert(prepared_width==160 && prepared_height==128);
    assert(motion.anvil_deadline && !motion.anvil_used && motion.fast.factor==4);
    assert(!motion.anvil_cooldown);
    assert(plz_interpolate(&motion,a,83332,0));
    assert(prepare_calls==2 && prepared_width==80 && prepared_height==64);
    assert(motion.fast.factor==8 && !motion.anvil_cooldown);
    assert(plz_interpolate(&motion,b,124998,0));
    assert(prepare_calls==3 && prepared_width==48 && prepared_height==32);
    assert(motion.fast.factor==8 && motion.anvil_cooldown==1);
    assert(plz_interpolate(&motion,a,166664,0));
    assert(prepare_calls==3 && motion.anvil_skipped);
    assert(!plz_interpolate(&motion,a,1000000,0));
    assert(!motion.fast.factor && !motion.anvil_cooldown);
    plz_motion_reset(&motion);av_frame_free(&a);av_frame_free(&b);
}

static void check_pixel(void){
    unsigned state=98637;
    for(int ten=0;ten<2;ten++)for(int w=0;w<=256;w++)for(int n=0;n<64;n++){
        uint16_t v[4][8],out[8];
        for(int c=0;c<4;c++)for(int i=0;i<8;i++){
            state=1664525*state+1013904223;
            v[c][i]=(state>>16)&(ten?1023:255);
        }
        _mm_storeu_si128((__m128i*)out,plz_pixel8(_mm_loadu_si128((__m128i*)v[0]),
            _mm_loadu_si128((__m128i*)v[1]),_mm_loadu_si128((__m128i*)v[2]),
            _mm_loadu_si128((__m128i*)v[3]),w,ten));
        for(int i=0;i<8;i++)
            assert(out[i]==plz_pixel(v[0][i],v[1][i],v[2][i],v[3][i],w,ten));
    }
    // A coherent alternative should outweigh an ambiguous tile prior.
    assert(plz_pixel(0,200,220,220,128,0)>190);
    assert(plz_pixel(220,220,0,200,128,0)>190);
}

// Time the whole midpoint including motion search and the selected model.
static void check_uhd(int quality,int count){
    plz_motion m={.enabled=1,.quality=quality};
    AVFrame *f[2];
    init_uhd_pair(f);
    assert(!plz_interpolate(&m,f[0],0,0));
    if(quality==1 || quality==2 || quality==PLZ_ANVIL_COMPACT_QUALITY){
        plz_compute compute={.prepare=prepare_deadline};
        m.compute=&compute;
        int initial=prepare_calls,late=0;
        int64_t total=0,peak=0;
        for(int i=1;i<=26;i++){
            int64_t t=av_gettime_relative();
            assert(plz_interpolate(&m,f[i%2],(int64_t)i*41666,0));
            int64_t dt=av_gettime_relative()-t;
            if(i==1 || i==26){
                assert(m.anvil_deadline && !m.pixel_used && !m.anvil_skipped);
                assert(prepared_width==3840 && prepared_height==2160 && prepared_quality==quality);
            }else{
                assert(m.pixel_used && m.anvil_skipped && !m.anvil_used && !m.anvil_factor);
                late+=dt>41666;total+=dt;if(dt>peak)peak=dt;
            }
        }
        assert(prepare_calls==initial+2);
        printf("UHD ANVIL-%c simulated timeout: 24/24 Neural Pixel recovery frames, %d late, %.2f ms mean, %.2f ms peak\n",
               quality==1?'S':quality==2?'M':'C',late,total/24000.,peak/1000.);
        plz_motion_reset(&m);av_frame_free(&f[0]);av_frame_free(&f[1]);
        return;
    }
    int used=0,aborted=0,late=0,skipped=0,timely[3]={0};
    int64_t peak=0,total=0;
    for(int i=1;i<=count;i++){
        int factor=plz_anvil_fast_factor(&m.fast,plz_anvil_factor(quality,3840,2160));
        int64_t t=av_gettime_relative();
        assert(plz_interpolate(&m,f[i%2],(int64_t)i*41666,count==1?0:t));
        int64_t dt=av_gettime_relative()-t;
        if(quality==PLZ_PIXEL_QUALITY){
            assert(m.pixel_used && !m.refine && !m.anvil_used && !m.anvil_factor);
            ++used;total+=dt;
        }else if(m.anvil_used){
            ++used;total+=dt;
            assert(factor==16 || factor==32 || factor==64);
            if(dt<=41666)++timely[factor==16?0:factor==32?1:2];
            int width=(plz_anvil_extent(3840,factor)+15)&~15;
            int height=(plz_anvil_extent(2160,factor)+15)&~15;
            assert(m.refine->net.w==width && m.refine->net.h==height && m.refine->net.steps==1);
        }
        aborted+=m.anvil_deadline;skipped+=m.anvil_skipped;
        late+=dt>41666;
        if(dt>peak)peak=dt;
    }
    if(quality==PLZ_PIXEL_QUALITY){
        printf("4K 10-bit Neural Pixel: %d/%d applied, %d late, %.2f ms mean, %.2f ms peak\n",
               used,count,late,total/(1000.*used),peak/1000.);
        plz_motion_reset(&m);av_frame_free(&f[0]);av_frame_free(&f[1]);
        return;
    }
    printf("4K 10-bit ANVIL-%c Fast: %d/%d applied, %d stopped, %d skipped, %d late, %.2f ms applied mean, %.2f ms peak\n",
           quality==3?'S':'M',used,count,aborted,skipped,late,used?total/(1000.*used):0.,peak/1000.);
    printf("ANVIL-%c on-time corrections by inference divisor: x16=%d x32=%d x64=%d of %d frames\n",
           quality==3?'S':'M',timely[0],timely[1],timely[2],count);
    int required=AV_CPU_FLAG_AVX2|AV_CPU_FLAG_FMA3;
    if(count==1)assert(used==((av_get_cpu_flags()&required)==required));
    plz_motion_reset(&m);av_frame_free(&f[0]);av_frame_free(&f[1]);
}

// Exercise the actual large, aligned upload path. Keep the SSE run as
// a reference and compare the entire buffer, including both RGB triplets.
static void check_uhd_upload(int samples){
    if(!(av_get_cpu_flags()&AV_CPU_FLAG_AVX2))return;
    const int w=3840,h=2160;
    size_t bytes=(size_t)w*h*6*sizeof(float);
    plz_refinement *r=av_mallocz(sizeof(*r));assert(r);
    assert(avpriv_slicethread_create(&r->net.pool,&r->net,plz_anvil_rows,NULL,8)>=0);
    for(int y=1;y<h/16-1;y++)for(int x=1;x<w/16-1;x++)
        r->field[y*(w/16)+x]=(plz_flow){x%9-4,y%7-3,(x*31+y*13)%257};
    plz_compute gpu={.width=w,.height=h};
    float *buffers[]={av_malloc(bytes),av_malloc(bytes)};
    assert(buffers[0] && buffers[1]);
    int flags=av_get_cpu_flags();
    for(int ten=0;ten<2;ten++){
        AVFrame *f[]={av_frame_alloc(),av_frame_alloc()};
        for(int i=0;i<2;i++){
            assert(f[i]);f[i]->width=w;f[i]->height=h;
            f[i]->format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
            assert(av_frame_get_buffer(f[i],32)>=0);
            for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++){
                uint8_t *line=f[i]->data[c]+y*f[i]->linesize[c];
                for(int x=0;x<(w>>!!c);x++){
                    int code=(x*23+y*53+c*101+i*173)&1023;
                    if(ten)((uint16_t*)line)[x]=code;
                    else line[x]=code&255;
                }
            }
        }
        plz_refine_job j={.r=r,.a=f[0],.b=f[1],.width=w,.height=h,.kr=.2126f,.kb=.0722f,
            .yscale=219,.cscale=224,.black=16,.factor=1,.count=h,.scale=ten?4:1,.gpu=&gpu};
        int64_t total[2]={0};
        for(int n=0;n<=samples;n++)for(int pass=0;pass<2;pass++){
            int i=pass^(n&1);
            gpu.input=buffers[i];
            av_force_cpu_flags(i?flags:flags&~AV_CPU_FLAG_AVX2);
            int64_t begin=av_gettime_relative();
            plz_prepare_input(&j);
            if(n)total[i]+=av_gettime_relative()-begin;
        }
        av_force_cpu_flags(flags);
        assert(!memcmp(buffers[0],buffers[1],bytes));
        printf("4K %d-bit aligned input over %d pairs, SSE2 %.2f ms, AVX2 %.2f ms, %zu bytes identical\n",
               ten?10:8,samples,total[0]/(1000.*samples),total[1]/(1000.*samples),bytes);
        gpu.input=buffers[1];
        check_compact(&j,buffers[0],0);
        // The two staging allocations are no longer live. Reuse their
        // storage for a signed RGB correction and two full YUV delta maps.
        gpu.output=buffers[0];
        for(int n=0;n<w*h*3;n++)gpu.output[n]=((n*47%257)-128)/1024.f;
        int16_t *maps=(int16_t*)buffers[1];
        const int codes=w*h*3/2;
        j.count=h/2;
        total[0]=total[1]=0;
        for(int n=0;n<=samples;n++)for(int pass=0;pass<2;pass++){
            int i=pass^(n&1);
            r->delta=maps+i*codes;
            av_force_cpu_flags(i?flags:flags&~AV_CPU_FLAG_AVX2);
            int64_t begin=av_gettime_relative();
            plz_anvil_phase(&r->net,plz_residual,&j,j.count);
            if(n)total[i]+=av_gettime_relative()-begin;
            for(int k=0;k<8;k++)assert(!j.invalid[k]);
        }
        av_force_cpu_flags(flags);
        assert(!memcmp(maps,maps+codes,codes*sizeof(*maps)));
        printf("4K %d-bit residual over %d pairs, SSE2 %.2f ms, AVX2 %.2f ms, %d codes identical\n",
               ten?10:8,samples,total[0]/(1000.*samples),total[1]/(1000.*samples),codes);
        // Start both correction paths with the same motion midpoint.
        // Restore the in-place reference before timing either path.
        AVFrame *corrected=plz_motion_buffer(&r->corrected,f[0]);assert(corrected);
        total[0]=total[1]=0;
        for(int n=0;n<=samples;n++){
            assert(av_frame_copy(f[1],f[0])>=0);
            for(int pass=0;pass<2;pass++){
                int i=pass^(n&1);
                j.m=i?f[0]:f[1];
                j.target=i?corrected:NULL;
                r->delta=i?NULL:maps;
                int64_t begin=av_gettime_relative();
                plz_anvil_phase(&r->net,plz_residual,&j,j.count);
                if(!i)plz_anvil_phase(&r->net,plz_commit_pair,&j,j.count);
                if(n)total[i]+=av_gettime_relative()-begin;
                for(int k=0;k<8;k++)assert(!j.invalid[k]);
            }
            for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++)
                assert(!memcmp(f[1]->data[c]+y*f[1]->linesize[c],corrected->data[c]+y*corrected->linesize[c],
                               (size_t)(w>>!!c)*(size_t)(1+ten)));
        }
        printf("4K %d-bit correction over %d pairs, staged %.2f ms, fused %.2f ms, identical YUV\n",
               ten?10:8,samples,total[0]/(1000.*samples),total[1]/(1000.*samples));
        av_frame_free(&r->corrected);
        av_frame_free(&f[0]);av_frame_free(&f[1]);
    }
    avpriv_slicethread_free(&r->net.pool);
    av_free(buffers[0]);av_free(buffers[1]);av_free(r);
}

// Alternate which implementation runs first. Compare active samples only,
// since FFmpeg does not initialize the padding between rows.
static void check_uhd_motion(int pairs){
    const int flags=av_get_cpu_flags();
    if(!(flags&AV_CPU_FLAG_AVX2) || !(flags&AV_CPU_FLAG_SSSE3))return;
    AVFrame *f[2];
    init_uhd_pair(f);
    plz_motion m[2]={{.enabled=1},{.enabled=1}};
    int64_t total[2]={0};
    for(int i=0;i<2;i++)assert(!plz_interpolate(&m[i],f[0],0,0));
    for(int n=1;n<=pairs+1;n++){
        for(int pass=0;pass<2;pass++){
            int i=pass^(n&1);
            av_force_cpu_flags(i?flags:flags&~AV_CPU_FLAG_AVX2);
            int64_t begin=av_gettime_relative();
            int ok=plz_interpolate(&m[i],f[n%2],(int64_t)n*1000000/24,0);
            if(n>1)total[i]+=av_gettime_relative()-begin;
            assert(ok);
        }
        const AVFrame *a=m[0].middle,*b=m[1].middle;
        for(int c=0;c<3;c++)for(int y=0;y<(a->height>>!!c);y++)
            assert(!memcmp(a->data[c]+y*a->linesize[c],b->data[c]+y*b->linesize[c],
                           (a->width>>!!c)*sizeof(uint16_t)));
    }
    av_force_cpu_flags(flags);
    printf("4K 10-bit motion over %d pairs, SSSE3 %.2f ms, AVX2 %.2f ms, identical YUV\n",
           pairs,total[0]/(1000.*pairs),total[1]/(1000.*pairs));
    for(int i=0;i<2;i++){
        plz_motion_reset(&m[i]);
        av_frame_free(&f[i]);
    }
}

// Advertise compact input only at prepare time on the reference path.
// Both providers consume the same bytes and return a zero correction.
static int compact_prepare(plz_compute *gpu,int quality,int w,int h,int64_t dt,int64_t (*now)(void)){
    (void)quality;(void)w;(void)h;(void)dt;(void)now;
    gpu->accepts_yuv=1;
    return PLZ_REFINE_APPLIED;
}
static int compact_run(plz_compute *gpu,int64_t dt,int64_t (*now)(void)){
    (void)dt;(void)now;
    assert(gpu->pair_format && gpu->delta_flags);
    return gpu->context?PLZ_REFINE_DEADLINE:PLZ_REFINE_APPLIED;
}

static void check_compact_blend(int w,int h,int ten,int pairs){
    if(!(av_get_cpu_flags()&AV_CPU_FLAG_AVX2))return;
    AVFrame *f[2];
    plz_motion m[2]={{0}};
    plz_compute gpu[2];
    int64_t total[2]={0};
    for(int i=0;i<2;i++){
        AVFrame *a=f[i]=av_frame_alloc();
        assert(a);a->width=w;a->height=h;a->format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
        assert(av_frame_get_buffer(a,32)>=0);
        for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++){
            uint8_t *row=a->data[c]+y*a->linesize[c];
            for(int x=0;x<(w>>!!c);x++){
                int code=pattern(x+(4*i>>!!c),y+c*3);
                if(ten)((uint16_t*)row)[x]=4*code+((x+y+i)&3);
                else row[x]=code;
            }
        }
        gpu[i]=(plz_compute){.width=w,.height=h,.quality=1,.input_bytes=(size_t)w*h*24,
            .output_bytes=(size_t)w*h*12,.prepare=compact_prepare,.run=compact_run,.accepts_delta=1};
        gpu[i].input=av_malloc(gpu[i].input_bytes);
        gpu[i].output=av_mallocz(gpu[i].output_bytes);
        assert(gpu[i].input && gpu[i].output);
        m[i]=(plz_motion){.enabled=1,.quality=1,.compute=&gpu[i]};
        assert(!plz_interpolate(&m[i],f[0],0,0));
    }
    // Also cover expired motion, failed preparation and a late dispatch.
    for(int n=1;n<=pairs+4;n++){
        int failure=n-pairs-1;
        for(int pass=0;pass<2;pass++){
            int i=pass^(n&1);
            gpu[i].accepts_yuv=i;
            m[i].anvil_cooldown=0;
            if(i && failure==2)gpu[i].prepare=prepare_deadline;
            else gpu[i].prepare=compact_prepare;
            gpu[i].context=i && failure==3?&m[i]:NULL;
            int64_t start=av_gettime_relative();
            assert(plz_interpolate(&m[i],f[n%2],(int64_t)n*1000000/24,i && failure==1?start-100000:0));
            if(n>1 && failure<=0)total[i]+=av_gettime_relative()-start;
            assert(!m[i].refine->pending_blend);
            if(n>1 && h>=480){
                plz_anvil *net=&m[i].refine->net;
                assert(net->pool && !m[i].workers && !net->phase && !net->phase_data);
            }
            if(i && failure>0)assert(m[i].anvil_deadline && !m[i].anvil_gpu);
            else assert(m[i].anvil_gpu);
        }
        if(failure<=0)assert(!memcmp(gpu[0].input,gpu[1].input,plz_pair_bytes(&gpu[0])));
        AVFrame *a=m[0].middle,*b=m[1].middle;
        for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++)
            assert(!memcmp(a->data[c]+y*a->linesize[c],b->data[c]+y*b->linesize[c],
                           (size_t)(w>>!!c)*(size_t)(1+ten)));
    }
    printf("%dx%d %d-bit motion, packing and zero correction over %d pairs: separate %.2f ms, fused %.2f ms, identical input and YUV\n",
           w,h,ten?10:8,pairs,total[0]/(1000.*pairs),total[1]/(1000.*pairs));
    for(int i=0;i<2;i++){
        plz_motion_reset(&m[i]);av_frame_free(&f[i]);av_free(gpu[i].input);av_free(gpu[i].output);
    }
}

int main(int argc,char **argv){
    assert(argc==4);
    check_pixel();
    const char *pixel=getenv("PLEAZYNG_PIXEL_FRAMES");
    int samples=pixel?atoi(pixel):4;
    assert(samples>=1 && samples<=43200);
    check_uhd(PLZ_PIXEL_QUALITY,samples);
    check_search();check_search_edge();
    check_gpu_staging(102,94);check_gpu_staging(104,94);check_gpu_staging(112,94);check_gpu_staging(112,96);
    const char *uploads=getenv("PLEAZYNG_UPLOAD_PAIRS");
    if(uploads){
        int n=atoi(uploads);
        assert(n>=1 && n<=7200);
        check_uhd_motion(n);
        check_uhd_upload(n);
    }
    check_reflected_input();check_adaptive_sampling();check_expansion();check_fast_prepare();check_setup_retry();check_fused_correction(96);
    // 248 chroma rows split unevenly over 24 bands. Corrupt the last
    // short vector of V in the final band before retrying a clean frame.
    check_fused_correction(496);
    check_packed_rows();
    check_compact_blend(112,96,0,2);
    check_compact_blend(112,96,1,2);
    if(uploads)check_compact_blend(3840,2160,1,atoi(uploads));
    int flags=av_get_cpu_flags();
    if(flags&AV_CPU_FLAG_AVX2){
        av_force_cpu_flags(flags&~AV_CPU_FLAG_AVX2);
        check_expansion();check_gpu_staging(104,94);
        av_force_cpu_flags(flags);
    }
    const char *frames=getenv("PLEAZYNG_FAST_FRAMES");
    int count=frames?atoi(frames):1;
    assert(count>=1 && count<=7200);
    check_uhd(1,26);check_uhd(2,26);check_uhd(PLZ_ANVIL_COMPACT_QUALITY,26);
    model_path=argv[1];check_uhd(3,count);
    model_path=argv[2];check_uhd(4,count);
    // Every confidence value, including exact endpoints and half-way
    // rounding, must match the unvectorized 10-bit formula.
    for(unsigned w=0;w<=256;w++)for(unsigned base=0;base<2047;base+=8){
        uint16_t a[8],b[8],out[8];
        for(unsigned i=0;i<8;i++){
            a[i]=(base+i)%2047;b[i]=(2046-((base+i)*317)%2047);
        }
        __m128i mixed=plz_blend8(_mm_loadu_si128((const __m128i*)a),_mm_loadu_si128((const __m128i*)b),w);
        _mm_storeu_si128((__m128i*)out,mixed);
        for(unsigned i=0;i<8;i++)assert(out[i]==(a[i]*(256-w)+b[i]*w+256)/512);
    }
    model_path=argv[1];
    AVFrame *a=picture(4),*b=picture(0),*cut=picture(-1);
    plz_motion pixelMotion={.enabled=1,.quality=PLZ_PIXEL_QUALITY};
    assert(!plz_interpolate(&pixelMotion,a,0,0));
    assert(plz_interpolate(&pixelMotion,b,41666,0) && pixelMotion.pixel_used);
    assert(!plz_interpolate(&pixelMotion,cut,83332,0) && !pixelMotion.pixel_used);
    plz_motion_reset(&pixelMotion);
    plz_motion m={0};
    assert(!plz_interpolate(&m,a,0,0) && !m.previous);
    m.enabled=1;m.quality=1;
    assert(!plz_interpolate(&m,a,0,0));
    assert(plz_interpolate(&m,b,41666,0));
    assert(m.middle->pts==20833);
    int requires=AV_CPU_FLAG_AVX2|AV_CPU_FLAG_FMA3;
    assert(m.anvil_used==((av_get_cpu_flags()&requires)==requires));
    int warp=0,still=0;
    for(int y=16;y<80;y++)for(int x=16;x<80;x++){
        int truth=pattern(x+2,y);
        warp+=abs(m.middle->data[0][y*m.middle->linesize[0]+x]-truth);
        still+=abs((pattern(x+4,y)+pattern(x,y))/2-truth);
    }
    assert(warp*2<still);
    if(m.anvil_used){
        // Compare every output sample across threaded and serial row phases,
        // including padding, a partial strip and subsampled planes.
        AVFrame *reference=av_frame_clone(m.middle);assert(reference);
        if(m.refine->net.pool)avpriv_slicethread_free(&m.refine->net.pool);
        av_frame_free(&m.previous);av_frame_free(&m.middle);
        assert(!plz_interpolate(&m,a,0,0));
        assert(plz_interpolate(&m,b,41666,0) && m.anvil_used);
        for(int c=0;c<3;c++)for(int y=0;y<(b->height>>!!c);y++)
            assert(!memcmp(m.middle->data[c]+y*m.middle->linesize[c],
                           reference->data[c]+y*reference->linesize[c],b->width>>!!c));
        av_frame_free(&reference);
    }
    assert(!plz_interpolate(&m,cut,83332,0));
    assert(!plz_interpolate(&m,b,100000,0));
    assert(!plz_interpolate(&m,b,3000000,0));
    assert(!plz_interpolate(&m,b,AV_NOPTS_VALUE,0) && !m.previous);
    plz_motion_reset(&m);
    model_path=argv[3];
    plz_motion compact={.enabled=1,.quality=PLZ_ANVIL_COMPACT_QUALITY};
    assert(!plz_interpolate(&compact,a,0,0));
    assert(plz_interpolate(&compact,b,41666,0));
    assert(compact.anvil_used==((av_get_cpu_flags()&requires)==requires));
    if(compact.anvil_used)assert(compact.refine->net.spec==&plz_l);
    plz_motion_reset(&compact);
    model_path=argv[1];
    assert(!m.refine && !m.anvil_used);
    plz_motion base={.enabled=1};
    assert(!plz_interpolate(&base,a,0,0));
    assert(!plz_interpolate(&m,a,0,0));
    assert(plz_interpolate(&base,b,41666,0));
    assert(plz_interpolate(&m,b,41666,av_gettime_relative()-100000));
    assert(!m.anvil_used && m.anvil_deadline && m.anvil_cooldown==24);
    for(int c=0;c<3;c++)for(int y=0;y<(b->height>>!!c);y++)
        assert(!memcmp(m.middle->data[c]+y*m.middle->linesize[c],
                       base.middle->data[c]+y*base.middle->linesize[c],b->width>>!!c));
    assert(plz_interpolate(&m,a,83332,0));
    assert(!m.anvil_used && !m.anvil_deadline && m.anvil_cooldown==23 && m.anvil_skipped);
    assert(m.pixel_used);
    plz_motion recovery={.enabled=1,.quality=PLZ_PIXEL_QUALITY};
    assert(!plz_interpolate(&recovery,b,41666,0));
    assert(plz_interpolate(&recovery,a,83332,0));
    for(int c=0;c<3;c++)for(int y=0;y<(a->height>>!!c);y++)
        assert(!memcmp(m.middle->data[c]+y*m.middle->linesize[c],
                       recovery.middle->data[c]+y*recovery.middle->linesize[c],a->width>>!!c));
    plz_motion_reset(&recovery);
    plz_motion_reset(&m);
    m.quality=3;
    assert(!plz_interpolate(&m,a,0,0));
    for(int i=1;i<=5;i++){
        assert(plz_interpolate(&m,i%2?b:a,i*41666,av_gettime_relative()-100000));
        assert(m.anvil_deadline==(i==1 || i==3));
        assert(m.anvil_skipped==!m.anvil_deadline);
    }
    assert(!m.anvil_cooldown && m.backoff==2);
    assert(plz_interpolate(&m,a,6*41666,0));
    if(m.anvil_used)assert(!m.backoff);
    assert(m.fast.factor==4 && m.fast.on_time==1);
    m.quality=1;
    plz_motion_reset(&base);
    plz_motion_reset(&m);
    model_path="/dev/null";
    assert(!plz_interpolate(&m,a,0,0));
    assert(plz_interpolate(&m,b,41666,0) && !m.anvil_used);
    assert(m.anvil_unavailable && m.anvil_cooldown==24);
    for(int i=2;i<=25;i++){
        assert(plz_interpolate(&m,i%2?b:a,i*41666,0));
        assert(m.pixel_used && m.anvil_skipped && !m.anvil_used && !m.anvil_factor);
    }
    assert(plz_interpolate(&m,a,26*41666,0) && !m.pixel_used && m.anvil_unavailable);
    plz_motion_reset(&m);
    // No CPU weights. An expired job and a nonfinite last pixel must
    // both leave every sample of the fallback picture intact.
    float *input=av_malloc(112*96*6*sizeof(float)),*output=av_malloc(112*96*3*sizeof(float));
    assert(input && output);
    plz_compute frame={1,112,96,input,output,112*96*6*sizeof(float),112*96*3*sizeof(float),NULL,reject};
    frame.end_frame=finished_frame;
    assert(!plz_compute_matches(&frame,2,112,96) && !plz_compute_matches(&frame,1,96,96));
    for(int i=0;i<3;i++){
        m.compute=&frame;
        if(i==2)--frame.input_bytes;
        assert(!plz_interpolate(&base,a,0,0) && !plz_interpolate(&m,a,0,0));
        assert(plz_interpolate(&base,b,41666,0) && plz_interpolate(&m,b,41666,0));
        assert(!m.anvil_used && m.anvil_deadline==(i==0));
        assert(!m.anvil_gpu && m.anvil_unavailable==(i!=0));
        for(int c=0;c<3;c++)for(int y=0;y<(b->height>>!!c);y++)
            assert(!memcmp(m.middle->data[c]+y*m.middle->linesize[c],
                           base.middle->data[c]+y*base.middle->linesize[c],b->width>>!!c));
        plz_motion_reset(&m);plz_motion_reset(&base);
        assert(!m.compute);
    }
    assert(calls==2 && finished==3);
    ++frame.input_bytes;
    m.compute=&frame;
    assert(!plz_interpolate(&m,a,0,0));
    assert(plz_interpolate(&m,b,41666,0) && m.anvil_used && m.anvil_gpu && !m.anvil_unavailable);
    plz_motion_reset(&m);
    assert(!m.anvil_gpu && !m.anvil_unavailable && finished==4);
    // A descriptor mismatch rejects the GPU. Attribute the retry to the CPU.
    --frame.input_bytes;
    model_path=argv[1];
    m.compute=&frame;
    assert(!plz_interpolate(&m,a,0,0));
    assert(plz_interpolate(&m,b,41666,0) && !m.anvil_gpu);
    assert(m.anvil_used==((av_get_cpu_flags()&requires)==requires));
    assert(m.anvil_unavailable==!m.anvil_used);
    plz_motion_reset(&m);
    av_free(input);av_free(output);
    av_frame_free(&a);av_frame_free(&b);av_frame_free(&cut);
}
