// SPDX-License-Identifier: GPL-3.0-or-later
#include "harmony_audio_renderer.h"

namespace pleazy::harmony {
OH_AudioRenderer* createAudioRenderer(int channels, int rate,
    OH_AudioRenderer_Callbacks callbacks, void* context) {
  if ((channels != 2 && channels != 4 && channels != 6 && channels != 8) || rate != 48000) return nullptr;
  OH_AudioStreamBuilder* builder = nullptr;
  if (OH_AudioStreamBuilder_Create(&builder, AUDIOSTREAM_TYPE_RENDERER) != AUDIOSTREAM_SUCCESS || !builder) {
    if (builder) OH_AudioStreamBuilder_Destroy(builder);
    return nullptr;
  }
  const auto layout = channels == 8 ? CH_LAYOUT_7POINT1 : channels == 6 ? CH_LAYOUT_5POINT1_BACK :
      channels == 4 ? CH_LAYOUT_QUAD : CH_LAYOUT_STEREO;
  const bool configured = OH_AudioStreamBuilder_SetSamplingRate(builder, rate) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetChannelCount(builder, channels) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetChannelLayout(builder, layout) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetSampleFormat(builder, AUDIOSTREAM_SAMPLE_S16LE) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetEncodingType(builder, AUDIOSTREAM_ENCODING_TYPE_RAW) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetRendererInfo(builder, AUDIOSTREAM_USAGE_GAME) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetRendererCallback(builder, callbacks, context) == AUDIOSTREAM_SUCCESS;
  OH_AudioRenderer* renderer = nullptr;
  bool generated = false;
  if (configured) {
    OH_AudioStreamBuilder_SetLatencyMode(builder, AUDIOSTREAM_LATENCY_MODE_FAST);
    generated = OH_AudioStreamBuilder_GenerateRenderer(builder, &renderer) == AUDIOSTREAM_SUCCESS && renderer;
    if (!generated) {
      if (renderer) OH_AudioRenderer_Release(renderer);
      renderer = nullptr;
      OH_AudioStreamBuilder_SetLatencyMode(builder, AUDIOSTREAM_LATENCY_MODE_NORMAL);
      generated = OH_AudioStreamBuilder_GenerateRenderer(builder, &renderer) == AUDIOSTREAM_SUCCESS && renderer;
    }
  }
  OH_AudioStreamBuilder_Destroy(builder);
  int32_t actualChannels = 0, actualRate = 0;
  OH_AudioChannelLayout actualLayout = static_cast<OH_AudioChannelLayout>(0);
  OH_AudioStream_SampleFormat actualFormat = AUDIOSTREAM_SAMPLE_U8;
  const bool matches = generated &&
      OH_AudioRenderer_GetChannelCount(renderer, &actualChannels) == AUDIOSTREAM_SUCCESS && actualChannels == channels &&
      OH_AudioRenderer_GetSamplingRate(renderer, &actualRate) == AUDIOSTREAM_SUCCESS && actualRate == rate &&
      OH_AudioRenderer_GetChannelLayout(renderer, &actualLayout) == AUDIOSTREAM_SUCCESS && actualLayout == layout &&
      OH_AudioRenderer_GetSampleFormat(renderer, &actualFormat) == AUDIOSTREAM_SUCCESS &&
      actualFormat == AUDIOSTREAM_SAMPLE_S16LE;
  if (matches && OH_AudioRenderer_Start(renderer) == AUDIOSTREAM_SUCCESS) return renderer;
  if (renderer) OH_AudioRenderer_Release(renderer);
  return nullptr;
}
}
