// SPDX-License-Identifier: GPL-3.0-or-later
#include <cassert>

#include "steam_stream_options.h"

using plezy::steam::StreamCodecRetryState;

int main() {
  StreamCodecRetryState state{true, true, true};
  state.hevcHdrFailure();
  assert(state.hevc);
  assert(!state.hevcHdr10);
  assert(state.av1 && "AV1 was not attempted while HEVC HDR was enabled");

  state.av1Failure();
  assert(!state.av1);
  state.hevcFailure();
  assert(!state.hevc);
  assert(!state.hevcHdr10);
}
