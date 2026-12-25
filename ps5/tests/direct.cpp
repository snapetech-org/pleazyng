// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the session callbacks with the same libraries as the PS5 target.
#define PLZ_PC_NATIVE
#include "../direct.cpp"
#include <cassert>
#include <sys/socket.h>
#include <fstream>

// Exercise the PS5-specific direct session with padded decoder surfaces.
// The hardware entry points are simulated. FFmpeg recovery decodes real AUs.
struct evo_vdec_native {
    int opens=0,closes=0,sent=0;
    bool available=false,broken=false,planar=false,stall=false;
    std::vector<uint8_t> frame;
} mock;

extern "C" evo_vdec_native *pleazyng_game_open(const evo_vdec_open_params* args){
    assert(args->width==3840 && args->height==2160 && args->backend==EVO_VDEC_BACKEND_NATIVE);
    if(!mock.available)return nullptr;
    assert(mock.opens==mock.closes);
    ++mock.opens;mock.sent=0;
    mock.frame.assign(3904*2160*3/2+64,128);
    std::fill_n(mock.frame.begin(),3904*2160,235);
    return &mock;
}
extern "C" int evo_vdec_native_send(evo_vdec_native* d,const uint8_t* data,int n,int64_t pts){
    assert(d==&mock && data && n>=4 && pts==d->sent*1000000LL/60);
    ++d->sent;return 0;
}
extern "C" int evo_vdec_native_receive(evo_vdec_native* d,pp_frame* surface){
    if(d->stall || d->sent==1)return 0;
    surface->format=d->planar?PP_FRAME_YUV420P:PP_FRAME_NV12;
    surface->width=3840;surface->height=2160;
    surface->planes[0]=d->frame.data();surface->planes[1]=surface->planes[0]+3904*2160;
    if(d->planar)surface->planes[2]=surface->planes[1]+1952*1080;
    surface->strides[0]=d->broken?64:3904;
    surface->strides[1]=surface->strides[2]=d->planar?1952:3904;
    return 1;
}
extern "C" void evo_vdec_native_close(evo_vdec_native* d){
    assert(d==&mock && mock.opens==mock.closes+1);++mock.closes;
}

