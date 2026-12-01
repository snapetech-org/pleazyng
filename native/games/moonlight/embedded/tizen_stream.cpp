// SPDX-License-Identifier: GPL-3.0-or-later
#include "tizen_stream.h"
#include "matroska.h"
#include "steam_h26x.h"
#include "steam_input.h"
#include "transport.h"

#include <algorithm>
#include <cstring>
#include <deque>
#include <thread>

namespace {
using namespace plezy;
using Clock = std::chrono::steady_clock;
using moonlight::matroska::Bytes;

class Stream final : public steam::Sink {
 public:
  bool video(int codec, int width, int height, const uint8_t* extra, size_t length) override {
    std::lock_guard lock(mutex_);
    width_ = width;
    height_ = height;
    return parser_.configure(codec, extra, length);
  }

  bool frame(const uint8_t* data, size_t length, uint32_t id, bool key) override {
    std::lock_guard lock(mutex_);
    if (closed_) return false;
    Bytes payload;
    bool changed = false;
    if (!parser_.accessUnit(data, length, payload, changed) || !parser_.ready() || payload.empty()) return false;
    if (!initialized_) {
      if (!key) return false;
      const auto& params = parser_.parameters();
      append(moonlight::matroska::header(width_, height_, params[0], params[1]));
      initialized_ = true;
      start_ = Clock::now();
    }
    if (queued_ + payload.size() > kMaxBytes || (needsKey_ && !key)) {
      needsKey_ = true;
      return false;
    }
    needsKey_ = false;
    if (changed && key) {
      Bytes config;
      const auto& params = parser_.parameters();
      for (auto index : {0, 1}) {
        const auto n = uint32_t(params[index].size());
        moonlight::matroska::append(config, {uint8_t(n >> 24), uint8_t(n >> 16), uint8_t(n >> 8), uint8_t(n)});
        moonlight::matroska::append(config, params[index]);
      }
      moonlight::matroska::append(config, payload);
      payload = std::move(config);
    }
    lastVideo_ = id;
    append(moonlight::matroska::packet(ms(), 1, key, payload));
    return true;
  }

  bool audio(int channels, int rate) override { return channels == 2 && rate == 48000; }

  void samples(const int16_t* pcm, size_t count) override {
    std::lock_guard lock(mutex_);
    if (closed_ || !initialized_ || queued_ > kMaxBytes / 2 || count > 11520) return;
    Bytes data;
    data.reserve(count * 2);
    for (size_t i = 0; i < count; ++i) {
      const auto sample = uint16_t(pcm[i]);
      data.push_back(uint8_t(sample));
      data.push_back(uint8_t(sample >> 8));
    }
    append(moonlight::matroska::packet(ms(), 2, true, data));
  }

  void close() {
    std::lock_guard lock(mutex_);
    closed_ = true;
    ready_.notify_all();
  }

  int64_t read(char* buffer, uint64_t length) {
    if (!length) return 0;
    std::unique_lock lock(mutex_);
    ready_.wait(lock, [&] { return closed_ || !queue_.empty(); });
    if (closed_ || queue_.empty()) return 0;
    const auto& first = queue_.front();
    const auto count = size_t(std::min<uint64_t>(length, first.size() - offset_));
    std::memcpy(buffer, first.data() + offset_, count);
    queued_ -= count;
    offset_ += count;
    if (offset_ == first.size()) {
      queue_.pop_front();
      offset_ = 0;
    }
    return int64_t(count);
  }

  uint32_t lastVideo() {
    std::lock_guard lock(mutex_);
    return lastVideo_;
  }

 private:
  uint64_t ms() const { return std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - start_).count(); }
  void append(Bytes bytes) {
    queued_ += bytes.size();
    queue_.push_back(std::move(bytes));
    ready_.notify_one();
  }
  static constexpr size_t kMaxBytes = 4 * 1024 * 1024;
  std::mutex mutex_;
  std::condition_variable ready_;
  steam::H26xParser parser_;
  std::deque<Bytes> queue_;
  size_t queued_ = 0, offset_ = 0;
  Clock::time_point start_;
  uint32_t lastVideo_ = 0;
  int width_ = 0, height_ = 0;
  bool initialized_ = false, closed_ = false, needsKey_ = false;
};
}

struct pz_game_stream {
  moonlight::Transport transport;
  steam::BasicInputState<moonlight::Transport> input{1};
  std::shared_ptr<Stream> stream = std::make_shared<Stream>();
  std::atomic<int> state = 0;
  uint32_t presented = 0;
  std::thread thread;

  ~pz_game_stream() {
    pz_game_stream_cancel(this);
    if (thread.joinable()) thread.join();
  }
};

extern "C" {
int pz_game_stream_version() { return 1; }

pz_game_stream* pz_game_stream_start(const pz_game_stream_launch* arg) {
  if (!arg || !arg->address || !arg->version || !arg->gfe_version || !arg->rtsp) return nullptr;
  try {
    auto result = std::make_unique<pz_game_stream>();
    moonlight::Launch launch;
    launch.address = arg->address;
    launch.version = arg->version;
    launch.gfeVersion = arg->gfe_version;
    launch.rtsp = arg->rtsp;
    launch.serverCodecs = arg->server_codecs;
    launch.options.width = arg->width;
    launch.options.height = arg->height;
    launch.options.fps = arg->fps;
    launch.options.bitrateKbps = arg->bitrate;
    std::copy_n(arg->key, 16, launch.key.data());
    std::copy_n(arg->iv, 4, launch.iv.data());
    auto* session = result.get();
    session->thread = std::thread([session, launch] {
      int status = -1;
      try { status = session->transport.run(launch, session->stream); } catch (...) {}
      session->stream->close();
      session->state = status == -2 || status == 0 ? 2 : -1;
    });
    return result.release();
  } catch (...) { return nullptr; }
}

void pz_game_stream_cancel(pz_game_stream* session) {
  session->stream->close();
  session->transport.cancel();
}
void pz_game_stream_stop(pz_game_stream* session) { delete session; }
int pz_game_stream_state(pz_game_stream* session) { return session->state; }
int64_t pz_game_stream_read(pz_game_stream* session, char* data, uint64_t len) {
  return session->stream->read(data, len);
}
void pz_game_stream_presented(pz_game_stream* session) {
  auto id = session->stream->lastVideo();
  if (id == 0 || id == session->presented) return;
  session->presented = id;
  session->transport.frameComplete(id, true);
  int connecting = 0;
  session->state.compare_exchange_strong(connecting, 1);
}
void pz_game_stream_input(pz_game_stream* s, int enabled) { s->input.enabled(s->transport, enabled != 0); }
void pz_game_stream_key(pz_game_stream* s, int usage, int down) { s->input.hidKey(s->transport, usage, down != 0); }
void pz_game_stream_button(pz_game_stream* s, const char* name, int down) {
  s->input.button(s->transport, 0, name, down != 0);
}
void pz_game_stream_axis(pz_game_stream* s, const char* name, double value) {
  s->input.axis(s->transport, 0, name, value);
}
void pz_game_stream_mouse(pz_game_stream* s, double x, double y, int button, int down) {
  if (button < 0) s->input.releasePointer(s->transport);
  else s->input.mouse(s->transport, x, y, button, down != 0);
}
void pz_game_stream_wheel(pz_game_stream* s, int direction) { s->input.wheel(s->transport, direction); }
}
