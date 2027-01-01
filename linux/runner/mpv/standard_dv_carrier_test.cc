#include "standard_dv_carrier.h"

#include <algorithm>
#include <cassert>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <string>
#include <utility>
#include <vector>

#include "hdr10plus_rgb.h"
#include "standard_dv_frame.h"

namespace {

constexpr int kWidth = 96;
constexpr int kHeight = 96;

mpv::StandardDvMetadata Metadata() {
  mpv::StandardDvMetadata metadata;
  metadata.opponent_to_rgb_q13 = {9574, 0, 13802, 9574, -1540, -5348, 9574, 17610, 0};
  metadata.rgb_to_lms_q14 = {7222, 8771, 390, 2654, 12430, 1300, 0, 422, 15962};
  metadata.source_min_pq = 16;
  metadata.source_max_pq = 3079;
  metadata.source_diagonal = 42;
  metadata.level1 = {50, 2999, 1200};
  return metadata;
}

void TestInterleaved(const mpv::StandardDvPacketBatch& batch) {
  // Compare the renderer layout with a separate-plane scalar reference.
  // Place the end of the packet prefix inside a row and vary the tail.
  for (int width : {94, 96, 98, 102, 1920, 3840}) {
    constexpr int height = 80;
    const size_t stride = width + 7, pitch = 4 * width + 3;
    const size_t length = (height - 1) * pitch + 4 * width;
    std::vector<uint16_t> src(length, UINT16_MAX);
    std::vector<uint16_t> planar[3];
    std::array<mpv::StandardDvPlane, 3> reference, rgba;
    for (int c = 0; c < 3; ++c) {
      planar[c].resize(stride * height);
      for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
          unsigned i = y * width + x;
          auto sample = static_cast<uint16_t>(((i * (101 + 8 * c)) ^ (i >> (c + 1))) & 4095);
          src[y * pitch + 4 * x + c] = planar[c][y * stride + x] = sample;
        }
      }
      reference[c] = {planar[c].data(), stride, planar[c].size()};
      rgba[c] = {src.data() + c, pitch, length - c, 4};
    }
    std::vector<uint32_t> expected(stride * height, UINT32_MAX), actual = expected;
    assert(mpv::PackStandardDvCarrier(reference, width, height, batch, expected.data(), stride, expected.size()));
    auto pack = [&] {
      return mpv::PackStandardDvCarrier(rgba, width, height, batch, actual.data(), stride, actual.size());
    };
    assert(pack() && actual == expected);
    // The final alpha word is optional. Guard vector loads at the boundary.
    for (auto& plane : rgba) --plane.length;
    assert(pack() && actual == expected);
    for (auto& plane : rgba) ++plane.length;
    for (int lane = 0; lane < 8; ++lane) {
      for (int c = 0; c < 3; ++c) {
        auto& word = src[(height - 1) * pitch + 4 * lane + c];
        word |= 0x1000;
        assert(!pack());
        word &= 4095;
      }
    }
  }
}

void TestPacing() {
  using mpv::DvFramePacing;
  for (auto target : std::array<int64_t, 5>{0, 1, 50000, 150001, INT64_MAX}) {
    DvFramePacing plan(50000, target);
    assert(!plan.active() && plan.Remaining(50000) == 0);
  }
  DvFramePacing plan(50000, 90000);
  assert(plan.active() && plan.Remaining(49000) == 0);
  assert(plan.Remaining(90000) == 0 && plan.Remaining(95000) == 0);
  mpv::PreparedStandardDvFrame frame{};
  frame.paced_us = plan.Remaining(60000);
  assert(frame.paced_us == 30000);
  // 10 ms packing + 30 ms intentional wait + 2 ms callback delay.
  assert(!frame.OverBudget(42000, 24) && !frame.OverBudget(42000, 60));
  assert(frame.OverBudget(47000, 60) && frame.OverBudget(72000, 24));
  frame.paced_us = plan.Remaining(96000);
  assert(frame.OverBudget(46000, 24) && !frame.OverBudget(41000, 24));
}

