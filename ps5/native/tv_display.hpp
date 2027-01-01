// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <algorithm>
#include "tv_theme.hpp"
#include <array>
#include <string>
#include <vector>

namespace plztv {
struct DisplayOptions {
    static constexpr std::array<int,5> scales{80,90,100,110,120};
    static constexpr std::array<int,6> delays{1,5,10,15,30,60};
    static constexpr std::array<const char*,10> themes{"System","Light","Dark","OLED","Ember","Glacier","Forest","Plum","Paper","Custom"};
    ThemeColors custom=presets[0];
    bool hasCustom=false;
    int percent=100,theme=0,delay=5;
    bool saver=false;
    std::array<int,4> inset{}; // left, top, right, bottom in thousandths
    std::vector<std::string> libraries; // opaque profile-scoped library digests
    struct Fit {float scale,x,y;};
    Fit fit()const{
        float scale=1.f-std::max(inset[0]+inset[2],inset[1]+inset[3])*.001f;
        return {scale,960*(1.f-scale+(inset[0]-inset[2])*.001f),
                      540*(1.f-scale+(inset[1]-inset[3])*.001f)};
    }
    bool selected(const std::string& id)const{
        return libraries.empty() || std::find(libraries.begin(),libraries.end(),id)!=libraries.end();
    }
};
}
