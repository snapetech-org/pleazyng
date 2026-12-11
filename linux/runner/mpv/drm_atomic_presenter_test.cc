#include "drm_atomic_presenter.h"

#include <drm.h>
#include <fcntl.h>
#include <unistd.h>

#include <cassert>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <map>
#include <memory>
#include <string>
#include <tuple>
#include <utility>
#include <vector>

namespace {

drm_mode_modeinfo Mode() {
  drm_mode_modeinfo mode{};
  mode.clock = 148500;
  mode.hdisplay = 1920;
  mode.hsync_start = 2008;
  mode.hsync_end = 2052;
  mode.htotal = 2200;
  mode.vdisplay = 1080;
  mode.vsync_start = 1084;
  mode.vsync_end = 1089;
  mode.vtotal = 1125;
  std::strcpy(mode.name, "1920x1080");
  return mode;
}

struct Property {
  uint32_t id;
  const char* name;
  uint32_t flags;
  uint64_t value = 0;
};
struct Commit {
  uint32_t flags;
  uint64_t cookie;
  std::map<std::pair<uint32_t, uint32_t>, uint64_t> values;
};
struct Kernel {
  const uint32_t atomic = DRM_MODE_PROP_ATOMIC;
  std::map<uint32_t, std::vector<Property>> properties{
      {44,
       {{100, "CRTC_ID", atomic | DRM_MODE_PROP_OBJECT},
        {101, "HDR_OUTPUT_METADATA", atomic | DRM_MODE_PROP_BLOB},
        {102, "DVBRIDGE_DV_STANDARD_LAB", atomic | DRM_MODE_PROP_RANGE},
        {103, "max bpc", atomic | DRM_MODE_PROP_RANGE, 12},
        {104, "Broadcast RGB", atomic | DRM_MODE_PROP_ENUM, 9},
        {105, "Colorspace", atomic | DRM_MODE_PROP_ENUM, 5}}},
      {55, {{200, "MODE_ID", atomic | DRM_MODE_PROP_BLOB}, {201, "ACTIVE", atomic | DRM_MODE_PROP_RANGE}}},
      {66,
       {{300, "FB_ID", atomic | DRM_MODE_PROP_OBJECT},
        {301, "CRTC_ID", atomic | DRM_MODE_PROP_OBJECT},
        {302, "SRC_X", atomic | DRM_MODE_PROP_RANGE},
        {303, "SRC_Y", atomic | DRM_MODE_PROP_RANGE},
        {304, "SRC_W", atomic | DRM_MODE_PROP_RANGE},
        {305, "SRC_H", atomic | DRM_MODE_PROP_RANGE},
        {306, "CRTC_X", atomic | DRM_MODE_PROP_SIGNED_RANGE},
        {307, "CRTC_Y", atomic | DRM_MODE_PROP_SIGNED_RANGE},
        {308, "CRTC_W", atomic | DRM_MODE_PROP_RANGE},
        {309, "CRTC_H", atomic | DRM_MODE_PROP_RANGE},
        {310, "type", DRM_MODE_PROP_IMMUTABLE | DRM_MODE_PROP_ENUM, 1}}}};
  bool missing_object = false;
  bool disconnected = false;
  bool wrong_timing = false;
  bool reject_test = false;
  bool reject_commit = false;
  bool reject_disable = false;
  bool reject_blob = false;
  bool properties_race = false;
  bool retry_interrupt = false;
  bool lease_race = false;
  bool unbounded_lease = false;
  bool standard = false;
  bool wrong_signal_range = false;
  bool missing_full_range = false;
  bool ignore_signal = false;
  bool ignore_clear = false;
  unsigned lease_reads = 0;
  unsigned blob_created = 0;
  unsigned blob_destroyed = 0;
  unsigned disable_count = 0;
  unsigned ioctl_count = 0;
  std::vector<Commit> commits;

