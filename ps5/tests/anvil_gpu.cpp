// SPDX-License-Identifier: GPL-3.0-or-later
// Headless qualification of the source-resolution compute graph.
#define GL_GLEXT_PROTOTYPES
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GL/glcorearb.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

#include "../native/anvil_gpu_layout.hpp"
#include "anvil_graph.hpp"
#include "anvil_reference.h"
#include "../native/anvil_compute.h"
extern "C" void check_playback(plz_compute*,const char*);
extern "C" int check_anvil_feature_output(const plz_spec*,const char*,int,int,
                                            const float*,const float*);

static void require(bool ok,const char *message){
    if(ok)return;
    std::fprintf(stderr,"%s\n",message);
    std::exit(1);
}

static EGLDisplay start(EGLContext &context){
    auto devices=reinterpret_cast<PFNEGLQUERYDEVICESEXTPROC>(eglGetProcAddress("eglQueryDevicesEXT"));
    auto deviceString=reinterpret_cast<PFNEGLQUERYDEVICESTRINGEXTPROC>(eglGetProcAddress("eglQueryDeviceStringEXT"));
    require(devices && deviceString,"EGL device selection unavailable");
    std::array<EGLDeviceEXT,32> list{};
    EGLint count=0;
    require(devices(list.size(),list.data(),&count) && count>0,"No EGL render devices");
    const char *requested=std::getenv("PLZ_ANVIL_RENDER_NODE");
    for(int i=0;i<count;i++){
        auto node=deviceString(list[i],EGL_DRM_RENDER_NODE_FILE_EXT);
        if(!node || (requested && std::string(node)!=requested))continue;
        auto display=eglGetPlatformDisplay(EGL_PLATFORM_DEVICE_EXT,list[i],nullptr);
        if(display==EGL_NO_DISPLAY || !eglInitialize(display,nullptr,nullptr))continue;
        constexpr EGLint configAttrs[]={EGL_RENDERABLE_TYPE,EGL_OPENGL_BIT,EGL_SURFACE_TYPE,EGL_PBUFFER_BIT,EGL_NONE};
        constexpr EGLint contextAttrs[]={EGL_CONTEXT_MAJOR_VERSION,4,EGL_CONTEXT_MINOR_VERSION,3,
            EGL_CONTEXT_OPENGL_PROFILE_MASK,EGL_CONTEXT_OPENGL_CORE_PROFILE_BIT,EGL_NONE};
        EGLConfig config{};
        EGLint found=0;
        if(eglBindAPI(EGL_OPENGL_API) && eglChooseConfig(display,configAttrs,&config,1,&found) && found){
            context=eglCreateContext(display,config,EGL_NO_CONTEXT,contextAttrs);
            if(context!=EGL_NO_CONTEXT && eglMakeCurrent(display,EGL_NO_SURFACE,EGL_NO_SURFACE,context)){
                const auto *renderer=reinterpret_cast<const char *>(glGetString(GL_RENDERER));
                require(renderer && std::string(renderer).find("llvmpipe")==std::string::npos,"Hardware GL is required");
                std::printf("%s on %s\n",renderer,node);
                return display;
            }
            if(context!=EGL_NO_CONTEXT)eglDestroyContext(display,context);
        }
        eglTerminate(display);
    }
    require(false,"No matching EGL render node with OpenGL 4.3");
    return EGL_NO_DISPLAY;
}

static void checkStatus(GLuint id,bool shader){
    GLint ok=0;
    if(shader)glGetShaderiv(id,GL_COMPILE_STATUS,&ok);
    else glGetProgramiv(id,GL_LINK_STATUS,&ok);
    if(ok)return;
    char message[8192]{};
    if(shader)glGetShaderInfoLog(id,sizeof(message),nullptr,message);
    else glGetProgramInfoLog(id,sizeof(message),nullptr,message);
    require(false,message);
}

static GLuint compile(const char *path){
    std::ifstream file(path);
    require(bool(file),"Cannot read ANVIL compute shader");
    const std::string code{std::istreambuf_iterator<char>(file),{}};
    const char *source=code.c_str();
    const GLuint shader=glCreateShader(GL_COMPUTE_SHADER);
    glShaderSource(shader,1,&source,nullptr);
    glCompileShader(shader);
    checkStatus(shader,true);
    const GLuint program=glCreateProgram();
    glAttachShader(program,shader);
    glLinkProgram(program);
    checkStatus(program,false);
    glDeleteShader(shader);
    return program;
}

static int reflect(int x,int n){return x<n?x:2*n-2-x;}

