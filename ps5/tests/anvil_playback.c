// SPDX-License-Identifier: GPL-3.0-or-later
static const char *path;
#define PLZ_ANVIL_PATH path
#define PLZ_ANVIL_M_PATH path
#include "../native/motion.hpp"
#include <assert.h>

// Compare every reconstructed YUV sample after alignment, padding, graph
// execution, residual conversion, chroma subsampling and clipping.
void check_playback(plz_compute *compute,const char *model){
    path=model;
    for(int ten=0;ten<=1;ten++){
        plz_motion cpu={.enabled=1,.quality=compute->quality};
        plz_motion gpu={.enabled=1,.quality=compute->quality,.compute=compute};
        for(int k=0;k<2;k++){
            AVFrame *f=av_frame_alloc();
            f->format=ten?AV_PIX_FMT_YUV420P10LE:AV_PIX_FMT_YUV420P;
            f->width=102;f->height=94;
            f->colorspace=ten?AVCOL_SPC_BT709:AVCOL_SPC_SMPTE170M;
            f->color_range=ten?AVCOL_RANGE_JPEG:AVCOL_RANGE_MPEG;
            assert(av_frame_get_buffer(f,32)>=0);
            for(int c=0;c<3;c++)for(int y=0;y<(f->height>>!!c);y++)
                for(int x=0;x<(f->width>>!!c);x++){
                    uint8_t *line=f->data[c]+y*f->linesize[c];
                    int v=(x+((4-4*k)>>!!c))*17+y*19+c*87;
                    if(ten)((uint16_t*)line)[x]=(v*4+3)&1023;
                    else line[x]=v&255;
                }
            assert(plz_interpolate(&cpu,f,k*41666,0)==k);
            assert(plz_interpolate(&gpu,f,k*41666,0)==k);
            av_frame_free(&f);
        }
        assert(cpu.anvil_used && gpu.anvil_used && !gpu.refine->net.model);
        for(int c=0;c<3;c++)for(int y=0;y<(94>>!!c);y++){
            const uint8_t *a=cpu.middle->data[c]+y*cpu.middle->linesize[c];
            const uint8_t *b=gpu.middle->data[c]+y*gpu.middle->linesize[c];
            for(int x=0;x<(102>>!!c);x++){
                int delta=ten?((const uint16_t*)a)[x]-((const uint16_t*)b)[x]:a[x]-b[x];
                assert(abs(delta)<=1);
            }
        }
        plz_motion_reset(&cpu);
        plz_motion_reset(&gpu);
    }
    puts("ANVIL GPU and CPU playback agree within one code value at 8 and 10 bits");
}
