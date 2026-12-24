// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the actual patched renderer. Mock only its hardware entry points.
#include "hui_agc_batch.hpp"
#include "evo_agc_runtime.h"
#include "evo_agc_writer.h"
#include "evo_boot_log.h"
#include "evo_direct_mem.h"
#include "../native/video_textures.hpp"
#include "../native/texture_copy.hpp"
#include "../native/multiview.hpp"
#include <cstdio>
#include <cassert>
#include <cstdlib>
#include <map>
#include <vector>

static std::map<void*,size_t> pool,dedicated;
static std::mutex mappingLock;
static uint64_t lastDescriptor;
static bool noPool=false,noMap=false,reject=false;
static size_t used=0;

void *evo_direct_mem_alloc_gpu(size_t bytes){
    if(noPool || used+bytes>EVO_DIRECT_MEM_POOL_BYTES)return nullptr;
    void *p=malloc(bytes);assert(p);
    used+=bytes;pool.emplace(p,bytes);return p;
}
void evo_direct_mem_free(void *p){
    used-=pool.at(p);pool.erase(p);free(p);
}
void *evo_direct_mem_map_gpu(size_t bytes,size_t *len,int64_t *phys){
    *len=0;*phys=0;
    if(noMap)return nullptr;
    constexpr size_t block=2u<<20;
    *len=(bytes+block-1)&~(block-1);
    *phys=100;
    void *p=std::aligned_alloc(block,*len);assert(p);
    std::lock_guard<std::mutex> guard(mappingLock);
    dedicated.emplace(p,*len);return p;
}
void evo_direct_mem_unmap_gpu(void *p,size_t bytes,int64_t phys){
    std::lock_guard<std::mutex> guard(mappingLock);
    assert(dedicated.at(p)==bytes && phys==100);
    dedicated.erase(p);free(p);
}
void evo_agc_runtime_cache_flush(const void*,size_t){}
void evo_agc_runtime_note_drop(int){}
void evo_boot_log(const char*,...){}
evo_agc_user_data_layout_t evo_agc_runtime_get_user_data_layout(int){
    evo_agc_user_data_layout_t ud{};ud.vs_count=1;return ud;
}
int evo_agc_build_tsharp_rgba8(uint32_t*,uint64_t addr,uint32_t w,uint32_t h,uint32_t pitch){
    assert(!(addr&255) && !(pitch&255) && pitch>=4*w && h);
    lastDescriptor=addr;
    return reject;
}
int evo_agc_build_tsharp_r8(uint32_t*,uint64_t,uint32_t,uint32_t,uint32_t){return 0;}
int evo_agc_build_ssharp(uint32_t*,int,int){return 0;}

