// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "steam_runtime.h"

namespace plezy::steam {
// Wire fields for SteamStreamMetrics in the Flutter workspace.
template <typename Field>
void streamMetricsFields(const StreamMetrics& m, Field field) {
  field("version", 1);
  field("epoch", m.epoch);
  field("sampledAtUs", m.sampledAtUs);
  field("receivedFrames", m.receivedFrames);
  field("presentedFrames", m.presentedFrames);
  field("droppedFrames", m.droppedFrames);
  field("resetFrames", m.resetFrames);
  field("videoBytes", m.videoBytes);
  field("completionTotalUs", m.completionTotalUs);
  field("completedFrames", m.completedFrames);
  field("width", m.width);
  field("height", m.height);
  field("codec", m.codec);
  field("audioChannels", m.audioChannels);
  field("fpsNumerator", m.fpsNumerator);
  field("fpsDenominator", m.fpsDenominator);
  field("fpsReasons", m.fpsReasons);
  field("targetBitrate", m.targetBitrate);
  field("reliableRetries", m.reliability.reliableRetries);
  field("reliableGiveUps", m.reliability.reliableGiveUps);
  field("reliableOutstanding", m.reliability.reliableOutstanding);
  field("maxAckLatencyMs", m.reliability.reliableMaxAckLatencyMs);
  field("hidPending", m.reliability.hidPending);
  field("hidInFlight", m.reliability.hidInFlight);
}
}
