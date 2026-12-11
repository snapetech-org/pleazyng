#ifndef PLEAZY_LINUX_MPV_STANDARD_DV_FRAME_H_
#define PLEAZY_LINUX_MPV_STANDARD_DV_FRAME_H_

#include "standard_dv_carrier.h"
#include "../../../shared/mpv/pleazyng_standard_dv_frame.h"

namespace mpv {

struct PreparedStandardDvFrame {
  uint64_t sequence;
  int64_t pts_ns;
  bool fel_composed;
  StandardDvPacketBatch packets;
};

// Keep this state with the lease, not the renderer. Preparing (or rejecting)
// a frame never changes the metadata last observed by the sink.
class StandardDvFrameAdapter {
 public:
  std::optional<PreparedStandardDvFrame> Prepare(const pleazyng_standard_dv_frame& frame, bool require_fel) const;
  bool Pack(
      const pleazyng_standard_dv_frame& frame, const PreparedStandardDvFrame& prepared,
      const uint16_t* rgba, size_t rgba_stride, size_t rgba_length,
      uint32_t* target, size_t target_stride, size_t target_length) const;
  void Presented(PreparedStandardDvFrame frame);
  void Reset();

 private:
  uint64_t sequence_ = 0;
  int64_t pts_ns_ = 0;
  StandardDvPacketState metadata_;
};

}  // namespace mpv

#endif
