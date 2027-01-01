#include "wayland_drm_lease.h"

#include <fcntl.h>
#include <poll.h>
#include <sys/stat.h>
#include <unistd.h>
#include <wayland-client.h>

#include <cerrno>
#include <cstring>
#include <map>
#include <sstream>
#include <utility>

#include "drm-lease-v1-client-protocol.h"
#include "drm_atomic_presenter.h"

namespace mpv {
namespace {

void Close(int* fd) {
  if (*fd >= 0) close(*fd);
  *fd = -1;
}

bool CloseOnExec(int fd) {
  const int flags = fcntl(fd, F_GETFD);
  return flags >= 0 && fcntl(fd, F_SETFD, flags | FD_CLOEXEC) == 0;
}

}  // namespace

struct WaylandDrmLease::Impl {
  struct Device;
  struct Connector {
    Device* device = nullptr;
    wp_drm_lease_connector_v1* proxy = nullptr;
    uint32_t id = 0;
    std::string name;
    bool complete = false;
    uint64_t offer = 0;
    DrmDvConnector driver;
  };
  struct Device {
    Impl* owner = nullptr;
    uint32_t global = 0;
    wp_drm_lease_device_v1* proxy = nullptr;
    int fd = -1;
    uint64_t identity = 0;
    bool complete = false;
    bool releasing = false;
    std::map<wp_drm_lease_connector_v1*, std::unique_ptr<Connector>> connectors;
  };

  explicit Impl(Probe query, EventRead reader) : probe(std::move(query)), read_events(reader) {}
  Probe probe;
  EventRead read_events;
  wl_display* display = nullptr;
  wl_registry* registry = nullptr;
  wl_callback* initial_sync = nullptr;
  std::map<uint32_t, std::unique_ptr<Device>> devices;
  wp_drm_lease_v1* lease = nullptr;
  int fd = -1;
  std::unique_ptr<DrmAtomicPresenter> presenter;
  bool last_clear_uncertain = false;
  DrmLeaseTarget requested;
  uint32_t requested_property = 0;
  uint32_t requested_low_latency = 0;
  uint32_t requested_hdr10plus = 0;
  uint32_t requested_ps5_edid = 0;
  uint32_t requested_hdmi_edid = 0;
  uint32_t requested_hdr10 = 0;
  uint64_t next_offer = 1;
  uint64_t offer_revision = 0;
  bool registry_complete = false;
  bool write_pending = false;
  std::string state = "not-started";

  static void RegistryGlobal(
      void* data, wl_registry* registry, uint32_t name, const char* interface, uint32_t version) {
    auto* self = static_cast<Impl*>(data);
    if (std::strcmp(interface, "wp_drm_lease_device_v1") != 0 || version < 1 || self->devices.size() >= 32) return;
    auto device = std::make_unique<Device>();
    device->owner = self;
    device->global = name;
    device->proxy =
        static_cast<wp_drm_lease_device_v1*>(wl_registry_bind(registry, name, &wp_drm_lease_device_v1_interface, 1));
    if (!device->proxy) return;
    static const wp_drm_lease_device_v1_listener listener = {DeviceFd, DeviceConnector, DeviceDone, DeviceReleased};
    wp_drm_lease_device_v1_add_listener(device->proxy, &listener, device.get());
    self->devices.emplace(name, std::move(device));
  }

  static void RegistryRemove(void* data, wl_registry*, uint32_t name) {
    auto* self = static_cast<Impl*>(data);
    const auto found = self->devices.find(name);
    if (found == self->devices.end()) return;
    ++self->offer_revision;
    auto& device = *found->second;
    if (self->lease && self->requested.device_global == name) {
      self->EndLease("device-removed");
    }
    // release is asynchronous; keep listeners alive to discard in-flight fd
    // and connector events until the compositor sends released.
    if (!device.releasing) {
      device.releasing = true;
      device.complete = false;
      wp_drm_lease_device_v1_release(device.proxy);
    }
  }

  static void DeviceFd(void* data, wp_drm_lease_device_v1*, int fd) {
    auto* device = static_cast<Device*>(data);
    if (device->releasing || device->fd >= 0 || !CloseOnExec(fd)) {
      close(fd);
      return;
    }
    struct stat node {};
    if (fstat(fd, &node) < 0 || !S_ISCHR(node.st_mode)) {
      close(fd);
      return;
    }
    device->fd = fd;
    device->identity = static_cast<uint64_t>(node.st_rdev);
  }

