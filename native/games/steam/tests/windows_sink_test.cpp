// SPDX-License-Identifier: GPL-3.0-or-later
#include <algorithm>
#include <cassert>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdio>

#include "SteamWindowsSink.h"
#include "red_h264.h"
#include "steam_microphone_capture.h"

int main() {
  assert(!plezy::steam::startMicrophoneCapture(nullptr));
  using namespace plezy::steam;
  // Windows N without the Media Feature Pack is an unsupported deployment,
  // not a passing receiver test. CI must actually have a decoder installed.
  assert(WindowsSink::supported());
  for (int iteration = 0; iteration < 3; ++iteration) {
    std::mutex mutex;
    std::condition_variable ready;
    bool failed = false, presented = false, red = false;
    uint32_t unsuccessfulCompletions = 0;
    WindowsSink sink(
        [&](DecodedPixels&& image) {
          const bool geometry = image.id >= 7 && image.id <= 100 && image.width == 64 && image.height == 64 &&
                                image.rgba.size() == 64 * 64 * 4;
          bool valid = false;
          uint8_t center[4]{};
          if (geometry) {
            constexpr int patchStart = 24;
            constexpr int patchSize = 16;
            uint32_t channels[3]{};
            for (int y = patchStart; y < patchStart + patchSize; ++y) {
              for (int x = patchStart; x < patchStart + patchSize; ++x) {
                const size_t offset = (static_cast<size_t>(y) * 64 + x) * 4;
                channels[0] += image.rgba[offset];
                channels[1] += image.rgba[offset + 1];
                channels[2] += image.rgba[offset + 2];
              }
            }
            const size_t centerOffset = (32 * 64 + 32) * 4;
            std::copy_n(image.rgba.data() + centerOffset, 4, center);
            constexpr uint32_t pixelCount = patchSize * patchSize;
            valid = channels[0] / pixelCount > 200 && channels[1] / pixelCount < 50 && channels[2] / pixelCount < 50 &&
                    center[3] == 255;
          }
          if (!valid) {
            std::fprintf(
                stderr, "Windows sink returned unexpected frame: id=%u size=%ux%u bytes=%zu center=(%u,%u,%u,%u)\n",
                image.id, image.width, image.height, image.rgba.size(), center[0], center[1], center[2], center[3]);
          }
          {
            std::lock_guard<std::mutex> lock(mutex);
            presented = true;
            red = valid;
          }
          ready.notify_all();
          return true;
        },
        [&](uint32_t id, bool shown) {
          if (id >= 7 && id <= 100 && !shown) {
            {
              std::lock_guard<std::mutex> lock(mutex);
              ++unsuccessfulCompletions;
            }
            ready.notify_all();
          }
        },
        [&](bool) {
          {
            std::lock_guard<std::mutex> lock(mutex);
            failed = true;
          }
          ready.notify_all();
        });
    assert(!sink.video(99, 64, 64, nullptr, 0));
    assert(!sink.video(4, 100000, 64, nullptr, 0));
    assert(!sink.frame(redH264, 8 * 1024 * 1024 + 1, 1, true));
    // WindowsSink supports 7.1 audio; reject a channel count outside the
    // negotiated layouts without starting its audio worker.
    assert(!sink.audio(3, 48000));
    assert(sink.video(4, 64, 64, nullptr, 0));
    // Exercise several consecutive access units. The production input is a
    // stream, so the test should cover output after decoder startup as well as
    // the first submitted frame.
    assert(sink.frame(redH264, sizeof(redH264), 7, true));
    assert(sink.frame(redH264, sizeof(redH264), 8, true));
    assert(sink.frame(redH264, sizeof(redH264), 9, true));
    {
      std::unique_lock<std::mutex> lock(mutex);
      ready.wait_for(lock, std::chrono::seconds(3), [&] { return presented || failed; });
      if (!presented && !failed) {
        // Keep sending access units while the hardware decoder is stalled.
        // A few frames are not enough when its input credits arrive late: the
        // fallback timeout starts only after the first frame is submitted.
        const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(4);
        uint32_t id = 10;
        while (!presented && !failed && std::chrono::steady_clock::now() < deadline) {
          lock.unlock();
          if (sink.frame(redH264, sizeof(redH264), id, true)) ++id;
          lock.lock();
          ready.wait_for(lock, std::chrono::milliseconds(100), [&] { return presented || failed; });
        }
      }
      if (failed || !presented || !red) {
        std::fprintf(
            stderr, "Windows sink did not present a red frame: failed=%d presented=%d red=%d dropped=%u hardware=%d\n",
            failed, presented, red, unsuccessfulCompletions, sink.hardwareVideo());
      }
      assert(!failed && presented && red);
    }
    sink.close();
    sink.close();
    assert(!sink.frame(redH264, sizeof(redH264), 8, true));
  }
}
