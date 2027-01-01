// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <cstdint>

namespace pleazyng {
// Ignore ordinary container rounding, but keep the tolerance proportional
// for short clips. A missing duration carries no evidence of a changed cut.
constexpr bool compatibleResumeLength(double originalMs,double selectedMs) {
    if(originalMs==0 || selectedMs==0)return true;
    const double delta=originalMs>selectedMs?originalMs-selectedMs:selectedMs-originalMs;
    return delta<=1000 && delta<=originalMs/50 && delta<=selectedMs/50;
}

// MediaBrowser sends 100 ns ticks. Plex sends milliseconds. Bound the
// wire number before converting or multiplying, even without a duration.
constexpr std::int64_t resumeTicks(double position, double duration, bool plex = false) {
    constexpr std::int64_t limit = 1000000000000000LL;
    const int scale = plex ? 10000 : 1;
    if (!(position > 0 && position < limit / scale)) return 0;
    if (duration > 0 && position >= duration) return 0;
    const auto whole = static_cast<std::int64_t>(position);
    return position == whole ? whole * scale : 0;
}
}
