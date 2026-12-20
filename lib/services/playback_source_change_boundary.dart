import 'playback_open_outcome.dart';

/// Whether a source change can continue after the current replacement load.
enum PlaybackSourceChangeBoundary { ready, busy, superseded }

/// Keeps a second media source request behind the current file's load
/// boundary. [Player.open] can accept a replacement URL before its file has
/// loaded, so opening another source immediately can cancel a server
/// transcode that the first replacement still needs.
Future<PlaybackSourceChangeBoundary> awaitPlaybackSourceChangeBoundary({
  required PlaybackOpenOutcome? activeOpen,
  required bool activeAttemptIsCurrent,
  required bool firstFrameRendered,
  required bool activePlaybackIsTranscoding,
  required bool Function() isSourceSwitchCurrent,
}) async {
  if (activeOpen == null || !activeAttemptIsCurrent || firstFrameRendered) {
    return PlaybackSourceChangeBoundary.ready;
  }
  if (activeOpen.failed || activeOpen.isAborted) return PlaybackSourceChangeBoundary.busy;
  if (activeOpen.isSettled) return PlaybackSourceChangeBoundary.ready;
  // Only a still-loading server transcode can be canceled by a second source
  // request. Direct-play opens and transcodes that have not reached the
  // backend's file-start boundary do not have a segment race to protect.
  if (!activePlaybackIsTranscoding || !activeOpen.hasStarted) return PlaybackSourceChangeBoundary.ready;

  final fileLoaded = await activeOpen.fileLoaded;
  if (!isSourceSwitchCurrent()) return PlaybackSourceChangeBoundary.superseded;
  return fileLoaded ? PlaybackSourceChangeBoundary.ready : PlaybackSourceChangeBoundary.busy;
}
