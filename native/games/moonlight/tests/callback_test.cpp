// SPDX-License-Identifier: GPL-3.0-or-later
#include "transport.h"
#include "Limelight.h"

#include <cassert>
#include <cmath>
#include <future>
#include <thread>

namespace {
struct Harness {
  STREAM_CONFIGURATION config{};
  CONNECTION_LISTENER_CALLBACKS listener{};
  AUDIO_RENDERER_CALLBACKS audio{};
  bool malformedAudio = false, stopped = false;
  int malformedVideo = 0;
  int arrivals = 0, seats = 0, mask = 0, buttons = 0, motion = 0;
  uint16_t capabilities = 0;
  float gyroX = 0;
} *current;

struct Sink final : plezy::steam::Sink {
  explicit Sink(plezy::moonlight::Transport& transport) : transport(transport) {}
  plezy::moonlight::Transport& transport;
  bool rejectVideo = false, rejectAudio = false;
  int codec = 0, channels = 0;
  size_t sampleCount = 0;
  bool video(int value, int width, int height, const uint8_t*, size_t) override {
    assert(width == 3840 && height == 2160);
    codec = value;
    return !rejectVideo;
  }
  bool frame(const uint8_t* bytes, size_t count, uint32_t id, bool key) override {
    assert(key && count == 4 && bytes[0] == 1 && bytes[3] == 4);
    transport.frameComplete(id, true);
    return true;
  }
  bool audio(int count, int rate) override {
    assert(rate == 48000);
    channels = count;
    return !rejectAudio;
  }
  void samples(const int16_t* pcm, size_t count) override {
    assert(pcm && count == 480 * 8);
    sampleCount = count;
  }
};
}

// Exercise the real transport callbacks without a running Sunshine host. This
// target replaces only the network-facing Moonlight API; Opus decoding is real.
extern "C" {
int LiStartConnection(PSERVER_INFORMATION, PSTREAM_CONFIGURATION config, PCONNECTION_LISTENER_CALLBACKS listener,
    PDECODER_RENDERER_CALLBACKS video, PAUDIO_RENDERER_CALLBACKS audio, void* videoContext, int videoFlags,
    void* audioContext, int audioFlags) {
  current->config = *config;
  current->listener = *listener;
  current->audio = *audio;
  if (video->setup(VIDEO_FORMAT_H265_MAIN10, config->width, config->height, config->fps, videoContext, videoFlags))
    return -101;
  OPUS_MULTISTREAM_CONFIGURATION opus{};
  opus.sampleRate = 48000;
  opus.channelCount = 8;
  opus.streams = 5;
  opus.coupledStreams = 3;
  opus.samplesPerFrame = 480;
  for (int i = 0; i < 8; ++i) opus.mapping[i] = static_cast<unsigned char>(i);
  if (current->malformedAudio) opus.mapping[7] = 0;
  if (audio->init(config->audioConfiguration, &opus, audioContext, audioFlags)) return -102;
  audio->decodeAndPlaySample(nullptr, 0);  // Real Opus packet-loss concealment.
  char first[] = {1, 2}, second[] = {3, 4};
  LENTRY tail{nullptr, second, 2, 0}, head{&tail, first, 2, 0};
  DECODE_UNIT unit{};
  unit.frameType = FRAME_TYPE_IDR;
  unit.fullLength = 4;
  unit.bufferList = &head;
  assert(video->submitDecodeUnit(&unit) == DR_OK);
  if (current->malformedVideo == 1) {
    LENTRY oversized{nullptr, first, 5, 0};
    unit.frameType = FRAME_TYPE_IDR;
    unit.bufferList = &oversized;
    assert(video->submitDecodeUnit(&unit) == DR_NEED_IDR);
  } else if (current->malformedVideo == 2) {
    unit.frameType = FRAME_TYPE_IDR;
    unit.bufferList = nullptr;
    assert(video->submitDecodeUnit(&unit) == DR_NEED_IDR);
  } else if (current->malformedVideo == 3) {
    unit.frameType = FRAME_TYPE_IDR;
    unit.fullLength = 0;
    assert(video->submitDecodeUnit(&unit) == DR_NEED_IDR);
  } else if (current->malformedVideo == 4) {
    unit.frameType = FRAME_TYPE_IDR;
    unit.fullLength = 16 * 1024 * 1024 + 1;
    assert(video->submitDecodeUnit(&unit) == DR_NEED_IDR);
  } else if (current->malformedVideo == 5) {
    assert(video->submitDecodeUnit(nullptr) == DR_NEED_IDR);
  }
  if (current->malformedVideo) {
    unit.frameType = 0;  // A delta frame must remain blocked after a malformed unit.
    unit.fullLength = 4;
    unit.bufferList = &head;
    assert(video->submitDecodeUnit(&unit) == DR_NEED_IDR);
    unit.frameType = FRAME_TYPE_IDR;
    assert(video->submitDecodeUnit(&unit) == DR_OK);
  }
  return 0;
}
void LiStopConnection() { current->audio.cleanup(); current->stopped = true; }
void LiInterruptConnection() {}
int LiSendControllerArrivalEvent(uint8_t seat, uint16_t mask, uint8_t type, uint32_t, uint16_t capabilities) {
  assert(type == LI_CTYPE_PS);
  ++current->arrivals;
  current->seats |= 1 << seat;
  current->mask = mask;
  current->capabilities = capabilities;
  return 0;
}
int LiSendMultiControllerEvent(short, short, int buttons, unsigned char, unsigned char, short, short, short, short) {
  current->buttons = buttons;
  return 0;
}
int LiSendControllerMotionEvent(uint8_t seat, uint8_t type, float x, float, float) {
  assert(seat == 3);
  current->motion |= 1 << type;
  if (type == LI_MOTION_TYPE_GYRO) current->gyroX = x;
  return 0;
}
int LiSendKeyboardEvent(short, char, char) { return 0; }
int LiSendMousePositionEvent(short, short, short, short) { return 0; }
int LiSendMouseButtonEvent(char, int) { return 0; }
int LiSendScrollEvent(signed char) { return 0; }
int LiSendHScrollEvent(signed char) { return 0; }
int LiSendUtf8TextEvent(const char*, unsigned int) { return 0; }
}

