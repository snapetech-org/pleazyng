// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "tv_tokens.hpp"
#include "tv_display.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <chrono>
#include <memory>
#include <map>
#include <cstdint>
#include <clocale>
#include <ctime>
#include <vector>
#include <string>

namespace plztv {
enum class ClockFormat : int { System=0, TwelveHour=1, TwentyFourHour=2 };
inline constexpr float textScales[]={1.f,1.2f,1.4f};
inline const char *textSizeName(int size){
    switch(size){case 1:return "Large";case 2:return "Larger";default:return "Default";}
}
inline const char *clockFormatName(ClockFormat format){
    switch(format){
        case ClockFormat::System:return "System";
        case ClockFormat::TwelveHour:return "12-hour";
        case ClockFormat::TwentyFourHour:return "24-hour";
    }
    return "System";
}
inline bool systemClockUsesTwelveHours(){
    static const bool result=[]{
        if(!std::setlocale(LC_TIME, ""))return false;
        std::tm sample{};
        sample.tm_hour=13;sample.tm_min=5;sample.tm_sec=0;
        char value[96]{};
        if(!std::strftime(value,sizeof(value),"%X",&sample))return false;
        for(const char* at=value;*at;){
            if(*at<'0' || *at>'9'){++at;continue;}
            int hour=0;
            while(*at>='0' && *at<='9'){hour=hour*10+(*at-'0');++at;}
            return hour<=12;
        }
        return false;
    }();
    return result;
}
inline std::string formatClock(const std::tm& local,ClockFormat format){
    const bool twelve=format==ClockFormat::TwelveHour ||
        (format==ClockFormat::System && systemClockUsesTwelveHours());
    const char *pattern=twelve?"%I:%M %p":"%H:%M";
    char value[32]{};
    return std::strftime(value,sizeof(value),pattern,&local)?value:"";
}
// Created on demand for one render. Never added to a page, card or cache.
inline constexpr char keyboardKeys[]="ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
struct Guide {
    struct Program {
        std::string id,title,episode,info,rating,timer,series;
        int64_t start=0,end=0;
        bool repeat=false,premiere=false;
    };
    struct Station {
        std::string id,number,name;
        std::vector<Program> shows;
    };
    std::vector<Station> stations;
    std::string provider,base,user,name,notice;
    int64_t from=0;
    int offset=0,row=0,col=-1,total=0;
    // -1 for the grid, 0..2 for program actions, 3..9 for tabs and tools.
    int control=-1;
    bool more=false,favorites=false;
    ClockFormat clock=ClockFormat::System;
    static constexpr int span=int(guideMinutesVisible)*60;
    static std::string label(int64_t when,ClockFormat format,bool day=false){
        std::time_t time=std::time_t(when);
        std::tm local{};
        if(!localtime_r(&time,&local))return {};
        if(!day)return formatClock(local,format);
        char date[64]{};
        return std::strftime(date,sizeof date,"%a %d %b",&local)?date:"";
    }
    void nearest(int64_t anchor){
        col=-1;
        if(size_t(row)>=stations.size())return;
        const auto& programs=stations[row].shows;
        int64_t best=span+1;
        for(size_t i=0;i<programs.size();++i){
            auto& p=programs[i];
            int64_t delta=anchor<p.start?p.start-anchor:anchor>=p.end?anchor-p.end+1:0;
            if(delta<best){best=delta;col=int(i);}
        }
    }
};
struct Poster;
// The profile renderer only sees the number of entered digits. Passcodes
// and credential records stay out of the draw list and navigation history.
struct Picker {
    struct Tile {
        std::string name,caption;
        unsigned tone;
        bool locked=false,add=false;
    };
    std::vector<Tile> tiles;
    int selected=-1,key=0,dots=0;
    bool pad=false,wrong=false;
    static constexpr int columns=7;
    static unsigned color(const std::string& id){
        unsigned index=0;
        for(unsigned char c:id)index=(index*31+c)&7;
        return profileColors[index];
    }
};
struct SubtitleSample {
    int size=-1,color=0,face=0,background=0,lift=0;
};
struct Panel {
    SubtitleSample example;
    struct Line {std::string title,description,badge;bool selected=false;int toggle=-1;bool failed=false,queued=false,stepper=false;std::string iconPath{};};
    std::string title,hint,heading,query;
    std::vector<Line> sections,rows,actions;
    Picker picker;
    std::vector<std::string> steps;
    std::string clock;
    bool setup=false,policy=false,themeGrid=false,themeEditor=false,notificationsUnavailable=false;
    std::string colorSlot;
    bool downloads=false,queue=false,outputSheet=false;
    std::string subtitle,duration,albumFormat,queueNotice,version;
    int albumYear=0,playingTrack=-1;
    uint64_t coverVersion=0;
    bool actionGrid=false;
    float sheetProgress=1;
    int historyTab=-1,historyTabs=0;
    std::string historyCount;
    std::array<std::shared_ptr<Poster>,9> albumArt{};
    std::array<uint32_t,9> albumTexture{};
    int percent=-1;
    int first=0,total=0,key=0;
    bool search=false,keyboard=false,settings=false;
};
struct LinkView {
    std::string service,instructions,code,notice,server;
    struct Server {std::string title,detail;bool action=false;};
    std::vector<Server> servers;
    bool selecting=false,finding=false;
    int selected=0;
    enum class Mode { Active, Expired, Failed };
    struct Qr {
        struct Run { int x,y,length; };
        int size=0;
        std::vector<Run> runs;
    };
    std::shared_ptr<const Qr> qr;
    std::string clock;
    int seconds=0;
    Mode mode=Mode::Active;
    bool external=false,password=false,plex=false,newCode=false,address=false,companion=false,quick=false;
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
// A completed play can coexist with a resume point during a rewatch.
// Give that active progress priority, just as the Flutter cards do.
inline bool showWatchedCheck(bool badges,bool watched,float progress){
    return badges && watched && !(progress>0 && progress<1);
}
struct Poster {
    mutable CardFocus focus;
    std::string title,subtitle,provider,icon;
    std::vector<uint32_t> pixels;
    unsigned accent=neutralAccent;
    int width=0,height=0,year=0;
    float progress=-1;
    bool requested=false,watched=false,favorite=false;
    int remaining=0,videoHeight=0;
};
// Same five steps as ngScaleOfDensity in ng_library_view.dart. Layout
// affects only poster geometry and navigation, never playback resolution.
struct Appearance {
    DisplayOptions display{};
    int density=3;
    int textSize=0;
    bool solid=false,still=false,strongFocus=false,clock=true,badges=true;
    bool logos=true,quality=true,counts=true;
    ClockFormat clockFormat=ClockFormat::System;
    float textScale()const{
        return std::min(1.4f,textScales[std::clamp(textSize,0,2)]*display.percent/100.f);
    }
    float scale()const{
        return posterScales[std::clamp(density,1,5)-1]*display.percent/100.f;
    }
};
inline float focusOutlineWidthPixels(bool stronger){
    return 1.6f*(focusRingWidth+(stronger?2.f:0.f));
}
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
    int tab=0,control=-1,second=-1,slot=0;
    std::vector<std::string> tabs;
    std::vector<int> indices;
    std::string recentTitle,ratedTitle,help;
    bool album=false;
    std::string title,hint,currentKind;
    std::vector<std::string> kinds;
    std::map<std::string,int> typeTotals;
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
    std::shared_ptr<Poster> art,logo;
    bool watched=false;
};
struct HomeView {
    std::vector<ShelfView> rows;
    Spotlight hero,previous;
    std::shared_ptr<Poster> saver;
    std::string clock,notice,shortcuts;
    float fade=1;
    bool onHero=false,hiddenFocus=false;
};
struct Details {
    std::string title,facts,status,caption,reason;
    std::shared_ptr<Poster> poster,logo;
    bool discovery=false,undo=false,requested=false,watched=false;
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
