// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <immintrin.h>
#include <cmath>
#include <algorithm>
#include <cstdint>
extern "C" {
#include <libavutil/cpu.h>
#include <libavutil/frame.h>
#include <libswscale/swscale.h>
}

namespace plz {
// Source-size 8-bit and Main10 -> RGBA8 for the existing UI texture format. Keep all
// ten input bits, five fractional bits through the matrix and the 4:2:0
// horizontal sample pairs used by swscale. No intermediate 8-bit YUV plane.
namespace rgba10 {
struct Matrix {
    int black,y,rv,gu,gv,bu;
    Matrix(int space,bool full,bool eight=false){
        // Byte samples are widened in registers. White is 255*4 instead of
        // 1023 at full range. Limited-range code points are identical.
        const int white=eight?1020:1023;
        const int *c=sws_getCoefficients(space);
        black=full?0:64;
        y=int(std::lround(32768.*255/(full?white:876)));
        auto gain=[&](int v){return int(std::lround(v*(full?896./white:1.)/8));};
        rv=gain(c[0]);bu=gain(c[1]);gu=gain(-c[2]);gv=gain(-c[3]);
    }
};
#define PLZ_AVX2 __attribute__((target("avx2")))
PLZ_AVX2 inline __m256i mul(__m256i value,int gain){
    return _mm256_mulhrs_epi16(value,_mm256_set1_epi16(short(gain)));
}
template<bool eight> PLZ_AVX2 inline __m256i load(const uint8_t *p,int black){
    if constexpr(eight){
        auto bytes=_mm_loadu_si128(reinterpret_cast<const __m128i*>(p));
        auto words=_mm256_cvtepu8_epi16(bytes);
        return _mm256_slli_epi16(_mm256_sub_epi16(words,_mm256_set1_epi16(short(black/4))),7);
    }
    return _mm256_slli_epi16(_mm256_sub_epi16(_mm256_loadu_si256(
        reinterpret_cast<const __m256i*>(p)),_mm256_set1_epi16(short(black))),5);
}
// Bicubic reconstruction at the two quarter-sample phases (B=0,C=0.6).
// Clamping row indices replicates the edges, including a two-line frame.
struct ChromaPair {__m256i even,odd;};
// Adjacent output lines use the same center value. Reuse it and the
// neighboring chroma loads without changing rounding or reconstruction.
template<bool eight> PLZ_AVX2 inline ChromaPair chroma(const AVFrame& f,int plane,int x,int row){
    const uint8_t *p=f.data[plane]+x;
    const auto stride=int64_t(f.linesize[plane]);
    int last=f.height/2-1;
    auto prev=load<eight>(p+std::max(row-1,0)*stride,512);
    auto next=load<eight>(p+std::min(row+1,last)*stride,512);
    auto center=mul(load<eight>(p+row*stride,512),28570);
    auto before=mul(load<eight>(p+std::max(row-2,0)*stride,512),-922);
    auto after=mul(load<eight>(p+std::min(row+2,last)*stride,512),-922);
    return {
        _mm256_add_epi16(_mm256_add_epi16(mul(next,-2765),center),_mm256_add_epi16(mul(prev,7885),before)),
        _mm256_add_epi16(_mm256_add_epi16(mul(prev,-2765),center),_mm256_add_epi16(mul(next,7885),after))
    };
}
// VideoDec2 emits low-aligned U,V pairs. Filter the two adjacent groups
// before separating U and V, using the same rounding as planar Main10.
template<bool odd> PLZ_AVX2 inline __m256i splitUV(__m256i a,__m256i b){
    if(!odd){a=_mm256_slli_epi32(a,16);b=_mm256_slli_epi32(b,16);}
    auto packed=_mm256_packs_epi32(_mm256_srai_epi32(a,16),_mm256_srai_epi32(b,16));
    return _mm256_permute4x64_epi64(packed,0xd8);
}
PLZ_AVX2 inline __m256i channel(__m256i left,__m256i right,__m256i color){
    // Arrange pairs 0..3,8..11 in left, 4..7,12..15 in right.
    __m256i a=_mm256_add_epi16(left,_mm256_unpacklo_epi16(color,color));
    __m256i b=_mm256_add_epi16(right,_mm256_unpackhi_epi16(color,color));
    return _mm256_packus_epi16(_mm256_srai_epi16(a,5),_mm256_srai_epi16(b,5));
}
// A queued UHD pane cycles through more memory than the CPU cache.
// Stream complete lines to avoid fetching the previous picture on write.
template<bool streaming> PLZ_AVX2 inline void store8(uint32_t *dst,__m256i value){
    if constexpr(streaming){
        _mm256_stream_si256(reinterpret_cast<__m256i*>(dst),value);
    }else{
        _mm256_storeu_si256(reinterpret_cast<__m256i*>(dst),value);
    }
}
template<bool streaming,bool eight> PLZ_AVX2 inline void line32(const uint8_t *line,int x,__m256i u,__m256i v,uint32_t *out,const Matrix& m){
    const auto l=_mm256_add_epi16(mul(load<eight>(line+x*(eight?1:2),m.black),m.y),_mm256_set1_epi16(16));
    const auto r=_mm256_add_epi16(mul(load<eight>(line+(x+16)*(eight?1:2),m.black),m.y),_mm256_set1_epi16(16));
    auto a=_mm256_permute2x128_si256(l,r,0x20),b=_mm256_permute2x128_si256(l,r,0x31);
    auto red=channel(a,b,mul(v,m.rv));
    auto green=channel(a,b,_mm256_add_epi16(mul(u,m.gu),mul(v,m.gv)));
    auto blue=channel(a,b,mul(u,m.bu)),alpha=_mm256_set1_epi8(-1);
    auto rg0=_mm256_unpacklo_epi8(red,green),rg1=_mm256_unpackhi_epi8(red,green);
    auto ba0=_mm256_unpacklo_epi8(blue,alpha),ba1=_mm256_unpackhi_epi8(blue,alpha);
    auto p0=_mm256_unpacklo_epi16(rg0,ba0),p1=_mm256_unpackhi_epi16(rg0,ba0);
    auto p2=_mm256_unpacklo_epi16(rg1,ba1),p3=_mm256_unpackhi_epi16(rg1,ba1);
    auto *dst=out+x;
    store8<streaming>(dst+0,_mm256_permute2x128_si256(p0,p1,0x20));
    store8<streaming>(dst+8,_mm256_permute2x128_si256(p2,p3,0x20));
    store8<streaming>(dst+16,_mm256_permute2x128_si256(p0,p1,0x31));
    store8<streaming>(dst+24,_mm256_permute2x128_si256(p2,p3,0x31));
}
template<bool semi,bool streaming,bool eight=false> PLZ_AVX2 inline void convertRows(const AVFrame& f,uint32_t *out,const Matrix& m){
    for(int y=0;y<f.height;y+=2){
        auto *line=f.data[0]+int64_t(y)*f.linesize[0];
        for(int x=0;x<f.width;x+=32){
            ChromaPair u,v;
            if constexpr(semi){
                const int start=x*(eight?1:2);
                const auto a=chroma<eight>(f,1,start,y/2),b=chroma<eight>(f,1,start+(eight?16:32),y/2);
                u={splitUV<false>(a.even,b.even),splitUV<false>(a.odd,b.odd)};
                v={splitUV<true>(a.even,b.even),splitUV<true>(a.odd,b.odd)};
            }else{
                const int start=eight?x/2:x;
                u=chroma<eight>(f,1,start,y/2);v=chroma<eight>(f,2,start,y/2);
            }
            line32<streaming,eight>(line,x,u.even,v.even,out+y*f.width,m);
            line32<streaming,eight>(line+f.linesize[0],x,u.odd,v.odd,out+(y+1)*f.width,m);
        }
    }
}
template<bool semi,bool eight=false> PLZ_AVX2 inline void convert(const AVFrame& f,uint32_t *out,const Matrix& m){
    const uintptr_t address=reinterpret_cast<uintptr_t>(out);
    if(f.width*f.height<3840*2160 || (address&63)){
        convertRows<semi,false,eight>(f,out,m);
        return;
    }
    // Valid widths are multiples of 32 pixels, preserving row alignment.
    convertRows<semi,true,eight>(f,out,m);
    // Complete non-temporal writes before publishing the frame to the renderer.
    _mm_sfence();
}
#undef PLZ_AVX2
inline bool render(const AVFrame& f,uint32_t *out,int space,bool full){
    if(!out || f.width<32 || f.width>4096 || (f.width%32) ||
       f.height<2 || f.height>2160 || (f.height&1) || !(av_get_cpu_flags()&AV_CPU_FLAG_AVX2))return false;
    if(f.format==AV_PIX_FMT_YUV420P || f.format==AV_PIX_FMT_NV12){
        const bool semi=f.format==AV_PIX_FMT_NV12;
        for(int i=0;i<(semi?2:3);i++)
            if(!f.data[i] || f.linesize[i]<(i && !semi?f.width/2:f.width) || f.linesize[i]>1<<20)return false;
        if(semi)convert<true,true>(f,out,Matrix(space,full,true));
        else convert<false,true>(f,out,Matrix(space,full,true));
        return true;
    }
    if(f.format!=AV_PIX_FMT_YUV420P10LE)return false;
    for(int i=0;i<3;i++)if(!f.data[i] || f.linesize[i]<f.width*(i?1:2) || f.linesize[i]>1<<20)return false;
    convert<false>(f,out,Matrix(space,full));return true;
}
inline bool renderNative(const AVFrame& f,uint32_t *out,int space,bool full){
    if(!out || f.width<32 || f.width>4096 || f.width%32 || f.height<2 || f.height>2160 ||
       f.height%2 || !(av_get_cpu_flags()&AV_CPU_FLAG_AVX2))return false;
    for(int c=0;c<2;c++)
        if(!f.data[c] || f.linesize[c]<f.width*2 || f.linesize[c]>1<<20)return false;
    convert<true>(f,out,Matrix(space,full));return true;
}
}
}
