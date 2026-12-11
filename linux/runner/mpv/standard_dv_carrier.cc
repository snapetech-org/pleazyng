#include "standard_dv_carrier.h"

#include <algorithm>
#include <limits>
#include <set>
#include <utility>

namespace mpv {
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

bool FitsRaster(size_t stride, size_t length, size_t width, size_t height) {
  return stride >= width && stride <= std::numeric_limits<size_t>::max() / height &&
         length >= stride * (height - 1) + width;
}

bool Invertible(const std::array<int16_t, 9>& matrix) {
  const auto [a, b, c, d, e, f, g, h, i] = matrix;
  return int64_t{a} * (e * i - f * h) - int64_t{b} * (d * i - f * g) + int64_t{c} * (d * h - e * g) != 0;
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

std::optional<StandardDvPacketBatch> PrepareStandardDvPackets(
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

bool PackStandardDvCarrier(
    const std::array<StandardDvPlane, 3>& planes, int width, int height, const StandardDvPacketBatch& packets,
    uint32_t* output, size_t output_stride, size_t output_length) {
  if (!ValidRaster(width, height) || !output || !FitsRaster(output_stride, output_length, width, height) ||
      packets.count == 0 || packets.count > packets.packets.size() ||
      packets.count * StandardDvPacketBatch::kPixelsPerPacket > static_cast<size_t>(width) * height)
    return false;
  for (const auto& plane : planes) {
    if (!plane.samples || !plane.step || plane.step > 4 ||
        !FitsRaster(plane.stride, plane.length, (width - 1) * plane.step + 1, height))
      return false;
  }
  const size_t metadata_pixels = packets.count * StandardDvPacketBatch::kPixelsPerPacket;
  size_t pixel = 0;
  for (int row = 0; row < height; ++row) {
    const auto* luma = planes[0].samples + row * planes[0].stride;
    const auto* cb = planes[1].samples + row * planes[1].stride;
    const auto* cr = planes[2].samples + row * planes[2].stride;
    auto* target = output + row * output_stride;
    for (int col = 0; col < width; col += 2) {
      const uint16_t y0 = luma[col * planes[0].step], y1 = luma[(col + 1) * planes[0].step];
      const uint16_t cb0 = cb[col * planes[1].step], cb1 = cb[(col + 1) * planes[1].step];
      const uint16_t cr0 = cr[col * planes[2].step], cr1 = cr[(col + 1) * planes[2].step];
      if ((y0 | y1 | cb0 | cb1 | cr0 | cr1) > kCodeMax) return false;
      const uint32_t chroma[2] = {(cb0 + cb1 + 1u) / 2u, (cr0 + cr1 + 1u) / 2u};
      for (int component = 0; component < 2; ++component, ++pixel) {
        const uint32_t y = component ? y1 : y0;
        uint32_t c = chroma[component];
        if (pixel < metadata_pixels) {
          const auto& packet = packets.packets[pixel / StandardDvPacketBatch::kPixelsPerPacket];
          const unsigned bit = pixel % (8u * packet.size());
          const unsigned data = (packet[bit / 8] >> (7 - bit % 8)) & 1u;
          c = (c & ~1u) | (data ^ __builtin_parity((c >> 1) ^ y));
        }
        target[col + component] = ((c >> 4) << 16) | ((y >> 4) << 8) | ((c & 15) << 4) | (y & 15);
      }
    }
  }
  return true;
}

}  // namespace mpv
