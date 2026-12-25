// SPDX-License-Identifier: GPL-3.0-or-later
static const char *model_path;
#define PLZ_ANVIL_PATH model_path
#define PLZ_ANVIL_M_PATH model_path
#include "../native/motion.hpp"
#include <assert.h>
#include <string.h>

static int pattern(int x,int y){
    return ((x*117+y*79+x*y*13)^(x*x+5*y))&255;
}

static AVFrame *picture(int offset){
    AVFrame *f=av_frame_alloc();
    f->format=AV_PIX_FMT_YUV420P;f->width=102;f->height=94;
    assert(av_frame_get_buffer(f,32)>=0);
    for(int c=0;c<3;c++)for(int y=0;y<(f->height>>!!c);y++)
        for(int x=0;x<(f->width>>!!c);x++)
            f->data[c][y*f->linesize[c]+x]=offset<0?0:c?128:pattern(x+offset,y);
    return f;
}
static int calls;
static int reject(plz_compute *frame,int64_t deadline,int64_t (*now)(void)){
    (void)deadline;
    assert(now()>0);
    ++calls;
    for(int i=0;i<112*96;i++){
        for(int j=0;j<6;j++)assert(frame->input[i*8+j]>=0 && frame->input[i*8+j]<=1);
        assert(!frame->input[i*8+6] && !frame->input[i*8+7]);
    }
    for(int i=0;i<112*96*4;i++)frame->output[i]=0.1f;
    frame->output[(93*112+101)*4]=NAN;
    return calls==1?PLZ_REFINE_DEADLINE:PLZ_REFINE_APPLIED;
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
            for(int dy=-4;dy<=4;dy++){
                uint16_t cost[9];
                plz_sad_row(&a,&b,16,16,dy,cost);
                for(int dx=-4;dx<=4;dx++)
                    assert(cost[dx+4]==plz_sad(&a,&b,16,16,dx,dy));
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

static void check_expansion(void){
    plz_refinement *r=av_mallocz(sizeof(*r));assert(r);
    for(int ten=0;ten<=1;ten++)for(int factor=2;factor<=16;factor*=2){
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

// Time full 4K interpolation, including motion, both aligned inputs, the
// reduced model and the correction. Report skips separately from timings.
static void check_fast(int quality,int count){
    plz_motion m={.enabled=1,.quality=quality};
    AVFrame *f[2]={av_frame_alloc(),av_frame_alloc()};
    for(int i=0;i<2;i++){
        AVFrame *a=f[i];assert(a);
        a->width=3840;a->height=2160;a->format=AV_PIX_FMT_YUV420P10LE;
        assert(av_frame_get_buffer(a,32)>=0);
        for(int c=0;c<3;c++)for(int y=0;y<(a->height>>!!c);y++){
            uint16_t *row=(uint16_t*)(a->data[c]+y*a->linesize[c]);
            for(int x=0;x<(a->width>>!!c);x++)
                row[x]=c?512:4*pattern(x+4*i,y)+((x+y)&3);
        }
    }
    assert(!plz_interpolate(&m,f[0],0,0));
    int used=0,aborted=0,late=0,skipped=0;
    int64_t peak=0,total=0;
    for(int i=1;i<=count;i++){
        int64_t t=av_gettime_relative();
        assert(plz_interpolate(&m,f[i%2],(int64_t)i*41666,count==1?0:t));
        int64_t dt=av_gettime_relative()-t;
        if(m.anvil_used){
            ++used;total+=dt;
            assert(m.refine->net.w==240 && m.refine->net.h==144 && m.refine->net.steps==1);
        }
        aborted+=m.anvil_deadline;skipped+=m.anvil_skipped;
        late+=dt>41666;
        if(dt>peak)peak=dt;
    }
    printf("4K 10-bit ANVIL-%c Fast: %d/%d applied, %d stopped, %d skipped, %d late, %.2f ms applied mean, %.2f ms peak\n",
           quality==3?'S':'M',used,count,aborted,skipped,late,used?total/(1000.*used):0.,peak/1000.);
    int required=AV_CPU_FLAG_AVX2|AV_CPU_FLAG_FMA3;
    if(count==1)assert(used==((av_get_cpu_flags()&required)==required));
    plz_motion_reset(&m);av_frame_free(&f[0]);av_frame_free(&f[1]);
}

int main(int argc,char **argv){
    assert(argc==3);
    check_search();check_expansion();
    const char *frames=getenv("PLEAZYNG_FAST_FRAMES");
    int count=frames?atoi(frames):1;
    assert(count>=1 && count<=7200);
    model_path=argv[1];check_fast(3,count);
    model_path=argv[2];check_fast(4,count);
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
    m.quality=1;
    plz_motion_reset(&base);
    plz_motion_reset(&m);
    model_path="/dev/null";
    assert(!plz_interpolate(&m,a,0,0));
    assert(plz_interpolate(&m,b,41666,0) && !m.anvil_used);
    plz_motion_reset(&m);
    // No CPU weights. An expired job and a nonfinite last pixel must
    // both leave every sample of the fallback picture intact.
    float *input=av_malloc(112*96*8*sizeof(float)),*output=av_malloc(112*96*4*sizeof(float));
    assert(input && output);
    plz_compute frame={1,112,96,input,output,112*96*8*sizeof(float),112*96*4*sizeof(float),NULL,reject};
    assert(!plz_compute_matches(&frame,2,112,96) && !plz_compute_matches(&frame,1,96,96));
    for(int i=0;i<3;i++){
        m.compute=&frame;
        if(i==2)--frame.input_bytes;
        assert(!plz_interpolate(&base,a,0,0) && !plz_interpolate(&m,a,0,0));
        assert(plz_interpolate(&base,b,41666,0) && plz_interpolate(&m,b,41666,0));
        assert(!m.anvil_used && m.anvil_deadline==(i==0));
        for(int c=0;c<3;c++)for(int y=0;y<(b->height>>!!c);y++)
            assert(!memcmp(m.middle->data[c]+y*m.middle->linesize[c],
                           base.middle->data[c]+y*base.middle->linesize[c],b->width>>!!c));
        plz_motion_reset(&m);plz_motion_reset(&base);
        assert(!m.compute);
    }
    assert(calls==2);
    av_free(input);av_free(output);
    av_frame_free(&a);av_frame_free(&b);av_frame_free(&cut);
}
