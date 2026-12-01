// SPDX-License-Identifier: GPL-3.0-or-later
#include "harmony_sink.h"
#include "steam_av1_config.h"

#include <multimedia/player_framework/native_avbuffer.h>
#include <multimedia/player_framework/native_avcapability.h>
#include <multimedia/player_framework/native_avformat.h>
#include <algorithm>
#include <cstring>
#include <stdexcept>

namespace pleazy::harmony {
namespace {
constexpr size_t kMaxVideo = 4 * 1024 * 1024;
constexpr size_t kMaxAudio = 48000 / 10 * 2;
const char* mime(int codec) {
  switch (codec) {
    case IHS_StreamVideoCodecH264: return "video/avc";
    case IHS_StreamVideoCodecHEVC: return "video/hevc";
    case IHS_StreamVideoCodecAV1: return "video/av01";
    default: return nullptr;
  }
}
}

Sink::Sink(uint64_t surface, plezy::steam::Runtime& transport, bool hdr10, std::function<void()> firstFrame)
    : surface_(surface), requestHdr10_(hdr10), firstFrame_(std::move(firstFrame)), transport_(transport),
      worker_(&Sink::feed, this) {}

Sink::~Sink() {
  {
    std::lock_guard lock(videoLock_);
    closing_ = true;
  }
  ready_.notify_all();
  worker_.join();
  if (decoder_) {
    OH_VideoDecoder_Stop(decoder_);
    OH_VideoDecoder_Destroy(decoder_);
  }
  if (renderer_) {
    OH_AudioRenderer_Stop(renderer_);
    OH_AudioRenderer_Release(renderer_);
  }
  if (window_) OH_NativeWindow_DestroyNativeWindow(window_);
}

bool Sink::hardwareVideo(int codec, int width, int height, int fps) {
  const auto* format = mime(codec);
  if (!format) return false;
  auto* capability = OH_AVCodec_GetCapabilityByCategory(format, false, HARDWARE);
  return capability && OH_AVCapability_AreVideoSizeAndFrameRateSupported(capability, width, height, fps);
}

bool Sink::hardwareHdr10(int width, int height, int fps) {
  auto* capability = OH_AVCodec_GetCapabilityByCategory(mime(IHS_StreamVideoCodecHEVC), false, HARDWARE);
  if (!capability || !OH_AVCapability_AreVideoSizeAndFrameRateSupported(capability, width, height, fps)) return false;
  const int32_t* profiles = nullptr;
  uint32_t count = 0;
  return OH_AVCapability_GetSupportedProfiles(capability, &profiles, &count) == AV_ERR_OK && profiles &&
      std::find(profiles, profiles + count, HEVC_PROFILE_MAIN_10_HDR10) != profiles + count;
}

bool Sink::video(int codec, int width, int height, const uint8_t* extra, size_t length) {
  const auto* formatMime = mime(codec);
  if (!formatMime || width < 16 || width > 3840 || height < 16 || height > 2160) return false;
  {
    std::lock_guard lock(videoLock_);
    if (videoCodec_ && videoCodec_ != codec) return false;
    if (codec == IHS_StreamVideoCodecAV1) {
      if (plezy::steam::readAv1Config(extra, length, width, height, true, av1Config_) ==
          plezy::steam::Av1ConfigResult::invalid) return false;
    } else if (!parser_.configure(codec, extra, length)) return false;
    videoCodec_ = codec;
    verifyHdr10_ = requestHdr10_ && codec == IHS_StreamVideoCodecHEVC;
    verifiedHdr10_ = false;
    packets_.clear();  // The transport retires outstanding IDs before a new epoch.
  }
  if (decoder_) return true;
  if (OH_NativeWindow_CreateNativeWindowFromSurfaceId(surface_, &window_) != 0 || !window_) return false;
  decoder_ = OH_VideoDecoder_CreateByMime(formatMime);
  if (!decoder_) return false;
  auto* format = OH_AVFormat_Create();
  if (!format) return false;
  const bool configured = OH_AVFormat_SetIntValue(format, OH_MD_KEY_WIDTH, width) &&
                          OH_AVFormat_SetIntValue(format, OH_MD_KEY_HEIGHT, height) &&
                          OH_VideoDecoder_Configure(decoder_, format) == AV_ERR_OK;
  OH_AVFormat_Destroy(format);
  OH_AVCodecCallback callbacks{onError, onFormat, onInput, onOutput};
  return configured && OH_VideoDecoder_SetSurface(decoder_, window_) == AV_ERR_OK &&
         OH_VideoDecoder_RegisterCallback(decoder_, callbacks, this) == AV_ERR_OK &&
         OH_VideoDecoder_Prepare(decoder_) == AV_ERR_OK && OH_VideoDecoder_Start(decoder_) == AV_ERR_OK;
}

bool Sink::frame(const uint8_t* data, size_t size, uint32_t id, bool key) {
  if (!data || size == 0 || size > kMaxVideo || closing_ || failed_) return false;
  std::lock_guard lock(videoLock_);
  if (packets_.size() >= 3) return false;
  std::vector<uint8_t> packet;
  if (videoCodec_ == IHS_StreamVideoCodecAV1) {
    if (key && av1Config_.size() > 4)
      packet.insert(packet.end(), av1Config_.begin() + 4, av1Config_.end());
    packet.insert(packet.end(), data, data + size);
  } else if (!parser_.annexB(data, size, packet)) return false;
  if (packet.empty() || packet.size() > kMaxVideo) return false;
  packets_.push_back({std::move(packet), id, key});
  ready_.notify_one();
  return true;
}

bool Sink::audio(int channels, int sampleRate) {
  if (renderer_ || channels != 2 || sampleRate != 48000) return false;
  OH_AudioStreamBuilder* builder = nullptr;
  if (OH_AudioStreamBuilder_Create(&builder, AUDIOSTREAM_TYPE_RENDERER) != AUDIOSTREAM_SUCCESS) return false;
  OH_AudioRenderer_Callbacks callbacks{};
  callbacks.OH_AudioRenderer_OnWriteData = audioCallback;
  const bool configured = OH_AudioStreamBuilder_SetSamplingRate(builder, 48000) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetChannelCount(builder, 2) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetSampleFormat(builder, AUDIOSTREAM_SAMPLE_S16LE) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetEncodingType(builder, AUDIOSTREAM_ENCODING_TYPE_RAW) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetRendererInfo(builder, AUDIOSTREAM_USAGE_GAME) == AUDIOSTREAM_SUCCESS &&
      OH_AudioStreamBuilder_SetRendererCallback(builder, callbacks, this) == AUDIOSTREAM_SUCCESS;
  if (configured) {
    OH_AudioStreamBuilder_SetLatencyMode(builder, AUDIOSTREAM_LATENCY_MODE_FAST);
    if (OH_AudioStreamBuilder_GenerateRenderer(builder, &renderer_) != AUDIOSTREAM_SUCCESS) {
      if (renderer_) OH_AudioRenderer_Release(renderer_);
      renderer_ = nullptr;
      OH_AudioStreamBuilder_SetLatencyMode(builder, AUDIOSTREAM_LATENCY_MODE_NORMAL);
      OH_AudioStreamBuilder_GenerateRenderer(builder, &renderer_);
    }
  }
  OH_AudioStreamBuilder_Destroy(builder);
  return renderer_ && OH_AudioRenderer_Start(renderer_) == AUDIOSTREAM_SUCCESS;
}

void Sink::samples(const int16_t* values, size_t count) {
  if (!values || count == 0 || count > kMaxAudio || closing_) return;
  std::lock_guard lock(audioLock_);
  while (audio_.size() + count > kMaxAudio) audio_.pop_front();
  audio_.insert(audio_.end(), values, values + count);
}

int32_t Sink::audioCallback(OH_AudioRenderer*, void* context, void* data, int32_t bytes) {
  if (!data || bytes <= 0) return 0;
  auto& sink = *static_cast<Sink*>(context);
  std::memset(data, 0, bytes);
  if (sink.closing_ || !sink.presented_) return 0;
  auto* output = static_cast<int16_t*>(data);
  std::unique_lock lock(sink.audioLock_, std::try_to_lock);
  if (!lock) return 0;
  const size_t samples = std::min(sink.audio_.size(), size_t(bytes) / sizeof(int16_t));
  for (size_t index = 0; index < samples; ++index) {
    output[index] = sink.audio_.front();
    sink.audio_.pop_front();
  }
  return 0;
}

void Sink::onError(OH_AVCodec*, int32_t, void* context) {
  static_cast<Sink*>(context)->failedStream();
}
void Sink::onFormat(OH_AVCodec*, OH_AVFormat* format, void* context) {
  auto& sink = *static_cast<Sink*>(context);
  if (!sink.verifyHdr10_ || !format) return;
  int32_t primaries = 0, transfer = 0, matrix = 0;
  sink.verifiedHdr10_ = OH_AVFormat_GetIntValue(format, OH_MD_KEY_COLOR_PRIMARIES, &primaries) &&
      OH_AVFormat_GetIntValue(format, OH_MD_KEY_TRANSFER_CHARACTERISTICS, &transfer) &&
      OH_AVFormat_GetIntValue(format, OH_MD_KEY_MATRIX_COEFFICIENTS, &matrix) &&
      primaries == COLOR_PRIMARY_BT2020 && transfer == TRANSFER_CHARACTERISTIC_PQ &&
      matrix == MATRIX_COEFFICIENT_BT2020_NCL;
}
void Sink::onInput(OH_AVCodec*, uint32_t index, OH_AVBuffer* input, void* context) {
  auto& sink = *static_cast<Sink*>(context);
  try {
    std::lock_guard lock(sink.videoLock_);
    if (!sink.closing_ && input) {
      sink.buffers_.push_back({index, input});
      sink.ready_.notify_one();
    }
  } catch (...) { sink.failedStream(); }
}
void Sink::onOutput(OH_AVCodec* codec, uint32_t index, OH_AVBuffer* data, void* context) {
  auto& sink = *static_cast<Sink*>(context);
  OH_AVCodecBufferAttr metadata{};
  if (sink.closing_ || !data || OH_AVBuffer_GetBufferAttr(data, &metadata) != AV_ERR_OK) {
    OH_VideoDecoder_FreeOutputBuffer(codec, index);
    return;
  }
  if (sink.verifyHdr10_ && !sink.verifiedHdr10_) {
    auto* format = OH_VideoDecoder_GetOutputDescription(codec);
    onFormat(codec, format, context);
    if (format) OH_AVFormat_Destroy(format);
    if (!sink.verifiedHdr10_) {
      OH_VideoDecoder_FreeOutputBuffer(codec, index);
      sink.failedStream();
      return;
    }
  }
  const bool shown = OH_VideoDecoder_RenderOutputBuffer(codec, index) == AV_ERR_OK;
  sink.frameComplete(metadata.pts > 0 ? static_cast<uint32_t>(metadata.pts) : 0, shown);
}
void Sink::frameComplete(uint32_t id, bool shown) {
  if (shown && !presented_.exchange(true)) firstFrame_();
  if (id) transport_.frameComplete(id, shown);
}
void Sink::failedStream() {
  failed_ = true;
  transport_.cancel();
  std::lock_guard lock(videoLock_);
  ready_.notify_all();
}

void Sink::feed() {
  for (;;) {
    Buffer input;
    Packet video;
    {
      std::unique_lock lock(videoLock_);
      ready_.wait(lock, [&] { return closing_ || failed_ || (!buffers_.empty() && !packets_.empty()); });
      if (closing_ || failed_) return;
      input = buffers_.front();
      buffers_.pop_front();
      video = std::move(packets_.front());
      packets_.pop_front();
    }
    auto* address = OH_AVBuffer_GetAddr(input.data);
    const auto size = OH_AVBuffer_GetCapacity(input.data);
    if (!address || size < 0 || video.bytes.size() > size_t(size)) {
      transport_.frameComplete(video.frame, false);
      failedStream();
      return;
    }
    std::memcpy(address, video.bytes.data(), video.bytes.size());
    OH_AVCodecBufferAttr metadata{};
    metadata.pts = video.frame;
    metadata.size = static_cast<int32_t>(video.bytes.size());
    metadata.flags = video.key ? AVCODEC_BUFFER_FLAGS_SYNC_FRAME : 0;
    if (OH_AVBuffer_SetBufferAttr(input.data, &metadata) != AV_ERR_OK ||
        OH_VideoDecoder_PushInputBuffer(decoder_, input.index) != AV_ERR_OK) {
      transport_.frameComplete(video.frame, false);
      failedStream();
      return;
    }
  }
}
}
