// SPDX-License-Identifier: GPL-3.0-or-later
#include <assert.h>
#include <string.h>
static const char *model_path;
#define PLZ_ANVIL_PATH model_path
// Both paths share the player decoder translation unit.
#include "../native/native_video.hpp"
#include "../native/postprocess.hpp"

// This host-side test exercises the CPU postprocess path without a PS5 AGC
// runtime. Keep the optional compute binding unavailable in this fixture.
int plz_agc_compute_attach(plz_compute *compute){
    (void)compute;
    return 0;
}
void plz_agc_compute_detach(plz_compute *compute){
    (void)compute;
}

static void test_surface(int width,int height,int trc,int dovi,int quality){
    int pitch=width+32;
    uint16_t *y=av_calloc(pitch,height*2),*uv=av_calloc(pitch,height);
    assert(y && uv);
    evo_dovi_params rpu={0};
    rpu.lohi[0][3]=1000;
    rpu.plz_base_trc=AVCOL_TRC_ARIB_STD_B67;
    pp_frame src={.width=width,.height=height,.format=PP_FRAME_NV12_10,
        .color_trc=trc,.coded_height=height+8,.strides={pitch*2,pitch*2},
        .planes={(uint8_t*)y,(uint8_t*)uv},.dovi=dovi?&rpu:NULL,.dovi_size=dovi?sizeof(rpu):0};
    for(int i=0;i<pitch*height/2;i+=2){uv[i]=517;uv[i+1]=507;}
    for(int i=0;i<pitch*height;i++)y[i]=513;
    plz_post p={0};p.motion.quality=quality;
    assert(!plz_post_frame(&p,&src,NULL));
    for(int i=0;i<pitch*height;i++)y[i]=517;
    src.pts_us=41666;
    rpu.plz_probe_token=45;rpu.plz_reconstructed=1;rpu.plz_fel_profile7=1;
    rpu.plz_fel_session=7;rpu.plz_fel_picture=19;
    pp_frame out=src;
    assert(plz_post_frame(&p,&out,NULL));
    assert(out.pts_us==20833 && out.format==PP_FRAME_YUV420P10 && !out.coded_height);
    assert(out.color_trc==trc && !!out.dovi==dovi);
    if(dovi){
        assert(!((const evo_dovi_params*)out.dovi)->plz_probe_token);
        assert(!((const evo_dovi_params*)out.dovi)->plz_reconstructed);
        assert(!((const evo_dovi_params*)out.dovi)->plz_fel_profile7);
        assert(!((const evo_dovi_params*)out.dovi)->plz_fel_session);
        assert(!((const evo_dovi_params*)out.dovi)->plz_fel_picture);
        assert(((const evo_dovi_params*)out.dovi)->plz_base_trc==AVCOL_TRC_ARIB_STD_B67);
    }
    assert(!p.motion.anvil_used);
    assert(p.motion.pixel_used==(quality==PLZ_PIXEL_QUALITY));
    if(p.motion.pixel_used){
        assert(p.metrics.frames==1 && p.metrics.cpu_applied==1 && !p.metrics.gpu_applied);
        assert(p.metrics.graph_width==width && p.metrics.graph_height==height);
    }
    for(int c=0;c<3;c++)for(int row=0;row<(height>>!!c);row++){
        const uint16_t *pixels=(const uint16_t*)(out.planes[c]+row*out.strides[c]);
        for(int x=0;x<(width>>!!c);x++)assert(pixels[x]==(c==0?515:c==1?517:507));
    }
    // Simulate native decoder writing the next reference surface and RPU.
    y[0]=0;uv[0]=0;rpu.lohi[0][3]=800;
    assert(plz_post_pending(&p,&out));
    assert(out.pts_us==41666 && *(const uint16_t*)out.planes[0]==517);
    assert(*(const uint16_t*)out.planes[1]==517 && out.color_trc==trc);
    if(dovi){
        assert(((const evo_dovi_params*)out.dovi)->lohi[0][3]==1000);
        assert(((const evo_dovi_params*)out.dovi)->plz_probe_token==45);
    }
    assert(!plz_post_pending(&p,&out));
    if(dovi){
        p.skip=0;
        rpu.lohi[0][3]=1000;
        rpu.plz_base_trc=AVCOL_TRC_BT709;
        src.pts_us+=41666;
        assert(!plz_post_frame(&p,&src,NULL)); // same transform, different base
        rpu.lohi[0][3]=800;
    }
    p.skip=0;
    src.pts_us+=41666;
    if(!dovi)src.color_trc=AVCOL_TRC_BT709;
    assert(!plz_post_frame(&p,&src,NULL)); // transfer or transform change
    src.pts_us+=16667;
    assert(!plz_post_frame(&p,&src,NULL) && !p.motion.previous);
    src.pts_us+=41666;src.strides[0]=width;
    assert(!plz_post_frame(&p,&src,NULL) && !p.motion.previous);
    plz_post_reset(&p);
    av_free(y);av_free(uv);
}
static void check_snapshot(void){
    plz_post p={0};
    for(int ten=0;ten<=1;ten++)for(int width=32;width<=66;width+=2){
        int stride=(width+6)*(1+ten);
        pp_frame src={.width=width,.height=34,.format=ten?PP_FRAME_NV12_10:PP_FRAME_NV12,
                      .strides={stride,stride}};
        uint8_t data[2][34*144];
        for(int c=0;c<2;c++){
            src.planes[c]=data[c];
            for(int y=0;y<(34>>c);y++)for(int x=0;x<stride;x++)
                data[c][stride*y+x]=(uint8_t)(x*73+y*39+c*113);
        }
        AVFrame *copy=plz_snapshot(&p,&src);assert(copy);
        for(int c=0;c<3;c++)for(int y=0;y<(34>>!!c);y++)for(int x=0;x<(width>>!!c);x++){
            const uint8_t *expected=data[!!c]+stride*y+(c?2*x+c-1:x)*(1+ten);
            assert(!memcmp(expected,copy->data[c]+y*copy->linesize[c]+x*(1+ten),1+ten));
        }
    }
    plz_post_reset(&p);
}

