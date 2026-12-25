// SPDX-License-Identifier: GPL-3.0-or-later
// Portable adaptation of Pleazyng's linux/runner/mpv/standard_dv_carrier
// at e420529d. PS5 builds use a sparse checkout without Linux or libmpv.
// This packs the picture and dynamic metadata, not the HDMI InfoFrame.
#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <vector>

#include <algorithm>
#include <limits>
#include <set>
#include <utility>

namespace plzdv {
enum {PLEAZYNG_STANDARD_DV_MAX_BLOCKS=32};
struct pleazyng_standard_dv_block {
  uint8_t level, length, data[32];
};

enum class StandardDvColorSpace { kYcc, kIpt };

struct StandardDvMetadata {
  StandardDvColorSpace space = StandardDvColorSpace::kYcc;
  bool scene_refresh = false;
  std::array<int16_t, 9> opponent_to_rgb_q13{};
  std::array<int16_t, 9> rgb_to_lms_q14{};
  uint16_t source_min_pq = 0;
  uint16_t source_max_pq = 0;
  uint16_t source_diagonal = 0;
  // Active-area order is left, right, top, bottom, in the placed raster.
  std::optional<std::array<uint16_t, 4>> active_area;
  // L1 carries minimum, maximum and average PQ in that order.
  std::array<uint16_t, 3> level1{};
  // L2 carries target peak, slope, offset, power, chroma, saturation and
  // multi-scale weight. The last word may carry the authored -1 sentinel.
  std::vector<std::array<uint16_t, 7>> level2;
  std::vector<pleazyng_standard_dv_block> extended_blocks;
};

struct StandardDvPacketState {
  std::vector<uint8_t> payload;
  uint8_t metadata_id = 0;
};

struct StandardDvPacketBatch {
  static constexpr size_t kPacketBytes = 128;
  static constexpr size_t kMaxPackets = 5;
  static constexpr size_t kPixelsPerPacket = 3072;
  std::array<std::array<uint8_t, kPacketBytes>, kMaxPackets> packets{};
  size_t count = 0;
  // Promote only after completion of the corresponding display flip.
  StandardDvPacketState next_state;
};

// Builds a prospective metadata transmission without advancing prior state.
inline std::optional<StandardDvPacketBatch> PrepareStandardDvPackets(
    const StandardDvMetadata& metadata, const StandardDvPacketState& presented, bool refresh, int width, int height);

namespace {

constexpr size_t kMetadataHeaderBytes = 71;
constexpr size_t kMetadataLimit = 512;
constexpr uint16_t kCodeMax = 4095;

void WriteWord(uint8_t* output, uint16_t word) {
  output[0] = word >> 8;
  output[1] = word & 0xff;
}

void WriteLong(uint8_t* output, uint32_t word) {
  WriteWord(output, word >> 16);
  WriteWord(output + 2, word & 0xffff);
}

uint32_t PacketCrc(const uint8_t* data, size_t size) {
  uint32_t crc = UINT32_MAX;
  for (size_t index = 0; index < size; ++index) {
    crc ^= uint32_t{data[index]} << 24;
    for (unsigned bit = 0; bit < 8; ++bit) {
      const bool carry = crc & 0x80000000;
      crc <<= 1;
      if (carry) crc ^= 0x04c11db7;
    }
  }
  return crc;
}

bool ValidRaster(int width, int height) {
  return width > 0 && width <= 4096 && (width % 2) == 0 && height > 0 && height <= 2160;
}

bool Invertible(const std::array<int16_t, 9>& matrix) {
  const auto [a, b, c, d, e, f, g, h, i] = matrix;
  return int64_t{a} * (int64_t{e} * i - int64_t{f} * h) - int64_t{b} * (int64_t{d} * i - int64_t{f} * g) + int64_t{c} * (int64_t{d} * h - int64_t{e} * g) != 0;
}

uint8_t* AppendBlock(std::vector<uint8_t>& payload, uint8_t level, size_t length) {
  if (payload[70] == PLEAZYNG_STANDARD_DV_MAX_BLOCKS || payload.size() + 5 + length > kMetadataLimit) return nullptr;
  const auto at = payload.size();
  payload.resize(at + 5 + length);
  WriteLong(payload.data() + at, length);
  payload[at + 4] = level;
  ++payload[70];
  return payload.data() + at + 5;
}

template <size_t N>
bool AppendWords(std::vector<uint8_t>& payload, uint8_t level, const std::array<uint16_t, N>& values) {
  auto* output = AppendBlock(payload, level, 2 * N);
  if (!output) return false;
  for (size_t index = 0; index < N; ++index) WriteWord(output + 2 * index, values[index]);
  return true;
}

bool ValidExtendedBlock(const pleazyng_standard_dv_block& block) {
  const auto n = block.length;
  switch (block.level) {
    case 3:
      return n == 6;
    case 4:
      return n == 4;
    case 8:
      return n == 13 || n == 15 || n == 17 || n == 23 || n == 29;
    case 9:
      return n == (block.data[0] == 255 ? 17 : 1);
    case 10:
      return n == (block.data[5] == 255 ? 22 : 6);
    case 11:
      return n == 4 && block.data[0] <= 15 && !(block.data[1] & 7) && !block.data[2] && !block.data[3];
    case 254:
      return n == 2;
    default:
      return false;
  }
}

bool AppendExtendedBlock(std::vector<uint8_t>& payload, const pleazyng_standard_dv_block& block) {
  auto* output = AppendBlock(payload, block.level, block.length);
  if (!output) return false;
  std::copy_n(block.data, block.length, output);
  return true;
}

std::vector<uint8_t> BuildPayload(const StandardDvMetadata& meta, bool refresh, int width, int height) {
  if (meta.source_min_pq > meta.source_max_pq || meta.source_max_pq > kCodeMax ||
      !Invertible(meta.opponent_to_rgb_q13) || !Invertible(meta.rgb_to_lms_q14) || meta.level1[0] > meta.level1[2] ||
      meta.level1[2] > meta.level1[1] || meta.level1[1] > kCodeMax ||
      meta.level2.size() > (kMetadataLimit - kMetadataHeaderBytes) / 19 ||
      meta.extended_blocks.size() > PLEAZYNG_STANDARD_DV_MAX_BLOCKS)
    return {};
  if (meta.active_area) {
    const auto& [left, right, top, bottom] = *meta.active_area;
    if (left + right >= width || top + bottom >= height || left > kCodeMax || right > kCodeMax) return {};
  }
  const bool ipt = meta.space == StandardDvColorSpace::kIpt;
  std::vector<uint8_t> payload(kMetadataHeaderBytes, 0);
  payload[1] = refresh;
  for (size_t index = 0; index < 9; ++index) {
    WriteWord(payload.data() + 2 + 2 * index, meta.opponent_to_rgb_q13[index]);
    WriteWord(payload.data() + 32 + 2 * index, meta.rgb_to_lms_q14[index]);
  }
  WriteLong(payload.data() + 20, ipt ? 0 : (1u << 24));
  WriteLong(payload.data() + 24, 1u << 27);
  WriteLong(payload.data() + 28, 1u << 27);
  WriteWord(payload.data() + 50, UINT16_MAX);
  payload[60] = 12;
  payload[61] = ipt ? 2 : 0;
  payload[62] = 1;
  payload[63] = 1;
  WriteWord(payload.data() + 64, meta.source_min_pq);
  WriteWord(payload.data() + 66, meta.source_max_pq);
  WriteWord(payload.data() + 68, meta.source_diagonal);
  if (!AppendWords(payload, 1, meta.level1)) return {};
  std::set<uint16_t> trim_peaks;
  for (const auto& trim : meta.level2) {
    if (!trim_peaks.insert(trim.front()).second ||
        std::any_of(trim.begin(), trim.end() - 1, [](uint16_t word) { return word > kCodeMax; }) ||
        (trim.back() > kCodeMax && trim.back() != UINT16_MAX) || !AppendWords(payload, 2, trim))
      return {};
  }
  std::set<std::pair<uint8_t, uint8_t>> keys;
  std::vector<const pleazyng_standard_dv_block*> cm4;
  for (const auto& block : meta.extended_blocks) {
    const uint8_t index = block.level == 8 || block.level == 10 ? block.data[0] : 0;
    if (!ValidExtendedBlock(block) || !keys.emplace(block.level, index).second) return {};
    if (block.level == 4) {
      if (!AppendExtendedBlock(payload, block)) return {};
    } else {
      cm4.push_back(&block);
    }
  }
  if (meta.active_area && !AppendWords(payload, 5, *meta.active_area)) return {};
  std::stable_sort(cm4.begin(), cm4.end(), [](const auto* a, const auto* b) { return a->level < b->level; });
  for (const auto* block : cm4) {
    if (!AppendExtendedBlock(payload, *block)) return {};
  }
  return payload;
}

}  // namespace

inline std::optional<StandardDvPacketBatch> PrepareStandardDvPackets(
    const StandardDvMetadata& metadata, const StandardDvPacketState& presented, bool refresh, int width, int height) {
  if (!ValidRaster(width, height) || presented.metadata_id > 15) return std::nullopt;
  StandardDvPacketBatch batch;
  auto& next = batch.next_state;
  next.payload = BuildPayload(metadata, refresh || presented.payload.empty() || metadata.scene_refresh, width, height);
  if (next.payload.empty()) return std::nullopt;
  next.metadata_id = (presented.metadata_id + (!presented.payload.empty() && presented.payload != next.payload)) & 15;
  size_t remaining = next.payload.size();
  for (auto& packet : batch.packets) {
    const bool first = batch.count == 0;
    const size_t data_offset = first ? 5 : 3;
    const size_t crc_offset = packet.size() - sizeof(uint32_t);
    const size_t data_size = std::min(remaining, crc_offset - data_offset);
    const bool last = data_size == remaining;
    packet[0] = (first ? (last ? 0 : 1) : (last ? 3 : 2)) << 6;
    packet[1] = (next.metadata_id << 4) | next.metadata_id;
    if (first) WriteWord(packet.data() + 3, static_cast<uint16_t>(next.payload.size()));
    std::copy_n(next.payload.end() - remaining, data_size, packet.begin() + data_offset);
    WriteLong(packet.data() + crc_offset, PacketCrc(packet.data(), crc_offset));
    ++batch.count;
    remaining -= data_size;
    if (last) break;
  }
  if (remaining || batch.count * StandardDvPacketBatch::kPixelsPerPacket > static_cast<size_t>(width) * height)
    return std::nullopt;
  return batch;
}

inline uint32_t CarrierPixel(const StandardDvPacketBatch& packets,size_t pixel,uint32_t y,uint32_t c){
  if(pixel<packets.count*StandardDvPacketBatch::kPixelsPerPacket){
    const auto& packet=packets.packets[pixel/StandardDvPacketBatch::kPixelsPerPacket];
    const unsigned bit=pixel%(8u*packet.size());
    const unsigned data=(packet[bit/8]>>(7-bit%8))&1u;
    c=(c&~1u)|(data^__builtin_parity((c>>1)^y));
  }
  return ((c>>4)<<16)|((y>>4)<<8)|((c&15)<<4)|(y&15);
}
} // namespace plzdv