  int Ioctl(unsigned long operation, void* data) {
    ++ioctl_count;
    if (retry_interrupt) {
      retry_interrupt = false;
      errno = EINTR;
      return -1;
    }
    if (operation == DRM_IOCTL_SET_CLIENT_CAP) {
      const auto& cap = *static_cast<drm_set_client_cap*>(data);
      assert(cap.capability == DRM_CLIENT_CAP_ATOMIC && cap.value == 1);
    } else if (operation == DRM_IOCTL_MODE_GET_LEASE) {
      auto& lease = *static_cast<drm_mode_get_lease*>(data);
      ++lease_reads;
      if (unbounded_lease) {
        lease.count_objects = 1000000;
      } else if (lease.objects_ptr) {
        if (lease_race && lease_reads == 2) {
          lease.count_objects = 4;
        } else {
          auto* ids = reinterpret_cast<uint32_t*>(lease.objects_ptr);
          ids[0] = 44;
          ids[1] = 55;
          ids[2] = missing_object ? 67 : 66;
          lease.count_objects = 3;
        }
      } else {
        lease.count_objects = 3;
      }
    } else if (operation == DRM_IOCTL_MODE_GETCONNECTOR) {
      auto& output = *static_cast<drm_mode_get_connector*>(data);
      assert(output.connector_id == 44 && output.count_modes > 0 && output.modes_ptr);
      // A query of just modes must not accidentally carry returned counts for
      // property/encoder arrays whose userspace pointers were never allocated.
      assert(output.count_props == 0 && output.count_encoders == 0);
      output.connection = disconnected ? 2 : 1;
      output.connector_type = DRM_MODE_CONNECTOR_HDMIA;
      output.count_modes = 1;
      output.count_props = 3;
      output.count_encoders = 1;
      auto mode = Mode();
      if (wrong_timing) ++mode.clock;
      *reinterpret_cast<drm_mode_modeinfo*>(output.modes_ptr) = mode;
    } else if (operation == DRM_IOCTL_MODE_GETCRTC) {
      if (static_cast<drm_mode_crtc*>(data)->crtc_id != 55) {
        errno = ENOENT;
        return -1;
      }
    } else if (operation == DRM_IOCTL_MODE_GETPLANE) {
      if (static_cast<drm_mode_get_plane*>(data)->plane_id != 66) {
        errno = ENOENT;
        return -1;
      }
    } else if (operation == DRM_IOCTL_MODE_OBJ_GETPROPERTIES) {
      auto& request = *static_cast<drm_mode_obj_get_properties*>(data);
      const auto& entries = properties.at(request.obj_id);
      assert(
          (request.obj_id == 44 && request.obj_type == DRM_MODE_OBJECT_CONNECTOR) ||
          (request.obj_id == 55 && request.obj_type == DRM_MODE_OBJECT_CRTC) ||
          (request.obj_id == 66 && request.obj_type == DRM_MODE_OBJECT_PLANE));
      if (request.props_ptr && properties_race) {
        request.count_props = static_cast<uint32_t>(entries.size() + 1);
      } else {
        if (request.props_ptr) {
          assert(request.count_props >= entries.size());
          auto* ids = reinterpret_cast<uint32_t*>(request.props_ptr);
          auto* values = reinterpret_cast<uint64_t*>(request.prop_values_ptr);
          for (size_t index = 0; index < entries.size(); ++index) {
            ids[index] = entries[index].id;
            values[index] = entries[index].value;
          }
        }
        request.count_props = static_cast<uint32_t>(entries.size());
      }
    } else if (operation == DRM_IOCTL_MODE_GETPROPERTY) {
      auto& request = *static_cast<drm_mode_get_property*>(data);
      bool found = false;
      for (const auto& object : properties) {
        for (const auto& property : object.second) {
          if (property.id != request.prop_id) continue;
          std::strcpy(request.name, property.name);
          request.flags = property.flags;
          if (property.id == 102 || property.id == 103) {
            request.count_values = 2;
            if (request.values_ptr) {
              auto* range = reinterpret_cast<uint64_t*>(request.values_ptr);
              range[0] = property.id == 102 ? 0 : 6;
              range[1] = property.id == 102 ? (wrong_signal_range ? 2 : 1) : 12;
            }
          }
          if (property.id == 104 || property.id == 105) {
            request.count_enum_blobs = 1;
            if (request.enum_blob_ptr) {
              auto& choice = *reinterpret_cast<drm_mode_property_enum*>(request.enum_blob_ptr);
              choice.value = property.id == 104 ? 7 : 0;
              std::strcpy(choice.name, property.id == 105 ? "Default" : missing_full_range ? "Limited" : "Full");
            }
          }
          found = true;
        }
      }
      assert(found);
    } else if (operation == DRM_IOCTL_MODE_CREATEPROPBLOB) {
      if (reject_blob) {
        errno = ENOMEM;
        return -1;
      }
      auto& request = *static_cast<drm_mode_create_blob*>(data);
      assert(request.length == sizeof(drm_mode_modeinfo));
      assert(reinterpret_cast<const drm_mode_modeinfo*>(request.data)->clock == Mode().clock);
      request.blob_id = ++blob_created + 900;
    } else if (operation == DRM_IOCTL_MODE_DESTROYPROPBLOB) {
      const auto& request = *static_cast<drm_mode_destroy_blob*>(data);
      assert(request.blob_id > 900 && request.blob_id <= 900 + blob_created);
      ++blob_destroyed;
    } else if (operation == DRM_IOCTL_MODE_ATOMIC) {
      const auto& request = *static_cast<drm_mode_atomic*>(data);
      assert(request.reserved == 0 && request.count_objs == 3);
      const auto* objects = reinterpret_cast<const uint32_t*>(request.objs_ptr);
      const auto* counts = reinterpret_cast<const uint32_t*>(request.count_props_ptr);
      const auto* ids = reinterpret_cast<const uint32_t*>(request.props_ptr);
      const auto* values = reinterpret_cast<const uint64_t*>(request.prop_values_ptr);
      Commit commit{request.flags, request.user_data, {}};
      size_t offset = 0;
      for (uint32_t object = 0; object < request.count_objs; ++object) {
        assert(objects[object] == 44 + object * 11);
        for (uint32_t index = 0; index < counts[object]; ++index, ++offset) {
          assert(commit.values.emplace(std::make_pair(objects[object], ids[offset]), values[offset]).second);
        }
      }
      const bool disable = commit.values.at({55, 201}) == 0;
      assert(commit.values.at({44, 101}) == 0);
      assert(commit.values.at({44, 102}) == (standard && !disable ? 1u : 0u));
      if (standard) {
        assert(commit.values.at({44, 103}) == (disable ? 12u : 8u));
        assert(commit.values.at({44, 104}) == (disable ? 9u : 7u));
        assert(commit.values.at({44, 105}) == (disable ? 5u : 0u));
      }
      if (disable) {
        ++disable_count;
        assert(request.flags == DRM_MODE_ATOMIC_ALLOW_MODESET && request.user_data == 0);
        assert(
            commit.values.at({44, 100}) == 0 && commit.values.at({66, 300}) == 0 && commit.values.at({66, 301}) == 0 &&
            commit.values.at({55, 200}) == 0);
      } else {
        assert(commit.values.at({44, 100}) == 55 && commit.values.at({66, 301}) == 55);
        assert(commit.values.at({55, 200}) == 900 + blob_created);
        assert(commit.values.at({66, 304}) == (1920u << 16) && commit.values.at({66, 305}) == (1080u << 16));
      }
      if ((disable && reject_disable) || ((request.flags & DRM_MODE_ATOMIC_TEST_ONLY) && reject_test) ||
          ((request.flags & DRM_MODE_ATOMIC_NONBLOCK) && reject_commit)) {
        commits.push_back(std::move(commit));
        errno = disable ? EACCES : EBUSY;
        return -1;
      }
      if (standard && !(request.flags & DRM_MODE_ATOMIC_TEST_ONLY)) {
        for (auto& property : properties.at(44)) {
          const auto value = commit.values.find({44, property.id});
          if (value != commit.values.end() && !((ignore_signal || (ignore_clear && disable)) && property.id == 102))
            property.value = value->second;
        }
      }
      commits.push_back(std::move(commit));
    } else {
      assert(false && "unexpected ioctl, including forbidden DRM-master or legacy modeset calls");
    }
    return 0;
  }
};

Kernel* kernel = nullptr;
int Ioctl(int, unsigned long operation, void* data) { return kernel->Ioctl(operation, data); }
bool Closed(int fd) { return fcntl(fd, F_GETFD) < 0 && errno == EBADF; }

struct Fixture {
  Kernel state;
  int fd = open("/dev/null", O_RDWR | O_CLOEXEC);
  std::unique_ptr<mpv::DrmAtomicPresenter> presenter;
  std::vector<std::tuple<uint32_t, bool, bool>> retired;
  Fixture() {
    assert(fd >= 0);
    kernel = &state;
    presenter = std::make_unique<mpv::DrmAtomicPresenter>(fd, Ioctl);
  }
  ~Fixture() {
    presenter.reset();
    assert(Closed(fd));
    assert(state.blob_created == state.blob_destroyed);
    kernel = nullptr;
  }
  bool Configure() { return presenter->Configure(44, 55, 66, Mode()); }
  bool ConfigureDv() {
    state.standard = true;
    return presenter->Configure(44, 55, 66, Mode(), mpv::DrmOutputEncoding::kStandardDolbyVision);
  }
  mpv::DrmScanoutFrame Frame(uint32_t id) {
    return {id, 1920, 1080, [this, id](bool reusable) { retired.emplace_back(id, reusable, Closed(fd)); }};
  }
  bool Flip(uint64_t cookie = 0, uint32_t crtc = 55) {
    drm_event_vblank event{};
    event.base = {DRM_EVENT_FLIP_COMPLETE, sizeof(event)};
    event.crtc_id = crtc;
    event.user_data = cookie ? cookie : state.commits.back().cookie;
    return presenter->ConsumeEvents(&event, sizeof(event));
  }
};

unsigned scenarios = 0;
template <typename Test>
void Run(Test test) {
  test();
  ++scenarios;
}

}  // namespace

