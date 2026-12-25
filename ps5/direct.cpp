// SPDX-License-Identifier: GPL-3.0-or-later
// In-process GameStream and Steam Remote Play. See ps5/NOTICE for sources.
// One protocol session at a time. Neither network nor video decoding waits
// on the controller/render thread. Only the latest complete frame is shown.
#include "direct.hpp"
#include "console_video.hpp"
#ifdef PLZ_PC_NATIVE
#include "evo_vdec_native.h"
extern "C" evo_vdec_native *pleazyng_game_open(const evo_vdec_open_params *);
#endif
#include "audio.hpp"
#include "client.h"
#include "gs_http.h"
#include "gs_errors.h"
#include "hid_ps5.hpp"
#include <opus.h>
#include <openssl/rand.h>
extern "C" {
#include "ihslib.h"
}
#include <array>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <memory>
#include <sys/stat.h>
#include <unistd.h>

// Moonlight's Wake-on-LAN helper names its close hook explicitly on
// FreeBSD. It opens a BSD socket here, just like the rest of EVO.
extern "C" int ps5_socket_close(int fd){return ::close(fd);}

void plzSteamInput(plz::PcStream::Pad);
extern "C" int mbedtls_hardware_poll(void*,unsigned char *output,size_t size,size_t *written){
    *written=0;
    if(size>INT32_MAX || RAND_bytes(output,int(size))!=1)return -1;
    *written=size;return 0;
}

