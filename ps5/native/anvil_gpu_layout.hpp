// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "anvil_spec.h"
#include "anvil_compute.h"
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
    // Two adjacent six-channel input pixels fill exactly three vec4s.
    // Hidden channels are multiples of 16 and final RGB uses three spans
    // per parity. None of the accepted shapes needs channel padding.
    size_t bytes()const{return size_t(w)*h*channels*sizeof(float);}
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

    // GPU weights are packed once per model. Keep the disk layout intact
    // for CPU fallback. The final RGB projection loads a padded vec4.
    size_t modelFloats=0;
    std::array<int,maxTensors> weightOffset{};
    std::array<bool,maxTensors> winograd{};
    size_t modelBytes=0;

    // F(2x2, 3x3) uses G g G^T. Within each output block, group four
    // inputs together and store all 16 transform positions column first.
    void packWeights(const plz_spec& graph,const float* src,float* out)const{
        for(int i=0;i<graph.count;i++){
            const auto& l=graph.layers[i];
            const float* filter=src+l.weights;
            float* dst=out+weightOffset[l.dst];
            if(!winograd[l.dst]){
                const size_t kernel=size_t(l.k)*size_t(l.k);
                const size_t count=size_t(l.oc)*(size_t(1)+kernel*size_t(l.ic));
                std::copy_n(filter,count,dst);
                continue;
            }
            std::copy_n(filter,l.oc,dst);
            filter+=l.oc;
            dst+=l.oc;
            auto transform=[](float a,float b,float c,float* v){
                v[0]=a;
                v[1]=(a+b+c)*0.5f;
                v[2]=(a-b+c)*0.5f;
                v[3]=c;
            };
            for(int block=0;block<l.oc/16;block++)for(int ic=0;ic<l.ic;ic++)for(int o=0;o<16;o++){
                const int stride=l.ic*16;
                const float* g=filter+block*9*stride+ic*16+o;
                float rows[3][4];
                for(int y=0;y<3;y++)
                    transform(g[3*y*stride],g[(3*y+1)*stride],g[(3*y+2)*stride],rows[y]);
                for(int x=0;x<4;x++){
                    float col[4];
                    transform(rows[0][x],rows[1][x],rows[2][x],col);
                    for(int y=0;y<4;y++){
                        int pos=(block*l.ic+ic/4*4)*16+(x*4+y)*4+ic%4;
                        dst[pos*16+o]=col[y];
                    }
                }
            }
        }
        std::fill(out+modelFloats,
                  out+modelBytes/sizeof(float),0.f);
    }

    int passes=0;
    bool fused=false;
    Dispatch dispatch(const plz_layer& layer,int format=0)const{
        const auto& src=tensors[layer.src];
        const auto& dst=tensors[layer.dst];
        // The final convolution still uses its 16-channel shape for the
        // residual. Compact output groups two rows for 4:2:0 chroma.
        const bool project=fused && layer.dst==passes;
        const bool tile=winograd[layer.dst];
        const bool delta=project && (format&PLZ_DELTA);
        const int flags=delta?format:(layer.dst==1?format&(PLZ_PAIR_601|PLZ_PAIR_709|PLZ_FULL|PLZ_TEN):0);
        const bool twoRows=tile || delta;
        return {{layer.src,layer.skip>=0?layer.skip:layer.src,layer.dst+int(project)},
                // Schedule the channel blocks of each row together so they
                // can reuse source samples before the next row is read.
                {twoRows?(dst.w+31)/32:(dst.w+63)/64,(dst.channels+15)/16,twoRows?(dst.h+1)/2:dst.h},
                {{{src.w,src.h,src.channels,src.blocks()},
                  {dst.w,dst.h,dst.channels,dst.blocks()},
                  {layer.k,layer.stride,weightOffset[layer.dst],flags|(tile?8:0)|(layer.skip>=0?1:0)|(layer.relu?2:0)|(project?4:0)}}}};
    }

    // A layer reads both input ranges until its destination is written.
    // Even a tensor at its last consumer cannot alias that destination.
    static Layout plan(const plz_spec& graph,int width,int height,size_t alignment,bool fuseProjection=true){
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
                // Only the terminal projection writes planar RGB. The parity
                // split needs an even row width and no interleaved skip.
                if(i!=graph.count || (dst.w&1) || l.skip>=0 || l.stride!=1 || l.oc!=3 ||
                   l.ic%4 || l.weights%4 || dst.w!=src.w || dst.h!=src.h) return {};
            }else{
                if((l.k!=2 && l.k!=3) || l.oc%16 || l.weights%4) return {};
                if(l.k==2){
                    if(l.stride!=2 || l.ic%4 || dst.w!=src.w*2 || dst.h!=src.h*2) return {};
                }else if(l.ic%16 && !(l.ic==6 && l.stride==1)){
                    // The initial RGB pair has a dedicated kernel. All other
                    // 3x3 passes read weights in complete 16-channel tiles.
                    return {};
                }else if((l.stride!=1 && l.stride!=2) || dst.w*l.stride!=src.w || dst.h*l.stride!=src.h){
                    return {};
                }
            }
            if(size_t(l.weights)+l.oc+size_t(l.k)*l.k*l.ic*l.oc>size_t(graph.floats))return {};
            // Preserve the original filters in the first and final layers,
            // including the combined convolution and RGB projection.
            bool tile=l.k==3 && l.stride==1 && l.ic>=16 && i<graph.count-1;
            layout.winograd[i]=tile;
            const size_t kernel=size_t(l.k)*size_t(l.k);
            const size_t inputWeights=tile?size_t(16)*size_t(l.ic):kernel*size_t(l.ic);
            const size_t count=size_t(l.oc)*(size_t(1)+inputWeights);
            if(layout.modelBytes/sizeof(float)>size_t(std::numeric_limits<int>::max()) ||
               count>std::numeric_limits<size_t>::max()-3)return {};
            const size_t paddedCount=(count+3)&~size_t(3);
            if(paddedCount>std::numeric_limits<size_t>::max()/sizeof(float))return {};
            const size_t paddedBytes=paddedCount*sizeof(float);
            if(paddedBytes>std::numeric_limits<size_t>::max()-layout.modelBytes)return {};
            layout.weightOffset[i]=int(layout.modelBytes/sizeof(float));
            layout.modelFloats=layout.modelBytes/sizeof(float)+count;
            layout.modelBytes+=paddedBytes;
            last[i]=i;
            last[l.src]=i;
            if(l.skip>=0){
                const Tensor& skip=layout.tensors[l.skip];
                if(skip.w!=dst.w || skip.h!=dst.h || skip.channels!=dst.channels) return {};
                last[l.skip]=i;
            }
            order[i]=i;
        }
        layout.passes=graph.count;
        if(fuseProjection && graph.count>=2){
            const auto& conv=graph.layers[graph.count-2];
            const auto& rgb=graph.layers[graph.count-1];
            if(conv.k==3 && conv.stride==1 && conv.ic==16 && conv.oc==16 &&
               rgb.k==1 && rgb.src==conv.dst && rgb.skip<0 && !rgb.relu &&
               rgb.weights==conv.weights+16+9*16*16){
                layout.fused=true;
                --layout.passes;
                // Keep both inputs live through the write of the final RGB
                // tensor. The intermediate is only held in shared memory.
                last[conv.src]=graph.count;
                if(conv.skip>=0)last[conv.skip]=graph.count;
            }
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
            if(layout.fused && id==layout.passes)continue;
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
            // Keep equal offsets in placement order. At most 49 tensors
            // are live in the plan, so shift directly in the bounded array.
            if(count>=maxTensors)return {};
            int insert=count;
            while(insert>0 && layout.tensors[placed[insert-1]].offset>offset){
                placed[insert]=placed[insert-1];
                --insert;
            }
            placed[insert]=id;
            ++count;
        }
        // The frame buffer input and final RGB output use different host
        // ownership transitions. Keep them disjoint even when the graph's
        // neural tensors would otherwise allow the terminal result to reuse
        // the input allocation after the first layer has consumed it.
        Tensor& input=layout.tensors[0];
        Tensor& output=layout.tensors[graph.count];
        if(input.offset<output.offset+output.bytes() && output.offset<input.offset+input.bytes()){
            size_t offset=layout.bytes;
            const size_t remainder=offset%alignment;
            if(remainder){
                if(offset>std::numeric_limits<size_t>::max()-(alignment-remainder))return {};
                offset+=alignment-remainder;
            }
            if(offset>std::numeric_limits<size_t>::max()-output.bytes())return {};
            output.offset=offset;
            layout.bytes=offset+output.bytes();
        }
        return layout;
    }
};
} // namespace plzanvil
