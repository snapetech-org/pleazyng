#include "drm_atomic_presenter.h"

#include <drm.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cerrno>
#include <cmath>
#include <cstring>
#include <map>
#include <optional>
#include <utility>
#include <vector>

namespace mpv {
namespace {

constexpr uint32_t kMaxObjects = 4096;
constexpr uint32_t kMaxProperties = 256;
constexpr int kSnapshotAttempts = 4;
std::atomic<uint64_t> next_cookie{1};

template <typename T>
uint64_t Address(T* pointer) {
  return static_cast<uint64_t>(reinterpret_cast<uintptr_t>(pointer));
}

int SystemIoctl(int fd, unsigned long request, void* data) { return ::ioctl(fd, request, data); }
ssize_t SystemRead(int fd, void* data, size_t size) { return ::read(fd, data, size); }

bool SameTiming(const drm_mode_modeinfo& a, const drm_mode_modeinfo& b) {
  return a.clock == b.clock && a.hdisplay == b.hdisplay && a.hsync_start == b.hsync_start &&
         a.hsync_end == b.hsync_end && a.htotal == b.htotal && a.hskew == b.hskew && a.vdisplay == b.vdisplay &&
         a.vsync_start == b.vsync_start && a.vsync_end == b.vsync_end && a.vtotal == b.vtotal && a.vscan == b.vscan &&
         a.flags == b.flags;
}

struct Property {
  uint32_t id = 0;
  uint32_t flags = 0;
  uint64_t value = 0;
};

struct SignalProperty {
  const char* name;
  Property property;
  uint64_t enabled;
};

struct Transaction {
  std::vector<uint32_t> objects;
  std::vector<uint32_t> counts;
  std::vector<uint32_t> properties;
  std::vector<uint64_t> values;

  void Add(uint32_t object, uint32_t property, uint64_t value) {
    if (property == 0) return;
    if (objects.empty() || objects.back() != object) {
      objects.push_back(object);
      counts.push_back(0);
    }
    ++counts.back();
    properties.push_back(property);
    values.push_back(value);
  }
  drm_mode_atomic Request(uint32_t flags, uint64_t cookie = 0) {
    drm_mode_atomic request{};
    request.flags = flags;
    request.count_objs = static_cast<uint32_t>(objects.size());
    request.objs_ptr = Address(objects.data());
    request.count_props_ptr = Address(counts.data());
    request.props_ptr = Address(properties.data());
    request.prop_values_ptr = Address(values.data());
    request.user_data = cookie;
    return request;
  }
};

}  // namespace

struct DrmAtomicPresenter::Impl {
  explicit Impl(int descriptor, DrmIoctl syscall, ReadEvents reader)
      : fd(descriptor), call(syscall ? syscall : SystemIoctl), read_events(reader ? reader : SystemRead) {}
  int fd = -1;
  DrmIoctl call;
  ReadEvents read_events;
  uint32_t connector = 0;
  uint32_t crtc = 0;
  uint32_t plane = 0;
  uint32_t mode_blob = 0;
  drm_mode_modeinfo mode{};
  std::map<std::string, Property> connector_properties;
  std::map<std::string, Property> crtc_properties;
  std::map<std::string, Property> plane_properties;
  std::vector<SignalProperty> signal_properties;
  bool standard_dv = false;
  bool standard_dv_signaled = false;
  DrmScanoutFrame current;
  DrmScanoutFrame queued;
  uint64_t cookie = 0;
  uint64_t presented = 0;
  bool enabled = false;
  std::string error;

  int Ioctl(unsigned long request, void* data) {
    int result;
    do {
      result = call(fd, request, data);
    } while (result < 0 && errno == EINTR);
    return result;
  }
  bool Fail(const char* reason) {
    error = reason;
    return false;
  }

