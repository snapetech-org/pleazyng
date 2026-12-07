part of 'motion_processing_service.dart';

/// Why the desktop Neural filter did not attach to the open video.
enum NeuralSourceRejection { resolution, codec, dynamicRange, frameRate, interlaced, runtime }

/// What a desktop motion-smoothing change actually left running, so the UI
/// can confirm it on screen instead of closing silently.
final class MotionSmoothingOutcome {
  final MotionProcessingMode requested;
  final MotionProcessingProvider provider;
  final NeuralSourceRejection? neuralRejection;

  /// Source detail for [neuralRejection], such as `1920×800` or `HEVC`.
  final String? rejectionDetail;
  final double? sourceFps;
  final double? displayFps;

  const MotionSmoothingOutcome({
    required this.requested,
    required this.provider,
    this.neuralRejection,
    this.rejectionDetail,
    this.sourceFps,
    this.displayFps,
  });

  /// MPV blending only changes the frames around each source-frame boundary.
  /// When the display shows every source frame a whole number of times
  /// (24 fps on 120 Hz, say), there is no judder to smooth and the picture
  /// looks nearly identical to Off.
  bool get blendIsSubtle {
    final source = sourceFps;
    final display = displayFps;
    if (provider != MotionProcessingProvider.mpv || source == null || display == null || source <= 0) return false;
    final ratio = display / source;
    return ratio >= 1.995 && (ratio - ratio.round()).abs() <= ratio.round() * 0.0015;
  }
}

@visibleForTesting
(NeuralSourceRejection, String?)? desktopNeuralSourceRejection(MediaVersion version) {
  final (width, height) = (version.width, version.height);
  if (!((width == 1280 && height == 720) || (width == 1920 && height == 1080))) {
    return (NeuralSourceRejection.resolution, width != null && height != null ? '$width×$height' : null);
  }
  final streams = version.parts
      .expand((part) => part.streams)
      .where((stream) => stream.kind == MediaStreamKind.video)
      .toList(growable: false);
  final video = streams.firstWhere(
    (stream) => stream.selected,
    orElse: () => streams.length == 1 ? streams.single : const MediaStream(id: '', kind: MediaStreamKind.unknown),
  );
  if (video.kind != MediaStreamKind.video || video.interlaced != false) {
    return (NeuralSourceRejection.interlaced, null);
  }
  if (video.hdr || video.dolbyVision) return (NeuralSourceRejection.dynamicRange, null);
  final codec = (video.codec ?? version.videoCodec ?? '').toLowerCase();
  if (!const {'h264', 'avc', 'avc1'}.contains(codec)) {
    return (NeuralSourceRejection.codec, codec.isEmpty ? null : codec.toUpperCase());
  }
  final fps = video.frameRate;
  if (fps == null || ((fps - 24).abs() > 0.1 && (fps - 30).abs() > 0.1)) {
    return (NeuralSourceRejection.frameRate, fps?.toStringAsFixed(3));
  }
  return null;
}

/// Describes the motion path now running on a desktop MPV player, or null on
/// platforms whose providers report through their own native paths.
Future<MotionSmoothingOutcome?> describeMotionSmoothingOutcome(Player player, MotionProcessingMode requested) async {
  if (!MotionProcessingService._isDesktopPmePlatform || player.playerType != 'mpv') return null;
  String? interpolation;
  double? sourceFps;
  double? displayFps;
  try {
    final values = await Future.wait([
      player.getProperty('interpolation'),
      player.getProperty('container-fps'),
      player.getProperty('display-fps'),
    ]).timeout(const Duration(seconds: 1));
    interpolation = values[0];
    sourceFps = double.tryParse(values[1] ?? '');
    displayFps = double.tryParse(values[2] ?? '');
  } catch (_) {
    // Missing renderer telemetry leaves the outcome without rates.
  }
  final provider = MotionProcessingService._desktopPmeActive[player] == true
      ? MotionProcessingProvider.neural
      : interpolation == 'yes'
      ? MotionProcessingProvider.mpv
      : MotionProcessingProvider.off;
  final rejection = requested.usesNeuralInterpolation && provider != MotionProcessingProvider.neural
      ? MotionProcessingService._neuralRejection[player]
      : null;
  return MotionSmoothingOutcome(
    requested: requested,
    provider: provider,
    neuralRejection: rejection?.$1,
    rejectionDetail: rejection?.$2,
    sourceFps: sourceFps,
    displayFps: displayFps,
  );
}

/// Generated Neural frames reported by an attached desktop filter, or null
/// when no desktop Neural filter is attached.
Future<int?> desktopNeuralGeneratedFrames(Player player) async {
  if (MotionProcessingService._desktopPmeActive[player] != true) return null;
  try {
    final value = await player
        .getProperty('vf-metadata/plezy-pme/generated-frames')
        .timeout(const Duration(seconds: 1));
    return int.tryParse(value ?? '') ?? 0;
  } catch (_) {
    // A filter that cannot report output has not shown generated frames.
    return 0;
  }
}
