// SPDX-License-Identifier: GPL-3.0-or-later
#include <gst/app/gstappsink.h>

#include <cassert>
#include <cstdio>
#include <set>
#include <thread>

#include "steam_gstreamer.h"
#include "red_hevc_hdr.h"
using namespace plezy::steam;
static void verifyHevcHdr10() {
  if (!GStreamerSink::supported(true)) return;
  std::mutex mutex;
  std::condition_variable ready;
  bool hdrFrame = false, failed = false;
  GStreamerSink receiver(
      [&](DecodedPixels&&) { assert(false && "HDR entered the SDR texture"); return false; },
      [](uint32_t, bool) {},
      [&](bool) {
        std::lock_guard lock(mutex);
        failed = true;
        ready.notify_all();
      },
      true,
      [&](P010Frame&& pixels) {
        assert(pixels.id == 1 && pixels.width == 64 && pixels.height == 64 && pixels.valid());
        const auto luma = pixels.planes[0] >> 6;
        const auto cb = pixels.planes[64 * 64] >> 6;
        const auto cr = pixels.planes[64 * 64 + 32 * 32] >> 6;
        assert(luma >= 64 && luma <= 940 && cb < 512 && cr > 512);
        std::lock_guard lock(mutex);
        hdrFrame = true;
        ready.notify_all();
        return true;
      });
  receiver.enableHevcHdr10(true);
  assert(receiver.video(5, 64, 64, nullptr, 0));
  assert(receiver.frame(redHevcHdr, sizeof(redHevcHdr), 1, true));
  {
    std::unique_lock lock(mutex);
    ready.wait_for(lock, std::chrono::seconds(4), [&] { return failed || hdrFrame; });
    assert(!failed && hdrFrame);
  }
  receiver.close();
  std::puts("HEVC HDR10: Main10 BT.2020/PQ pixels reached the P010 plane");
}

int main() {
  if (!GStreamerSink::supported()) return 1;
  std::mutex mutex;
  std::condition_variable ready;
  std::set<uint32_t> presented, completed;
  bool failed = false;
  GStreamerSink receiver(
      [&](DecodedPixels&& pixels) {
        assert(pixels.width == 320 && pixels.height == 240 && pixels.rgba.size() == 320 * 240 * 4);
        // Source is solid red: prove we decoded actual pixels, not just headers.
        assert(pixels.rgba[0] > 200 && pixels.rgba[1] < 50 && pixels.rgba[2] < 50 && pixels.rgba[3] == 255);
        std::lock_guard<std::mutex> lock(mutex);
        assert(presented.insert(pixels.id).second);
        ready.notify_all();
        return true;
      },
      [&](uint32_t id, bool) {
        std::lock_guard<std::mutex> lock(mutex);
        assert(completed.insert(id).second);
        ready.notify_all();
      },
      [&](bool) {
        std::lock_guard<std::mutex> lock(mutex);
        failed = true;
        ready.notify_all();
      },
      true);
  assert(!receiver.video(9, 320, 240, nullptr, 0));
  assert(!receiver.video(4, 100000, 240, nullptr, 0));
  assert(!receiver.audio(3, 48000));
  assert(!receiver.audio(8, 44100));
  assert(receiver.audio(8, 48000));
  assert(receiver.audio(6, 48000));
  std::array<int16_t, 960 * 6> pcm{};
  receiver.volume(true);
  auto* av1Encoder = gst_element_factory_find("av1enc");
  const bool testAv1 = av1Encoder && GStreamerSink::supportsCodec(8);
  if (av1Encoder) gst_object_unref(av1Encoder);
  const int rounds = testAv1 ? 3 : 2;
  for (int round = 0; round < rounds; ++round) {
    // Exercise both inline Annex-B and out-of-band avcC + length-prefixed frames
    // through the real decoder, including a format change on the same receiver.
    const bool av1 = round == 2;
    const std::string codec = av1
        ? "av1enc cpu-used=8 keyframe-max-dist=1 ! av1parse ! video/x-av1,stream-format=obu-stream,alignment=tu"
        : "openh264enc gop-size=1 ! h264parse ! video/x-h264,stream-format=" +
              std::string(round ? "avc" : "byte-stream") + ",alignment=au";
    const std::string description =
        "videotestsrc num-buffers=12 pattern=red ! video/x-raw,width=320,height=240,framerate=30/1 ! " +
        codec + " ! appsink name=encoded sync=false";
    GError* error = nullptr;
    auto* source = gst_parse_launch(description.c_str(), &error);
    assert(!error && source);
    auto* encoded = gst_bin_get_by_name(GST_BIN(source), "encoded");
    assert(gst_element_set_state(source, GST_STATE_PLAYING) != GST_STATE_CHANGE_FAILURE);
    for (uint32_t id = 1; id <= 12; ++id) {
      auto* sample = gst_app_sink_try_pull_sample(GST_APP_SINK(encoded), 3 * GST_SECOND);
      assert(sample);
      if (id == 1) {
        const auto* caps = gst_caps_get_structure(gst_sample_get_caps(sample), 0);
        const auto* data = gst_structure_get_value(caps, "codec_data");
        GstMapInfo configuration{};
        if (av1) {
          assert(receiver.video(8, 320, 240, nullptr, 0));
        } else if (round) {
          assert(data && GST_VALUE_HOLDS_BUFFER(data));
          auto* buffer = gst_value_get_buffer(data);
          assert(gst_buffer_map(buffer, &configuration, GST_MAP_READ));
          assert(receiver.video(4, 320, 240, configuration.data, configuration.size));
          gst_buffer_unmap(buffer, &configuration);
        } else {
          assert(receiver.video(4, 320, 240, nullptr, 0));
        }
      }
      GstMapInfo map{};
      auto* buffer = gst_sample_get_buffer(sample);
      assert(gst_buffer_map(buffer, &map, GST_MAP_READ));
      const auto ticket = uint32_t(round * 12) + id;
      assert(receiver.frame(map.data, map.size, ticket, true));
      receiver.samples(pcm.data(), pcm.size());
      gst_buffer_unmap(buffer, &map);
      gst_sample_unref(sample);
      std::unique_lock<std::mutex> lock(mutex);
      ready.wait_for(
          lock, std::chrono::seconds(3), [&] { return failed || presented.count(ticket) || completed.count(ticket); });
      assert(!failed && presented.count(ticket));
    }
    gst_element_set_state(source, GST_STATE_NULL);
    gst_object_unref(encoded);
    gst_object_unref(source);
  }
  // Reconfigure a decoder without retaining stale pending tickets/PCM formats.
  assert(receiver.video(4, 640, 360, nullptr, 0));
  assert(receiver.audio(2, 48000));
  receiver.close();
  uint8_t dummy[4]{};
  assert(!receiver.frame(dummy, sizeof(dummy), 100, true));
  receiver.close();  // Idempotent teardown.
  assert(!failed && presented.size() == static_cast<size_t>(rounds * 12));
  if (testAv1) std::puts("AV1: 12 decoded and presented pixel fixtures");
  verifyHevcHdr10();
}
