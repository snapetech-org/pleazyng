#include "wayland_drm_lease.h"

#include <dirent.h>
#include <fcntl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>
#include <wayland-server.h>

#include <cassert>
#include <cstdio>
#include <memory>
#include <string>
#include <vector>

#include "drm-lease-v1-server-protocol.h"
#include "drm_atomic_presenter.h"

namespace {

struct Server {
  struct Device;
  struct Connector {
    Device* device = nullptr;
    wl_resource* resource = nullptr;
  };
  struct Device {
    Server* owner = nullptr;
    wl_global* global = nullptr;
    wl_resource* resource = nullptr;
    const char* node = "/dev/null";
    std::vector<std::unique_ptr<Connector>> connectors;
  };
  struct Request {
    Device* device;
    Connector* connector = nullptr;
  };
  wl_display* display = wl_display_create();
  wl_client* client = nullptr;
  std::vector<std::unique_ptr<Device>> devices;
  wl_resource* lease = nullptr;
  bool grant = true;
  bool delay = false;
  bool withdraw_on_grant = false;
  bool wrong_device = false;
  bool lease_membership_valid = true;
  bool driver_supported = true;
  int requests = 0;
  int inspected_lease_fd = -1;

  ~Server() {
    wl_display_destroy_clients(display);
    wl_display_destroy(display);
  }

  mpv::DrmDvConnector Probe(int fd, uint32_t connector, bool leased) {
    struct stat node{};
    assert(fstat(fd, &node) == 0);
    if (leased) inspected_lease_fd = fd;
    mpv::DrmDvConnector result;
    result.queried = result.atomic_client = result.connected_hdmi = true;
    result.device = static_cast<uint64_t>(node.st_rdev);
    result.connector = connector;
    result.connector_leased = leased && lease_membership_valid;
    result.standard_dv_property = driver_supported ? 73 : 0;
    result.driver = "protocol-fixture-not-a-gpu";
    return result;
  }

  void Connect(mpv::WaylandDrmLease& owner) {
    int pair[2];
    assert(socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, pair) == 0);
    client = wl_client_create(display, pair[0]);
    assert(client && owner.StartWithConnectedSocket(pair[1]));
    Drain(owner);
  }

  void Drain(mpv::WaylandDrmLease& owner) {
    for (int i = 0; i < 16; ++i) {
      owner.Pump();
      assert(wl_event_loop_dispatch(wl_display_get_event_loop(display), 0) == 0);
      wl_display_flush_clients(display);
    }
    owner.Pump();
  }

  Device& AddDevice(const char* node = "/dev/null") {
    auto device = std::make_unique<Device>();
    device->owner = this;
    device->node = node;
    device->global = wl_global_create(display, &wp_drm_lease_device_v1_interface, 1, device.get(), Bind);
    assert(device->global);
    devices.push_back(std::move(device));
    return *devices.back();
  }

  static void Bind(wl_client* client, void* data, uint32_t, uint32_t id) {
    auto* device = static_cast<Device*>(data);
    device->resource = wl_resource_create(client, &wp_drm_lease_device_v1_interface, 1, id);
    static const struct wp_drm_lease_device_v1_interface implementation = {CreateRequest, ReleaseDevice};
    wl_resource_set_implementation(device->resource, &implementation, device, [](wl_resource* resource) {
      static_cast<Device*>(wl_resource_get_user_data(resource))->resource = nullptr;
    });
    const int fd = open(device->node, O_RDWR | O_CLOEXEC);
    assert(fd >= 0);
    wp_drm_lease_device_v1_send_drm_fd(device->resource, fd);
    close(fd);
    Offer(*device);
  }

  static Connector& Offer(Device& device, bool complete_device = true) {
    auto connector = std::make_unique<Connector>();
    connector->device = &device;
    connector->resource =
        wl_resource_create(wl_resource_get_client(device.resource), &wp_drm_lease_connector_v1_interface, 1, 0);
    static const struct wp_drm_lease_connector_v1_interface implementation = {
        [](wl_client*, wl_resource* resource) { wl_resource_destroy(resource); }};
    wl_resource_set_implementation(connector->resource, &implementation, connector.get(), [](wl_resource* resource) {
      static_cast<Connector*>(wl_resource_get_user_data(resource))->resource = nullptr;
    });
    wp_drm_lease_device_v1_send_connector(device.resource, connector->resource);
    wp_drm_lease_connector_v1_send_name(connector->resource, "HDMI-A-1");
    wp_drm_lease_connector_v1_send_description(connector->resource, "Test connector");
    wp_drm_lease_connector_v1_send_connector_id(connector->resource, 44);
    wp_drm_lease_connector_v1_send_done(connector->resource);
    if (complete_device) wp_drm_lease_device_v1_send_done(device.resource);
    device.connectors.push_back(std::move(connector));
    return *device.connectors.back();
  }

