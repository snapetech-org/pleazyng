#include "standard_dv_carrier.h"

#include <algorithm>
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <vector>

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
  adapter.Presented(std::move(*candidate));
  assert(adapter.Prepare(next, true)->packets.next_state.metadata_id == 1);
  assert(adapter.Prepare(frame, true)->packets.next_state.metadata_id == 0);
  frame.level1[1]++;
  assert(!adapter.Prepare(frame, true));
  adapter.Reset();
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

}  // namespace

int main() {
  TestFrameAdapter();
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
