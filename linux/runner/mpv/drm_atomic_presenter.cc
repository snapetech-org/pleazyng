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

#include "ps5_drm_link.h"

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
  DvTarget target;
  bool allow_cm4 = true;
  int plus_version = -1;
  bool rgb10 = false;
  uint32_t static_blob = 0, dynamic_blob = 0;
  static constexpr auto kPlus = "HDR10PLUS_VSIF";
  static constexpr auto kStatic = "HDR_OUTPUT_METADATA";
  bool standard_dv = false;
  bool ps5_link = false;
  uint32_t expected_ps5_edid = 0;
  uint32_t expected_hdmi_edid = 0;
  uint32_t port_number = 0;
  bool standard_dv_signaled = false;
  DrmScanoutFrame current;
  DrmScanoutFrame queued;
  uint64_t cookie = 0;
  uint64_t presented = 0;
  bool enabled = false;
  bool rejected_first_mode = false;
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
          (output.connector_type != DRM_MODE_CONNECTOR_HDMIA &&
           output.connector_type != DRM_MODE_CONNECTOR_DisplayPort) ||
          output.count_modes == 0 || output.count_modes > kMaxProperties)
        return {};
      const uint32_t port = output.connector_type;
      port_number = output.connector_type_id;
      std::vector<drm_mode_modeinfo> modes(output.count_modes);
      output.modes_ptr = Address(modes.data());
      output.count_props = 0;
      output.count_encoders = 0;
      if (Ioctl(DRM_IOCTL_MODE_GETCONNECTOR, &output) < 0 || output.connection != 1 || output.connector_type != port ||
          output.connector_id != id || output.connector_type_id != port_number)
        return {};
      if (output.count_modes > modes.size()) continue;
      ps5_link = port == DRM_MODE_CONNECTOR_DisplayPort;
      if (ps5_link) {
        drm_version version{};
        char driver[32]{};
        version.name = driver;
        version.name_len = sizeof(driver);
        if (Ioctl(DRM_IOCTL_VERSION, &version) < 0 || version.name_len != 6 || std::memcmp(driver, "amdgpu", 6))
          return {};
      }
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
    // Linux also exposes these writable display properties to legacy KMS
    // clients, so they need not have the ATOMIC-only visibility bit.
    const bool shared =
        !std::strcmp(name, "max bpc") || !std::strcmp(name, "Broadcast RGB") || !std::strcmp(name, "Colorspace") ||
        !std::strcmp(name, "scaling mode") || !std::strcmp(name, "underscan") || !std::strcmp(name, kStatic) ||
        !std::strcmp(name, kPlus) || !std::strcmp(name, "HDR10PLUS_METADATA") || !std::strcmp(name, "CTM") ||
        !std::strcmp(name, "DEGAMMA_LUT") || !std::strcmp(name, "GAMMA_LUT") || !std::strcmp(name, "VRR_ENABLED");
    return found->second.id && (shared || (flags & DRM_MODE_PROP_ATOMIC)) && !(flags & DRM_MODE_PROP_IMMUTABLE) &&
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

  static constexpr auto kStandard = kBridgeStandardDv;
  static constexpr auto kLowLatency = "DVBRIDGE_DV_LOW_LATENCY_LAB";

  static bool IsDvSwitch(const char* name) {
    return !std::strcmp(name, kStandard) || !std::strcmp(name, kLowLatency) || !std::strcmp(name, kPs5StandardDv) ||
           !std::strcmp(name, kBridgeDeepColor);
  }

  std::optional<DvSink> ReadSink() {
    const auto prop = connector_properties.find("EDID");
    if (prop == connector_properties.end() || !(prop->second.flags & DRM_MODE_PROP_BLOB) || !prop->second.value ||
        prop->second.value > UINT32_MAX)
      return {};
    drm_mode_get_blob blob{};
    blob.blob_id = prop->second.value;
    if (Ioctl(DRM_IOCTL_MODE_GETPROPBLOB, &blob) < 0 || blob.length < 256 || blob.length > 4096) return {};
    std::vector<uint8_t> bytes(blob.length);
    blob.data = Address(bytes.data());
    if (Ioctl(DRM_IOCTL_MODE_GETPROPBLOB, &blob) < 0 || blob.length != bytes.size()) return {};
    return ParseDvSink(bytes.data(), bytes.size());
  }

  bool ConfigureStandardDv(bool skip_standard = false, bool skip_low_latency = false) {
    constexpr auto kDepth = "max bpc";
    // The ATOMIC flag hides properties from legacy clients. Mutable
    // connector properties shared with legacy clients can also be committed.
    if (!Has(connector_properties, kDepth, DRM_MODE_PROP_RANGE)) return false;
    for (auto name : {kPlus, kStatic, "HDR10PLUS_METADATA"})
      if (connector_properties.count(name) && !Has(connector_properties, name, DRM_MODE_PROP_BLOB)) return false;
    const auto& depth = connector_properties.at(kDepth);
    const bool dedicated = connector_properties.count(kPs5StandardDv);
    const bool bridge = connector_properties.count(kStandard);
    const char* standard_name = ps5_link && dedicated ? kPs5StandardDv : kStandard;
    const bool rgb8 = Range(depth, 8, 8, false);
    const bool standard = !skip_standard && rgb8 && connector_properties.count(standard_name);
    if (ps5_link) {
      if (bridge == dedicated || !connector_properties.count("EDID") || connector_properties.count(kLowLatency))
        return false;
      if (bridge) {
        if (!Has(connector_properties, kBridgeDeepColor, DRM_MODE_PROP_RANGE) ||
            !Range(connector_properties.at(kBridgeDeepColor), 0, 1, true) || !IsPs5ProBridgePort(fd, port_number, call))
          return false;
        // HDR10 deep color conflicts with the byte-preserving RGB8 tunnel.
        signal_properties.push_back({kBridgeDeepColor, connector_properties.at(kBridgeDeepColor), 0});
      }
    }
    if (connector_properties.count("EDID") || !standard) {
      auto sink = ReadSink();
      if (!sink) return false;
      if (!standard || !sink->standard || (ps5_link && bridge && sink->hdmi14b)) {
        if (!skip_low_latency && rgb8 && connector_properties.count(kLowLatency) && sink->low_latency.peak_pq)
          target = sink->low_latency;
        else if ((!ps5_link || dedicated) && sink->pq_rgb && connector_properties.count(kStatic)) {
          rgb10 = true;
          if (connector_properties.count(kPlus)) plus_version = sink->hdr10plus_version;
        } else
          return false;
      } else {
        allow_cm4 = sink->dm_version >= 4;
      }
    }
    for (const char* name : {standard_name, kLowLatency}) {
      if (!connector_properties.count(name)) continue;
      if (!Has(connector_properties, name, DRM_MODE_PROP_RANGE)) return false;
      const auto& signal = connector_properties.at(name);
      if (!Range(signal, 0, 1, true)) return false;
      const bool selected = !rgb10 && (name == kLowLatency) == (target.peak_pq != 0);
      signal_properties.push_back({name, signal, selected ? 1u : 0u});
    }
    // Keep XR30 scanout. PS5 Linux can carry PQ as 12-bit 4:2:2 at
    // the TMDS clock of RGB8, but only with a 12 bpc ceiling.
    const bool allow_422 = rgb10 && ps5_link && Range(depth, 12, 12, false);
    const uint64_t bits = allow_422 ? 12 : rgb10 ? 10 : 8;
    if (bits == 10 && !Range(depth, bits, bits, false)) return false;
    signal_properties.push_back({kDepth, depth, bits});
    const auto set_enum = [&](const char* property, const char* name, bool required) {
      if (!connector_properties.count(property)) return !required;
      if (!Has(connector_properties, property, DRM_MODE_PROP_ENUM)) return false;
      const auto& definition = connector_properties.at(property);
      const auto value = EnumValue(definition, name);
      if (!value) return false;
      signal_properties.push_back({property, definition, *value});
      return true;
    };
    return set_enum("Broadcast RGB", "Full", true) && set_enum("Colorspace", rgb10 ? "BT2020_RGB" : "Default", rgb10) &&
           set_enum("scaling mode", "None", false) && set_enum("underscan", "off", false);
  }

  bool VerifyStandardDv(bool enabled, bool* rollback = nullptr) {
    // The dedicated PS5 driver returns zero for a requested vendor blob
    // only after clearing the slot on the same live PQ link. A previous
    // ID, a missing property, or a failed cleanup is never a fallback.
    auto metadata_matches = [&](const char* name, uint64_t value) {
      if (!enabled) return value == 0;
      if (rollback && name == kPlus && ps5_link && rgb10 && plus_version >= 0 && dynamic_blob && value == 0) {
        *rollback = true;
        return true;
      }
      return value == (name == kPlus ? dynamic_blob : name == kStatic ? static_blob : 0u);
    };
    // Once the link is active, use a single snapshot on each flip.
    // Property IDs and expected values were checked at the first modeset.
    // Re-querying every definition here adds dozens of ioctls per frame.
    if (enabled && standard_dv_signaled) {
      std::array<uint32_t, kMaxProperties> ids{};
      std::array<uint64_t, kMaxProperties> values{};
      drm_mode_obj_get_properties request{};
      request.obj_id = connector;
      request.obj_type = DRM_MODE_OBJECT_CONNECTOR;
      request.count_props = kMaxProperties;
      request.props_ptr = Address(ids.data());
      request.prop_values_ptr = Address(values.data());
      if (Ioctl(DRM_IOCTL_MODE_OBJ_GETPROPERTIES, &request) < 0 || request.count_props != connector_properties.size())
        return false;
      auto matches = [&](uint32_t id, uint64_t expected, const char* metadata = nullptr) {
        bool found = false;
        for (size_t i = 0; i < request.count_props; ++i) {
          if (ids[i] != id) continue;
          if (found || (metadata ? !metadata_matches(metadata, values[i]) : values[i] != expected)) return false;
          found = true;
        }
        return found;
      };
      if (!matches(connector_properties.at("CRTC_ID").id, crtc)) return false;
      const auto edid = connector_properties.find("EDID");
      if (edid != connector_properties.end() && !matches(edid->second.id, edid->second.value)) return false;
      for (auto name : {kPlus, kStatic, "HDR10PLUS_METADATA"}) {
        const auto entry = connector_properties.find(name);
        if (entry != connector_properties.end() && !matches(entry->second.id, 0, name)) return false;
      }
      for (const auto& signal : signal_properties)
        if (!matches(signal.property.id, signal.enabled)) return false;
      return true;
    }
    std::map<std::string, Property> applied;
    if (!Properties(connector, DRM_MODE_OBJECT_CONNECTOR, &applied)) return false;
    if (enabled && (!applied.count("CRTC_ID") || applied.at("CRTC_ID").value != crtc)) return false;
    const auto edid = connector_properties.find("EDID");
    if (enabled && edid != connector_properties.end() &&
        (!applied.count("EDID") || applied.at("EDID").value != edid->second.value))
      return false;
    for (auto name : {kPlus, kStatic, "HDR10PLUS_METADATA"}) {
      if (!connector_properties.count(name)) continue;
      if (!applied.count(name) || applied.at(name).id != connector_properties.at(name).id ||
          !metadata_matches(name, applied.at(name).value))
        return false;
    }
    for (const auto& signal : signal_properties) {
      const auto found = applied.find(signal.name);
      const uint64_t restored = IsDvSwitch(signal.name) ? 0 : signal.property.value;
      if (found == applied.end() || found->second.id != signal.property.id ||
          found->second.value != (enabled ? signal.enabled : restored))
        return false;
    }
    return true;
  }

  uint32_t MakeBlob(const void* data, uint32_t length) {
    drm_mode_create_blob blob{};
    blob.data = Address(data);
    blob.length = length;
    return Ioctl(DRM_IOCTL_MODE_CREATEPROPBLOB, &blob) == 0 ? blob.blob_id : 0;
  }

  void DropBlob(uint32_t id) {
    if (!id) return;
    drm_mode_destroy_blob destroy{};
    destroy.blob_id = id;
    Ioctl(DRM_IOCTL_MODE_DESTROYPROPBLOB, &destroy);
  }

  struct PendingMetadata {
    Impl& owner;
    uint32_t hdr = 0, vendor = 0;
    ~PendingMetadata() {
      owner.DropBlob(hdr);
      owner.DropBlob(vendor);
    }
    bool Create(const Hdr10PlusFrame& frame) {
      if (!frame.Valid(owner.plus_version)) return false;
      hdr_output_metadata metadata{};
      auto& pq = metadata.hdmi_metadata_type1;
      pq.eotf = 2;                              // ST 2084, static metadata type 1
      pq.display_primaries[0] = {8500, 39850};  // G, B, R in 0.00002 units
      pq.display_primaries[1] = {6550, 2300};
      pq.display_primaries[2] = {35400, 14600};
      pq.white_point = {15635, 16450};
      pq.max_display_mastering_luminance = frame.max_nits;
      pq.min_display_mastering_luminance = frame.min_0001_nits;
      hdr = owner.MakeBlob(&metadata, sizeof(metadata));
      if (frame.static_pq) return hdr != 0;
      if (hdr) vendor = owner.MakeBlob(frame.payload.data(), frame.payload.size());
      return hdr && vendor;
    }
  };

  Transaction FrameTransaction(uint32_t framebuffer, bool disable, uint32_t hdr = 0, uint32_t vendor = 0) const {
    Transaction transaction;
    auto add = [&transaction](uint32_t object, const auto& properties, const char* name, uint64_t value) {
      const auto found = properties.find(name);
      if (found != properties.end()) transaction.Add(object, found->second.id, value);
    };
    add(connector, connector_properties, "CRTC_ID", disable ? 0 : crtc);
    if (Has(connector_properties, kStatic, DRM_MODE_PROP_BLOB)) add(connector, connector_properties, kStatic, hdr);
    if (Has(connector_properties, kPlus, DRM_MODE_PROP_BLOB)) add(connector, connector_properties, kPlus, vendor);
    if (Has(connector_properties, "HDR10PLUS_METADATA", DRM_MODE_PROP_BLOB))
      add(connector, connector_properties, "HDR10PLUS_METADATA", 0);
    if (standard_dv) {
      for (const auto& signal : signal_properties) {
        const uint64_t previous = IsDvSwitch(signal.name) ? 0 : signal.property.value;
        transaction.Add(connector, signal.property.id, disable ? previous : signal.enabled);
      }
      if (!(ps5_link && connector_properties.count(kStandard)) &&
          Has(connector_properties, kBridgeDeepColor, DRM_MODE_PROP_RANGE))
        add(connector, connector_properties, kBridgeDeepColor, 0);
    } else {
      for (const char* name : {kStandard, kLowLatency})
        if (Has(connector_properties, name, DRM_MODE_PROP_RANGE)) add(connector, connector_properties, name, 0);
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

DrmAtomicPresenter::DrmAtomicPresenter(
    int owned_fd, DrmIoctl ioctl, ReadEvents read_events, uint32_t expected_ps5_edid, uint32_t expected_hdmi_edid)
    : impl_(std::make_unique<Impl>(owned_fd, ioctl, read_events)) {
  impl_->expected_ps5_edid = expected_ps5_edid;
  impl_->expected_hdmi_edid = expected_hdmi_edid;
}
DrmAtomicPresenter::~DrmAtomicPresenter() { Stop(); }

bool DrmAtomicPresenter::Configure(
    uint32_t connector, uint32_t crtc, uint32_t plane, const drm_mode_modeinfo& mode, DrmOutputEncoding encoding) {
  auto& self = *impl_;
  if (self.enabled || self.queued.framebuffer) return self.Fail("presentation-already-active");
  self.rejected_first_mode = false;
  self.DestroyMode();
  self.connector = self.crtc = self.plane = 0;
  self.target = {};
  self.allow_cm4 = true;
  self.plus_version = -1;
  self.rgb10 = false;
  const bool pq_only = encoding == DrmOutputEncoding::kPqOnly;
  self.standard_dv = encoding == DrmOutputEncoding::kStandardDolbyVision || pq_only;
  self.standard_dv_signaled = false;
  self.signal_properties.clear();
  struct stat descriptor {};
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
  if (self.expected_ps5_edid && (!self.ps5_link || !self.connector_properties.count("EDID") ||
                                 self.connector_properties.at("EDID").value != self.expected_ps5_edid))
    return self.Fail("ps5-display-changed-before-modeset");
  if (self.expected_hdmi_edid && (self.ps5_link || !self.connector_properties.count("EDID") ||
                                  self.connector_properties.at("EDID").value != self.expected_hdmi_edid))
    return self.Fail("hdmi-display-changed-before-modeset");
  if (self.ps5_link && !self.standard_dv) return self.Fail("ps5-hdmi-dv-only");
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
                           !self.ConfigureStandardDv(pq_only, pq_only)))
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
    uint32_t connector, uint32_t width, uint32_t height, double source_fps, bool pq_only) {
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
  const drm_mode_modeinfo* pulldown = nullptr;
  double score = 0.05;
  for (const auto& mode : modes) {
    if (mode.hdisplay != width || mode.vdisplay != height || !mode.htotal || !mode.vtotal || mode.vscan > 1 ||
        (mode.flags & (DRM_MODE_FLAG_INTERLACE | DRM_MODE_FLAG_DBLSCAN | DRM_MODE_FLAG_3D_MASK)))
      continue;
    const double rate = 1000.0 * mode.clock / mode.htotal / mode.vtotal;
    // Stock PS5 timings include 60 Hz. Prefer native 24 Hz whenever
    // available, then use exact 3:2 presentation at the original resolution.
    if (self.ps5_link && std::abs(rate - 60) < .1 && std::abs(source_fps - 24) < .05 &&
        std::abs(rate - source_fps * 2.5) < .01)
      pulldown = &mode;
    const double multiple = std::round(rate / source_fps);
    if (multiple < 1 || rate > 120) continue;
    const double error = std::abs(rate / multiple - source_fps) + (multiple - 1) / 10000;
    if (error >= score) continue;
    selected = &mode;
    score = error;
  }
  if (!selected) selected = pulldown;
  const auto encoding = pq_only ? DrmOutputEncoding::kPqOnly : DrmOutputEncoding::kStandardDolbyVision;
  return selected ? Configure(connector, crtc, primary, *selected, encoding)
                  : self.Fail("standard-dv-matching-connector-mode-unavailable");
}

