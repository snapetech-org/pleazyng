// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "audio.hpp"
#include "rgba10.hpp"
#ifdef PLZ_NATIVE_PANE
#include "pane_surface.hpp"
#include "evo_agc_runtime.h"
#endif
#include "private_part.hpp"
#include <atomic>
#include <array>
#include <chrono>
#include <thread>
#include <mutex>
#include <condition_variable>
#include <string>
#include <vector>
#include <algorithm>
#include <memory>
extern "C" {
#include <libavformat/avformat.h>
#include <libavcodec/avcodec.h>
#include <libswscale/swscale.h>
#include <libswresample/swresample.h>
#ifdef PLZ_NATIVE_PANE
void *pleazyng_pane_open(AVCodecParameters*);
int pleazyng_pane_send(void*,const uint8_t*,int,int64_t);
int pleazyng_pane_receive(void*,AVFrame*,int);
void pleazyng_pane_close(void*);
#endif
}
namespace plz {
// Independent previews. Fullscreen promotion returns playback to the
// regular controller, preserving its audio, subtitle and display pipeline.
class Mosaic {
    using Clock=std::chrono::steady_clock;
    struct Feed {
        std::atomic<bool> stop{false}, done{false}, present{false};
        std::atomic<long long> expiry{0};
        std::atomic<unsigned> version{0};
        std::condition_variable visited;
        unsigned viewed=0,submitted=0,direct=0;
        std::atomic<unsigned> decoded{0},nativeFrames{0};
        std::atomic<bool> recovered{false};
        int priming=0;
        long long lastVisit=0,publishedAt=0,lastUpload=0,longestGap=0,firstUpload=0;
        int64_t timestamp=0,firstSource=0,lastSource=0;
        double resume=0;
        std::atomic<int64_t> positionMs{-1};
        // Seek in stream time, publish in elapsed media time. A negative
        // offset identifies an explicitly live selection, even on a DVR.
        struct Timeline {
            int64_t origin=0,duration=0,skipUntil=AV_NOPTS_VALUE;
            Timeline(AVFormatContext* fmt,int index,double seconds){
                if(seconds<0 || !fmt->pb || !(fmt->pb->seekable&AVIO_SEEKABLE_NORMAL) ||
                   fmt->duration<=0)return;
                auto stream=fmt->streams[index];
                constexpr AVRational ms={1,1000};
                if(fmt->start_time!=AV_NOPTS_VALUE)origin=fmt->start_time/1000;
                else if(stream->start_time!=AV_NOPTS_VALUE)origin=av_rescale_q(stream->start_time,stream->time_base,ms);
                if(origin< -864000000000LL || origin>864000000000LL)return;
                duration=fmt->duration/1000;
                if(!(seconds>0 && seconds<(duration-1)/1000.0))return;
                auto at=origin+int64_t(seconds*1000);
                if(av_seek_frame(fmt,index,av_rescale_q(at,ms,stream->time_base),AVSEEK_FLAG_BACKWARD)>=0)
                    skipUntil=at;
            }
            bool preroll(int64_t ms) const {
                return skipUntil!=AV_NOPTS_VALUE && ms!=AV_NOPTS_VALUE && ms<skipUntil;
            }
            int64_t elapsed(int64_t ms) const {
                return duration && ms>=origin && ms<=origin+duration?ms-origin:-1;
            }
        };
        int pixelWidth=0,pixelHeight=0;
        std::mutex lock;
        struct Picture {
            std::vector<uint32_t> bytes;
#ifdef PLZ_NATIVE_PANE
            plztv::PaneLease mapping;
#endif
            void clear(){
                bytes.clear();
#ifdef PLZ_NATIVE_PANE
                mapping.reset();
#endif
            }
        };
        Picture pixels;
        // Decoded video reserves a cache line for alignment and another
        // for the scaler tail. Covers and game frames use exact-sized vectors.
        static constexpr size_t videoPadding=32;
        static uint32_t *surface(Picture& picture,int w,int h){
#ifdef PLZ_NATIVE_PANE
            if(picture.mapping)return static_cast<uint32_t*>(picture.mapping->data);
#endif
            auto& storage=picture.bytes;
            if(storage.empty())return nullptr;
            auto *base=storage.data();
            if(storage.size()!=size_t(w)*h+videoPadding)return base;
            const size_t padding=(64-(reinterpret_cast<uintptr_t>(base)&63))&63;
            return base+padding/sizeof(uint32_t);
        }
        // A short, bounded queue for visible UHD files. Either the
        // compositor or the decoder can advance it under lock. The latter
        // also keeps an off-screen recording moving at its own cadence.
        struct Next {
            Picture pixels;
            long long due=0;
            int64_t stamp=0,elapsed=0;
            int w=0,h=0;
            unsigned audioKey=0;
            std::vector<int16_t> audio;
        };
        static constexpr unsigned depth=4;
        std::array<Next,depth> upcoming;
        unsigned head=0,queued=0;
        Next &at(unsigned offset){return upcoming[(head+offset)%depth];}
        void pushAudio(unsigned key,const int16_t* samples,size_t count){
            // Reading ahead for upcoming pictures must not advance the
            // selected audio by that same interval. Keep the original
            // generation token so a mute or pane switch invalidates it.
            if(!key || !samples || !count || count>24000)return;
            std::lock_guard<std::mutex> guard(lock);
            if(!queued){previewAudio.put(key,samples,count);return;}
            auto& next=at(queued-1);
            if(next.audioKey!=key){next.audio.clear();next.audioKey=key;}
            if(next.audio.size()+count>24000)
                next.audio.erase(next.audio.begin(),next.audio.begin()+(next.audio.size()+count-24000));
            next.audio.insert(next.audio.end(),samples,samples+count);
        }
        // Four simultaneous UHD uploads can keep the renderer away from
        // one pane for several ticks. Give recorded UHD pictures extra
        // time without extending the hard per-picture retirement limit.
        long long visitWindow()const{
            return keepPictures && pixelWidth*pixelHeight>=3840*2160?600:160;
        }
        void publishNext(){
            auto& next=at(0);
            timestamp=next.stamp;positionMs=next.elapsed;
            pixelWidth=next.w;pixelHeight=next.h;std::swap(pixels,next.pixels);
#ifdef PLZ_NATIVE_PANE
            next.pixels.mapping.reset();
#endif
            if(!next.audio.empty()){
                previewAudio.put(next.audioKey,next.audio.data(),next.audio.size());
                next.audio.clear();
            }
            --queued;head=(head+1)%depth;publishedAt=now();present=true;++version;visited.notify_one();
        }
        // At EOF and before an immediate publication, release every queued
        // picture in order. For normal lookahead only free one queue slot.
        void drainNext(std::unique_lock<std::mutex>& guard,unsigned keep=0){
            while(queued>keep && !stop){
                auto& next=at(0);
                auto t=now();
                long long delay=next.due-t;
                if(delay<=0 && viewed!=version){
                    // The retirement budget starts when the current picture
                    // became visible. An overdue media timestamp must not
                    // let the decoder replace it before the next upload.
                    delay=std::min(lastVisit+visitWindow(),publishedAt+1500)-t;
                }
                if(delay<=0){publishNext();continue;}
                visited.wait_for(guard,std::chrono::milliseconds(delay));
            }
        }
        std::string url,agent;
        PartAccess access;
        int slot=0;
        bool keepPictures=true;
        struct Sound {
            AVCodecContext* ctx=nullptr;
            SwrContext* converter=nullptr;
            AVFrame* frame=av_frame_alloc();
            std::vector<int16_t> output;
            int level=0;
            ~Sound(){
                swr_free(&converter);avcodec_free_context(&ctx);av_frame_free(&frame);
            }
            int open(AVFormatContext* format,int video){
                const AVCodec* decoder=nullptr;
                int id=av_find_best_stream(format,AVMEDIA_TYPE_AUDIO,-1,video,&decoder,0);
                if(id<0 || !decoder || !frame)return -1;
                ctx=avcodec_alloc_context3(decoder);
                if(!ctx || avcodec_parameters_to_context(ctx,format->streams[id]->codecpar)<0)return -1;
                ctx->thread_count=1;
                return avcodec_open2(ctx,decoder,nullptr)<0?-1:id;
            }
            void push(const AVPacket* packet,int index,Feed *ahead=nullptr){
                auto key=previewAudio.token(index);
                // Keep overlap and prediction history warm for every track.
                // Only the selected generation may publish samples.
                if(avcodec_send_packet(ctx,packet)<0)return;
                while(avcodec_receive_frame(ctx,frame)==0){
                    if(!key || frame->sample_rate<8000 || frame->sample_rate>384000 || frame->ch_layout.nb_channels<1 ||
                       frame->ch_layout.nb_channels>16 || frame->nb_samples>65536)continue;
                    if(!converter){
                        AVChannelLayout stereo=AV_CHANNEL_LAYOUT_STEREO;
                        if(swr_alloc_set_opts2(&converter,&stereo,AV_SAMPLE_FMT_S16,48000,&frame->ch_layout,
                            (AVSampleFormat)frame->format,frame->sample_rate,0,nullptr)<0 || swr_init(converter)<0){
                            swr_free(&converter);return;
                        }
                        output.resize(24000);
                    }
                    uint8_t* dst=reinterpret_cast<uint8_t*>(output.data());
                    int made=swr_convert(converter,&dst,(int)output.size()/2,
                        const_cast<const uint8_t**>(frame->extended_data),frame->nb_samples);
                    if(made>0){
                        int peak=0;
                        for(int i=0;i<made*2;i+=8)peak=std::max(peak,std::abs(int(output[i])));
                        level=std::max(peak,level*8/10);
                        if(ahead)ahead->pushAudio(key,output.data(),size_t(made)*2);
                        else previewAudio.put(key,output.data(),size_t(made)*2);
                    }
                }
            }
        };
        std::thread worker;
        static long long now(){
            return std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now().time_since_epoch()).count();
        }
        static int interrupt(void* ptr) {
            Feed* f=static_cast<Feed*>(ptr);
            return f->stop.load() || now()>f->expiry.load();
        }
        void decode(){
            AVFormatContext* fmt=avformat_alloc_context();
            AVCodecContext* codec=nullptr;
            SwsContext* scaler=nullptr;
            AVFrame* frame=av_frame_alloc();
            AVPacket* packet=av_packet_alloc();
            AVDictionary* options=nullptr;
            PrivatePart input(access,url,{interrupt,this});
            const bool local=url.size() && url[0]=='/';
            bool recording=false;
            auto run=[&] {
                if(!fmt || !frame || !packet)return;
                fmt->interrupt_callback={interrupt,this};
                expiry=now()+12000;
                av_dict_set(&options,"protocol_whitelist",local?"file":"https,http,tls,tcp,crypto",0);
                av_dict_set(&options,"rw_timeout","4000000",0);
                if(!agent.empty())av_dict_set(&options,"user_agent",agent.c_str(),0);
                if(url.rfind("https://",0)==0){
                    av_dict_set(&options,"tls_verify","1",0);
                    av_dict_set(&options,"ca_file","/app0/assets/certs/cacert.pem",0);
                }
                const AVInputFormat *demux=nullptr;
                if(access.get){
                    if(!input.attach(fmt) || av_probe_input_buffer2(fmt->pb,&demux,"",nullptr,0,0)<0 || !demux)return;
                    const std::string name=demux->name;
                    if(name!="mov,mp4,m4a,3gp,3g2,mj2" && name!="matroska,webm" && name!="mpegts" &&
                       name!="mpeg" && name!="avi" && name!="flac" && name!="mp3" && name!="ogg" &&
                       name!="wav" && name!="aac")return;
                    av_dict_set(&options,"protocol_whitelist","none",0);
                }
                if(avformat_open_input(&fmt,access.get?"":url.c_str(),demux,&options)<0 || avformat_find_stream_info(fmt,nullptr)<0)return;
                const AVCodec* decoder=nullptr;
                int index=av_find_best_stream(fmt,AVMEDIA_TYPE_VIDEO,-1,-1,&decoder,0);
                if(index<0 || !decoder || (fmt->streams[index]->disposition&AV_DISPOSITION_ATTACHED_PIC)){
                    // Audio-only streams must advance at presentation speed even
                    // when a different source is audible. Never decode cover art as video.
                    Sound music;
                    const int track=music.open(fmt,-1);
                    if(track<0)return;
                    AVStream *s=fmt->streams[track];
                    Timeline time(fmt,track,resume);
                    long long start=0,last=-1000;
                    int64_t fallback=0;
                    constexpr int W=960,H=540; // synthetic audio waveform only
                    std::vector<uint32_t> cover(W*H,0xff17110eu);
                    while(!stop.load()){
                        expiry=now()+8000;
                        if(av_read_frame(fmt,packet)<0)break;
                        if(packet->stream_index==track){
                            auto pts=packet->pts==AV_NOPTS_VALUE?fallback:packet->pts;
                            auto ms=av_rescale_q(pts,s->time_base,AVRational{1,1000});
                            fallback=pts+std::max<int64_t>(1,packet->duration);
                            if(time.preroll(ms) && packet->pts!=AV_NOPTS_VALUE){av_packet_unref(packet);continue;}
                            time.skipUntil=AV_NOPTS_VALUE;
                            if(!start || start+ms-now()>1200 || now()-start-ms>1500)start=now()-ms;
                            while(!stop.load() && now()<start+ms)std::this_thread::sleep_for(std::chrono::milliseconds(4));
                            if(stop.load())break;
                            music.push(packet,slot);positionMs=time.elapsed(ms);
                            if(now()-last>=75){
                                for(int y=0;y<H;y++){
                                    auto row=cover.data()+y*W;
                                    std::move(row+4,row+W,row);
                                    const int amplitude=previewAudio.token(slot)?music.level/160:0;
                                    auto ink=std::abs(y-H/2)<=std::min(H/2-5,amplitude+1)?0xfff2d782u:0xff17110eu;
                                    std::fill_n(row+W-4,4,ink);
                                }
                                std::lock_guard<std::mutex> guard(lock);
                                pixels.clear();pixels.bytes=cover;pixelWidth=W;pixelHeight=H;present=true;last=now();++version;
                            }
                        }
                        av_packet_unref(packet);
                    }
                    return;
                }
                auto stream=fmt->streams[index];
                codec=avcodec_alloc_context3(decoder);
                if(!codec || avcodec_parameters_to_context(codec,stream->codecpar)<0)return;
                // Pipeline UHD pictures on three HEVC or two AVC workers per
                // software pane. Leave audio, small feeds and nonseekable
                // live streams at their original latency.
                codec->max_pixels=4096*2304;
                Sound sound;
                const int audio=sound.open(fmt,index);
                Timeline time(fmt,index,resume);
                recording=time.duration!=0;
                if(time.duration && codec->width>=3000 && codec->height>=1600 &&
                   (decoder->capabilities&AV_CODEC_CAP_FRAME_THREADS)){
                    codec->thread_count=codec->codec_id==AV_CODEC_ID_HEVC ? 3 : 2;
                    codec->thread_type=FF_THREAD_FRAME;
                }else codec->thread_count=1;
                // Only seekable files can recover at the preceding keyframe
                // after a failed native start. Leave live and DVR input alone.
#ifdef PLZ_NATIVE_PANE
                struct Lease {
                    void *decoder=nullptr;
                    void release(){if(decoder)pleazyng_pane_close(decoder);decoder=nullptr;}
                    ~Lease(){release();}
                } lease;
                if(time.duration && !stop.load())lease.decoder=pleazyng_pane_open(stream->codecpar);
                int64_t nextMedia=time.skipUntil==AV_NOPTS_VALUE?time.origin:time.skipUntil;
                int64_t lastAudio=AV_NOPTS_VALUE;
                int stalled=0;
                const int direct10=(av_get_cpu_flags()&AV_CPU_FLAG_AVX2)!=0;
                if(!lease.decoder)
#endif
                if(avcodec_open2(codec,decoder,nullptr)<0)return;
                long long clockStart=0;
                auto rate=av_guess_frame_rate(fmt,stream,nullptr);
                AVRational cadence=rate.num>0 && rate.den>0?av_inv_q(rate):AVRational{1,30};
                int64_t fallback=0;
                int lastMatrix=-1,lastRange=-1,lastFormat=-1,lastWidth=0,lastHeight=0;
                Picture buf;
#ifdef PLZ_NATIVE_PANE
                plztv::PanePool mappings;
#endif
                long long lastPublication=0,lastOnTime=0;
                while(!stop.load()){
                    expiry=now()+8000;
                    int status=av_read_frame(fmt,packet);
                    // Drain reordered frames at clean EOF. Stopping or losing
                    // a live connection must still interrupt immediately.
                    bool drain=status==AVERROR_EOF;
                    if(status<0 && !drain)break;
                    if(!drain && packet->stream_index==audio){
                        auto stamp=packet->pts==AV_NOPTS_VALUE?packet->dts:packet->pts;
                        auto at=stamp==AV_NOPTS_VALUE?stamp:av_rescale_q(stamp,fmt->streams[audio]->time_base,AVRational{1,1000});
                        bool deliver=!time.preroll(at);
#ifdef PLZ_NATIVE_PANE
                        if(at!=AV_NOPTS_VALUE){
                            if(recovered && at<=lastAudio)deliver=false;
                            if(deliver)lastAudio=at;
                        }
#endif
                        if(deliver)sound.push(packet,slot,time.duration && keepPictures?this:nullptr);
                    }
                    if(!drain && packet->stream_index!=index){av_packet_unref(packet);continue;}
                    int ret=0;
#ifdef PLZ_NATIVE_PANE
                    if(lease.decoder){
                        int64_t pts=drain || packet->pts==AV_NOPTS_VALUE?AV_NOPTS_VALUE:
                            av_rescale_q(packet->pts,stream->time_base,AVRational{1,1000000});
                        if(!drain && (pts==AV_NOPTS_VALUE || !packet->size || ++stalled>64))ret=-1;
                        else ret=pleazyng_pane_send(lease.decoder,drain?nullptr:packet->data,drain?0:packet->size,pts);
                    }else
#endif
                        ret=avcodec_send_packet(codec,drain?nullptr:packet);
                    av_packet_unref(packet);
                    while(!stop.load() && ret==0){
                        bool semi10=false;
#ifdef PLZ_NATIVE_PANE
                        if(lease.decoder){
                            int r=pleazyng_pane_receive(lease.decoder,frame,direct10);
                            semi10=r==2;
                            if(r!=1 && !semi10){if(r<0 || (drain && !nativeFrames))ret=-1;break;}
                            stalled=0;
                            frame->best_effort_timestamp=av_rescale_q(frame->pts,AVRational{1,1000000},stream->time_base);
                            frame->colorspace=stream->codecpar->color_space;
                            frame->color_range=stream->codecpar->color_range;
                        }else
#endif
                        if(avcodec_receive_frame(codec,frame)!=0)break;
                        if(frame->width<1 || frame->height<1 || frame->width>4096 || frame->height>2160)return;
                        auto stamp=frame->best_effort_timestamp;
                        int64_t ms=stamp==AV_NOPTS_VALUE?fallback:av_rescale_q(stamp,stream->time_base,AVRational{1,1000});
                        if(ms< -864000000000LL || ms>864000000000LL)ms=fallback;
                        auto interval=std::clamp<int64_t>(av_rescale_q(1,cadence,AVRational{1,1000}),8,1000);
                        fallback=ms+interval;
                        // Decode keyframe dependencies, but never display preroll.
                        if(stamp!=AV_NOPTS_VALUE && time.preroll(ms+interval-1)){av_frame_unref(frame);continue;}
                        time.skipUntil=AV_NOPTS_VALUE;
#ifdef PLZ_NATIVE_PANE
                        if(lease.decoder){++nativeFrames;nextMedia=ms+interval;}
#endif
                        ++decoded;
                        const auto ready=now();
                        auto delta=clockStart+ms-ready;
                        bool discontinuity=!clockStart || delta>1200 || delta< -1500;
                        // A file that was keeping pace can recover from a short
                        // renderer stall. Keep the original presentation clock
                        // while preserving the next frame. Persistently slow
                        // decoders return to normal catch-up after three seconds.
                        if(discontinuity || delta>=-interval)lastOnTime=ready;
                        const int tolerance=!time.duration?90:ready-lastOnTime<3000?750:200;
                        // If a CPU-bound decoder never catches up, do not
                        // discard an entire GOP without refreshing the pane.
                        // Seekable recordings can buffer when CPU capacity falls
                        // behind. Live panes always prioritize the broadcast clock.
                        const bool preserve=time.duration && keepPictures;
                        bool late=!preserve && !discontinuity && delta < -tolerance;
                        if(stop.load() || (late && now()-lastPublication<2*interval)){av_frame_unref(frame);continue;}
                        // Convert pixel format only. The renderer maps this texture
                        // straight to its final rectangle, including floating panes.
                        int w=frame->width,h=frame->height;
                        int matrix=frame->colorspace==AVCOL_SPC_BT709?SWS_CS_ITU709:
                            frame->colorspace==AVCOL_SPC_BT2020_NCL?SWS_CS_BT2020:
                            frame->colorspace==AVCOL_SPC_UNSPECIFIED && h>=720?SWS_CS_ITU709:SWS_CS_DEFAULT;
                        int range=frame->color_range==AVCOL_RANGE_JPEG;
#ifdef PLZ_NATIVE_PANE
                        buf.mapping.reset();
                        // Only tightly packed UHD surfaces with a valid GPU
                        // pitch can bypass the renderer's staging copy.
                        buf.mapping=mappings.acquire(w,h);
                        if(!buf.mapping)
#endif
                            buf.bytes.resize(size_t(w)*h+videoPadding);
                        auto *rgba=surface(buf,w,h);
                        bool converted=semi10?rgba10::renderNative(*frame,rgba,matrix,range):
                                               rgba10::render(*frame,rgba,matrix,range);
                        if(semi10 && !converted){av_frame_unref(frame);ret=-1;break;}
                        if(!converted && (w!=lastWidth || h!=lastHeight || lastFormat!=frame->format || matrix!=lastMatrix || range!=lastRange)){
                            scaler=sws_getCachedContext(scaler,w,h,(AVPixelFormat)frame->format,
                                    w,h,AV_PIX_FMT_RGBA,SWS_BICUBIC,nullptr,nullptr,nullptr);
                            if(!scaler)return;
                            const int *coeff=sws_getCoefficients(matrix);
                            sws_setColorspaceDetails(scaler,coeff,range,coeff,1,0,1<<16,1<<16);
                            lastMatrix=matrix;lastRange=range;lastWidth=w;lastHeight=h;lastFormat=frame->format;
                        }
                        uint8_t* dest[]={reinterpret_cast<uint8_t*>(rgba),nullptr,nullptr,nullptr};
                        int pitch[]={w*4,0,0,0};
                        if(converted || sws_scale(scaler,frame->data,frame->linesize,0,h,dest,pitch)==h){
#ifdef PLZ_NATIVE_PANE
                            if(buf.mapping)evo_agc_runtime_cache_flush(rgba,size_t(w)*h*4);
#endif
                            // Convert the next picture while the previous one is visible.
                            // Stagger independent uploads over one source interval.
                            const auto offset=time.duration?slot*std::min<int64_t>(10,interval/4):0;
                            if(discontinuity)clockStart=now()-ms+offset;
                            const long long due=clockStart+ms;
                            std::unique_lock<std::mutex> guard(lock);
                            // A due picture can still use the queue. Waiting for each
                            // upload on the decoder thread costs another compositor
                            // tick per picture when the pane is catching up.
                            const bool buffered=preserve && !discontinuity && w*h>=3840*2160 &&
                                                interval<=50 && now()-lastVisit<visitWindow();
                            drainNext(guard,buffered?depth-1:0);
                            if(stop.load())break;
                            if(buffered){
                                auto& next=at(queued++);
                                next.due=due;next.stamp=ms;next.elapsed=time.elapsed(ms);
                                next.w=w;next.h=h;std::swap(next.pixels,buf);
                                guard.unlock();
                                av_frame_unref(frame);
                                continue;
                            }
                            while(!stop && now()<due)
                                visited.wait_for(guard,std::chrono::milliseconds(std::max(1LL,due-now())));
                            if(stop.load())break;
                            // Let the compositor finish its current pass before replacing
                            // a picture it has not uploaded yet. Never wait for a hidden
                            // pane, a stalled display, or a discontinuous timeline.
                            const long long retireBy=preserve?now()+1500:due+tolerance;
                            while(time.duration && (preserve || !discontinuity) && !stop && viewed!=version){
                                // A visit can fail when all four textures are in
                                // flight. Retry while the compositor keeps visiting,
                                // even if the first retirement takes several ticks.
                                auto grace=std::min(lastVisit+visitWindow(),retireBy)-now();
                                if(grace<=0)break;
                                visited.wait_for(guard,std::chrono::milliseconds(grace),
                                                 [&]{return stop || viewed==version;});
                            }
                            if(stop.load())break;
                            timestamp=ms;std::swap(pixels,buf);pixelWidth=w;pixelHeight=h;positionMs=time.elapsed(ms);present=true;++version;
                            lastPublication=publishedAt=now();
                            // Prepare the four in-flight display surfaces before starting
                            // a UHD file clock. Never hold live feeds for an offscreen pane.
                            if(time.duration && decoded==1 && w*h>=3840*2160){
                                priming=5;
                                bool preallocate=true;
#ifdef PLZ_NATIVE_PANE
                                preallocate=!pixels.mapping;
#endif
                                guard.unlock();
                                if(preallocate)buf.bytes.resize(size_t(w)*h+videoPadding);
                                // First-touch the spare buffer before starting playback.
                                if(preallocate && preserve && interval<=50){
                                    for(auto& surface:upcoming){
                                        if(stop)break;
                                        surface.pixels.bytes.resize(size_t(w)*h+videoPadding);
                                    }
                                }
                                guard.lock();
                                if(stop)break;
                                visited.wait_for(guard,std::chrono::seconds(4),[&]{return stop || !priming;});
                                priming=0;
                                clockStart=now()-ms+offset;
                            }
                        }
                        av_frame_unref(frame);
                    }
#ifdef PLZ_NATIVE_PANE
                    if(lease.decoder && ret!=0 && !stop){
                        av_frame_unref(frame);
                        lease.release();
                        recovered=true;
                        auto target=av_rescale_q(nextMedia,AVRational{1,1000},stream->time_base);
                        expiry=now()+8000;
                        if(av_seek_frame(fmt,index,target,AVSEEK_FLAG_BACKWARD)<0)return;
                        time.skipUntil=nextMedia;clockStart=0;
                        if(avcodec_open2(codec,decoder,nullptr)<0)return;
                        if(sound.ctx)avcodec_flush_buffers(sound.ctx);
                        if(sound.converter){swr_free(&sound.converter);}
                        continue;
                    }
#endif
                    if(drain)break;
                }
            };
            run();
            {
                // Deallocating four UHD surfaces per pane can hold the
                // allocator for several frame intervals. Let the renderer
                // take the last picture before retiring the queue outside
                // its lock. Hidden or stopped panes cannot block teardown.
                std::array<Next,depth> retired;
                std::unique_lock<std::mutex> guard(lock);
                drainNext(guard);
                const auto remaining=lastVisit+(recording?visitWindow():160)-now();
                if(keepPictures && viewed!=version && remaining>0)
                    visited.wait_for(guard,std::chrono::milliseconds(remaining),
                                     [&]{return stop || viewed==version;});
                retired.swap(upcoming);head=queued=0;
                guard.unlock();
            }
            av_dict_free(&options);av_frame_free(&frame);av_packet_free(&packet);
            sws_freeContext(scaler);avcodec_free_context(&codec);avformat_close_input(&fmt);
            url.clear();agent.clear();access={};done=true;
        }
        ~Feed(){stop=true;if(worker.joinable())worker.join();}
    };
    std::array<Feed,4> feeds;
    int count=0;
    std::vector<uint32_t> composite;
    struct PaintState {
        unsigned version=0;
        int x=0,y=0;
        bool selected=false,audio=false,valid=false;
    };
    std::array<PaintState,4> painted{};
    struct Scale {
        SwsContext *ctx=nullptr;
        ~Scale(){sws_freeContext(ctx);}
    };
    std::array<Scale,4> scales{};
    int canvasWidth=0,canvasHeight=0,canvasCount=0;
public:
    // Layout coordinates in the TV interface, independent of image resolution.
    static constexpr int width=1920,height=1080,W=width/2,H=height/2;
    int focus=0,audible=0,mixed=-1;
    std::array<int,4> gain{100,100,100,100},order{0,1,2,3};
    bool fullscreen=false,keepPictures=true;
    bool floating=false,locked=false,muted=false;
    int corner=0;
    bool reading=false,editing=false;
    // A normalized origin and width keep a 16:9 stack in bounds at all
    // scales. A zero width uses the corner preset for the current pane count.
    struct Placement {float left=0,top=0,width=0;} placement;
    struct Stack {int x,y,w,h;};
    Stack stack()const{
        const int n=std::max(1,count-1);
        int limit=std::min(width/2,((height-48-12*(n-1))/n)*16/9);
        int w=placement.width>0?std::clamp(int(placement.width*width+.5f),width/5,limit):n==1?640:512;
        int h=w*9/16,total=n*h+(n-1)*12;
        if(placement.width<=0)return {corner&1?24:width-w-24,corner&2?24:height-total-24,w,h};
        return {std::clamp(int(placement.left*width+.5f),0,width-w),
                std::clamp(int(placement.top*height+.5f),0,height-total),w,h};
    }
    void adjust(int dx,int dy,int scale){
        auto box=stack();
        placement={float(box.x+dx*48)/width,float(box.y+dy*28)/height,float(box.w+scale*32)/width};
        box=stack();placement={float(box.x)/width,float(box.y)/height,float(box.w)/width};
    }
    void swapNext(){
        if(!active || count<2 || floating || fullscreen)return;
        int pos=int(std::find(order.begin(),order.begin()+count,focus)-order.begin());
        if(pos<count)std::swap(order[pos],order[(pos+1)%count]);
    }
    void sound(){
        if(!locked)audible=focus;
        if(!locked || mixed==audible)mixed=-1;
        if(active)previewAudio.select(muted?-1:audible,mixed,gain[audible],mixed<0?100:gain[mixed]);
    }
    void lockAudio(){locked=!locked;audible=focus;mixed=-1;muted=false;sound();}
    void mix(){
        if(!active || count<2)return;
        if(mixed>=0 && (focus==mixed || focus==audible))mixed=-1;
        else mixed=focus!=audible?focus:(focus+1)%count;
        locked=true;muted=false;sound();
    }
    void adjustGain(int change){
        if(!active)return;
        gain[focus]=std::clamp(gain[focus]+change,0,100);
        previewAudio.gains(gain[audible],mixed<0?100:gain[mixed]);
    }
    void mute(){muted=!muted;sound();}
    void cycle(){floating=!floating;editing=false;}
    void shift(){corner=(corner+1)%4;placement={};}
    void restore(int cursor,int audio,bool pin,bool silent,int second=-1,
                 std::array<int,4> gains={100,100,100,100},std::array<int,4> positions={0,1,2,3}){
        if(!active)return;
        focus=std::clamp(cursor,0,count-1);
        audible=std::clamp(audio,0,count-1);
        mixed=second>=0 && second<count ? second:-1;
        for(int i=0;i<count;i++)gain[i]=std::clamp(gains[i],0,100);
        bool valid=true;
        for(int i=0;i<count;i++)if(std::count(positions.begin(),positions.begin()+count,i)!=1)valid=false;
        if(valid)order=positions;
        locked=pin;muted=silent;sound();
    }
    bool active=false;
    ~Mosaic(){close();}
    bool open(const std::vector<std::string>& sources,const std::vector<std::string>& agents={},bool game=false,
              const std::vector<PartAccess>& access={},bool book=false,const std::vector<double>& starts={}) {
        if(!starts.empty() && sources.size()!=starts.size())return false;
        if(!access.empty() && sources.size()!=access.size())return false;
        if(!agents.empty() && sources.size()!=agents.size())return false;
        if(active || (book && game) || sources.empty() ||
           sources.size()+game+book<2 || sources.size()+game+book>4)return false;
        for(auto& f:feeds) if(f.worker.joinable() && !f.done.load())return false;
        for(auto& f:feeds) if(f.worker.joinable())f.worker.join();
        for(auto& f:feeds){
            f.keepPictures=keepPictures;
            f.viewed=f.version.load();f.lastVisit=0;f.priming=0;f.lastUpload=f.longestGap=f.firstUpload=0;
            f.timestamp=f.firstSource=f.lastSource=0;
            f.direct=f.submitted=0;f.decoded=0;f.nativeFrames=0;f.recovered=false;f.pixelWidth=f.pixelHeight=0;
        }
        reading=book;editing=false;count=(int)sources.size()+game;focus=game?count-1:0;active=true;
        gain.fill(100);order={0,1,2,3};mixed=-1;
        fullscreen=locked=muted=false;sound();
        if(game){feeds[count-1].positionMs=-1;feeds[count-1].pixels.clear();feeds[count-1].present=false;}
        for(int i=0;i<(int)sources.size();++i){
            auto& f=feeds[i];
            f.access=access.empty()?PartAccess{}:access[i];
            f.resume=starts.empty()?0:starts[i];f.positionMs=-1;
            f.pixels.clear();f.url=sources[i];f.agent=agents.empty()?"":agents[i];f.slot=i;f.stop=false;f.present=false;f.done=false;
            f.worker=std::thread(&Feed::decode,&f);
        }
        return true;
    }
    void gameFrame(const uint32_t* src,int w,int h){
        if(!active || !src || w<=0 || h<=0 || w>4096 || h>2160)return;
        auto& f=feeds[count-1];
        std::lock_guard<std::mutex> guard(f.lock);
        f.pixels.clear();f.pixels.bytes.assign(src,src+size_t(w)*h);
        f.pixelWidth=w;f.pixelHeight=h;++f.version;
        f.present=true;
    }
    void close(){
        if(active)previewAudio.select(-1);
        for(auto& f:feeds){
            std::lock_guard<std::mutex> guard(f.lock);
            f.stop=true;f.visited.notify_one();
            f.pixels=Feed::Picture{};
        }
        reading=editing=active=false;std::vector<uint32_t>().swap(composite);
        for(auto& scale:scales){sws_freeContext(scale.ctx);scale.ctx=nullptr;}
        canvasCount=0;painted={};
    }
    struct Stats {int width,height;unsigned decoded,submitted,nativeFrames;bool recovered;long long longestGap,span,sourceSpan;unsigned direct;};
    Stats stats(int i){
        if(i<0 || i>=count)return {};
        auto& f=feeds[i];std::lock_guard<std::mutex> guard(f.lock);
        return {f.pixelWidth,f.pixelHeight,f.decoded.load(),f.submitted,f.nativeFrames.load(),f.recovered.load(),
                f.longestGap,f.lastUpload-f.firstUpload,f.lastSource-f.firstSource,f.direct};
    }
    void move(int delta){
        if(!active || !count)return;
        const int pos=int(std::find(order.begin(),order.begin()+count,focus)-order.begin());
        focus=order[((pos+delta)%count+count)%count];
        if(!locked)sound();
    }
    double position(int i)const{
        int64_t ms=active && ready(i)?feeds[i].positionMs.load():-1;
        return ms<0?-1:ms/1000.0;
    }
    bool ready(int i)const{return i>=0 && i<count && feeds[i].present.load();}
    // The alternate UI has a single image widget. If the AGC kit is
    // unavailable, compose directly at the current display size.
    const uint32_t* compose(int w,int h){
        if(!active || w<320 || h<180 || w>4096 || h>2160)return nullptr;
        // Only non-overlapping, aligned grid tiles survive the next draw.
        // Floating panes must repaint when the background changes.
        bool grid=!fullscreen && !floating && count>1 && !(w%64);
        if(!grid || canvasWidth!=w || canvasHeight!=h || canvasCount!=count){
            composite.assign(size_t(w)*h+16,0xff0b0807u);
            canvasWidth=w;canvasHeight=h;canvasCount=grid?count:0;painted={};
        }
        visitChecked([&](int i,const uint32_t* src,int sw,int sh,int x,int y,int bw,int bh,
                         bool selected,bool audio,unsigned version,bool){
            auto& previous=painted[i];
            if(grid && previous.valid && previous.version==version && previous.x==x && previous.y==y &&
               previous.selected==selected && previous.audio==audio)return true;
            bool success=true;
            int left=x*w/width,top=y*h/height;
            int dw=(x+bw)*w/width-left,dh=(y+bh)*h/height-top;
            uint32_t* dst=composite.data()+top*w+left;
            for(int row=0;row<dh;row++)std::fill_n(dst+row*w,dw,0xff000000u);
            if(src && sw>0 && sh>0){
                int fw=std::max(1,std::min(dw,dh*sw/sh));
                int fh=std::max(1,std::min(dh,dw*sh/sw));
                uint32_t* base=dst+((dh-fh)/2)*w+(dw-fw)/2;
                if(fw==sw && fh==sh){
                    for(int row=0;row<fh;row++)std::copy_n(src+row*sw,sw,base+row*w);
                }else{
                    auto& ctx=scales[i].ctx;
                    ctx=sws_getCachedContext(ctx,sw,sh,AV_PIX_FMT_RGBA,fw,fh,AV_PIX_FMT_RGBA,
                                             SWS_BICUBIC,nullptr,nullptr,nullptr);
                    const uint8_t* from[]={reinterpret_cast<const uint8_t*>(src),nullptr,nullptr,nullptr};
                    uint8_t* to[]={reinterpret_cast<uint8_t*>(base),nullptr,nullptr,nullptr};
                    int stride[]={sw*4,0,0,0},pitch[]={w*4,0,0,0};
                    success=ctx && sws_scale(ctx,from,stride,0,sh,to,pitch)==fh;
                }
            }
            uint32_t border=selected?0xfffaf7f5u:0xff262321u;
            for(int row=0;row<dh;row++){
                auto line=dst+row*w;
                if(row<2 || row>=dh-2)std::fill_n(line,dw,border);
                else{
                    line[0]=line[1]=line[dw-1]=line[dw-2]=border;
                    if(audio && row>=dh-7 && row<dh-3)std::fill_n(line+4,dw/5,0xff8cebd2u);
                }
            }
            previous={version,x,y,selected,audio,grid && success};
            return success;
        });
        return composite.data();
    }
    // The visitor must upload synchronously. Feed storage remains valid until
    // it returns. No intermediate framebuffer or resampling is required.
    template<class Visitor> bool visit(Visitor paint){
        return visitChecked([&](auto... args){paint(args...);return true;});
    }
    // The GPU visitor may reuse the last image if all four surfaces
    // are still in flight. A retry must not acknowledge the new picture.
    template<class Visitor> bool visitChecked(Visitor paint){
        if(!active)return false;
        auto show=[&](int i,int x,int y,int w,int h){
            auto& f=feeds[i];std::lock_guard<std::mutex> guard(f.lock);
            if(f.queued && f.at(0).due<=Feed::now() && f.viewed==f.version)f.publishNext();
#ifdef PLZ_NATIVE_PANE
            plztv::PaneVisit visit(f.pixels.mapping);
#endif
            bool uploaded=paint(i,Feed::surface(f.pixels,f.pixelWidth,f.pixelHeight),f.pixelWidth,f.pixelHeight,
                  x,y,w,h,i==focus,!muted && (i==audible || i==mixed) && gain[i]>0,f.version.load(),f.done.load());
            f.lastVisit=Feed::now();
            if(f.priming && !--f.priming)f.visited.notify_one();
            if(uploaded && f.viewed!=f.version){
                // Exclude initial texture allocation. Timing starts at picture 2.
                if(f.submitted==1){f.firstSource=f.timestamp;f.firstUpload=f.lastUpload=f.lastVisit;}
                if(f.submitted)f.lastSource=f.timestamp;
                if(f.submitted>1){
                    f.longestGap=std::max(f.longestGap,f.lastVisit-f.lastUpload);
                    f.lastUpload=f.lastVisit;
                }
#ifdef PLZ_NATIVE_PANE
                if(visit.direct())++f.direct;
#endif
                ++f.submitted;
                f.viewed=f.version.load();
                f.visited.notify_one();
            }
        };
        if(fullscreen){
            show(focus,0,0,width,height);
        }else if(count==1 || floating){
            show(focus,0,0,width,height);
            auto box=stack();
            for(int i=0;i<count;i++)if(order[i]!=focus){
                show(order[i],box.x,box.y,box.w,box.h);
                box.y+=box.h+12;
            }
        }else{
            for(int i=0;i<count;i++){
                int x=count==3 && i==2?W/2:(i%2)*W;
                int y=count==2?H/2:(i/2)*H;
                show(order[i],x,y,W,H);
            }
        }
        return true;
    }
};
}
