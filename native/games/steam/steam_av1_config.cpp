// SPDX-License-Identifier: GPL-3.0-or-later
#include "steam_av1_config.h"

#include <algorithm>
#include <array>
#include <optional>

namespace plezy::steam {
namespace {
class Bits {
 public:
  Bits(const uint8_t* data, std::size_t size) : data_(data), limit_(size * 8) {}
  uint32_t read(unsigned count) {
    if (count > 32 || count > limit_ - position_) {
      valid_ = false;
      return 0;
    }
    uint32_t value = 0;
    while (count--) {
      value = (value << 1) | ((data_[position_ / 8] >> (7 - position_ % 8)) & 1);
      ++position_;
    }
    return value;
  }
  bool readUvlc() {
    unsigned zeros = 0;
    while (valid_ && !read(1)) {
      if (++zeros == 32) return false;
    }
    read(zeros);
    return valid_;
  }
  bool valid() const { return valid_; }

 private:
  const uint8_t* data_;
  std::size_t limit_, position_ = 0;
  bool valid_ = true;
};

// AV1 bitstream specification, section 6.4.1. The supported streaming format
// is one operating point, Main profile, and SDR. No host-selected operating
// point or color-space default is inferred from the requested stream settings.
std::optional<std::array<uint8_t, 4>> sequence(
    const uint8_t* data, std::size_t size, int maxWidth, int maxHeight) {
  Bits bits(data, size);
  const auto profile = bits.read(3);
  const bool still = bits.read(1);
  const bool reduced = bits.read(1);
  if (profile != 0 || (reduced && !still)) return std::nullopt;
  uint32_t level = 0, tier = 0;
  if (reduced) {
    level = bits.read(5);
  } else {
    bool decoderModel = false;
    unsigned bufferDelayBits = 0;
    if (bits.read(1)) {
      const auto units = bits.read(32);
      const auto scale = bits.read(32);
      if (!units || !scale || (bits.read(1) && !bits.readUvlc())) return std::nullopt;
      decoderModel = bits.read(1);
      if (decoderModel) {
        bufferDelayBits = bits.read(5) + 1;
        bits.read(32);
        bits.read(10);
      }
    }
    const bool initialDelay = bits.read(1);
    // One temporal/spatial operating point, including every layer.
    if (bits.read(5) != 0 || bits.read(12) != 0) return std::nullopt;
    level = bits.read(5);
    if (level > 7) tier = bits.read(1);
    if (decoderModel && bits.read(1)) {
      bits.read(bufferDelayBits);
      bits.read(bufferDelayBits);
      bits.read(1);
    }
    if (initialDelay && bits.read(1)) bits.read(4);
  }
  const unsigned widthBits = bits.read(4) + 1;
  const unsigned heightBits = bits.read(4) + 1;
  if (bits.read(widthBits) + 1 > unsigned(maxWidth) || bits.read(heightBits) + 1 > unsigned(maxHeight))
    return std::nullopt;
  if (!reduced && bits.read(1)) bits.read(7);  // Frame ID lengths.
  bits.read(3);  // Superblock, filter intra and intra edge filter.
  if (!reduced) {
    bits.read(4);  // Inter/intra compound, masks, warped motion, dual filter.
    const bool orderHints = bits.read(1);
    if (orderHints) bits.read(2);
    const bool screenTools = bits.read(1) || bits.read(1);
    if (screenTools && !bits.read(1)) bits.read(1);
    if (orderHints) bits.read(3);
  }
  bits.read(3);  // Super-resolution, CDEF and restoration.
  const auto highBitDepth = bits.read(1);
  const auto monochrome = bits.read(1);
  unsigned primaries = 2, transfer = 2, matrix = 2;
  if (bits.read(1)) {
    primaries = bits.read(8);
    transfer = bits.read(8);
    matrix = bits.read(8);
  }
  if (transfer == 16 || transfer == 18 || primaries == 9 || matrix == 9 || matrix == 10 ||
      (!monochrome && primaries == 1 && transfer == 13 && matrix == 0))
    return std::nullopt;
  bits.read(1);  // Color range.
  const auto position = monochrome ? 0 : bits.read(2);
  if (!monochrome) bits.read(1);  // Separate chroma delta-Q.
  bits.read(1);  // Film grain.
  if (!bits.valid() || position == 3) return std::nullopt;
  return std::array<uint8_t, 4>{0x81, static_cast<uint8_t>(level),
      static_cast<uint8_t>((tier << 7) | (highBitDepth << 6) | (monochrome << 4) | 0x0c | position), 0};
}
}  // namespace

Av1ConfigResult readAv1Config(
    const uint8_t* data, std::size_t size, int maxWidth, int maxHeight, bool extra, std::vector<uint8_t>& record) {
  record.clear();
  if (size == 0) return Av1ConfigResult::absent;
  if (!data || size > 8 * 1024 * 1024 || maxWidth < 1 || maxHeight < 1) return Av1ConfigResult::invalid;
  const bool wrapped = extra && size >= 4 && data[0] == 0x81;
  std::size_t position = wrapped ? 4 : 0;
  while (position < size) {
    const auto start = position;
    const uint8_t header = data[position++];
    if ((header & 0x81) || !(header & 2)) return Av1ConfigResult::invalid;
    if (header & 4) {
      if (position == size || (data[position++] & 7)) return Av1ConfigResult::invalid;
    }
    uint64_t payload = 0;
    bool ended = false;
    for (unsigned shift = 0; shift < 56 && position < size; shift += 7) {
      const uint8_t byte = data[position++];
      payload |= uint64_t(byte & 0x7f) << shift;
      if (!(byte & 0x80)) {
        ended = true;
        break;
      }
    }
    if (!ended || payload > size - position) return Av1ConfigResult::invalid;
    if ((header >> 3 & 15) == 1) {
      if (!record.empty() || payload > 4096) return Av1ConfigResult::invalid;
      const auto config = sequence(data + position, std::size_t(payload), maxWidth, maxHeight);
      if (!config || (wrapped && (!std::equal(config->begin(), config->begin() + 3, data) || (data[3] & 0xe0))))
        return Av1ConfigResult::invalid;
      record.assign(config->begin(), config->end());
      record.insert(record.end(), data + start, data + position + payload);
    }
    position += std::size_t(payload);
  }
  return record.empty() ? Av1ConfigResult::absent : Av1ConfigResult::valid;
}
}  // namespace plezy::steam
