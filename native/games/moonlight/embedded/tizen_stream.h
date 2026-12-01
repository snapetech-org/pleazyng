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
typedef struct {
  const char *address, *version, *gfe_version, *rtsp;
  int server_codecs, width, height, fps, bitrate;
  uint8_t key[16], iv[4];
} pz_game_stream_launch;

PZ_GAME_STREAM_API int pz_game_stream_version(void);
PZ_GAME_STREAM_API pz_game_stream* pz_game_stream_start(const pz_game_stream_launch*);
PZ_GAME_STREAM_API void pz_game_stream_stop(pz_game_stream*);
PZ_GAME_STREAM_API int pz_game_stream_state(pz_game_stream*);
PZ_GAME_STREAM_API int64_t pz_game_stream_read(pz_game_stream*, char*, uint64_t);
PZ_GAME_STREAM_API void pz_game_stream_cancel(pz_game_stream*);
PZ_GAME_STREAM_API void pz_game_stream_presented(pz_game_stream*);
PZ_GAME_STREAM_API void pz_game_stream_input(pz_game_stream*, int);
PZ_GAME_STREAM_API void pz_game_stream_key(pz_game_stream*, int, int);
PZ_GAME_STREAM_API void pz_game_stream_button(pz_game_stream*, const char*, int);
PZ_GAME_STREAM_API void pz_game_stream_axis(pz_game_stream*, const char*, double);
PZ_GAME_STREAM_API void pz_game_stream_mouse(pz_game_stream*, double, double, int, int);
PZ_GAME_STREAM_API void pz_game_stream_wheel(pz_game_stream*, int);

#ifdef __cplusplus
}
#endif
#endif
