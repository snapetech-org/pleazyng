// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <cstdint>

namespace plztv {
// One ring for each feed plus the foreground game. Use the same four-frame
// retirement interval as the AGC browser renderer. Count actual draws rather
// than source frames, because a slow source can repeat a texture many times.
class VideoTextures {
    struct Surface {
        uint32_t handle=0,version=0;
        int w=0,h=0,age=0;
    };
    struct Ring {Surface slot[4];int current=0,idle=0;bool primed=false;};
    Ring streams[5]{};
    template<class Host> static void release(Host& host,Ring& ring){
        for(auto& s:ring.slot)if(s.handle)host.release_texture(s.handle);
        ring=Ring{};
    }
public:
    bool current(uint32_t handle,uint64_t tag,int w,int h)const{
        unsigned i=(tag>>32)&0xffffu;
        if(!handle || i>=5)return false;
        const Ring &ring=streams[i];
        const Surface &s=ring.slot[ring.current];
        return s.handle==handle && s.version==uint32_t(tag) && s.w==w && s.h==h;
    }
    template<class Host> void clear(Host& host){
        for(auto& ring:streams)release(host,ring);
    }
    template<class Host> void tick(Host& host){
        for(auto& ring:streams){
            if(!ring.slot[ring.current].handle)continue;
            if(++ring.idle>4){release(host,ring);continue;}
            for(auto& s:ring.slot)if(s.age<4)++s.age;
        }
    }
    template<class Host> uint32_t upload(Host& host,const uint32_t* pixels,int w,int h,uint64_t tag){
        unsigned i=(tag>>32)&0xffffu;
        if(i>=5 || !pixels || w<1 || h<1 || w>4096 || h>2160)return 0;
        Ring& ring=streams[i];
        bool newTick=ring.idle>0;
        ring.idle=0;
        Surface& current=ring.slot[ring.current];
        if(current.handle && current.version==uint32_t(tag) && current.w==w && current.h==h){
            // Use the held UHD opening picture to reserve one spare per
            // display tick. Never overwrite a surface still in flight.
            if(newTick && i<4 && w*h>=3840*2160 && !ring.primed){
                ring.primed=true;
                for(auto& spare:ring.slot)if(!spare.handle){
                    auto id=host.create_texture(w,h,reinterpret_cast<const uint8_t*>(pixels));
                    if(id){
                        spare={id,uint32_t(tag),w,h,4};
                        ring.primed=false;
                    }
                    break;
                }
            }
            current.age=0;return current.handle;
        }
        for(int j=1;j<=4;j++){
            int next=(ring.current+j)%4;
            auto& s=ring.slot[next];
            if(s.handle && s.age<4)continue;
            auto bytes=reinterpret_cast<const uint8_t*>(pixels);
            if(!s.handle || s.w!=w || s.h!=h || !host.update_video(s.handle,w,h,bytes)){
                auto id=host.create_texture(w,h,bytes);
                if(!id)break;
                if(s.handle)host.release_texture(s.handle);
                s.handle=id;
            }
            s.w=w;s.h=h;s.age=0;s.version=uint32_t(tag);
            ring.current=next;
            return s.handle;
        }
        // A second render in the same tick may find every slot in flight.
        // Keep a coherent picture and retry instead of overwriting a live slot.
        current.age=0;
        return current.w==w && current.h==h?current.handle:0;
    }
};
}
