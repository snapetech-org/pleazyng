// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <algorithm>
#include <array>
#include <atomic>
#include <cstdint>
#include <mutex>

namespace plz {
// Two independent bounded 48 kHz stereo queues share the UI audio port.
// A decoder token names a source and a selection generation. Old callbacks
// cannot inject samples after switching away and back to the same source.
class PreviewAudio {
    struct Queue {
        std::array<int16_t,24000> samples{};
        size_t start=0,used=0;
        void put(const int16_t* pcm,size_t count){
            if(used+count>samples.size()){
                size_t drop=used+count-samples.size();
                start=(start+drop)%samples.size();used-=drop;
            }
            size_t pos=(start+used)%samples.size(),first=std::min(count,samples.size()-pos);
            std::copy_n(pcm,first,samples.begin()+pos);
            std::copy_n(pcm+first,count-first,samples.begin());
            used+=count;
        }
        int pop(){
            int v=samples[start++];
            if(start==samples.size())start=0;
            --used;return v;
        }
    } a,b;
    std::mutex guard;
    std::atomic<unsigned> selection{0};
    int primary=100,secondary=100;
public:
    void select(int index,int mix=-1,int gain=100,int mixGain=100){
        std::lock_guard<std::mutex> lock(guard);
        if(index<0 || index>=4)index=-1;
        if(index<0 || mix<0 || mix>=4 || index==mix)mix=-1;
        primary=std::clamp(gain,0,100);secondary=std::clamp(mixGain,0,100);
        unsigned next=(selection.load()&~63u)+64u;
        a.used=b.used=a.start=b.start=0;
        selection=next|unsigned(index+1)|(unsigned(mix+1)<<3);
    }
    void gains(int gain,int mixGain){
        std::lock_guard<std::mutex> lock(guard);
        primary=std::clamp(gain,0,100);secondary=std::clamp(mixGain,0,100);
    }
    unsigned token(int index)const{
        if(index<0 || index>=4)return 0;
        unsigned current=selection.load(),id=unsigned(index+1);
        if((current&7u)!=id && ((current>>3)&7u)!=id)return 0;
        return (current&~63u)|id;
    }
    void put(unsigned key,const int16_t* pcm,size_t count){
        if(!key || !pcm || !count || count>a.samples.size())return;
        std::lock_guard<std::mutex> lock(guard);
        const unsigned id=key&7u;
        if(!id || token(int(id)-1)!=key)return;
        ((selection.load()&7u)==id?a:b).put(pcm,count);
    }
    bool take(int16_t* out,size_t count){
        if(!out || !count || !(selection.load()&7u))return false;
        std::lock_guard<std::mutex> lock(guard);
        // One buffering or silent source must never stall the other.
        const bool first=a.used>=count,second=b.used>=count;
        if(!first && !second)return false;
        for(size_t i=0;i<count;i++){
            int sum=(first?a.pop()*primary:0)+(second?b.pop()*secondary:0);
            out[i]=int16_t(std::clamp(sum/100,-32768,32767));
        }
        return true;
    }
};
inline PreviewAudio previewAudio;
}
