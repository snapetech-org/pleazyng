// SPDX-License-Identifier: GPL-3.0-or-later
#include "../native/tv.hpp"
#include <cassert>

int main(){
    using namespace plztv;
    using Clock=CardFocus::Clock;
    auto start=Clock::time_point{};
    auto half=std::chrono::duration_cast<Clock::duration>(std::chrono::duration<float>(rowScroll/2));
    CardFocus card;
    assert(card.sample(false,false,start)==0);
    assert(card.sample(true,false,start)==0);
    auto lifted=card.sample(true,false,start+half);
    assert(std::abs(lifted-.875094f)<.0001f);
    assert(card.sample(false,false,start+half)==lifted);
    assert(std::abs(card.sample(false,false,start+2*half)-lifted*.124906f)<.0001f);
    assert(card.sample(false,false,start+4*half)==0);
    assert(card.sample(true,true,start+4*half)==1);
    assert(card.sample(false,true,start+4*half)==0);
    assert(card.sample(false,false,start+5*half)==0);
    for(float scale:posterScales){
        GridLayout grid(scale);
        float edge=grid.top+grid.pitch+grid.height;
        float resting=grid.captionBaseline(edge,0);
        assert(std::abs(grid.captionBaseline(edge,lifted)-resting-lifted*focusGrowth(grid.height))<.001f);
        assert(grid.captionBaseline(edge,1)+grid.titleLine+grid.yearLine-grid.yearSize<904);
    }
}
