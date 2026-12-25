// SPDX-License-Identifier: GPL-3.0-or-later
// Only the digest-pinned PDFium module is instantiated. It receives document
// bytes, never a filename. No host file, environment, network or clock calls.
#include "m3_env.h"
#include <string.h>
static const void *plz_import(IM3Runtime rt,IM3ImportContext ctx,uint64_t *slot,void *memory){
    IM3Module mod=m3_GetFunctionModule(ctx->function);
    const char *name=ctx->function->import.fieldUtf8;
    if(!strcmp(name,"emscripten_resize_heap")){
        uint64_t pages=((uint64_t)(uint32_t)slot[1]+65535)/65536;
        slot[0]=pages>0 && pages<=4096 && mod->numMemories &&
            (pages*65536<=m3_GetMemorySize(mod,0) || !ResizeMemory(rt,mod->memories[0],pages));
        return NULL;
    }
    if(!strcmp(name,"environ_sizes_get")){
        size_t n=m3_GetMemorySize(mod,0);
        for(int i=1;i<=2;i++){
            uint32_t p=(uint32_t)slot[i];
            if(n<4 || p>n-4)return m3Err_trapOutOfBoundsMemoryAccess;
            memset((uint8_t*)memory+p,0,4);
        }
        slot[0]=0;return NULL;
    }
    if(!strcmp(name,"environ_get") || !strcmp(name,"emscripten_date_now")){
        slot[0]=0;return NULL;
    }
    if(!strncmp(name,"__syscall_",10)){slot[0]=(uint32_t)-8;return NULL;}
    if(!strncmp(name,"fd_",3)){slot[0]=8;return NULL;}
    return "Unsupported PDF operation";
}
M3Result pleazyng_link_pdf(IM3Module mod){
    for(u32 i=0;i<mod->numFunctions;i++){
        IM3Function f=&mod->functions[i];
        if(!f->import.moduleUtf8 || !f->import.fieldUtf8)continue;
        M3Result err=m3_LinkRawFunction(mod,f->import.moduleUtf8,f->import.fieldUtf8,NULL,plz_import);
        if(err)return err;
    }
    return NULL;
}
