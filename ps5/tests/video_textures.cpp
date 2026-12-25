// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/video_textures.hpp"
#include <cassert>
#include <map>

struct Host {
    unsigned made=0,updates=0;
    int time=0;
    std::map<unsigned,int> drawn;
    unsigned create_texture(int,int,const uint8_t*){drawn[++made]=time-4;return made;}
    void release_texture(unsigned id){assert(drawn.erase(id)==1);}
    bool update_video(unsigned id,int,int,const uint8_t*){
        assert(time-drawn.at(id)>=4);++updates;return true;
    }
};
int main(){
    plztv::VideoTextures video;
    Host host;
    uint32_t pixel=0;
    auto draw=[&](unsigned feed,int w,int h,unsigned frame){
        uint64_t tag=0xf1ee000000000000ULL|(uint64_t(feed)<<32)|frame;
        unsigned id=video.upload(host,&pixel,w,h,tag);
        assert(video.current(id,tag,w,h));
        assert(id && id==video.upload(host,&pixel,w,h,tag));
        host.drawn[id]=host.time;return id;
    };
    for(;host.time<120;host.time++){
        for(int i=0;i<5;i++)draw(i,3840,2160,host.time/(i+1));
        video.tick(host);
    }
    assert(host.made==20 && host.updates>200);
    draw(0,1920,1080,120);
    uint64_t retry=0xf1ee000000000000ULL|121;
    auto held=video.upload(host,&pixel,1920,1080,retry);
    assert(held && !video.current(held,retry,1920,1080));
    ++host.time;video.tick(host);
    draw(0,1920,1080,121);
    assert(host.made==22);
    for(int i=0;i<5;i++)video.tick(host);
    assert(host.drawn.empty());
    draw(2,3840,2160,1);video.clear(host);assert(host.drawn.empty());
}