int main() {
  using namespace plezy;
  moonlight::Launch launch;
  launch.address = "127.0.0.1";
  launch.version = "7.1.431.-1";
  launch.rtsp = "rtsp://127.0.0.1:48010";
  launch.serverCodecs = SCM_H264 | SCM_HEVC | SCM_HEVC_MAIN10 | SCM_AV1_MAIN8;
  launch.hevc = true;
  launch.options.width = 3840;
  launch.options.height = 2160;
  launch.options.fps = 120;
  launch.options.bitrateKbps = 80000;
  launch.options.controllerCount = 4;
  launch.options.audioChannels = 8;
  launch.options.motionController = true;
  launch.options.hevcHdr10 = launch.options.av1 = true;

  Harness harness;
  current = &harness;
  moonlight::Transport transport;
  auto sink = std::make_shared<Sink>(transport);
  auto result = std::async(std::launch::async, [&] { return transport.run(launch, sink); });
  const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(2);
  while (!transport.connected() && std::chrono::steady_clock::now() < deadline) std::this_thread::yield();
  assert(transport.connected());
  assert(harness.config.width == 3840 && harness.config.height == 2160 && harness.config.fps == 120);
  assert(harness.config.bitrate == 80000 && harness.config.clientRefreshRateX100 == 12000);
  assert(harness.config.audioConfiguration == AUDIO_CONFIGURATION_71_SURROUND);
  assert(harness.config.colorSpace == COLORSPACE_REC_2020);
  assert(harness.config.supportedVideoFormats & VIDEO_FORMAT_H265_MAIN10);
  assert(!(harness.config.supportedVideoFormats & VIDEO_FORMAT_AV1_MAIN8));
  assert(sink->codec == IHS_StreamVideoCodecHEVC && sink->channels == 8 && sink->sampleCount == 3840);
  assert(transport.metrics().presentedFrames == 1 && transport.metrics().audioChannels == 8);
  transport.controllerFeedbackEnabled(true);
  for (unsigned seat = 0; seat < 4; ++seat) transport.padSeat(seat, {}, 1);
  assert(harness.arrivals == 4 && harness.seats == 15 && harness.mask == 15 && harness.buttons == A_FLAG);
  assert(harness.capabilities & LI_CCAP_GYRO);
  harness.listener.rumble(3, 1000, 2000);
  harness.listener.rumbleTriggers(3, 3000, 4000);
  harness.listener.setMotionEventState(3, LI_MOTION_TYPE_GYRO, 100);
  harness.listener.setMotionEventState(3, LI_MOTION_TYPE_ACCEL, 100);
  const auto feedback = transport.controllerFeedback(3);
  assert(feedback[1] == 1000 && feedback[2] == 2000 && feedback[4] == 3000 && feedback[5] == 4000 && feedback[7]);
  assert(transport.controllerMotion(3, {1, 0, 0, 0, 9.81, 0}));
  assert(harness.motion == ((1 << LI_MOTION_TYPE_GYRO) | (1 << LI_MOTION_TYPE_ACCEL)));
  assert(std::abs(harness.gyroX - 57.29578f) < .001f);
  transport.cancel();
  assert(result.get() == -2 && harness.stopped && !transport.connected());
  assert(transport.controllerFeedback(3) == (std::array<int64_t, 8>{}));

  for (int failure = 0; failure < 3; ++failure) {
    Harness rejected;
    current = &rejected;
    rejected.malformedAudio = failure == 2;
    moonlight::Transport candidate;
    auto receiver = std::make_shared<Sink>(candidate);
    receiver->rejectVideo = failure == 0;
    receiver->rejectAudio = failure == 1;
    assert(candidate.run(launch, receiver) == (failure == 0 ? -4 : steam::kStreamAudioSetupFailed));
    assert(candidate.metrics().codec == IHS_StreamVideoCodecHEVC && candidate.metrics().presentedFrames == 0);
    assert(!candidate.connected());
  }

  for (int malformedVideo = 1; malformedVideo <= 5; ++malformedVideo) {
    Harness malformed;
    current = &malformed;
    malformed.malformedVideo = malformedVideo;
    moonlight::Transport recovering;
    auto recoverySink = std::make_shared<Sink>(recovering);
    auto recovery = std::async(std::launch::async, [&] { return recovering.run(launch, recoverySink); });
    const auto recoveryDeadline = std::chrono::steady_clock::now() + std::chrono::seconds(2);
    while (!recovering.connected() && std::chrono::steady_clock::now() < recoveryDeadline) std::this_thread::yield();
    assert(recovering.connected());
    assert(recovering.metrics().presentedFrames == 2);
    recovering.cancel();
    assert(recovery.get() == -2 && malformed.stopped);
  }
}
