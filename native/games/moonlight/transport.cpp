// SPDX-License-Identifier: GPL-3.0-or-later
#include "transport.h"
#include "Limelight.h"
#include "stream_negotiation.h"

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
  const auto formats = videoFormats(launch.serverCodecs, launch.hevc, launch.options.av1, launch.options.hevcHdr10);
  const auto audioFormat = audioConfiguration(launch.options.audioChannels);
  if (!formats || !audioFormat) return -1;
  {
    std::lock_guard life(life_);
    if (cancelled_) return -2;
    pending_ = true;
    seatCount_ = launch.options.controllerCount;
    motionController_ = launch.options.motionController;
  }
  videoFormats_ = formats;
  maxWidth_ = launch.options.width;
  maxHeight_ = launch.options.height;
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
  config.audioConfiguration = audioFormat;
  config.supportedVideoFormats = formats;
  config.clientRefreshRateX100 = launch.options.fps * 100;
  config.colorSpace = formats & VIDEO_FORMAT_H265_MAIN10 ? COLORSPACE_REC_2020 : COLORSPACE_REC_709;
  config.colorRange = COLOR_RANGE_LIMITED;
  config.encryptionFlags = ENCFLG_ALL;
  std::memcpy(config.remoteInputAesKey, launch.key.data(), launch.key.size());
  std::memcpy(config.remoteInputAesIv, launch.iv.data(), launch.iv.size());

  DECODER_RENDERER_CALLBACKS video{};
  video.setup = [](int format, int w, int h, int fps, void* ptr, int) {
    auto& s = *static_cast<Transport*>(ptr);
    const int codec = format == VIDEO_FORMAT_H264 ? IHS_StreamVideoCodecH264 :
        format == VIDEO_FORMAT_H265 || format == VIDEO_FORMAT_H265_MAIN10 ? IHS_StreamVideoCodecHEVC :
        format == VIDEO_FORMAT_AV1_MAIN8 ? IHS_StreamVideoCodecAV1 : 0;
    s.setupFailure_ = -4;
    if (!codec || !(format & s.videoFormats_) || w <= 0 || w > s.maxWidth_ || h <= 0 || h > s.maxHeight_ ||
        fps <= 0 || fps > 120) return -1;
    {
      std::lock_guard lock(s.lock_);
      // These describe the negotiated format, even if decoder setup fails.
      // Presented-frame counters remain zero until an actual frame is shown.
      s.metrics_.width = w;
      s.metrics_.height = h;
      s.metrics_.codec = codec;
      s.metrics_.fpsNumerator = fps;
    }
    try {
      if (!s.sink_->video(codec, w, h, nullptr, 0)) return -1;
    } catch (...) { return -1; }
    s.setupFailure_ = 0;
    return 0;
  };
  video.submitDecodeUnit = [](PDECODE_UNIT unit) {
    auto& s = *active.load();
    const auto needIdr = [&s](bool allocatedFrame = false) {
      std::lock_guard lock(s.lock_);
      if (allocatedFrame) {
        ++s.metrics_.completedFrames;
        ++s.metrics_.droppedFrames;
      }
      s.needKey_ = true;
      return DR_NEED_IDR;
    };
    if (!unit || unit->fullLength <= 0 || unit->fullLength > 16 * 1024 * 1024) return needIdr();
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
        if (!entry->data || entry->length <= 0 || bytes.size() + entry->length > unsigned(unit->fullLength)) {
          return needIdr(true);
        }
        bytes.insert(bytes.end(), entry->data, entry->data + entry->length);
      }
      if (bytes.size() == unsigned(unit->fullLength) && s.sink_->frame(bytes.data(), bytes.size(), id, key)) return DR_OK;
    } catch (...) {}
    return needIdr(true);
  };
  AUDIO_RENDERER_CALLBACKS audio{};
  audio.capabilities = CAPABILITY_SUPPORTS_ARBITRARY_AUDIO_DURATION;
  audio.init = [](int format, OPUS_MULTISTREAM_CONFIGURATION* cfg, void* context, int) {
    auto& s = *static_cast<Transport*>(context);
    s.setupFailure_ = steam::kStreamAudioSetupFailed;
    if (!cfg || !validAudioConfiguration(*cfg) ||
        cfg->channelCount != CHANNEL_COUNT_FROM_AUDIO_CONFIGURATION(format)) return -1;
    try {
      if (!s.sink_->audio(cfg->channelCount, cfg->sampleRate)) return -1;
      s.pcm_.resize(size_t(cfg->samplesPerFrame) * cfg->channelCount);
    } catch (...) { return -1; }
    int error;
    s.decoder_ = opus_multistream_decoder_create(cfg->sampleRate, cfg->channelCount, cfg->streams,
                                                cfg->coupledStreams, cfg->mapping, &error);
    if (!s.decoder_ || error != OPUS_OK) return -1;
    s.samples_ = cfg->samplesPerFrame;
    s.channels_ = cfg->channelCount;
    std::lock_guard lock(s.lock_);
    s.metrics_.audioChannels = cfg->channelCount;
    s.setupFailure_ = 0;
    return 0;
  };
  audio.decodeAndPlaySample = [](char* data, int length) {
    auto& s = *active.load();
    if (!s.decoder_ || length < 0) return;
    const int decoded = opus_multistream_decode(s.decoder_, reinterpret_cast<const uint8_t*>(data), length,
                                               s.pcm_.data(), s.samples_, 0);
    if (decoded > 0 && decoded <= s.samples_)
      s.sink_->samples(s.pcm_.data(), size_t(decoded) * s.channels_);
  };
  audio.cleanup = [] {
    auto& s = *active.load();
    if (s.decoder_) opus_multistream_decoder_destroy(s.decoder_);
    s.decoder_ = nullptr;
    s.pcm_.clear();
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
  listener.rumble = [](unsigned short seat, unsigned short low, unsigned short high) {
    auto& s = *active.load();
    std::lock_guard life(s.life_);
    if (seat < s.seatCount_ && !s.cancelled_) s.feedback_[seat].rumble(0, low, high);
  };
  listener.rumbleTriggers = [](uint16_t seat, uint16_t left, uint16_t right) {
    auto& s = *active.load();
    std::lock_guard life(s.life_);
    if (seat < s.seatCount_ && !s.cancelled_) s.feedback_[seat].rumble(1, left, right);
  };
  listener.setMotionEventState = [](uint16_t seat, uint8_t type, uint16_t hz) {
    auto& s = *active.load();
    std::lock_guard life(s.life_);
    if (seat < s.seatCount_ && s.motionController_ && !s.cancelled_ &&
        (type == LI_MOTION_TYPE_ACCEL || type == LI_MOTION_TYPE_GYRO))
      s.feedback_[seat].motionRate(type == LI_MOTION_TYPE_ACCEL ? 0 : 1, hz);
  };

  active = this;
  int result = LiStartConnection(&host, &config, &listener, &video, &audio, this, 0, this, 0);
  if (result != 0 && setupFailure_) result = setupFailure_;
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
  controllerFeedbackEnabled(false);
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
  for (auto& state : feedback_) state.ownership(false);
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

void Transport::padSeat(unsigned seat, const std::array<int16_t, 6>& input, uint32_t buttons) {
  std::lock_guard life(life_);
  if (!started_ || cancelled_ || seat >= seatCount_) return;
  auto axes = input;
  mappings_[seat].apply(axes, buttons);
  constexpr int mapping[] = {
      A_FLAG, B_FLAG, X_FLAG, Y_FLAG, BACK_FLAG, SPECIAL_FLAG, PLAY_FLAG, LS_CLK_FLAG, RS_CLK_FLAG,
      LB_FLAG, RB_FLAG, UP_FLAG, DOWN_FLAG, LEFT_FLAG, RIGHT_FLAG,
  };
  int flags = 0;
  for (unsigned i = 0; i < std::size(mapping); ++i) if (buttons & (1u << i)) flags |= mapping[i];
  if (!(arrived_ & (1u << seat))) {
    const uint16_t caps = LI_CCAP_ANALOG_TRIGGERS | LI_CCAP_RUMBLE | LI_CCAP_TRIGGER_RUMBLE |
        (motionController_ ? LI_CCAP_ACCEL | LI_CCAP_GYRO : 0);
    int supported = 0;
    for (const auto flag : mapping) supported |= flag;
    LiSendControllerArrivalEvent(seat, (1u << seatCount_) - 1,
                                 motionController_ ? LI_CTYPE_PS : LI_CTYPE_XBOX, supported, caps);
    arrived_ |= 1u << seat;
  }
  const auto trigger = [&](unsigned i) { return std::clamp(int(axes[i]), 0, 32767) * 255 / 32767; };
  LiSendMultiControllerEvent(seat, (1u << seatCount_) - 1, flags, trigger(4), trigger(5),
                             axes[0], -std::max<int>(axes[1], -32767), axes[2], -std::max<int>(axes[3], -32767));
}
void Transport::controllerFeedbackEnabled(bool enabled) {
  std::lock_guard life(life_);
  for (auto& state : feedback_) state.ownership(enabled && !cancelled_);
}
void Transport::resetControllerFeedback(unsigned seat) {
  std::lock_guard life(life_);
  if (seat >= seatCount_) return;
  const bool enabled = feedback_[seat].enabled;
  feedback_[seat] = {};
  feedback_[seat].ownership(enabled && !cancelled_);
  arrived_ &= ~(1u << seat);
}
std::array<int64_t, 8> Transport::controllerFeedback(unsigned seat) {
  std::lock_guard life(life_);
  return seat < seatCount_ && !cancelled_ ? feedback_[seat].take() : std::array<int64_t, 8>{};
}
bool Transport::controllerMotion(unsigned seat, const std::array<double, 6>& values) {
  std::lock_guard life(life_);
  if (!started_ || cancelled_ || !motionController_ || seat >= seatCount_) return false;
  std::array<float, 6> output{};
  const auto ready = feedback_[seat].motion(values, output);
  bool sent = false;
  if (ready & 1) sent |= LiSendControllerMotionEvent(seat, LI_MOTION_TYPE_ACCEL, output[3], output[4], output[5]) == 0;
  if (ready & 2) sent |= LiSendControllerMotionEvent(seat, LI_MOTION_TYPE_GYRO, output[0], output[1], output[2]) == 0;
  return sent;
}
bool Transport::controllerMapping(unsigned seat, const std::vector<int64_t>& encoded) {
  steam::ControllerMapping mapping;
  if (!steam::ControllerMapping::decode(encoded, mapping)) return false;
  std::lock_guard life(life_);
  if (seat >= mappings_.size() || cancelled_) return false;
  mappings_[seat] = mapping;
  return true;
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