void TestFrameAdapter() {
  const auto metadata = Metadata();
  pleazyng_standard_dv_frame frame{};
  frame.size = sizeof(frame);
  frame.sequence = 21;
  frame.pts_ns = 200000000;
  frame.width = kWidth;
  frame.height = kHeight;
  std::copy(metadata.opponent_to_rgb_q13.begin(), metadata.opponent_to_rgb_q13.end(), frame.opponent_to_rgb_q13);
  std::copy(metadata.rgb_to_lms_q14.begin(), metadata.rgb_to_lms_q14.end(), frame.rgb_to_lms_q14);
  std::copy(metadata.level1.begin(), metadata.level1.end(), frame.level1);
  frame.source_min_pq = metadata.source_min_pq;
  frame.source_max_pq = metadata.source_max_pq;
  frame.source_diagonal = metadata.source_diagonal;

  mpv::StandardDvFrameAdapter adapter;
  assert(!adapter.Prepare(frame, false));
  frame.version = PLEAZYNG_STANDARD_DV_FRAME_VERSION;
  assert(!adapter.Prepare(frame, true));
  frame.flags = PLEAZYNG_STANDARD_DV_FEL_COMPOSED;
  auto candidate = adapter.Prepare(frame, true);
  assert(candidate && candidate->fel_composed && candidate->packets.next_state.metadata_id == 0);
  auto next = frame;
  next.sequence++;
  next.pts_ns += 41666667;
  assert(adapter.Prepare(next, true)->packets.next_state.metadata_id == 0);
  std::vector<uint16_t> rgba(kWidth * kHeight * 4, 2000);
  std::vector<uint32_t> carrier(kWidth * kHeight);
  assert(adapter.Pack(frame, *candidate, rgba.data(), kWidth * 4, rgba.size(), carrier.data(), kWidth, carrier.size()));
  assert(!adapter.Pack(next, *candidate, rgba.data(), kWidth * 4, rgba.size(), carrier.data(), kWidth, carrier.size()));
  assert(adapter.pictures() == 0 && adapter.fel_pictures() == 0);
  mpv::StandardDvFrameAdapter ll;
  ll.SetTarget({2800, {1, 0, 0, 0, 1, 0, 0, 0, 1}});
  for (size_t i = 0; i < rgba.size(); i += 4) {
    rgba[i] = 256;
    rgba[i + 1] = rgba[i + 2] = 2048;
  }
  {
    mpv::StandardDvFrameAdapter plus;
    plus.SetTarget({}, 1);
    auto picture = frame;
    picture.flags |= PLEAZYNG_STANDARD_DV_ACTIVE_AREA;
    picture.active_area[0] = 3;
    picture.active_area[1] = 5;
    picture.active_area[2] = 1;
    auto measured = plus.Prepare(picture, true);
    assert(measured);
    auto convert = [&] {
      return plus.Pack(
          picture, *measured, rgba.data(), kWidth * 4, rgba.size(), carrier.data(), kWidth, carrier.size());
    };
    assert(convert() && measured->hdr10plus.Valid(1));
    const auto black = measured->hdr10plus.payload;
    ++picture.active_area[0];
    assert(!convert() && !measured->hdr10plus.Valid(1));
    --picture.active_area[0];
    ++picture.opponent_to_rgb_q13[1];
    assert(!convert());
    --picture.opponent_to_rgb_q13[1];
    assert(black[4] == 0 && black[6] == 0 && black[7] == 100 && black[13] == 0);
    assert(std::all_of(carrier.begin(), carrier.end(), [](uint32_t pixel) { return !pixel; }));
    // White in the excluded first row is still rendered, never metered.
    for (int x = 0; x < kWidth; ++x) rgba[4 * x] = 3760;
    assert(convert() && measured->hdr10plus.payload == black && carrier.front() > 0x3fe00000);
    for (size_t i = 0; i < rgba.size(); i += 4) rgba[i] = 3760;
    assert(convert() && measured->hdr10plus.payload[4] == 255 && measured->hdr10plus.payload[7] == 0);
    for (size_t i = 0; i < rgba.size(); i += 4) {
      rgba[i] = (i * 37) & 4095;
      rgba[i + 1] = (i * 11) & 4095;
      rgba[i + 2] = (i * 7) & 4095;
    }
    assert(convert());
    auto reference = carrier;
    mpv::Hdr10PlusFrame scalar;
    assert(mpv::hdr10plus::Pack(
        1, picture, rgba.data(), kWidth * 4, rgba.size(), reference.data(), kWidth, reference.size(), scalar, false));
    assert(reference == carrier && scalar.payload == measured->hdr10plus.payload);
    mpv::StandardDvFrameAdapter hdr10;
    hdr10.SetTarget({}, -1, true);
    auto static_frame = hdr10.Prepare(picture, true);
    assert(static_frame);
    std::fill(reference.begin(), reference.end(), 0);
    assert(hdr10.Pack(
        picture, *static_frame, rgba.data(), kWidth * 4, rgba.size(), reference.data(), kWidth, reference.size()));
    assert(reference == carrier && static_frame->hdr10plus.Valid(-1) && !static_frame->hdr10plus.Valid(1));
    assert(static_frame->hdr10plus.max_nits == measured->hdr10plus.max_nits);
    assert(static_frame->hdr10plus.min_0001_nits == measured->hdr10plus.min_0001_nits);
    static_frame->hdr10plus.payload[0] = 1;
    assert(!static_frame->hdr10plus.Valid(-1));
    assert(!mpv::hdr10plus::Pack(
        1, picture, rgba.data(), kWidth * 4, rgba.size() - 1, reference.data(), kWidth, reference.size(), scalar));
    mpv::Hdr10PlusTrace trace;
    trace.Record(1, measured->hdr10plus, 0);
    assert(trace.data().empty());
    trace.Record(1, measured->hdr10plus, 1);
    trace.Record(1, measured->hdr10plus, 1);
    assert(trace.data().size() == 55 && trace.data().find("8b849040") == 0);
    for (int i = 2; i <= 14401; ++i) trace.Record(i, measured->hdr10plus, 1);
    assert(trace.data().size() == 55 * 14400);
    plus.SetTarget({}, 0);
    assert(convert() && measured->hdr10plus.Valid(0));
    rgba[0] = 4096;
    assert(!convert() && !measured->hdr10plus.Valid(0));
    for (size_t i = 0; i < rgba.size(); i += 4) {
      rgba[i] = 256;
      rgba[i + 1] = rgba[i + 2] = 2048;
    }
  }
  auto pack = [&]() {
    return ll.Pack(frame, *candidate, rgba.data(), kWidth * 4, rgba.size(), carrier.data(), kWidth, carrier.size());
  };
  assert(pack());
  // Uniform black, including the first row where Standard embeds parity bits.
  assert(std::all_of(carrier.begin(), carrier.end(), [](uint32_t word) { return word == 0x801000; }));
  rgba[0] = 4096;
  assert(!pack());
  rgba[0] = rgba[4] = 3760;
  assert(pack());
  auto luma = [](uint32_t word) { return ((word >> 8) & 255) * 16 + (word & 15); };
  assert(luma(carrier[0]) > 2600 && luma(carrier[0]) < 2660 && luma(carrier[0]) == luma(carrier[1]));
  assert(!ll.Pack(frame, *candidate, rgba.data(), kWidth * 4, rgba.size() - 1, carrier.data(), kWidth, carrier.size()));
  assert(!ll.Pack(frame, *candidate, rgba.data(), kWidth * 4, rgba.size(), carrier.data(), kWidth, carrier.size() - 1));
  // Check independent scalar and runtime-selected lanes over a 4:2:2
  // chroma sweep. Include HDR highlights and non-picture alpha bits.
  mpv::DvTarget p3{2800, {1.34f, -.28f, -.06f, -.07f, 1.08f, -.01f, 0, -.03f, 1.03f}};
  ll.SetTarget(p3);
  const mpv::low_latency::Transfer table;
  mpv::low_latency::Mapper reference(table, p3, frame);
  for (size_t i = 0; i < carrier.size(); ++i) {
    rgba[4 * i] = 256 + i % 3504;
    rgba[4 * i + 1] = 1024 + (i * 17) % 2048;
    rgba[4 * i + 2] = 768 + (i * 71) % 2560;
    rgba[4 * i + 3] = 65535;
  }
  assert(pack());
  auto chroma = [](uint32_t word) { return ((word >> 16) & 255) * 16 + ((word >> 4) & 15); };
  for (size_t i = 0; i < carrier.size(); i += 2) {
    auto a = reference.Map(&rgba[i * 4]), b = reference.Map(&rgba[i * 4 + 4]);
    for (int j = 0; j < 2; ++j) {
      auto word = mpv::low_latency::Carrier(j ? b.y : a.y, j ? .5f * (a.v + b.v) : .5f * (a.u + b.u));
      assert(std::abs(int(luma(word)) - int(luma(carrier[i + j]))) <= 1);
      assert(std::abs(int(chroma(word)) - int(chroma(carrier[i + j]))) <= 1);
    }
  }
  const auto original = carrier;
  pleazyng_standard_dv_frame_v2 graded{};
  graded.frame = frame;
  graded.frame.version = PLEAZYNG_STANDARD_DV_FRAME_VERSION_2;
  graded.frame.size = sizeof(graded);
  graded.frame.trim_count = 1;
  auto& l2 = graded.frame.trims[0];
  l2[0] = 2800;
  std::fill_n(l2 + 1, 5, 2048);
  l2[6] = UINT16_MAX;
  graded.block_count = 1;
  auto& l8 = graded.blocks[0];
  l8 = {8, 29, {72}};
  for (int i = 1; i < 17; i += 2) l8.data[i] = 8;
  std::fill_n(l8.data + 17, 12, 128);
  auto check = [&](int level, bool changed) {
    auto mapped = ll.Prepare(graded, true);
    auto tv = adapter.Prepare(graded, true);
    assert(mapped && tv && mapped->trim.level == level && !tv->trim.level);
    assert(mapped->packets.next_state.payload == tv->packets.next_state.payload);
    assert(
        ll.Pack(graded.frame, *mapped, rgba.data(), kWidth * 4, rgba.size(), carrier.data(), kWidth, carrier.size()));
    assert((original != carrier) == changed);
    mpv::low_latency::Mapper manual(table, p3, graded.frame, mapped->trim);
    const uint16_t black[] = {256, 2048, 2048};
    auto dark = manual.Map(black);
    assert(mpv::low_latency::Carrier(dark.y, dark.u) == 0x801000);
    for (size_t i = 0; i < carrier.size(); i += 2) {
      auto a = manual.Map(&rgba[i * 4]), b = manual.Map(&rgba[i * 4 + 4]);
      for (int j = 0; j < 2; ++j) {
        auto w = mpv::low_latency::Carrier(j ? b.y : a.y, j ? .5f * (a.v + b.v) : .5f * (a.u + b.u));
        assert(std::abs(int(luma(w)) - int(luma(carrier[i + j]))) <= 1);
        assert(std::abs(int(chroma(w)) - int(chroma(carrier[i + j]))) <= 1);
      }
    }
  };
  check(2, false);  // Unknown target. Neutral L2 with -1 spatial sentinel.
  l2[1] = 2240;
  check(2, true);
  graded.block_count = 2;
  graded.blocks[1] = {10, 6, {72, 10, 240, 0, 1, 0}};
  check(8, false);  // Custom target at 2800 takes precedence. Neutral vectors.
  l8.data[1] = 16;
  check(2, true);  // Ignore out-of-domain controls when rendering locally.
  l8.data[1] = 8;
  l8.data[21] = 0;
  check(8, true);
  l8.data[21] = 128;
  l8.data[25] = 210;
  check(8, true);
  for (int i : {1, 3, 5, 7, 9, 13, 15}) {
    l8.data[i] = i == 5 ? 6 : 10;
    check(8, true);
  }
  l8.data[9] = 0;
  check(8, true);
  graded.block_count = 1;
  l8.data[0] = 27;
  check(2, true);  // Exact L2 beats a more distant L8.
  l2[0] = 2081;
  check(8, true);
  l8.data[0] = 1;
  check(0, false);  // No SDR grade on an HDR target.
  mpv::StandardDvTrace receipt;
  receipt.Record(adapter);
  assert(receipt.data().empty());
  const auto length = candidate->packets.next_state.payload.size();
  adapter.Presented(std::move(*candidate));
  receipt.Record(adapter);
  assert(receipt.data().size() == length * 2 + 5 && receipt.data().find("0001") == 0);
  assert(adapter.pictures() == 1 && adapter.fel_pictures() == 1);
  auto repeated = adapter.Prepare(frame, true);
  assert(repeated);
  adapter.Presented(std::move(*repeated));
  receipt.Record(adapter);
  assert(receipt.data().size() == length * 2 + 5);
  assert(adapter.pictures() == 1 && adapter.fel_pictures() == 1);
  auto changed = frame;
  changed.flags ^= PLEAZYNG_STANDARD_DV_SCENE_REFRESH;
  assert(!adapter.Prepare(changed, true));
  changed = frame;
  changed.height -= 2;
  assert(!adapter.Prepare(changed, true));
  changed.flags = 0;
  assert(!adapter.Prepare(changed, false));
  assert(adapter.Prepare(next, true)->packets.next_state.metadata_id == 1);
  assert(adapter.Prepare(frame, true)->packets.next_state.metadata_id == 0);
  frame.level1[1]++;
  assert(!adapter.Prepare(frame, true));
  auto plain = next;
  plain.flags = 0;
  auto ordinary = adapter.Prepare(plain, false);
  assert(ordinary);
  adapter.Presented(std::move(*ordinary));
  receipt.Record(adapter);
  assert(receipt.data().find("\n0100") == length * 2 + 4);
  assert(adapter.pictures() == 2 && adapter.fel_pictures() == 1);
  auto skipped = plain;
  skipped.sequence += 2;
  skipped.pts_ns += 83333333;
  auto recovery = adapter.Prepare(skipped, false);
  assert(recovery && recovery->packets.next_state.payload[1] == 1);
  auto contiguous = plain;
  ++contiguous.sequence;
  contiguous.pts_ns += 41666667;
  assert(adapter.Prepare(contiguous, false)->packets.next_state.payload[1] == 0);
  adapter.Presented(std::move(*recovery));
  assert(adapter.Prepare(skipped, false)->packets.next_state.payload[1] == 1);
  assert(!adapter.Prepare(contiguous, false));
  ++skipped.sequence;
  skipped.pts_ns += 41666667;
  assert(adapter.Prepare(skipped, false)->packets.next_state.payload[1] == 0);
  adapter.Reset();
  assert(adapter.pictures() == 0 && adapter.fel_pictures() == 0);
  assert(adapter.Prepare(next, true)->packets.next_state.metadata_id == 0);

  pleazyng_standard_dv_frame_v2 extended{};
  extended.frame = next;
  extended.frame.version = PLEAZYNG_STANDARD_DV_FRAME_VERSION_2;
  extended.frame.size = sizeof(extended);
  extended.frame.flags |= PLEAZYNG_STANDARD_DV_ACTIVE_AREA;
  extended.frame.active_area[2] = 1;
  extended.block_count = 3;
  extended.blocks[0] = {254, 2, {0, 2}};
  extended.blocks[1] = {3, 6, {0, 1, 0, 2, 0, 3}};
  extended.blocks[2] = {4, 4, {0, 4, 0, 5}};
  assert(!adapter.Prepare(extended.frame, true));
  auto cm4 = adapter.Prepare(extended, true);
  assert(cm4);
  const auto& payload = cm4->packets.next_state.payload;
  const std::vector<uint8_t> expected{
      0, 0, 0, 4, 4,   0, 4, 0, 5,              // L4 (anchor)
      0, 0, 0, 8, 5,   0, 0, 0, 0, 0, 1, 0, 0,  // L5 (active area)
      0, 0, 0, 6, 3,   0, 1, 0, 2, 0, 3,        // L3 (offsets)
      0, 0, 0, 2, 254, 0, 2,                    // L254 (CM version)
  };
  assert(payload[70] == 5 && std::vector<uint8_t>(payload.begin() + 82, payload.end()) == expected);
  mpv::StandardDvFrameAdapter previous;
  previous.SetTarget({}, -1, false, false);
  auto old_tv = previous.Prepare(extended, true);
  assert(old_tv);
  const auto& reduced = old_tv->packets.next_state.payload;
  assert(reduced[70] == 3 && reduced.size() == 104);
  assert(std::equal(reduced.begin() + 82, reduced.end(), expected.begin()));
  auto invalid = extended;
  invalid.blocks[1].length = 1;
  assert(!previous.Prepare(invalid, true));  // Still validate omitted blocks.
  adapter.Presented(std::move(*cm4));
  assert(adapter.Prepare(extended, true)->packets.next_state.metadata_id == 0);
  extended.blocks[1].data[3]++;
  assert(!adapter.Prepare(extended, true));  // Metadata cannot change on the same decoded picture.
  ++extended.frame.sequence;
  extended.frame.pts_ns += 41666667;
  assert(adapter.Prepare(extended, true)->packets.next_state.metadata_id == 1);
  extended.blocks[2] = extended.blocks[1];
  assert(!adapter.Prepare(extended, true));  // Duplicate singleton block.
  extended.blocks[2] = {8, 12, {}};
  assert(!adapter.Prepare(extended, true));  // Invalid length.
  extended.blocks[2] = {8, 13, {29}};
  assert(adapter.Prepare(extended, true));
  extended.block_count = PLEAZYNG_STANDARD_DV_MAX_BLOCKS + 1;
  assert(!adapter.Prepare(extended, true));
}

