// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "../../scripts/tv_mpv/hdr_video.h"
#include "../games/steam/steam_p010.h"
#include <algorithm>
#include <cmath>
#include <cstring>
namespace pleazyng::video {
inline bool copyHdrVideo(const pz_hdr_video_frame& frame, plezy::steam::P010Frame& picture) {
  if (frame.width < 2 || frame.height < 2 || frame.width > 3840 || frame.height > 2160 ||
      (frame.width & 1) || (frame.height & 1)) return false;
  for (int p = 0; p < 3; ++p) {
    const int width = p ? frame.width / 2 : frame.width;
    if (!frame.data[p] || frame.stride[p] < width * 2 || frame.stride[p] > 32768) return false;
  }
  picture.width = frame.width;
  picture.height = frame.height;
  picture.chromaLeft = frame.chroma_left != 0;
  picture.planes.resize(size_t(frame.width) * frame.height * 3 / 2);
  size_t offset = 0;
  for (int p = 0; p < 3; ++p) {
    const int width = p ? frame.width / 2 : frame.width, height = p ? frame.height / 2 : frame.height;
    for (int y = 0; y < height; ++y) for (int x = 0; x < width; ++x) {
      uint16_t value;
      std::memcpy(&value, frame.data[p] + size_t(y) * frame.stride[p] + size_t(x) * 2, 2);
      if (value > 1023) return false;
      picture.planes[offset++] = uint16_t(value << 6);
    }
  }
  std::copy(std::begin(frame.mastering), std::end(frame.mastering), picture.mastering.begin());
  return picture.valid();
}
}
