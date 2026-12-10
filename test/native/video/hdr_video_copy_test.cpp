// SPDX-License-Identifier: GPL-3.0-or-later
#include "../../../native/video/hdr_video_copy.h"
#include "../../../native/video/video_viewport.h"
#include <cassert>
#include <limits>
#include <vector>
#include <cstdio>
using pleazyng::video::copyHdrVideo;
using plezy::steam::P010Frame;
int main() {
  const int width = 3840, height = 1600;
  std::vector<uint16_t> y(size_t(width + 8) * height), u(size_t(width / 2 + 8) * height / 2), v = u;
  for (size_t i = 0; i < y.size(); ++i) y[i] = uint16_t(i % 1024);
  std::fill(u.begin(), u.end(), 512); std::fill(v.begin(), v.end(), 513);
  pz_hdr_video_frame input{{reinterpret_cast<uint8_t*>(y.data()), reinterpret_cast<uint8_t*>(u.data()),
                            reinterpret_cast<uint8_t*>(v.data())},
                           {(width + 8) * 2, (width / 2 + 8) * 2, (width / 2 + 8) * 2}, width, height, 1,
                           {.708f,.292f,.170f,.797f,.131f,.046f,.3127f,.3290f,.005f,1000.f,800.f,400.f}};
  P010Frame frame;
  assert(copyHdrVideo(input, frame));
  assert(frame.valid() && frame.chromaLeft && frame.hasMasteringMetadata());
  for (int row = 0; row < height; ++row) for (int col = 0; col < width; ++col)
    assert(frame.planes[size_t(row) * width + col] == y[size_t(row) * (width + 8) + col] << 6);
  assert(frame.planes[size_t(width) * height] == 512 << 6);
  assert(frame.planes[size_t(width) * height * 5 / 4] == 513 << 6);
  assert(frame.mastering[9] == 1000 && frame.mastering[10] == 800);
  frame.mastering[9] = std::numeric_limits<float>::quiet_NaN();
  assert(!frame.hasMasteringMetadata());
  frame.mastering = {}; assert(!frame.hasMasteringMetadata());
  y[0] = 1024; assert(!copyHdrVideo(input, frame)); y[0] = 0;
  input.stride[1] = width - 2; assert(!copyHdrVideo(input, frame)); input.stride[1] = width + 16;
  input.width = 3839; assert(!copyHdrVideo(input, frame));
  input.width = 8192; assert(!copyHdrVideo(input, frame));
  auto fit = pleazyng::video::videoViewport(3840, 1600, 1920, 1080);
  assert(fit.x == 0 && fit.y == 140 && fit.width == 1920 && fit.height == 800);
  auto fill = pleazyng::video::videoViewport(3840, 1600, 1920, 1080, true);
  assert(std::abs(fill.x + 336) < .001f && fill.y == 0 && fill.height == 1080);
  auto zoom = pleazyng::video::videoViewport(3840, 1600, 1920, 1080, false, 2);
  assert(zoom.x == -960 && zoom.y == -260 && zoom.width == 3840 && zoom.height == 1600);
  auto invalid = pleazyng::video::videoViewport(3840, 1600, 1920, 1080, false, std::numeric_limits<float>::quiet_NaN());
  assert(invalid.y == fit.y && invalid.width == fit.width);
  assert(pleazyng::video::videoViewport(0, 1600, 1920, 1080).width == 0);
  puts("HDR frame transfer: native UHD PQ 10-bit gradients, padded strides, chroma, mastering metadata and bounds passed");
}
