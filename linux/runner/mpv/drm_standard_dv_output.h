#ifndef PLEAZYNG_DRM_STANDARD_DV_OUTPUT_H_
#define PLEAZYNG_DRM_STANDARD_DV_OUTPUT_H_

#include "drm_atomic_presenter.h"
#include "standard_dv_frame.h"

namespace mpv {

// The lease owns the actual framebuffer IDs and GEM handles. Closing the
// lease releases them. A worker reference keeps the mapping valid if the lease
// is revoked while the worker is filling a candidate buffer.
class DrmStandardDvBuffer {
 public:
  static std::shared_ptr<DrmStandardDvBuffer> Create(int fd, uint32_t width, uint32_t height);
  ~DrmStandardDvBuffer();
  DrmStandardDvBuffer(const DrmStandardDvBuffer&) = delete;
  DrmStandardDvBuffer& operator=(const DrmStandardDvBuffer&) = delete;

  uint32_t* pixels() const { return pixels_; }
  size_t stride() const { return stride_; }
  size_t length() const { return length_; }

 private:
  friend class DrmStandardDvOutput;
  DrmStandardDvBuffer() = default;
  uint32_t framebuffer_ = 0;
  uint32_t* pixels_ = nullptr;
  size_t stride_ = 0;
  size_t length_ = 0;
  bool in_scanout_ = false;
};

class DrmStandardDvOutput {
 public:
  bool Configure(DrmAtomicPresenter& presenter, uint32_t connector, uint32_t width, uint32_t height, double fps);
  std::shared_ptr<DrmStandardDvBuffer> Acquire() const;
  bool Submit(
      DrmAtomicPresenter& presenter, const std::shared_ptr<DrmStandardDvBuffer>& buffer, PreparedStandardDvFrame frame);
  bool Acknowledge(DrmAtomicPresenter& presenter);
  const StandardDvFrameAdapter& adapter() const { return adapter_; }

 private:
  std::array<std::shared_ptr<DrmStandardDvBuffer>, 2> buffers_;
  uint32_t width_ = 0;
  uint32_t height_ = 0;
  uint64_t accepted_ = 0;
  StandardDvFrameAdapter adapter_;
  std::optional<PreparedStandardDvFrame> pending_;
};

}  // namespace mpv

#endif
