// SPDX-License-Identifier: GPL-3.0-or-later
#include <assert.h>
#include <string.h>
static const char *model_path;
#define PLZ_ANVIL_PATH model_path
// Both paths share the player decoder translation unit.
#include "../native/native_video.hpp"
#include "../native/postprocess.hpp"

static void test_surface(int width,int height,int trc,int dovi){
    int pitch=width+32;
    uint16_t *y=av_calloc(pitch,height*2),*uv=av_calloc(pitch,height);
    assert(y && uv);
    evo_dovi_params rpu={0};
    rpu.lohi[0][3]=1000;
    pp_frame src={.width=width,.height=height,.format=PP_FRAME_NV12_10,
        .color_trc=trc,.coded_height=height+8,.strides={pitch*2,pitch*2},
        .planes={(uint8_t*)y,(uint8_t*)uv},.dovi=dovi?&rpu:NULL,.dovi_size=dovi?sizeof(rpu):0};
    for(int i=0;i<pitch*height/2;i+=2){uv[i]=517;uv[i+1]=507;}
    for(int i=0;i<pitch*height;i++)y[i]=513;
    plz_post p={0};p.motion.quality=1;
    assert(!plz_post_frame(&p,&src,NULL));
    for(int i=0;i<pitch*height;i++)y[i]=517;
    src.pts_us=41666;
    rpu.plz_probe_token=45;
    pp_frame out=src;
    assert(plz_post_frame(&p,&out,NULL));
    assert(out.pts_us==20833 && out.format==PP_FRAME_YUV420P10 && !out.coded_height);
    assert(out.color_trc==trc && !!out.dovi==dovi);
    assert(!p.motion.anvil_used);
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
int main(int argc,char **argv){
    assert(argc==2);model_path=argv[1];
    plz_post timed={.motion={.quality=1},.midpoint_us=40000,.interval_us=41667};
    plz_measure(&timed,3840,2160);
    timed.midpoint_us=50000;timed.motion.anvil_deadline=1;plz_measure(&timed,3840,2160);
    assert(timed.metrics.frames==2 && timed.metrics.late==1 && timed.metrics.maximum==50000);
    assert(timed.metrics.aborted==1);timed.motion.anvil_deadline=0;
    assert(timed.metrics.total==90000 && timed.metrics.budget==83334);
    timed.motion.anvil_skipped=1;plz_measure(&timed,3840,2160);
    assert(timed.metrics.skipped==1 && timed.metrics.frames==2 && timed.metrics.total==90000);
    timed.motion.anvil_skipped=0;
    timed.motion.quality=2;plz_measure(&timed,3840,2160);assert(timed.metrics.frames==1);
    assert(!timed.metrics.skipped);
    plz_measure(&timed,1920,1080);assert(timed.metrics.frames==1 && timed.metrics.width==1920);
    assert(timed.metrics.graph_width==1920 && timed.metrics.graph_height==1088);
    for(int mode=3;mode<=4;mode++){
        timed.motion.quality=mode;
        plz_measure(&timed,3840,2160);
        assert(timed.metrics.frames==1 && timed.metrics.width==3840 && timed.metrics.height==2160);
        assert(timed.metrics.graph_width==240 && timed.metrics.graph_height==144);
    }
    plz_post_reset(&timed);assert(!timed.metrics.frames);
    test_surface(102,94,AVCOL_TRC_ARIB_STD_B67,0);
    test_surface(3840,2160,AVCOL_TRC_SMPTE2084,1);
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