// An odd number of chroma rows splits unevenly across the worker bands.
// Include padded strides and a final partial SIMD group in every format.
static void check_parallel_snapshot(int shared){
    plz_post p={0};
    AVSliceThread *pool=NULL;
    const int w=514,h=482;
    for(int nv=0;nv<2;nv++)for(int ten=0;ten<2;ten++){
        int bytes=1+ten;
        pp_frame src={.width=w,.height=h,
            .format=nv?(ten?PP_FRAME_NV12_10:PP_FRAME_NV12):(ten?PP_FRAME_YUV420P10:PP_FRAME_YUV420P)};
        for(int c=0;c<(nv?2:3);c++){
            src.strides[c]=((w>>(c && !nv))+2*(c+1))*bytes;
            int size=src.strides[c]*(h>>!!c);
            uint8_t *data=av_malloc(size);assert(data);
            for(int i=0;i<size;i++)data[i]=(i*17+i/251+c*77)&255;
            src.planes[c]=data;
        }
        // Simulate ANVIL becoming available after the first snapshot,
        // then losing the model pool when the stream changes.
        if(shared && !nv && ten){
            p.motion.refine=av_mallocz(sizeof(plz_refinement));assert(p.motion.refine);
            plz_anvil *net=&p.motion.refine->net;
            assert(avpriv_slicethread_create(&net->pool,net,plz_anvil_rows,NULL,8)>=0);
        }
        if(shared && nv && ten){
            plz_anvil_free(&p.motion.refine->net);
            pool=NULL;
        }
        AVFrame *copy=plz_snapshot(&p,&src);assert(copy);
        assert(!p.motion.stage && !p.motion.stage_context);
        if(shared && nv!=ten){
            plz_anvil *net=&p.motion.refine->net;
            assert(net->pool && !p.motion.workers && !net->phase && !net->phase_data);
        }else{
            if(!pool)pool=p.motion.workers;
            assert(pool && pool==p.motion.workers);
        }
        for(int c=0;c<3;c++)for(int y=0;y<(h>>!!c);y++){
            int plane=nv && c?1:c;
            const uint8_t *row=src.planes[plane]+src.strides[plane]*y;
            for(int x=0;x<(w>>!!c);x++){
                int pos=nv && c?2*x+c-1:x;
                assert(!memcmp(copy->data[c]+copy->linesize[c]*y+x*bytes,row+pos*bytes,bytes));
            }
        }
        for(int c=0;c<(nv?2:3);c++)av_free((void*)src.planes[c]);
    }
    plz_post_reset(&p);
    assert(!p.motion.workers);
}

