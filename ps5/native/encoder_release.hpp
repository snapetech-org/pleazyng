// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "encoder_session.h"
#include "evo_net.h"
#include <memory>
#include <string>
#include <utility>

namespace plz::video {
// Bound before opening. Never look up the current account when a previous
// playback worker finishes. The existing network queue copies these headers.
struct EncoderRelease {
    std::string url, auth, client;
    void finish() {
        if(url.empty())return;
        auto target=std::exchange(url,{});
        const char* policy=target.find("https://")==0 ? "X-Pleazyng-Private: 1" : "X-Pleazyng-No-Redirect: 1";
        const char* headers[]={auth.c_str(),policy,client.c_str()};
        evo_net_request_async(client.empty()?"DELETE":"GET",target.c_str(),nullptr,
                              headers,client.empty()?2:3,nullptr,nullptr);
        auth.clear();
    }
};
using Encoder = std::shared_ptr<EncoderRelease>;

inline bool retainEncoder(Encoder& previous,const Encoder& next){
    if(!next || next!=previous)return false;
    previous.reset();
    return true;
}

// Covers every early return from stream opening, including failed track
// reopens. A successful open transfers final cleanup to stopPlayback().
struct EncoderOpening {
    Encoder job;
    bool accepted=false;
    ~EncoderOpening(){if(job && !accepted)job->finish();}
};
}
