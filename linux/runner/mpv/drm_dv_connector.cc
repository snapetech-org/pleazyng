#include "drm_dv_connector.h"

#include <drm.h>
#include <drm_mode.h>
#include <sys/ioctl.h>
#include <sys/stat.h>

#include <algorithm>
#include <cerrno>
#include <cstring>
#include <vector>

#include "dv_sink.h"
#include "ps5_drm_link.h"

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

bool IsAtomicBoolean(int fd, drm_mode_get_property property, DrmIoctl call) {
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

bool GetProperties(
    int fd, uint32_t connector, DrmIoctl call, std::vector<uint32_t>* ids, std::vector<uint64_t>* values) {
  for (int attempt = 0; attempt < kSnapshotAttempts; ++attempt) {
    drm_mode_obj_get_properties properties{};
    properties.obj_id = connector;
    properties.obj_type = DRM_MODE_OBJECT_CONNECTOR;
    if (call(fd, DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &properties) < 0 || properties.count_props > kMaxObjects)
      return false;
    const auto capacity = properties.count_props;
    ids->assign(capacity, 0);
    values->assign(capacity, 0);
    properties.props_ptr = Address(ids->data());
    properties.prop_values_ptr = Address(values->data());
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
  struct stat descriptor {};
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
  const bool ps5_link =
      output.connection == 1 && output.connector_type == DRM_MODE_CONNECTOR_DisplayPort && result.driver == "amdgpu";
  if (!result.connected_hdmi && !ps5_link) {
    result.error = "connector-is-not-connected-hdmi";
    return result;
  }
  std::vector<uint32_t> properties;
  std::vector<uint64_t> values;
  if (!GetProperties(fd, connector, call, &properties, &values)) {
    result.error = "connector-properties-unstable";
    return result;
  }
  uint32_t vendor = 0, edid = 0, hdr = 0;
  bool duplicate = false, depth = false, range = false, colorspace = false;
  bool bridge = false, deep_color = false, dedicated = false, ll_switch = false;
  for (size_t i = 0; i < properties.size(); ++i) {
    const uint32_t id = properties[i];
    drm_mode_get_property prop{};
    prop.prop_id = id;
    if (call(fd, DRM_IOCTL_MODE_GETPROPERTY, &prop) < 0 || !std::memchr(prop.name, 0, sizeof(prop.name))) {
      result.error = "connector-property-query-failed";
      return result;
    }
    const bool lab = !std::strcmp(prop.name, kBridgeStandardDv);
    const bool ps5 = !std::strcmp(prop.name, kPs5StandardDv);
    const bool low_latency = !std::strcmp(prop.name, "DVBRIDGE_DV_LOW_LATENCY_LAB");
    const auto type = prop.flags & (DRM_MODE_PROP_LEGACY_TYPE | DRM_MODE_PROP_EXTENDED_TYPE);
    if (!(prop.flags & DRM_MODE_PROP_IMMUTABLE)) {
      if (!std::strcmp(prop.name, "max bpc") && type == DRM_MODE_PROP_RANGE && prop.count_values == 2) {
        uint64_t limits[2]{};
        prop.values_ptr = Address(limits);
        depth = !call(fd, DRM_IOCTL_MODE_GETPROPERTY, &prop) && prop.count_values == 2 && limits[0] <= 10 &&
                limits[1] >= 10;
      }
      if (type == DRM_MODE_PROP_ENUM) {
        range |= !std::strcmp(prop.name, "Broadcast RGB");
        colorspace |= !std::strcmp(prop.name, "Colorspace");
      }
    }
    if (ps5_link) {
      ll_switch |= low_latency;
      dedicated |= ps5;
      bridge |= lab;
      if (!std::strcmp(prop.name, kBridgeDeepColor)) {
        duplicate |= deep_color;
        deep_color = IsAtomicBoolean(fd, prop, call);
        if (!deep_color) duplicate = true;
        continue;
      }
    }
    if ((prop.flags & (DRM_MODE_PROP_LEGACY_TYPE | DRM_MODE_PROP_EXTENDED_TYPE)) == DRM_MODE_PROP_BLOB) {
      if (!std::strcmp(prop.name, "EDID") && values[i] <= UINT32_MAX) {
        duplicate |= edid != 0;
        edid = values[i];
      } else if (!(prop.flags & DRM_MODE_PROP_IMMUTABLE)) {
        if (!std::strcmp(prop.name, "HDR10PLUS_VSIF")) {
          duplicate |= vendor != 0;
          vendor = id;
        } else if (!std::strcmp(prop.name, "HDR_OUTPUT_METADATA")) {
          duplicate |= hdr != 0;
          hdr = id;
        }
      }
      continue;
    }
    if ((lab || (ps5_link ? ps5 : low_latency)) && IsAtomicBoolean(fd, prop, call)) {
      auto& selected = low_latency ? result.low_latency_property : result.standard_dv_property;
      if (selected != 0) {
        result.standard_dv_property = result.low_latency_property = 0;
        result.error = "ambiguous-dv-driver-property";
        return result;
      }
      selected = id;
    }
  }
  // A lease offer is only a candidate. Require the sink's PQ and RGB
  // support even when a driver advertises HDR properties on every port.
  const bool invalid_bridge =
      ps5_link && bridge && (dedicated || !deep_color || !IsPs5ProBridgePort(fd, output.connector_type_id, call));
  if (ps5_link && (!result.standard_dv_property || ll_switch || invalid_bridge || duplicate || !edid)) {
    result.standard_dv_property = 0;
    result.error = invalid_bridge           ? "ps5-pro-bridge-rejected"
                   : ll_switch || duplicate ? "conflicting-ps5-properties"
                   : !edid                  ? "ps5-edid-unavailable"
                                            : "ps5-standard-dv-switch-missing";
    return result;
  }
  if (ps5_link || (!duplicate && edid && hdr)) {
    drm_mode_get_blob blob{};
    blob.blob_id = edid;
    if (!call(fd, DRM_IOCTL_MODE_GETPROPBLOB, &blob) && blob.length >= 256 && blob.length <= 4096) {
      std::vector<uint8_t> bytes(blob.length);
      blob.data = Address(bytes.data());
      if (!call(fd, DRM_IOCTL_MODE_GETPROPBLOB, &blob) && blob.length == bytes.size()) {
        const auto sink = ParseDvSink(bytes.data(), bytes.size());
        if (ps5_link) {
          // The dedicated property identifies the internal PS5 transmitter.
          // An HDR-only sink still needs the full PQ signal contract. The
          // separate Pro bridge requires a different deep-colour handshake.
          const bool pq = dedicated && sink && sink->pq_rgb && hdr && depth && range && colorspace;
          // The separate PS5 Pro bridge sends only the Dolby OUI. The
          // dedicated driver also selects HDMI 1.4b from the live EDID.
          if (pq || (sink && sink->standard && (!sink->hdmi14b || dedicated))) result.ps5_edid_blob = edid;
          if (pq) {
            result.hdr10_property = hdr;
            if (sink->hdr10plus_version >= 0) result.hdr10plus_property = vendor;
            if (!sink->standard) result.standard_dv_property = 0;
          }
        } else if (sink && sink->pq_rgb) {
          result.hdmi_edid_blob = edid;
          if (sink->hdr10plus_version >= 0) result.hdr10plus_property = vendor;
          // The grant must additionally pass the exact Full and BT2020_RGB
          // enum checks, mode test and property readback in the presenter.
          if (depth && range && colorspace) result.hdr10_property = hdr;
        }
      }
    }
  }
  if (ps5_link && !result.ps5_edid_blob) {
    result.standard_dv_property = 0;
    result.error = "ps5-standard-dv-sink-unavailable";
    return result;
  }
  result.connected_hdmi = true;
  result.ps5_pro_bridge = ps5_link && bridge;
  result.queried = true;
  if (!result.can_request_video_lease()) result.error = "standard-dv-driver-property-missing";
  return result;
}

DrmDvConnector InspectDrmDvConnector(int fd, uint32_t connector, bool require_lease) {
  return InspectDrmDvConnectorWithIoctl(fd, connector, require_lease, SystemIoctl);
}

}  // namespace mpv
