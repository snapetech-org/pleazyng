#ifndef PLEAZYNG_WAYLAND_DRM_LEASE_H_
#define PLEAZYNG_WAYLAND_DRM_LEASE_H_

#include <sys/types.h>

#include <cstdint>
#include <functional>
#include <memory>
#include <string>
#include <vector>

#include "drm_dv_connector.h"

namespace mpv {

class DrmAtomicPresenter;

// DRM object IDs and connector names are not globally unique. A request must
// identify the exact live offer, GPU node and connector together.
struct DrmLeaseTarget {
  uint32_t device_global = 0;
  uint64_t device = 0;
  uint32_t connector = 0;
  uint64_t offer = 0;
};

struct DrmLeaseOffer {
  DrmLeaseTarget target;
  std::string name;
  DrmDvConnector driver;
};

// Main-thread-only owner of a separate connection to the same compositor.
// Keeping its protocol connection private makes cancellation and teardown
// complete even if a compositor never replies, without dispatching GTK events
// reentrantly or leaving listeners that reference a destroyed video surface.
class WaylandDrmLease {
 public:
  using Probe = std::function<DrmDvConnector(int, uint32_t, bool)>;
  // Narrow syscall seam for the protocol fixture's non-DRM descriptor. Normal
  // operation always reads kernel events from the real granted lease.
  using EventRead = ssize_t (*)(int, void*, size_t);
  explicit WaylandDrmLease(Probe probe = InspectDrmDvConnector, EventRead read_events = nullptr);
  ~WaylandDrmLease();
  WaylandDrmLease(const WaylandDrmLease&) = delete;
  WaylandDrmLease& operator=(const WaylandDrmLease&) = delete;

  bool Start(const char* display_name);
  // Ownership of the socket is transferred, including on failure. Also used
  // by the protocol integration test's real Wayland client/server socket pair.
  bool StartWithConnectedSocket(int fd);
  void Stop();

  // Nonblocking: consumes only already available events and flushes requests.
  // The video surface calls this from its GTK event loop, never its render worker.
  bool Pump();
  int event_fd() const;
  bool wants_write() const;
  std::vector<DrmLeaseOffer> Offers() const;

  // This does not enable DV or present pixels. An internal carrier/presenter
  // must exist before a caller requests ownership. Normal playback currently
  // uses discovery only, so no user's output is taken away from the compositor.
  bool Request(const DrmLeaseTarget& target);
  // A compositor may delay its response indefinitely. The caller's existing
  // playback-transition deadline must call Release() to cancel a pending lease.
  void Release();
  int leased_fd() const;
  // Valid only until the next Pump/Release/Stop. The lease owns this output
  // transaction and tears it down before releasing the descriptor. Discovery
  // and Request alone never enable scanout: an internal producer must configure
  // it and submit a real framebuffer before anything is presented.
  DrmAtomicPresenter* presenter() const;
  std::string Diagnostics() const;

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

}  // namespace mpv
#endif
