part of 'motion_processing_service.dart';

// Attaching the desktop plezy-pme filter, with either a Neural model or the
// motion-vector engine, and the sources each engine accepts.

/// Whether the motion-vector filter can run on [version]: progressive SDR at
/// 24 or 30 fps, no larger than 1920×1088. Any codec works; the filter
/// estimates vectors when the decoder exports none.
@visibleForTesting
bool desktopMotionVectorSourceSupported(MediaVersion version) {
  final (width, height) = (version.width, version.height);
  if (width == null || height == null || width < 256 || height < 144 || width > 1920 || height > 1088) return false;
  return _motionFilterStreamRejection(version) == null;
}

(NeuralSourceRejection, String?)? _motionFilterStreamRejection(MediaVersion version) {
  final video = MotionProcessingService._selectedMotionVideo(version);
  if (video == null || video.interlaced != false) return (NeuralSourceRejection.interlaced, null);
  if (video.hdr || video.dolbyVision) return (NeuralSourceRejection.dynamicRange, null);
  final fps = video.frameRate;
  if (fps == null || ((fps - 24).abs() > 0.1 && (fps - 30).abs() > 0.1)) {
    return (NeuralSourceRejection.frameRate, fps?.toStringAsFixed(3));
  }
  return null;
}

Future<bool> _configureDesktopPme(
  Player player, {
  required MediaVersion? selectedVersion,
  required NeuralInterpolationPreset neuralPreset,
  required bool isLive,
  required bool isTranscoding,
  bool vectors = false,
}) async {
  if (!MotionProcessingService._isDesktopPmePlatform ||
      player.playerType != 'mpv' ||
      isLive ||
      isTranscoding ||
      selectedVersion == null) {
    return false;
  }
  _DesktopPmeRuntime? runtime;
  File? model;
  if (vectors) {
    if (!desktopMotionVectorSourceSupported(selectedVersion)) {
      appLogger.i('MotionProcessingService: motion-vector smoothing does not support this source; blending only.');
      return false;
    }
  } else {
    final rejection = MotionProcessingService._neuralRejection[player] = desktopNeuralSourceRejection(selectedVersion);
    if (rejection != null) {
      appLogger.i(
        'MotionProcessingService: desktop Neural rejected this source: ${rejection.$1.name} ${rejection.$2 ?? ''}',
      );
      return false;
    }
    MotionProcessingService._neuralRejection[player] = (NeuralSourceRejection.runtime, null);
    runtime = await _findDesktopPmeRuntime();
    if (runtime == null) {
      appLogger.w('MotionProcessingService: desktop PME runtime bundle is not installed.');
      return false;
    }
    try {
      model = await NeuralModelPackService.ensureInstalled(neuralPreset);
    } catch (error, stackTrace) {
      appLogger.w(
        'MotionProcessingService: bundled Neural model is unavailable; playback remains on MPV smoothing.',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  try {
    var original = MotionProcessingService._desktopPmeOriginals[player];
    if (original == null) {
      original = _OriginalDesktopPmeOptions(
        hwdec: await player.getProperty('hwdec'),
        decoderOptions: await player.getProperty('vd-lavc-o'),
      );
      MotionProcessingService._desktopPmeOriginals[player] = original;
    }
    if (MotionProcessingService._desktopPmeActive[player] == true) {
      if (!await MotionProcessingService._removeDesktopPmeFilter(player)) return false;
      MotionProcessingService._desktopPmeActive[player] = false;
      MotionProcessingService._desktopPmePreset[player] = null;
    }

    // The filter requires CPU-readable YUV420P frames and uses FFmpeg's
    // exported motion vectors where the codec has them (it estimates them
    // otherwise). auto-copy may retain a hardware decoder that exports none,
    // so this route deliberately selects software decode. Set the codec
    // flags before changing hwdec because MPV can reopen the decoder then.
    await player.setProperty(
      'vd-lavc-o',
      MotionProcessingService._withExportMotionVectors(original.decoderOptions ?? ''),
    );
    await player.setProperty('hwdec', 'no');
    // The vector engine is cheap enough to fill every display phase; the
    // filter sheds phases on its own if the CPU falls behind.
    final filterOptions =
        (runtime == null || model == null
                ? const {'engine': 'vectors', 'preset': 'quality'}
                : {
                    'model': model.path,
                    'runtime': runtime.ortLibrary,
                    'providers': runtime.providerManifest,
                    'pme-library': runtime.pmeLibrary,
                    'preset': neuralPreset.name,
                    'allow-cpu': 'yes',
                    'require-neural': 'yes',
                  })
            .entries
            .map((entry) => '${entry.key}=${MotionProcessingService._escapeMpvFilterValue(entry.value)}')
            .join(':');
    await player.command(['vf', 'add', '@plezy-pme:plezy-pme=$filterOptions']);
    MotionProcessingService._desktopPmeActive[player] = true;
    MotionProcessingService._desktopPmeVectors[player] = vectors;
    if (vectors) return true;
    MotionProcessingService._neuralRejection[player] = null;
    MotionProcessingService._desktopPmePreset[player] = neuralPreset;
    MotionProcessingService._configuredNeuralModelId[player] = NeuralModelPackService.modelIdForPreset(neuralPreset);
    return true;
  } catch (error, stackTrace) {
    appLogger.w(
      'MotionProcessingService: desktop PME filter could not be attached',
      error: error,
      stackTrace: stackTrace,
    );
    await MotionProcessingService._restoreDesktopPme(player);
    return false;
  }
}
