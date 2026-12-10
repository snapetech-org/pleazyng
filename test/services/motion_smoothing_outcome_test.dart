import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_part.dart';
import 'package:plezy/media/media_stream.dart';
import 'package:plezy/media/media_version.dart';
import 'package:plezy/models/motion_processing_mode.dart';
import 'package:plezy/services/motion_processing_service.dart';
import 'package:plezy/widgets/motion_smoothing_feedback.dart';

MediaVersion _version({
  int width = 1920,
  int height = 1080,
  String codec = 'h264',
  double frameRate = 23.976,
  bool hdr = false,
  bool dolbyVision = false,
  bool? interlaced = false,
}) => MediaVersion(
  id: 'file',
  width: width,
  height: height,
  parts: [
    MediaPart(
      id: 'part',
      streams: [
        MediaStream(
          id: 'video',
          kind: MediaStreamKind.video,
          codec: codec,
          frameRate: frameRate,
          hdr: hdr,
          dolbyVision: dolbyVision,
          interlaced: interlaced,
        ),
      ],
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  test('automatic HDR motion selection requires a real native output and leaves DV on its native route', () async {
    const channel = MethodChannel('org.snapetech.pleazyng/system_video');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var available = false;
    var probes = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'hdrMotionAvailable');
      probes++;
      return available;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await MotionProcessingService.supportsTvMotionPlayback(_version(hdr: true)), isFalse);
    available = true;
    expect(await MotionProcessingService.supportsTvMotionPlayback(_version(hdr: true)), isTrue);
    expect(await MotionProcessingService.supportsTvMotionPlayback(_version(hdr: true, dolbyVision: true)), isFalse);
    expect(await MotionProcessingService.supportsTvMotionPlayback(_version()), isTrue);
    expect(probes, 2);
  });

  test('TV synthesis admits native UHD SDR without claiming HDR texture output', () {
    expect(MotionProcessingService.supportsTvMotionSource(_version(width: 3840, height: 2160)), isTrue);
    expect(MotionProcessingService.supportsTvMotionSource(_version(width: 3840, height: 1600)), isTrue);
    expect(MotionProcessingService.supportsTvMotionSource(_version(width: 3840, height: 2160, hdr: true)), isFalse);
    expect(MotionProcessingService.supportsTvMotionSource(_version(width: 7680, height: 4320)), isFalse);
    expect(
      MotionProcessingService.supportsTvMotionSource(
        _version(width: 3840, height: 2160, hdr: true),
        nativeHdrOutput: true,
      ),
      isTrue,
    );
    expect(
      MotionProcessingService.supportsTvMotionSource(
        _version(width: 3840, height: 2160, hdr: true, dolbyVision: true),
        nativeHdrOutput: true,
      ),
      isFalse,
    );
    expect(
      MotionProcessingService.supportsTvMotionSource(
        _version(width: 4096, height: 2160, hdr: true),
        nativeHdrOutput: true,
      ),
      isFalse,
    );
    expect(
      MotionProcessingService.supportsTvMotionSource(
        _version(width: 2160, height: 3840, hdr: true),
        nativeHdrOutput: true,
      ),
      isFalse,
    );
  });

  group('desktopNeuralSourceRejection', () {
    test('accepts progressive SDR at 1080p and 720p in any codec', () {
      expect(desktopNeuralSourceRejection(_version()), isNull);
      expect(desktopNeuralSourceRejection(_version(width: 1280, height: 720, frameRate: 29.97)), isNull);
      expect(desktopNeuralSourceRejection(_version(codec: 'hevc')), isNull);
    });

    test('fits cropped sources without stretching and rejects unsupported dimensions', () {
      expect(desktopNeuralSourceRejection(_version(height: 800)), isNull);
      expect(desktopNeuralSourceRejection(_version(width: 1280, height: 536)), isNull);
      expect(desktopNeuralSourceRejection(_version(width: 1919)), (NeuralSourceRejection.resolution, '1919×1080'));
      expect(desktopNeuralSourceRejection(_version(width: 3840, height: 2160)), (
        NeuralSourceRejection.resolution,
        '3840×2160',
      ));
    });

    test('names the property that blocks Neural', () {
      expect(desktopNeuralSourceRejection(_version(hdr: true)), (NeuralSourceRejection.dynamicRange, null));
      expect(desktopNeuralSourceRejection(_version(interlaced: null)), (NeuralSourceRejection.interlaced, null));
      expect(desktopNeuralSourceRejection(_version(frameRate: 25)), (NeuralSourceRejection.frameRate, '25.000'));
    });
  });

  group('desktopMotionVectorSourceSupported', () {
    test('takes any SDR progressive 24/30 fps source up to 1080p', () {
      expect(desktopMotionVectorSourceSupported(_version(height: 800, codec: 'hevc')), isTrue);
      expect(desktopMotionVectorSourceSupported(_version(width: 1280, height: 536, codec: 'av1')), isTrue);
    });

    test('takes native UHD HDR while refusing unprocessed DV and unsupported sources', () {
      expect(desktopMotionVectorSourceSupported(_version(width: 3840, height: 2160)), isTrue);
      expect(desktopMotionVectorSourceSupported(_version(width: 3840, height: 1600, hdr: true)), isTrue);
      expect(desktopMotionVectorSourceSupported(_version(hdr: true)), isTrue);
      expect(desktopMotionVectorSourceSupported(_version(hdr: true, dolbyVision: true)), isFalse);
      expect(desktopMotionVectorSourceSupported(_version(width: 7680, height: 4320)), isFalse);
      expect(desktopMotionVectorSourceSupported(_version(interlaced: null)), isFalse);
      expect(desktopMotionVectorSourceSupported(_version(frameRate: 25)), isFalse);
    });
  });

  group('motionSmoothingOutcomeMessage', () {
    test('confirms generated frames for motion-compensated smoothing', () {
      const outcome = MotionSmoothingOutcome(
        requested: MotionProcessingMode.mpv,
        provider: MotionProcessingProvider.mpv,
        motionCompensated: true,
        sourceFps: 23.976025,
        displayFps: 119.956,
      );
      expect(outcome.blendIsSubtle, isFalse);
      expect(motionSmoothingOutcomeMessage(outcome), startsWith('Motion-compensated smoothing is on'));
    });

    test('warns that blending is nearly invisible at a whole-number cadence', () {
      const outcome = MotionSmoothingOutcome(
        requested: MotionProcessingMode.mpv,
        provider: MotionProcessingProvider.mpv,
        sourceFps: 23.976025,
        displayFps: 119.956,
      );
      expect(outcome.blendIsSubtle, isTrue);
      expect(motionSmoothingOutcomeMessage(outcome), contains('look almost the same'));
    });

    test('reports ordinary blending at an uneven cadence', () {
      const outcome = MotionSmoothingOutcome(
        requested: MotionProcessingMode.mpv,
        provider: MotionProcessingProvider.mpv,
        sourceFps: 24,
        displayFps: 60,
      );
      expect(outcome.blendIsSubtle, isFalse);
      expect(motionSmoothingOutcomeMessage(outcome), 'MPV frame blending is on (24 fps on a 60 Hz display).');
    });

    test('explains why Neural fell back to motion vectors', () {
      const outcome = MotionSmoothingOutcome(
        requested: MotionProcessingMode.neural,
        provider: MotionProcessingProvider.mpv,
        motionCompensated: true,
        neuralRejection: NeuralSourceRejection.resolution,
        rejectionDetail: '3840×2160',
        sourceFps: 24,
        displayFps: 60,
      );
      expect(
        motionSmoothingOutcomeMessage(outcome),
        "Neural can't run on this video: ${t.settings.neuralRejectedResolution} (3840×2160). "
        'Motion-compensated smoothing is on: generating in-between frames for 24 fps on a 60 Hz display.',
      );
    });

    test('confirms Off and Neural', () {
      expect(
        motionSmoothingOutcomeMessage(
          const MotionSmoothingOutcome(requested: MotionProcessingMode.off, provider: MotionProcessingProvider.off),
        ),
        'Motion smoothing is off.',
      );
      expect(
        motionSmoothingOutcomeMessage(
          const MotionSmoothingOutcome(
            requested: MotionProcessingMode.neural,
            provider: MotionProcessingProvider.neural,
          ),
        ),
        'Neural motion smoothing is starting.',
      );
    });
  });
}
