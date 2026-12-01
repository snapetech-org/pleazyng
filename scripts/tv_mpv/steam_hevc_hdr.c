// SPDX-License-Identifier: GPL-3.0-or-later
#include "steam_hevc_hdr.h"

#include <libavcodec/avcodec.h>
#include <libavutil/avutil.h>
#include <stdlib.h>
#include <string.h>

#define PUBLIC __attribute__((visibility("default")))

struct decoder {
  AVCodecContext* context;
  AVFrame* frame;
  AVPacket* packet;
  int width, height;
};

PUBLIC void mpv_pleazyng_hevc_hdr_close(void* opaque) {
  struct decoder* decoder = opaque;
  if (!decoder) return;
  av_packet_free(&decoder->packet);
  av_frame_free(&decoder->frame);
  avcodec_free_context(&decoder->context);
  free(decoder);
}

PUBLIC void* mpv_pleazyng_hevc_hdr_open(int width, int height) {
  if (width < 2 || height < 2 || width > 1920 || height > 1080 || (width & 1) || (height & 1)) return NULL;
  const AVCodec* codec = avcodec_find_decoder(AV_CODEC_ID_HEVC);
  if (!codec) return NULL;
  struct decoder* decoder = calloc(1, sizeof(*decoder));
  if (!decoder) return NULL;
  decoder->context = avcodec_alloc_context3(codec);
  decoder->frame = av_frame_alloc();
  decoder->packet = av_packet_alloc();
  decoder->width = width;
  decoder->height = height;
  if (decoder->context && decoder->frame && decoder->packet) {
    decoder->context->flags |= AV_CODEC_FLAG_LOW_DELAY;
    decoder->context->thread_count = 2;
    decoder->context->thread_type = FF_THREAD_SLICE;
    decoder->context->max_pixels = 1920 * 1152;  // Allow coded padding, then check the cropped picture.
    if (avcodec_open2(decoder->context, codec, NULL) == 0) return decoder;
  }
  mpv_pleazyng_hevc_hdr_close(decoder);
  return NULL;
}

PUBLIC int mpv_pleazyng_hevc_hdr_send(void* opaque, const uint8_t* data, size_t size, uint32_t id) {
  struct decoder* decoder = opaque;
  if (!data || !size || size > 8 * 1024 * 1024 || !id || av_new_packet(decoder->packet, (int)size) < 0)
    return 0;
  memcpy(decoder->packet->data, data, size);
  decoder->packet->pts = id;
  const int result = avcodec_send_packet(decoder->context, decoder->packet);
  av_packet_unref(decoder->packet);
  return result >= 0;
}

PUBLIC int mpv_pleazyng_hevc_hdr_receive(void* opaque, struct pz_hevc_hdr_picture* picture) {
  struct decoder* decoder = opaque;
  AVFrame* frame = decoder->frame;
  const int result = avcodec_receive_frame(decoder->context, frame);
  if (result == AVERROR(EAGAIN)) return 0;
  if (result < 0 || frame->width != decoder->width || frame->height != decoder->height ||
      frame->color_trc != AVCOL_TRC_SMPTE2084 || frame->color_primaries != AVCOL_PRI_BT2020 ||
      frame->colorspace != AVCOL_SPC_BT2020_NCL || frame->color_range == AVCOL_RANGE_JPEG ||
      frame->pts <= 0 || frame->pts > UINT32_MAX ||
      (frame->format != AV_PIX_FMT_YUV420P10LE && frame->format != AV_PIX_FMT_P010LE)) return -1;
  for (int i = 0; i < 3; ++i) {
    picture->data[i] = frame->data[i];
    picture->stride[i] = frame->linesize[i];
  }
  picture->id = (uint32_t)frame->pts;
  picture->width = frame->width;
  picture->height = frame->height;
  picture->semi_planar = frame->format == AV_PIX_FMT_P010LE;
  picture->chroma_left = frame->chroma_location == AVCHROMA_LOC_LEFT;
  return 1;
}