int main() {
  Run([] {
    Fixture f;
    f.state.standard = true;
    assert(!f.presenter->ConfigureStandardDvOutput(44, 1920, 1080, 24));
    assert(!f.presenter->ConfigureStandardDvOutput(44, 1280, 720, 60));
    assert(f.presenter->ConfigureStandardDvOutput(44, 1920, 1080, 30));
    assert(f.presenter->Submit(f.Frame(1000)) && f.Flip() && f.presenter->standard_dv_signaled());
  });
  Run([] {
    Fixture f;
    assert(f.ConfigureDv() && !f.presenter->standard_dv_signaled());
    assert(f.presenter->Submit(f.Frame(1000)) && !f.presenter->standard_dv_signaled());
    assert(f.Flip(0, 56) && !f.presenter->standard_dv_signaled());
    assert(f.Flip() && f.presenter->standard_dv_signaled());
    assert(f.presenter->Stop() && !f.presenter->standard_dv_signaled());
  });
  Run([] {
    Fixture f;
    f.state.ignore_clear = true;
    assert(f.ConfigureDv() && f.presenter->Submit(f.Frame(1000)) && f.Flip());
    assert(!f.presenter->Stop() && f.presenter->error() == "standard-dv-connector-state-not-cleared");
    assert(f.retired.size() == 1 && f.retired[0] == std::make_tuple(1000u, false, true));
  });
  Run([] {
    Fixture f;
    f.state.ignore_signal = true;
    assert(f.ConfigureDv() && f.presenter->Submit(f.Frame(1000)));
    assert(!f.Flip() && f.presenter->error() == "standard-dv-connector-state-not-applied");
    assert(!f.presenter->standard_dv_signaled() && f.presenter->presented_frames() == 0 && f.retired.empty());
    assert(f.presenter->Stop() && f.retired.size() == 1);
  });
  Run([] {
    Fixture f;
    f.state.wrong_signal_range = true;
    assert(!f.ConfigureDv() && f.state.commits.empty());
  });
  Run([] {
    Fixture f;
    f.state.missing_full_range = true;
    assert(!f.ConfigureDv() && f.state.commits.empty());
  });
  Run([] {
    Fixture f;
    assert(f.Configure() && f.state.commits.empty());
    assert(f.presenter->Submit(f.Frame(1000)));
    assert(f.state.commits.size() == 2 && f.retired.empty() && f.presenter->presented_frames() == 0);
    assert(f.state.commits[0].flags == (DRM_MODE_ATOMIC_TEST_ONLY | DRM_MODE_ATOMIC_ALLOW_MODESET));
    assert(f.state.commits[0].cookie == 0);
    assert(
        f.state.commits[1].flags ==
        (DRM_MODE_ATOMIC_NONBLOCK | DRM_MODE_PAGE_FLIP_EVENT | DRM_MODE_ATOMIC_ALLOW_MODESET));
    assert(f.Flip() && f.presenter->presented_frames() == 1 && !f.presenter->pending());
    assert(f.retired.empty());
    assert(f.presenter->Submit(f.Frame(1001)) && f.retired.empty());
    assert(f.state.commits[2].flags == DRM_MODE_ATOMIC_TEST_ONLY);
    assert(f.state.commits[3].flags == (DRM_MODE_ATOMIC_NONBLOCK | DRM_MODE_PAGE_FLIP_EVENT));
    assert(f.Flip() && f.presenter->presented_frames() == 2);
    assert(f.retired.size() == 1 && f.retired[0] == std::make_tuple(1000u, true, false));
    assert(f.presenter->Stop() && f.retired[1] == std::make_tuple(1001u, true, true));
  });
  Run([] {
    Fixture f;
    assert(f.Configure() && f.presenter->Submit(f.Frame(1000)));
    assert(!f.presenter->Submit(f.Frame(1001)) && f.state.commits.size() == 2 && f.retired.empty());
    assert(f.presenter->Stop() && f.state.disable_count == 1 && f.retired.size() == 1);
  });
  Run([] {
    Fixture f;
    assert(f.Configure() && f.presenter->Submit(f.Frame(1000)));
    const auto cookie = f.state.commits.back().cookie;
    assert(f.Flip(cookie + 1) && f.presenter->pending());
    assert(f.Flip(cookie, 56) && f.presenter->pending());
    assert(f.Flip(cookie) && !f.presenter->pending());
    assert(f.Flip(cookie) && f.presenter->presented_frames() == 1);
  });
  Run([] {
    Fixture f;
    f.state.reject_test = true;
    assert(f.Configure() && !f.presenter->Submit(f.Frame(1000)));
    assert(f.state.commits.size() == 1 && f.retired.empty() && !f.presenter->pending());
    assert(f.presenter->Stop() && f.state.disable_count == 0);
  });
  Run([] {
    Fixture f;
    f.state.reject_commit = true;
    assert(f.Configure() && !f.presenter->Submit(f.Frame(1000)));
    assert(f.state.commits.size() == 2 && f.retired.empty() && !f.presenter->pending());
    f.state.reject_commit = false;
    assert(f.presenter->Submit(f.Frame(1000)) && f.Flip());
  });
  Run([] {
    Fixture f;
    assert(f.Configure() && f.presenter->Submit(f.Frame(1000)) && f.Flip());
    assert(f.presenter->Submit(f.Frame(1001)));
    f.state.reject_disable = true;
    assert(!f.presenter->Stop() && Closed(f.fd));
    assert(f.retired.size() == 2);
    assert(f.retired[0] == std::make_tuple(1000u, false, true));
    assert(f.retired[1] == std::make_tuple(1001u, false, true));
  });
  Run([] {
    Fixture f;
    f.state.missing_object = true;
    assert(!f.Configure() && f.state.blob_created == 0 && f.state.commits.empty());
  });
  Run([] {
    Fixture f;
    f.state.disconnected = true;
    assert(!f.Configure() && f.state.blob_created == 0);
  });
  Run([] {
    Fixture f;
    f.state.wrong_timing = true;
    assert(!f.Configure() && f.state.blob_created == 0);
  });
  Run([] {
    Fixture f;
    f.state.properties[55][1].flags |= DRM_MODE_PROP_IMMUTABLE;
    assert(!f.Configure() && f.state.blob_created == 0);
  });
  Run([] {
    Fixture f;
    f.state.properties[66][0].flags = DRM_MODE_PROP_ATOMIC | DRM_MODE_PROP_BLOB;
    assert(!f.Configure() && f.state.blob_created == 0);
  });
  Run([] {
    Fixture f;
    f.state.properties[66].back().value = 2;
    assert(!f.Configure() && f.state.blob_created == 0);
  });
  Run([] {
    Fixture f;
    f.state.properties_race = true;
    assert(!f.Configure() && f.state.blob_created == 0 && f.state.ioctl_count < 40);
  });
  Run([] {
    Fixture f;
    f.state.lease_race = true;
    f.state.retry_interrupt = true;
    assert(f.Configure() && f.state.lease_reads == 4);
  });
  Run([] {
    Fixture f;
    f.state.unbounded_lease = true;
    assert(!f.Configure() && f.state.lease_reads == 1);
  });
  Run([] {
    Fixture f;
    f.state.reject_blob = true;
    assert(!f.Configure() && f.state.commits.empty());
  });
  Run([] {
    Fixture f;
    assert(f.Configure() && f.Configure());
    assert(f.state.blob_created == 2 && f.state.blob_destroyed == 1);
    assert(f.presenter->Submit(f.Frame(1000)) && !f.Configure());
    assert(f.state.blob_destroyed == 1);
  });
  Run([] {
    Fixture f;
    assert(!f.presenter->Submit(f.Frame(1000)));
    assert(f.Configure());
    auto invalid = f.Frame(1000);
    ++invalid.width;
    assert(!f.presenter->Submit(invalid));
    assert(f.presenter->Submit(f.Frame(1000)) && f.Flip());
    assert(!f.presenter->Submit(f.Frame(1000)));
    assert(f.retired.empty());
  });
  Run([] {
    Fixture f;
    assert(f.Configure() && f.presenter->Submit(f.Frame(1000)));
    drm_event invalid{DRM_EVENT_FLIP_COMPLETE, 0};
    assert(!f.presenter->ConsumeEvents(&invalid, sizeof(invalid)));
    invalid.length = sizeof(drm_event_vblank);
    assert(!f.presenter->ConsumeEvents(&invalid, sizeof(invalid)));
    invalid.length = sizeof(invalid);
    assert(!f.presenter->ConsumeEvents(&invalid, sizeof(invalid)));
    assert(f.retired.empty() && f.presenter->pending());
  });
  Run([] {
    Fixture f;
    assert(f.Configure() && f.presenter->Submit(f.Frame(1000)));
    drm_event unknown{0xabcde, sizeof(drm_event)};
    assert(f.presenter->ConsumeEvents(&unknown, sizeof(unknown)) && f.presenter->pending());
    assert(!f.presenter->ConsumeEvents(nullptr, 1));
    assert(!f.presenter->ConsumeEvents(&unknown, sizeof(unknown) - 1));
    assert(f.retired.empty());
  });
  Run([] {
    Fixture f;
    assert(f.Configure());
    assert(f.presenter->Stop());
    const int reuse = open("/dev/null", O_RDWR | O_CLOEXEC);
    assert(reuse == f.fd);
    assert(f.presenter->Stop() && !Closed(reuse));
    close(reuse);
  });
  Run([] {
    Fixture f;
    assert(f.Configure());
    assert(f.presenter->Submit(f.Frame(1000)));
    // /dev/null is readable EOF, never a fake successful presentation event.
    assert(!f.presenter->Pump() && f.presenter->presented_frames() == 0);
  });
  Run([] {
    int descriptors[2];
    assert(pipe2(descriptors, O_CLOEXEC | O_NONBLOCK) == 0);
    mpv::DrmAtomicPresenter idle(descriptors[0]);
    assert(idle.Pump());
    drm_event event{0xabcde, sizeof(drm_event)};
    assert(write(descriptors[1], &event, sizeof(event)) == sizeof(event));
    assert(idle.Pump());
    // Real poll/read must drain an unsolicited event even before Configure.
    assert(read(descriptors[0], &event, sizeof(event)) == -1 && errno == EAGAIN);
    assert(idle.Pump() && idle.presented_frames() == 0);
    close(descriptors[1]);
    assert(!idle.Pump() && idle.error() == "drm-event-descriptor-failed");
    assert(idle.Stop() && Closed(descriptors[0]));
  });
  Run([] {
    int descriptors[2];
    assert(pipe2(descriptors, O_CLOEXEC | O_NONBLOCK) == 0);
    mpv::DrmAtomicPresenter idle(descriptors[0]);
    close(descriptors[1]);
    assert(!idle.Pump() && idle.presented_frames() == 0);
    assert(idle.Stop() && Closed(descriptors[0]));
  });
  std::printf("Atomic DRM transaction: %u ownership, commit, event and teardown scenarios passed\n", scenarios);
}
