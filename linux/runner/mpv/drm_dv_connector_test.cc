#include "drm_dv_connector.h"

#include <drm.h>
#include <drm_mode.h>
#include <fcntl.h>
#include <unistd.h>

#include <cassert>
#include <cerrno>
#include <cstdio>
#include <cstring>

namespace {

struct Kernel {
  bool atomic = true;
  bool connected = true;
  bool hdmi = true;
  bool contains_connector = true;
  bool property_exists = true;
  bool property_mutable = true;
  bool property_boolean = true;
  bool property_atomic = true;
  bool oversize = false;
  bool hotplug_race = false;
  bool endless_race = false;
  unsigned property_reads = 0;
  unsigned sets = 0;
} kernel;

int Ioctl(int, unsigned long request, void* argument) {
  if (request == DRM_IOCTL_VERSION) {
    auto& version = *static_cast<drm_version*>(argument);
    std::strcpy(version.name, "fixture");
    version.name_len = 7;
  } else if (request == DRM_IOCTL_SET_CLIENT_CAP) {
    const auto& cap = *static_cast<drm_set_client_cap*>(argument);
    assert(cap.capability == DRM_CLIENT_CAP_ATOMIC && cap.value == 1);
    ++kernel.sets;
    if (!kernel.atomic) return -1;
  } else if (request == DRM_IOCTL_MODE_GETCONNECTOR) {
    auto& connector = *static_cast<drm_mode_get_connector*>(argument);
    assert(connector.connector_id == 44);
    assert(connector.count_modes == 1 && connector.modes_ptr != 0);
    connector.connection = kernel.connected ? 1 : 2;
    connector.connector_type = kernel.hdmi ? DRM_MODE_CONNECTOR_HDMIA : DRM_MODE_CONNECTOR_DisplayPort;
  } else if (request == DRM_IOCTL_MODE_OBJ_GETPROPERTIES) {
    auto& properties = *static_cast<drm_mode_obj_get_properties*>(argument);
    assert(properties.obj_id == 44 && properties.obj_type == DRM_MODE_OBJECT_CONNECTOR);
    ++kernel.property_reads;
    if (kernel.oversize) {
      properties.count_props = 1000000;
    } else if (properties.props_ptr) {
      if (kernel.endless_race || (kernel.hotplug_race && kernel.property_reads == 2)) {
        properties.count_props = 2;
      } else {
        *reinterpret_cast<uint32_t*>(properties.props_ptr) = 73;
        properties.count_props = 1;
      }
    } else {
      properties.count_props = 1;
    }
  } else if (request == DRM_IOCTL_MODE_GETPROPERTY) {
    auto& property = *static_cast<drm_mode_get_property*>(argument);
    assert(property.prop_id == 73);
    std::strcpy(property.name, kernel.property_exists ? "DVBRIDGE_DV_STANDARD_LAB" : "HDR_OUTPUT_METADATA");
    property.flags = DRM_MODE_PROP_RANGE | (kernel.property_atomic ? DRM_MODE_PROP_ATOMIC : 0) |
                     (kernel.property_mutable ? 0 : DRM_MODE_PROP_IMMUTABLE);
    property.count_values = 2;
    if (property.values_ptr) {
      auto* range = reinterpret_cast<uint64_t*>(property.values_ptr);
      range[0] = 0;
      range[1] = kernel.property_boolean ? 1 : 99;
    }
  } else if (request == DRM_IOCTL_MODE_GET_LEASE) {
    auto& lease = *static_cast<drm_mode_get_lease*>(argument);
    lease.count_objects = 1;
    if (lease.objects_ptr) {
      *reinterpret_cast<uint32_t*>(lease.objects_ptr) = kernel.contains_connector ? 44 : 45;
    }
  } else {
    // Any modeset, property write, set-master or other side effect is a failure.
    assert(false && "unexpected DRM ioctl");
    return -1;
  }
  return 0;
}

}  // namespace

int main() {
  const int fd = open("/dev/null", O_RDWR | O_CLOEXEC);
  assert(fd >= 0);
  auto probe = [fd](bool leased = false) { return mpv::InspectDrmDvConnectorWithIoctl(fd, 44, leased, Ioctl); };
  assert(!mpv::InspectDrmDvConnector(fd, 44, false).queried);
  assert(!mpv::InspectDrmDvConnector(-1, 44, false).queried);
  assert(!mpv::InspectDrmDvConnectorWithIoctl(fd, 0, false, Ioctl).queried);
  auto result = probe();
  assert(result.can_request_standard_dv_lease() && !result.connector_leased);
  assert(result.driver == "fixture" && result.standard_dv_property == 73);
  result = probe(true);
  assert(result.connector_leased && result.can_request_standard_dv_lease());
  kernel.contains_connector = false;
  result = probe(true);
  assert(!result.connector_leased && result.error == "requested-connector-not-in-lease");
  kernel = {};
  kernel.atomic = false;
  assert(!probe().can_request_standard_dv_lease());
  kernel = {};
  kernel.connected = false;
  assert(!probe().can_request_standard_dv_lease());
  kernel = {};
  kernel.hdmi = false;
  assert(!probe().can_request_standard_dv_lease());
  kernel = {};
  kernel.property_exists = false;
  assert(probe().queried && !probe().can_request_standard_dv_lease());
  kernel = {};
  kernel.property_mutable = false;
  assert(!probe().can_request_standard_dv_lease());
  kernel = {};
  kernel.property_atomic = false;
  assert(!probe().can_request_standard_dv_lease());
  kernel = {};
  kernel.property_boolean = false;
  assert(!probe().can_request_standard_dv_lease());
  kernel = {};
  kernel.oversize = true;
  assert(probe().error == "connector-properties-unstable");
  kernel = {};
  kernel.hotplug_race = true;
  assert(probe().can_request_standard_dv_lease() && kernel.property_reads == 4);
  kernel = {};
  kernel.endless_race = true;
  assert(!probe().queried && kernel.property_reads == 8);
  close(fd);
  std::puts("DRM connector query: 16 scenarios passed (no output writes)");
}