  static void DeviceConnector(void* data, wp_drm_lease_device_v1*, wp_drm_lease_connector_v1* proxy) {
    auto* device = static_cast<Device*>(data);
    if (device->releasing || device->fd < 0 || device->connectors.size() >= 256) {
      wp_drm_lease_connector_v1_destroy(proxy);
      return;
    }
    device->complete = false;
    auto connector = std::make_unique<Connector>();
    connector->device = device;
    connector->proxy = proxy;
    static const wp_drm_lease_connector_v1_listener listener = {
        ConnectorName, ConnectorDescription, ConnectorId, ConnectorDone, ConnectorWithdrawn};
    wp_drm_lease_connector_v1_add_listener(proxy, &listener, connector.get());
    device->connectors.emplace(proxy, std::move(connector));
  }

  static void DeviceDone(void* data, wp_drm_lease_device_v1*) {
    auto* device = static_cast<Device*>(data);
    if (!device->releasing && !device->complete) {
      device->complete = true;
      ++device->owner->offer_revision;
    }
  }

  static void DeviceReleased(void* data, wp_drm_lease_device_v1*) {
    auto* device = static_cast<Device*>(data);
    auto* owner = device->owner;
    const uint32_t global = device->global;
    owner->DestroyDevice(*device, false);
    owner->devices.erase(global);
  }

  static void ConnectorName(void* data, wp_drm_lease_connector_v1*, const char* name) {
    static_cast<Connector*>(data)->name = name ? std::string(name).substr(0, 256) : "";
  }
  static void ConnectorDescription(void*, wp_drm_lease_connector_v1*, const char*) {}
  static void ConnectorId(void* data, wp_drm_lease_connector_v1*, uint32_t id) {
    static_cast<Connector*>(data)->id = id;
  }
  static void ConnectorDone(void* data, wp_drm_lease_connector_v1*) {
    auto* connector = static_cast<Connector*>(data);
    auto* device = connector->device;
    if (device->releasing || connector->id == 0 || connector->name.empty()) return;
    connector->driver = device->owner->probe(device->fd, connector->id, false);
    connector->complete = true;
    connector->offer = device->owner->next_offer++;
    ++device->owner->offer_revision;
  }
  static void ConnectorWithdrawn(void* data, wp_drm_lease_connector_v1* proxy) {
    auto* connector = static_cast<Connector*>(data);
    auto* device = connector->device;
    device->complete = false;
    ++device->owner->offer_revision;
    // Withdrawal removes an *offer*, not an existing or pending lease. In
    // particular, compositors may withdraw the offer before sending lease_fd.
    wp_drm_lease_connector_v1_destroy(proxy);
    device->connectors.erase(proxy);
  }

  static void SyncDone(void* data, wl_callback* callback, uint32_t) {
    auto* self = static_cast<Impl*>(data);
    self->registry_complete = true;
    wl_callback_destroy(callback);
    self->initial_sync = nullptr;
  }

  static void LeaseFd(void* data, wp_drm_lease_v1*, int received_fd) {
    auto* self = static_cast<Impl*>(data);
    if (self->state != "requested" || self->fd >= 0 || !CloseOnExec(received_fd)) {
      close(received_fd);
      self->EndLease("invalid-lease-descriptor");
      return;
    }
    const auto report = self->probe(received_fd, self->requested.connector, true);
    if (!report.can_request_video_lease() || !report.connector_leased || report.device != self->requested.device ||
        report.standard_dv_property != self->requested_property ||
        report.low_latency_property != self->requested_low_latency ||
        report.hdr10plus_property != self->requested_hdr10plus || report.hdr10_property != self->requested_hdr10 ||
        report.hdmi_edid_blob != self->requested_hdmi_edid || report.ps5_edid_blob != self->requested_ps5_edid) {
      close(received_fd);
      self->EndLease("lease-connector-validation-failed");
      return;
    }
    self->fd = received_fd;
    self->presenter = std::make_unique<DrmAtomicPresenter>(
        received_fd, nullptr, self->read_events, report.ps5_edid_blob, report.hdmi_edid_blob);
    self->state = "leased";
  }

  static void LeaseFinished(void* data, wp_drm_lease_v1*) {
    auto* self = static_cast<Impl*>(data);
    self->EndLease(self->fd >= 0 ? "revoked" : "rejected");
  }

  void EndLease(const char* reason) {
    // The presenter owns fd after a validated grant. Its destructor first
    // disables scanout, closes the lease, then retires held frame storage.
    if (presenter) {
      const bool had_scanout = presenter->pending() || presenter->presented_frames() != 0;
      const bool stopped = presenter->Stop();
      if (!stopped || had_scanout) last_clear_uncertain = !stopped;
    }
    presenter.reset();
    fd = -1;
    if (lease) wp_drm_lease_v1_destroy(lease);
    lease = nullptr;
    requested = {};
    requested_property = requested_low_latency = requested_hdr10plus = requested_ps5_edid = 0;
    requested_hdmi_edid = requested_hdr10 = 0;
    state = reason;
  }

