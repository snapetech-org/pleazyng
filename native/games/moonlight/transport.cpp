// SPDX-License-Identifier: GPL-3.0-or-later
#include "transport.h"
#include "Limelight.h"

#include <algorithm>
#include <charconv>
#include <cstring>

namespace plezy::moonlight {
namespace {
std::mutex owner;
std::atomic<Transport*> active;
std::atomic<uint64_t> nextEpoch{1};
using Clock = std::chrono::steady_clock;
bool validVersion(std::string_view version) {
  for (int i = 0; i < 4; ++i) {
    const auto dot = version.find('.');
    if ((i == 3) != (dot == std::string_view::npos)) return false;
    const auto component = version.substr(0, dot);
    if (component.empty() || component.size() > 9) return false;
    int value;
    auto end = component.data() + component.size();
    const auto parsed = std::from_chars(component.data(), end, value);
    if (parsed.ec != std::errc{} || parsed.ptr != end || (i == 0 && value < 3) || (i < 3 && value < 0))
      return false;
    if (i < 3) version.remove_prefix(dot + 1);
  }
  return true;
}
int16_t virtualKey(uint32_t usage) {
  if (usage >= 4 && usage <= 29) return 'A' + usage - 4;
  if (usage >= 30 && usage <= 38) return '1' + usage - 30;
  if (usage >= 58 && usage <= 69) return 0x70 + usage - 58;
  if (usage >= 89 && usage <= 97) return 0x61 + usage - 89;
  switch (usage) {
    case 39: return '0'; case 40: case 88: return 0x0d; case 41: return 0x1b;
    case 42: return 0x08; case 43: return 0x09; case 44: return 0x20;
    case 45: return 0xbd; case 46: return 0xbb; case 47: return 0xdb; case 48: return 0xdd;
    case 49: case 100: return 0xdc; case 51: return 0xba; case 52: return 0xde;
    case 53: return 0xc0; case 54: return 0xbc; case 55: return 0xbe; case 56: return 0xbf;
    case 57: return 0x14; case 70: return 0x2c; case 71: return 0x91; case 72: return 0x13;
    case 73: return 0x2d; case 74: return 0x24; case 75: return 0x21;
    case 76: return 0x2e; case 77: return 0x23; case 78: return 0x22;
    case 79: return 0x27; case 80: return 0x25; case 81: return 0x28; case 82: return 0x26;
    case 83: return 0x90; case 84: return 0x6f; case 85: return 0x6a; case 86: return 0x6d;
    case 87: return 0x6b; case 98: return 0x60; case 99: return 0x6e; case 101: return 0x5d;
    case 224: return 0xa2; case 225: return 0xa0; case 226: return 0xa4; case 227: return 0x5b;
    case 228: return 0xa3; case 229: return 0xa1; case 230: return 0xa5; case 231: return 0x5c;
    default: return 0;
  }
}
}

int Transport::run(const Launch& launch, std::shared_ptr<steam::Sink> sink) {
  std::unique_lock lease(owner, std::try_to_lock);
  if (!lease || !sink || !launch.options.valid() || launch.address.empty() || !validVersion(launch.version) ||
      launch.serverCodecs <= 0) return -1;
  {
    std::lock_guard life(life_);
    if (cancelled_) return -2;
    pending_ = true;
    seatCount_ = launch.options.controllerCount;
  }
  sink_ = std::move(sink);
  {
    std::lock_guard lock(lock_);
    metrics_.epoch = nextEpoch++;
    metrics_.fpsNumerator = launch.options.fps;
    metrics_.fpsDenominator = 1;
    metrics_.targetBitrate = launch.options.bitrateKbps * 1000;
  }

  SERVER_INFORMATION host{launch.address.c_str(), launch.version.c_str(),
                          launch.gfeVersion.empty() ? nullptr : launch.gfeVersion.c_str(),
                          launch.rtsp.c_str(), launch.serverCodecs};
  STREAM_CONFIGURATION config{};
  config.width = launch.options.width;
  config.height = launch.options.height;
  config.fps = launch.options.fps;
  config.bitrate = launch.options.bitrateKbps;
  config.packetSize = 1024;
  config.streamingRemotely = STREAM_CFG_AUTO;
  config.audioConfiguration = AUDIO_CONFIGURATION_STEREO;
  config.supportedVideoFormats = VIDEO_FORMAT_H264;
  config.encryptionFlags = ENCFLG_ALL;
  std::memcpy(config.remoteInputAesKey, launch.key.data(), launch.key.size());
  std::memcpy(config.remoteInputAesIv, launch.iv.data(), launch.iv.size());

  DECODER_RENDERER_CALLBACKS video{};
  video.setup = [](int format, int w, int h, int, void* ptr, int) {
    auto& s = *static_cast<Transport*>(ptr);
    if (format != VIDEO_FORMAT_H264 || w <= 0 || w > 1920 || h <= 0 || h > 1080 ||
        !s.sink_->video(IHS_StreamVideoCodecH264, w, h, nullptr, 0)) return -1;
    std::lock_guard lock(s.lock_);
    s.metrics_.width = w;
    s.metrics_.height = h;
    s.metrics_.codec = IHS_StreamVideoCodecH264;
    return 0;
  };
  video.submitDecodeUnit = [](PDECODE_UNIT unit) {
    auto& s = *active.load();
    if (!unit || unit->fullLength <= 0 || unit->fullLength > 4 * 1024 * 1024) return DR_NEED_IDR;
    const bool key = unit->frameType == FRAME_TYPE_IDR;
    uint32_t id;
    {
      std::lock_guard lock(s.lock_);
      s.metrics_.receivedFrames++;
      s.metrics_.videoBytes += unit->fullLength;
      if (s.needKey_ && !key) return DR_NEED_IDR;
      s.needKey_ = false;
      id = ++s.frame_;
    }
    try {
      std::vector<uint8_t> bytes;
      bytes.reserve(unit->fullLength);
      for (auto* entry = unit->bufferList; entry; entry = entry->next) {
        if (!entry->data || entry->length <= 0 || bytes.size() + entry->length > unsigned(unit->fullLength))
          return DR_NEED_IDR;
        bytes.insert(bytes.end(), entry->data, entry->data + entry->length);
      }
      if (bytes.size() == unsigned(unit->fullLength) && s.sink_->frame(bytes.data(), bytes.size(), id, key)) return DR_OK;
    } catch (...) {}
    s.frameComplete(id, false);
    return DR_NEED_IDR;
  };
  AUDIO_RENDERER_CALLBACKS audio{};
  audio.capabilities = CAPABILITY_SUPPORTS_ARBITRARY_AUDIO_DURATION;
  audio.init = [](int, OPUS_MULTISTREAM_CONFIGURATION* cfg, void* context, int) {
    auto& s = *static_cast<Transport*>(context);
    if (!cfg || cfg->sampleRate != 48000 || cfg->channelCount != 2 || cfg->samplesPerFrame <= 0 ||
        cfg->samplesPerFrame > 5760 || !s.sink_->audio(2, 48000)) return -1;
    int error;
    s.decoder_ = opus_multistream_decoder_create(cfg->sampleRate, cfg->channelCount, cfg->streams,
                                                cfg->coupledStreams, cfg->mapping, &error);
    s.samples_ = cfg->samplesPerFrame;
    std::lock_guard lock(s.lock_);
    s.metrics_.audioChannels = 2;
    return error;
  };
  audio.decodeAndPlaySample = [](char* data, int length) {
    auto& s = *active.load();
    if (!s.decoder_ || length < 0) return;
    std::array<int16_t, 11520> pcm{};
    const int decoded = opus_multistream_decode(s.decoder_, reinterpret_cast<const uint8_t*>(data), length,
                                               pcm.data(), s.samples_, 0);
    if (decoded > 0) s.sink_->samples(pcm.data(), decoded * 2);
  };
  audio.cleanup = [] {
    auto& s = *active.load();
    if (s.decoder_) opus_multistream_decoder_destroy(s.decoder_);
    s.decoder_ = nullptr;
  };
  CONNECTION_LISTENER_CALLBACKS listener{};
  listener.stageStarting = [](int) {
    auto& s = *active.load();
    std::lock_guard life(s.life_);
    if (s.cancelled_) LiInterruptConnection();
  };
  listener.connectionTerminated = [](int error) {
    auto& s = *active.load();
    std::lock_guard lock(s.lock_);
    s.connectionError_ = error;
    s.ended_ = true;
    s.changed_.notify_all();
  };

  active = this;
  int result = LiStartConnection(&host, &config, &listener, &video, &audio, this, 0, this, 0);
  std::fill(std::begin(config.remoteInputAesKey), std::end(config.remoteInputAesKey), 0);
  {
    std::lock_guard life(life_);
    pending_ = false;
    started_ = result == 0 && !cancelled_;
  }
  if (!result) {
    std::unique_lock lock(lock_);
    if (!changed_.wait_for(lock, std::chrono::seconds(12), [&] { return ended_ || presented_; })) {
      result = -4;
    } else {
      changed_.wait(lock, [&] { return ended_; });
      result = connectionError_;
    }
    lock.unlock();
    {
      std::lock_guard life(life_);
      started_ = false;
    }
    LiStopConnection();
  }
  active = nullptr;
  sink_.reset();
  return result;
}

bool Transport::connected() {
  std::lock_guard life(life_);
  return started_ && !cancelled_;
}
void Transport::cancel() {
  std::lock_guard life(life_);
  cancelled_ = true;
  if (pending_) LiInterruptConnection();
  std::lock_guard lock(lock_);
  ended_ = true;
  connectionError_ = -2;
  changed_.notify_all();
}
void Transport::frameComplete(uint32_t, bool presented) {
  std::lock_guard lock(lock_);
  ++metrics_.completedFrames;
  if (presented) {
    ++metrics_.presentedFrames;
    presented_ = true;
    changed_.notify_all();
  } else {
    ++metrics_.droppedFrames;
    needKey_ = true;
  }
}

steam::StreamMetrics Transport::metrics() {
  std::lock_guard lock(lock_);
  metrics_.sampledAtUs = std::chrono::duration_cast<std::chrono::microseconds>(Clock::now().time_since_epoch()).count();
  return metrics_;
}

void Transport::padSeat(unsigned seat, const std::array<int16_t, 6>& axes, uint32_t buttons) {
  std::lock_guard life(life_);
  if (!started_ || cancelled_ || seat >= seatCount_) return;
  constexpr int mapping[] = {
      A_FLAG, B_FLAG, X_FLAG, Y_FLAG, BACK_FLAG, SPECIAL_FLAG, PLAY_FLAG, LS_CLK_FLAG, RS_CLK_FLAG,
      LB_FLAG, RB_FLAG, UP_FLAG, DOWN_FLAG, LEFT_FLAG, RIGHT_FLAG,
  };
  int flags = 0;
  for (unsigned i = 0; i < std::size(mapping); ++i) if (buttons & (1u << i)) flags |= mapping[i];
  const auto trigger = [&](unsigned i) { return std::clamp(int(axes[i]), 0, 32767) * 255 / 32767; };
  LiSendMultiControllerEvent(seat, (1u << seatCount_) - 1, flags, trigger(4), trigger(5),
                             axes[0], -std::max<int>(axes[1], -32767), axes[2], -std::max<int>(axes[3], -32767));
}
void Transport::key(uint32_t usage, bool down) {
  std::lock_guard life(life_);
  const auto code = virtualKey(usage);
  if (started_ && !cancelled_ && code) LiSendKeyboardEvent(0x8000 | code, down ? KEY_ACTION_DOWN : KEY_ACTION_UP, 0);
}
void Transport::mouse(float x, float y, int button, bool down) {
  std::lock_guard life(life_);
  if (!started_ || cancelled_) return;
  LiSendMousePositionEvent(x * 32766, y * 32766, 32767, 32767);
  const int target = button == 1 ? BUTTON_LEFT : button == 2 ? BUTTON_RIGHT : button == 16 ? BUTTON_MIDDLE : 0;
  if (target) LiSendMouseButtonEvent(down ? BUTTON_ACTION_PRESS : BUTTON_ACTION_RELEASE, target);
}
void Transport::mouseWheel(int direction) {
  std::lock_guard life(life_);
  if (!started_ || cancelled_) return;
  if (direction == 1 || direction == 2) LiSendScrollEvent(direction == 1 ? 1 : -1);
  if (direction == 3 || direction == 4) LiSendHScrollEvent(direction == 3 ? -1 : 1);
}
bool Transport::text(const std::string& text) {
  std::lock_guard life(life_);
  return started_ && !cancelled_ && text.size() <= 512 && LiSendUtf8TextEvent(text.data(), text.size()) == 0;
}
}
