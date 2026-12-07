import 'dart:async';

import '../i18n/strings.g.dart';
import '../models/motion_processing_mode.dart';
import '../mpv/player/player.dart';
import '../services/motion_processing_service.dart';
import '../utils/app_logger.dart';
import '../utils/snackbar_helper.dart';

/// How long the Neural filter gets to produce its first frame before the
/// player reports that it is not keeping up.
const neuralFirstFrameGrace = Duration(seconds: 6);

/// Confirms on screen what a motion-smoothing change actually left running.
/// Desktop MPV changes otherwise look identical whether they worked, fell
/// back, or changed nothing visible.
Future<void> announceMotionSmoothingOutcome(Player player, MotionProcessingMode requested) async {
  final outcome = await describeMotionSmoothingOutcome(player, requested);
  if (outcome == null) return;
  final message = motionSmoothingOutcomeMessage(outcome);
  appLogger.i(
    'Motion smoothing outcome: requested=${requested.name}, provider=${outcome.provider.name}, '
    'neural-rejection=${outcome.neuralRejection?.name}, detail=${outcome.rejectionDetail}',
  );
  showMainSnackBar(message, duration: const Duration(seconds: 6));
  if (outcome.provider != MotionProcessingProvider.neural) return;
  await Future<void>.delayed(neuralFirstFrameGrace);
  final generated = await desktopNeuralGeneratedFrames(player);
  if (generated == 0) {
    appLogger.w(
      'Motion smoothing: desktop Neural filter generated no frames within ${neuralFirstFrameGrace.inSeconds}s',
    );
    showMainSnackBar(t.settings.motionSmoothingNeuralNotKeepingUp, duration: const Duration(seconds: 8));
  }
}

String motionSmoothingOutcomeMessage(MotionSmoothingOutcome outcome) {
  String rate(double? value) => value == null ? '?' : value.toStringAsFixed(value.roundToDouble() == value ? 0 : 3);
  final source = rate(outcome.sourceFps);
  final display = rate(outcome.displayFps);
  final blend = outcome.blendIsSubtle
      ? t.settings.motionSmoothingNowMpvSubtle(source: source, display: display)
      : t.settings.motionSmoothingNowMpv(source: source, display: display);
  final rejection = outcome.neuralRejection;
  return switch (outcome.provider) {
    MotionProcessingProvider.neural => t.settings.motionSmoothingNowNeural,
    MotionProcessingProvider.off => t.settings.motionSmoothingNowOff,
    MotionProcessingProvider.mpv when rejection != null =>
      '${t.settings.motionSmoothingNeuralFellBack(reason: _rejectionText(rejection, outcome.rejectionDetail))} $blend',
    MotionProcessingProvider.mpv => blend,
  };
}

String _rejectionText(NeuralSourceRejection rejection, String? detail) {
  final reason = switch (rejection) {
    NeuralSourceRejection.resolution => t.settings.neuralRejectedResolution,
    NeuralSourceRejection.codec => t.settings.neuralRejectedCodec,
    NeuralSourceRejection.dynamicRange => t.settings.neuralRejectedDynamicRange,
    NeuralSourceRejection.frameRate => t.settings.neuralRejectedFrameRate,
    NeuralSourceRejection.interlaced => t.settings.neuralRejectedInterlaced,
    NeuralSourceRejection.runtime => t.settings.neuralRejectedRuntime,
  };
  return detail == null ? reason : '$reason ($detail)';
}