bool DrmAtomicPresenter::RetryRejectedDvMode() {
  auto& self = *impl_;
  if (!std::exchange(self.rejected_first_mode, false) || self.fd < 0 || !self.mode_blob || self.enabled ||
      self.queued.framebuffer || !self.standard_dv || self.rgb10 ||
      (self.ps5_link && !self.connector_properties.count(kPs5StandardDv)))
    return false;
  // Never trust an old EDID after a hotplug. Check the same lease and
  // connector snapshot before trying the next signal on this timing.
  const bool tried_low_latency = self.target.peak_pq != 0;
  const bool was_ps5 = self.ps5_link;
  const auto modes = self.ConnectorModes(self.connector);
  const auto old_edid = self.connector_properties.find("EDID");
  std::map<std::string, Property> current;
  if (was_ps5 == self.ps5_link &&
      std::any_of(modes.begin(), modes.end(), [&](const auto& mode) { return SameTiming(self.mode, mode); }) &&
      old_edid != self.connector_properties.end() && self.LeaseContains(self.connector, self.crtc, self.plane) &&
      self.Properties(self.connector, DRM_MODE_OBJECT_CONNECTOR, &current) && current.count("EDID") &&
      (!was_ps5 || (current.count(kPs5StandardDv) &&
                    current.at(kPs5StandardDv).id == self.connector_properties.at(kPs5StandardDv).id)) &&
      current.at("EDID").value == old_edid->second.value) {
    self.connector_properties = std::move(current);
    self.target = {};
    self.allow_cm4 = true;
    self.signal_properties.clear();
    if (self.ConfigureStandardDv(true, tried_low_latency)) {
      self.error.clear();
      return true;
    }
  }
  self.DestroyMode();
  return self.Fail("no-compatible-alternate-hdr-mode");
}

