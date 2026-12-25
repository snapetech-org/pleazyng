// SPDX-License-Identifier: GPL-3.0-or-later
// Local PDFium, hosted in a bounded interpreter. No JIT, JavaScript runtime
// or host filesystem imports. The decoder is only loaded when opening a PDF.
#pragma once
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <thread>
#include <vector>
#include <wasm3.h>
extern "C" {
#include <libavutil/sha.h>
#include <libavutil/mem.h>
M3Result pleazyng_link_pdf(IM3Module);
}
#ifndef PLZ_PDF_MODULE
#define PLZ_PDF_MODULE "/app0/assets/pleazyng/pdfium.wasm"
#endif

namespace plz {
class PdfDocument {
    IM3Environment env=nullptr;
    IM3Runtime rt=nullptr;
    IM3Module mod=nullptr;
    std::vector<uint8_t> module;
    uint32_t doc=0;
    // Reset between pages, never between individual calls on a page.
    static constexpr uint64_t budget=UINT64_C(650000000000);
    template<typename... Args>
    bool invoke(const char *name,Args... args){
        IM3Function fn=nullptr;
        return !m3_FindFunction(&fn,rt,name) && !m3_CallV(fn,args...);
    }
    template<typename T,typename... Args>
    bool get(const char *name,T& value,Args... args){
        IM3Function fn=nullptr;
        return !m3_FindFunction(&fn,rt,name) && !m3_CallV(fn,args...) && !m3_GetResultsV(fn,&value);
    }
    uint8_t *span(uint32_t offset,size_t bytes){
        size_t n=0;
        uint8_t *memory=m3_GetMemory(mod,&n,0);
        return memory && offset && offset<=n && bytes<=n-offset?memory+offset:nullptr;
    }
    bool load(){
        using File=std::unique_ptr<FILE,int(*)(FILE*)>;
        File f(std::fopen(PLZ_PDF_MODULE,"rb"),std::fclose);
        if(!f)return false;
        module.resize(5298237);
        if(std::fread(module.data(),1,module.size(),f.get())!=module.size() ||
           std::fgetc(f.get())!=EOF || std::ferror(f.get()))return false;
        const uint8_t digest[]={0xbe,0xea,0xf5,0xbb,0xff,0x21,0x6d,0x55,0x5f,0xec,0xec,0x7c,0xd4,0x86,0x07,0x28,
                                0x38,0xc4,0x63,0x2a,0x22,0x72,0xd3,0x1b,0x52,0xef,0x1f,0xd0,0x50,0x08,0xfe,0x7c};
        uint8_t hash[32];
        auto sha=av_sha_alloc();
        if(!sha)return false;
        av_sha_init(sha,256);av_sha_update(sha,module.data(),module.size());av_sha_final(sha,hash);av_free(sha);
        if(std::memcmp(digest,hash,sizeof(hash)))return false;
        env=m3_NewEnvironment();
        if(!env || !(rt=m3_NewRuntime(env,2u<<20,nullptr)))return false;
        if(m3_SetResourceLimit(rt,c_m3Limit_MemoryBytes,256u<<20) ||
           m3_SetResourceLimit(rt,c_m3Limit_GasUnits,budget) ||
           m3_ParseModule(env,&mod,module.data(),uint32_t(module.size())) ||
           m3_LoadModule(rt,mod) || pleazyng_link_pdf(mod))return false;
        return invoke("__wasm_call_ctors") && invoke("FPDF_InitLibrary");
    }
public:
    static constexpr size_t maxFile=160u<<20;
    int pages=0;
    PdfDocument()=default;
    PdfDocument(const PdfDocument&)=delete;
    PdfDocument& operator=(const PdfDocument&)=delete;
    ~PdfDocument(){
        // The module owns the document and all its allocations. Releasing
        // the runtime also handles a decoder that stopped inside a page.
        if(rt)m3_FreeRuntime(rt);
        if(env)m3_FreeEnvironment(env);
    }
    bool open(const std::string& path){
        std::unique_ptr<FILE,int(*)(FILE*)> f(std::fopen(path.c_str(),"rb"),std::fclose);
        if(env || !f || std::fseek(f.get(),0,SEEK_END))return false;
        long n=std::ftell(f.get());
        if(n<5 || size_t(n)>maxFile || std::fseek(f.get(),0,SEEK_SET) || !load())return false;
        uint32_t data=0;
        if(!get("malloc",data,uint32_t(n)))return false;
        auto dest=span(data,n);
        if(!dest || std::fread(dest,1,n,f.get())!=size_t(n))return false;
        return get("FPDF_LoadMemDocument",doc,data,uint32_t(n),0u) && doc &&
               get("FPDF_GetPageCount",pages,doc) && pages>0 && pages<=10000;
    }
    bool render(int index,std::vector<uint32_t>& pixels,int& w,int& h){
        if(!doc || index<0 || index>=pages || m3_SetResourceLimit(rt,c_m3Limit_GasUnits,budget))return false;
        uint32_t page=0,bitmap=0,ptr=0,stride=0;
        float width=0,height=0;
        if(!get("FPDF_LoadPage",page,doc,index) || !page ||
           !get("FPDF_GetPageWidthF",width,page) || !get("FPDF_GetPageHeightF",height,page) ||
           !std::isfinite(width) || !std::isfinite(height) || width<1 || height<1)return false;
        const double scale=3840./std::max(width,height);
        w=std::clamp(int(width*scale+.5),1,3840);h=std::clamp(int(height*scale+.5),1,3840);
        // FPDF_ANNOT | FPDF_REVERSE_BYTE_ORDER. The viewer consumes RGBA.
        if(!get("FPDFBitmap_Create",bitmap,w,h,0) || !bitmap ||
           !invoke("FPDFBitmap_FillRect",bitmap,0,0,w,h,0xffffffffu) ||
           !invoke("FPDF_RenderPageBitmap",bitmap,page,0,0,w,h,0,17) ||
           !get("FPDFBitmap_GetStride",stride,bitmap) || stride!=uint32_t(w*4) ||
           !get("FPDFBitmap_GetBuffer",ptr,bitmap))return false;
        const size_t bytes=size_t(stride)*h;
        auto src=span(ptr,bytes);
        if(!src)return false;
        pixels.resize(size_t(w)*h);
        std::memcpy(pixels.data(),src,bytes);
        for(auto& px:pixels)px|=0xff000000u;
        return invoke("FPDFBitmap_Destroy",bitmap) && invoke("FPDF_ClosePage",page);
    }
};

struct PdfReader {
    std::thread worker;
    std::unique_ptr<PdfDocument> doc;
    std::atomic<bool> ready{false},cancelled{false};
    std::vector<uint32_t> pixels;
    int at=0,width=0,height=0;
    bool success=false;
    ~PdfReader(){if(worker.joinable())worker.join();}
    void close(){
        cancelled=true;
        if(!worker.joinable()){doc.reset();pixels.clear();}
    }
    bool start(const std::string& path,int index){
        if(worker.joinable())return false;
        cancelled=false;ready=false;
        worker=std::thread([this,path,index]{
            if(!doc){
                doc=std::make_unique<PdfDocument>();
                if(!doc->open(path))doc.reset();
            }
            success=false;
            if(doc && !cancelled){
                at=std::clamp(index,0,doc->pages-1);
                success=doc->render(at,pixels,width,height);
            }
            if(!success)doc.reset();
            ready=true;
        });
        return true;
    }
    bool take(){
        if(!ready || !worker.joinable())return false;
        worker.join();ready=false;
        if(cancelled){close();return false;}
        return true;
    }
};
}
