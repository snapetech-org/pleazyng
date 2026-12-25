// SPDX-License-Identifier: GPL-3.0-or-later
// Direct Play supplies a /library/parts/ file and a per-server header. Keep
// authentication in the existing verified, no-redirect transport. FFmpeg
// receives only a seekable byte stream without a URL, cookie or credential.
#pragma once
#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <string>
extern "C" {
#include <libavformat/avformat.h>
#include <libavutil/mem.h>
}
namespace plz {
struct PartAccess {
    using Get=int(*)(const char*,const char**,int,char**,size_t*,int*);
    Get get=nullptr;
    int64_t size=0;
    std::string header;
    bool bind(const std::string& provider,const std::string& url,std::string token,int64_t bytes,Get transport){
        if(provider!="plex" || !transport || bytes<=0 || bytes>(INT64_C(1)<<43) ||
           url.compare(0,8,"https://") || url.find_first_of("/?#",8)!=url.find("/library/parts/",8) ||
           url.find("/library/parts/",8)==std::string::npos || url.find_first_of("?#@\\\r\n")!=std::string::npos ||
           url.find("/../")!=std::string::npos || token.compare(0,14,"X-Plex-Token: "))return false;
        if(token.size()>=2 && token.compare(token.size()-2,2,"\r\n")==0)token.resize(token.size()-2);
        if(token.size()<=14 || token.size()>526 ||
           token.find_first_not_of("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._~-",14)!=std::string::npos)return false;
        header=std::move(token);get=transport;size=bytes;
        return true;
    }
};

class PrivatePart {
    AVIOContext *io=nullptr;
    const PartAccess& access;
    const std::string& url;
    AVIOInterruptCB interrupt;
    int64_t cursor=0,begin=0,end=0;
    char *data=nullptr;
    static int read(void *opaque,uint8_t *dest,int count){
        auto& s=*static_cast<PrivatePart*>(opaque);
        if(s.interrupt.callback && s.interrupt.callback(s.interrupt.opaque))return AVERROR_EXIT;
        if(s.cursor>=s.access.size)return AVERROR_EOF;
        if(!s.data || s.cursor<s.begin || s.cursor>=s.end){
            std::free(s.data);s.data=nullptr;
            s.begin=s.cursor;
            s.end=std::min<int64_t>(s.access.size,s.cursor+(2<<20));
            auto range="Range: bytes="+std::to_string(s.begin)+"-"+std::to_string(s.end-1);
            const char *headers[]={"X-Pleazyng-Private: 1",s.access.header.c_str(),range.c_str()};
            size_t size=0;int code=0;
            int rc=s.access.get(s.url.c_str(),headers,3,&s.data,&size,&code);
            if(rc || code!=206 || !s.data || size!=size_t(s.end-s.begin)){
                std::free(s.data);s.data=nullptr;
                return AVERROR(EIO);
            }
        }
        int bytes=int(std::min<int64_t>(count,s.end-s.cursor));
        std::memcpy(dest,s.data+(s.cursor-s.begin),bytes);
        s.cursor+=bytes;return bytes;
    }
    static int64_t seek(void *opaque,int64_t offset,int whence){
        auto& s=*static_cast<PrivatePart*>(opaque);
        whence&=~AVSEEK_FORCE;
        if(whence==AVSEEK_SIZE)return s.access.size;
        int64_t base=whence==SEEK_SET?0:whence==SEEK_CUR?s.cursor:whence==SEEK_END?s.access.size:-1;
        if(base<0 || offset < -base || offset>s.access.size-base)return AVERROR(EINVAL);
        return s.cursor=base+offset;
    }
public:
    PrivatePart(const PartAccess& key,const std::string& file,AVIOInterruptCB cb):access(key),url(file),interrupt(cb){}
    PrivatePart(const PrivatePart&)=delete;
    PrivatePart& operator=(const PrivatePart&)=delete;
    ~PrivatePart(){
        if(io){av_freep(&io->buffer);avio_context_free(&io);}
        std::free(data);
    }
    bool attach(AVFormatContext *fmt){
        constexpr int bufferSize=65536;
        auto buffer=static_cast<unsigned char*>(av_malloc(bufferSize));
        if(!buffer)return false;
        io=avio_alloc_context(buffer,bufferSize,0,this,read,nullptr,seek);
        if(!io){av_free(buffer);return false;}
        fmt->pb=io;
        fmt->flags|=AVFMT_FLAG_CUSTOM_IO;
        fmt->io_open=[](AVFormatContext*,AVIOContext**,const char*,int,AVDictionary**){return AVERROR(EACCES);};
        return true;
    }
};
}
