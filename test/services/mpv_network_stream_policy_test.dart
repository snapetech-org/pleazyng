import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/mpv/mpv.dart';
import 'package:plezy/services/mpv_network_stream_policy.dart';

class _RecordingPlayer implements Player {
  final properties = <String, String>{};

  @override
  Future<void> setProperty(String name, String value) async {
    properties[name] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('bounds slow network VOD HLS transcodes without cutting off first segment encoding', () async {
    final player = _RecordingPlayer();

    await applyMpvNetworkStreamTimeouts(player, isNetworkVod: true, isTranscoding: true, isNetworkHlsManifest: true);

    expect(player.properties['network-timeout'], '60');
    expect(
      player.properties['demuxer-lavf-o'],
      'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,seg_max_retry=2',
    );
  });

  test('keeps only the bounded HLS segment retry for non-transcoded manifests', () async {
    final player = _RecordingPlayer();

    await applyMpvNetworkStreamTimeouts(player, isNetworkVod: true, isTranscoding: false, isNetworkHlsManifest: true);

    expect(player.properties['network-timeout'], '60');
    expect(player.properties['demuxer-lavf-o'], 'seg_max_retry=2');
  });
}
