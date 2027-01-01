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
#include "ps5_dv_check.h"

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
    struct stat node {};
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
  {
    using namespace mpv::ps5_check;
    mpv::StandardDvFrameAdapter adapter;
    const int stride = kWidth + 64;
    std::vector<uint32_t> pixels(stride * kHeight, ~0u);
    for (int i = 0; i < 3; ++i) {
      auto frame = PackBars(adapter, pixels.data(), stride, pixels.size(), i == 0);
      assert(frame && frame->packets.count && !frame->fel_composed);
      assert(frame->packets.next_state.metadata_id == (i ? 1 : 0));
      // Unpack a row outside the metadata region independently of the packer.
      for (int x = 0; x < kWidth; ++x) {
        const auto value = pixels[(kHeight - 1) * stride + x];
        assert(((value >> 16) & 255) == 128 && !(value & 0xf0));
        const int luma = ((value >> 8) & 255) * 16 + (value & 15);
        assert(luma == 256 + 219 * (x / 480));
      }
      assert(pixels[kWidth] == ~0u);
      adapter.Presented(std::move(*frame));
    }
    assert(adapter.pictures() == 2 && !adapter.fel_pictures());
    adapter.SetTarget({}, -1, true);
    assert(!PackBars(adapter, pixels.data(), stride, pixels.size(), true));
    std::vector<uint16_t> input;
    adapter.SetTarget({}, 1);
    assert(!PackPqBars(adapter, pixels.data(), stride, 1, 3, input));
    auto dim = PackPqBars(adapter, pixels.data(), stride, pixels.size(), 3, input);
    assert(dim && dim->hdr10plus.Valid(1));
    auto bright = PackPqBars(adapter, pixels.data(), stride, pixels.size(), 24, input);
    assert(bright && bright->hdr10plus.Valid(1) && dim->hdr10plus.payload != bright->hdr10plus.payload);
    const auto dynamic = pixels;
    adapter.Presented(std::move(*bright));
    adapter.SetTarget({}, -1, true);
    std::fill(pixels.begin(), pixels.end(), ~0u);
    auto hdr = PackPqBars(adapter, pixels.data(), stride, pixels.size(), 25, input);
    assert(hdr && hdr->hdr10plus.Valid(-1) && pixels == dynamic);
  }
  const size_t baseline_descriptors = OpenDescriptors();
  {
    Server server;
    mpv::WaylandDrmLease owner;
    server.Connect(owner);
    assert(owner.Offers().empty());
    assert(owner.discovery_complete());
    assert(mpv::ps5_check::Wait(owner, 20, [&] { return owner.discovery_complete(); }));
    assert(!mpv::ps5_check::Wait(owner, 5, [] { return false; }));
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
    assert(owner.discovery_complete() && !mpv::ps5_check::Select(offers, nullptr));
    auto candidates = offers;
    candidates.front().driver.ps5_edid_blob = 1;
    assert(!mpv::ps5_check::Select(candidates, nullptr));
    assert(!mpv::ps5_check::Select(candidates, candidates.front().name.c_str()));
    candidates.front().name = "DP-1";
    candidates.back().name = "HDMI-A-1";
    assert(mpv::ps5_check::Select(candidates, "DP-1"));
    assert(!mpv::ps5_check::Select(candidates, "HDMI-A-1"));
    assert(!mpv::ps5_check::Select(candidates, "DP-1", true));
    auto& screen = candidates.front().driver;
    screen.hdr10_property = 102;
    assert(mpv::ps5_check::Select(candidates, "DP-1", true));
    screen.standard_dv_property = 0;
    assert(!mpv::ps5_check::Select(candidates, "DP-1"));
    assert(mpv::ps5_check::Select(candidates, "DP-1", true));
    screen.ps5_pro_bridge = true;
    assert(!mpv::ps5_check::Select(candidates, "DP-1", true));
    assert(server.requests == 0);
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
  for (int change : {0, 1, 2}) {
    Server server;
    server.AddDevice();
    uint32_t edid = 100;
    mpv::WaylandDrmLease owner(
        [&](int fd, uint32_t id, bool leased) {
          auto result = server.Probe(fd, id, leased);
          result.ps5_edid_blob = leased && change == 2 ? 101 : edid;
          return result;
        },
        IdleEvents);
    server.Connect(owner);
    const auto target = owner.Offers().at(0).target;
    assert(mpv::ps5_check::Select(owner.Offers(), nullptr) && server.requests == 0);
    if (change == 1) ++edid;
    assert(owner.Request(target) == (change != 1));
    server.Drain(owner);
    assert((owner.leased_fd() >= 0) == (change == 0));
    if (!change) assert(owner.Diagnostics().find("ps5-hdmi=pending") != std::string::npos);
    owner.Release();
    server.Drain(owner);
    assert(owner.Diagnostics().find("ps5-hdmi=") == std::string::npos);
  }
  for (int change : {0, 1, 2, 3}) {
    Server server;
    server.AddDevice();
    server.driver_supported = false;
    uint32_t edid = 100;
    mpv::WaylandDrmLease owner(
        [&](int fd, uint32_t id, bool leased) {
          auto report = server.Probe(fd, id, leased);
          report.hdr10_property = leased && change == 3 ? 83 : 82;
          report.hdmi_edid_blob = leased && change == 2 ? 101 : edid;
          return report;
        },
        IdleEvents);
    server.Connect(owner);
    const auto offer = owner.Offers().at(0);
    assert(offer.driver.static_only());
    if (change == 1) ++edid;
    assert(owner.Request(offer.target) == (change != 1));
    server.Drain(owner);
    assert((owner.leased_fd() >= 0) == (change == 0));
    assert(owner.Diagnostics().find("ps5-hdmi=") == std::string::npos);
    owner.Release();
    server.Drain(owner);
  }
  for (bool changed : {false, true}) {
    Server server;
    server.AddDevice();
    server.driver_supported = false;
    mpv::WaylandDrmLease owner(
        [&](int fd, uint32_t id, bool leased) {
          auto report = server.Probe(fd, id, leased);
          report.hdr10plus_property = changed && leased ? 83 : 82;
          return report;
        },
        IdleEvents);
    server.Connect(owner);
    const auto offers = owner.Offers();
    assert(offers.size() == 1 && !offers.front().driver.can_request_standard_dv_lease());
    assert(owner.Request(offers.front().target));
    server.Drain(owner);
    assert((owner.leased_fd() >= 0) == !changed);
    assert(owner.Diagnostics().find("native-dv=unavailable") == 0);
    assert(owner.Diagnostics().find("hdr10plus=inactive") != std::string::npos);
    owner.Release();
    server.Drain(owner);
    assert(server.lease == nullptr);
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
