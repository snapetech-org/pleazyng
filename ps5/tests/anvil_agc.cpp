// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the pinned OpenAGC command processor. Its generic backend validates
// commands but does not run shaders, so no pixel or speed claim is made here.
#include "../native/anvil_agc.hpp"
#include "anvil_graph.hpp"
#include "anvil_reflection.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <vector>

#define CHECK(call) do { int result=(call); if(result!=AGC_OK){ \
    std::fprintf(stderr,"%s failed at line %d (%d)\n",#call,__LINE__,result);std::exit(1); } } while(0)

static std::vector<char> load(const char *path){
    std::ifstream file(path,std::ios::binary|std::ios::ate);
    if(!file || file.tellg()<=0 || file.tellg()>64*1024*1024)std::exit(1);
    std::vector<char> data(size_t(file.tellg()));
    if(!file.seekg(0).read(data.data(),data.size()))std::exit(1);
    return data;
}

static void run(AgcDevice device,AgcQueue queue,AgcComputePipeline pipeline,
                const plz_spec& spec,const char *path,int w,int h){
    const auto layout=plzanvil::Layout::plan(spec,w,h,256);
    auto weights=load(path);
    if(!layout.bytes || weights.size()!=size_t(spec.floats)*4)std::exit(1);
    AgcBufferDesc desc=AGC_BUFFER_DESC_INIT;
    desc.usage=AGC_BUFFER_USAGE_STORAGE_BIT;
    desc.flags=AGC_BUFFER_CREATE_UPLOAD_BIT;
    desc.size=weights.size();
    AgcBuffer model=nullptr,arena=nullptr;
    CHECK(agcCreateBuffer(device,&desc,&model));
    CHECK(agcWriteBuffer(model,0,weights.data(),weights.size()));
    desc.flags|=AGC_BUFFER_CREATE_READBACK_BIT;
    desc.size=layout.bytes;
    CHECK(agcCreateBuffer(device,&desc,&arena));
    AgcCommandBufferDesc commands=AGC_COMMAND_BUFFER_DESC_INIT;
    commands.queue_type=kAgcQueueCompute;
    commands.capacity_dwords=65536;
    AgcCommandBuffer cmd=nullptr;
    CHECK(agcCreateCommandBuffer(device,&commands,&cmd));
    const auto& input=layout.tensors[0];
    std::vector<float> source(input.bytes()/sizeof(float),.25f);
    AgcFenceDesc fenceDesc=AGC_FENCE_DESC_INIT;
    AgcFence fence=nullptr;
    CHECK(agcCreateFence(device,&fenceDesc,&fence));
    const auto& output=layout.tensors[spec.count];
    std::vector<float> pixels(output.bytes()/sizeof(float),-5.f);
    plzanvil::GraphQueue graph(queue,cmd,pipeline,model,arena,fence,spec,w,h);
    if(plzanvil::recordGraph(cmd,pipeline,model,arena,spec,w-1,h,false)!=AGC_ERROR_INVALID_ARGUMENT ||
       graph.submit(source.data(),input.bytes()-1)!=AGC_ERROR_INVALID_ARGUMENT)std::exit(1);
    for(int frame=0;frame<3;frame++){
        source[0]=float(frame);
        CHECK(graph.submit(source.data(),input.bytes()));
        if(!graph.inFlight() || graph.submit(source.data(),input.bytes())!=AGC_ERROR_BUSY ||
           graph.finish(pixels.data(),output.bytes()-1,1000000)!=AGC_ERROR_INVALID_ARGUMENT)std::exit(1);
        if(frame==1){
            pixels[0]=-5.f;
            if(graph.finish(pixels.data(),output.bytes(),0)!=AGC_ERROR_TIMEOUT ||
               graph.finish(pixels.data(),output.bytes(),1000000)!=AGC_ERROR_INVALID_STATE ||
               graph.submit(source.data(),input.bytes())!=AGC_ERROR_BUSY)std::exit(1);
            CHECK(graph.drain(1000000));
            if(pixels[0]!=-5.f)std::exit(1);
        }else CHECK(graph.finish(pixels.data(),output.bytes(),1000000));
        if(graph.inFlight())std::exit(1);
    }
    CHECK(agcDestroyFence(fence));
    CHECK(agcDestroyCommandBuffer(cmd));
    CHECK(agcDestroyBuffer(arena));
    CHECK(agcDestroyBuffer(model));
    std::printf("OpenAGC validated 3 frames of %d dispatches at %dx%d\n",spec.count,w,h);
}

int main(int argc,char **argv){
    if(argc!=4)return 2;
    auto binary=load(argv[1]);
    AgcShaderReflection ref{};
    static_assert(sizeof(ref)==sizeof(pleazyng_anvil_reflection_bytes));
    std::memcpy(&ref,pleazyng_anvil_reflection_bytes,sizeof(ref));
    if(ref.stage!=kAgcShaderStageCs || ref.local_size_x!=16 || ref.local_size_y!=4 ||
       ref.local_size_z!=1 || ref.descriptor_mapping_count!=4)return 1;
    AgcDeviceDesc deviceDesc=AGC_DEVICE_DESC_INIT;
    AgcDevice device=nullptr;
    CHECK(agcCreateDevice(&deviceDesc,&device));
    AgcQueueDesc queueDesc=AGC_QUEUE_DESC_INIT;
    queueDesc.type=kAgcQueueCompute;
    AgcQueue queue=nullptr;
    CHECK(agcCreateQueue(device,&queueDesc,&queue));
    AgcShaderDesc shaderDesc=AGC_SHADER_DESC_INIT;
    shaderDesc.stage=ref.stage;shaderDesc.reflection=&ref;
    shaderDesc.code=binary.data();shaderDesc.code_size=binary.size();
    AgcShader shader=nullptr;
    CHECK(agcCreateShader(device,&shaderDesc,&shader));
    AgcComputePipelineDesc pipelineDesc=AGC_COMPUTE_PIPELINE_DESC_INIT;
    pipelineDesc.shader=shader;
    pipelineDesc.local_size_x=ref.local_size_x;pipelineDesc.local_size_y=ref.local_size_y;
    pipelineDesc.local_size_z=ref.local_size_z;
    pipelineDesc.descriptor_mapping_count=ref.descriptor_mapping_count;
    pipelineDesc.descriptor_mappings=ref.descriptor_mappings;
    pipelineDesc.push_constant_range_count=ref.push_constant_range_count;
    pipelineDesc.push_constant_ranges=ref.push_constant_ranges;
    AgcComputePipeline pipeline=nullptr;
    CHECK(agcCreateComputePipeline(device,&pipelineDesc,&pipeline));
    for(int i=0;i<2;i++){
        const auto& spec=i?plz_m:plz_s;
        run(device,queue,pipeline,spec,argv[i+2],112,96);
        run(device,queue,pipeline,spec,argv[i+2],3840,2160);
    }
    CHECK(agcDestroyComputePipeline(pipeline));
    CHECK(agcDestroyShader(shader));
    CHECK(agcDestroyQueue(queue));
    CHECK(agcDestroyDevice(device));
}
