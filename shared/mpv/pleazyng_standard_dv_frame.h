#ifndef PLEAZYNG_STANDARD_DV_FRAME_H_
#define PLEAZYNG_STANDARD_DV_FRAME_H_

#include <stdint.h>

// This versioned render parameter is private to the paired Pleazyng engine.
// The caller initializes size and zeroes the rest. A successful producer
// writes version last, after rendering matching 12-bit opponent codes into
// an RGBA16 FBO. A runtime that ignores the parameter leaves version zero.
enum {
  PLEAZYNG_MPV_RENDER_PARAM_STANDARD_DV_FRAME = 0x50445,
  PLEAZYNG_STANDARD_DV_FRAME_VERSION = 1,
  PLEAZYNG_STANDARD_DV_FRAME_VERSION_2 = 2,
  PLEAZYNG_STANDARD_DV_MAX_BLOCKS = 32,
  PLEAZYNG_STANDARD_DV_MAX_BLOCK_BYTES = 32,
  PLEAZYNG_STANDARD_DV_MAX_TRIMS = 22,
  PLEAZYNG_STANDARD_DV_IPT = 1u << 0,
  PLEAZYNG_STANDARD_DV_SCENE_REFRESH = 1u << 1,
  PLEAZYNG_STANDARD_DV_ACTIVE_AREA = 1u << 2,
  PLEAZYNG_STANDARD_DV_FEL_COMPOSED = 1u << 3,
};

typedef struct pleazyng_standard_dv_frame {
  uint32_t size;
  uint32_t version;
  uint64_t sequence;
  int64_t pts_ns;
  uint32_t width;
  uint32_t height;
  uint32_t flags;
  uint32_t trim_count;
  int16_t opponent_to_rgb_q13[9];
  int16_t rgb_to_lms_q14[9];
  uint16_t source_min_pq;
  uint16_t source_max_pq;
  uint16_t source_diagonal;
  uint16_t level1[3];
  uint16_t active_area[4];  // left, right, top, bottom
  uint16_t trims[PLEAZYNG_STANDARD_DV_MAX_TRIMS][7];
} pleazyng_standard_dv_frame;

// The v2 request initializes frame.size to sizeof(pleazyng_standard_dv_frame_v2).
// The v1 prefix remains unchanged. Blocks carry expanded, big-endian wire
// fields, excluding the level and length prefix written by the carrier.
typedef struct pleazyng_standard_dv_block {
  uint8_t level;
  uint8_t length;
  uint8_t data[PLEAZYNG_STANDARD_DV_MAX_BLOCK_BYTES];
} pleazyng_standard_dv_block;

typedef struct pleazyng_standard_dv_frame_v2 {
  pleazyng_standard_dv_frame frame;
  uint32_t block_count;
  pleazyng_standard_dv_block blocks[PLEAZYNG_STANDARD_DV_MAX_BLOCKS];
} pleazyng_standard_dv_frame_v2;

#endif
