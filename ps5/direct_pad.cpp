// SPDX-License-Identifier: GPL-3.0-or-later
// Reuse Steam-Link-PS5's ihslib HID reports. Pleazyng already owns the pad
// and reserves Touchpad combinations locally, so do not open it a second time.
#include "direct.hpp"
#include <cstring>
#include <chrono>
#define sceUserServiceInitialize plzUsers
#define sceUserServiceGetLoginUserIdList plzUserList
#define scePadInit plzInitPad
#define scePadOpen plzOpenPad
#define scePadClose plzClosePad
#define scePadReadState plzReadPad
#define scePadSetVibration plzRumble
#define scePadSetVibrationMode plzRumbleMode
#define scePadSetLightBar plzLight
#define scePadResetLightBar plzResetLight
#define scePadSetMotionSensorState plzMotion
#include "hid_ps5.cpp"

namespace {
std::mutex reading;
plz::PcStream::Pad report;
}
plz::PcStream::Feedback& plz::PcStream::feedback(){
    static Feedback state;
    return state;
}
void plzSteamInput(plz::PcStream::Pad state){
    std::lock_guard<std::mutex> guard(reading);
    report=state;
}
namespace slp {
void log(const char*,...){}
}
extern "C" {
int plzUsers(const void*){return 0;}
int plzUserList(int *users){users[0]=1;users[1]=users[2]=users[3]=-1;return 0;}
int plzInitPad(){return 0;}
int plzOpenPad(int user,int,int,const void*){return user==1?1:-1;}
int plzClosePad(int){return 0;}
int plzReadPad(int id,void *sample){
    if(!sample || id!=1)return -1;
    std::lock_guard<std::mutex> guard(reading);
    slp::hid::PadSample p{};
    p.buttons=report.keys;
    p.left_x=report.lx;p.left_y=report.ly;p.right_x=report.rx;p.right_y=report.ry;
    p.left_trigger=report.lt;p.right_trigger=report.rt;
    p.touch_count=report.count>2?2:report.count;
    for(unsigned i=0;i<p.touch_count;i++){
        p.touches[i].x=report.touches[i].x;p.touches[i].y=report.touches[i].y;
        p.touches[i].id=report.touches[i].id;
    }
    std::memcpy(p.acceleration,report.acceleration,sizeof(p.acceleration));
    std::memcpy(p.angular_velocity,report.gyro,sizeof(p.angular_velocity));
    p.connected=1;p.connected_count=1;
    p.timestamp_us=std::chrono::duration_cast<std::chrono::microseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();
    std::memcpy(sample,&p,sizeof(p));return 0;
}
int plzRumble(int id,const void* data){
    if(id!=1 || !data)return -1;
    const auto *m=static_cast<const uint8_t*>(data);
    plz::PcStream::feedback().motors=(m[0]<<8)|m[1];return 0;
}
int plzRumbleMode(int id,int mode){return id==1 && mode==2?0:-1;}
int plzLight(int id,const void* data){
    if(id!=1 || !data)return -1;
    const auto *c=static_cast<const uint8_t*>(data);
    plz::PcStream::feedback().light=(c[0]<<16)|(c[1]<<8)|c[2];return 0;
}
int plzResetLight(int id){
    if(id!=1)return -1;
    plz::PcStream::feedback().light=0x1000000;return 0;
}
int plzMotion(int id,bool enable){
    if(id!=1)return -1;
    plz::PcStream::feedback().sensors=enable;return 0;
}
}
