// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/anvil_gpu_layout.hpp"
#include "anvil_graph.hpp"
#include <cassert>
#include <cstdio>
#include <vector>

using plzanvil::Layout;

static void check(const plz_spec& spec,int w,int h,size_t alignment){
    const auto layout=Layout::plan(spec,w,h,alignment);
    assert(layout.bytes && layout.fused && layout.passes==spec.count-1);
    assert(layout.tensors[0].bytes()==size_t(w)*h*6*sizeof(float));
    assert(layout.tensors[spec.count].bytes()==size_t(w)*h*3*sizeof(float));
    const auto& input=layout.tensors[0];
    const auto& output=layout.tensors[spec.count];
    assert(input.offset+input.bytes()<=output.offset || output.offset+output.bytes()<=input.offset);
    const auto& conv=spec.layers[layout.passes-1];
    const auto pass=layout.dispatch(conv);
    assert(pass.tensors[2]==spec.count && (pass.params[2][3]&4));
    constexpr int format=PLZ_PAIR_709|PLZ_DELTA|PLZ_TEN;
    const auto packed=layout.dispatch(conv,format);
    assert(packed.groups[0]==(w+31)/32 && packed.groups[2]==h/2);
    assert(packed.params[2][3]==(pass.params[2][3]|format));
    assert((layout.dispatch(spec.layers[0],format).params[2][3]&format)==(PLZ_PAIR_709|PLZ_TEN));
    assert((layout.dispatch(spec.layers[1],format).params[2][3]&format)==0);
    assert(pass.groups[1]==1 && pass.params[1][2]==16);
    assert(spec.layers[spec.count-1].weights==conv.weights+580*4);
    std::array<int,Layout::maxTensors> last{};
    for(int i=0;i<=spec.count;i++)last[i]=i;
    for(int i=0;i<spec.count;i++){
        const auto& l=spec.layers[i];
        if(i<layout.passes){
            const auto step=layout.dispatch(l);
            const bool tile=l.k==3 && l.stride==1 && l.ic>=16 && i<spec.count-2;
            assert(bool(step.params[2][3]&8)==tile);
            assert(step.params[2][2]==layout.weightOffset[l.dst]);
            assert(step.groups[0]==(tile?(w/l.w+31)/32:(w/l.w+63)/64));
            assert(step.groups[1]==(l.oc+15)/16);
            assert(step.groups[2]==(tile?(h/l.h+1)/2:h/l.h));
        }
        last[l.src]=i+1;
        if(l.skip>=0)last[l.skip]=i+1;
    }
    last[conv.src]=last[conv.skip]=spec.count;
    last[spec.count]=spec.count+1;

    size_t peak=0;
    for(int i=0;i<=spec.count;i++){
        if(i==layout.passes)continue; // Workgroup-local intermediate.
        size_t liveBytes=0;
        const auto& a=layout.tensors[i];
        assert(a.offset%alignment==0 && a.offset+a.bytes()<=layout.bytes);
        for(int j=0;j<=i;j++){
            if(j==layout.passes || last[j]<i)continue;
            const auto& b=layout.tensors[j];
            liveBytes+=b.bytes();
            assert(i==j || a.offset+a.bytes()<=b.offset || b.offset+b.bytes()<=a.offset);
        }
        peak=std::max(peak,liveBytes);
    }
    assert(layout.bytes>=peak);
    if(spec.count!=plz_l.count && w==3840 && h==2160 && alignment==256){
        constexpr size_t expected=1592524800;
        assert(peak==expected && layout.bytes==peak);
    }
}

static void checkPacking(const plz_spec& spec){
    const auto layout=Layout::plan(spec,112,96,16);
    assert(layout.modelBytes%16==0 && layout.modelBytes>sizeof(float)*spec.floats);
    std::vector<float> src(spec.floats),packed(layout.modelBytes/sizeof(float)+1,-1.f);
    // A unit impulse maps to the outer product of two columns of G.
    constexpr float G[4][3]={{1,0,0},{.5f,.5f,.5f},{.5f,-.5f,.5f},{0,0,1}};
    for(int i=0;i<spec.count;i++){
        const auto& l=spec.layers[i];
        for(int o=0;o<l.oc;o++){
            src[l.weights+o]=float(i*100+o);
            for(int c=0;c<l.ic;c++){
                int tap=(c+o+i)%(l.k*l.k);
                int index=l.k==1?o*l.ic+c:((o/16*l.k*l.k+tap)*l.ic+c)*16+o%16;
                src[l.weights+l.oc+index]=float(1+o*l.ic+c);
            }
        }
    }
    layout.packWeights(spec,src.data(),packed.data());
    size_t offset=0;
    for(int i=0;i<spec.count;i++){
        const auto& l=spec.layers[i];
        const size_t sourceCount=size_t(l.oc)*(size_t(1)+size_t(l.ic)*size_t(l.k)*size_t(l.k));
        assert(size_t(layout.weightOffset[l.dst])==offset);
        const float* data=packed.data()+offset;
        const float* raw=src.data()+l.weights;
        if(!layout.winograd[l.dst]){
            assert(std::equal(raw,raw+sourceCount,data));
            offset+=sourceCount;
            continue;
        }
        assert(std::equal(raw,raw+l.oc,data));
        data+=l.oc;
        for(int o=0;o<l.oc;o++)for(int c=0;c<l.ic;c++){
            int tap=(c+o+i)%9;
            for(int x=0;x<4;x++)for(int y=0;y<4;y++){
                int index=(((o/16*(l.ic/4)+c/4)*16+x*4+y)*4+c%4)*16+o%16;
                assert(data[index]==(1+o*l.ic+c)*G[x][tap%3]*G[y][tap/3]);
            }
        }
        offset+=size_t(l.oc)*(size_t(1)+size_t(16)*size_t(l.ic));
    }
    assert(offset+2==packed.size() && packed[offset]==0 && packed.back()==-1);
}

int main(){
    for(const auto* spec:{&plz_s,&plz_m,&plz_l}){
        checkPacking(*spec);
        std::array<plz_layer,Layout::maxTensors> layers{};
        std::copy_n(spec->layers,spec->count,layers.begin());
        const plz_spec shifted{layers.data(),spec->count,spec->floats};
        assert(layers[spec->count-1].k==1);
        // Changing the packed coefficients must restore separate passes.
        layers[spec->count-1].weights-=4;
        const auto separate=Layout::plan(shifted,112,96,16);
        assert(separate.bytes && !separate.fused && separate.passes==spec->count);
        layers[spec->count-1].weights+=3;
        assert(!Layout::plan(shifted,112,96,16).bytes);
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
    bad=plz_s.layers[0];
    bad.stride=bad.w=bad.h=2;
    assert(!Layout::plan(invalid,112,96,256).bytes);
    std::puts("ANVIL GPU layouts match the 4K liveness bound and preserve every live tensor");
}