struct Display : evo::hui_agc::AgcBatch {
    bool update_video(unsigned handle,int w,int h,const uint8_t* src){
        return update_texture(handle,0,0,w,h,src,4*w);
    }
};
// Four independent video/AAC decoders and actual RGBA uploads. This counts
// unique pictures sent to the renderer, not HDMI flips or physical scanout.
static void simultaneous(char** files,int cycles,bool stallUpload){
    using namespace std::chrono;
    Display host;
    assert(host.init());
    plztv::VideoTextures video;
    plz::Mosaic grid;
    assert(grid.open({files[0],files[1],files[2],files[3]}));
    unsigned last[4]={},submitted[4]={},gapFrame[4]={};
    auto start=steady_clock::now();
    auto first=start;
    bool pausedRenderer=false;
    steady_clock::time_point begin[4]={},end[4]={},stallUntil{};
    long long gap[4]={};
    for(;;){
        if(steady_clock::now()-start>=seconds(60+6*cycles)){
            for(int i=0;i<4;++i){
                auto s=grid.stats(i);
                std::fprintf(stderr,"Timed out on pane %d: %u submitted, %u decoded, %u expected; longest gap %lld ms\n",
                             i+1,s.submitted,s.decoded,144u*cycles,s.longestGap);
            }
            std::abort();
        }
        int done=0;
        assert(grid.visitChecked([&](int i,const uint32_t* pixels,int w,int h,int,int,int,int,
                              bool,bool,unsigned version,bool ended){
            if(ended)++done;
            if(!pixels)return false;
            assert(w==3840 && h==2160);
            assert((reinterpret_cast<uintptr_t>(pixels)&63)==0);
            if(stallUpload && i==0 && submitted[0]>=4){
                if(stallUntil==steady_clock::time_point{})stallUntil=steady_clock::now()+milliseconds(1020);
                if(steady_clock::now()<stallUntil)return false;
            }
            uint64_t tag=0xf1ee000000000000ULL|(uint64_t(i)<<32)|version;
            auto picture=plztv::PaneVisit::match(pixels,w,h);
            assert(picture);
            lastDescriptor=0;
            auto tex=video.upload(host,pixels,w,h,tag);
            assert(tex && video.current(tex,tag,w,h));
            if(first==start)first=steady_clock::now();
            if(last[i]!=version){
                assert(version>last[i]);
                assert(lastDescriptor==reinterpret_cast<uintptr_t>(pixels));
                auto now=steady_clock::now();
                // Exclude initial allocation and the shared pre-roll barrier.
                if(submitted[i]==1)begin[i]=now;
                if(submitted[i]>1){
                    auto elapsed=duration_cast<microseconds>(now-end[i]).count();
                    if(elapsed>gap[i]){gap[i]=elapsed;gapFrame[i]=version;}
                }
                end[i]=now;
                ++submitted[i];last[i]=version;
            }
            return true;
        }));
        host.end_frame();video.tick(host);
        if(done==4)break;
        // No callbacks on any pane, unlike a refused texture upload.
        if(stallUpload && !pausedRenderer && submitted[0]>=12){
            pausedRenderer=true;
            std::this_thread::sleep_for(milliseconds(310));
        }
        std::this_thread::sleep_for(milliseconds(2));
    }
    auto elapsed=duration_cast<milliseconds>(steady_clock::now()-first).count();
    std::printf("Four UHD panes, first upload to end %lld ms\n",(long long)elapsed);
    grid.close();
    bool complete=true,onTime=true;
    for(int i=0;i<4;++i){
        auto s=grid.stats(i);
        assert(s.width==3840 && s.height==2160 && s.decoded==144u*cycles);
        assert(s.direct==s.submitted);
        assert(s.submitted==submitted[i] && s.submitted>1 && s.submitted<=s.decoded);
        // A fresh grid starts at version one. End-of-stream must drain
        // the lookahead queue, even in the ordinary packaging test.
        assert(last[i]==s.decoded);
        std::printf("Multiview UHD pane %d: %u / %u unique pictures submitted, %u missed\n",
                    i+1,s.submitted,s.decoded,s.decoded-s.submitted);
        std::printf("Pane %d: second to final picture %.1f ms, longest gap %.1f ms at picture %u\n",i+1,
                    duration<double,std::milli>(end[i]-begin[i]).count(),gap[i]/1000.,gapFrame[i]);
        if(s.submitted>2)assert(s.span>0 && s.longestGap>0 && s.span>=s.longestGap);
        complete&=s.submitted==s.decoded;
        // Count buffered frames independently from presentation cadence.
        // 24 fps. Allow a single interval of end-to-end timing error.
        const double interval=1000./24;
        // Compare to the submitted media timeline. AAC padding at loop
        // boundaries can accumulate beyond one interval over five minutes.
        const double target=double(s.sourceSpan);
        const double nominal=(s.decoded-2)*interval;
        if(s.submitted==s.decoded)assert(std::abs(target-nominal)<=std::max(1.,nominal*.01));
        const double span=duration<double,std::milli>(end[i]-begin[i]).count();
        const bool timely=std::abs(span-target)<=interval && gap[i]/1000.<=interval*2;
        onTime&=timely;
        std::printf("Pane %d: %s (target %.1f ms, span error %+.1f ms)\n",
                    i+1,timely?"in time":"timing miss",target,span-target);
    }
    assert(dedicated.size()==16);
    video.clear(host);
    for(int i=0;i<4;++i)host.end_frame();
    host.release();
    assert(dedicated.empty() && pool.empty() && !used);
    std::fflush(stdout);
    if(stallUpload)assert(pausedRenderer && submitted[0]==144u*cycles && gap[0]>=980000);
    if(std::getenv("PLEAZYNG_REQUIRE_NO_DROPS"))assert(complete);
    // A deliberately blocked compositor qualifies recovery and order only.
    if(!stallUpload && std::getenv("PLEAZYNG_REQUIRE_REALTIME"))assert(complete && onTime);
}
#ifdef PLZ_NATIVE_PANE
extern "C" void pane_test_start(int);
extern "C" void pane_test_end(int);
extern "C" void pane_test_adapter(void);
static void hardwareRecovery(const char *file){
    using namespace std::chrono;
    pane_test_adapter();
    for(int failAfter:{0,3,200}){
        pane_test_start(failAfter);
        plz::Mosaic grid;
        assert(grid.open({file},{},false,{},true));
        auto start=steady_clock::now();
        bool ended=false;
        while(!ended){
            assert(steady_clock::now()-start<seconds(30));
            grid.visit([&](int,const uint32_t *frame,int w,int h,int,int,int,int,bool,bool,unsigned,bool done){
                if(frame)assert(w==3840 && h==2160);
                if(done){assert(frame);ended=true;}
            });
            std::this_thread::sleep_for(milliseconds(3));
        }
        auto s=grid.stats(0);
        assert(s.decoded==144 && s.nativeFrames==unsigned(std::min(144,failAfter)));
        assert(s.recovered==(failAfter<144) && grid.position(0)>5.8);
        grid.close();
        pane_test_end(failAfter>=144);
    }
}
#endif
// Hold a texture beyond the lifetime of its feed. The decoder cannot
// overwrite it, and a refused update cannot release the old descriptor.
static void mappingLifetime(Display& host,const uint8_t *fallback){
    using namespace plztv;
    constexpr int w=3840,h=2160;
    noMap=true;
    PanePool unavailable;
    assert(!unavailable.acquire(w,h));
    noMap=false;
    assert(!unavailable.acquire(w,h));
    assert(!unavailable.acquire(1920,1080) && !unavailable.acquire(w+1,h));
    unsigned id=0;
    uint8_t *original=nullptr;
    {
        PanePool decoder;
        auto first=decoder.acquire(w,h);
        assert(first && dedicated.size()==1);
        original=static_cast<uint8_t*>(first->data);
        original[0]=91;
        {
            PaneVisit visit(first);
            assert(!PaneVisit::match(original+1,w,h) && !PaneVisit::match(original,w,h-1));
            id=host.create_texture(w,h,original);
            assert(id && visit.direct() && lastDescriptor==reinterpret_cast<uintptr_t>(original));
        }
        assert(!PaneVisit::match(original,w,h));
        first.reset();
        auto next=decoder.acquire(w,h);
        assert(next && next->data!=original);
        assert(!host.update_video(id,w,h,fallback) && original[0]==91);
        {
            PaneVisit visit(next);
            reject=true;
            assert(!host.update_video(id,w,h,static_cast<uint8_t*>(next->data)));
            assert(!visit.direct());
            reject=false;
        }
        next.reset();
        assert(decoder.acquire(w,h)->data!=original && original[0]==91);
        // Exercise the bounded pool under pressure from retained readers.
        std::array<PaneLease,9> held;
        for(auto& picture:held){
            picture=decoder.acquire(w,h);
            assert(picture && picture->data!=original);
        }
        assert(!decoder.acquire(w,h));
        auto spare=held.back()->data;
        held.back().reset();
        assert(decoder.acquire(w,h)->data==spare);
    }
    assert(dedicated.size()==1 && original[0]==91);
    host.release_texture(id);
    for(int i=0;i<3;++i)host.end_frame();
    assert(dedicated.size()==1 && original[0]==91);
    host.end_frame();
    assert(dedicated.empty());
    puts("UHD decoder mappings survive rejection and deferred texture release");
}

