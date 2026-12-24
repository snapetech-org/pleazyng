// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/rgba10.hpp"
#include <cassert>
#include <vector>
#include <cstdio>

static void streamingStores(){
    constexpr int w=3840,h=2160,n=w*h;
    std::vector<uint16_t> src(n*3/2),uv(n/2);
    for(int i=0;i<int(src.size());i++)src[i]=(i*73+i/71)&1023;
    for(int i=0;i<n/4;i++){
        uv[2*i]=src[n+i];
        uv[2*i+1]=src[n+n/4+i];
    }
    AVFrame frame{};
    frame.width=w;frame.height=h;frame.format=AV_PIX_FMT_YUV420P10LE;
    frame.data[0]=reinterpret_cast<uint8_t*>(src.data());
    frame.data[1]=reinterpret_cast<uint8_t*>(src.data()+n);
    frame.data[2]=reinterpret_cast<uint8_t*>(src.data()+n+n/4);
    frame.linesize[0]=2*w;frame.linesize[1]=frame.linesize[2]=w;
    AVFrame native=frame;
    native.data[1]=reinterpret_cast<uint8_t*>(uv.data());native.linesize[1]=2*w;
    native.data[2]=nullptr;native.linesize[2]=0;
    std::vector<uint32_t> ref(n),storage(n+32);
    plz::rgba10::convertRows<false,false>(frame,ref.data(),plz::rgba10::Matrix(SWS_CS_BT2020,false));
    auto aligned=reinterpret_cast<uint32_t*>((reinterpret_cast<uintptr_t>(storage.data()+1)+63)&~uintptr_t(63));
    for(int offset:{0,4,1})for(bool semi:{true,false}){
        auto out=aligned+offset;
        std::fill(storage.begin(),storage.end(),0);
        bool ok=semi?plz::rgba10::renderNative(native,out,SWS_CS_BT2020,false):
                     plz::rgba10::render(frame,out,SWS_CS_BT2020,false);
        assert(ok && !out[-1] && !out[n]);
        assert(std::equal(ref.begin(),ref.end(),out));
    }
}
int main(){
    if(!(av_get_cpu_flags()&AV_CPU_FLAG_AVX2))return 0;
    streamingStores();
    AVFrame f{};
    constexpr int w=96,h=18;
    f.width=w;f.height=h;f.format=AV_PIX_FMT_YUV420P10LE;
    std::vector<uint16_t> plane[3];
    for(int c=0;c<3;c++){
        int pitch=(w>>!!c)+5;
        plane[c].resize(static_cast<size_t>(pitch)*static_cast<size_t>(h>>!!c));
        for(size_t n=0;n<plane[c].size();++n)plane[c][n]=uint16_t((n*719+c*53+n*n*17)%1024);
        f.data[c]=reinterpret_cast<uint8_t*>(plane[c].data());
        f.linesize[c]=pitch*2;
    }
    std::vector<uint32_t> out(w*h+2),native(w*h+2);
    std::vector<uint16_t> pairs((w+8)*h/2);
    for(int y=0;y<h/2;y++)for(int x=0;x<w;x++)
        pairs[y*(w+8)+x]=plane[1+(x&1)][y*(w/2+5)+x/2];
    AVFrame nv=f;nv.format=AV_PIX_FMT_NONE;nv.data[1]=reinterpret_cast<uint8_t*>(pairs.data());
    nv.linesize[1]=(w+8)*2;nv.data[2]=nullptr;nv.linesize[2]=0;
    for(int space:{SWS_CS_ITU709,SWS_CS_ITU601,SWS_CS_BT2020})for(bool full:{false,true}){
        assert(plz::rgba10::render(f,out.data()+1,space,full));
        assert(plz::rgba10::renderNative(nv,native.data()+1,space,full) && native==out);
        assert(!out.front() && !out.back());
        const auto *m=sws_getCoefficients(space);
        for(int y=0;y<h;++y)for(int x=0;x<w;++x){
            auto chroma=[&](int c){
                auto p=[&](int d){
                    int row=std::clamp(y/2+d*((y&1)?1:-1),0,h/2-1);
                    return double(plane[c][row*(w/2+5)+x/2])-512;
                };
                return (-.084375*p(-1)+.871875*p(0)+.240625*p(1)-.028125*p(2))*
                       (full?896./1023.:1.)/(4*65536);
            };
            double l=(plane[0][y*(w+5)+x]-(full?0.:64.))*255/(full?1023:876);
            double u=chroma(1),v=chroma(2);
            double rgb[]={l+m[0]*v,l-m[2]*u-m[3]*v,l+m[1]*u};
            uint32_t actual=out[1+y*w+x];
            assert((actual>>24)==255);
            for(int k=0;k<3;k++){
                auto target=std::clamp(std::lround(rgb[k]),0L,255L);
                assert(std::abs(int((actual>>(8*k))&255)-target)<=1);
            }
        }
    }
    // A single chroma row supplies both edges of a two-line input.
    f.height=nv.height=2;
    assert(plz::rgba10::renderNative(nv,native.data()+1,SWS_CS_ITU709,false));
    nv.linesize[1]=w*2-1;assert(!plz::rgba10::renderNative(nv,native.data()+1,SWS_CS_ITU709,false));
    assert(plz::rgba10::render(f,out.data()+1,SWS_CS_ITU709,false));
    for(int c=1;c<3;c++)for(int row=1;row<h/2;row++)
        std::fill_n(plane[c].begin()+row*(w/2+5),w/2,uint16_t(0));
    std::vector<uint32_t> tiny(w*2+2);
    assert(plz::rgba10::render(f,tiny.data()+1,SWS_CS_ITU709,false));
    assert(!tiny.front() && !tiny.back() && std::equal(tiny.begin()+1,tiny.end()-1,out.begin()+1));
    assert(std::equal(tiny.begin()+1,tiny.end()-1,native.begin()+1));
    f.height=h;
    f.width=94;
    assert(!plz::rgba10::render(f,out.data(),SWS_CS_ITU709,false));
    f.width=w;f.linesize[2]=1;
    assert(!plz::rgba10::render(f,out.data(),SWS_CS_ITU709,false));
    puts("Main10 RGBA conversion matches scalar reference within one code value");
}
