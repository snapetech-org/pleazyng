// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <cstdint>
#include <cstring>
#include <vector>
#include "rgba10.hpp"
extern "C" {
#include <libavcodec/avcodec.h>
#include <libswscale/swscale.h>
}

namespace plz {
class ConsoleVideo {
    AVCodecContext *ctx=nullptr;
    AVPacket *packet=nullptr;
    AVFrame *decoded=nullptr,*latest=nullptr;
    SwsContext *scale=nullptr;
    bool open(bool hevc,const uint8_t* config,size_t bytes){
        if(bytes>65536 || (bytes && !config))return false;
        auto codec=avcodec_find_decoder(hevc?AV_CODEC_ID_HEVC:AV_CODEC_ID_H264);
        if(!codec || !(ctx=avcodec_alloc_context3(codec)))return false;
        ctx->thread_count=3;
        ctx->thread_type=FF_THREAD_SLICE;
        ctx->flags|=AV_CODEC_FLAG_LOW_DELAY;
        ctx->max_pixels=4096*2304; // allow coded HEVC block padding
        if(bytes){
            ctx->extradata=static_cast<uint8_t*>(av_mallocz(bytes+AV_INPUT_BUFFER_PADDING_SIZE));
            if(!ctx->extradata)return false;
            std::memcpy(ctx->extradata,config,bytes);
            ctx->extradata_size=int(bytes);
        }
        packet=av_packet_alloc();decoded=av_frame_alloc();latest=av_frame_alloc();
        return packet && decoded && latest && avcodec_open2(ctx,codec,nullptr)>=0;
    }
public:
    ConsoleVideo()=default;
    ConsoleVideo(const ConsoleVideo&)=delete;
    ConsoleVideo& operator=(const ConsoleVideo&)=delete;
    ~ConsoleVideo(){close();}
    void close(){
        av_frame_free(&latest);av_frame_free(&decoded);av_packet_free(&packet);
        avcodec_free_context(&ctx);sws_freeContext(scale);scale=nullptr;
    }
    bool configure(bool hevc,const uint8_t* config=nullptr,size_t bytes=0){
        close();
        if(open(hevc,config,bytes))return true;
        close();return false;
    }
    // A batch carries one to six consecutive, little-endian length-prefixed
    // Annex B access units. Decode every reference and convert only the newest
    // picture. On error the owning session closes before sending another ACK.
    bool receive(const char *raw,size_t size,uint64_t count,std::vector<uint32_t>& pixels,int& w,int& h,bool* buffered=nullptr){
        if(buffered)*buffered=false;
        if(!raw || count<1 || count>6 || size>(8u<<20)+4)return false;
        if(!ctx && !configure(false))return false;
        av_frame_unref(latest);
        for(uint64_t i=0;i<count;i++){
            if(size<4)return false;
            uint32_t n;std::memcpy(&n,raw,4);raw+=4;size-=4;
            if(n<4 || n>size || (std::memcmp(raw,"\0\0\1",3) && std::memcmp(raw,"\0\0\0\1",4)))return false;
            if(av_new_packet(packet,int(n))<0)return false;
            std::memcpy(packet->data,raw,n);raw+=n;size-=n;
            int rc=avcodec_send_packet(ctx,packet);av_packet_unref(packet);
            if(rc<0)return false;
            while((rc=avcodec_receive_frame(ctx,decoded))==0){
                if(decoded->width<1 || decoded->height<1 || decoded->width>4096 || decoded->height>2160 ||
                   decoded->decode_error_flags || (decoded->flags&AV_FRAME_FLAG_CORRUPT))return false;
                av_frame_unref(latest);av_frame_move_ref(latest,decoded);
            }
            if(rc!=AVERROR(EAGAIN))return false;
        }
        if(size)return false;
        if(!latest->data[0]){
            // A direct decoder can retain its first picture for reordering.
            // A gateway poll must still produce a picture before its ACK.
            if(buffered)*buffered=true;
            return buffered!=nullptr;
        }
        return convert(latest,pixels,w,h);
    }
    // Borrowed hardware frames remain valid only until the next decode.
    bool convert(const AVFrame* frame,std::vector<uint32_t>& pixels,int& w,int& h){
        w=frame->width;h=frame->height;
        if(w<1 || w>4096 || h<1 || h>2160)return false;
        int matrix=frame->colorspace==AVCOL_SPC_BT709?SWS_CS_ITU709:
                   frame->colorspace==AVCOL_SPC_BT2020_NCL?SWS_CS_BT2020:
                   frame->colorspace==AVCOL_SPC_UNSPECIFIED && h>=720?SWS_CS_ITU709:SWS_CS_DEFAULT;
        pixels.resize(size_t(w)*h+16);
        if(rgba10::render(*frame,pixels.data(),matrix,frame->color_range==AVCOL_RANGE_JPEG)){
            pixels.resize(size_t(w)*h);return true;
        }
        scale=sws_getCachedContext(scale,w,h,AVPixelFormat(frame->format),w,h,AV_PIX_FMT_RGBA,
                                   SWS_BICUBIC,nullptr,nullptr,nullptr);
        if(!scale)return false;
        const int *coeff=sws_getCoefficients(matrix);
        sws_setColorspaceDetails(scale,coeff,frame->color_range==AVCOL_RANGE_JPEG,coeff,1,0,1<<16,1<<16);
        uint8_t *planes[]={reinterpret_cast<uint8_t*>(pixels.data()),nullptr,nullptr,nullptr};
        int strides[]={w*4,0,0,0};
        if(sws_scale(scale,frame->data,frame->linesize,0,h,planes,strides)!=h)return false;
        pixels.resize(size_t(w)*h);return true;
    }
};
}
