// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

namespace plezy::steam {
// Steam passes an assembled temporal unit. A host may send config OBUs
// separately, including in an AV1CodecConfigurationRecord.
inline std::vector<uint8_t> av1TemporalUnit(
    std::vector<uint8_t> bytes, const std::vector<uint8_t>& config, bool firstKeyframe) {
  const std::size_t offset = config.size() >= 4 && config[0] == 0x81 ? 4 : 0;
  if (!firstKeyframe || config.size() == offset) return bytes;
  std::vector<uint8_t> unit;
  unit.reserve(config.size() - offset + bytes.size());
  unit.insert(unit.end(), config.begin() + offset, config.end());
  unit.insert(unit.end(), bytes.begin(), bytes.end());
  return unit;
}
}  // namespace plezy::steam
