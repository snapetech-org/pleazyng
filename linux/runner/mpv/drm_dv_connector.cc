#include "drm_dv_connector.h"

#include <drm.h>
#include <drm_mode.h>
#include <sys/ioctl.h>
#include <sys/stat.h>

#include <algorithm>
#include <cerrno>
#include <cstring>
#include <vector>

namespace mpv {
namespace {

constexpr uint32_t kMaxObjects = 4096;
constexpr int kSnapshotAttempts = 4;

int SystemIoctl(int fd, unsigned long request, void* argument) {
  int result;
  do {
    result = ::ioctl(fd, request, argument);
  } while (result < 0 && errno == EINTR);
  return result;
}

template <typename T>
uint64_t Address(T* pointer) {
  return static_cast<uint64_t>(reinterpret_cast<uintptr_t>(pointer));
}

bool HasLeasedConnector(int fd, uint32_t connector, DrmIoctl call) {
  drm_mode_get_lease request{};
  for (int attempt = 0; attempt < kSnapshotAttempts; ++attempt) {
    if (call(fd, DRM_IOCTL_MODE_GET_LEASE, &request) < 0 || request.count_objects == 0 ||
        request.count_objects > kMaxObjects) {
      return false;
    }
    const auto capacity = request.count_objects;
    std::vector<uint32_t> ids(capacity);
    request.objects_ptr = Address(ids.data());
    if (call(fd, DRM_IOCTL_MODE_GET_LEASE, &request) < 0) return false;
    if (request.count_objects <= capacity) {
      return std::find(ids.begin(), ids.begin() + request.count_objects, connector) !=
             ids.begin() + request.count_objects;
    }
    request = {};
  }
  return false;
}

bool IsStandardDvProperty(int fd, uint32_t id, DrmIoctl call) {
  drm_mode_get_property property{};
  property.prop_id = id;
  if (call(fd, DRM_IOCTL_MODE_GETPROPERTY, &property) < 0 ||
      std::strncmp(property.name, "DVBRIDGE_DV_STANDARD_LAB", sizeof(property.name)) != 0) {
    return false;
  }
  // This is the reviewed driver ABI: an atomic, mutable Boolean range. A
  // matching name on a blob/enum/immutable property is not that interface.
  if (!(property.flags & DRM_MODE_PROP_ATOMIC) || (property.flags & DRM_MODE_PROP_IMMUTABLE) ||
      (property.flags & DRM_MODE_PROP_LEGACY_TYPE) != DRM_MODE_PROP_RANGE ||
      (property.flags & DRM_MODE_PROP_EXTENDED_TYPE) || property.count_values != 2) {
    return false;
  }
  uint64_t range[2]{};
  property.values_ptr = Address(range);
  if (call(fd, DRM_IOCTL_MODE_GETPROPERTY, &property) < 0) return false;
  return property.count_values == 2 && range[0] == 0 && range[1] == 1;
}

bool GetProperties(int fd, uint32_t connector, DrmIoctl call, std::vector<uint32_t>* ids) {
  for (int attempt = 0; attempt < kSnapshotAttempts; ++attempt) {
    drm_mode_obj_get_properties properties{};
    properties.obj_id = connector;
    properties.obj_type = DRM_MODE_OBJECT_CONNECTOR;
    if (call(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &properties) < 0 || properties.count_props > kMaxObjects)
      return false;
    const auto capacity = properties.count_props;
    ids->assign(capacity, 0);
    std::vector<uint64_t> values(capacity);
    properties.props_ptr = Address(ids->data());
    properties.prop_values_ptr = Address(values.data());
    if (call(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &properties) < 0) return false;
    if (properties.count_props <= capacity) {
      ids->resize(properties.count_props);
      return true;
    }
  }
  return false;
}

}  // namespace

DrmDvConnector InspectDrmDvConnectorWithIoctl(int fd, uint32_t connector, bool require_lease, DrmIoctl call) {
  DrmDvConnector result;
  result.connector = connector;
  struct stat descriptor{};
  if (fd < 0 || connector == 0 || !call || fstat(fd, &descriptor) < 0 || !S_ISCHR(descriptor.st_mode)) {
    result.error = "invalid-drm-descriptor";
    return result;
  }
  result.device = static_cast<uint64_t>(descriptor.st_rdev);
  char driver[128]{};
  drm_version version{};
  version.name = driver;
  version.name_len = sizeof(driver) - 1;
  if (call(fd, DRM_IOCTL_VERSION, &version) < 0 || version.name_len == 0 || version.name_len >= sizeof(driver)) {
    result.error = "drm-driver-query-failed";
    return result;
  }
  result.driver.assign(driver, version.name_len);

  if (require_lease && !HasLeasedConnector(fd, connector, call)) {
    result.error = "requested-connector-not-in-lease";
    return result;
  }
  result.connector_leased = require_lease;

  drm_set_client_cap atomic{};
  atomic.capability = DRM_CLIENT_CAP_ATOMIC;
  atomic.value = 1;
  result.atomic_client = call(fd, DRM_IOCTL_SET_CLIENT_CAP, &atomic) == 0;
  if (!result.atomic_client) {
    result.error = "atomic-client-unavailable";
    return result;
  }

  // A one-element mode buffer explicitly avoids a forced connector probe,
  // which could flicker an already active output and block the GTK thread.
  drm_mode_modeinfo mode{};
  drm_mode_get_connector output{};
  output.connector_id = connector;
  output.count_modes = 1;
  output.modes_ptr = Address(&mode);
  if (call(fd, DRM_IOCTL_MODE_GETCONNECTOR, &output) < 0 || output.connector_id != connector) {
    result.error = "connector-query-failed";
    return result;
  }
  // DRM_MODE_CONNECTED is a libdrm enum; the UAPI value is 1.
  result.connected_hdmi = output.connection == 1 && output.connector_type == DRM_MODE_CONNECTOR_HDMIA;
  if (!result.connected_hdmi) {
    result.error = "connector-is-not-connected-hdmi";
    return result;
  }
  std::vector<uint32_t> properties;
  if (!GetProperties(fd, connector, call, &properties)) {
    result.error = "connector-properties-unstable";
    return result;
  }
  for (const uint32_t id : properties) {
    if (IsStandardDvProperty(fd, id, call)) {
      if (result.standard_dv_property != 0) {
        result.standard_dv_property = 0;
        result.error = "ambiguous-dv-driver-property";
        return result;
      }
      result.standard_dv_property = id;
    }
  }
  result.queried = true;
  if (!result.standard_dv_property) result.error = "standard-dv-driver-property-missing";
  return result;
}

DrmDvConnector InspectDrmDvConnector(int fd, uint32_t connector, bool require_lease) {
  return InspectDrmDvConnectorWithIoctl(fd, connector, require_lease, SystemIoctl);
}

}  // namespace mpv
