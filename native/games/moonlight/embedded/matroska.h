// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <array>
#include <cstdint>
#include <initializer_list>
#include <stdexcept>
#include <vector>

namespace plezy::moonlight::matroska {
using Bytes = std::vector<uint8_t>;

inline void append(Bytes& out, const Bytes& value) { out.insert(out.end(), value.begin(), value.end()); }

inline Bytes integer(uint64_t n) {
  Bytes out;
  do {
    out.insert(out.begin(), uint8_t(n));
    n >>= 8;
  } while (n);
  return out;
}

inline Bytes element(uint32_t id, const Bytes& value) {
  auto out = integer(id);
  unsigned width = 1;
  while (width < 8 && value.size() >= (uint64_t(1) << (7 * width)) - 1) ++width;
  append(out, integer(value.size() | (uint64_t(1) << (7 * width))));
  append(out, value);
  return out;
}

inline Bytes sequence(uint32_t id, std::initializer_list<Bytes> elements) {
  Bytes body;
  for (const auto& part : elements) append(body, part);
  return element(id, body);
}

inline Bytes header(int width, int height, const Bytes& sps, const Bytes& pps) {
  if (sps.size() < 4 || pps.empty() || sps.size() > 65535 || pps.size() > 65535)
    throw std::invalid_argument("Invalid AVC configuration");
  Bytes config{1, sps[1], sps[2], sps[3], 0xff, 0xe1, uint8_t(sps.size() >> 8), uint8_t(sps.size())};
  append(config, sps);
  append(config, {1, uint8_t(pps.size() >> 8), uint8_t(pps.size())});
  append(config, pps);
  auto out = sequence(0x1a45dfa3, {element(0x4286, {1}), element(0x42f7, {1}), element(0x42f2, {4}),
      element(0x42f3, {8}), element(0x4282, {'m','a','t','r','o','s','k','a'}),
      element(0x4287, {4}), element(0x4285, {2})});
  append(out, {0x18, 0x53, 0x80, 0x67, 0x01, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff});
  append(out, sequence(0x1549a966, {element(0x2ad7b1, integer(1000000)),
      element(0x4d80, {'P','l','e','a','z','y','n','g'}), element(0x5741, {'P','l','e','a','z','y','n','g'})}));
  const auto video = sequence(0xae, {element(0xd7, {1}), element(0x73c5, {1}), element(0x83, {1}),
      element(0x86, {'V','_','M','P','E','G','4','/','I','S','O','/','A','V','C'}), element(0x63a2, config),
      sequence(0xe0, {element(0xb0, integer(width)), element(0xba, integer(height))})});
  const auto audio = sequence(0xae, {element(0xd7, {2}), element(0x73c5, {2}), element(0x83, {2}),
      element(0x86, {'A','_','P','C','M','/','I','N','T','/','L','I','T'}),
      sequence(0xe1, {element(0xb5, {0x47, 0x3b, 0x80, 0x00}), element(0x9f, {2}), element(0x6264, {16})})});
  append(out, sequence(0x1654ae6b, {video, audio}));
  return out;
}

inline Bytes packet(uint64_t ms, uint8_t track, bool key, const Bytes& data) {
  Bytes block{uint8_t(0x80 | track), 0, 0, uint8_t(key ? 0x80 : 0)};
  append(block, data);
  return sequence(0x1f43b675, {element(0xe7, integer(ms)), element(0xa3, block)});
}
}
