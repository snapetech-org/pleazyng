// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "Limelight.h"

namespace plezy::moonlight {
// Platform adapters grant decoder/output capabilities; the authenticated host
// supplies SCM bits. Never advertise an unimplemented 10-bit or 4:4:4 path.
inline int videoFormats(int server, bool hevc, bool av1, bool hevcHdr10) {
  int formats = server & SCM_H264 ? VIDEO_FORMAT_H264 : 0;
  if (hevc && (server & SCM_HEVC)) formats |= VIDEO_FORMAT_H265;
  if (hevc && hevcHdr10 && (server & SCM_HEVC_MAIN10)) formats |= VIDEO_FORMAT_H265_MAIN10;
  // The current AV1 sinks are SDR. In an HDR session prefer HEVC Main10;
  // advertising AV1 Main8 here lets the host silently choose SDR over HDR.
  if (av1 && !(formats & VIDEO_FORMAT_H265_MAIN10) && (server & SCM_AV1_MAIN8)) formats |= VIDEO_FORMAT_AV1_MAIN8;
  return formats;
}

inline int audioConfiguration(int channels) {
  switch (channels) {
    case 2: return AUDIO_CONFIGURATION_STEREO;
    case 4: return MAKE_AUDIO_CONFIGURATION(4, 0x33);
    case 6: return AUDIO_CONFIGURATION_51_SURROUND;
    case 8: return AUDIO_CONFIGURATION_71_SURROUND;
    default: return 0;
  }
}

inline bool validAudioConfiguration(const OPUS_MULTISTREAM_CONFIGURATION& value) {
  if (value.sampleRate != 48000 || !audioConfiguration(value.channelCount) || value.samplesPerFrame <= 0 ||
      value.samplesPerFrame > 5760 || value.streams <= 0 || value.coupledStreams < 0 ||
      value.coupledStreams > value.streams || value.streams + value.coupledStreams != value.channelCount)
    return false;
  unsigned seen = 0;
  for (int channel = 0; channel < value.channelCount; ++channel) {
    const auto mapped = value.mapping[channel];
    if (mapped >= value.channelCount || (seen & (1u << mapped))) return false;
    seen |= 1u << mapped;
  }
  return true;
}
}  // namespace plezy::moonlight