  static void CompleteDevice(Device& device) { wp_drm_lease_device_v1_send_done(device.resource); }

  static void Withdraw(Connector& connector) {
    assert(connector.resource);
    wp_drm_lease_connector_v1_send_withdrawn(connector.resource);
    wp_drm_lease_device_v1_send_done(connector.device->resource);
  }

  static void ReleaseDevice(wl_client*, wl_resource* resource) {
    wp_drm_lease_device_v1_send_released(resource);
    wl_resource_destroy(resource);
  }

  static void CreateRequest(wl_client* client, wl_resource* device, uint32_t id) {
    auto* request = new Request{static_cast<Device*>(wl_resource_get_user_data(device)), nullptr};
    auto* resource = wl_resource_create(client, &wp_drm_lease_request_v1_interface, 1, id);
    static const struct wp_drm_lease_request_v1_interface implementation = {RequestConnector, Submit};
    wl_resource_set_implementation(resource, &implementation, request, [](wl_resource* resource) {
      delete static_cast<Request*>(wl_resource_get_user_data(resource));
    });
  }

  static void RequestConnector(wl_client*, wl_resource* resource, wl_resource* connector_resource) {
    auto* request = static_cast<Request*>(wl_resource_get_user_data(resource));
    auto* connector = static_cast<Connector*>(wl_resource_get_user_data(connector_resource));
    assert(!request->connector && request->device == connector->device);
    request->connector = connector;
  }

  static void Submit(wl_client* client, wl_resource* resource, uint32_t id) {
    auto* request = static_cast<Request*>(wl_resource_get_user_data(resource));
    assert(request->connector);
    auto* self = request->device->owner;
    ++self->requests;
    self->lease = wl_resource_create(client, &wp_drm_lease_v1_interface, 1, id);
    static const struct wp_drm_lease_v1_interface implementation = {
        [](wl_client*, wl_resource* resource) { wl_resource_destroy(resource); }};
    wl_resource_set_implementation(self->lease, &implementation, self, [](wl_resource* resource) {
      static_cast<Server*>(wl_resource_get_user_data(resource))->lease = nullptr;
    });
    if (!self->delay) {
      if (self->grant) {
        if (self->withdraw_on_grant) Withdraw(*request->connector);
        const int fd = open(self->wrong_device ? "/dev/zero" : request->device->node, O_RDWR | O_CLOEXEC);
        assert(fd >= 0);
        wp_drm_lease_v1_send_lease_fd(self->lease, fd);
        close(fd);
      } else {
        wp_drm_lease_v1_send_finished(self->lease);
      }
    }
    wl_resource_destroy(resource);
  }
};

// The protocol fixture grants /dev/null, not a kernel DRM event queue. Its
// read seam explicitly reports no events; atomic event parsing/poll failures
// are tested with real descriptors by drm_atomic_presenter_test.
ssize_t IdleEvents(int, void*, size_t) {
  errno = EAGAIN;
  return -1;
}

bool Closed(int fd) { return fd >= 0 && fcntl(fd, F_GETFD) == -1 && errno == EBADF; }

size_t OpenDescriptors() {
  DIR* directory = opendir("/proc/self/fd");
  assert(directory);
  size_t count = 0;
  while (readdir(directory)) ++count;
  closedir(directory);
  return count;
}

}  // namespace