static void check(GLuint program,const plz_spec &spec,GLuint weights,const char *modelPath,
                  int w,int h,int ref,char model,plz_compute *frame=nullptr){
    const int pw=(w+15)&~15,ph=(h+15)&~15;
    GLint alignment=0;
    GLint64 limit=0;
    glGetIntegerv(GL_SHADER_STORAGE_BUFFER_OFFSET_ALIGNMENT,&alignment);
    glGetInteger64v(GL_MAX_SHADER_STORAGE_BLOCK_SIZE,&limit);
    require(alignment>0 && limit>0,"GPU buffer requirements unavailable");
    const auto layout=plzanvil::Layout::plan(spec,pw,ph,std::max(16,alignment));
    require(layout.bytes>0,"Cannot plan ANVIL feature buffers");
    const auto& tensors=layout.tensors;
    for(int i=0;i<=spec.count;i++)
        require(tensors[i].bytes()<=size_t(limit),"GPU storage binding limit is too small for this graph");
    GLuint arena=0;
    glGenBuffers(1,&arena);
    glBindBuffer(GL_SHADER_STORAGE_BUFFER,arena);
    glBufferData(GL_SHADER_STORAGE_BUFFER,layout.bytes,nullptr,GL_DYNAMIC_COPY);
    require(glGetError()==GL_NO_ERROR,"Cannot allocate the ANVIL feature arena");
    const auto bind=[arena](GLuint index,const plzanvil::Tensor& tensor){
        glBindBufferRange(GL_SHADER_STORAGE_BUFFER,index,arena,tensor.offset,tensor.bytes());
    };
    std::vector<float> input(tensors[0].bytes()/sizeof(float));
    if(frame)std::copy_n(frame->input,input.size(),input.data());
    else for(int y=0;y<ph;y++)for(int x=0;x<pw;x++){
        const int sample=(reflect(y,h)*w+reflect(x,w))*6;
        for(int c=0;c<6;c++)input[(size_t(y)*pw+x)*8+c]=((sample+c)*27%251)/250.f;
    }

    const GLint inputShape=glGetUniformLocation(program,"inputShape");
    const GLint outputShape=glGetUniformLocation(program,"outputShape");
    const GLint layerAttrs=glGetUniformLocation(program,"layer");
    glBindBufferBase(GL_SHADER_STORAGE_BUFFER,1,weights);
    GLuint query=0;
    glGenQueries(1,&query);
    GLuint64 elapsed=0;
    const bool profile=std::getenv("PLZ_ANVIL_PROFILE")!=nullptr;
    std::vector<GLuint> timestamps(profile?spec.count+1:0);
    if(profile)glGenQueries(timestamps.size(),timestamps.data());
    for(int repetition=0;repetition<2;repetition++){
        // Earlier inference may have reused this input range.
        glBindBuffer(GL_SHADER_STORAGE_BUFFER,arena);
        glBufferSubData(GL_SHADER_STORAGE_BUFFER,tensors[0].offset,tensors[0].bytes(),input.data());
        glFinish();
        glBeginQuery(GL_TIME_ELAPSED,query);
        for(int i=0;i<spec.count;i++){
            const auto pass=layout.dispatch(spec.layers[i]);
            bind(0,tensors[pass.tensors[0]]);
            bind(2,tensors[pass.tensors[1]]);
            bind(3,tensors[pass.tensors[2]]);
            glUniform4iv(inputShape,1,pass.params[0].data());
            glUniform4iv(outputShape,1,pass.params[1].data());
            glUniform4iv(layerAttrs,1,pass.params[2].data());
            if(profile && repetition==1)glQueryCounter(timestamps[i],GL_TIMESTAMP);
            glDispatchCompute(pass.groups[0],pass.groups[1],pass.groups[2]);
            glMemoryBarrier(GL_SHADER_STORAGE_BARRIER_BIT);
        }
        glMemoryBarrier(GL_BUFFER_UPDATE_BARRIER_BIT);
        if(profile && repetition==1)glQueryCounter(timestamps.back(),GL_TIMESTAMP);
        glEndQuery(GL_TIME_ELAPSED);
        glGetQueryObjectui64v(query,GL_QUERY_RESULT,&elapsed);
        require(glGetError()==GL_NO_ERROR,"ANVIL GPU dispatch failed");
    }
    glDeleteQueries(1,&query);
    if(profile){
        GLuint64 previous=0;
        glGetQueryObjectui64v(timestamps.front(),GL_QUERY_RESULT,&previous);
        for(int i=0;i<spec.count;i++){
            GLuint64 end=0;
            glGetQueryObjectui64v(timestamps[i+1],GL_QUERY_RESULT,&end);
            const auto &layer=spec.layers[i];
            const auto &dst=tensors[layer.dst];
            std::printf("ANVIL-%c %dx%d layer %02d k%d s%d %d→%d %dx%d %.3f ms\n",
                        model,w,h,i+1,layer.k,layer.stride,layer.ic,layer.oc,dst.w,dst.h,(end-previous)/1e6);
            previous=end;
        }
        glDeleteQueries(timestamps.size(),timestamps.data());
    }
    const auto &output=tensors[spec.count];
    std::vector<float> result(output.bytes()/sizeof(float));
    glBindBuffer(GL_SHADER_STORAGE_BUFFER,arena);
    glGetBufferSubData(GL_SHADER_STORAGE_BUFFER,output.offset,output.bytes(),result.data());
    require(glGetError()==GL_NO_ERROR,"ANVIL GPU readback failed");
    if(frame){
        std::copy(result.begin(),result.end(),frame->output);
        glDeleteBuffers(1,&arena);
        return;
    }
    if(w==102 && h==94){
        require(check_anvil_feature_output(&spec,modelPath,pw,ph,input.data(),result.data()),
                "Full GPU feature tensor differs from the CPU reference");
        std::printf("ANVIL-%c %dx%d full GPU feature tensor matches CPU reference\n",model,w,h);
    }
    double total=0;
    const int count=w*h*3,step=count/10+1;
    for(int y=0;y<h;y++)for(int x=0;x<w;x++)for(int c=0;c<3;c++){
        const int i=(y*w+x)*3+c;
        const float value=result[(size_t(y)*pw+x)*4+c];
        if(i%step==0 && std::abs(value-reference[ref].sample[i/step])>=.00015f){
            std::fprintf(stderr,"ANVIL-%c %dx%d sample %d: %.8f expected %.8f\n",
                         model,w,h,i,value,reference[ref].sample[i/step]);
            std::exit(1);
        }
        total+=value;
    }
    require(std::abs(total-reference[ref].total)<count*.000001,"GPU output sum differs from the ONNX reference");
    std::printf("ANVIL-%c %dx%d GPU reference OK, %.2f ms for the graph\n",model,w,h,elapsed/1e6);
    std::printf("ANVIL-%c %dx%d feature arena %.2f MiB\n",model,w,h,layout.bytes/1048576.);
    glDeleteBuffers(1,&arena);
}

