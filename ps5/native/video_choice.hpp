// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "video_policy.hpp"
#include "encoder_release.hpp"
#include <algorithm>
#include <arpa/inet.h>
#include <cstring>
#include <openssl/rand.h>
#include <openssl/sha.h>
#include <string>
#include <tuple>

namespace plz::video {
using std::string;
inline string hex(const unsigned char* data,size_t count){
    static const char digits[]="0123456789abcdef";
    string out;
    for(size_t i=0;i<count;i++){out+=digits[data[i]>>4];out+=digits[data[i]&15];}
    return out;
}
inline string fingerprint(const string& value){
    unsigned char out[SHA256_DIGEST_LENGTH];
    SHA256(reinterpret_cast<const unsigned char*>(value.data()),value.size(),out);
    return hex(out,16);
}
inline string param(const string& url,const string& name){
    auto pos=url.find('?');
    while(pos!=string::npos){
        size_t start=pos+1;
        pos=url.find('&',start);
        if(url.compare(start,name.size()+1,name+"=")==0){
            start+=name.size()+1;
            return url.substr(start,pos-start);
        }
    }
    return {};
}
struct Edition {
    string base,id,key,version;
    bool plex=false;
    explicit operator bool()const{return !version.empty();}
};
inline Edition edition(const string& provider,const string& item,const evo_stream_choice_t& c){
    if(c.is_live || c.fallback || c.needs_resolver)return {};
    const string url=c.url;
    if((url.find("https://") && url.find("http://")) || url.find_first_of("#\r\n")!=string::npos)return {};
    Edition e;
    e.plex=provider=="plex";
    auto end=url.find('?');
    const string path=url.substr(0,end);
    if(e.plex){
        if(item.find("video:") || item.rfind(':')<=5)return {};
        e.id=item.substr(item.rfind(':')+1);
        if(e.id.empty() || e.id.find_first_not_of("0123456789")!=string::npos)return {};
        auto at=path.find("/library/parts/");
        if(at==string::npos)return {};
        e.base=path.substr(0,at);
        e.version=fingerprint(path.substr(at));
    }else{
        if((provider!="jellyfin" && provider!="emby") || item.find("i:"))return {};
        e.id=item.substr(2);
        if(e.id.empty() || e.id.find_first_not_of("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_")!=string::npos)return {};
        const string marker="/Videos/"+e.id+"/stream";
        const auto source=param(url,"MediaSourceId");
        if(source.empty() || path.size()<=marker.size() ||
           path.compare(path.size()-marker.size(),marker.size(),marker))return {};
        e.base=path.substr(0,path.size()-marker.size());
        e.version=fingerprint(source);
    }
    // Never persist a stream URL, authentication header or session query.
    auto scope=e.plex && !item.find("video:@")?item:e.base+"|"+item;
    e.key=fingerprint(provider+"|"+scope);
    return e;
}
inline int preferred(const string& provider,const string& item,const evo_stream_choice_t* options,
                     int count,const string& remembered){
    if(!options || count<2)return 0;
    const auto anchor=edition(provider,item,options[0]);
    if(!anchor)return 0;
    int best=0;
    auto score=[](const auto& c){return std::make_tuple(c.height,c.width,c.bitrate_bps);};
    for(int i=0;i<count;++i){
        // Source IDs and part paths are local to the library that owns
        // the preference. A different server may reuse both identifiers.
        const auto info=i?edition(provider,item,options[i]):anchor;
        if(!info || info.key!=anchor.key)continue;
        if(!remembered.empty() && info.version==remembered)return i;
        if(score(options[i])>score(options[best]))best=i;
    }
    return best;
}
// Applied only to foreground video after the user or automatic policy has
// selected an edition. The original choice stays intact for a failed open.
inline bool cap(evo_stream_choice_t& c,const Edition& e,const VideoPolicy& prefs){
    if(!e || c.plz_no_transcode)return false;
    const bool remote=c.plz_route?c.plz_route==2:!localEndpoint(e.base);
    const auto& p=prefs.limit(remote);
    if(!p.kbps || (c.bitrate_bps>0 && c.bitrate_bps<=p.kbps*1000LL && c.height>0 &&
        c.height<=p.height && c.width<=p.width))return false;
    auto w=std::to_string(p.width),h=std::to_string(p.height);
    string url;
    if(e.plex){
        if(c.plz_media_index<0)return false;
        unsigned char nonce[16];
        if(RAND_bytes(nonce,sizeof nonce)!=1)return false;
        const auto sid=hex(nonce,sizeof nonce);
        url=e.base+"/video/:/transcode/universal/start.m3u8?path=%2Flibrary%2Fmetadata%2F"+e.id+
            "&mediaIndex="+std::to_string(c.plz_media_index)+"&partIndex=0&protocol=hls&fastSeek=1"
            "&directPlay=0&directStream=0&directStreamAudio=0&hasMDE=1&subtitles=none"
            "&maxVideoBitrate="+std::to_string(p.kbps)+"&videoResolution="+w+"x"+h+
            "&videoQuality="+std::to_string(p.quality)+"&location="+(remote?"wan":"lan")+
            "&session="+sid+"&X-Plex-Client-Identifier="+sid+"&X-Plex-Platform=Chrome&X-Plex-Product=Pleazyng";
    }else{
        const string original=c.url;
        const auto token=param(original,"api_key"),session=param(original,"PlaySessionId");
        const auto device=param(original,"DeviceId");
        if(token.empty() && !c.headers[0])return false;
        url=e.base+"/Videos/"+e.id+"/master.m3u8?MediaSourceId="+param(original,"MediaSourceId")+
            "&VideoCodec=h264&AudioCodec=aac,ac3&SegmentContainer=ts&MinSegments=1"
            "&AllowVideoStreamCopy=false&MaxWidth="+w+"&MaxHeight="+h+
            "&VideoBitrate="+std::to_string(p.kbps*1000)+
            (device.empty()?"":"&DeviceId="+device)+
            (session.empty()?"":"&PlaySessionId="+session)+(token.empty()?"":"&api_key="+token);
    }
    if(url.size()>=sizeof c.url)return false;
    std::memcpy(c.url,url.c_str(),url.size()+1);
    std::strcpy(c.container,"hls");
    return true;
}
}

