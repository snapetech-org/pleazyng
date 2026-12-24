// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <cstddef>
#include <cstdint>
#include <cstring>
#if defined(__SSE2__)
#include <emmintrin.h>
#endif

namespace plztv {
// Full-width uploads to GPU memory have no subsequent CPU reader. Avoid
// pulling the old destination into cache. The renderer still flushes the
// mapping before use. Small textures and partial rows keep the libc path.
inline void copyTexture(std::uint8_t *dst,const std::uint8_t *src,std::size_t bytes){
#if defined(__SSE2__)
    if(bytes>=3840u*2160*4 && !(reinterpret_cast<std::uintptr_t>(dst)&63) && !(bytes&63)){
        for(std::size_t i=0;i<bytes;i+=64){
            for(unsigned j=0;j<64;j+=16){
                auto v=_mm_loadu_si128(reinterpret_cast<const __m128i*>(src+i+j));
                _mm_stream_si128(reinterpret_cast<__m128i*>(dst+i+j),v);
            }
        }
        _mm_sfence();
        return;
    }
#endif
    std::memcpy(dst,src,bytes);
}
}