int main(int argc,char **argv){
    check_snapshot();check_parallel_snapshot(0);
    if((av_get_cpu_flags()&AV_CPU_FLAG_AVX2) && (av_get_cpu_flags()&AV_CPU_FLAG_FMA3))check_parallel_snapshot(1);
    assert(argc==2);model_path=argv[1];
    plz_post timed={.motion={.quality=1,.anvil_used=1,.anvil_gpu=1},.midpoint_us=40000,.interval_us=41667};
    plz_measure(&timed,3840,2160);
    assert(timed.metrics.gpu_applied==1 && !timed.metrics.cpu_applied);
    timed.motion.anvil_used=timed.motion.anvil_gpu=0;
    timed.midpoint_us=50000;timed.motion.anvil_deadline=1;plz_measure(&timed,3840,2160);
    assert(timed.metrics.frames==2 && timed.metrics.late==1 && timed.metrics.maximum==50000);
    assert(timed.metrics.aborted==1);timed.motion.anvil_deadline=0;
    assert(timed.metrics.total==90000 && timed.metrics.budget==83334);
    timed.motion.anvil_skipped=timed.motion.pixel_used=1;plz_measure(&timed,3840,2160);
    assert(timed.metrics.pixel_recovery==1 && timed.metrics.pixel_recovery_late==1);
    assert(timed.metrics.gpu_applied==1 && !timed.metrics.cpu_applied);
    timed.motion.pixel_used=0;
    assert(timed.metrics.skipped==1 && timed.metrics.frames==2 && timed.metrics.total==90000);
    timed.motion.anvil_skipped=0;
    timed.motion.anvil_unavailable=1;
    plz_measure(&timed,3840,2160);
    assert(timed.metrics.unavailable==1 && timed.metrics.frames==2 && timed.metrics.total==90000);
    timed.motion.anvil_unavailable=0;timed.motion.anvil_used=1;
    timed.motion.quality=2;plz_measure(&timed,3840,2160);assert(timed.metrics.frames==1);
    assert(!timed.metrics.skipped && !timed.metrics.unavailable);
    assert(timed.metrics.cpu_applied==1 && !timed.metrics.gpu_applied);
    plz_measure(&timed,1920,1080);assert(timed.metrics.frames==1 && timed.metrics.width==1920);
    assert(timed.metrics.graph_width==1920 && timed.metrics.graph_height==1088);
    for(int mode=3;mode<=4;mode++){
        timed.motion.quality=mode;
        plz_measure(&timed,3840,2160);
        assert(timed.metrics.frames==1 && timed.metrics.width==3840 && timed.metrics.height==2160);
        assert(timed.metrics.graph_width==240 && timed.metrics.graph_height==144);
    }
    timed.motion.anvil_factor=32;
    plz_measure(&timed,3840,2160);
    assert(timed.metrics.graph_width==128 && timed.metrics.graph_height==80);
    timed.motion.anvil_skipped=1;timed.motion.anvil_factor=0;
    plz_measure(&timed,3840,2160);
    assert(timed.metrics.graph_width==128 && timed.metrics.skipped==1);
    plz_post_reset(&timed);assert(!timed.metrics.frames);
    timed.motion.quality=PLZ_PIXEL_QUALITY;timed.motion.pixel_used=1;
    plz_measure(&timed,102,94);
    assert(timed.metrics.graph_width==102 && timed.metrics.graph_height==94 &&
           timed.metrics.cpu_applied==1 && !timed.metrics.gpu_applied);
    plz_post_reset(&timed);
    test_surface(102,94,AVCOL_TRC_ARIB_STD_B67,0,1);
    test_surface(3840,2160,AVCOL_TRC_SMPTE2084,1,1);
    test_surface(3840,2160,AVCOL_TRC_SMPTE2084,1,PLZ_PIXEL_QUALITY);
    plz_post p={0};p.motion.quality=1;
    AVFrame *f=av_frame_alloc();
    f->width=102;f->height=94;f->format=AV_PIX_FMT_YUV420P10LE;
    f->color_trc=AVCOL_TRC_BT709;
    assert(av_frame_get_buffer(f,32)>=0);
    for(int c=0;c<3;c++)for(int y=0;y<(f->height>>!!c);y++){
        uint16_t *row=(uint16_t*)(f->data[c]+y*f->linesize[c]);
        for(int x=0;x<(f->width>>!!c);x++)row[x]=c?513:(x*37+y*53)%899+65;
    }
    pp_frame frame={.color_trc=AVCOL_TRC_BT709};
    assert(!plz_post_frame(&p,&frame,f));
    frame.pts_us=40000;
    assert(plz_post_frame(&p,&frame,f));
    assert(p.midpoint_us>=0 && p.interval_us==40000);
    int required=AV_CPU_FLAG_AVX2|AV_CPU_FLAG_FMA3;
    if(!p.motion.anvil_deadline)
        assert(p.motion.anvil_used==((av_get_cpu_flags()&required)==required));
    int fine=0;
    for(int y=0;y<f->height;y++){
        const uint16_t *line=(const uint16_t*)(frame.planes[0]+y*frame.strides[0]);
        for(int x=0;x<f->width;x++){
            int z=(x*37+y*53)%899+65;
            assert(line[x]<=1023 && abs(line[x]-z)<=64);
            fine+=(line[x]&3)!=(z&3);
        }
    }
    assert(!p.motion.anvil_used || fine>0);
    plz_post_reset(&p);
    assert(!plz_post_pending(&p,&frame));
    av_frame_free(&f);
}
