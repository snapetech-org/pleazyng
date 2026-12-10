// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <algorithm>
#include <cmath>
namespace pleazyng::video {
struct VideoViewport { float x, y, width, height; };
// The scissor remains the destination extent. Zoom and fill crop the picture
// inside that aperture instead of drawing outside the Flutter video area.
inline VideoViewport videoViewport(float width, float height, float outputWidth, float outputHeight,
                                   bool cover = false, float zoom = 1.0f) {
  if (width <= 0 || height <= 0 || outputWidth <= 0 || outputHeight <= 0) return {};
  const float x = outputWidth / width, y = outputHeight / height;
  const float scale = (cover ? std::max(x, y) : std::min(x, y)) *
      (std::isfinite(zoom) ? std::clamp(zoom, 0.5f, 2.0f) : 1.0f);
  return {(outputWidth - width * scale) / 2, (outputHeight - height * scale) / 2,
          width * scale, height * scale};
}
}