  bool LeaseContains(uint32_t connector_id, uint32_t crtc_id, uint32_t plane_id) {
    for (int attempt = 0; attempt < kSnapshotAttempts; ++attempt) {
      drm_mode_get_lease lease{};
      if (Ioctl(DRM_IOCTL_MODE_GET_LEASE, &lease) < 0 || lease.count_objects == 0 || lease.count_objects > kMaxObjects)
        return false;
      std::vector<uint32_t> ids(lease.count_objects);
      lease.objects_ptr = Address(ids.data());
      if (Ioctl(DRM_IOCTL_MODE_GET_LEASE, &lease) < 0) return false;
      if (lease.count_objects > ids.size()) continue;
      ids.resize(lease.count_objects);
      auto contains = [&ids](uint32_t id) { return std::find(ids.begin(), ids.end(), id) != ids.end(); };
      return contains(connector_id) && contains(crtc_id) && contains(plane_id);
    }
    return false;
  }

  std::vector<drm_mode_modeinfo> ConnectorModes(uint32_t id) {
    for (int attempt = 0; attempt < kSnapshotAttempts; ++attempt) {
      drm_mode_modeinfo first{};
      drm_mode_get_connector output{};
      output.connector_id = id;
      // A nonempty mode buffer avoids a forced connector reprobe/flicker.
      output.count_modes = 1;
      output.modes_ptr = Address(&first);
      if (Ioctl(DRM_IOCTL_MODE_GETCONNECTOR, &output) < 0 || output.connection != 1 ||
          output.connector_type != DRM_MODE_CONNECTOR_HDMIA || output.count_modes == 0 ||
          output.count_modes > kMaxProperties)
        return {};
      std::vector<drm_mode_modeinfo> modes(output.count_modes);
      output.modes_ptr = Address(modes.data());
      output.count_props = 0;
      output.count_encoders = 0;
      if (Ioctl(DRM_IOCTL_MODE_GETCONNECTOR, &output) < 0 || output.connection != 1 ||
          output.connector_type != DRM_MODE_CONNECTOR_HDMIA)
        return {};
      if (output.count_modes > modes.size()) continue;
      modes.resize(output.count_modes);
      return modes;
    }
    return {};
  }

  bool Properties(uint32_t object, uint32_t type, std::map<std::string, Property>* result) {
    for (int attempt = 0; attempt < kSnapshotAttempts; ++attempt) {
      drm_mode_obj_get_properties request{};
      request.obj_id = object;
      request.obj_type = type;
      if (Ioctl(DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &request) < 0 || request.count_props > kMaxProperties) return false;
      std::vector<uint32_t> ids(request.count_props);
      std::vector<uint64_t> values(request.count_props);
      request.props_ptr = Address(ids.data());
      request.prop_values_ptr = Address(values.data());
      if (Ioctl(DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &request) < 0) return false;
      if (request.count_props > ids.size()) continue;
      result->clear();
      for (uint32_t index = 0; index < request.count_props; ++index) {
        drm_mode_get_property property{};
        property.prop_id = ids[index];
        if (Ioctl(DRM_IOCTL_MODE_GETPROPERTY, &property) < 0 ||
            !std::memchr(property.name, '\0', sizeof(property.name)))
          return false;
        if (!result->emplace(property.name, Property{ids[index], property.flags, values[index]}).second) return false;
      }
      return true;
    }
    return false;
  }

  static bool Has(const std::map<std::string, Property>& properties, const char* name, uint32_t type) {
    const auto found = properties.find(name);
    if (found == properties.end()) return false;
    const auto flags = found->second.flags;
    return found->second.id && (flags & DRM_MODE_PROP_ATOMIC) && !(flags & DRM_MODE_PROP_IMMUTABLE) &&
           (flags & (DRM_MODE_PROP_LEGACY_TYPE | DRM_MODE_PROP_EXTENDED_TYPE)) == type;
  }

  bool Range(const Property& property, uint64_t low, uint64_t high, bool exact) {
    drm_mode_get_property request{};
    request.prop_id = property.id;
    if (Ioctl(DRM_IOCTL_MODE_GETPROPERTY, &request) < 0 || request.count_values != 2) return false;
    uint64_t values[2]{};
    request.values_ptr = Address(values);
    if (Ioctl(DRM_IOCTL_MODE_GETPROPERTY, &request) < 0 || request.count_values != 2) return false;
    return exact ? values[0] == low && values[1] == high : values[0] <= low && values[1] >= high;
  }

