#include "standard_dv_frame.h"

#include <algorithm>
#include <iterator>
#include <utility>

namespace mpv {

std::optional<PreparedStandardDvFrame> StandardDvFrameAdapter::Prepare(
    const pleazyng_standard_dv_frame& frame, bool require_fel) const {
  if (frame.version != PLEAZYNG_STANDARD_DV_FRAME_VERSION || frame.size != sizeof(frame)) return std::nullopt;
  return Prepare(frame, require_fel, nullptr, 0);
}

std::optional<PreparedStandardDvFrame> StandardDvFrameAdapter::Prepare(
    const pleazyng_standard_dv_frame_v2& frame, bool require_fel) const {
  if (frame.frame.version != PLEAZYNG_STANDARD_DV_FRAME_VERSION_2 || frame.frame.size != sizeof(frame) ||
      frame.block_count > PLEAZYNG_STANDARD_DV_MAX_BLOCKS)
    return std::nullopt;
  return Prepare(frame.frame, require_fel, frame.blocks, frame.block_count);
}

std::optional<PreparedStandardDvFrame> StandardDvFrameAdapter::Prepare(
    const pleazyng_standard_dv_frame& frame, bool require_fel, const pleazyng_standard_dv_block* blocks,
    size_t block_count) const {
  constexpr uint32_t kKnownFlags = PLEAZYNG_STANDARD_DV_IPT | PLEAZYNG_STANDARD_DV_SCENE_REFRESH |
                                   PLEAZYNG_STANDARD_DV_ACTIVE_AREA | PLEAZYNG_STANDARD_DV_FEL_COMPOSED;
  const bool fel = frame.flags & PLEAZYNG_STANDARD_DV_FEL_COMPOSED;
  if (frame.sequence == 0 || frame.sequence < sequence_ || frame.width > 4096 || frame.height > 2160 ||
      frame.trim_count > PLEAZYNG_STANDARD_DV_MAX_TRIMS || (frame.flags & ~kKnownFlags) || (require_fel && !fel))
    return std::nullopt;
  if (frame.sequence == sequence_ && frame.pts_ns != pts_ns_) return std::nullopt;
  StandardDvMetadata meta;
  if (frame.flags & PLEAZYNG_STANDARD_DV_IPT) meta.space = StandardDvColorSpace::kIpt;
  meta.scene_refresh = frame.flags & PLEAZYNG_STANDARD_DV_SCENE_REFRESH;
  std::copy_n(frame.opponent_to_rgb_q13, meta.opponent_to_rgb_q13.size(), meta.opponent_to_rgb_q13.begin());
  std::copy_n(frame.rgb_to_lms_q14, meta.rgb_to_lms_q14.size(), meta.rgb_to_lms_q14.begin());
  meta.source_min_pq = frame.source_min_pq;
  meta.source_max_pq = frame.source_max_pq;
  meta.source_diagonal = frame.source_diagonal;
  std::copy_n(frame.level1, meta.level1.size(), meta.level1.begin());
  for (size_t index = 0; index < frame.trim_count; ++index) {
    auto& trim = meta.level2.emplace_back();
    std::copy_n(frame.trims[index], trim.size(), trim.begin());
  }
  if (frame.flags & PLEAZYNG_STANDARD_DV_ACTIVE_AREA) {
    auto& margins = meta.active_area.emplace();
    std::copy_n(frame.active_area, margins.size(), margins.begin());
  }
  if (block_count) meta.extended_blocks.assign(blocks, blocks + block_count);
  const bool repeat = frame.sequence == sequence_;
  if (repeat) meta.scene_refresh = metadata_.payload[1];
  const bool discontinuity =
      !repeat &&
      (frame.pts_ns < pts_ns_ || static_cast<uint64_t>(frame.pts_ns) - static_cast<uint64_t>(pts_ns_) > 100000000);
  auto packets = PrepareStandardDvPackets(meta, metadata_, discontinuity, frame.width, frame.height);
  if (!packets || (repeat && packets->next_state.payload != metadata_.payload)) return std::nullopt;
  return PreparedStandardDvFrame{frame.sequence, frame.pts_ns, fel, std::move(*packets)};
}

bool StandardDvFrameAdapter::Pack(
    const pleazyng_standard_dv_frame& frame, const PreparedStandardDvFrame& prepared, const uint16_t* rgba,
    size_t rgba_stride, size_t rgba_length, uint32_t* target, size_t target_stride, size_t target_length) const {
  if (!rgba || rgba_length < 4 || frame.sequence != prepared.sequence || frame.pts_ns != prepared.pts_ns) return false;
  const std::array<StandardDvPlane, 3> planes = {
      {{rgba, rgba_stride, rgba_length, 4},
       {rgba + 1, rgba_stride, rgba_length - 1, 4},
       {rgba + 2, rgba_stride, rgba_length - 2, 4}}};
  return PackStandardDvCarrier(
      planes, frame.width, frame.height, prepared.packets, target, target_stride, target_length);
}

void StandardDvFrameAdapter::Presented(PreparedStandardDvFrame frame) {
  if (frame.sequence < sequence_) return;
  sequence_ = frame.sequence;
  pts_ns_ = frame.pts_ns;
  metadata_ = std::move(frame.packets.next_state);
}

void StandardDvFrameAdapter::Reset() {
  sequence_ = 0;
  pts_ns_ = 0;
  metadata_ = {};
}

}  // namespace mpv