uint8_t RecoverBit(uint32_t rgb) {
  const uint32_t y = ((rgb >> 8) & 255) * 16 + (rgb & 15);
  const uint32_t c = ((rgb >> 16) & 255) * 16 + ((rgb >> 4) & 15);
  uint32_t words = c ^ (y << 12);
  uint8_t parity = 0;
  while (words) {
    parity ^= words & 1u;
    words >>= 1;
  }
  return parity;
}

void TestWorkers() {
  // Multiple row bands with partial vector boundaries and one bright
  // outlier. Compare bytes after an interrupted frame and a format switch.
  constexpr size_t w = 1024, h = 512;
  const auto meta = Metadata();
  pleazyng_standard_dv_frame picture{};
  picture.width = w;
  picture.height = h;
  picture.flags = PLEAZYNG_STANDARD_DV_ACTIVE_AREA;
  picture.active_area[0] = 5;
  picture.active_area[3] = 2;
  picture.source_max_pq = meta.source_max_pq;
  std::copy(meta.opponent_to_rgb_q13.begin(), meta.opponent_to_rgb_q13.end(), picture.opponent_to_rgb_q13);
  std::copy(meta.rgb_to_lms_q14.begin(), meta.rgb_to_lms_q14.end(), picture.rgb_to_lms_q14);
  std::vector<uint16_t> pixels(w * h * 4, 2048);
  for (size_t i = 0; i < w * h; ++i) {
    pixels[4 * i] = 256 + (i * 17) % 2400;
    pixels[4 * i + 1] += (i * 3) % 128;
  }
  pixels[4 * (w * 270 + 99)] = 3759;
  std::vector<uint32_t> scalar(w * h), fast(w * h);
  auto pack = [&](std::vector<uint32_t>& out, bool vector, mpv::Hdr10PlusFrame& hdr) {
    return mpv::hdr10plus::Pack(
        1, picture, pixels.data(), w * 4, pixels.size(), out.data(), w, out.size(), hdr, vector);
  };
  mpv::Hdr10PlusFrame expected, actual;
  assert(pack(scalar, false, expected));
  assert(pack(fast, true, actual) && scalar == fast && expected.payload == actual.payload);
  pixels[pixels.size() - 2] = 4096;
  assert(!pack(fast, true, actual) && !actual.Valid(1));
  pixels[pixels.size() - 2] = 2048;
  mpv::DvTarget target{2800, {1, 0, 0, 0, 1, 0, 0, 0, 1}};
  assert(mpv::low_latency::Pack(target, picture, pixels.data(), w * 4, pixels.size(), fast.data(), w, fast.size()));
  assert(pack(fast, true, actual) && scalar == fast && expected.payload == actual.payload);
}

