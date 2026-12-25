// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/anvil_gpu_layout.hpp"
#include "anvil_graph.hpp"
#include <cassert>
#include <cstdio>

using plzanvil::Layout;

static void check(const plz_spec& spec,int w,int h,size_t alignment){
    const auto layout=Layout::plan(spec,w,h,alignment);
    assert(layout.bytes);
    std::array<int,Layout::maxTensors> last{};
    for(int i=0;i<=spec.count;i++)last[i]=i;
    for(int i=0;i<spec.count;i++){
        const auto& l=spec.layers[i];
        last[l.src]=i+1;
        if(l.skip>=0)last[l.skip]=i+1;
    }
    last[spec.count]=spec.count+1;

    size_t peak=0;
    for(int i=0;i<=spec.count;i++){
        size_t liveBytes=0;
        const auto& a=layout.tensors[i];
        assert(a.offset%alignment==0 && a.offset+a.bytes()<=layout.bytes);
        for(int j=0;j<=i;j++){
            if(last[j]<i)continue;
            const auto& b=layout.tensors[j];
            liveBytes+=b.bytes();
            assert(i==j || a.offset+a.bytes()<=b.offset || b.offset+b.bytes()<=a.offset);
        }
        peak=std::max(peak,liveBytes);
    }
    assert(layout.bytes>=peak);
    if(w==3840 && h==2160 && alignment==256){
        constexpr size_t expected=1592524800;
        assert(peak==expected && layout.bytes==peak);
    }
}

int main(){
    for(const auto* spec:{&plz_s,&plz_m}){
        check(*spec,112,96,16);
        check(*spec,1920,1088,256);
        check(*spec,3840,2160,256);
        check(*spec,4096,2160,4096);
        assert(!Layout::plan(*spec,3840,2159,256).bytes);
        assert(!Layout::plan(*spec,3840,2160,0).bytes);
        assert(!Layout::plan(*spec,3840,2160,std::numeric_limits<size_t>::max()).bytes);
    }
    auto bad=plz_s.layers[0];
    bad.skip=1;
    const plz_spec invalid{&bad,1,plz_s.floats};
    assert(!Layout::plan(invalid,112,96,256).bytes);
    std::puts("ANVIL GPU layouts match the 4K liveness bound and preserve every live tensor");
}
