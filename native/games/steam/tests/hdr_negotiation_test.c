#include <assert.h>
#include <limits.h>
#include <string.h>

#include "ihs_buffer.h"
#include "ihs_buffer_ext.h"
#include "ihslib.h"
#include "session/channels/ch_control.h"
#include "test_session.h"

struct IHS_QueueItem {
  IHS_SessionPacket packet;
  bool reliable;
};
static void configure(IHS_Session* session, IHS_SessionConfig* config, void* context) {
  (void)session;
  const unsigned flags = *(unsigned*)context;
  config->enablePyrowave = (flags & 1) != 0;
  config->enableHdr10 = (flags & 2) != 0;
  config->enableHevc = (flags & 4) != 0;
  config->enableHevcHdr10 = config->enableHevc && (flags & 8) != 0;
  config->enableAv1 = (flags & 16) != 0;
  config->enableVideo = (flags & 32) == 0;
}
static void wire_codecs(unsigned flags, EStreamVideoCodec offered, EStreamVideoCodec selected, bool hdr,
                        bool advertiseAv1) {
  IHS_Session* s = IHS_TestSessionCreate();
  IHS_TimerTaskStopImmediate(s->retransmission.timer);
  IHS_TimerTaskStopImmediate(((IHS_SessionChannelControl*)s->channels[1])->feedbackTimer);
  const IHS_StreamSessionCallbacks callbacks = {.configuring = configure};
  IHS_SessionSetSessionCallbacks(s, &callbacks, &flags);
  s->state.connectionState = IHS_SessionConnectionStateNegotiating;
  CNegotiationInitMsg message = CNEGOTIATION_INIT_MSG__INIT;
  EStreamVideoCodec offeredCodecs[] = {offered, k_EStreamVideoCodecH264};
  message.n_supported_video_codecs = offered == k_EStreamVideoCodecH264 ? 1 : 2;
  message.supported_video_codecs = offeredCodecs;
  IHS_Buffer body = IHS_BUFFER_INIT(1024, 1024);
  IHS_BufferAppendMessage(&body, (ProtobufCMessage*)&message);
  IHS_SessionPacketHeader header = {0};
  IHS_SessionChannelControlOnNegotiation(s->channels[1], k_EStreamControlNegotiationInit, &body, &header);
  IHS_QueueItem* q = IHS_QueuePoll(s->sendQueue);
  assert(q && q->packet.header.fragmentId == 0);
  assert(*IHS_BufferPointer(&q->packet.body) == k_EStreamControlNegotiationSetConfig);
  IHS_BufferOffsetBy(&q->packet.body, 1);
  IHS_Buffer plain = IHS_BUFFER_INIT(2048, 2048);
  uint64_t sequence;
  assert(IHS_SessionFrameDecrypt(s, &q->packet.body, &plain, 0, &sequence) == 0);
  CNegotiationSetConfigMsg* config = cnegotiation_set_config_msg__unpack(NULL, plain.size, IHS_BufferPointer(&plain));
  assert(config && config->config && config->streaming_client_caps && config->streaming_client_config);
  assert(config->config->has_selected_video_codec == (selected != k_EStreamVideoCodecNone));
  assert(config->config->selected_video_codec == selected);
  assert(config->streaming_client_config->has_enable_video_av1 == advertiseAv1);
  assert(config->streaming_client_config->enable_video_av1 == advertiseAv1);
  CStreamingClientCaps* caps = config->streaming_client_caps;
  bool av1 = false;
  for (size_t i = 0; i < caps->n_supported_video_codecs; ++i)
    av1 |= caps->supported_video_codecs[i] == k_EStreamVideoCodecAV1;
  assert(av1 == advertiseAv1);
  assert(caps->n_supported_colorspaces == ((flags & 32) ? 0 : (hdr ? 3 : 2)));
  if (flags & 32) assert(caps->n_supported_video_codecs == 0);
  else {
    assert(caps->supported_colorspaces[0] == k_EStreamColorspace_BT709);
    assert(caps->supported_colorspaces[1] == k_EStreamColorspace_BT709_Full);
    if (hdr) assert(caps->supported_colorspaces[2] == k_EStreamColorspace_HDR10);
  }
  cnegotiation_set_config_msg__free_unpacked(config, NULL);
  IHS_BufferClear(&plain, true);
  IHS_BufferClear(&body, true);
  IHS_SessionPacketClear(&q->packet, true);
  IHS_QueueItemFree(q);
  IHS_SessionDestroy(s);
}
int main(void) {
  IHS_Init();
  const EStreamVideoCodec h264 = k_EStreamVideoCodecH264;
  const EStreamVideoCodec hevc = k_EStreamVideoCodecHEVC;
  const EStreamVideoCodec pyro = k_EStreamVideoCodecPyrowave;
  const EStreamVideoCodec av1 = k_EStreamVideoCodecAV1;
  wire_codecs(0, h264, h264, false, false);
  wire_codecs(2, h264, h264, false, false);
  wire_codecs(3, h264, h264, false, false);
  wire_codecs(1, pyro, pyro, false, false);
  wire_codecs(3, pyro, pyro, true, false);
  wire_codecs(4, hevc, hevc, false, false);
  wire_codecs(12, hevc, hevc, true, false);
  wire_codecs(12, h264, h264, false, false);
  wire_codecs(0, av1, h264, false, false);
  wire_codecs(16, av1, av1, false, true);
  wire_codecs(16, h264, h264, false, true);
  wire_codecs(28, av1, h264, false, false);
  wire_codecs(63, av1, k_EStreamVideoCodecNone, false, false);
  IHS_Quit();
}