int main() {
  const size_t baseline_descriptors = OpenDescriptors();
  {
    Server server;
    mpv::WaylandDrmLease owner;
    server.Connect(owner);
    assert(owner.Offers().empty());
    assert(owner.Diagnostics().find("protocol-unavailable") != std::string::npos);
  }
  {
    Server server;
    auto& first = server.AddDevice();
    server.AddDevice("/dev/zero");
    mpv::WaylandDrmLease owner(
        [&server](int fd, uint32_t id, bool leased) { return server.Probe(fd, id, leased); }, IdleEvents);
    server.Connect(owner);
    const auto offers = owner.Offers();
    const auto initial_offer_revision = owner.offer_revision();
    assert(offers.size() == 2);
    assert(initial_offer_revision > 0);
    assert(offers[0].name == offers[1].name && offers[0].target.connector == offers[1].target.connector);
    assert(offers[0].target.device != offers[1].target.device);
    Server::CompleteDevice(first);
    server.Drain(owner);
    assert(owner.offer_revision() == initial_offer_revision);
    auto mismatched = offers[0].target;
    mismatched.device = offers[1].target.device;
    assert(!owner.Request(mismatched) && server.requests == 0);
    server.driver_supported = false;
    assert(!owner.Request(offers[0].target));
    server.driver_supported = true;
    Server::Withdraw(*first.connectors.back());
    server.Drain(owner);
    const auto withdrawn_offer_revision = owner.offer_revision();
    assert(withdrawn_offer_revision > initial_offer_revision);
    assert(!owner.Request(offers[0].target));
    Server::Offer(first, false);
    server.Drain(owner);
    const auto staged_offer_revision = owner.offer_revision();
    assert(staged_offer_revision > withdrawn_offer_revision);
    assert(owner.Offers().size() == 1);
    Server::CompleteDevice(first);
    server.Drain(owner);
    assert(owner.offer_revision() > staged_offer_revision);
    assert(owner.offer_revision() > withdrawn_offer_revision);
    assert(!owner.Request(offers[0].target));
    const auto refreshed = owner.Offers();
    assert(refreshed.size() == 2 && refreshed[0].target.offer != offers[0].target.offer);
    server.withdraw_on_grant = true;
    assert(owner.Request(refreshed[0].target));
    assert(!owner.Request(refreshed[1].target));
    server.Drain(owner);
    assert(server.requests == 1 && owner.leased_fd() >= 0);
    assert(owner.presenter() && owner.presenter()->fd() == owner.leased_fd());
    assert(owner.presenter()->presented_frames() == 0 && !owner.presenter()->pending());
    assert((fcntl(owner.leased_fd(), F_GETFD) & FD_CLOEXEC) != 0);
    // An offered connector disappearing as it is leased must not revoke the lease.
    assert(owner.Offers().size() == 1);
    assert(owner.Diagnostics().find("native-dv=unavailable;lease-state=leased") == 0);
    const int held = owner.leased_fd();
    const auto active_offer_revision = owner.offer_revision();
    wp_drm_lease_v1_send_finished(server.lease);
    server.Drain(owner);
    assert(owner.offer_revision() == active_offer_revision);
    assert(owner.leased_fd() == -1 && Closed(held));
    assert(owner.presenter() == nullptr);
    assert(owner.Diagnostics().find("lease-state=revoked") != std::string::npos);
  }
  for (int scenario = 0; scenario < 4; ++scenario) {
    Server server;
    server.AddDevice();
    server.grant = scenario != 0;
    server.wrong_device = scenario == 1;
    server.lease_membership_valid = scenario != 2;
    server.delay = scenario == 3;
    mpv::WaylandDrmLease owner(
        [&server](int fd, uint32_t id, bool leased) { return server.Probe(fd, id, leased); }, IdleEvents);
    server.Connect(owner);
    assert(owner.Request(owner.Offers().front().target));
    server.Drain(owner);
    assert(owner.leased_fd() == -1);
    if (scenario == 1 || scenario == 2) assert(Closed(server.inspected_lease_fd));
    owner.Release();
    server.Drain(owner);
    assert(server.lease == nullptr);
  }
  {
    Server server;
    auto& device = server.AddDevice();
    mpv::WaylandDrmLease owner(
        [&server](int fd, uint32_t id, bool leased) { return server.Probe(fd, id, leased); }, IdleEvents);
    server.Connect(owner);
    assert(owner.Request(owner.Offers().front().target));
    server.Drain(owner);
    const int held = owner.leased_fd();
    assert(held >= 0);
    wl_global_destroy(device.global);
    device.global = nullptr;
    server.Drain(owner);
    assert(owner.Offers().empty() && Closed(held));
    assert(owner.Diagnostics().find("device-removed") != std::string::npos);
    owner.Stop();
    owner.Stop();
    assert(owner.event_fd() == -1 && !owner.Pump());
  }
  {
    Server server;
    server.AddDevice();
    mpv::WaylandDrmLease owner(
        [&server](int fd, uint32_t id, bool leased) { return server.Probe(fd, id, leased); }, IdleEvents);
    server.Connect(owner);
    wl_client_destroy(server.client);
    assert(!owner.Pump());
    assert(owner.Diagnostics().find("compositor-disconnected") != std::string::npos);
  }
  // Disconnect with unconsumed server-side fd/new-id messages. A private
  // connection must retire those too, not leave ancillary descriptors behind.
  for (int attempt = 0; attempt < 16; ++attempt) {
    Server server;
    server.AddDevice();
    mpv::WaylandDrmLease owner;
    int pair[2];
    assert(socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, pair) == 0);
    server.client = wl_client_create(server.display, pair[0]);
    assert(owner.StartWithConnectedSocket(pair[1]));
    owner.Pump();
    wl_event_loop_dispatch(wl_display_get_event_loop(server.display), 0);
    wl_display_flush_clients(server.display);
    owner.Pump();
    wl_event_loop_dispatch(wl_display_get_event_loop(server.display), 0);
    wl_display_flush_clients(server.display);
    owner.Stop();
  }
  assert(OpenDescriptors() == baseline_descriptors);
  std::puts(
      "Wayland lease protocol integration: discovery, GPU identity, stale offers, grant, refusal, cancellation, "
      "withdrawal, revoke, unplug and disconnect passed");
}
