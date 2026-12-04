import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/dolby_vision_compatibility.dart';
import 'package:plezy/media/media_display_criteria.dart';
import 'package:plezy/mpv/models.dart';
import 'package:plezy/media/media_source_info.dart';
import 'package:plezy/media/runtime_playback_capabilities.dart';
import 'package:plezy/services/playback_initialization_types.dart';
import 'package:plezy/services/settings_service.dart';

import '../test_helpers/media_items.dart';
import '../test_helpers/prefs.dart';

void main() {
  test('forced video fallback overrides automatic P7 and advertised native support', () {
    final source = MediaSourceInfo(
      videoUrl: 'https://example.test/p7.mkv',
      audioTracks: const [],
      subtitleTracks: const [],
      chapters: const [],
      displayCriteria: const MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6),
    );
    PlaybackInitializationOptions options({
      bool forceServer = false,
      bool convertAudio = false,
      bool convertVideo = false,
    }) => PlaybackInitializationOptions(
      metadata: testMediaItem(),
      selectedMediaIndex: 0,
      requestCompatibleDolbyVisionRendition: true,
      supportedNativeDolbyVisionProfiles: const {7},
      allowExperimentalDolbyVisionProfile7: true,
      forceServerPlayback: forceServer,
      forceAudioConversion: convertAudio,
      forceVideoConversion: convertVideo,
    );
    expect(options().requestsCompatibleDolbyVisionRendition(source), isFalse);
    expect(options(convertVideo: true).requestsCompatibleDolbyVisionRendition(source), isTrue);
    expect(options().requestsCompatibleDolbyVisionRendition(source, videoEncodeRequired: true), isTrue);
    expect(options(forceServer: true).requestsCompatibleDolbyVisionRendition(source), isTrue);
    expect(options(forceServer: true, convertAudio: true).requestsCompatibleDolbyVisionRendition(source), isFalse);
    expect(
      options(forceServer: true, convertAudio: true, convertVideo: true).requestsCompatibleDolbyVisionRendition(source),
      isTrue,
    );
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
        container: 'mkv',
        webosDolbyVision: false,
        allowExperimentalProfile7: true,
      ),
      isFalse,
      reason: 'the coarse LG Dolby Vision Boolean is not a Profile 7 gate',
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

  test('webOS Profile 7 attempts the native route without profile telemetry', () {
    const profile7Fel = MediaDisplayCriteria(
      doviProfile: 7,
      doviCompatibilityId: 6,
      doviBaseLayerPresent: true,
      doviEnhancementLayerPresent: true,
      doviRpuPresent: true,
    );
    bool attempt({bool enabled = true, bool disabled = false, bool transcoding = false}) =>
        shouldAttemptWebOsProfile7NativeRoute(
          source: profile7Fel,
          webOsBuild: true,
          enabled: enabled,
          dolbyVisionDisabled: disabled,
          isTranscoding: transcoding,
        );

    expect(attempt(), isTrue);
    expect(
      shouldAttemptWebOsProfile7NativeRoute(
        source: const MediaDisplayCriteria(
          doviProfile: 7,
          doviCompatibilityId: 6,
          doviBaseLayerPresent: true,
          doviRpuPresent: true,
        ),
        webOsBuild: true,
        enabled: true,
        dolbyVisionDisabled: false,
        isTranscoding: false,
      ),
      isTrue,
      reason: 'unknown enhancement-layer metadata does not block the native P7 attempt',
    );
    expect(attempt(enabled: false), isFalse);
    expect(attempt(disabled: true), isFalse);
    expect(attempt(transcoding: true), isFalse);
    expect(
      shouldAttemptWebOsProfile7NativeRoute(
        source: const MediaDisplayCriteria(doviProfile: 8),
        webOsBuild: true,
        enabled: true,
        dolbyVisionDisabled: false,
        isTranscoding: false,
      ),
      isFalse,
    );
    expect(
      shouldRequestCompatibleDolbyVisionRendition(
        requested: true,
        source: profile7Fel,
        container: 'mkv',
        webosHdr10: true,
      ),
      isTrue,
      reason: 'HDR10 capability cannot strip an enhancement layer from the original P7 stream',
    );
    expect(
      shouldRequestCompatibleDolbyVisionRendition(
        requested: true,
        source: const MediaDisplayCriteria(
          doviProfile: 7,
          doviCompatibilityId: 6,
          doviBaseLayerPresent: true,
          doviRpuPresent: true,
        ),
        container: 'mkv',
        webosHdr10: true,
      ),
      isTrue,
      reason: 'unknown enhancement-layer state is not proof of an HDR10-only source',
    );
  });

  test('native Media3 decoder profiles stay scoped to ExoPlayer', () {
    final options = PlaybackInitializationOptions(
      metadata: testMediaItem(),
      selectedMediaIndex: 0,
      requestCompatibleDolbyVisionRendition: true,
      supportedNativeDolbyVisionProfiles: const {4, 9, 10},
    );
    for (final profile in [4, 9, 10]) {
      final source = MediaSourceInfo(
        videoUrl: 'https://example.test/original.mp4',
        audioTracks: const [],
        subtitleTracks: const [],
        chapters: const [],
        displayCriteria: MediaDisplayCriteria(doviProfile: profile, doviRpuPresent: true),
      );
      bool convert(String engine) => RuntimePlaybackCapabilities.withVideoEngine(
        engine,
        () => options.requestsCompatibleDolbyVisionRendition(source, container: 'mp4'),
      );

      expect(convert('exoplayer'), isFalse, reason: 'P$profile is reported by the device');
      expect(convert('mpv'), isTrue, reason: 'P$profile is outside the mpv native DV profiles');
      expect(convert('gstreamer'), isTrue);
    }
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
    expect(requestsServer(10, 2), isTrue);
    expect(requestsServer(20, 4), isFalse);
    expect(requestsServer(20, 0), isTrue);
    expect(requestsServer(20, 4, baseLayer: false), isTrue);
    expect(dolbyVisionBaseLayerCodec(const MediaDisplayCriteria(doviProfile: 20, doviCompatibilityId: 4)), 'hevc');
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

  test('missing compatibility is recoverable only from profile-specific source color tags', () {
    const pq = MediaDisplayCriteria(doviProfile: 8, transfer: 'smpte2084', primaries: 'bt2020');
    const hlg = MediaDisplayCriteria(doviProfile: 8, transfer: 'arib-std-b67', primaries: 'bt2020');
    const unknown = MediaDisplayCriteria(doviProfile: 8, transfer: 'smpte2084');
    const p5 = MediaDisplayCriteria(doviProfile: 5, transfer: 'smpte2084', primaries: 'bt2020');
    const p7 = MediaDisplayCriteria(doviProfile: 7, transfer: 'smpte2084', primaries: 'bt2020');
    const p7Hlg = MediaDisplayCriteria(doviProfile: 7, transfer: 'arib-std-b67', primaries: 'bt2020');
    const p8Sdr = MediaDisplayCriteria(doviProfile: 8, transfer: 'BT.709', primaries: 'BT709');
    const p8ConflictingId = MediaDisplayCriteria(
      doviProfile: 8,
      doviCompatibilityId: 0,
      transfer: 'bt709',
      primaries: 'bt709',
    );
    const p10WithoutId = MediaDisplayCriteria(doviProfile: 10, transfer: 'smpte2084', primaries: 'bt2020');
    expect(compatibleDolbyVisionBaseLayer(pq), DolbyVisionBaseLayer.hdr10);
    expect(compatibleDolbyVisionBaseLayer(hlg), DolbyVisionBaseLayer.hlg);
    expect(compatibleDolbyVisionBaseLayer(unknown), isNull);
    expect(compatibleDolbyVisionBaseLayer(p5), isNull);
    expect(compatibleDolbyVisionBaseLayer(p7), DolbyVisionBaseLayer.hdr10);
    expect(compatibleDolbyVisionBaseLayer(p7Hlg), isNull);
    expect(compatibleDolbyVisionBaseLayer(p8Sdr), DolbyVisionBaseLayer.sdr);
    expect(compatibleDolbyVisionBaseLayer(p8ConflictingId), isNull);
    expect(compatibleDolbyVisionBaseLayer(p10WithoutId), isNull);
  });

  test('Profile 5 local reshaping requires an eligible RPU-aware renderer and valid layers', () {
    bool convert({
      bool reshape = true,
      bool? rpu,
      bool? base,
      bool? enhancement,
      int? compatibility,
      Set<int> supported = const {},
    }) => shouldRequestCompatibleDolbyVisionRendition(
      requested: true,
      source: MediaDisplayCriteria(
        doviProfile: 5,
        doviCompatibilityId: compatibility,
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
    expect(convert(compatibility: 1, supported: {5}), isTrue);
  });

  test('LG negotiates validated native DV containers and compatible HDR10 base layers', () {
    bool convert(
      int profile,
      String container, {
      bool? dv,
      bool hdr10 = false,
      int? compatibility,
      bool? enhancement,
    }) => shouldRequestCompatibleDolbyVisionRendition(
      requested: true,
      source: MediaDisplayCriteria(
        doviProfile: profile,
        doviCompatibilityId: compatibility,
        doviEnhancementLayerPresent: enhancement,
      ),
      webosDolbyVision: dv,
      webosHdr10: hdr10,
      container: container,
    );
    expect(convert(5, 'mp4', dv: true), isFalse);
    expect(convert(8, 'mpegts', dv: true), isFalse);
    expect(convert(5, 'mkv', dv: true), isTrue);
    expect(convert(5, 'mp4'), isTrue);
    expect(convert(5, 'mp4', dv: false, hdr10: true), isTrue);
    expect(
      convert(7, 'mkv', hdr10: true, compatibility: 6),
      isTrue,
      reason: 'unknown P7 enhancement-layer state is not proof that the HDR10 base layer is safe',
    );
    expect(convert(7, 'mkv', hdr10: true, compatibility: 6, enhancement: false), isFalse);
    expect(convert(8, 'mkv', hdr10: true, compatibility: 1), isFalse);
    expect(convert(8, 'mkv', hdr10: true, compatibility: 1, enhancement: true), isTrue);
    expect(convert(8, 'mkv', hdr10: true, compatibility: 4), isTrue);
    expect(convert(5, 'mp4', dv: true, compatibility: 1), isTrue);
    expect(convert(8, 'mp4', dv: true, compatibility: 0), isTrue);
  });

  test('LG playback preserves SDR base layers and enforces the Dolby Vision preference', () async {
    resetSharedPreferencesForTest();
    final settings = await SettingsService.getInstance();

    bool convert(int compatibility, {bool? panelDv, bool panelHdr10 = false, String format = 'mp4'}) =>
        RuntimePlaybackCapabilities.withVideoEngine(
          'webos',
          () =>
              PlaybackInitializationOptions(
                metadata: testMediaItem(),
                selectedMediaIndex: 0,
                requestCompatibleDolbyVisionRendition: true,
                webosDolbyVision: panelDv,
                webosHdr10: panelHdr10,
              ).requestsCompatibleDolbyVisionRendition(
                MediaSourceInfo(
                  videoUrl: 'https://example.test/p8.$format',
                  audioTracks: const [],
                  subtitleTracks: const [],
                  chapters: const [],
                  displayCriteria: MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: compatibility),
                ),
                container: format,
              ),
        );

    expect(convert(2, panelDv: false), isFalse);
    expect(convert(2, panelDv: false, format: 'avi'), isTrue);
    expect(convert(1, panelDv: true, panelHdr10: true), isFalse);

    await settings.write(SettingsService.disableDolbyVision, true);
    expect(convert(2, panelDv: true), isTrue);
    expect(convert(1, panelDv: true, panelHdr10: true), isTrue);
    expect(convert(2), isTrue);
    expect(convert(1, panelHdr10: true), isTrue);
    expect(convert(1, panelDv: false, panelHdr10: true), isFalse);
    expect(convert(2, panelDv: false), isFalse);
  });

  test('server SDR routes are profile- and backend-specific', () {
    const profile5 = MediaDisplayCriteria(doviProfile: 5);
    const profile7Hdr10 = MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6, doviBaseLayerPresent: true);
    const profile7InferredHdr10 = MediaDisplayCriteria(doviProfile: 7, transfer: 'smpte2084', primaries: 'bt2020');
    const profile8Hdr10 = MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: 1, doviBaseLayerPresent: true);
    const profile8Hlg = MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: 4, doviBaseLayerPresent: true);
    const unknownProfile = MediaDisplayCriteria(dolbyVisionPresent: true);

    expect(serverHasDolbyVisionSdrRoute(backend: DolbyVisionSdrBackend.jellyfin, source: profile5), isTrue);
    for (final broken in const [
      MediaDisplayCriteria(doviProfile: 5, doviBaseLayerPresent: false),
      MediaDisplayCriteria(doviProfile: 5, doviRpuPresent: false),
      MediaDisplayCriteria(doviProfile: 5, doviCompatibilityId: 1),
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

  test('identified SDR base layers are eligible for a verified server re-encode', () {
    for (final backend in DolbyVisionSdrBackend.values) {
      for (final profile in [8, 9]) {
        expect(
          serverHasDolbyVisionSdrRoute(
            backend: backend,
            source: MediaDisplayCriteria(doviProfile: profile, doviCompatibilityId: 2),
          ),
          isTrue,
        );
        expect(
          serverHasDolbyVisionSdrRoute(
            backend: backend,
            source: MediaDisplayCriteria(doviProfile: profile, doviCompatibilityId: 2, doviBaseLayerPresent: false),
          ),
          isFalse,
        );
      }
    }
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

  test('SDR verification requires a playable variant with a URI', () {
    const master = '#EXTM3U\n';
    const variant = '#EXT-X-STREAM-INF:BANDWIDTH=1000\n';
    const iframe = '#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=500,URI="iframes.m3u8"\n';
    expect(hlsMasterDeclaresSdrVideoOutput('$master$iframe${variant}stream.m3u8'), isTrue);
    expect(hlsMasterDeclaresSdrVideoOutput('$master$iframe'), isFalse);
    expect(hlsMasterDeclaresSdrVideoOutput('$master$variant'), isFalse);
    expect(hlsMasterDeclaresSdrVideoOutput('$master$variant${variant}stream.m3u8'), isFalse);
    expect(hlsMasterDeclaresSdrVideoOutput('$master${variant}file name.m3u8'), isFalse);
    expect(
      hlsMasterDeclaresSdrVideoOutput('$master${variant}stream.m3u8\n#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=500'),
      isFalse,
    );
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
        failureCause: PlayerError.dolbyVisionFelRouteFailed,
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
        failureCause: PlayerError.webOsProfile7NativeRouteFailed,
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