int main(int argc,char** argv){
#ifdef PLZ_NATIVE_PANE
    if(argc==2){hardwareRecovery(argv[1]);return 0;}
#endif
    if(argc>=5 && argc<=7){
        int cycles=argc>=6?std::atoi(argv[5]):1;
        const bool stallUpload=argc==7;
        assert(cycles>=1 && cycles<=100);
        assert(!stallUpload || std::string(argv[6])=="stall");
        simultaneous(argv+1,cycles,stallUpload);return 0;
    }
    assert(argc==1);
    {
        constexpr size_t bytes=3840u*2160*4;
        std::vector<uint8_t> src(bytes+2);
        for(size_t i=0;i<src.size();++i)src[i]=uint8_t(i*37+(i>>13));
        auto *dst=static_cast<uint8_t*>(std::aligned_alloc(64,bytes+128));
        assert(dst);
        for(unsigned offset:{0u,1u}){
            std::memset(dst,0xa5,bytes+128);
            plztv::copyTexture(dst+64+offset,src.data()+1,bytes);
            assert(!std::memcmp(dst+64+offset,src.data()+1,bytes));
            assert(dst[63+offset]==0xa5 && dst[64+offset+bytes]==0xa5);
        }
        std::free(dst);
    }
    Display host;
    assert(host.init());
    size_t initial=used;
    std::vector<uint32_t> pixels(3840*2160,0xaa001122);
    auto *rgba=reinterpret_cast<uint8_t*>(pixels.data());
    mappingLifetime(host,rgba);
    plztv::VideoTextures video;
    for(int t=0;t<10;t++){
        for(unsigned i=0;i<4;i++){
            uint64_t tag=0xf1ee000000000000ULL|(uint64_t(i)<<32)|t;
            assert(video.upload(host,pixels.data(),1920,1080,tag));
        }
        host.end_frame();video.tick(host);
    }
    assert(dedicated.size()==16 && used==initial);
    video.clear(host);
    for(int i=0;i<3;i++)host.end_frame();
    assert(dedicated.size()==16);
    host.end_frame();assert(dedicated.empty());
    reject=true;
    assert(!host.create_texture(3840,2160,rgba) && dedicated.empty());
    reject=false;noMap=true;
    assert(host.create_texture(1920,1080,rgba) && used>initial);
    noPool=true;
    assert(!host.create_texture(1920,1080,rgba));
    noMap=false;
    assert(host.create_texture(640,480,rgba) && dedicated.size()==1);
    assert(host.create_texture(3840,2160,rgba) && dedicated.size()==2);
    host.release();
    assert(dedicated.empty() && pool.empty() && !used);
}
