// SPDX-License-Identifier: GPL-3.0-or-later
#include "evo_provider.h"
#include "../native/video_choice.hpp"
#include <cassert>
#include <cstdio>

using namespace plz;
using namespace plz::video;

int main(){
    assert(localEndpoint("http://192.168.1.20:32400"));
    assert(localEndpoint("https://10-0-0-9.id.plex.direct:32400"));
    assert(localEndpoint("https://[fd30::1]/jellyfin"));
    assert(!localEndpoint("https://172.32.1.1"));
    assert(!localEndpoint("https://media.local.example.com/"));
    assert(!localEndpoint("https://relay.example.org"));
    VideoPolicy policy{20000,2000,true};
    assert(policy.valid() && !(VideoPolicy{8001,0,false}).valid());
    evo_stream_choice_t choices[2]{};
    const string item="video:@server:23";
    auto& small=choices[0];
    auto& large=choices[1];
    std::strcpy(small.url,"https://example.org/library/parts/1/file.mp4");
    small.width=720;small.height=480;small.bitrate_bps=1750000;
    small.plz_media_index=1;
    std::strcpy(large.url,"https://example.org/library/parts/2/file.mkv");
    std::strcpy(large.headers,"X-Plex-Token: example\r\n");
    large.width=3840;large.height=2160;large.bitrate_bps=55000000;
    auto first=edition("plex",item,small);
    assert(first && !edition("plex","track:@server:23",small));
    assert(!cap(small,first,policy));
    assert(preferred("plex",item,choices,2,"")==1);
    assert(preferred("plex",item,choices,2,first.version)==0);
    assert(preferred("plex",item,choices,2,"unavailable")==1);
    std::swap(choices[0],choices[1]);
    assert(preferred("plex",item,choices,2,first.version)==1);
    for(auto p:videoPresets){
        auto copy=choices[1];copy.bitrate_bps=0;
        assert(cap(copy,first,{0,p.kbps,false})==(p.kbps>0));
        if(!p.kbps)continue;
        assert(param(copy.url,"mediaIndex")=="1" && param(copy.url,"location")=="wan");
        assert(param(copy.url,"maxVideoBitrate")==std::to_string(p.kbps));
        assert(param(copy.url,"videoResolution")==std::to_string(p.width)+"x"+std::to_string(p.height));
        assert(param(copy.url,"videoQuality")==std::to_string(p.quality));
    }
    auto local=choices[0];
    local.plz_route=1;
    assert(cap(local,edition("plex",item,local),policy));
    assert(param(local.url,"maxVideoBitrate")=="20000" && param(local.url,"location")=="lan");
    assert(!std::strstr(local.url,"example\r") && !std::strstr(local.url,"X-Plex-Token"));
    assert(!std::strcmp(local.headers,choices[0].headers));
    for(auto provider:{"jellyfin","emby"}){
        evo_stream_choice_t src{};
        std::strcpy(src.url,"https://host.local/emby/Videos/ab-1/stream?Static=true&MediaSourceId=m%2F1&DeviceId=ps5-1&PlaySessionId=s&api_key=temp");
        auto info=edition(provider,"i:ab-1",src);
        assert(info && !edition(provider,"i:ab-2",src) && !edition(provider,"tv:ab-1",src));
        src.plz_no_transcode=1;
        assert(!cap(src,info,policy));
        src.plz_no_transcode=0;
        auto changed=src;
        std::strcpy(changed.url,"https://host.local/emby/Videos/ab-1/stream?MediaSourceId=m%2F1&PlaySessionId=b&api_key=other");
        auto other=edition(provider,"i:ab-1",changed);
        assert(info.version==other.version && info.key==other.key);
        evo_stream_choice_t candidates[3]{src,changed,changed};
        std::strcpy(candidates[1].url,"https://other.local/emby/Videos/ab-1/stream?MediaSourceId=alt");
        std::strcpy(candidates[2].url,"https://host.local/emby/Videos/ab-1/stream?MediaSourceId=alt");
        candidates[1].height=2160;
        candidates[2].height=1080;
        const auto remembered=edition(provider,"i:ab-1",candidates[2]).version;
        assert(preferred(provider,"i:ab-1",candidates,3,"")==2);
        assert(preferred(provider,"i:ab-1",candidates,3,remembered)==2);
        assert(preferred(provider,"i:ab-1",candidates,2,remembered)==0);
        assert(cap(src,info,policy));
        assert(param(src.url,"MediaSourceId")=="m%2F1" && param(src.url,"PlaySessionId")=="s");
        assert(param(src.url,"DeviceId")=="ps5-1");
        assert(param(src.url,"VideoBitrate")=="20000000" && param(src.url,"MaxHeight")=="1080");
        assert(param(src.url,"api_key")=="temp" && !edition(provider,"i:ab-1",src));
    }
    std::puts("Video selection, provider routes and all presets passed");
}
