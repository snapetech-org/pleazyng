import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/dolby_vision_compatibility.dart';
import 'package:plezy/media/media_display_criteria.dart';
import 'package:plezy/mpv/models.dart';
import 'package:plezy/media/media_source_info.dart';
import 'package:plezy/services/playback_initialization_types.dart';

import '../test_helpers/media_items.dart';

void main() {
  test('forced video fallback overrides automatic P7 and advertised native support', () {
    final source = MediaSourceInfo(
      videoUrl: 'https://example.test/p7.mkv',
      audioTracks: const [],
      subtitleTracks: const [],
      chapters: const [],
      displayCriteria: const MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6),
    );
    PlaybackInitializationOptions options({bool forceServer = false, bool audioOnly = false}) =>
        PlaybackInitializationOptions(
          metadata: testMediaItem(),
          selectedMediaIndex: 0,
          requestCompatibleDolbyVisionRendition: true,
          supportedNativeDolbyVisionProfiles: const {7},
          allowExperimentalDolbyVisionProfile7: true,
          forceServerPlayback: forceServer,
          forceAudioConversion: audioOnly,
        );
    expect(options().requestsCompatibleDolbyVisionRendition(source), isFalse);
    expect(options(forceServer: true).requestsCompatibleDolbyVisionRendition(source), isTrue);
    expect(options(forceServer: true, audioOnly: true).requestsCompatibleDolbyVisionRendition(source), isFalse);
  });

  test('compatibility rendition routing requires an identified DV profile and an adapter request', () {
    const dolbyVision = MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6);
    const hdr10 = MediaDisplayCriteria(transfer: 'smpte2084', primaries: 'bt2020');

    expect(shouldRequestCompatibleDolbyVisionRendition(requested: false, source: dolbyVision), isFalse);
    expect(shouldRequestCompatibleDolbyVisionRendition(requested: true, source: dolbyVision), isTrue);
    expect(
      shouldRequestCompatibleDolbyVisionRendition(
        requested: true,
        source: dolbyVision,
        supportedNativeProfiles: const {7},
      ),
      isFalse,
    );
    expect(
      shouldRequestCompatibleDolbyVisionRendition(
        requested: true,
        source: dolbyVision,
        allowExperimentalProfile7: true,
      ),
      isFalse,
    );
    expect(
      shouldRequestCompatibleDolbyVisionRendition(
        requested: true,
        source: dolbyVision,
        supportedNativeProfiles: const {5},
      ),
      isTrue,
    );
    expect(shouldRequestCompatibleDolbyVisionRendition(requested: true, source: hdr10), isFalse);
    expect(shouldRequestCompatibleDolbyVisionRendition(requested: true, source: null), isFalse);
  });

  test('local playback bypasses conversion for identified compatible base layers', () {
    bool requestsServer(int? profile, int? compatibility, {bool? baseLayer, bool localHdr10 = true}) =>
        shouldRequestCompatibleDolbyVisionRendition(
          requested: true,
          source: MediaDisplayCriteria(
            dolbyVisionPresent: true,
            doviProfile: profile,
            doviCompatibilityId: compatibility,
            doviBaseLayerPresent: baseLayer,
          ),
          allowCompatibleBaseLayer: localHdr10,
        );

    expect(requestsServer(8, 1, baseLayer: true), isFalse);
    expect(requestsServer(8, 1), isFalse);
    expect(requestsServer(8, 1, baseLayer: false), isTrue);
    expect(requestsServer(8, 1, localHdr10: false), isTrue);
    expect(requestsServer(8, 4), isFalse);
    expect(requestsServer(8, 2), isFalse);
    expect(requestsServer(9, 2), isFalse);
    expect(requestsServer(10, 1), isFalse);
    expect(requestsServer(10, 0), isTrue);
    expect(requestsServer(8, null), isTrue);
    expect(requestsServer(5, null), isTrue);
    expect(requestsServer(7, 6), isFalse);
    expect(requestsServer(null, 1), isTrue);
  });

  test('AVPlayer admits the exact measured single-layer profile in a supported container', () {
    bool convert(
      int profile,
      int? compatibility,
      Set<int> nativeIds, {
      String container = 'mp4',
      bool? base,
      bool? enhancement,
      bool? rpu,
    }) => shouldRequestCompatibleDolbyVisionRendition(
      requested: true,
      source: MediaDisplayCriteria(
        doviProfile: profile,
        doviCompatibilityId: compatibility,
        doviBaseLayerPresent: base,
        doviEnhancementLayerPresent: enhancement,
        doviRpuPresent: rpu,
      ),
      appleNativeCompatibilityIds: nativeIds,
      container: container,
    );

    expect(convert(5, null, {0}), isFalse);
    expect(convert(5, 0, {0}, container: 'm4v'), isFalse);
    expect(convert(5, 1, {0}), isTrue);
    expect(convert(8, 1, {0, 4}), isTrue);
    expect(convert(8, 4, {0, 1}), isTrue);
    expect(convert(8, 1, {1}, container: 'MP4'), isFalse);
    expect(convert(8, 4, {4}, container: 'mov'), isFalse);
    expect(convert(8, 1, {}), isTrue);
    expect(convert(8, 1, {1}, container: 'mkv'), isTrue);
    expect(convert(8, 1, {1}, base: false), isTrue);
    expect(convert(8, 4, {4}, enhancement: true), isTrue);
    expect(convert(8, 4, {4}, rpu: false), isTrue);
    expect(convert(8, null, {1, 4}), isTrue);
    expect(convert(8, 2, {0, 1, 4}), isTrue);
    expect(convert(7, 6, {0, 1, 4}), isTrue);
    expect(convert(10, 1, {0, 1, 4}), isTrue);
  });

  test('missing Profile 8 compatibility is recoverable from specific source color tags', () {
    const pq = MediaDisplayCriteria(doviProfile: 8, transfer: 'smpte2084', primaries: 'bt2020');
    const hlg = MediaDisplayCriteria(doviProfile: 8, transfer: 'arib-std-b67', primaries: 'bt2020');
    const unknown = MediaDisplayCriteria(doviProfile: 8, transfer: 'smpte2084');
    const p5 = MediaDisplayCriteria(doviProfile: 5, transfer: 'smpte2084', primaries: 'bt2020');
    expect(compatibleDolbyVisionBaseLayer(pq), DolbyVisionBaseLayer.hdr10);
    expect(compatibleDolbyVisionBaseLayer(hlg), DolbyVisionBaseLayer.hlg);
    expect(compatibleDolbyVisionBaseLayer(unknown), isNull);
    expect(compatibleDolbyVisionBaseLayer(p5), isNull);
  });

  test('Profile 5 local reshaping requires an eligible RPU-aware renderer and valid layers', () {
    bool convert({bool reshape = true, bool? rpu, bool? base, bool? enhancement, Set<int> supported = const {}}) =>
        shouldRequestCompatibleDolbyVisionRendition(
          requested: true,
          source: MediaDisplayCriteria(
            doviProfile: 5,
            doviRpuPresent: rpu,
            doviBaseLayerPresent: base,
            doviEnhancementLayerPresent: enhancement,
          ),
          supportedNativeProfiles: supported,
          allowProfile5Reshape: reshape,
          allowCompatibleBaseLayer: true,
        );
    expect(convert(), isFalse);
    expect(convert(reshape: false), isTrue);
    expect(convert(rpu: false, supported: {5}), isTrue);
    expect(convert(base: false), isTrue);
    expect(convert(enhancement: true), isTrue);
  });

  test('LG negotiates validated native DV containers and compatible HDR10 base layers', () {
    bool convert(int profile, String container, {bool? dv, bool hdr10 = false, int? compatibility}) =>
        shouldRequestCompatibleDolbyVisionRendition(
          requested: true,
          source: MediaDisplayCriteria(doviProfile: profile, doviCompatibilityId: compatibility),
          webosDolbyVision: dv,
          webosHdr10: hdr10,
          container: container,
        );
    expect(convert(5, 'mp4', dv: true), isFalse);
    expect(convert(8, 'mpegts', dv: true), isFalse);
    expect(convert(5, 'mkv', dv: true), isTrue);
    expect(convert(5, 'mp4'), isTrue);
    expect(convert(5, 'mp4', dv: false, hdr10: true), isTrue);
    expect(convert(7, 'mkv', hdr10: true, compatibility: 6), isFalse);
    expect(convert(8, 'mkv', hdr10: true, compatibility: 1), isFalse);
    expect(convert(8, 'mkv', hdr10: true, compatibility: 4), isTrue);
  });

  test('server SDR routes are profile- and backend-specific', () {
    const profile5 = MediaDisplayCriteria(doviProfile: 5);
    const profile7Hdr10 = MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6, doviBaseLayerPresent: true);
    const profile7InferredHdr10 = MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6);
    const profile8Hdr10 = MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: 1, doviBaseLayerPresent: true);
    const profile8Hlg = MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: 4, doviBaseLayerPresent: true);
    const unknownProfile = MediaDisplayCriteria(dolbyVisionPresent: true);

    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.jellyfin, source: profile5), isTrue);
    for (final broken in const [
      MediaDisplayCriteria(doviProfile: 5, doviBaseLayerPresent: false),
      MediaDisplayCriteria(doviProfile: 5, doviRpuPresent: false),
    ]) {
      expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.jellyfin, source: broken), isFalse);
    }
    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.jellyfin, source: profile8Hlg), isTrue);
    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.jellyfin, source: profile7Hdr10), isTrue);
    expect(
      serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.jellyfin, source: profile7InferredHdr10),
      isTrue,
    );

    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.plex, source: profile5), isFalse);
    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.plex, source: profile7Hdr10), isTrue);
    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.plex, source: profile8Hdr10), isTrue);
    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.plex, source: profile8Hlg), isFalse);

    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.emby, source: profile5), isFalse);
    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.emby, source: profile7Hdr10), isTrue);
    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.emby, source: profile8Hdr10), isTrue);
    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.emby, source: unknownProfile), isFalse);
    expect(
      serverHasDolbyVisionSdrRoute(
        backend: DolbyVisionSdrBackend.plex,
        source: const MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6, doviBaseLayerPresent: false),
      ),
      isFalse,
    );
  });

  test('compatibility HLS output accepts SDR-only signaling and rejects HDR variants', () {
    const sdr = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=5000000,VIDEO-RANGE=SDR,CODECS="avc1.640028,mp4a.40.2"
stream.m3u8
''';
    const mixed = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=5000000,VIDEO-RANGE=SDR,CODECS="avc1.640028"
sdr.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=9000000,VIDEO-RANGE=PQ,CODECS="hvc1.2.4.L150"
hdr.m3u8
''';

    expect(hlsMasterDeclaresSdrVideoOutput(sdr), isTrue);
    expect(hlsMasterDeclaresSdrVideoOutput(mixed), isFalse);
    expect(hlsMasterDeclaresSdrVideoOutput('#EXTM3U\n#EXTINF:4.0,\nsegment.ts'), isFalse);
    expect(hlsMasterDeclaresSdrVideoOutput('#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=5000000\nstream.m3u8'), isTrue);
  });

  test('SDR verification reads the actual HLS attributes and rejects lingering Dolby Vision', () {
    bool accepts(String attributes, {String prefix = '#EXT-X-STREAM-INF'}) =>
        hlsMasterDeclaresSdrVideoOutput('#EXTM3U\r\n$prefix:$attributes\r\nstream.m3u8\r\n');

    expect(accepts('BANDWIDTH=1000,CODECS="avc1.4d,mp4a.40.2",VIDEO-RANGE=SDR'), isTrue);
    expect(accepts('BANDWIDTH=1000,NAME="label,VIDEO-RANGE=PQ",VIDEO-RANGE=SDR'), isTrue);
    expect(accepts('BANDWIDTH=1000,VIDEO-RANGE=SDR,VIDEO-RANGE=PQ'), isFalse);
    expect(accepts('BANDWIDTH=1000,VIDEO-RANGE='), isFalse);
    expect(accepts('BANDWIDTH=1000,VIDEO-RANGE="SDR'), isFalse);
    expect(accepts('BANDWIDTH=1000,CODECS="dvh1.05.06,mp4a.40.2"'), isFalse);
    expect(accepts('BANDWIDTH=1000,VIDEO-RANGE=SDR,SUPPLEMENTAL-CODECS="dav1.10.09/db4h"'), isFalse);
    expect(accepts('BANDWIDTH=1000,CODECS="dvhe.08.06"', prefix: '#EXT-X-I-FRAME-STREAM-INF'), isFalse);
    expect(hlsMasterDeclaresSdrVideoOutput('#EXTM3Uoops\n#EXT-X-STREAM-INF:BANDWIDTH=1000\nstream.m3u8'), isFalse);
  });

  test('automatic fallback retries native/local Dolby Vision failures once', () {
    const dolbyVision = MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6);

    expect(
      shouldAttemptAutomaticDolbyVisionCompatibilityFallback(
        source: dolbyVision,
        isOnline: true,
        isLive: false,
        serverSupportsTranscoding: true,
        alreadyTranscoding: false,
        alreadyAttempted: false,
        fatalHttpStatuses: const {},
        failureCause: PlayerError.dolbyVisionVideoRouteFailed,
      ),
      isTrue,
    );
    expect(
      shouldAttemptAutomaticDolbyVisionCompatibilityFallback(
        source: dolbyVision,
        isOnline: true,
        isLive: false,
        serverSupportsTranscoding: true,
        alreadyTranscoding: false,
        alreadyAttempted: false,
        fatalHttpStatuses: const {},
        failureCause: PlayerError.openTimedOut,
      ),
      isFalse,
    );
  });

  test('automatic fallback declines unrelated errors and ineligible playback', () {
    const dolbyVision = MediaDisplayCriteria(doviProfile: 5);
    const hdr10 = MediaDisplayCriteria(transfer: 'smpte2084', primaries: 'bt2020');
    final base = <String, Object?>{
      'source': dolbyVision,
      'isOnline': true,
      'isLive': false,
      'serverSupportsTranscoding': true,
      'alreadyTranscoding': false,
      'alreadyAttempted': false,
      'fatalHttpStatuses': const <int>{},
      'failureCause': PlayerError.dolbyVisionVideoRouteFailed,
    };

    bool eligible(Map<String, Object?> overrides) {
      final values = {...base, ...overrides};
      return shouldAttemptAutomaticDolbyVisionCompatibilityFallback(
        source: values['source'] as MediaDisplayCriteria?,
        isOnline: values['isOnline']! as bool,
        isLive: values['isLive']! as bool,
        serverSupportsTranscoding: values['serverSupportsTranscoding']! as bool,
        alreadyTranscoding: values['alreadyTranscoding']! as bool,
        alreadyAttempted: values['alreadyAttempted']! as bool,
        fatalHttpStatuses: values['fatalHttpStatuses']! as Set<int>,
        failureCause: values['failureCause'] as String?,
      );
    }

    expect(eligible({'source': hdr10}), isFalse);
    expect(eligible({'source': null}), isFalse);
    expect(eligible({'isOnline': false}), isFalse);
    expect(eligible({'isLive': true}), isFalse);
    expect(eligible({'serverSupportsTranscoding': false}), isFalse);
    expect(eligible({'alreadyTranscoding': true}), isFalse);
    expect(eligible({'alreadyAttempted': true}), isFalse);
    expect(
      eligible({
        'fatalHttpStatuses': <int>{403},
      }),
      isFalse,
    );
    expect(eligible({'failureCause': PlayerError.audioOutputFailed}), isFalse);
    expect(eligible({'failureCause': PlayerError.serverHttp404}), isFalse);
  });
}
