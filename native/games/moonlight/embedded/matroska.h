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

inline Bytes avcConfiguration(const Bytes& sps, const Bytes& pps) {
  if (sps.size() < 4 || pps.empty() || sps.size() > 65535 || pps.size() > 65535)
    return {};
  Bytes config{1, sps[1], sps[2], sps[3], 0xff, 0xe1, uint8_t(sps.size() >> 8), uint8_t(sps.size())};
  append(config, sps);
  append(config, {1, uint8_t(pps.size() >> 8), uint8_t(pps.size())});
  append(config, pps);
  return config;
}

// HEVCDecoderConfigurationRecord, ISO/IEC 14496-15. Read the fields that
// depend on the actual SPS instead of declaring every stream Main/8-bit.
inline Bytes hevcConfiguration(const std::array<Bytes, 3>& parameters) {
  for (const auto& parameter : parameters)
    if (parameter.size() < 2 || parameter.size() > 65535) return {};
  Bytes rbsp;
  unsigned zeroes = 0;
  for (size_t i = 2; i < parameters[1].size(); ++i) {
    const auto byte = parameters[1][i];
    if (zeroes == 2 && byte == 3) {
      zeroes = 0;
      continue;
    }
    rbsp.push_back(byte);
    zeroes = byte == 0 ? zeroes + 1 : 0;
  }
  if (rbsp.size() < 14) return {};
  const auto layers = (rbsp[0] >> 1) & 7;
  if (layers > 6) return {};
  size_t bit = 13 * 8;
  const auto read = [&](unsigned bits) {
    if (bit + bits > rbsp.size() * 8) throw std::invalid_argument("Truncated HEVC SPS");
    unsigned value = 0;
    while (bits--) {
      value = (value << 1) | ((rbsp[bit / 8] >> (7 - bit % 8)) & 1);
      ++bit;
    }
    return value;
  };
  const auto ue = [&]() {
    unsigned leading = 0;
    while (!read(1)) {
      if (++leading > 24) throw std::invalid_argument("Invalid HEVC SPS");
    }
    return (1u << leading) - 1 + read(leading);
  };
  unsigned chroma, lumaDepth, chromaDepth;
  try {
    std::array<unsigned, 7> layerFlags{};
    for (int index = 0; index < layers; ++index) layerFlags[index] = read(2);
    if (layers) read((8 - layers) * 2);
    for (int index = 0; index < layers; ++index) {
      if (layerFlags[index] & 2) { read(32); read(32); read(24); }
      if (layerFlags[index] & 1) read(8);
    }
    ue();  // sps_seq_parameter_set_id
    chroma = ue();
    if (chroma > 3) return {};
    if (chroma == 3) read(1);
    ue(); ue();  // dimensions
    if (read(1)) for (int index = 0; index < 4; ++index) ue();
    lumaDepth = ue();
    chromaDepth = ue();
    if (lumaDepth > 7 || chromaDepth > 7) return {};
  } catch (const std::invalid_argument&) { return {}; }
  Bytes config{1};
  config.insert(config.end(), rbsp.begin() + 1, rbsp.begin() + 13);
  append(config, {0xf0, 0, 0xfc, uint8_t(0xfc | chroma), uint8_t(0xf8 | lumaDepth), uint8_t(0xf8 | chromaDepth),
                  0, 0, uint8_t(((layers + 1) << 3) | ((rbsp[0] & 1) << 2) | 3), 3});
  for (unsigned index = 0; index < parameters.size(); ++index) {
    auto& nal = parameters[index];
    append(config, {uint8_t(0x80 | (32 + index)), 0, 1, uint8_t(nal.size() >> 8), uint8_t(nal.size())});
    append(config, nal);
  }
  return config;
}

inline Bytes bgraConfiguration(int width, int height) {
  // BITMAPINFOHEADER, top-down BGRA.
  Bytes header;
  const auto le32 = [&](uint32_t value) {
    append(header, {uint8_t(value), uint8_t(value >> 8), uint8_t(value >> 16), uint8_t(value >> 24)});
  };
  le32(40);
  le32(width);
  le32(static_cast<uint32_t>(-height));
  append(header, {1, 0, 32, 0, 'B', 'G', 'R', 'A'});
  le32(width * height * 4);
  header.resize(40, 0);
  return header;
}

inline Bytes header(int width, int height, const Bytes& config, bool hevc, int channels, bool bgra = false, bool av1 = false) {
  auto out = sequence(0x1a45dfa3, {element(0x4286, {1}), element(0x42f7, {1}), element(0x42f2, {4}),
      element(0x42f3, {8}), element(0x4282, {'m','a','t','r','o','s','k','a'}),
      element(0x4287, {4}), element(0x4285, {2})});
  append(out, {0x18, 0x53, 0x80, 0x67, 0x01, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff});
  append(out, sequence(0x1549a966, {element(0x2ad7b1, integer(1000000)),
      element(0x4d80, {'P','l','e','a','z','y','n','g'}), element(0x5741, {'P','l','e','a','z','y','n','g'})}));
  const auto codec = bgra ? Bytes{'V','_','M','S','/','V','F','W','/','F','O','U','R','C','C'} :
      av1 ? Bytes{'V','_','A','V','1'} :
      hevc ? Bytes{'V','_','M','P','E','G','H','/','I','S','O','/','H','E','V','C'} :
      Bytes{'V','_','M','P','E','G','4','/','I','S','O','/','A','V','C'};
  const auto video = sequence(0xae, {element(0xd7, {1}), element(0x73c5, {1}), element(0x83, {1}),
      element(0x86, codec), element(0x63a2, config),
      sequence(0xe0, {element(0xb0, integer(width)), element(0xba, integer(height))})});
  const auto audio = sequence(0xae, {element(0xd7, {2}), element(0x73c5, {2}), element(0x83, {2}),
      element(0x86, {'A','_','P','C','M','/','I','N','T','/','L','I','T'}),
      sequence(0xe1, {element(0xb5, {0x47, 0x3b, 0x80, 0x00}), element(0x9f, integer(channels)), element(0x6264, {16})})});
  append(out, width > 0 && height > 0 ? sequence(0x1654ae6b, {video, audio}) : sequence(0x1654ae6b, {audio}));
  return out;
}

inline Bytes packet(uint64_t ms, uint8_t track, bool key, const Bytes& data) {
  Bytes block{uint8_t(0x80 | track), 0, 0, uint8_t(key ? 0x80 : 0)};
  append(block, data);
  return sequence(0x1f43b675, {element(0xe7, integer(ms)), element(0xa3, block)});
}
}
