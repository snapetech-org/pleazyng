part of 'motion_processing_service.dart';

// Attaching the desktop plezy-pme filter, with either a Neural model or the
// motion-vector engine, and the sources each engine accepts.

/// Progressive 24/30 fps source envelopes for native-size motion vectors.
/// UHD and HDR require the native YUV OpenCL filter ABI; an older binary or
/// unavailable GPU keeps MPV blending. Dolby Vision requires reconstruction
/// before warping and stays on the renderer's metadata-aware blend path.
@visibleForTesting
bool desktopMotionVectorSourceSupported(MediaVersion version) {
  final (width, height) = (version.width, version.height);
  if (width == null ||
      height == null ||
      width < 256 ||
      height < 144 ||
      width > 4096 ||
      height > 2160 ||
      width.isOdd ||
      height.isOdd) {
    return false;
  }
  return _motionFilterStreamRejection(version, nativeDepthVectors: true) == null;
}

(NeuralSourceRejection, String?)? _motionFilterStreamRejection(
  MediaVersion version, {
  bool nativeDepthVectors = false,
}) {
  final video = MotionProcessingService._selectedMotionVideo(version);
  if (video == null || video.interlaced != false) return (NeuralSourceRejection.interlaced, null);
  if (video.dolbyVision || (!nativeDepthVectors && video.hdr)) return (NeuralSourceRejection.dynamicRange, null);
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
  final nativeDepthVectors =
      vectors &&
      ((selectedVersion.width ?? 0) > 1920 ||
          (selectedVersion.height ?? 0) > 1088 ||
          MotionProcessingService._selectedMotionVideo(selectedVersion)?.hdr == true);
  final letterbox =
      !vectors &&
      !((selectedVersion.width == 1280 && selectedVersion.height == 720) ||
          (selectedVersion.width == 1920 && selectedVersion.height == 1080));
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

    // Native-depth synthesis estimates flow from copied hardware-decoder
    // frames, then converts only the planar layout while retaining bit depth
    // and color metadata. Legacy Neural/vector filters use software YUV420P.
    // Set codec flags before changing hwdec because MPV can reopen it then.
    await player.setProperty(
      'vd-lavc-o',
      MotionProcessingService._withExportMotionVectors(original.decoderOptions ?? ''),
    );
    await player.setProperty('hwdec', nativeDepthVectors ? 'auto-copy' : 'no');
    // The vector engine is cheap enough to fill every display phase; the
    // filter sheds phases on its own if the CPU falls behind.
    final filterOptions =
        (runtime == null || model == null
                ? {'engine': 'vectors', 'preset': 'quality', if (nativeDepthVectors) 'full-resolution': 'yes'}
                : {
                    'model': model.path,
                    'runtime': runtime.ortLibrary,
                    'providers': runtime.providerManifest,
                    'pme-library': runtime.pmeLibrary,
                    'preset': neuralPreset.name,
                    'allow-cpu': 'yes',
                    'require-neural': 'yes',
                    if (letterbox) 'letterbox': 'yes',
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
