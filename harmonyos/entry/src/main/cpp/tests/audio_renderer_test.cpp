// SPDX-License-Identifier: GPL-3.0-or-later
#include "../harmony_audio_renderer.h"

#include <cassert>
#include <initializer_list>

struct OH_AudioStreamBuilderStruct {
  int channels = 0, rate = 0;
  OH_AudioChannelLayout layout = static_cast<OH_AudioChannelLayout>(0);
  OH_AudioStream_SampleFormat format = AUDIOSTREAM_SAMPLE_U8;
  OH_AudioStream_LatencyMode latency = AUDIOSTREAM_LATENCY_MODE_NORMAL;
};
struct OH_AudioRendererStruct { OH_AudioStreamBuilder requested; };

namespace {
struct Scenario {
  bool failCreate = false, failConfig = false, failFast = false, failBoth = false;
  bool failQuery = false, failStart = false, wrongLayout = false, wrongFormat = false;
  int channels = 0, rate = 0, builders = 0, renderers = 0, generated = 0, started = 0;
} scenario;
constexpr auto failure = AUDIOSTREAM_ERROR_INVALID_PARAM;
}

extern "C" {
OH_AudioStream_Result OH_AudioStreamBuilder_Create(OH_AudioStreamBuilder** builder, OH_AudioStream_Type type) {
  assert(type == AUDIOSTREAM_TYPE_RENDERER);
  *builder = new OH_AudioStreamBuilder;
  ++scenario.builders;
  return scenario.failCreate ? failure : AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_Destroy(OH_AudioStreamBuilder* builder) {
  delete builder; --scenario.builders; return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetSamplingRate(OH_AudioStreamBuilder* builder, int32_t rate) {
  builder->rate = rate; return scenario.failConfig ? failure : AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetChannelCount(OH_AudioStreamBuilder* builder, int32_t channels) {
  builder->channels = channels; return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetChannelLayout(OH_AudioStreamBuilder* builder, OH_AudioChannelLayout layout) {
  builder->layout = layout; return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetSampleFormat(OH_AudioStreamBuilder* builder, OH_AudioStream_SampleFormat format) {
  builder->format = format; return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetEncodingType(OH_AudioStreamBuilder*, OH_AudioStream_EncodingType type) {
  assert(type == AUDIOSTREAM_ENCODING_TYPE_RAW); return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetRendererInfo(OH_AudioStreamBuilder*, OH_AudioStream_Usage usage) {
  assert(usage == AUDIOSTREAM_USAGE_GAME); return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetRendererCallback(OH_AudioStreamBuilder*, OH_AudioRenderer_Callbacks, void*) {
  return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_SetLatencyMode(OH_AudioStreamBuilder* builder, OH_AudioStream_LatencyMode mode) {
  builder->latency = mode; return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioStreamBuilder_GenerateRenderer(OH_AudioStreamBuilder* builder, OH_AudioRenderer** renderer) {
  // Exercise partial-resource cleanup even when the native call reports failure.
  *renderer = new OH_AudioRenderer{*builder};
  ++scenario.renderers;
  ++scenario.generated;
  return scenario.failBoth || (scenario.failFast && builder->latency == AUDIOSTREAM_LATENCY_MODE_FAST)
      ? failure : AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_GetChannelCount(OH_AudioRenderer* renderer, int32_t* channels) {
  *channels = scenario.channels ? scenario.channels : renderer->requested.channels;
  return scenario.failQuery ? failure : AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_GetSamplingRate(OH_AudioRenderer* renderer, int32_t* rate) {
  *rate = scenario.rate ? scenario.rate : renderer->requested.rate; return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_GetChannelLayout(OH_AudioRenderer* renderer, OH_AudioChannelLayout* layout) {
  *layout = scenario.wrongLayout ? CH_LAYOUT_STEREO : renderer->requested.layout; return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_GetSampleFormat(OH_AudioRenderer* renderer, OH_AudioStream_SampleFormat* format) {
  *format = scenario.wrongFormat ? AUDIOSTREAM_SAMPLE_U8 : renderer->requested.format; return AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_Start(OH_AudioRenderer*) {
  ++scenario.started; return scenario.failStart ? failure : AUDIOSTREAM_SUCCESS;
}
OH_AudioStream_Result OH_AudioRenderer_Release(OH_AudioRenderer* renderer) {
  delete renderer; --scenario.renderers; return AUDIOSTREAM_SUCCESS;
}
}

int main() {
  using pleazy::harmony::createAudioRenderer;
  const int channels[] = {2, 4, 6, 8};
  const OH_AudioChannelLayout layouts[] = {CH_LAYOUT_STEREO, CH_LAYOUT_QUAD, CH_LAYOUT_5POINT1_BACK, CH_LAYOUT_7POINT1};
  for (unsigned index = 0; index < 4; ++index) {
    scenario = {};
    auto* renderer = createAudioRenderer(channels[index], 48000, {}, nullptr);
    assert(renderer && renderer->requested.layout == layouts[index]);
    assert(scenario.builders == 0 && scenario.renderers == 1 && scenario.started == 1);
    OH_AudioRenderer_Release(renderer);
  }
  scenario = {};
  assert(!createAudioRenderer(3, 48000, {}, nullptr));
  assert(!createAudioRenderer(2, 44100, {}, nullptr));
  assert(scenario.generated == 0 && scenario.builders == 0);
  scenario.failFast = true;
  auto* normal = createAudioRenderer(8, 48000, {}, nullptr);
  assert(normal && scenario.generated == 2 && scenario.renderers == 1);
  assert(normal->requested.latency == AUDIOSTREAM_LATENCY_MODE_NORMAL);
  OH_AudioRenderer_Release(normal);
  for (auto flag : {&Scenario::failCreate, &Scenario::failConfig, &Scenario::failBoth,
                   &Scenario::failQuery, &Scenario::failStart, &Scenario::wrongLayout, &Scenario::wrongFormat}) {
    scenario = {};
    scenario.*flag = true;
    assert(!createAudioRenderer(8, 48000, {}, nullptr));
    assert(scenario.builders == 0 && scenario.renderers == 0);
  }
  for (auto field : {&Scenario::channels, &Scenario::rate}) {
    scenario = {};
    scenario.*field = 2;  // A silently changed PCM format must never receive 7.1 samples.
    assert(!createAudioRenderer(8, 48000, {}, nullptr));
    assert(scenario.started == 0 && scenario.renderers == 0 && scenario.builders == 0);
  }
}
