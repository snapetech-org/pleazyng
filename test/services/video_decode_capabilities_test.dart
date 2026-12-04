import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/dolby_vision_compatibility.dart';
import 'package:plezy/media/media_display_criteria.dart';
import 'package:plezy/media/runtime_playback_capabilities.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/services/video_decode_capabilities.dart';
import 'package:plezy/models/video_backend.dart';
import 'package:plezy/utils/device_channel.dart';

import '../test_helpers/prefs.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  /// Answers `com.plezy/device` with [reply] and records each call. A null
  /// [reply] leaves the method unimplemented, which is what desktop and a
  /// stale native build look like.
  List<String> stubProbe(Object? reply) {
    final calls = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(deviceChannel, (call) async {
      calls.add(call.method);
      if (reply == null) throw MissingPluginException();
      if (reply is PlatformException) throw reply;
      return reply;
    });
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(deviceChannel, null));
    return calls;
  }

  bool acceptsHevc() => VideoDecodeCapabilities.accepts(RankedVideoCodec.hevc);
  bool acceptsAv1() => VideoDecodeCapabilities.accepts(RankedVideoCodec.av1);

  setUp(() {
    VideoDecodeCapabilities.debugReset();
    addTearDown(VideoDecodeCapabilities.debugReset);
  });

  test('advertises both codecs before the probe has run', () {
    expect(acceptsHevc(), isTrue);
    expect(acceptsAv1(), isTrue);
    expect(VideoDecodeCapabilities.describeSync(), 'unknown');
  });

  test('reports the decoders the platform found', () async {
    stubProbe(<String, Object?>{
      'hevc': true,
      'av1': false,
      'dolbyVisionProfiles': [5, 7, 8],
    });

    await VideoDecodeCapabilities.getInstance();

    expect(acceptsHevc(), isTrue);
    expect(acceptsAv1(), isFalse);
    expect(VideoDecodeCapabilities.describeSync(), 'hevc=hw av1=none');
    expect(VideoDecodeCapabilities.supportedNativeDolbyVisionProfiles, {5, 7, 8});
    expect(VideoDecodeCapabilities.describeDolbyVisionProfilesSync(), '5,7,8');
  });

  test('concurrent AVPlayer negotiations keep their own display capability', () async {
    const systemChannel = MethodChannel('org.snapetech.pleazyng/system_video');
    var probes = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(systemChannel, (call) async {
      if (call.method == 'experimentalDolbyVisionRuntimeAvailable') return true;
      expect(call.method, 'dolbyVisionCompatibilityIds');
      if (++probes == 1) return [0, 1, 4];
      throw MissingPluginException();
    });
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(systemChannel, null));

    Future<Set<int>> negotiate() => VideoDecodeCapabilities.withAppleDolbyVisionPlayback(() async {
      await Future<void>.value();
      return VideoDecodeCapabilities.appleDolbyVisionCompatibilityIds;
    });

    final (available, missing) = await (negotiate(), negotiate()).wait;
    expect(available, {0, 1, 4});
    expect(missing, isEmpty);
    expect(VideoDecodeCapabilities.appleDolbyVisionCompatibilityIds, isEmpty);
  });

  test('Apple MPV attempts Profile 7 only when the bundled FEL runtime is available', () async {
    const channel = MethodChannel('org.snapetech.pleazyng/system_video');
    var runtimeAvailable = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'dolbyVisionCompatibilityIds') return <int>[];
      if (call.method == 'experimentalDolbyVisionRuntimeAvailable') return runtimeAvailable;
      throw MissingPluginException();
    });
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    Future<bool> eligible() => VideoDecodeCapabilities.withAppleDolbyVisionPlayback(
      () async => VideoDecodeCapabilities.canAttemptExperimentalDolbyVisionProfile7ForHost(
        host: VideoHost.apple,
        engine: 'mpv',
        appleRuntimeAvailable: VideoDecodeCapabilities.appleDolbyVisionRuntimeAvailable,
      ),
    );

    expect(await eligible(), isTrue);
    expect(VideoDecodeCapabilities.appleDolbyVisionRuntimeAvailable, isFalse);
    runtimeAvailable = false;
    expect(await eligible(), isFalse);
  });

  test('Profile 7 route eligibility follows each platform backend', () {
    bool canAttempt(VideoHost host, String engine, {bool appleRuntime = false, bool linuxRenderer = false}) =>
        VideoDecodeCapabilities.canAttemptExperimentalDolbyVisionProfile7ForHost(
          host: host,
          engine: engine,
          appleRuntimeAvailable: appleRuntime,
          linuxRendererReady: linuxRenderer,
        );

    expect(canAttempt(VideoHost.android, 'mpv'), isTrue);
    expect(canAttempt(VideoHost.android, 'exoplayer'), isFalse);
    expect(canAttempt(VideoHost.linux, 'mpv'), isFalse);
    expect(canAttempt(VideoHost.linux, 'mpv', linuxRenderer: true), isTrue);
    expect(canAttempt(VideoHost.windows, 'mpv'), isTrue);
    expect(canAttempt(VideoHost.windows, 'mediafoundation'), isFalse);
    expect(canAttempt(VideoHost.apple, 'mpv'), isFalse);
    expect(canAttempt(VideoHost.apple, 'mpv', appleRuntime: true), isTrue);
    expect(canAttempt(VideoHost.apple, 'avplayer', appleRuntime: true), isFalse);
    expect(canAttempt(VideoHost.webos, 'tvmpv'), isTrue);
    expect(canAttempt(VideoHost.webos, 'mpv'), isFalse);
    expect(canAttempt(VideoHost.tizen, 'tvmpv'), isFalse);
    expect(canAttempt(VideoHost.tizen, 'mpv'), isFalse);
  });

  test('AVPlayer alternate requires measured Dolby Vision support for the source and container', () async {
    resetSharedPreferencesForTest();
    const channel = MethodChannel('org.snapetech.pleazyng/system_video');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      return call.method == 'dolbyVisionCompatibilityIds' ? [1] : false;
    });
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final settings = await SettingsService.getInstance();
    const hdr10Base = MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: 1);
    const hlgBase = MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: 4);

    bool eligible(MediaDisplayCriteria source, String container) =>
        VideoDecodeCapabilities.canTryDolbyVisionWithPlayer(source, engine: 'avplayer', container: container);

    expect(eligible(hdr10Base, 'mp4'), isFalse);
    await VideoDecodeCapabilities.withAppleDolbyVisionPlayback(() async {
      expect(eligible(hdr10Base, 'mp4'), isTrue);
      expect(eligible(hdr10Base, 'mkv'), isFalse);
      expect(eligible(hlgBase, 'mp4'), isFalse);
      await settings.write(SettingsService.disableDolbyVision, true);
      expect(eligible(hdr10Base, 'mp4'), isFalse);
    });
  });

  test('Profile 5 negotiation follows the active Linux renderer of each player', () async {
    Future<bool> negotiate(
      Future<String?> Function() readRenderer, {
      String engine = 'mpv',
      Future<String?> Function()? readEngine,
    }) => RuntimePlaybackCapabilities.withVideoEngine(
      engine,
      () => VideoDecodeCapabilities.withLinuxDolbyVisionRenderer(readRenderer, () async {
        await Future<void>.value();
        return VideoDecodeCapabilities.canReshapeDolbyVisionProfile5;
      }, readEngine: readEngine ?? () async => 'plezyng-dv-fel-v1'),
    );

    final (next, legacy, unavailable, mismatched, unrelated) = await (
      negotiate(() async => 'opengl-next'),
      negotiate(() async => 'opengl (experimental renderer unavailable; EL unverified)'),
      negotiate(() async => throw MissingPluginException()),
      negotiate(() async => 'opengl-next', readEngine: () async => 'unpaired-engine'),
      negotiate(() async => 'opengl-next', engine: 'gstreamer'),
    ).wait;
    expect(next, isTrue);
    expect(legacy, isFalse);
    expect(unavailable, isFalse);
    expect(mismatched, isFalse);
    expect(unrelated, isFalse);
    expect(VideoDecodeCapabilities.canReshapeDolbyVisionProfile5, isFalse);
  }, skip: !Platform.isLinux);

  test('a system player preserves installed source codecs and requests accelerated transcode targets', () async {
    final channel = Platform.isWindows
        ? const MethodChannel('plezy/window')
        : const MethodChannel('org.snapetech.pleazyng/system_video');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => {
        'video': ['h264', 'hevc', 'vp9'],
        'hardware': ['hevc'],
        'containers': ['mp4', 'mkv'],
      },
    );
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await VideoDecodeCapabilities.getInstance();
    RuntimePlaybackCapabilities.withVideoEngine('gstreamer', () {
      expect(VideoDecodeCapabilities.directPlayVideoCodecs, containsAll(['hevc', 'vp9']));
      expect(VideoDecodeCapabilities.transcodeVideoCodecs, [RankedVideoCodec.hevc, RankedVideoCodec.h264]);
      expect(VideoDecodeCapabilities.systemContainers, {'mp4', 'mkv'});
      expect(VideoDecodeCapabilities.canOpenDolbyVisionBaseLayer('hevc', 'MKV'), isTrue);
      expect(VideoDecodeCapabilities.canOpenDolbyVisionBaseLayer('hevc', 'ts'), isFalse);
      expect(VideoDecodeCapabilities.sourceDecoderUnavailable('av1'), isTrue);
      expect(VideoDecodeCapabilities.sourceDecoderUnavailable('h265'), isFalse);
      expect(VideoDecodeCapabilities.sourceDecoderUnavailable('theora'), isFalse);
    });
  });

  test('HDR10 base-layer routing uses the active backend rather than the desktop host', () {
    bool canOpen(String engine, String container) => RuntimePlaybackCapabilities.withVideoEngine(
      engine,
      () => VideoDecodeCapabilities.canOpenDolbyVisionBaseLayer('hevc', container),
    );

    expect(canOpen('mpv', 'mkv'), isTrue);
    expect(canOpen('tvmpv', 'mkv'), isTrue);
    expect(canOpen('tizen', 'mkv'), isTrue);
    expect(canOpen('tizen', 'webm'), isFalse);
    expect(canOpen('gstreamer', 'mkv'), isFalse);
    expect(canOpen('mediaplayer', 'mkv'), isFalse);
    expect(canOpen('webos', 'mkv'), isFalse);
  });

  test('bundled-engine recovery requires a compatible base layer or an eligible Profile 5 renderer', () {
    bool canTry(MediaDisplayCriteria? source, {String engine = 'mpv', bool mayInitializeLinuxRenderer = true}) =>
        VideoDecodeCapabilities.canTryDolbyVisionWithPlayer(
          source,
          engine: engine,
          container: 'mkv',
          mayInitializeLinuxRenderer: mayInitializeLinuxRenderer,
        );

    const profile5 = MediaDisplayCriteria(doviProfile: 5, doviRpuPresent: true);
    expect(canTry(profile5), isTrue);
    expect(canTry(profile5, engine: 'tvmpv'), isFalse);
    expect(canTry(const MediaDisplayCriteria(doviProfile: 5, doviRpuPresent: false)), isFalse);
    expect(canTry(const MediaDisplayCriteria(doviProfile: 5, doviCompatibilityId: 1)), isFalse);
    expect(canTry(const MediaDisplayCriteria(doviProfile: 7, doviCompatibilityId: 6)), isTrue);
    expect(canTry(const MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: 4), engine: 'tvmpv'), isTrue);
    expect(canTry(const MediaDisplayCriteria(doviProfile: 10, doviCompatibilityId: 0)), isFalse);
    expect(canTry(const MediaDisplayCriteria(doviProfile: 20)), isFalse);
    expect(canTry(null), isFalse);
    if (Platform.isLinux) expect(canTry(profile5, mayInitializeLinuxRenderer: false), isFalse);
  });

  test('Android alternate player uses an exact enabled native Dolby Vision profile', () async {
    resetSharedPreferencesForTest();
    final settings = await SettingsService.getInstance();
    VideoDecodeCapabilities.debugReset(supportedNativeDolbyVisionProfiles: const {10});
    bool canTry(MediaDisplayCriteria source) =>
        VideoDecodeCapabilities.canTryDolbyVisionWithPlayer(source, engine: 'exoplayer', container: 'mp4');

    const profile10 = MediaDisplayCriteria(doviProfile: 10, doviCompatibilityId: 0, doviRpuPresent: true);
    expect(canTry(profile10), isTrue);
    expect(canTry(const MediaDisplayCriteria(doviProfile: 9)), isFalse);
    expect(canTry(const MediaDisplayCriteria(doviProfile: 10, doviRpuPresent: false)), isFalse);
    await settings.write(SettingsService.disableDolbyVision, true);
    expect(canTry(profile10), isFalse);
  });

  test('LG allows an SDR base layer only for its supported codec and container', () {
    RuntimePlaybackCapabilities.withVideoEngine('webos', () {
      bool canOpen(String codec, String container, DolbyVisionBaseLayer base) =>
          VideoDecodeCapabilities.canOpenDolbyVisionBaseLayer(codec, container, baseLayer: base);

      expect(canOpen('hevc', 'MKV', DolbyVisionBaseLayer.sdr), isTrue);
      expect(canOpen('h264', 'mp4', DolbyVisionBaseLayer.sdr), isTrue);
      expect(canOpen('hevc', 'mp4', DolbyVisionBaseLayer.hdr10), isFalse);
      expect(canOpen('hevc', 'mp4', DolbyVisionBaseLayer.hlg), isFalse);
      expect(canOpen('hevc', 'avi', DolbyVisionBaseLayer.sdr), isFalse);
      expect(canOpen('av1', 'mp4', DolbyVisionBaseLayer.sdr), isFalse);
    });
  });

  test('a missing codec entry counts as no hardware decoder', () async {
    stubProbe(<String, Object?>{'hevc': true});

    await VideoDecodeCapabilities.getInstance();

    expect(acceptsAv1(), isFalse);
  });

  // Keep the default mpv transcode list when the platform probe is unavailable.
  test('an unanswered probe keeps both codecs advertised', () async {
    stubProbe(null);

    await VideoDecodeCapabilities.getInstance();

    expect(acceptsHevc(), isTrue);
    expect(acceptsAv1(), isTrue);
    expect(VideoDecodeCapabilities.describeSync(), 'unprobed');
  });

  test('a failed probe keeps both codecs advertised', () async {
    stubProbe(PlatformException(code: 'error', message: 'MediaCodecList exploded'));

    await VideoDecodeCapabilities.getInstance();

    expect(acceptsHevc(), isTrue);
    expect(acceptsAv1(), isTrue);
    expect(VideoDecodeCapabilities.describeSync(), 'unprobed');
    expect(VideoDecodeCapabilities.supportedNativeDolbyVisionProfiles, isEmpty);
    expect(VideoDecodeCapabilities.describeDolbyVisionProfilesSync(), 'unreported');
  });

  test('an older native build with no Dolby Vision profile field fails closed', () async {
    stubProbe(<String, Object?>{'hevc': true, 'av1': true});

    await VideoDecodeCapabilities.getInstance();

    expect(VideoDecodeCapabilities.supportedNativeDolbyVisionProfiles, isEmpty);
    expect(VideoDecodeCapabilities.describeDolbyVisionProfilesSync(), 'unreported');
  });

  test('the probe runs once and is shared by concurrent callers', () async {
    final calls = stubProbe(<String, Object?>{'hevc': false, 'av1': false});

    final instances = await (VideoDecodeCapabilities.getInstance(), VideoDecodeCapabilities.getInstance()).wait;

    expect(calls, ['getVideoDecodeCapabilities']);
    expect(identical(instances.$1, instances.$2), isTrue);
    expect(acceptsHevc(), isFalse);
    expect(VideoDecodeCapabilities.describeSync(), 'hevc=none av1=none');
  });

  test('ExoPlayer uses Android codec enumeration and checks the selected format', () async {
    RuntimePlaybackCapabilities.activeVideoEngine = 'exoplayer';
    addTearDown(RuntimePlaybackCapabilities.reset);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(deviceChannel, (call) async {
      if (call.method == 'getVideoDecodeCapabilities') {
        return {
          'hevc': true,
          'av1': false,
          'videoCodecs': ['h264', 'hevc', 'vp9'],
        };
      }
      expect(call.method, 'isNativeVideoFormatSupported');
      expect(call.arguments, {
        'codec': 'hevc',
        'width': 3840,
        'height': 2160,
        'fps': 59.94,
        'profile': 'Main 10',
        'bitDepth': 10,
      });
      return false;
    });
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(deviceChannel, null));
    await VideoDecodeCapabilities.getInstance();
    expect(VideoDecodeCapabilities.directPlayVideoCodecs, ['h264', 'hevc', 'vp9']);
    expect(VideoDecodeCapabilities.canOpenDolbyVisionBaseLayer('hevc', 'mkv'), isTrue);
    expect(VideoDecodeCapabilities.canOpenDolbyVisionBaseLayer('hevc', 'avi'), isFalse);
    expect(
      await VideoDecodeCapabilities.sourceFormatUnavailable(
        'h265',
        const MediaDisplayCriteria(width: 3840, height: 2160, fps: 59.94, codecProfile: 'Main 10', bitDepth: 10),
      ),
      isTrue,
    );
  });

  group('user refusals (#2443)', () {
    setUp(() async {
      resetSharedPreferencesForTest();
      SettingsService.resetForTesting();
      await SettingsService.getInstance();
    });

    Future<void> refuse(List<String> ids) => SettingsService.instance.write(SettingsService.refusedVideoCodecs, ids);

    // Desktop's probe never answers, so a refusal is the only thing that can
    // narrow the list there — and it must, or a weak machine keeps being
    // handed a codec it cannot decode.
    test('a refused codec is dropped without narrowing the ranked order', () async {
      stubProbe(null);
      await VideoDecodeCapabilities.getInstance();
      await refuse(['hevc']);

      expect(acceptsHevc(), isFalse);
      expect(acceptsAv1(), isTrue);
      expect(VideoDecodeCapabilities.transcodeVideoCodecs, [RankedVideoCodec.av1, RankedVideoCodec.h264]);
    });

    test('H.264 stays accepted even when stored as refused', () async {
      await refuse(['av1', 'hevc', 'h264']);

      expect(VideoDecodeCapabilities.isRefusedByUser(RankedVideoCodec.h264), isFalse);
      expect(VideoDecodeCapabilities.transcodeVideoCodecs, [RankedVideoCodec.h264]);
    });

    test('a refusal and a missing hardware decoder each remove their own codec', () async {
      stubProbe(<String, Object?>{'hevc': true, 'av1': false});
      await VideoDecodeCapabilities.getInstance();
      await refuse(['hevc']);

      expect(VideoDecodeCapabilities.transcodeVideoCodecs, [RankedVideoCodec.h264]);
      // Only the refusal counts as the user's: Plex gates direct play on it alone.
      expect(VideoDecodeCapabilities.isRefusedByUser(RankedVideoCodec.hevc), isTrue);
      expect(VideoDecodeCapabilities.isRefusedByUser(RankedVideoCodec.av1), isFalse);
    });

    test('a changed refusal applies without re-probing', () async {
      await refuse(['av1']);
      expect(acceptsAv1(), isFalse);

      await refuse(const []);
      expect(acceptsAv1(), isTrue);
    });
  });
}
