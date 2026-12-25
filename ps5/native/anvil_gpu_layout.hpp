// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "anvil_spec.h"
#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <limits>

namespace plzanvil {
struct Tensor {
    int w=0,h=0,channels=0;
    size_t offset=0;
    int blocks()const{return (channels+3)/4;}
    size_t bytes()const{return size_t(w)*h*blocks()*4*sizeof(float);}
};

struct Dispatch {
    // The shader binds these tensors at bindings 0, 2 and 3.
    std::array<int,3> tensors;
    std::array<int,3> groups;
    std::array<std::array<int32_t,4>,3> params; // 48-byte gfx1013 push block.
};
static_assert(sizeof(Dispatch::params)==48);

struct Layout {
    static constexpr int maxTensors=49;
    std::array<Tensor,maxTensors> tensors{};
    size_t bytes=0;

    Dispatch dispatch(const plz_layer& layer)const{
        const auto& src=tensors[layer.src];
        const auto& dst=tensors[layer.dst];
        return {{layer.src,layer.skip>=0?layer.skip:layer.src,layer.dst},
                {(dst.w+63)/64,dst.h,(dst.channels+15)/16},
                {{{src.w,src.h,src.channels,src.blocks()},
                  {dst.w,dst.h,dst.channels,dst.blocks()},
                  {layer.k,layer.stride,layer.weights,(layer.skip>=0?1:0)|(layer.relu?2:0)}}}};
    }

    // A layer reads both input ranges until its destination is written.
    // Even a tensor at its last consumer cannot alias that destination.
    static Layout plan(const plz_spec& graph,int width,int height,size_t alignment){
        if(!graph.layers || graph.count<1 || graph.count>=maxTensors || graph.floats<1 ||
           width<16 || width>4096 || height<16 || height>2160 || ((width|height)&15) || !alignment)
            return {};
        Layout layout;
        layout.tensors[0]={width,height,6};
        std::array<int,maxTensors> last{},order{};
        for(int i=1;i<=graph.count;i++){
            const auto& l=graph.layers[i-1];
            if(l.dst!=i || l.src<0 || l.src>=i || l.skip< -1 || l.skip>=i ||
               l.w<1 || l.h<1 || width%l.w || height%l.h ||
               l.oc<1 || l.oc>96 || l.weights<0) return {};
            const Tensor& src=layout.tensors[l.src];
            Tensor& dst=layout.tensors[i];
            dst={width/l.w,height/l.h,l.oc};
            if(l.ic!=src.channels) return {};
            if(l.k==1){
                if(l.stride!=1 || l.oc!=3 || dst.w!=src.w || dst.h!=src.h) return {};
            }else{
                if((l.k!=2 && l.k!=3) || l.oc%16 || l.weights%4) return {};
                if(l.k==2){
                    if(l.stride!=2 || l.ic%4 || dst.w!=src.w*2 || dst.h!=src.h*2) return {};
                }else if((l.stride!=1 && l.stride!=2) || dst.w*l.stride!=src.w || dst.h*l.stride!=src.h){
                    return {};
                }
            }
            if(size_t(l.weights)+l.oc+size_t(l.k)*l.k*l.ic*l.oc>size_t(graph.floats))return {};
            last[i]=i;
            last[l.src]=i;
            if(l.skip>=0){
                const Tensor& skip=layout.tensors[l.skip];
                if(skip.w!=dst.w || skip.h!=dst.h || skip.channels!=dst.channels) return {};
                last[l.skip]=i;
            }
            order[i]=i;
        }
        last[graph.count]=graph.count+1; // The readback happens after the final dispatch.
        // Allocate the largest ranges first. Small tensors can fill the
        // gaps around long-lived inputs and skip edges.
        std::sort(order.begin(),order.begin()+graph.count+1,[&](int a,int b){
            const size_t left=layout.tensors[a].bytes(),right=layout.tensors[b].bytes();
            return left==right?a<b:left>right;
        });
        std::array<int,maxTensors> placed{};
        int count=0;
        for(int step=0;step<=graph.count;step++){
            int id=order[step];
            Tensor& next=layout.tensors[id];
            size_t offset=0;
            for(int p=0;p<count;p++){
                const int prior=placed[p];
                if(last[prior]<id || last[id]<prior)continue;
                const Tensor& occupied=layout.tensors[prior];
                if(offset<=occupied.offset && next.bytes()<=occupied.offset-offset)break;
                offset=std::max(offset,occupied.offset+occupied.bytes());
                const size_t remainder=offset%alignment;
                if(remainder){
                    if(offset>std::numeric_limits<size_t>::max()-(alignment-remainder))return {};
                    offset+=alignment-remainder;
                }
            }
            if(offset>std::numeric_limits<size_t>::max()-next.bytes())return {};
            next.offset=offset;
            layout.bytes=std::max(layout.bytes,next.offset+next.bytes());
            auto after=std::upper_bound(placed.begin(),placed.begin()+count,id,[&](int a,int b){
                return layout.tensors[a].offset<layout.tensors[b].offset;
            });
            std::move_backward(after,placed.begin()+count,placed.begin()+count+1);
            *after=id;
            ++count;
        }
        return layout;
    }
};
} // namespace plzanvil
