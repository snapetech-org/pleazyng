// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stdint.h>

// Shared by the C decoder and C++ diagnostics. All times are microseconds.
typedef struct {
    int width,height,quality;
    int64_t latest,interval,frames,late,maximum,total,budget,aborted;
    int graph_width,graph_height;
    int64_t skipped;
} plz_anvil_stats;