  std::optional<uint64_t> EnumValue(const Property& property, const char* name) {
    drm_mode_get_property request{};
    request.prop_id = property.id;
    if (Ioctl(DRM_IOCTL_MODE_GETPROPERTY, &request) < 0 || !request.count_enum_blobs ||
        request.count_enum_blobs > kMaxProperties)
      return std::nullopt;
    std::vector<drm_mode_property_enum> choices(request.count_enum_blobs);
    request.enum_blob_ptr = Address(choices.data());
    request.count_values = 0;
    if (Ioctl(DRM_IOCTL_MODE_GETPROPERTY, &request) < 0 || request.count_enum_blobs > choices.size())
      return std::nullopt;
    std::optional<uint64_t> value;
    for (size_t index = 0; index < request.count_enum_blobs; ++index) {
      const auto& choice = choices[index];
      if (std::strncmp(choice.name, name, sizeof(choice.name)) == 0) {
        if (value) return std::nullopt;
        value = choice.value;
      }
    }
    return value;
  }

  bool ConfigureStandardDv() {
    constexpr auto kStandard = "DVBRIDGE_DV_STANDARD_LAB";
    constexpr auto kDepth = "max bpc";
    if (!Has(connector_properties, kStandard, DRM_MODE_PROP_RANGE) ||
        !Has(connector_properties, kDepth, DRM_MODE_PROP_RANGE))
      return false;
    const auto& signal = connector_properties.at(kStandard);
    const auto& depth = connector_properties.at(kDepth);
    if (!Range(signal, 0, 1, true) || !Range(depth, 8, 8, false)) return false;
    signal_properties = {{kStandard, signal, 1}, {kDepth, depth, 8}};
    const auto set_enum = [&](const char* property, const char* name, bool required) {
      if (!connector_properties.count(property)) return !required;
      if (!Has(connector_properties, property, DRM_MODE_PROP_ENUM)) return false;
      const auto& definition = connector_properties.at(property);
      const auto value = EnumValue(definition, name);
      if (!value) return false;
      signal_properties.push_back({property, definition, *value});
      return true;
    };
    return set_enum("Broadcast RGB", "Full", true) && set_enum("Colorspace", "Default", false) &&
           set_enum("scaling mode", "None", false) && set_enum("underscan", "off", false);
  }

  bool VerifyStandardDv(bool enabled) {
    std::map<std::string, Property> applied;
    if (!Properties(connector, DRM_MODE_OBJECT_CONNECTOR, &applied)) return false;
    for (const auto& signal : signal_properties) {
      const auto found = applied.find(signal.name);
      const uint64_t restored = std::strcmp(signal.name, "DVBRIDGE_DV_STANDARD_LAB") == 0 ? 0 : signal.property.value;
      if (found == applied.end() || found->second.id != signal.property.id ||
          found->second.value != (enabled ? signal.enabled : restored))
        return false;
    }
    return true;
  }

