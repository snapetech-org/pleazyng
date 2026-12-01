// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "steam_runtime.h"

#include <cerrno>
#include <dlfcn.h>
#include <thread>

namespace plezy::steam {
// The TV firmware owns the default input route and may deny capture. Resolve
// ALSA at runtime so the receiver also works on firmware with no capture API.
class AlsaMicrophone {
  struct Pcm;
  struct Api {
    void* lib = dlopen("libasound.so.2", RTLD_NOW | RTLD_LOCAL);
    template <typename T> T symbol(const char* name) {
      return lib ? reinterpret_cast<T>(dlsym(lib, name)) : nullptr;
    }
    int (*open)(Pcm**, const char*, int, int) = symbol<decltype(open)>("snd_pcm_open");
    int (*close)(Pcm*) = symbol<decltype(close)>("snd_pcm_close");
    int (*params)(Pcm*, int, int, unsigned, unsigned, int, unsigned) =
        symbol<decltype(params)>("snd_pcm_set_params");
    long (*read)(Pcm*, void*, unsigned long) = symbol<decltype(read)>("snd_pcm_readi");
    int (*wait)(Pcm*, int) = symbol<decltype(wait)>("snd_pcm_wait");
    int (*recover)(Pcm*, int, int) = symbol<decltype(recover)>("snd_pcm_recover");
    bool available() const { return open && close && params && read && wait && recover; }
    ~Api() { if (lib) dlclose(lib); }
  };
  static const Api& api() { static const Api instance; return instance; }
  static constexpr int capture = 1, nonblocking = 1, s16le = 2, interleaved = 3;

 public:
  explicit AlsaMicrophone(Runtime& runtime) : runtime_(runtime) {}
  AlsaMicrophone(const AlsaMicrophone&) = delete;
  AlsaMicrophone& operator=(const AlsaMicrophone&) = delete;
  ~AlsaMicrophone() {
    mute();
    if (worker_.joinable()) worker_.join();
  }

  static bool available() { return api().available(); }
  int state() { return available() ? runtime_.microphoneState() : 0; }
  void mute() { runtime_.muteMicrophone(); }
  bool start() {
    if (!available() || !finished_) return false;
    if (worker_.joinable()) worker_.join();
    const auto lease = runtime_.beginMicrophone();
    if (!lease) return false;
    finished_ = false;
    try {
      worker_ = std::thread(&AlsaMicrophone::capturePcm, this, lease);
      return true;
    } catch (...) {
      runtime_.finishMicrophone(lease.epoch);
      finished_ = true;
      return false;
    }
  }

 private:
  void capturePcm(MicrophoneLease lease) {
    Pcm* source = nullptr;
    std::array<int16_t, 960> samples{};
    const auto clear = [&] {
      volatile int16_t* pcm = samples.data();
      for (size_t i = 0; i < samples.size(); ++i) pcm[i] = 0;
    };
    const auto& alsa = api();
    if (runtime_.microphoneCurrent(lease.epoch) &&
        alsa.open(&source, "default", capture, nonblocking) >= 0 &&
        alsa.params(source, s16le, interleaved, lease.channels, lease.rate, 1, 40000) >= 0) {
      unsigned recoveries = 0;
      while (runtime_.microphoneCurrent(lease.epoch)) {
        const auto result = alsa.read(source, samples.data(), lease.rate / 100);
        if (result > 0) {
          if (size_t(result) > samples.size() / lease.channels ||
              !runtime_.microphonePcm(lease.epoch, samples.data(), size_t(result) * lease.channels)) break;
          clear();
          recoveries = 0;
        } else if (result == -EAGAIN || result == 0) {
          if (alsa.wait(source, 40) < 0 && ++recoveries >= 3) break;
        } else if (++recoveries >= 3 || alsa.recover(source, static_cast<int>(result), 1) < 0) {
          break;
        }
      }
    }
    if (source) alsa.close(source);
    clear();
    runtime_.finishMicrophone(lease.epoch);
    finished_ = true;
  }

  Runtime& runtime_;
  std::atomic<bool> finished_{true};
  std::thread worker_;
};
}
