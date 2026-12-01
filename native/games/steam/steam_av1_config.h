// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

namespace plezy::steam {
enum class Av1ConfigResult { absent, valid, invalid };

// Reads a low-overhead temporal unit or, for out-of-band setup, config OBUs
// preceded by an optional av1C record. Builds a VideoToolbox-compatible av1C
// from the actual sequence. The Apple texture path accepts Main-profile SDR.
Av1ConfigResult readAv1Config(
    const uint8_t* data, std::size_t size, int maxWidth, int maxHeight, bool extra, std::vector<uint8_t>& record);
}  // namespace plezy::steam
