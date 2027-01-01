// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <array>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>

namespace plztv {
// Slot order and unpremultiplied ARGB values from lib/theme/mono_theme.dart.
using ThemeColors=std::array<uint32_t,6>;
inline constexpr const char* themeSlots[]={"bg","surface","outline","text","textMuted","accent"};
inline constexpr const char* themeLabels[]={"Background","Surface","Outline","Text","Secondary text","Accent"};
inline constexpr ThemeColors presets[]={
    {0xff050608,0xff111318,0x1af5f7fa,0xfff5f7fa,0xff9ca3af,0xfff5f7fa},
    {0xfff4f7f9,0xffffffff,0xffd3dee5,0xff18232e,0xff526574,0xff0b7268},
    {0xff07080b,0xff111318,0xff30343d,0xfff5f7fa,0xffb8c0cc,0xffd1e5ff},
    {0xff000000,0xff0b1014,0xff30343d,0xfff5f7fa,0xffb8c0cc,0xffd1e5ff},
    {0xff14110f,0xff1d1916,0x1ff2ebe6,0xfff2ebe6,0xa3f2ebe6,0xffff7e57},
    {0xff0e1319,0xff151c25,0x1fe6edf5,0xffe6edf5,0xa3e6edf5,0xff7cc4ff},
    {0xff0e1411,0xff151d18,0x1fe5efe8,0xffe5efe8,0xa3e5efe8,0xff6bd6a0},
    {0xff151118,0xff1e1823,0x1ff0e9f4,0xfff0e9f4,0xa3f0e9f4,0xffe29bf0},
    {0xfff3f0e9,0xfffbf9f4,0x1f1f1c17,0xff1f1c17,0xad1f1c17,0xff1f6b6b},
};
inline std::string themeHex(uint32_t value){
    char text[10];
    if(value>>24==255)std::snprintf(text,sizeof(text),"#%06X",unsigned(value&0xffffff));
    else std::snprintf(text,sizeof(text),"#%08X",unsigned(value));
    return text;
}
inline bool themeColor(const std::string& text,uint32_t& value){
    size_t start=text.find_first_not_of(" \r\n\t");
    if(start==std::string::npos)return false;
    size_t end=text.find_last_not_of(" \r\n\t")+1;
    if(text[start]=='#')++start;
    if(end-start!=6 && end-start!=8)return false;
    uint32_t v=end-start==6?255:0;
    for(;start<end;++start){
        char c=text[start];
        int digit=c>='0' && c<='9'?c-'0':c>='a' && c<='f'?c-'a'+10:c>='A' && c<='F'?c-'A'+10:-1;
        if(digit<0)return false;
        v=(v<<4)|uint32_t(digit);
    }
    value=v;return true;
}
inline uint32_t themeComposite(uint32_t value,uint32_t bg){
    unsigned a=value>>24;
    uint32_t result=0;
    for(int s:{0,8,16})result|=((((value>>s)&255)*a+((bg>>s)&255)*(255-a)+127)/255)<<s;
    return result;
}
inline float themeLight(uint32_t color){
    auto channel=[&](int s){
        float x=((color>>s)&255)/255.f;
        return x<=.04045f?x/12.92f:std::pow((x+.055f)/1.055f,2.4f);
    };
    return .2126f*channel(16)+.7152f*channel(8)+.0722f*channel(0);
}
inline bool readableTheme(const ThemeColors& colors){
    for(int i:{0,1}){
        float base=themeLight(colors[i])+.05f;
        for(int j:{3,5}){
            float text=themeLight(themeComposite(colors[j],colors[i]))+.05f;
            if(std::max(text,base)<3*std::min(text,base))return false;
        }
    }
    return true;
}
struct ThemeDraft {
    ThemeColors colors=presets[0];
    int slot=0;
    std::array<int,4> hsva{};
    void select(int next){
        slot=next;
        auto c=colors[slot];
        float r=(c>>16)&255,g=(c>>8)&255,b=c&255;
        float high=std::max({r,g,b}),diff=high-std::min({r,g,b});
        float h=diff==0?0:r==high?(g-b)/diff:g==high?2+(b-r)/diff:4+(r-g)/diff;
        hsva={(int(std::round(h*60))+360)%360,int(std::round(high?100*diff/high:0)),
              int(std::round(100*high/255)),int(std::round((c>>24)*100.f/255))};
    }
    void adjust(int i,int delta){
        hsva[i]=i==0?(hsva[i]+delta+360)%360:std::clamp(hsva[i]+delta,0,100);
        auto channel=[&](int offset){
            float k=std::fmod(offset+hsva[0]/60.f,6.f);
            return uint32_t(std::round(255*(hsva[2]/100.f)*(1-hsva[1]/100.f*std::clamp(std::min(k,4-k),0.f,1.f))));
        };
        uint32_t alpha=(hsva[3]*255+50)/100;
        colors[slot]=(alpha<<24)|(i==3?colors[slot]&0xffffff:(channel(5)<<16)|(channel(3)<<8)|channel(1));
    }
};
}
