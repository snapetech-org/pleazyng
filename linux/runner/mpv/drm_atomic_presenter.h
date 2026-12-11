#ifndef PLEAZYNG_DRM_ATOMIC_PRESENTER_H_
#define PLEAZYNG_DRM_ATOMIC_PRESENTER_H_

#include <drm_mode.h>
#include <sys/types.h>

#include <cstddef>
#include <cstdint>
#include <functional>
#include <memory>
#include <string>

#include "drm_dv_connector.h"

namespace mpv {

enum class DrmOutputEncoding { kOrdinary, kStandardDolbyVision };

// A framebuffer created on this lease's DRM descriptor. On successful Submit,
// ownership of its storage passes to the presenter until retire is called.
// reusable=false means output completion could not be established: discard the
// buffer rather than putting it back into a rendering pool. Callbacks must not
// throw or reenter the presenter. A rejected Submit does not call retire.
struct DrmScanoutFrame {
  uint32_t framebuffer = 0;
  uint32_t width = 0;
  uint32_t height = 0;
  std::function<void(bool reusable)> retire;
};

// Single-threaded atomic KMS owner for a granted DRM lease. This owns the fd,
// never opens a device or acquires DRM master, and closes it before abandoning
// any frame whose scanout completion is uncertain. The caller must not read
// events or submit competing transactions on fd().
//
class DrmAtomicPresenter {
 public:
  using ReadEvents = ssize_t (*)(int, void*, size_t);
  explicit DrmAtomicPresenter(int owned_fd, DrmIoctl ioctl = nullptr, ReadEvents read_events = nullptr);
  ~DrmAtomicPresenter();
  DrmAtomicPresenter(const DrmAtomicPresenter&) = delete;
  DrmAtomicPresenter& operator=(const DrmAtomicPresenter&) = delete;

  // Configure only an inactive presenter with an exact advertised timing and
  // connector/CRTC/primary-plane IDs present in the actual lease. No output is
  // changed until Submit succeeds. The kernel TEST_ONLY transaction is the
  // final authority on routing, format, bandwidth and plane compatibility.
  bool Configure(
      uint32_t connector, uint32_t crtc, uint32_t plane, const drm_mode_modeinfo& mode,
      DrmOutputEncoding encoding = DrmOutputEncoding::kOrdinary);
  bool ConfigureStandardDvOutput(uint32_t connector, uint32_t width, uint32_t height, double source_fps);
  bool Submit(DrmScanoutFrame frame);
  // Nonblocking event dispatch. False requires the caller to end this lease.
  bool Pump();
  // Exercises the same event parser with complete kernel event records.
  bool ConsumeEvents(const void* bytes, size_t size);
  // A synchronous disable waits for pending flips before retiring storage.
  // On failure, closes the lease first and retires storage as non-reusable.
  bool Stop();

  int fd() const;
  bool pending() const;
  uint64_t presented_frames() const;
  double refresh_rate() const;
  // True only after the driver commits the connector state and a matching
  // pageflip completes. This is kernel evidence, not an HDMI measurement.
  bool standard_dv_signaled() const;
  const std::string& error() const;

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

}  // namespace mpv
#endif
