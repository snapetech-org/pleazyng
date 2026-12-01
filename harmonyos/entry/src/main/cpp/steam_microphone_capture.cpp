// SPDX-License-Identifier: GPL-3.0-or-later
#include "steam_microphone_capture.h"

#include <algorithm>
#include <cstring>
#include <ohaudio/native_audiostreambuilder.h>

namespace pleazy::harmony {
namespace {
template <size_t Size>
void clear(std::array<int16_t, Size>& pcm) {
  volatile int16_t* samples = pcm.data();
  for (size_t i = 0; i < pcm.size(); ++i) samples[i] = 0;
}
}

SteamMicrophoneCapture::~SteamMicrophoneCapture() {
  retire();
  if (worker_.joinable()) worker_.join();
}

bool SteamMicrophoneCapture::start() {
  if (!finished_) return false;
  if (worker_.joinable()) worker_.join();
  const auto lease = runtime_.beginMicrophone();
  if (!lease) return false;
  finished_ = false;
  stopping_ = false;
  try {
    worker_ = std::thread(&SteamMicrophoneCapture::run, this, lease);
    return true;
  } catch (...) {
    runtime_.finishMicrophone(lease.epoch);
    stopping_ = finished_ = true;
    return false;
  }
}

void SteamMicrophoneCapture::retire() {
  stopping_ = true;
  ready_.notify_one();
}

void SteamMicrophoneCapture::mute() {
  runtime_.muteMicrophone();
  retire();
}

int32_t SteamMicrophoneCapture::read(OH_AudioCapturer*, void* context, void* bytes, int32_t length) {
  auto& capture = *static_cast<SteamMicrophoneCapture*>(context);
  if (capture.stopping_ || !bytes || length <= 0 || length % sizeof(int16_t)) return 0;
  const auto count = size_t(length) / sizeof(int16_t);
  std::unique_lock lock(capture.mutex_, std::try_to_lock);
  if (!lock || count > capture.pending_.size() - capture.size_) return 0;
  std::memcpy(capture.pending_.data() + capture.size_, bytes, length);
  capture.size_ += count;
  capture.ready_.notify_one();
  return 0;
}

int32_t SteamMicrophoneCapture::interrupt(OH_AudioCapturer*, void* context, OH_AudioInterrupt_ForceType,
                                          OH_AudioInterrupt_Hint hint) {
  if (hint == AUDIOSTREAM_INTERRUPT_HINT_MUTE || hint == AUDIOSTREAM_INTERRUPT_HINT_PAUSE ||
      hint == AUDIOSTREAM_INTERRUPT_HINT_STOP) static_cast<SteamMicrophoneCapture*>(context)->retire();
  return 0;
}

int32_t SteamMicrophoneCapture::error(OH_AudioCapturer*, void* context, OH_AudioStream_Result) {
  static_cast<SteamMicrophoneCapture*>(context)->retire();
  return 0;
}

void SteamMicrophoneCapture::run(plezy::steam::MicrophoneLease lease) {
  OH_AudioStreamBuilder* builder = nullptr;
  OH_AudioCapturer* source = nullptr;
  if (OH_AudioStreamBuilder_Create(&builder, AUDIOSTREAM_TYPE_CAPTURER) == AUDIOSTREAM_SUCCESS) {
    OH_AudioCapturer_Callbacks callbacks{};
    callbacks.OH_AudioCapturer_OnReadData = read;
    callbacks.OH_AudioCapturer_OnInterruptEvent = interrupt;
    callbacks.OH_AudioCapturer_OnError = error;
    const bool configured = OH_AudioStreamBuilder_SetSamplingRate(builder, lease.rate) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetChannelCount(builder, lease.channels) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetSampleFormat(builder, AUDIOSTREAM_SAMPLE_S16LE) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetEncodingType(builder, AUDIOSTREAM_ENCODING_TYPE_RAW) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetCapturerInfo(builder, AUDIOSTREAM_SOURCE_TYPE_MIC) == AUDIOSTREAM_SUCCESS &&
        OH_AudioStreamBuilder_SetCapturerCallback(builder, callbacks, this) == AUDIOSTREAM_SUCCESS;
    if (configured && !stopping_ && runtime_.microphoneCurrent(lease.epoch))
      OH_AudioStreamBuilder_GenerateCapturer(builder, &source);
    OH_AudioStreamBuilder_Destroy(builder);
  }
  std::array<int16_t, 4800> pcm{};
  if (source && !stopping_ && OH_AudioCapturer_Start(source) == AUDIOSTREAM_SUCCESS) {
    while (!stopping_ && runtime_.microphoneCurrent(lease.epoch)) {
      size_t count;
      {
        std::unique_lock lock(mutex_);
        ready_.wait_for(lock, std::chrono::milliseconds(50), [&] { return size_ || stopping_; });
        count = size_;
        std::copy_n(pending_.begin(), count, pcm.begin());
        clear(pending_);
        size_ = 0;
      }
      if (count && !stopping_ && !runtime_.microphonePcm(lease.epoch, pcm.data(), count)) break;
      clear(pcm);
    }
    OH_AudioCapturer_Stop(source);
  }
  if (source) OH_AudioCapturer_Release(source);
  {
    std::lock_guard lock(mutex_);
    clear(pending_);
    size_ = 0;
  }
  clear(pcm);
  runtime_.finishMicrophone(lease.epoch);
  stopping_ = finished_ = true;
}
}
