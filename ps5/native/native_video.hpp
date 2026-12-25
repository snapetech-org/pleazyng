// SPDX-License-Identifier: GPL-3.0-or-later
// The decoder owns the reference surfaces. Copy to a reusable display frame
// before adding the residual. Never modify a surface used by the decoder.
#pragma once
#include "fel.hpp"
#include "pp_frame.h"
static int plz_copy_main10(AVFrame **dst,const pp_frame *src){
    if(src->format!=PP_FRAME_NV12_10 || !src->planes[0] || !src->planes[1] ||
        !src->width || src->width>4096 || !src->height || src->height>2160 ||
        ((src->width|src->height)&1) || src->strides[0]<(int)src->width*2 ||
        src->strides[1]<(int)src->width*2)return 0;
    AVFrame *b=*dst;
    if(!b || b->width!=(int)src->width || b->height!=(int)src->height){
        av_frame_free(dst);
        if(!(*dst=b=av_frame_alloc()))return 0;
        b->format=AV_PIX_FMT_YUV420P10LE;b->width=src->width;b->height=src->height;
        if(av_frame_get_buffer(b,32)<0){av_frame_free(dst);return 0;}
    }
    for(int y=0;y<b->height;y++)
        memcpy(plz_row(b,0,y),src->planes[0]+(ptrdiff_t)y*src->strides[0],b->width*2);
    for(int y=0;y<b->height/2;y++){
        const uint16_t *uv=(const uint16_t*)(src->planes[1]+(ptrdiff_t)y*src->strides[1]);
        uint16_t *u=plz_row(b,1,y),*v=plz_row(b,2,y);
        for(int x=0;x<b->width/2;x++){u[x]=uv[2*x];v[x]=uv[2*x+1];}
    }
    return 1;
}