// Exercise the conversion at full raster size without assuming that the
// host CPU, simulated input or memory mapping represent an HDMI device.
int Benchmark(int count, bool capture = false) {
  if (count < 1 || count > 100000) return 2;
  std::ofstream raster, reference;
  mpv::StandardDvFrameAdapter adapter;
  mpv::StandardDvTrace trace;
  if (capture) {
    if (count > 2880 || count % 24) return 2;
    raster.open("prefixes.rgb", std::ios::binary);
    reference.open("acknowledged.hex", std::ios::binary);
    if (!raster || !reference) return 1;
  }
  constexpr int w = 3840, h = 2160;
  std::vector<uint16_t> input(w * h * 4);
  std::vector<uint32_t> output(w * h);
  const auto meta = Metadata();
  pleazyng_standard_dv_frame frame{};
  if (capture) {
    frame.version = PLEAZYNG_STANDARD_DV_FRAME_VERSION;
    frame.size = sizeof(frame);
    frame.source_diagonal = meta.source_diagonal;
    frame.source_min_pq = meta.source_min_pq;
  }
  frame.width = w;
  frame.height = h;
  frame.source_max_pq = meta.source_max_pq;
  std::copy(meta.opponent_to_rgb_q13.begin(), meta.opponent_to_rgb_q13.end(), frame.opponent_to_rgb_q13);
  std::copy(meta.rgb_to_lms_q14.begin(), meta.rgb_to_lms_q14.end(), frame.rgb_to_lms_q14);
  for (size_t i = 0; i < input.size(); i += 4) {
    input[i] = 256 + (i / 4 * 17) % 3505;
    input[i + 1] = 1792 + (i / 4 * 41) % 513;
    input[i + 2] = 1792 + (i / 4 * 89) % 513;
  }
  using Clock = std::chrono::steady_clock;
  std::vector<double> ms;
  int missed = 0;
  for (int i = 0; i < count; ++i) {
    const int offset = (int64_t(i) * 3011) % (w * h);
    input[offset * 4] ^= 255;
    mpv::Hdr10PlusFrame hdr;
    const auto start = Clock::now();
    if (capture) {
      frame.sequence = i + 1;
      frame.pts_ns = int64_t(i) * 1000000000 / 24;
      frame.flags = PLEAZYNG_STANDARD_DV_FEL_COMPOSED;
      frame.level1[0] = 50;
      frame.level1[1] = 2999;
      frame.level1[2] = 1200 + i % 1450;
      auto candidate = adapter.Prepare(frame, true);
      if (!candidate ||
          !adapter.Pack(frame, *candidate, input.data(), w * 4, input.size(), output.data(), w, output.size()))
        return 1;
      adapter.Presented(std::move(*candidate));
      trace.Record(adapter);
    } else if (!mpv::hdr10plus::Pack(
                   1, frame, input.data(), w * 4, input.size(), output.data(), w, output.size(), hdr)) {
      return 1;
    }
    ms.push_back(std::chrono::duration<double, std::milli>(Clock::now() - start).count());
    if (ms.back() > 1000. / 24) ++missed;
    if (output[offset] >> 30 || (!capture && !hdr.Valid(1))) return 1;
    if (capture) {
      // The analyzer consumes active RGB bytes, not XRGB memory order.
      // Exclude the simulated recorder and its 3:2 holds from pack time.
      std::array<char, 15360 * 3> prefix;
      for (size_t x = 0; x < prefix.size() / 3; ++x) {
        for (int c = 0; c < 3; ++c) prefix[x * 3 + c] = static_cast<char>(output[x] >> (16 - c * 8));
      }
      for (int hold = 0; hold < (i % 2 ? 2 : 3); ++hold) raster.write(prefix.data(), prefix.size());
    }
  }
  if (capture) {
    reference << trace.data();
    reference.close();
    raster.close();
    if (!reference || !raster) return 1;
  }
  std::sort(ms.begin(), ms.end());
  std::printf(
      "4K %s only, %d pictures, p50 %.2f p95 %.2f max %.2f ms, %d over 24 fps budget\n",
      capture ? "Standard DV packing" : "HDR10+ conversion", count, ms[count / 2], ms[count * 95 / 100], ms.back(),
      missed);
  return missed ? 3 : 0;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc == 3 && std::string(argv[1]) == "--capture") return Benchmark(std::atoi(argv[2]), true);
  if (argc != 1) return 2;
  if (auto* n = std::getenv("PLEAZYNG_BENCH_HDR10PLUS_FRAMES")) return Benchmark(std::atoi(n));
  TestPacing();
  TestFrameAdapter();
  TestWorkers();
  auto metadata = Metadata();
  const auto first = mpv::PrepareStandardDvPackets(metadata, {}, false, kWidth, kHeight);
  assert(first && first->count == 1 && first->next_state.metadata_id == 0);
  const auto& payload = first->next_state.payload;
  assert(payload.size() == 82 && payload[1] == 1 && payload[60] == 12 && payload[61] == 0 && payload[70] == 1);
  assert(payload[4] == 0 && payload[5] == 0);
  const auto& first_packet = first->packets[0];
  assert(first_packet[0] == 0 && first_packet[1] == 0 && first_packet[3] == 0 && first_packet[4] == 82);
  assert(std::equal(payload.begin(), payload.end(), first_packet.begin() + 5));
  const auto steady = mpv::PrepareStandardDvPackets(metadata, first->next_state, false, kWidth, kHeight);
  assert(steady && steady->next_state.metadata_id == 1 && steady->next_state.payload[1] == 0);
  const auto repeat = mpv::PrepareStandardDvPackets(metadata, steady->next_state, false, kWidth, kHeight);
  assert(repeat && repeat->packets == steady->packets && repeat->next_state.metadata_id == 1);

  metadata.space = mpv::StandardDvColorSpace::kIpt;
  metadata.active_area = {0, 0, 4, 4};
  metadata.level2 = {{2900, 2048, 2048, 2048, 2048, 2048, UINT16_MAX}, {2300, 2048, 2048, 2048, 2048, 2048, 0}};
  auto batch = mpv::PrepareStandardDvPackets(metadata, steady->next_state, false, kWidth, kHeight);
  assert(batch && batch->count == 2 && batch->next_state.metadata_id == 2);
  TestInterleaved(*batch);
  assert(batch->next_state.payload[61] == 2 && batch->next_state.payload[23] == 0);
  assert(batch->packets[0][0] == 0x40 && batch->packets[1][0] == 0xc0 && batch->packets[1][1] == 0x22);
  // Golden CRC from libavutil's AV_CRC_32_IEEE with an all-ones initial value.
  assert(
      first_packet[124] == 0xf5 && first_packet[125] == 0xd2 && first_packet[126] == 0xea && first_packet[127] == 0x06);

  constexpr size_t stride = kWidth + 5;
  std::vector<uint16_t> luma(stride * kHeight, 0x12c);
  std::vector<uint16_t> cb(stride * kHeight, 0xab9);
  std::vector<uint16_t> cr(stride * kHeight, 0x876);
  std::vector<uint32_t> target(stride * kHeight, UINT32_MAX);
  const std::array<mpv::StandardDvPlane, 3> planes = {
      {{luma.data(), stride, luma.size()}, {cb.data(), stride, cb.size()}, {cr.data(), stride, cr.size()}}};
  assert(mpv::PackStandardDvCarrier(planes, kWidth, kHeight, *batch, target.data(), stride, target.size()));
  for (size_t pixel = 0; pixel < batch->count * batch->kPixelsPerPacket; ++pixel) {
    const auto& packet = batch->packets[pixel / batch->kPixelsPerPacket];
    const unsigned bit = pixel % (8 * packet.size());
    const auto packed = target[(pixel / kWidth) * stride + (pixel % kWidth)];
    assert(RecoverBit(packed) == ((packet[bit / 8] >> (7 - bit % 8)) & 1));
  }
  assert(target[96] == UINT32_MAX);
  assert(target[64 * stride] == 0x00ab129c && target[64 * stride + 1] == 0x0087126c);
  assert(!mpv::PackStandardDvCarrier(planes, kWidth, kHeight, *batch, target.data(), stride, target.size() - 6));
  cb[0] = 4096;
  assert(!mpv::PackStandardDvCarrier(planes, kWidth, kHeight, *batch, target.data(), stride, target.size()));
  assert(!mpv::PrepareStandardDvPackets(metadata, {}, false, 20, 20));
  metadata.level2[1][0] = metadata.level2[0][0];
  assert(!mpv::PrepareStandardDvPackets(metadata, {}, false, kWidth, kHeight));
  metadata.level2.clear();
  metadata.active_area = {0, 0, 4, 200};
  assert(!mpv::PrepareStandardDvPackets(metadata, {}, false, kWidth, kHeight));
  std::puts(
      "Standard DV carrier: CRC, packet sequence, repeated parity, code bytes, bounds and rejected metadata passed");
}
