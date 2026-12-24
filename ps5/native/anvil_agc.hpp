// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "anvil_gpu_layout.hpp"
#include <openagc/runtime.h>

namespace plzanvil {
// Record one graph on a fresh compute command buffer. The caller uploads
// input and weights before recording, retains the pipeline and both buffers
// through the submission fence, and resets the command buffer on failure.
// Use reuse only after a completed submission with identical buffers,
// dimensions and model. The host owns input and output between frames.
// Weights and intermediate storage stay on the compute queue.
inline int32_t recordGraph(AgcCommandBuffer cmd,AgcComputePipeline pipeline,
                           AgcBuffer model,AgcBuffer arena,const plz_spec& spec,
                           int width,int height,bool reuse){
    const auto layout=Layout::plan(spec,width,height,256);
    if(!layout.bytes || !cmd || !pipeline || !model || !arena || model==arena)
        return AGC_ERROR_INVALID_ARGUMENT;
    const auto& input=layout.tensors[0];
    const auto& output=layout.tensors[spec.count];
    if(input.offset<output.offset+output.bytes() && output.offset<input.offset+input.bytes())
        return AGC_ERROR_INVALID_ARGUMENT;
    const size_t modelBytes=size_t(spec.floats)*sizeof(float);
#define PLZ_AGC_TRY(call) do { const int32_t code=(call); if(code!=AGC_OK)return code; } while(0)
    PLZ_AGC_TRY(agcBeginCommandBuffer(cmd));
    PLZ_AGC_TRY(agcCmdBindComputePipeline(cmd,pipeline));
    auto transition=[&](AgcBuffer buffer,size_t offset,size_t size,AgcResourceUsage from,AgcResourceUsage to){
        AgcResourceTransition t=AGC_RESOURCE_TRANSITION_INIT;
        t.resource_type=kAgcResourceTypeBuffer;t.buffer=buffer;
        t.buffer_offset=offset;t.buffer_size=size;
        t.before=from;t.after=to;
        auto owner=[](AgcResourceUsage usage){
            return usage==kAgcResourceUsageUndefined || usage==kAgcResourceUsageHostRead ||
                   usage==kAgcResourceUsageHostWrite?kAgcResourceOwnerHost:kAgcResourceOwnerCompute;
        };
        t.before_owner=owner(from);
        t.after_owner=owner(to);
        return agcCmdTransitionResources(cmd,1,&t);
    };
    if(reuse){
        PLZ_AGC_TRY(transition(arena,input.offset,input.bytes(),kAgcResourceUsageHostWrite,kAgcResourceUsageShaderRead));
        PLZ_AGC_TRY(transition(arena,output.offset,output.bytes(),kAgcResourceUsageHostRead,kAgcResourceUsageShaderRead));
    }else{
        PLZ_AGC_TRY(transition(model,0,modelBytes,kAgcResourceUsageUndefined,kAgcResourceUsageShaderRead));
        PLZ_AGC_TRY(transition(arena,0,layout.bytes,kAgcResourceUsageUndefined,kAgcResourceUsageShaderRead));
    }
    for(int i=0;i<spec.count;i++){
        const auto pass=layout.dispatch(spec.layers[i]);
        const auto& out=layout.tensors[pass.tensors[2]];
        PLZ_AGC_TRY(transition(arena,out.offset,out.bytes(),kAgcResourceUsageShaderRead,kAgcResourceUsageShaderWrite));
        AgcDescriptorWrite writes[4];
        for(int j=0;j<4;j++){
            AgcDescriptorWrite binding=AGC_DESCRIPTOR_WRITE_INIT;
            binding.binding=j;binding.type=AGC_SHADER_DESCRIPTOR_STORAGE_BUFFER;
            if(j==1){
                binding.buffer=model;binding.buffer_range=modelBytes;
            }else{
                const auto& tensor=layout.tensors[pass.tensors[j?j-1:0]];
                binding.buffer=arena;binding.buffer_offset=tensor.offset;binding.buffer_range=tensor.bytes();
            }
            writes[j]=binding;
        }
        PLZ_AGC_TRY(agcCmdBindDescriptors(cmd,4,writes));
        PLZ_AGC_TRY(agcCmdPushConstants(cmd,1u<<kAgcShaderStageCs,0,sizeof(pass.params),pass.params.data()));
        PLZ_AGC_TRY(agcCmdDispatch(cmd,pass.groups[0],pass.groups[1],pass.groups[2]));
        PLZ_AGC_TRY(transition(arena,out.offset,out.bytes(),kAgcResourceUsageShaderWrite,
                   i+1==spec.count?kAgcResourceUsageHostRead:kAgcResourceUsageShaderRead));
    }
    PLZ_AGC_TRY(transition(arena,input.offset,input.bytes(),kAgcResourceUsageShaderRead,kAgcResourceUsageHostWrite));
    PLZ_AGC_TRY(agcEndCommandBuffer(cmd));
#undef PLZ_AGC_TRY
    return AGC_OK;
}

// Single-owner compute submission. Handles and graph storage are borrowed
// through drain(). A missed frame is retired without copying its correction.
// Never recycle a command buffer or overwrite an input while the GPU owns it.
class GraphQueue {
    AgcQueue queue;
    AgcCommandBuffer cmd;
    AgcComputePipeline pipeline;
    AgcBuffer model,arena;
    AgcFence fence;
    const plz_spec& spec;
    const int w,h;
    const Layout layout;
    bool busy=false,reuse=false,failed=false,late=false;
    int32_t fail(int32_t code){failed=true;return code;}
    int32_t retire(float *dst,uint64_t timeoutNs){
        if(!busy)return AGC_ERROR_INVALID_STATE;
        int32_t code=agcWaitFence(fence,timeoutNs);
        if(code!=AGC_OK){
            late=true;
            return code;
        }
        busy=false;
        const auto& out=layout.tensors[spec.count];
        if(dst && (code=agcReadBuffer(arena,out.offset,dst,out.bytes()))!=AGC_OK)return fail(code);
        if((code=agcResetCommandBuffer(cmd))!=AGC_OK)return fail(code);
        if((code=agcResetFence(fence))!=AGC_OK)return fail(code);
        reuse=true;
        late=false;
        return AGC_OK;
    }
public:
    GraphQueue(AgcQueue q,AgcCommandBuffer c,AgcComputePipeline p,AgcBuffer weights,AgcBuffer storage,
               AgcFence f,const plz_spec& graph,int width,int height)
        :queue(q),cmd(c),pipeline(p),model(weights),arena(storage),fence(f),spec(graph),
         w(width),h(height),layout(Layout::plan(graph,width,height,256)){}
    GraphQueue(const GraphQueue&)=delete;
    GraphQueue& operator=(const GraphQueue&)=delete;
    bool inFlight()const{return busy;}
    int32_t submit(const float *src,size_t bytes){
        if(busy)return AGC_ERROR_BUSY;
        if(failed)return AGC_ERROR_INVALID_STATE;
        const auto& in=layout.tensors[0];
        if(!queue || !fence || !cmd || !pipeline || !model || !arena || model==arena ||
           !layout.bytes || !src || bytes!=in.bytes())return AGC_ERROR_INVALID_ARGUMENT;
        int32_t code=agcWriteBuffer(arena,in.offset,src,bytes);
        if(code!=AGC_OK)return fail(code);
        code=recordGraph(cmd,pipeline,model,arena,spec,w,h,reuse);
        if(code!=AGC_OK)return fail(code);
        AgcSubmitInfo info=AGC_SUBMIT_INFO_INIT;
        info.command_buffer_count=1;info.command_buffers=&cmd;
        code=agcQueueSubmit(queue,&info,fence);
        if(code!=AGC_OK)return fail(code);
        busy=true;
        return AGC_OK;
    }
    int32_t finish(float *dst,size_t bytes,uint64_t remainingNs){
        if(!busy || late)return AGC_ERROR_INVALID_STATE;
        if(!dst || bytes!=layout.tensors[spec.count].bytes() ||
           remainingNs==AGC_RUNTIME_INFINITE_TIMEOUT)return AGC_ERROR_INVALID_ARGUMENT;
        if(!remainingNs){late=true;return AGC_ERROR_TIMEOUT;}
        return retire(dst,remainingNs);
    }
    int32_t drain(uint64_t timeoutNs){
        if(timeoutNs==AGC_RUNTIME_INFINITE_TIMEOUT)return AGC_ERROR_INVALID_ARGUMENT;
        return busy?retire(nullptr,timeoutNs):AGC_OK;
    }
};
}