namespace plz {
namespace {
using namespace std::chrono_literals;
using Clock=std::chrono::steady_clock;
std::atomic<PcStream::Session*> owner{nullptr};
bool readPrivate(const std::string& path,void *dest,size_t size){
    auto *file=std::fopen(path.c_str(),"rb");
    if(!file)return false;
    bool ok=std::fread(dest,1,size,file)==size && std::fgetc(file)==EOF && !std::ferror(file);
    std::fclose(file);return ok;
}
bool writePrivate(const std::string& path,const void *data,size_t size){
    auto tmp=path+".new";
    ::unlink(tmp.c_str());
    int fd=::open(tmp.c_str(),O_WRONLY|O_CREAT|O_EXCL,0600);
    if(fd<0)return false;
    bool ok=::write(fd,data,size)==ssize_t(size);
    ok=::close(fd)==0 && ok && !std::rename(tmp.c_str(),path.c_str());
    if(!ok)::unlink(tmp.c_str());
    return ok;
}
struct Identity {
    client_identity_t value{};
    ~Identity(){identity_free(&value);}
};
}

struct PcStream::Session {
    PcStream& pc;
    std::string dir;
    Quality quality;
    int slot,width,height;
    ConsoleVideo video;
    std::vector<uint32_t> pixels;
    std::vector<char> batch;
    OpusDecoder *decoder=nullptr;
    std::atomic<bool> ended{false};
    std::atomic<bool> showing{false};
    std::atomic<int> failures{0};
    std::string result="Game session ended";
    Session(PcStream& pc,std::string path,int output,Quality mode)
        :pc(pc),dir(std::move(path)),quality(mode),slot(output),width(mode.height*16/9),height(mode.height){}
#ifdef PLZ_PC_NATIVE
    evo_vdec_native *hardware=nullptr;
    int64_t accessUnit=0;
    int waiting=0;
#endif
    void releaseVideo(){
#ifdef PLZ_PC_NATIVE
        if(hardware)evo_vdec_native_close(hardware);
        hardware=nullptr;
#endif
        pc.nativeVideo=false;
    }
    ~Session(){releaseVideo();if(decoder)opus_decoder_destroy(decoder);}
    bool configureVideo(bool hevc,int w,int h,const uint8_t* extra=nullptr,size_t bytes=0){
        releaseVideo();
        if(w<0 || h<0 || w>4096 || h>2160 || !video.configure(hevc,extra,bytes))return false;
#ifdef PLZ_PC_NATIVE
        // Both protocols submit Annex B. A configuration record in avcC
        // or hvcC form is handled by the ready software context instead.
        if(w<1 || h<1 || ((w|h)&1) || (bytes && extra[0]==1))return true;
        auto *par=avcodec_parameters_alloc();
        if(!par)return true;
        par->codec_type=AVMEDIA_TYPE_VIDEO;par->codec_id=hevc?AV_CODEC_ID_HEVC:AV_CODEC_ID_H264;
        par->format=AV_PIX_FMT_YUV420P;par->bits_per_raw_sample=8;
        par->width=w;par->height=h;
        par->extradata=const_cast<uint8_t*>(extra);par->extradata_size=int(bytes);
        evo_vdec_open_params params{};
        params.backend=EVO_VDEC_BACKEND_NATIVE;
        params.codec_id=par->codec_id;params.width=w;params.height=h;
        params.extradata=extra;params.extradata_size=int(bytes);params.avctx_params=par;
        hardware=pleazyng_game_open(&params);
        par->extradata=nullptr;par->extradata_size=0;
        avcodec_parameters_free(&par);
        accessUnit=0;waiting=0;
#endif
        return true;
    }
#ifdef PLZ_PC_NATIVE
    int decodeHardware(const uint8_t* data,int size,int& w,int& h){
        const int64_t pts=accessUnit++*1000000/std::max(1,quality.fps);
        if(evo_vdec_native_send(hardware,data,size,pts)!=0)return -1;
        pp_frame surface{};
        int result=evo_vdec_native_receive(hardware,&surface);
        if(!result)return ++waiting<=16?0:-1;
        const bool planar=surface.format==PP_FRAME_YUV420P;
        if(result!=1 || (!planar && surface.format!=PP_FRAME_NV12) ||
           !surface.width || surface.width>4096 || !surface.height || surface.height>2160 ||
           ((surface.width|surface.height)&1))return -1;
        AVFrame view{};
        view.width=int(surface.width);view.height=int(surface.height);
        view.format=planar?AV_PIX_FMT_YUV420P:AV_PIX_FMT_NV12;
        view.colorspace=AVCOL_SPC_BT709;view.color_range=AVCOL_RANGE_MPEG;
        for(int c=0;c<(planar?3:2);c++){
            if(!surface.planes[c] || surface.strides[c]<(view.width>>(c && planar)))return -1;
            view.data[c]=const_cast<uint8_t*>(surface.planes[c]);view.linesize[c]=surface.strides[c];
        }
        waiting=0;
        return video.convert(&view,pixels,w,h)?1:-1;
    }
#endif
    bool cancelled()const{return pc.quit || ended;}
    bool decode(const uint8_t *data,size_t size){
        if(cancelled() || !data || size<4 || size>(8u<<20))return false;
        if(std::memcmp(data,"\0\0\1",3) && std::memcmp(data,"\0\0\0\1",4))return false;
        int w=0,h=0;
#ifdef PLZ_PC_NATIVE
        if(hardware){
            int result=decodeHardware(data,int(size),w,h);
            if(!result)return true;
            if(result<0){
                // Request a fresh keyframe for the software decoder. Keep
                // the negotiated resolution, codec and frame rate intact.
                releaseVideo();return false;
            }
            pc.nativeVideo=true;
        }else
#endif
        {
            uint32_t n=uint32_t(size);
            batch.resize(n+4);std::memcpy(batch.data(),&n,4);
            std::memcpy(batch.data()+4,data,n);
            bool buffered=false;
            if(!video.receive(batch.data(),batch.size(),1,pixels,w,h,&buffered)){
                if(++failures>90)ended=true;
                return false;
            }
            if(buffered)return true;
        }
        failures=0;
        {
            std::lock_guard<std::mutex> guard(pc.lock);
            pc.image.swap(pixels);pc.width=w;pc.height=h;pc.fresh=true;
        }
        if(!showing.exchange(true))pc.publish(Playing,pc.hardware()?
            "PS5 hardware decoding   Touchpad + Options closes the game":
            "FFmpeg decoding   Touchpad + Options closes the game");
        return true;
    }
    bool beginAudio(){
        if(decoder)opus_decoder_destroy(decoder);
        int error=0;
        decoder=opus_decoder_create(48000,2,&error);
        return decoder && error==OPUS_OK;
    }
    void audio(const uint8_t *data,int n){
        if(!decoder || n<0 || n>65536 || cancelled())return;
        std::array<int16_t,5760*2> pcm;
        int frames=opus_decode(decoder,data,n,pcm.data(),5760,0);
        if(frames>0)previewAudio.put(previewAudio.token(slot),pcm.data(),size_t(frames)*2);
    }
    static int moonVideo(PDECODE_UNIT unit){
        auto *s=owner.load();
        if(!s || !unit || unit->fullLength<=0 || unit->fullLength>(8<<20))return DR_NEED_IDR;
        std::vector<uint8_t> payload;
        payload.reserve(unit->fullLength);
        for(auto *node=unit->bufferList;node;node=node->next){
            if(node->length<=0 || !node->data || size_t(node->length)>size_t(unit->fullLength)-payload.size())
                return DR_NEED_IDR;
            payload.insert(payload.end(),node->data,node->data+node->length);
        }
        return payload.size()==size_t(unit->fullLength) && s->decode(payload.data(),payload.size())?DR_OK:DR_NEED_IDR;
    }
    std::atomic<unsigned> rate[2]{{0},{0}};
    Clock::time_point nextSample[2]{};
    static void feedbackCallbacks(CONNECTION_LISTENER_CALLBACKS& cl){
        cl.rumble=[](uint16_t id,uint16_t low,uint16_t high){
            if(!id)feedback().motors=(low&0xff00)|(high>>8);
        };
        cl.setControllerLED=[](uint16_t id,uint8_t r,uint8_t g,uint8_t b){
            if(!id)feedback().light=(r<<16)|(g<<8)|b;
        };
        cl.setMotionEventState=[](uint16_t id,uint8_t type,uint16_t hz){
            auto *s=owner.load();
            if(!s || id || (type!=LI_MOTION_TYPE_ACCEL && type!=LI_MOTION_TYPE_GYRO))return;
            s->rate[type==LI_MOTION_TYPE_GYRO]=std::min<unsigned>(hz,250);
            feedback().sensors=s->rate[0] || s->rate[1];
        };
    }
    template<class Send> static void touchEvents(const Pad& prev,const Pad& p,Send send){
        auto find=[](const Pad& state,int id)->const Pad::Touch*{
            for(unsigned i=0;i<state.count && i<2;i++)if(state.touches[i].id==id)return &state.touches[i];
            return nullptr;
        };
        for(unsigned i=0;i<prev.count && i<2;i++)
            if(!find(p,prev.touches[i].id))send(LI_TOUCH_EVENT_UP,prev.touches[i]);
        for(unsigned i=0;i<p.count && i<2;i++){
            auto& point=p.touches[i];
            auto old=find(prev,point.id);
            if(!old || old->x!=point.x || old->y!=point.y)
                send(old?LI_TOUCH_EVENT_MOVE:LI_TOUCH_EVENT_DOWN,point);
        }
    }
    void moonSurface(const Pad& previous,const Pad& current){
        touchEvents(previous,current,[](int event,const Pad::Touch& point){
            LiSendControllerTouchEvent(0,event,point.id,std::min(1.f,point.x/1919.f),
                                       std::min(1.f,point.y/1079.f),event==LI_TOUCH_EVENT_UP?0.f:1.f);
        });
        auto now=Clock::now();
        for(int i=0;i<2;i++){
            auto hz=rate[i].load();
            if(!hz || now<nextSample[i])continue;
            const float *v=i?current.gyro:current.acceleration;
            float scale=i?57.2957795f:9.80665f;
            if(std::isfinite(v[0]) && std::isfinite(v[1]) && std::isfinite(v[2]))
                LiSendControllerMotionEvent(0,i?LI_MOTION_TYPE_GYRO:LI_MOTION_TYPE_ACCEL,
                    v[0]*scale,v[1]*scale,v[2]*scale);
            nextSample[i]=now+std::chrono::microseconds(1000000/hz);
        }
    }
    static void moonPad(const Pad& p){
        // ScePad -> GameStream. Both triggers retain their entire 8-bit range.
        constexpr int flags[]={BACK_FLAG,LS_CLK_FLAG,RS_CLK_FLAG,PLAY_FLAG,UP_FLAG,RIGHT_FLAG,DOWN_FLAG,
            LEFT_FLAG,0,0,LB_FLAG,RB_FLAG,Y_FLAG,B_FLAG,A_FLAG,X_FLAG};
        int mask=(p.keys&0x100000)?TOUCHPAD_FLAG:0;
        for(int bit=0;bit<16;++bit)if(p.keys&(1u<<bit))mask|=flags[bit];
        auto axis=[](int v){return std::abs(v-128)<8?0:std::clamp((v-128)*258,-32767,32767);};
        LiSendMultiControllerEvent(0,1,mask,p.lt,p.rt,axis(p.lx),-axis(p.ly),axis(p.rx),-axis(p.ry));
    }
    std::string moonlight(const std::string& host,int port){
        http_clear_interrupt();
        auto identity=std::make_unique<Identity>();
        if(identity_init(&identity->value,dir.c_str(),true)!=GS_OK)return "Cannot load the Moonlight identity";
        http_init(&identity->value,0);http_set_timeout_ms(6000);
        gs_server_t server{};
        if(cancelled() || gs_init(&server,&identity->value,host.c_str(),port)!=GS_OK)
            return "Cannot reach Sunshine. Check the host and its HTTP port.";
        if(server.certificate_changed)return "The PC certificate changed. Verify this PC before pairing again.";
        if(!server.paired){
            char pin[5];
            if(!newPin(pin))return "Could not generate a pairing code";
            pc.publish(Waiting,std::string("Enter ")+pin+" in Sunshine on the selected PC");
            http_set_timeout_ms(75000);
            if(cancelled() || gs_pair(&server,pin,"Pleazyng")!=GS_OK)
                return "Sunshine pairing was cancelled or timed out";
            http_set_timeout_ms(6000);
            if(gs_init(&server,&identity->value,host.c_str(),port)!=GS_OK || !server.paired)
                return "Cannot verify the paired PC";
        }
        if(cancelled())return "Closed";
        app_entry_t *apps=nullptr;
        int rc=gs_applist(&server,&apps);
        std::vector<std::pair<int,std::string>> options;
        if(rc==GS_OK)for(auto *app=apps;app && options.size()<500;app=app->next){
            if(app->id<=0 || !app->name)continue;
            options.emplace_back(app->id,(server.current_game==app->id?"Resume   ":"")+std::string(app->name));
        }
        xml_applist_free(apps);
        if(options.empty())return "No Sunshine apps available on this PC";
        pc.publish(Choose,server.hostname[0]?server.hostname:host,std::move(options));
        while(!cancelled() && pc.selected<0)std::this_thread::sleep_for(20ms);
        if(cancelled())return "Closed";
        int id=pc.selected;
        pc.publish(Waiting,"Starting the selected app");
        // A different active game may contain unsaved progress.
        if(gs_refresh_paired_status(&server)!=GS_OK)return "Connection to the paired PC was lost";
        if(server.current_game>0 && server.current_game!=id)return "Another app is running. Resume it or close it on the PC.";
        STREAM_CONFIGURATION config{};
        LiInitializeStreamConfiguration(&config);
        config.width=width;config.height=height;config.fps=quality.fps;config.packetSize=1024;
        config.bitrate=quality.bitrate();
        config.streamingRemotely=STREAM_CFG_AUTO;
        config.audioConfiguration=AUDIO_CONFIGURATION_STEREO;
        config.supportedVideoFormats=VIDEO_FORMAT_H264|(quality.hevc?VIDEO_FORMAT_H265:0);
        config.colorSpace=COLORSPACE_REC_709;config.colorRange=COLOR_RANGE_LIMITED;
        config.encryptionFlags=ENCFLG_ALL;
        gs_host_options_t optionsForHost{};
        if(cancelled() || gs_start_app(&server,&config,id,false,false,1,&optionsForHost)!=GS_OK)
            return "Sunshine did not start that app";
        DECODER_RENDERER_CALLBACKS dr{};
        AUDIO_RENDERER_CALLBACKS ar{};
        CONNECTION_LISTENER_CALLBACKS cl{};
        LiInitializeVideoCallbacks(&dr);LiInitializeAudioCallbacks(&ar);LiInitializeConnectionCallbacks(&cl);
        dr.setup=[](int fmt,int w,int h,int,void* ctx,int){
            auto* s=static_cast<Session*>(ctx);
            if(!s || w<1 || h<1 || w>4096 || h>2160)return -1;
            if(fmt!=VIDEO_FORMAT_H264 && (fmt!=VIDEO_FORMAT_H265 || !s->quality.hevc))return -1;
            return s->configureVideo(fmt==VIDEO_FORMAT_H265,w,h)?0:-1;
        };
        dr.submitDecodeUnit=moonVideo;
        ar.init=[](int,POPUS_MULTISTREAM_CONFIGURATION cf,void *ctx,int){
            return cf && cf->channelCount==2 && cf->sampleRate==48000 && static_cast<Session*>(ctx)->beginAudio()?0:-1;
        };
        ar.decodeAndPlaySample=[](char *data,int n){if(auto *s=owner.load())s->audio(reinterpret_cast<uint8_t*>(data),n);};
        feedbackCallbacks(cl);
        cl.connectionTerminated=[](int){if(auto *s=owner.load())s->ended=true;};
        if(cancelled() || LiStartConnection(&server.server_info,&config,&cl,&dr,&ar,this,0,this,0))
            return "Moonlight could not establish the stream";
        auto deadline=Clock::now()+20s;
        LiSendControllerArrivalEvent(0,1,LI_CTYPE_PS,0xf3ff|TOUCHPAD_FLAG,
            LI_CCAP_ANALOG_TRIGGERS|LI_CCAP_RUMBLE|LI_CCAP_TOUCHPAD|LI_CCAP_ACCEL|LI_CCAP_GYRO|LI_CCAP_RGB_LED);
        Pad previous;
        while(!cancelled() && (showing || Clock::now()<deadline)){
            Pad current;
            {std::lock_guard<std::mutex> guard(pc.lock);current=pc.pad;}
            if(!(previous==current))moonPad(current);
            moonSurface(previous,current);previous=current;
            std::this_thread::sleep_for(4ms);
        }
        LiStopConnection();
        return showing?"Moonlight disconnected":"No playable H.264 or HEVC picture from the PC";
    }
    static bool newPin(char (&pin)[5]){
        unsigned v=0;
        do {if(RAND_bytes(reinterpret_cast<unsigned char*>(&v),sizeof(v))!=1)return false;}while(v>=4294960000u);
        std::snprintf(pin,5,"%04u",v%10000);
        return true;
    }
#include "steam.inc"
};

void PcStream::stop(){
    quit=true;
    // The protocol owns one active HTTP request, which may be waiting for
    // the user to enter a PIN. Interrupt it on a local cancellation.
    if(!done)http_interrupt();
}
PcStream::~PcStream(){
    stop();
    if(worker.joinable())worker.join();
}
bool PcStream::start(std::string directory,std::string host,int port,int slot,Quality quality){
    if(!quality.valid() || !done || slot<0 || slot>3 || directory.empty() || directory.size()>170 ||
        (!host.empty() && (host.size()>=128 || port<1 || port>65530 ||
          host.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")!=std::string::npos)))return false;
    if(worker.joinable())worker.join();
    auto run=std::make_unique<Session>(*this,directory,slot,quality);
    Session *none=nullptr;
    if(!owner.compare_exchange_strong(none,run.get()))return false;
    done=false;quit=false;selected=-1;fresh=false;pad={};
    publish(Waiting,host.empty()?"Searching for Steam PCs":"Connecting to Sunshine");
    worker=std::thread([this,run=std::move(run),host,port]()mutable{
        auto result=host.empty()?run->steam():run->moonlight(host,port);
        feedback().reset();
        owner=nullptr;
        run.reset();
        publish(Finished,quit?"Game closed":result);
        done=true;
    });
    return true;
}
void PcStream::publish(Phase phase,std::string message,std::vector<std::pair<int,std::string>> options){
    std::lock_guard<std::mutex> guard(lock);
    state={phase,std::move(message),std::move(options),state.revision+1};
}
bool PcStream::changed(unsigned version,State& value){
    std::lock_guard<std::mutex> guard(lock);
    if(version==state.revision)return false;
    value=state;return true;
}
bool PcStream::picture(std::vector<uint32_t>& dst,int& w,int& h){
    std::lock_guard<std::mutex> guard(lock);
    if(!fresh)return false;
    dst.swap(image);w=width;h=height;fresh=false;
    return true;
}
void PcStream::input(Pad next){
    std::lock_guard<std::mutex> guard(lock);pad=next;
}
}