bool DrmAtomicPresenter::Submit(DrmScanoutFrame frame) {
  auto& self = *impl_;
  self.rejected_first_mode = false;
  if (self.fd < 0 || !self.mode_blob) return self.Fail("atomic-output-not-configured");
  if (self.queued.framebuffer) return self.Fail("atomic-flip-pending");
  if (!frame.framebuffer || !frame.retire || frame.framebuffer == self.current.framebuffer ||
      frame.width != self.mode.hdisplay || frame.height != self.mode.vdisplay)
    return self.Fail("invalid-atomic-frame");
  Impl::PendingMetadata metadata{self};
  if (self.rgb10 && !metadata.Create(frame.hdr10plus)) return self.Fail("hdr-metadata-invalid");
  auto transaction = self.FrameTransaction(frame.framebuffer, false, metadata.hdr, metadata.vendor);
  const uint32_t modeset = self.enabled ? 0 : DRM_MODE_ATOMIC_ALLOW_MODESET;
  auto request = transaction.Request(DRM_MODE_ATOMIC_TEST_ONLY | modeset);
  if (self.Ioctl(DRM_IOCTL_MODE_ATOMIC, &request) < 0) {
    self.rejected_first_mode = !self.enabled;
    return self.Fail("atomic-test-rejected");
  }
  uint64_t cookie = next_cookie.fetch_add(1);
  if (!cookie) cookie = next_cookie.fetch_add(1);
  // The PS5 bridge acknowledges VSIF and unmutes after the first vblank.
  // A nonblocking first modeset could deliver its event before that point.
  const uint32_t async = self.ps5_link && modeset ? 0 : DRM_MODE_ATOMIC_NONBLOCK;
  request = transaction.Request(async | DRM_MODE_PAGE_FLIP_EVENT | modeset, cookie);
  if (self.Ioctl(DRM_IOCTL_MODE_ATOMIC, &request) < 0) {
    self.rejected_first_mode = !self.enabled;
    return self.Fail("atomic-commit-rejected");
  }
  // Keep the submitted IDs through readback. The kernel retains references
  // to any previous blobs still needed by an in-flight commit.
  std::swap(self.static_blob, metadata.hdr);
  std::swap(self.dynamic_blob, metadata.vendor);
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
        if (self.standard_dv) {
          bool rollback = false;
          if (!self.VerifyStandardDv(true, &rollback)) {
            self.standard_dv_signaled = false;
            return self.Fail("standard-dv-connector-state-not-applied");
          }
          if (rollback) self.plus_version = -1;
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
  self.DropBlob(self.static_blob);
  self.DropBlob(self.dynamic_blob);
  self.static_blob = self.dynamic_blob = 0;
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
bool DrmAtomicPresenter::allows_cm4() const { return impl_->allow_cm4; }
DvTarget DrmAtomicPresenter::low_latency_target() const { return impl_->target; }
bool DrmAtomicPresenter::standard_dv_signaled() const { return impl_->standard_dv_signaled && !impl_->rgb10; }
bool DrmAtomicPresenter::static_hdr10() const { return impl_->rgb10 && impl_->plus_version < 0; }
bool DrmAtomicPresenter::hdr10_signaled() const { return impl_->standard_dv_signaled && static_hdr10(); }
bool DrmAtomicPresenter::UseStaticHdr10() {
  auto& self = *impl_;
  if (self.fd < 0 || !self.mode_blob || self.queued.framebuffer || !self.rgb10 || self.plus_version < 0) return false;
  // Keep active blobs alive until the new commit retires them. Do not
  // advertise the new signal until the matching flip confirms VSIF = 0.
  self.standard_dv_signaled = false;
  self.plus_version = -1;
  return true;
}
bool DrmAtomicPresenter::ps5_pro_bridge() const {
  return impl_->ps5_link && impl_->mode_blob && impl_->standard_dv &&
         impl_->connector_properties.count(kBridgeStandardDv);
}
int DrmAtomicPresenter::hdr10plus_version() const { return impl_->plus_version; }
bool DrmAtomicPresenter::hdr10plus_signaled() const { return impl_->standard_dv_signaled && impl_->plus_version >= 0; }
const std::string& DrmAtomicPresenter::error() const { return impl_->error; }

}  // namespace mpv
