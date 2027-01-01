// SPDX-License-Identifier: GPL-3.0-or-later
#include "evo_provider.h"
#include "evo/interfaces/IPlaybackController.hpp"
#include "pleazyng/video_choice.hpp"
#include <cassert>
#include <cstdio>

using namespace plz::video;
extern "C" void test_encoder_transport(const char* tls,const char* local){
    evo_stream_choice_t c{};
    for(const auto& provider:{"emby","jellyfin"}){
        const bool emby=!std::strcmp(provider,"emby");
        std::snprintf(c.url,sizeof c.url,"%s/base/Videos/film/master.m3u8?MediaSourceId=copy"
            "&DeviceId=console%%2F1&PlaySessionId=a%%2Bb%%26x%%3D1%%25&api_key=fixture",emby?local:tls);
        c.is_live=1;
        assert(!encoderFor(provider,"i:film",c));
        c.is_live=0;
        assert(!encoderFor(provider,"i:other",c) && !encoderFor(provider,"a:film",c));
        auto job=encoderFor(provider,"i:film",c);
        assert(job && job->url.find("fixture")==string::npos);
        evo::PlaybackSource original;
        original.encoder=job;
        evo::PlaybackSource reopened=original;
        auto copy=reopened.encoder;
        assert(!retainEncoder(job,encoderFor(provider,"i:film",c)) && job);
        assert(retainEncoder(original.encoder,copy) && !original.encoder && copy);
        {
            EncoderOpening opening{copy};
            opening.accepted=emby;
        }
        assert(copy->url.empty()==!emby);
        copy->finish();
        copy->finish();
        assert(copy->url.empty() && copy->auth.empty());
        std::strcat(c.url,"&playsessionid=another");
        assert(!encoderFor(provider,"i:film",c));
    }
    std::snprintf(c.url,sizeof c.url,"%s/pms/library/parts/1/file.mkv",tls);
    std::strcpy(c.headers,"X-Plex-Token: fixture\r\n");
    assert(!encoderFor("plex","video:@server:23",c));
    const auto info=edition("plex","video:@server:23",c);
    assert(cap(c,info,{2000,2000,false}));
    auto plex=encoderFor("plex","video:@server:23",c);
    assert(plex && plex->url.find("fixture")==string::npos);
    plex->finish();
    std::strcat(c.headers,"X-Other: value\r\n");
    assert(!encoderFor("plex","video:@server:23",c));
}
