#ifndef PLEAZYNG_DRM_DV_CONNECTOR_H_
#define PLEAZYNG_DRM_DV_CONNECTOR_H_

#include <cstdint>
#include <string>

namespace mpv {

// Observations about one connector on one *specific* descriptor. A property
// being present is not an accepted atomic transaction or a DV output claim.
struct DrmDvConnector {
  bool queried = false;
  bool atomic_client = false;
  bool connected_hdmi = false;
  bool connector_leased = false;
  uint64_t device = 0;
  uint32_t connector = 0;
  uint32_t standard_dv_property = 0;
  std::string driver;
  std::string error;

  bool can_request_standard_dv_lease() const {
    return queried && atomic_client && connected_hdmi && standard_dv_property != 0;
  }
};

// Read-only KMS inspection, except for enabling atomic properties on this
// client's descriptor. Never acquires DRM master, changes a connector property,
// forces an EDID probe, or opens an arbitrary /dev/dri node.
DrmDvConnector InspectDrmDvConnector(int fd, uint32_t connector, bool require_lease);

// The syscall seam exercises the real UAPI structures and hotplug/count races
// without pretending a fake DRM device is physical output evidence.
using DrmIoctl = int (*)(int, unsigned long, void*);
DrmDvConnector InspectDrmDvConnectorWithIoctl(int fd, uint32_t connector, bool require_lease, DrmIoctl ioctl);

}  // namespace mpv
#endif
