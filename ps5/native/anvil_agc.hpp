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
}
