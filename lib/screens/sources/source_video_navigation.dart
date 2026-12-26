import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../media/play_queue.dart';
import '../../providers/playback_state_provider.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../sources/source_playback.dart';
import '../../sources/source_video_session.dart';
import '../../services/parental_controls_service.dart';
import '../video_player_screen.dart';

/// Shared entry point for file-source video, including video podcast episodes.
Future<void> openSourceVideo(
  BuildContext context,
  SourceEntry entry,
  List<PublicationFile> files, {
  Duration? startAt,
}) async {
  final sources = context.read<SourceController>();
  final playbackState = context.read<PlaybackStateProvider>();
  final sourcePlayback = context.read<SourcePlayback>();
  final session = await SourceVideoSession.open(sources, entry, files);
  try {
    if (!context.mounted || !session.valid) {
      throw const SourceException(SourceFailure.cancelled);
    }
    if (!await ParentalControlsService.ensurePlaybackAllowed(
      context,
      contentRating: session.items.first.contentRating,
    )) {
      return;
    }
    if (!context.mounted || !session.valid) {
      throw const SourceException(SourceFailure.cancelled);
    }
    await sourcePlayback.stop();
    final descriptor = await session.resolve(session.items.first);
    if (!context.mounted || !session.valid) {
      throw const SourceException(SourceFailure.cancelled);
    }
    playbackState.setPlaybackFromLocalQueue(
      LocalPlayQueue(items: session.items, currentIndex: 0),
      contextKey: session.contextKey,
      externalSourceResolvers: {for (final item in session.items) item.globalKey: session.resolve},
    );
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: 'source-video-player'),
        builder: (_) => VideoPlayerScreen(
          metadata: session.items.first,
          externalPlaybackSource: descriptor,
          initialPosition: startAt ?? descriptor.initialPosition,
        ),
      ),
    );
  } finally {
    if (playbackState.shuffleContextKey == session.contextKey) {
      playbackState.clearShuffle();
    }
    await session.close();
  }
}
