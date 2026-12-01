// SPDX-License-Identifier: GPL-3.0-or-later
#include <cassert>
#include <random>

#include "red_av1.h"
#include "steam_av1_config.h"

using namespace plezy::steam;
int main() {
  std::vector<uint8_t> record;
  assert(readAv1Config(redAv1, sizeof(redAv1), 64, 64, false, record) == Av1ConfigResult::valid);
  assert((record == std::vector<uint8_t>{0x81, 0, 0x0c, 0, 0x0a, 0x0a, 0x00, 0x00, 0x00,
                                        0x02, 0xaf, 0xff, 0x9b, 0x5f, 0x30, 0x08}));
  const auto av1c = record;
  assert(readAv1Config(av1c.data(), av1c.size(), 64, 64, true, record) == Av1ConfigResult::valid);
  assert(record == av1c);
  assert(readAv1Config(redAv1, sizeof(redAv1), 63, 64, false, record) == Av1ConfigResult::invalid);
  assert(readAv1Config(redAv1, 2, 64, 64, false, record) == Av1ConfigResult::absent);
  assert(readAv1Config(redAv1, sizeof(redAv1) - 1, 64, 64, false, record) == Av1ConfigResult::invalid);
  for (std::size_t count = 3; count < 14; ++count)
    assert(readAv1Config(redAv1, count, 64, 64, false, record) == Av1ConfigResult::invalid);
  auto wrongRecord = av1c;
  wrongRecord[1] ^= 1;
  assert(readAv1Config(wrongRecord.data(), wrongRecord.size(), 64, 64, true, record) == Av1ConfigResult::invalid);
  std::mt19937 random(17);
  std::vector<uint8_t> fuzz(128);
  for (unsigned trial = 0; trial < 4096; ++trial) {
    for (auto& byte : fuzz) byte = uint8_t(random());
    readAv1Config(fuzz.data(), random() % fuzz.size(), 3840, 2160, true, record);
    assert(record.size() <= 4109);
  }
}