int main(int argc,char **argv){
    require(argc==4,"Usage: anvil-gpu SHADER PACKED_S PACKED_M");
    EGLContext context=EGL_NO_CONTEXT;
    auto display=start(context);
    GLuint program=compile(argv[1]);
    glUseProgram(program);
    for(int i=0;i<2;i++){
        const auto &spec=i?plz_m:plz_s;
        std::vector<float> weights(spec.floats);
        std::ifstream file(argv[i+2],std::ios::binary);
        require(bool(file.read(reinterpret_cast<char *>(weights.data()),weights.size()*sizeof(float))) &&
                file.peek()==std::char_traits<char>::eof(),"Invalid packed ANVIL weights");
        weights.resize((weights.size()+3)&~size_t(3));
        GLuint buffer=0;
        glGenBuffers(1,&buffer);
        glBindBuffer(GL_SHADER_STORAGE_BUFFER,buffer);
        glBufferData(GL_SHADER_STORAGE_BUFFER,weights.size()*sizeof(float),weights.data(),GL_STATIC_DRAW);
        struct Context {GLuint program,weights;const plz_spec *spec;const char *modelPath;}
            ctx{program,buffer,&spec,argv[i+2]};
        std::vector<float> src(112*96*8),dst(112*96*4);
        plz_compute frame{i+1,112,96,src.data(),dst.data(),src.size()*sizeof(float),
                          dst.size()*sizeof(float),&ctx,
            [](plz_compute *f,int64_t,int64_t (*)())->int{
                auto& c=*static_cast<Context*>(f->context);
                check(c.program,*c.spec,c.weights,c.modelPath,102,94,0,
                      f->quality==1?'S':'M',f);
                return PLZ_REFINE_APPLIED;
            }};
        check_playback(&frame,argv[i+2]);
        check(program,spec,buffer,argv[i+2],102,94,i,i?'M':'S');
        check(program,spec,buffer,argv[i+2],1920,1080,2+i,i?'M':'S');
        check(program,spec,buffer,argv[i+2],3840,2160,4+i,i?'M':'S');
        glDeleteBuffers(1,&buffer);
    }
    glDeleteProgram(program);
    eglMakeCurrent(display,EGL_NO_SURFACE,EGL_NO_SURFACE,EGL_NO_CONTEXT);
    eglDestroyContext(display,context);
    eglTerminate(display);
}