  Transaction FrameTransaction(uint32_t framebuffer, bool disable) const {
    Transaction transaction;
    auto add = [&transaction](uint32_t object, const auto& properties, const char* name, uint64_t value) {
      const auto found = properties.find(name);
      if (found != properties.end()) transaction.Add(object, found->second.id, value);
    };
    add(connector, connector_properties, "CRTC_ID", disable ? 0 : crtc);
    if (Has(connector_properties, "HDR_OUTPUT_METADATA", DRM_MODE_PROP_BLOB))
      add(connector, connector_properties, "HDR_OUTPUT_METADATA", 0);
    if (standard_dv) {
      for (const auto& signal : signal_properties) {
        const uint64_t previous = std::strcmp(signal.name, "DVBRIDGE_DV_STANDARD_LAB") == 0 ? 0 : signal.property.value;
        transaction.Add(connector, signal.property.id, disable ? previous : signal.enabled);
      }
      if (Has(connector_properties, "DVBRIDGE_HDR10_DEEP_COLOR", DRM_MODE_PROP_RANGE))
        add(connector, connector_properties, "DVBRIDGE_HDR10_DEEP_COLOR", 0);
      if (Has(connector_properties, "HDR10PLUS_METADATA", DRM_MODE_PROP_BLOB))
        add(connector, connector_properties, "HDR10PLUS_METADATA", 0);
    } else if (Has(connector_properties, "DVBRIDGE_DV_STANDARD_LAB", DRM_MODE_PROP_RANGE)) {
      add(connector, connector_properties, "DVBRIDGE_DV_STANDARD_LAB", 0);
    }
    add(crtc, crtc_properties, "MODE_ID", disable ? 0 : mode_blob);
    add(crtc, crtc_properties, "ACTIVE", disable ? 0 : 1);
    if (standard_dv) {
      for (const char* property : {"CTM", "DEGAMMA_LUT", "GAMMA_LUT"}) {
        if (Has(crtc_properties, property, DRM_MODE_PROP_BLOB)) add(crtc, crtc_properties, property, 0);
      }
      if (Has(crtc_properties, "VRR_ENABLED", DRM_MODE_PROP_RANGE)) add(crtc, crtc_properties, "VRR_ENABLED", 0);
    }
    add(plane, plane_properties, "FB_ID", disable ? 0 : framebuffer);
    add(plane, plane_properties, "CRTC_ID", disable ? 0 : crtc);
    if (!disable) {
      add(plane, plane_properties, "SRC_X", 0);
      add(plane, plane_properties, "SRC_Y", 0);
      add(plane, plane_properties, "SRC_W", static_cast<uint64_t>(mode.hdisplay) << 16);
      add(plane, plane_properties, "SRC_H", static_cast<uint64_t>(mode.vdisplay) << 16);
      add(plane, plane_properties, "CRTC_X", 0);
      add(plane, plane_properties, "CRTC_Y", 0);
      add(plane, plane_properties, "CRTC_W", mode.hdisplay);
      add(plane, plane_properties, "CRTC_H", mode.vdisplay);
    }
    return transaction;
  }

