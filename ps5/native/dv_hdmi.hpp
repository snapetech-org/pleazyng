// SPDX-License-Identifier: GPL-3.0-or-later
// Standard (TV-led) Dolby Vision over a byte-exact full-range RGB8 tunnel.
// CTA-861 extension blocks, AVI v2 and Dolby OUI 00-D0-46 VSIF v1.
// Protocol references: LibreELEC-Hades Linux patches 9900, 9910, 9959.
#pragma once
#include <algorithm>
#include <array>
#include <cstdint>
#include <cstddef>
#include <optional>
#include <vector>

namespace plzdv {
enum class SinkStatus { Unknown, Invalid, NoDolby, Legacy, LowLatencyOnly, NoFullRange, Standard };
struct Sink {
    SinkStatus status=SinkStatus::Unknown;
    std::array<bool,128> modes{};
    bool uhd60=false;
    // Compare the validated, normalized EDID in memory only. Two TVs
    // can advertise identical timings but need separate metadata history.
    std::vector<uint8_t> edid{};
    bool allows(unsigned vic)const{
        return status==SinkStatus::Standard && vic<modes.size() && modes[vic] &&
               (uhd60 || (vic!=96 && vic!=97));
    }
};
void requestProbe(const Sink& connected);
inline uint8_t checksum(const uint8_t* data,size_t size){
    unsigned sum=0;
    for(size_t i=0;i<size;i++)sum+=data[i];
    return uint8_t(0u-sum);
}
inline Sink parseEdid(const uint8_t* data,size_t bytes){
    if(!bytes)return {};
    constexpr uint8_t magic[]={0,255,255,255,255,255,255,0};
    const Sink bad{SinkStatus::Invalid};
    if(!data || bytes<128 || bytes%128 || !std::equal(magic,magic+8,data) ||
       size_t(data[126])+1!=bytes/128)return bad;
    Sink sink{SinkStatus::NoDolby};
    bool qs=false,vcdb=false,found=false;
    for(size_t i=0;i<bytes;i+=128){
        auto block=data+i;
        if(checksum(block,128))return bad;
        if(!i || block[0]!=2 || block[1]<3 || !block[2])continue;
        unsigned end=block[2];
        if(end<4 || end>127)return bad;
        for(unsigned pos=4;pos<end;){
            unsigned header=block[pos++],tag=header>>5,len=header&31;
            if(pos+len>end)return bad;
            auto p=block+pos;
            pos+=len;
            if(tag==2)for(unsigned j=0;j<len;j++){
                // Only 1..64 have the native-bit alias. Do not infer
                // full RGB timing support from a YCbCr 4:2:0-only block.
                unsigned vic=p[j];
                if(vic>=129 && vic<=192)vic-=128;
                if(vic && vic<128)sink.modes[vic]=true;
            }
            if(tag!=7)continue;
            if(!len)return bad;
            if(p[0]==0){
                if(vcdb || len!=2)return bad;
                vcdb=true;qs=(p[1]&64)!=0;
            }
            if(p[0]!=1)continue;
            if(len<4)return bad;
            if(p[1]!=0x46 || p[2]!=0xd0 || p[3])continue;
            if(found || len<11)return bad;
            found=true;
            switch(p[4]>>5){
            case 2:
                sink.status=(p[6]&3)>=2?SinkStatus::Standard:SinkStatus::LowLatencyOnly;
                sink.uhd60=true;
                break;
            case 1:
                if(len!=11 && len!=14)return bad;
                if(len==11 && (p[7]&3)>1)return bad;
                sink.status=len==11 && (p[7]&3)==1?SinkStatus::Standard:SinkStatus::Legacy;
                sink.uhd60=(p[4]&2)!=0;
                break;
            case 0:
                if(len!=25)return bad;
                sink.status=SinkStatus::Legacy;
                break;
            default:return bad;
            }
        }
    }
    if(sink.status==SinkStatus::Standard && !qs)sink.status=SinkStatus::NoFullRange;
    if(sink.status==SinkStatus::Standard)sink.edid.assign(data,data+bytes);
    return sink;
}

// VideoOut prefixes the EDID with a block count. Ignore only bytes after
// those blocks. The base header, extension count and checksums still apply.
inline Sink parseVideoOutEdid(const uint8_t* reply,size_t bytes){
    if(!reply || bytes<1 || !reply[0] || reply[0]>4 || size_t(reply[0])*128>bytes-1)
        return {SinkStatus::Invalid};
    const size_t blocks=size_t(reply[0]);
    const size_t length=blocks*128;
    const uint8_t* edid=reply+1;
    constexpr uint8_t magic[]={0,255,255,255,255,255,255,0};
    constexpr uint8_t videoOutHeader[]={9,255,255,255,255,255,255,0};
    if(std::equal(magic,magic+8,edid))return parseEdid(edid,length);
    // The documented VideoOut raw probe returned 09 FF FF FF FF FF FF 00.
    // Accept only that exact transport quirk, after validating the original
    // extension count and every original block checksum. Saved EDIDs stay strict.
    if(!std::equal(videoOutHeader,videoOutHeader+8,edid) || edid[126]+1!=blocks)
        return {SinkStatus::Invalid};
    std::array<uint8_t,512> normalized{};
    std::copy_n(edid,length,normalized.begin());
    for(size_t i=0;i<length;i+=128)
        if(checksum(normalized.data()+i,128))return {SinkStatus::Invalid};
    normalized[0]=0;
    normalized[127]=uint8_t(normalized[127]+9);
    return parseEdid(normalized.data(),length);
}

// HDMI data island, before sync insertion and TERC4 coding. Each pixel
// clock carries one header bit and two bits from each of four subpackets.
// See HDMI 1.4b figures 5-4 and 5-5 and hdl-util/hdmi packet_assembler.
using Island=std::array<uint16_t,32>;
inline uint8_t parityByte(const uint8_t *p,size_t n){
    uint8_t state=0;
    for(size_t i=0;i<n;i++){
        state^=p[i];
        for(int b=0;b<8;b++)state=(state>>1)^((state&1)?0x83:0);
    }
    return state;
}
template<size_t N> inline Island encodeIsland(const std::array<uint8_t,N>& frame){
    static_assert(N>=4 && N<=31);
    std::array<uint8_t,4> header{frame[0],frame[1],frame[2],parityByte(frame.data(),3)};
    std::array<std::array<uint8_t,8>,4> body{};
    for(size_t i=0;i<N-3;i++)body[i/7][i%7]=frame[i+3];
    for(auto& block:body)block[7]=parityByte(block.data(),7);
    Island result{};
    for(unsigned i=0;i<32;i++){
        result[i]=(header[i/8]>>(i%8))&1;
        for(unsigned j=0;j<4;j++){
            unsigned pair=body[j][i/4]>>(2*(i%4));
            result[i]|=((pair&1)<<(1+j))|(((pair>>1)&1)<<(5+j));
        }
    }
    return result;
}

// A driver must apply both frames with the corresponding unmodified raster,
// no static HDR InfoFrame, dithering, UI composition or colour conversion.
struct HdmiFrames {
    std::array<uint8_t,31> vendor{0x81,1,27,0,0x46,0xd0,0,2};
    std::array<uint8_t,17> avi{0x82,2,13,0,0,0x20,8};
    explicit HdmiFrames(uint8_t vic){
        avi[7]=vic;
        avi[3]=checksum(avi.data(),avi.size());
        vendor[3]=checksum(vendor.data(),vendor.size());
    }
    bool intact()const{
        return !checksum(avi.data(),avi.size()) && !checksum(vendor.data(),vendor.size());
    }
};
inline std::optional<HdmiFrames> signal(const Sink& sink,unsigned vic,int w,int h){
    if(!sink.allows(vic))return {};
    if(vic>=93 && vic<=97){
        if(w!=3840 || h!=2160)return {};
    }else if(vic==16 || (vic>=31 && vic<=34)){
        if(w!=1920 || h!=1080)return {};
    }else return {};
    return HdmiFrames(uint8_t(vic));
}
inline const char *sinkDescription(SinkStatus s){
    switch(s){
    case SinkStatus::Invalid:return "Invalid or ambiguous EDID";
    case SinkStatus::NoDolby:return "No Dolby Vision block";
    case SinkStatus::Legacy:return "Requires legacy HDMI signalling";
    case SinkStatus::LowLatencyOnly:return "Low-latency mode only";
    case SinkStatus::NoFullRange:return "RGB range selection unavailable";
    case SinkStatus::Standard:return "Standard DV with selectable RGB range";
    default:return "No EDID capture";
    }
}
}
