// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <cstdint>

namespace pleazyng {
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
