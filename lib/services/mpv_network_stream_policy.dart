import '../mpv/mpv.dart';

/// Applies bounded HTTP read and segment retry settings for MPV network VOD.
///
/// CPU-only HLS transcodes can take longer to produce their first segment than
/// a direct stream takes to respond. Keep the first read bounded, while giving
/// slow source and codec changes enough time to produce a segment before MPV
/// treats the stream as stalled.
Future<void> applyMpvNetworkStreamTimeouts(
  Player player, {
  required bool isNetworkVod,
  required bool isTranscoding,
  required bool isNetworkHlsManifest,
}) async {
  if (isNetworkVod && isTranscoding) {
    await player.setProperty('network-timeout', '60');
    await player.setProperty(
      'demuxer-lavf-o',
      'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,seg_max_retry=2',
    );
    return;
  }

  // mpv's documented default network-timeout.
  await player.setProperty('network-timeout', '60');
  await player.setProperty('demuxer-lavf-o', isNetworkHlsManifest ? 'seg_max_retry=2' : '');
}
