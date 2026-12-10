// SPDX-License-Identifier: GPL-3.0-or-later
#ifndef PLEAZYNG_TIZEN_GAME_STREAM_H
#define PLEAZYNG_TIZEN_GAME_STREAM_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

#define PZ_GAME_STREAM_API __attribute__((visibility("default")))
typedef struct pz_game_stream pz_game_stream;
typedef struct pz_steam_pair pz_steam_pair;
typedef struct {
  const char* address;
  uint64_t id;
  uint16_t port, relay[6];
} pz_steam_host;
typedef struct {
  uint64_t device, user;
  uint8_t key[32];
} pz_steam_trust;
typedef struct {
  pz_steam_host host;
  pz_steam_trust trust;
  uint64_t game;
  int width, height, fps, bitrate, controllers, input_only, motion, hevc, audio_channels;
  int pyrowave;
  int hdr10;
  void* display;
  void* surface;
} pz_steam_launch;
typedef struct {
  const char *address, *version, *gfe_version, *rtsp;
  int server_codecs, width, height, fps, bitrate;
  uint8_t key[16], iv[4];
  int controllers, audio_channels, motion, hevc, av1, hdr10;
  void* display;
  void* surface;
} pz_game_stream_launch;

PZ_GAME_STREAM_API int pz_game_stream_version(void);
PZ_GAME_STREAM_API int pz_game_stream_hdr_available(int width, int height, void* display, void* surface);
PZ_GAME_STREAM_API int pz_game_stream_native_plane(pz_game_stream* session);
PZ_GAME_STREAM_API void pz_game_stream_resize_plane(pz_game_stream* session, int width, int height);
PZ_GAME_STREAM_API int pz_game_stream_microphone_available(void);
PZ_GAME_STREAM_API int pz_game_stream_microphone_state(pz_game_stream*);
PZ_GAME_STREAM_API int pz_game_stream_microphone_enable(pz_game_stream*, int enabled);
PZ_GAME_STREAM_API pz_game_stream* pz_game_stream_start(const pz_game_stream_launch*);
PZ_GAME_STREAM_API pz_game_stream* pz_game_stream_start_steam(const pz_steam_launch*);
PZ_GAME_STREAM_API pz_steam_pair* pz_game_stream_pair(const pz_steam_host*, const char* pin);
PZ_GAME_STREAM_API int pz_game_stream_pair_result(pz_steam_pair*, pz_steam_trust*);
PZ_GAME_STREAM_API void pz_game_stream_pair_cancel(pz_steam_pair*);
PZ_GAME_STREAM_API void pz_game_stream_pair_destroy(pz_steam_pair*);
PZ_GAME_STREAM_API void pz_game_stream_stop(pz_game_stream*);
PZ_GAME_STREAM_API int pz_game_stream_state(pz_game_stream*);
PZ_GAME_STREAM_API int64_t pz_game_stream_read(pz_game_stream*, char*, uint64_t);
PZ_GAME_STREAM_API void pz_game_stream_cancel(pz_game_stream*);
PZ_GAME_STREAM_API void pz_game_stream_presented(pz_game_stream*, int64_t ms);
PZ_GAME_STREAM_API const char* pz_game_stream_error(pz_game_stream*);
PZ_GAME_STREAM_API void pz_game_stream_metrics(pz_game_stream*, void*, void (*field)(void*, const char*, uint64_t));
PZ_GAME_STREAM_API void pz_game_stream_input(pz_game_stream*, int);
PZ_GAME_STREAM_API void pz_game_stream_key(pz_game_stream*, int, int);
PZ_GAME_STREAM_API void pz_game_stream_button(pz_game_stream*, int64_t device, const char*, int, int assistance);
PZ_GAME_STREAM_API void pz_game_stream_axis(pz_game_stream*, int64_t device, const char*, double, int assistance);
PZ_GAME_STREAM_API void pz_game_stream_reset(pz_game_stream*);
PZ_GAME_STREAM_API void pz_game_stream_disconnect_pad(pz_game_stream*, int64_t device, int assistance);
PZ_GAME_STREAM_API int pz_game_stream_mapping(pz_game_stream*, unsigned seat, const int64_t*, size_t count);
PZ_GAME_STREAM_API size_t pz_game_stream_feedback(pz_game_stream*, int64_t (*rows)[9], size_t count);
PZ_GAME_STREAM_API int pz_game_stream_motion(pz_game_stream*, int64_t device, const double* values);
PZ_GAME_STREAM_API int pz_game_stream_text(pz_game_stream*, const char*, size_t size);
PZ_GAME_STREAM_API void pz_game_stream_mouse(pz_game_stream*, double, double, int, int);
PZ_GAME_STREAM_API void pz_game_stream_wheel(pz_game_stream*, int);

#ifdef __cplusplus
}
#endif
#endif
