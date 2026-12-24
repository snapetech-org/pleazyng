// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "tv_tokens.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <chrono>
#include <memory>
#include <cstdint>
#include <vector>
#include <string>

namespace plztv {
// Created on demand for one render. Never added to a page, card or cache.
struct LinkView {
    std::string service,instructions,code,notice;
    int seconds=0;
    bool password=false;
};
// NgCardFrame uses the row scroll duration and an ease-out cubic.
// Keep the current interpolation on reversal when the user repeats a key.
struct CardFocus {
    using Clock=std::chrono::steady_clock;
    Clock::time_point start{};
    float from=0,target=0;
    bool initialized=false;
    static float ease(float time){
        // Flutter Curves.easeOutCubic. Time is the Bezier x coordinate.
        if(time<=0)return 0;
        if(time>=1)return 1;
        auto cubic=[](float t,float a,float b){
            const float r=1-t;
            return t*(3*r*(r*a+t*b)+t*t);
        };
        float low=0,high=1;
        for(int i=0;i<16;i++){
            float mid=(low+high)*.5f;
            if(cubic(mid,.215f,.355f)<time)low=mid;
            else high=mid;
        }
        return cubic((low+high)*.5f,.61f,1.f);
    }
    float sample(bool focused,bool still,Clock::time_point now){
        const float next=focused?1.f:0.f;
        if(!initialized || still){
            initialized=true;
            from=target=next;
            start=now;
            return next;
        }
        const float progress=from==target?1.f:ease(std::chrono::duration<float>(now-start).count()/rowScroll);
        const float current=progress==1.f?target:from+(target-from)*progress;
        if(target!=next){
            from=current;
            target=next;
            start=now;
        }
        return current;
    }
};
struct Poster {
    mutable CardFocus focus;
    std::string title,subtitle,provider,icon;
    std::vector<uint32_t> pixels;
    unsigned accent=neutralAccent;
    int width=0,height=0,year=0;
    float progress=-1;
    bool requested=false,watched=false,favorite=false;
};
// Same five steps as ngScaleOfDensity in ng_library_view.dart. Layout
// affects only poster geometry and navigation, never playback resolution.
struct Appearance {
    int density=3;
    bool solid=false,still=false,clock=true,badges=true;
    float scale()const{
        return posterScales[std::clamp(density,1,5)-1];
    }
};
// NgCardFrame grows from its centre, preserving the artwork aspect ratio.
inline float focusGrowth(float extent){return extent*(focusScale-1.f);}
struct GridLayout {
    static constexpr float titleSize=13*1.6f,yearSize=11*1.6f;
    static constexpr float titleLine=17*1.6f,yearLine=15*1.6f;
    int columns;
    float x,width,height,gap,top,pitch;
    float headerBaseline() const {return std::min(95.f,top-24.f);}
    float captionBaseline(float artBottom,float focusAmount) const {
        return artBottom+focusAmount*focusGrowth(height)+captionGap+titleSize;
    }
    explicit GridLayout(float scale=1,bool album=false){
        x=contentLeft;
        float room=1920-contentRightInset-x;
        gap=cardGap;
        if(album){
            columns=4;width=(room-gap*3)/4;height=width*10.6f/16.f;
            top=181;pitch=gridRowPitch;
            return;
        }
        x+=leadInset*1.6f;
        room=1920-64*1.6f-x;
        width=gridPosterSizeWidth*scale;height=gridPosterSizeHeight*scale;
        columns=std::max(1,int((room+gap)/(width+gap)));
        if(columns>1)gap=(room-columns*width)/(columns-1);
        // Reserve both captions and the bottom type selector. Large
        // posters use the header's second line for picture space.
        const float captionHeight=captionBaseline(0,true)+titleLine+yearLine-yearSize;
        pitch=std::min(gridRowPitch+height-gridPosterSizeHeight,height+captionHeight+8);
        top=std::min(181.f,900.f-pitch-height-captionHeight);
    }
};
struct Gallery {
    GridLayout grid{};
    std::string letters;
    std::array<int,27> jumps{};
    int letter=-1;
    int first=0,total=0,focus=0;
    bool album=false;
    std::string title,hint,currentKind;
    std::vector<std::string> kinds;
    std::vector<std::shared_ptr<Poster>> cards;
};
struct ShelfView {
    std::string name;
    int first=0,cursor=0,count=0;
    bool landscape=false;
    std::vector<std::shared_ptr<Poster>> posters;
};
struct Spotlight {
    std::string title,subtitle,source;
    std::vector<std::string> summary;
    std::shared_ptr<Poster> art;
};
struct HomeView {
    std::vector<ShelfView> rows;
    Spotlight hero,previous;
    std::string clock,notice;
    float fade=1;
    bool onHero=false,hiddenFocus=false;
};
struct Details {
    std::string title,facts,status,caption,reason;
    std::shared_ptr<Poster> poster;
    bool discovery=false,undo=false,requested=false;
    int index=0,total=0;
    std::vector<std::string> summary,actions;
    std::vector<uint32_t> pixels;
    unsigned accent=neutralAccent;
    int width=0,height=0,focus=0;
    float progress=-1;
};
// Match NgAccent.fromRgba. Sample roughly 64 pixels per row so a large
// backdrop doesn't cost a full image scan at every focus change.
inline unsigned accent(const uint32_t *art,int w,int h){
    if(!art || w<=0 || h<=0)return neutralAccent;
    struct Bin {float sum=0,r=0,g=0,b=0;} bins[12];
    int step=std::max(1,std::max(w,h)/64);
    for(int y=0;y<h;y+=step)for(int x=0;x<w;x+=step){
        auto pixel=art[size_t(y)*w+x];
        if((pixel>>24)<128)continue;
        float r=(pixel&255)/255.f,g=((pixel>>8)&255)/255.f,b=((pixel>>16)&255)/255.f;
        float hi=std::max({r,g,b}),lo=std::min({r,g,b}),d=hi-lo;
        if(hi<.28f || d<.28f*hi)continue;
        float hue=hi==r?(g-b)/d:hi==g?2+(b-r)/d:4+(r-g)/d;
        if(hue<0)hue+=6;
        auto &c=bins[int(hue*2)%12];
        float weight=d*d/hi;
        c.sum+=weight;c.r+=weight*r;c.g+=weight*g;c.b+=weight*b;
    }
    int best=0;
    for(int i=1;i<12;i++)if(bins[i].sum>bins[best].sum)best=i;
    auto &c=bins[best];if(c.sum<.5f)return neutralAccent;
    float hi=std::max({c.r,c.g,c.b}),lo=std::min({c.r,c.g,c.b});
    if(hi<=lo)return neutralAccent;
    float v=std::clamp(hi/c.sum,.62f,.95f),s=std::clamp((hi-lo)/hi,.55f,.90f);
    auto component=[&](float x){return unsigned(255*v*(1-s*(hi-x)/(hi-lo))+.5f);};
    return component(c.r)<<16 | component(c.g)<<8 | component(c.b);
}
}
