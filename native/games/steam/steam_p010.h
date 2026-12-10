// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <cmath>
#include <vector>

namespace plezy::steam {
struct P010Frame {
  uint32_t width = 0, height = 0, id = 0;
  // Tight R16 luma, Cb and Cr planes in that order, retaining the top 10 bits.
  std::vector<uint16_t> planes;
  bool chromaLeft = false;
  // Rxy, Gxy, Bxy, Wxy, min/max mastering luminance, MaxCLL, MaxFALL.
  std::array<float, 12> mastering{};

  bool hasMasteringMetadata() const {
    for (float value : mastering) if (!std::isfinite(value) || value < 0) return false;
    for (size_t i = 0; i < 8; i += 2)
      if (mastering[i] > 1 || mastering[i + 1] > 1 || mastering[i] + mastering[i + 1] > 1.001f) return false;
    return mastering[6] > 0 && mastering[7] > 0 && mastering[9] > mastering[8] &&
           mastering[9] <= 10000 && mastering[10] <= 10000 && mastering[11] <= 10000;
  }

  bool valid() const {
    return width >= 2 && height >= 2 && width <= 3840 && height <= 2160 &&
           !(width & 1) && !(height & 1) && planes.size() == std::size_t(width) * height * 3 / 2;
  }
};

inline bool copyP010Planes(P010Frame& picture, const uint8_t* y, int yStride, const uint8_t* uv, int uvStride) {
  if (!y || !uv || !picture.width || !picture.height || picture.width > 3840 || picture.height > 2160 ||
      (picture.width & 1) || (picture.height & 1))
    return false;
  const auto rowSize = int(picture.width) * 2;
  if (yStride < rowSize || uvStride < rowSize || yStride > 32768 || uvStride > 32768) return false;
  const std::size_t count = std::size_t(picture.width) * picture.height;
  picture.planes.resize(count * 3 / 2);
  for (uint32_t row = 0; row < picture.height; ++row)
    std::memcpy(picture.planes.data() + std::size_t(row) * picture.width,
                y + std::size_t(row) * yStride, rowSize);
  auto* cb = picture.planes.data() + count;
  auto* cr = cb + count / 4;
  for (uint32_t row = 0; row < picture.height / 2; ++row) {
    const auto* source = uv + std::size_t(row) * uvStride;
    for (uint32_t col = 0; col < picture.width / 2; ++col) {
      std::memcpy(cb++, source + col * 4, 2);
      std::memcpy(cr++, source + col * 4 + 2, 2);
    }
  }
  return true;
}
}  // namespace plezy::steam