int main(){
    int udp=socket(AF_INET,SOCK_DGRAM,0);
    assert(udp>=0 && ps5_socket_close(udp)==0);
    assert(fcntl(udp,F_GETFD)<0 && errno==EBADF);
    using Pc=plz::PcStream;
    Pc session;
    Pc::Session client(session,".",2,{});
    assert(client.width==3840 && client.height==2160 && client.quality.bitrate()==80000);
    assert(!session.start(".","",0,0,{1081,60,true}));
    CONNECTION_LISTENER_CALLBACKS callbacks{};
    Pc::Session::feedbackCallbacks(callbacks);
    auto& output=Pc::feedback();
    callbacks.rumble(1,1,2);assert(output.motors==-1);
    callbacks.rumble(0,0x3456,0x789a);assert(output.motors==0x3478);
    callbacks.setControllerLED(0,12,34,56);assert(output.light==0x0c2238);
    plz::owner=&client;
    callbacks.setMotionEventState(0,LI_MOTION_TYPE_ACCEL,125);
    callbacks.setMotionEventState(0,LI_MOTION_TYPE_GYRO,60);
    assert(output.sensors==1 && client.rate[0]==125 && client.rate[1]==60);
    callbacks.setMotionEventState(0,LI_MOTION_TYPE_GYRO,0);
    assert(output.sensors==1);
    callbacks.setMotionEventState(0,LI_MOTION_TYPE_ACCEL,0);
    assert(output.sensors==0);
    plz::owner=nullptr;
    output.reset();assert(output.motors==0 && output.light==0x1000000);
    Pc::Pad first{},next{};
    first.count=next.count=2;
    first.touches[0]={100,200,3};first.touches[1]={101,50,4};
    next.touches[0]={400,400,4};next.touches[1]={101,50,5};
    std::vector<int> events;
    Pc::Session::touchEvents(first,next,[&](int event,auto point){events.push_back(event*100+point.id);});
    assert((events==std::vector<int>{LI_TOUCH_EVENT_UP*100+3,LI_TOUCH_EVENT_MOVE*100+4,LI_TOUCH_EVENT_DOWN*100+5}));
    Pc::State state;
    IHS_HostInfo info{};
    std::strcpy(info.hostname,"Office");info.clientId=14;
    client.discovered(&info);client.discovered(&info);
    assert(session.changed(0,state) && state.phase==Pc::Choose && state.choices.size()==1);
    assert(state.choices[0].second.find("Office")==0);
    char pin[5]{};
    assert(Pc::Session::newPin(pin) && std::strlen(pin)==4 && std::strspn(pin,"0123456789")==4);
    std::ifstream file("direct.h264",std::ios::binary);
    std::vector<uint8_t> encoded(std::istreambuf_iterator<char>(file),{});
    assert(!encoded.empty() && client.configureVideo(false,3840,2160));
    assert(client.decode(encoded.data(),encoded.size()) && !session.hardware());
    int w=0,h=0;
    std::vector<uint32_t> pixels;
    assert(session.picture(pixels,w,h) && w==3840 && h==2160 && (pixels.at(1000)&255)>235);
    assert(!session.picture(pixels,w,h));
    assert(session.changed(state.revision,state) && state.phase==Pc::Playing);
    std::ifstream hevc("direct.hevc",std::ios::binary);
    std::vector<uint8_t> h265(std::istreambuf_iterator<char>(hevc),{});
    assert(!client.video.configure(true,nullptr,20));
    assert(client.video.configure(true) && client.decode(h265.data(),h265.size()));
    assert(session.picture(pixels,w,h) && w==3840 && h==2160 && (pixels.at(1000)>>16&255)>235);
    mock.available=true;
    assert(client.configureVideo(true,3840,2160));
    assert(client.decode(h265.data(),h265.size()) && !session.hardware() && !session.picture(pixels,w,h));
    for(bool planar:{false,true}){
        mock.planar=planar;
        assert(client.decode(h265.data(),h265.size()) && session.hardware());
        assert(session.picture(pixels,w,h) && w==3840 && h==2160);
        assert((pixels.front()&255)>245 && (pixels.back()&255)>245);
    }
    mock.broken=true;
    assert(!client.decode(h265.data(),h265.size()) && !session.hardware() && mock.closes==1);
    assert(client.decode(h265.data(),h265.size()) && !session.hardware());
    assert(session.picture(pixels,w,h) && w==3840 && h==2160 && (pixels.at(1000)>>16&255)>235);
    mock.stall=true;
    assert(client.configureVideo(false,3840,2160));
    for(int i=0;i<16;i++)assert(client.decode(encoded.data(),encoded.size()));
    assert(!client.decode(encoded.data(),encoded.size()) && mock.closes==2);
    assert(client.decode(encoded.data(),encoded.size()) && session.picture(pixels,w,h));
    assert(w==3840 && h==2160 && (pixels.at(1000)&255)>235);
    assert(client.beginAudio());
    int error=0;
    auto *opus=opus_encoder_create(48000,2,OPUS_APPLICATION_AUDIO,&error);
    assert(opus && error==0);
    int16_t pcm[1920]{};
    for(int i=0;i<960;i++)pcm[2*i]=pcm[2*i+1]=i%100<50?8000:-8000;
    unsigned char packet[4000];
    int bytes=opus_encode(opus,pcm,960,packet,sizeof(packet));assert(bytes>0);
    opus_encoder_destroy(opus);
    plz::previewAudio.select(2);client.audio(packet,bytes);
    int16_t decoded[1920]{};
    assert(plz::previewAudio.take(decoded,1920));
    assert(std::any_of(decoded,decoded+1920,[](int v){return v>1000;}));
    plz::previewAudio.select(-1);
    assert(!session.start(".","https://invalid/",123,0,{}));
    assert(session.start(".","127.0.0.1",1,0,{}));
    assert(!session.start(".","127.0.0.1",1,0,{}));
    for(int i=0;i<1200 && session.closing();i++)std::this_thread::sleep_for(std::chrono::milliseconds(10));
    assert(!session.closing() && session.changed(state.revision,state) && state.phase==Pc::Finished);
    std::puts("Direct PC host selection, 4K AVC and HEVC decode, simulated PS5 surface delivery and same-size recovery, Opus stereo, exclusive ownership and connection cleanup passed");
}
