// SPDX-License-Identifier: GPL-3.0-or-later
#include "game_plane.h"

#include <NDL/NDL_directmedia.h>
#include <alsa/asoundlib.h>
#include <dlfcn.h>

#include <chrono>
#include <cstdlib>

namespace plezy::webos {
namespace {
using Clock = std::chrono::steady_clock;
constexpr size_t kMaxFrameBytes = 4 * 1024 * 1024;
constexpr size_t kVideoQueue = 4;
constexpr size_t kAudioSamples = 4800 * 2; // 100 ms of stereo audio.

class DirectVideo {
 public:
  DirectVideo() : handle_(dlopen("libNDL_directmedia.so.1", RTLD_NOW | RTLD_LOCAL)) {
    if (!handle_) return;
    initialize_ = symbol<bool (*)()>("NDL_DirectMedia_DL_Initialize");
    setWindow_ = symbol<decltype(setWindow_)>("NDL_DirectMediaSetWindowId");
    init_ = symbol<decltype(init_)>("NDL_DirectMediaInit");
    state_ = symbol<decltype(state_)>("NDL_DirectMediaSetAppState");
    load_ = symbol<decltype(load_)>("NDL_DirectMediaLoad");
    unload_ = symbol<decltype(unload_)>("NDL_DirectMediaUnload");
    quit_ = symbol<decltype(quit_)>("NDL_DirectMediaQuit");
    play_ = symbol<decltype(play_)>("NDL_DirectVideoPlay");
    area_ = symbol<decltype(area_)>("NDL_DirectVideoSetArea");
    flush_ = symbol<decltype(flush_)>("NDL_DirectVideoFlushRenderBuffer");
  }
  ~DirectVideo() {
    if (loaded_) unload_();
    if (haveSharedLease_) releaseShared_();
    if (initialized_) quit_();
    if (mpv_) dlclose(mpv_);
    if (handle_) dlclose(handle_);
  }
  bool available() const {
    return initialize_ && setWindow_ && init_ && state_ && load_ && unload_ && quit_ && play_ && area_ && flush_;
  }
  bool open(const std::string& window, int width, int height) {
    if (!available()) return false;
    mpv_ = dlopen("libpleazyng_tv_mpv.so", RTLD_NOW | RTLD_LOCAL);
    auto acquireShared = mpv_ ? reinterpret_cast<int (*)(const char*)>(dlsym(mpv_, "mpv_pleazyng_ndl_acquire")) : nullptr;
    releaseShared_ = mpv_ ? reinterpret_cast<void (*)()>(dlsym(mpv_, "mpv_pleazyng_ndl_release")) : nullptr;
    if (acquireShared && releaseShared_) {
      haveSharedLease_ = acquireShared(window.c_str()) == 1;
      if (!haveSharedLease_) return false;
    } else {
      const char* app = getenv("APPID");
      if (!initialize_() || setWindow_(window.c_str()) || init_(app && *app ? app : "org.snapetech.pleazyng"))
        return false;
      initialized_ = true;
      if (state_(NDL_DIRECTMEDIA_APP_STATE_FOREGROUND)) return false;
    }
    NDL_DIRECTMEDIA_DATA_INFO_T media{};
    media.videoDataInfo.source = NDL_DIRECTVIDEO_SRC_TYPE_H264;
    media.videoDataInfo.width = width;
    media.videoDataInfo.height = height;
    if (load_(&media, [](int, long long, const char*) {})) return false;
    loaded_ = true;
    return area_(0, 0, width, height) == 0;
  }
  bool present(std::vector<uint8_t>& bytes, long long time) {
    return play_(bytes.data(), bytes.size(), time) == 0;
  }
  void flush() { if (loaded_) flush_(); }

 private:
  template <typename Fn>
  Fn symbol(const char* name) { return reinterpret_cast<Fn>(dlsym(handle_, name)); }

  void* handle_;
  void* mpv_ = nullptr;
  bool haveSharedLease_ = false;
  void (*releaseShared_)() = nullptr;
  bool initialized_ = false, loaded_ = false;
  bool (*initialize_)() = nullptr;
  decltype(&NDL_DirectMediaSetWindowId) setWindow_ = nullptr;
  decltype(&NDL_DirectMediaInit) init_ = nullptr;
  decltype(&NDL_DirectMediaSetAppState) state_ = nullptr;
  decltype(&NDL_DirectMediaLoad) load_ = nullptr;
  decltype(&NDL_DirectMediaUnload) unload_ = nullptr;
  decltype(&NDL_DirectMediaQuit) quit_ = nullptr;
  decltype(&NDL_DirectVideoPlay) play_ = nullptr;
  decltype(&NDL_DirectVideoSetArea) area_ = nullptr;
  decltype(&NDL_DirectVideoFlushRenderBuffer) flush_ = nullptr;
};

class AudioOutput {
 public:
  ~AudioOutput() { if (pcm_) snd_pcm_close(pcm_); }
  bool open() {
    if (snd_pcm_open(&pcm_, "default", SND_PCM_STREAM_PLAYBACK, SND_PCM_NONBLOCK) < 0) return false;
    return snd_pcm_set_params(pcm_, SND_PCM_FORMAT_S16_LE, SND_PCM_ACCESS_RW_INTERLEAVED,
                              2, 48000, 1, 40000) >= 0;
  }
  void mute() {
    if (pcm_) {
      snd_pcm_drop(pcm_);
      snd_pcm_prepare(pcm_);
    }
  }
  void write(const std::vector<int16_t>& samples) {
    auto result = snd_pcm_writei(pcm_, samples.data(), samples.size() / 2);
    if (result == -EPIPE) snd_pcm_prepare(pcm_);
  }