  void DestroyMode() {
    if (mode_blob) {
      drm_mode_destroy_blob destroy{};
      destroy.blob_id = mode_blob;
      Ioctl(DRM_IOCTL_MODE_DESTROYPROPBLOB, &destroy);
      mode_blob = 0;
    }
  }
};

DrmAtomicPresenter::DrmAtomicPresenter(int owned_fd, DrmIoctl ioctl, ReadEvents read_events)
    : impl_(std::make_unique<Impl>(owned_fd, ioctl, read_events)) {}
DrmAtomicPresenter::~DrmAtomicPresenter() { Stop(); }

bool DrmAtomicPresenter::Configure(
    uint32_t connector, uint32_t crtc, uint32_t plane, const drm_mode_modeinfo& mode, DrmOutputEncoding encoding) {
  auto& self = *impl_;
  if (self.enabled || self.queued.framebuffer) return self.Fail("presentation-already-active");
  self.DestroyMode();
  self.connector = self.crtc = self.plane = 0;
  self.standard_dv = encoding == DrmOutputEncoding::kStandardDolbyVision;
  self.standard_dv_signaled = false;
  self.signal_properties.clear();
  struct stat descriptor{};
  if (self.fd < 0 || !connector || !crtc || !plane || connector == crtc || connector == plane || crtc == plane ||
      fstat(self.fd, &descriptor) < 0 || !S_ISCHR(descriptor.st_mode) || !mode.clock || !mode.hdisplay ||
      !mode.vdisplay || mode.hsync_start < mode.hdisplay || mode.hsync_end < mode.hsync_start ||
      mode.htotal < mode.hsync_end || mode.vsync_start < mode.vdisplay || mode.vsync_end < mode.vsync_start ||
      mode.vtotal < mode.vsync_end)
    return self.Fail("invalid-atomic-configuration");
  drm_set_client_cap cap{};
  cap.capability = DRM_CLIENT_CAP_ATOMIC;
  cap.value = 1;
  if (self.Ioctl(DRM_IOCTL_SET_CLIENT_CAP, &cap) < 0) return self.Fail("atomic-client-unavailable");
  if (!self.LeaseContains(connector, crtc, plane)) return self.Fail("atomic-objects-not-in-lease");
  const auto modes = self.ConnectorModes(connector);
  if (std::none_of(modes.begin(), modes.end(), [&mode](const auto& candidate) { return SameTiming(candidate, mode); }))
    return self.Fail("mode-not-advertised-by-connected-hdmi");
  if (!self.Properties(connector, DRM_MODE_OBJECT_CONNECTOR, &self.connector_properties) ||
      !self.Properties(crtc, DRM_MODE_OBJECT_CRTC, &self.crtc_properties) ||
      !self.Properties(plane, DRM_MODE_OBJECT_PLANE, &self.plane_properties))
    return self.Fail("atomic-properties-unavailable");
  if (!Impl::Has(self.connector_properties, "CRTC_ID", DRM_MODE_PROP_OBJECT) ||
      !Impl::Has(self.crtc_properties, "MODE_ID", DRM_MODE_PROP_BLOB) ||
      !Impl::Has(self.crtc_properties, "ACTIVE", DRM_MODE_PROP_RANGE) ||
      !Impl::Has(self.plane_properties, "FB_ID", DRM_MODE_PROP_OBJECT) ||
      !Impl::Has(self.plane_properties, "CRTC_ID", DRM_MODE_PROP_OBJECT))
    return self.Fail("atomic-property-type-mismatch");
  for (const char* name : {"SRC_X", "SRC_Y", "SRC_W", "SRC_H", "CRTC_W", "CRTC_H"}) {
    if (!Impl::Has(self.plane_properties, name, DRM_MODE_PROP_RANGE))
      return self.Fail("atomic-geometry-property-missing");
  }
  for (const char* name : {"CRTC_X", "CRTC_Y"}) {
    if (!Impl::Has(self.plane_properties, name, DRM_MODE_PROP_SIGNED_RANGE))
      return self.Fail("atomic-position-property-missing");
  }
  const auto type = self.plane_properties.find("type");
  if (type == self.plane_properties.end() || !(type->second.flags & DRM_MODE_PROP_IMMUTABLE) ||
      (type->second.flags & DRM_MODE_PROP_LEGACY_TYPE) != DRM_MODE_PROP_ENUM || type->second.value != 1)
    return self.Fail("atomic-primary-plane-required");
  if (self.standard_dv && ((mode.flags & (DRM_MODE_FLAG_INTERLACE | DRM_MODE_FLAG_DBLSCAN | DRM_MODE_FLAG_3D_MASK)) ||
                           !self.ConfigureStandardDv()))
    return self.Fail("standard-dv-connector-contract-unavailable");
  drm_mode_create_blob blob{};
  blob.data = Address(&mode);
  blob.length = sizeof(mode);
  if (self.Ioctl(DRM_IOCTL_MODE_CREATEPROPBLOB, &blob) < 0 || !blob.blob_id)
    return self.Fail("atomic-mode-blob-failed");
  self.mode_blob = blob.blob_id;
  self.mode = mode;
  self.connector = connector;
  self.crtc = crtc;
  self.plane = plane;
  self.error.clear();
  return true;
}

bool DrmAtomicPresenter::ConfigureStandardDvOutput(
    uint32_t connector, uint32_t width, uint32_t height, double source_fps) {
  auto& self = *impl_;
  if (self.fd < 0 || !std::isfinite(source_fps) || source_fps < 1 || source_fps > 120)
    return self.Fail("invalid-standard-dv-source");
  drm_set_client_cap cap{};
  cap.capability = DRM_CLIENT_CAP_ATOMIC;
  cap.value = 1;
  if (self.Ioctl(DRM_IOCTL_SET_CLIENT_CAP, &cap) < 0) return self.Fail("atomic-client-unavailable");
  drm_mode_get_lease lease{};
  if (self.Ioctl(DRM_IOCTL_MODE_GET_LEASE, &lease) < 0 || !lease.count_objects || lease.count_objects > kMaxObjects)
    return self.Fail("standard-dv-lease-objects-unavailable");
  std::vector<uint32_t> objects(lease.count_objects);
  lease.objects_ptr = Address(objects.data());
  if (self.Ioctl(DRM_IOCTL_MODE_GET_LEASE, &lease) < 0 || lease.count_objects > objects.size())
    return self.Fail("standard-dv-lease-objects-changed");
  uint32_t crtc = 0, primary = 0;
  for (uint32_t index = 0; index < lease.count_objects; ++index) {
    const auto id = objects[index];
    if (id == connector) continue;
    drm_mode_crtc entry{};
    entry.crtc_id = id;
    if (self.Ioctl(DRM_IOCTL_MODE_GETCRTC, &entry) == 0) {
      if (crtc) return self.Fail("standard-dv-lease-crtc-ambiguous");
      crtc = id;
      continue;
    }
    drm_mode_get_plane plane{};
    plane.plane_id = id;
    if (self.Ioctl(DRM_IOCTL_MODE_GETPLANE, &plane) < 0) continue;
    std::map<std::string, Property> properties;
    if (!self.Properties(id, DRM_MODE_OBJECT_PLANE, &properties)) continue;
    const auto type = properties.find("type");
    if (type == properties.end() || type->second.value != 1) continue;
    if (primary) return self.Fail("standard-dv-lease-primary-ambiguous");
    primary = id;
  }
  if (!crtc || !primary) return self.Fail("standard-dv-lease-crtc-or-plane-missing");
  const auto modes = self.ConnectorModes(connector);
  const drm_mode_modeinfo* selected = nullptr;
  double score = 0.05;
  for (const auto& mode : modes) {
    if (mode.hdisplay != width || mode.vdisplay != height || !mode.htotal || !mode.vtotal || mode.vscan > 1 ||
        (mode.flags & (DRM_MODE_FLAG_INTERLACE | DRM_MODE_FLAG_DBLSCAN | DRM_MODE_FLAG_3D_MASK)))
      continue;
    const double rate = 1000.0 * mode.clock / mode.htotal / mode.vtotal;
    const double multiple = std::round(rate / source_fps);
    if (multiple < 1 || rate > 120) continue;
    const double error = std::abs(rate / multiple - source_fps) + (multiple - 1) / 10000;
    if (error >= score) continue;
    selected = &mode;
    score = error;
  }
  return selected ? Configure(connector, crtc, primary, *selected, DrmOutputEncoding::kStandardDolbyVision)
                  : self.Fail("standard-dv-matching-connector-mode-unavailable");
}

bool DrmAtomicPresenter::Submit(DrmScanoutFrame frame) {
  auto& self = *impl_;
  if (self.fd < 0 || !self.mode_blob) return self.Fail("atomic-output-not-configured");
  if (self.queued.framebuffer) return self.Fail("atomic-flip-pending");
  if (!frame.framebuffer || !frame.retire || frame.framebuffer == self.current.framebuffer ||
      frame.width != self.mode.hdisplay || frame.height != self.mode.vdisplay)
    return self.Fail("invalid-atomic-frame");
  auto transaction = self.FrameTransaction(frame.framebuffer, false);
  const uint32_t modeset = self.enabled ? 0 : DRM_MODE_ATOMIC_ALLOW_MODESET;
  auto request = transaction.Request(DRM_MODE_ATOMIC_TEST_ONLY | modeset);
  if (self.Ioctl(DRM_IOCTL_MODE_ATOMIC, &request) < 0) return self.Fail("atomic-test-rejected");
  uint64_t cookie = next_cookie.fetch_add(1);
  if (!cookie) cookie = next_cookie.fetch_add(1);
  request = transaction.Request(DRM_MODE_ATOMIC_NONBLOCK | DRM_MODE_PAGE_FLIP_EVENT | modeset, cookie);
  if (self.Ioctl(DRM_IOCTL_MODE_ATOMIC, &request) < 0) return self.Fail("atomic-commit-rejected");
  self.queued = std::move(frame);
  self.cookie = cookie;
  self.enabled = true;
  self.error.clear();
  return true;
}

bool DrmAtomicPresenter::ConsumeEvents(const void* bytes, size_t size) {
  auto& self = *impl_;
  if (self.fd < 0 || (!bytes && size)) return self.Fail("invalid-drm-event-buffer");
  const auto* data = static_cast<const unsigned char*>(bytes);
  size_t offset = 0;
  while (offset < size) {
    if (size - offset < sizeof(drm_event)) return self.Fail("truncated-drm-event-header");
    drm_event event{};
    std::memcpy(&event, data + offset, sizeof(event));
    if (event.length < sizeof(event) || event.length > size - offset) return self.Fail("invalid-drm-event-length");
    if (event.type == DRM_EVENT_FLIP_COMPLETE) {
      if (event.length < sizeof(drm_event_vblank)) return self.Fail("truncated-drm-flip-event");
      drm_event_vblank flip{};
      std::memcpy(&flip, data + offset, sizeof(flip));
      if (self.queued.framebuffer && flip.user_data == self.cookie && flip.crtc_id == self.crtc) {
        if (self.standard_dv && !self.standard_dv_signaled) {
          if (!self.VerifyStandardDv(true)) return self.Fail("standard-dv-connector-state-not-applied");
          self.standard_dv_signaled = true;
        }
        auto retired = std::move(self.current);
        self.current = std::move(self.queued);
        self.queued = {};
        self.cookie = 0;
        ++self.presented;
        if (retired.retire) retired.retire(true);
      }
    }
    offset += event.length;
  }
  return true;
}

bool DrmAtomicPresenter::Pump() {
  auto& self = *impl_;
  if (self.fd < 0) return false;
  pollfd descriptor{self.fd, POLLIN, 0};
  const int ready = poll(&descriptor, 1, 0);
  if (ready < 0 && errno == EINTR) return true;
  if (ready < 0 || (descriptor.revents & (POLLERR | POLLHUP | POLLNVAL)))
    return self.Fail("drm-event-descriptor-failed");
  if (!(descriptor.revents & POLLIN)) return true;
  std::array<unsigned char, 4096> events{};
  // A lease can fail, or carry unsolicited events, before its first commit.
  // Drain readiness even while inactive; otherwise a level-triggered GTK watch
  // would spin forever on the same readable/error descriptor.
  const auto count = self.read_events(self.fd, events.data(), events.size());
  if (count < 0 && (errno == EINTR || errno == EAGAIN)) return true;
  if (count <= 0) return self.Fail("drm-event-read-failed");
  return ConsumeEvents(events.data(), static_cast<size_t>(count));
}

bool DrmAtomicPresenter::Stop() {
  auto& self = *impl_;
  if (self.fd < 0) return true;
  bool safe = true;
  if (self.enabled) {
    auto transaction = self.FrameTransaction(0, true);
    // A blocking disable waits for prior nonblocking updates. Never recycle a
    // framebuffer just because the nonblocking commit ioctl returned success.
    auto request = transaction.Request(DRM_MODE_ATOMIC_ALLOW_MODESET);
    safe = self.Ioctl(DRM_IOCTL_MODE_ATOMIC, &request) == 0;
    if (!safe) {
      self.error = "atomic-disable-failed";
    } else if (self.standard_dv && !self.VerifyStandardDv(false)) {
      safe = false;
      self.error = "standard-dv-connector-state-not-cleared";
    }
  }
  self.DestroyMode();
  close(self.fd);
  self.fd = -1;
  self.enabled = false;
  self.standard_dv_signaled = false;
  self.cookie = 0;
  auto current = std::move(self.current);
  auto queued = std::move(self.queued);
  self.current = self.queued = {};
  if (current.retire) current.retire(safe);
  if (queued.retire) queued.retire(safe);
  return safe;
}

int DrmAtomicPresenter::fd() const { return impl_->fd; }
bool DrmAtomicPresenter::pending() const { return impl_->queued.framebuffer != 0; }
uint64_t DrmAtomicPresenter::presented_frames() const { return impl_->presented; }
double DrmAtomicPresenter::refresh_rate() const {
  const auto& mode = impl_->mode;
  return mode.htotal && mode.vtotal ? 1000.0 * mode.clock / mode.htotal / mode.vtotal : 0.0;
}
bool DrmAtomicPresenter::standard_dv_signaled() const { return impl_->standard_dv_signaled; }
const std::string& DrmAtomicPresenter::error() const { return impl_->error; }

}  // namespace mpv
