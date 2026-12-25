// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <array>
#include <cstdint>
#include <memory>
#include "evo_direct_mem.h"

namespace plztv {
// Published pictures and texture descriptors share the same mapping. The
// deleter runs only after both the feed and the last GPU slot release it.
struct PaneSurface {
    // libswscale may write a SIMD tail beyond the last visible pixel.
    static constexpr size_t padding=128;
    void *data=nullptr;
    size_t length=0;
    int64_t physical=0;
    int width,height;
    PaneSurface(int w,int h):width(w),height(h){
        data=evo_direct_mem_map_gpu(size_t(w)*h*4+padding,&length,&physical);
    }
    PaneSurface(const PaneSurface&)=delete;
    PaneSurface& operator=(const PaneSurface&)=delete;
    ~PaneSurface(){if(data)evo_direct_mem_unmap_gpu(data,length,physical);}
};
using PaneLease=std::shared_ptr<PaneSurface>;

// Only the decoder acquires writable surfaces. No weak references or
// external lookup can reacquire a mapping once the pool is its sole owner.
class PanePool {
    // Four queued, four GPU slots, the current picture and one writer.
    std::array<PaneLease,10> slots{};
    int retry=0;
public:
    PaneLease acquire(int w,int h){
        if(w<1 || w>4096 || h<1 || h>2160 || w%64 || w*h<3840*2160)return {};
        PaneLease *vacant=nullptr;
        for(auto& slot:slots){
            if(slot && slot.use_count()==1){
                if(slot->width==w && slot->height==h)return slot;
                slot.reset();
            }
            if(!slot && !vacant)vacant=&slot;
        }
        if(!vacant)return {};
        if(retry){--retry;return {};}
        auto surface=std::make_shared<PaneSurface>(w,h);
        if(!surface->data || surface->length<size_t(w)*h*4+PaneSurface::padding ||
           (reinterpret_cast<uintptr_t>(surface->data)&255)){
            retry=24;
            return {};
        }
        *vacant=surface;
        return surface;
    }
};

// The synchronous paint call crosses the player C callback boundary. Only
// the exact pointer and dimensions offered by this visit may be imported.
class PaneVisit {
    inline static thread_local PaneVisit *current=nullptr;
    PaneVisit *previous;
    PaneLease picture;
    bool imported=false;
public:
    explicit PaneVisit(const PaneLease& lease):previous(current),picture(lease){current=this;}
    PaneVisit(const PaneVisit&)=delete;
    PaneVisit& operator=(const PaneVisit&)=delete;
    ~PaneVisit(){current=previous;}
    bool direct()const{return imported;}
    static void confirm(const PaneLease& lease){
        if(current && lease && current->picture==lease)current->imported=true;
    }
    static PaneLease match(const void *data,int w,int h){
        if(!current || !current->picture)return {};
        const auto& p=current->picture;
        return p->data==data && p->width==w && p->height==h?p:PaneLease{};
    }
};
}