 private:
  snd_pcm_t* pcm_ = nullptr;
};
}  // namespace

GamePlane::GamePlane(std::string window, FrameDone done)
    : window_(std::move(window)), done_(std::move(done)), renderer_(&GamePlane::render, this) {}
GamePlane::~GamePlane() { stop(); }
void GamePlane::stop() {
  {
    std::lock_guard lock(mutex_);
    stopping_ = true;
    ready_.notify_one();
  }
  if (renderer_.joinable()) renderer_.join();
}
bool GamePlane::available() { return DirectVideo().available(); }

bool GamePlane::video(int codec, int width, int height, const uint8_t* extra, size_t size) {
  if (codec != IHS_StreamVideoCodecH264 || width < 16 || height < 16 || width > 1920 || height > 1080) return false;
  std::lock_guard lock(mutex_);
  if (failed_ || (width_ && (width_ != width || height_ != height))) return false;
  haveKey_ = false;
  width_ = width;
  height_ = height;
  return parser_.configure(codec, extra, size);
}

bool GamePlane::frame(const uint8_t* bytes, size_t size, uint32_t id, bool key) {
  if (!bytes || !size || size > kMaxFrameBytes) return false;
  std::lock_guard lock(mutex_);
  if (failed_ || !width_) return false;
  if (frames_.size() >= kVideoQueue) {
    haveKey_ = false;
    return false;
  }
  if (!key && !haveKey_) return false;
  std::vector<uint8_t> frame;
  if (!parser_.annexB(bytes, size, frame) || frame.size() > kMaxFrameBytes) {
    haveKey_ = false;
    return false;
  }
  haveKey_ = true;
  frames_.push_back({std::move(frame), id, key});
  ready_.notify_one();
  return true;
}

bool GamePlane::audio(int channels, int rate) {
  if (channels != 2 || rate != 48000) return false;
  std::lock_guard lock(mutex_);
  audioReady_ = true;
  return true;
}

void GamePlane::samples(const int16_t* pcm, size_t count) {
  std::lock_guard lock(mutex_);
  if (!pcm || !audible_ || count > kAudioSamples || count % 2) return;
  if (audio_.size() + count > kAudioSamples) audio_.clear();
  audio_.insert(audio_.end(), pcm, pcm + count);
  ready_.notify_one();
}

void GamePlane::audible(bool enabled) {
  std::lock_guard lock(mutex_);
  audible_ = enabled;
  if (!enabled) audio_.clear();
  ready_.notify_one();
}

void GamePlane::render() {
  DirectVideo video;
  AudioOutput audio;
  const auto start = Clock::now();
  bool videoOpen = false, audioOpen = false, wasAudible = false, needKey = false;
  long long lastPts = -1;
  for (;;) {
    std::vector<Packet> packets;
    std::vector<int16_t> samples;
    int width = 0, height = 0;
    bool audible = false, configureAudio = false, stopping = false;
    {
      std::unique_lock lock(mutex_);
      ready_.wait(lock, [&] {
        return stopping_ || !frames_.empty() || !audio_.empty() || wasAudible != audible_;
      });
      packets.swap(frames_);
      samples.swap(audio_);
      width = width_;
      height = height_;
      audible = audible_;
      configureAudio = audioReady_;
      stopping = stopping_;
    }
    if (stopping) return;
    if (audible && configureAudio && !audioOpen) {
      audioOpen = audio.open();
      if (!audioOpen) {
        failed_ = true;
        return;
      }
    }
    if (!audible && wasAudible && audioOpen) audio.mute();
    wasAudible = audible;
    if (audible && audioOpen && !samples.empty()) audio.write(samples);
    for (auto& packet : packets) {
      if (!videoOpen) {
        videoOpen = video.open(window_, width, height);
        if (!videoOpen) {
          failed_ = true;
          return;
        }
      }
      if (needKey && !packet.key) {
        done_(packet.id, false);
        continue;
      }
      if (needKey) video.flush();
      const auto elapsed = std::chrono::duration_cast<std::chrono::microseconds>(Clock::now() - start).count();
      lastPts = std::max(lastPts + 1, static_cast<long long>(elapsed));
      const bool shown = video.present(packet.bytes, lastPts);
      needKey = !shown;
      done_(packet.id, shown);
    }
  }
}
}  // namespace plezy::webos
