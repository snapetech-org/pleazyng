// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <array>
#include <algorithm>
#include <cstdint>
namespace fixture {
using Edid=std::array<uint8_t,256>;
inline void fix(Edid& data){
    for(int i:{0,128}){
        unsigned v=0;
        for(int n=0;n<127;n++)v+=data[i+n];
        data[i+127]=uint8_t(0u-v);
    }
}
inline Edid standard(){
    // Synthetic base block and CTA modes, with the LG G5 VSVDB from
    // EVO's documented HDMI investigation.
    Edid data{};
    std::fill(data.begin()+1,data.begin()+7,255);
    data[18]=1;data[19]=4;data[126]=1;
    constexpr uint8_t ext[]={2,3,23,0,0x43,93,97,0x90,0xe2,0,0x40,
                            0xeb,1,0x46,0xd0,0,0x48,2,0xb7,0x7f,0x68,0x86,0x85};
    std::copy(ext,ext+sizeof(ext),data.begin()+128);fix(data);
    return data;
}
}
