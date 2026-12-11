#ifndef PLEAZY_LINUX_MPV_STANDARD_DV_CARRIER_H_
#define PLEAZY_LINUX_MPV_STANDARD_DV_CARRIER_H_

#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <vector>

#include "../../../shared/mpv/pleazyng_standard_dv_frame.h"

namespace mpv {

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
  // Promote only after completion of the corresponding DRM pageflip.
  StandardDvPacketState next_state;
};

// Builds a prospective metadata transmission without advancing prior state.
std::optional<StandardDvPacketBatch> PrepareStandardDvPackets(
    const StandardDvMetadata& metadata, const StandardDvPacketState& presented, bool refresh, int width, int height);

struct StandardDvPlane {
  // One unsigned 12-bit normalized opponent code in each uint16_t element.
  const uint16_t* samples = nullptr;
  size_t stride = 0;
  size_t length = 0;
  size_t step = 1;
};

// The three planes contain already reconstructed, placed 4:4:4 opponent
// samples from the same picture as the packet batch. Destination is Linux
// DRM_FORMAT_XRGB8888 on a little-endian host. Strides and lengths count words.
// The caller must discard the output buffer if packing fails.
bool PackStandardDvCarrier(
    const std::array<StandardDvPlane, 3>& planes, int width, int height, const StandardDvPacketBatch& packets,
    uint32_t* output, size_t output_stride, size_t output_length);

}  // namespace mpv

#endif