namespace plz::video {
// Called only for provider-owned library choices, never live or cast URLs.
inline Encoder encoderFor(const string& provider,const string& item,const evo_stream_choice_t& c){
    if(c.is_live || c.needs_resolver)return {};
    const string url=c.url;
    if((url.find("https://") && url.find("http://")) || url.find_first_of("#\r\n")!=string::npos)return {};
    const auto path=url.substr(0,url.find('?'));
    char session[PLZ_SESSION_CAP],target[768];
    if(provider=="plex"){
        const string suffix="/video/:/transcode/universal/start.m3u8";
        const string headers=c.headers, prefix="X-Plex-Token: ";
        if(item.find("video:") || path.size()<=suffix.size() ||
           path.compare(path.size()-suffix.size(),suffix.size(),suffix) ||
           headers.find(prefix) || headers.size()<=prefix.size()+2 ||
           headers.find_first_of("\r\n")!=headers.size()-2 || headers.substr(headers.size()-2)!="\r\n" ||
           plz_query_value(c.url,"session",session,sizeof session)!=1 ||
           std::strlen(session)!=32 || std::strspn(session,"0123456789abcdef")!=32 ||
           param(url,"X-Plex-Client-Identifier")!=session)return {};
        return std::make_shared<EncoderRelease>(EncoderRelease{
            path.substr(0,path.size()-suffix.size())+"/video/:/transcode/universal/stop?session="+session,
            headers.substr(0,headers.size()-2),string("X-Plex-Client-Identifier: ")+session});
    }
    if((provider!="jellyfin" && provider!="emby") || item.find("i:") || item.size()<=2 ||
       item.find_first_not_of("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_",2)!=string::npos)return {};
    const string suffix="/Videos/"+item.substr(2)+"/master.m3u8";
    char device[48];
    const auto token=param(url,"api_key");
    if(path.size()<=suffix.size() || path.compare(path.size()-suffix.size(),suffix.size(),suffix) ||
       token.empty() || token.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._~-")!=string::npos ||
       plz_query_value(c.url,"PlaySessionId",session,sizeof session)!=1 ||
       plz_query_value(c.url,"DeviceId",device,sizeof device)!=1 ||
       !plz_stop_encoding(target,sizeof target,device,session))return {};
    return std::make_shared<EncoderRelease>(EncoderRelease{
        path.substr(0,path.size()-suffix.size())+target,"X-Emby-Token: "+token,{}});
}
}