  void DestroyDevice(Device& device, bool send_release) {
    for (auto& entry : device.connectors) {
      wp_drm_lease_connector_v1_destroy(entry.first);
    }
    device.connectors.clear();
    Close(&device.fd);
    if (device.proxy) {
      if (send_release && !device.releasing) {
        wp_drm_lease_device_v1_release(device.proxy);
      }
      wp_drm_lease_device_v1_destroy(device.proxy);
    }
    device.proxy = nullptr;
  }

  bool Bind() {
    if (!display) {
      state = "compositor-unavailable";
      return false;
    }
    registry = wl_display_get_registry(display);
    if (!registry) {
      Shutdown();
      state = "registry-unavailable";
      return false;
    }
    static const wl_registry_listener listener = {RegistryGlobal, RegistryRemove};
    wl_registry_add_listener(registry, &listener, this);
    initial_sync = wl_display_sync(display);
    if (!initial_sync) {
      Shutdown();
      state = "registry-sync-unavailable";
      return false;
    }
    static const wl_callback_listener sync_listener = {SyncDone};
    wl_callback_add_listener(initial_sync, &sync_listener, this);
    state = "discovering";
    return true;
  }

  void Shutdown() {
    EndLease("stopped");
    if (initial_sync) wl_callback_destroy(initial_sync);
    initial_sync = nullptr;
    for (auto& entry : devices) DestroyDevice(*entry.second, true);
    devices.clear();
    if (registry) wl_registry_destroy(registry);
    registry = nullptr;
    // No listener is dispatched after proxy destruction. Closing this private
    // connection also closes queued ancillary fds and retires server objects
    // when release acknowledgement cannot arrive (timeout/dead compositor).
    if (display) {
      wl_display_flush(display);
      wl_display_disconnect(display);
    }
    display = nullptr;
    registry_complete = false;
    write_pending = false;
  }
};

WaylandDrmLease::WaylandDrmLease(Probe probe, EventRead read_events)
    : impl_(std::make_unique<Impl>(std::move(probe), read_events)) {}
WaylandDrmLease::~WaylandDrmLease() { Stop(); }

bool WaylandDrmLease::Start(const char* display_name) {
  Stop();
  impl_->display = wl_display_connect(display_name);
  return impl_->Bind();
}
bool WaylandDrmLease::StartWithConnectedSocket(int fd) {
  Stop();
  impl_->display = wl_display_connect_to_fd(fd);
  return impl_->Bind();
}
void WaylandDrmLease::Stop() { impl_->Shutdown(); }

bool WaylandDrmLease::Pump() {
  auto& self = *impl_;
  if (!self.display) return false;
  auto failed = [&self]() {
    self.Shutdown();
    self.state = "compositor-disconnected";
    return false;
  };
  if (wl_display_dispatch_pending(self.display) < 0) return failed();
  const int flushed = wl_display_flush(self.display);
  self.write_pending = flushed < 0 && errno == EAGAIN;
  if (flushed < 0 && !self.write_pending) return failed();
  if (wl_display_prepare_read(self.display) < 0) return true;
  pollfd descriptor{wl_display_get_fd(self.display), POLLIN, 0};
  const int available = poll(&descriptor, 1, 0);
  if (available < 0 || (descriptor.revents & (POLLERR | POLLHUP | POLLNVAL))) {
    wl_display_cancel_read(self.display);
    if (available < 0 && errno == EINTR) return true;
    return failed();
  }
  if (descriptor.revents & POLLIN) {
    if (wl_display_read_events(self.display) < 0) return failed();
    if (wl_display_dispatch_pending(self.display) < 0) return failed();
  } else {
    wl_display_cancel_read(self.display);
  }
  if (self.presenter && !self.presenter->Pump()) self.EndLease("presentation-failed");
  // Callbacks can enqueue binds, destroys or releases. Flush those as well and
  // let the caller watch writable readiness only when the socket is full.
  const int final_flush = wl_display_flush(self.display);
  self.write_pending = final_flush < 0 && errno == EAGAIN;
  if (final_flush < 0 && !self.write_pending) return failed();
  return true;
}

int WaylandDrmLease::event_fd() const { return impl_->display ? wl_display_get_fd(impl_->display) : -1; }
bool WaylandDrmLease::wants_write() const { return impl_->write_pending; }
bool WaylandDrmLease::discovery_complete() const {
  if (!impl_->registry_complete) return false;
  for (const auto& entry : impl_->devices)
    if (!entry.second->complete && !entry.second->releasing) return false;
  return true;
}
uint64_t WaylandDrmLease::offer_revision() const { return impl_->offer_revision; }

std::vector<DrmLeaseOffer> WaylandDrmLease::Offers() const {
  std::vector<DrmLeaseOffer> result;
  for (const auto& entry : impl_->devices) {
    const auto& device = *entry.second;
    if (device.releasing || !device.complete || device.fd < 0) continue;
    for (const auto& offered : device.connectors) {
      const auto& connector = *offered.second;
      if (!connector.complete) continue;
      result.push_back(
          {{device.global, device.identity, connector.id, connector.offer}, connector.name, connector.driver});
    }
  }
  return result;
}

bool WaylandDrmLease::Request(const DrmLeaseTarget& target) {
  auto& self = *impl_;
  if (!self.display || self.lease || target.offer == 0) return false;
  const auto found = self.devices.find(target.device_global);
  if (found == self.devices.end()) return false;
  auto& device = *found->second;
  if (!device.complete || device.releasing || device.fd < 0 || device.identity != target.device) return false;
  for (const auto& entry : device.connectors) {
    const auto& connector = *entry.second;
    if (!connector.complete || connector.id != target.connector || connector.offer != target.offer) continue;
    // Requery after selection: hotplug/driver state may change independently
    // of when the queued Wayland offer update reaches this client.
    const auto current = self.probe(device.fd, connector.id, false);
    if (!current.can_request_video_lease() || current.device != target.device ||
        current.standard_dv_property != connector.driver.standard_dv_property ||
        current.low_latency_property != connector.driver.low_latency_property ||
        current.hdr10plus_property != connector.driver.hdr10plus_property ||
        current.hdmi_edid_blob != connector.driver.hdmi_edid_blob ||
        current.hdr10_property != connector.driver.hdr10_property ||
        current.ps5_edid_blob != connector.driver.ps5_edid_blob)
      return false;
    auto* request = wp_drm_lease_device_v1_create_lease_request(device.proxy);
    if (!request) return false;
    wp_drm_lease_request_v1_request_connector(request, connector.proxy);
    self.lease = wp_drm_lease_request_v1_submit(request);
    if (!self.lease) return false;
    self.requested = target;
    self.requested_property = current.standard_dv_property;
    self.requested_low_latency = current.low_latency_property;
    self.requested_hdr10plus = current.hdr10plus_property;
    self.requested_ps5_edid = current.ps5_edid_blob;
    self.requested_hdmi_edid = current.hdmi_edid_blob;
    self.requested_hdr10 = current.hdr10_property;
    self.state = "requested";
    static const wp_drm_lease_v1_listener listener = {Impl::LeaseFd, Impl::LeaseFinished};
    wp_drm_lease_v1_add_listener(self.lease, &listener, &self);
    return true;
  }
  return false;
}

void WaylandDrmLease::Release() { impl_->EndLease("released"); }
int WaylandDrmLease::leased_fd() const { return impl_->presenter ? impl_->presenter->fd() : -1; }
DrmAtomicPresenter* WaylandDrmLease::presenter() const { return impl_->presenter.get(); }

std::string WaylandDrmLease::Diagnostics() const {
  const auto offers = Offers();
  size_t candidates = 0;
  for (const auto& offer : offers) {
    if (offer.driver.can_request_standard_dv_lease()) ++candidates;
  }
  std::string state = impl_->state;
  if (state == "discovering" && impl_->registry_complete) {
    state = impl_->devices.empty() ? "protocol-unavailable" : "discovery-active";
  }
  std::ostringstream result;
  const bool signaled = impl_->presenter && impl_->presenter->standard_dv_signaled();
  const bool plus = impl_->presenter && impl_->presenter->hdr10plus_signaled();
  const bool hdr10 = impl_->presenter && impl_->presenter->hdr10_signaled();
  const bool low_latency = signaled && impl_->presenter->low_latency_target().peak_pq;
  result << "native-dv="
         << (low_latency ? "low-latency-kernel-confirmed"
             : signaled  ? "standard-kernel-confirmed"
                         : "unavailable")
         << ";lease-state=" << state << ";offers=" << offers.size() << ";standard-dv-driver-candidates=" << candidates
         << ";hdr10plus=" << (plus ? "kernel-confirmed" : "inactive")
         << ";hdr10=" << (hdr10 ? "kernel-confirmed" : "inactive") << ";carrier="
         << (low_latency     ? "low-latency-422-12"
             : signaled      ? "standard-rgb8"
             : plus || hdr10 ? "bt2020-pq-rgb10"
                             : "inactive")
         << ";atomic-presenter=" << (impl_->presenter ? "leased" : "inactive")
         << ";atomic-presented-frames=" << (impl_->presenter ? impl_->presenter->presented_frames() : 0)
         << ";last-output-clear=" << (impl_->last_clear_uncertain ? "uncertain" : "no-failure-recorded");
  if (impl_->requested_ps5_edid) result << ";ps5-hdmi=" << (signaled || plus || hdr10 ? "kernel-confirmed" : "pending");
  return result.str();
}

}  // namespace mpv
