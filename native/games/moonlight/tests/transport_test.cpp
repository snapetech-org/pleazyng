// SPDX-License-Identifier: GPL-3.0-or-later
#include "transport.h"

#include <cassert>

namespace {
class Sink final : public plezy::steam::Sink {
 public:
  bool video(int, int, int, const uint8_t*, size_t) override {
    assert(false && "Invalid sessions must not initialize the decoder");
    return false;
  }
  bool frame(const uint8_t*, size_t, uint32_t, bool) override { return false; }
  bool audio(int, int) override { return false; }
  void samples(const int16_t*, size_t) override {}
};
}

int main() {
  auto sink = std::make_shared<Sink>();
  plezy::moonlight::Launch launch;
  launch.address = "127.0.0.1";
  launch.version = "7.1.431.-1";
  launch.rtsp = "rtsp://127.0.0.1:48010";

  auto stopped = std::make_shared<plezy::moonlight::Transport>();
  plezy::steam::Runtime runtime(stopped);
  runtime.cancel();
  assert(runtime.runMoonlight(launch, sink) == -2);
  assert(!runtime.isConnected());
  assert(runtime.microphoneState() == 0);
  assert(!runtime.text("stopped"));

  // A rejected version must release the global connection
  // lease and leave the platform decoder untouched.
  launch.version = "invalid";
  for (int i = 0; i < 2; ++i) {
    plezy::moonlight::Transport failed;
    assert(failed.run(launch, sink) != 0);
    assert(failed.metrics().epoch == 0);
    assert(!failed.connected());
  }
}
