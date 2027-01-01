import 'dart:async';

import 'package:flutter/material.dart';

import '../../../media/media_item.dart';
import '../../../screens/music/music_discovery_screen.dart';
import '../../../screens/music/music_driving_screen.dart';
import '../../../screens/music/now_playing_screen.dart';

import 'package:provider/provider.dart';

import '../../../services/music/music_playback_service.dart';
import '../../../utils/music_navigation.dart';
import '../../../utils/provider_extensions.dart';
import '../../../karaoke/karaoke_screen.dart';
import '../../../widgets/media_context_menu.dart';
import '../../../widgets/music/music_visualizer.dart';
import '../detail/ng_more_panel.dart';
import 'ng_music_panels.dart';
import 'ng_speakers_panel.dart';
import 'ng_player_page.dart';
import 'ng_visualizer_page.dart';
import 'ng_music_toast.dart';
import '../theme/ng_classic_theme.dart';

/// The app's player actions: Keith's `MusicPlaybackService`, queue sheet, device picker, sleep timer, karaoke and
/// his own player screen as the last resort.
class AppNgPlayerActions extends NgPlayerActions {
  const AppNgPlayerActions(this.service);

  final MusicPlaybackService service;

  @override
  Future<void> togglePlay() => service.togglePlayPause();
  @override
  Future<void> stop() => service.stop();
  @override
  Future<void> previous() => service.previous();
  @override
  Future<void> next() => service.next();
  @override
  void toggleShuffle() => service.toggleShuffle();
  @override
  void cycleRepeat() => service.setRepeatMode(switch (service.repeatMode) {
    MusicRepeatMode.off => MusicRepeatMode.all,
    MusicRepeatMode.all => MusicRepeatMode.one,
    MusicRepeatMode.one => MusicRepeatMode.off,
  });
  @override
  Future<void> seekTo(Duration position) => service.seek(position);
  @override
  Future<void> jumpTo(int queueIndex) => service.jumpTo(queueIndex);

  @override
  Future<void> openQueue(BuildContext context) => showNgQueue(context, context.read<MusicPlaybackService>());
  @override
  Future<void> openSpeakers(BuildContext context) => showNgSpeakers(context);

  @override
  Future<void> Function()? openArtist(BuildContext context, MediaItem track) {
    final id = track.grandparentId;
    final client = context.getMediaClientForItemOrNull(track);
    if (id == null || id.isEmpty || client == null) return null;
    return () => openArtistById(context, client, id);
  }

  @override
  Future<void> Function()? openAlbum(BuildContext context, MediaItem track) {
    final id = track.parentId;
    final client = context.getMediaClientForItemOrNull(track);
    if (id == null || id.isEmpty || client == null) return null;
    return () async {
      final album = await client.fetchItem(id);
      if (album != null && context.mounted) await navigateToAlbum(context, album);
    };
  }

  @override
  Future<void> discovery(BuildContext context, MediaItem track) => openMusicDiscovery(context, track);
  @override
  Future<void> signalPath(BuildContext context) => showNgSignalPath(context, context.read<MusicPlaybackService>());
  @override
  Future<void> driving(BuildContext context) => openMusicDriving(context);
  @override
  Future<void> karaoke(BuildContext context, MediaItem track) => openKaraoke(context, media: track);

  @override
  String sleepCurrent() {
    if (!service.sleepTimerActive) return 'off';
    if (service.sleepTimerEndOfTrack) return 'end';
    return '${service.sleepTimerDuration?.inMinutes ?? 0}';
  }

  @override
  void setSleep(String id) {
    switch (id) {
      case 'off':
        service.setSleepTimer(null);
      case 'end':
        service.setSleepTimer(null, endOfTrack: true);
      default:
        final minutes = int.tryParse(id);
        if (minutes != null) service.setSleepTimer(Duration(minutes: minutes));
    }
  }

  @override
  Widget? visualizer(BuildContext context, MediaItem track) => _Visualizer(service: service, track: track);

  @override
  Future<bool> openVisualizer(BuildContext context, MediaItem track) async {
    var preset = MusicVisualizerPreset.bloom;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => StatefulBuilder(
          builder: (context, setState) => NgVisualizerPage(
            title: track.displayTitle,
            artist: track.trackArtistTitle,
            scene: (controller) => MusicVisualizer(
              service: service,
              trackKey: track.globalKey,
              duration: service.duration ?? Duration.zero,
              preset: preset,
              controller: controller,
              showChrome: false,
              onPresetChanged: (p) => setState(() => preset = p),
            ),
          ),
        ),
      ),
    );
    return true;
  }

  @override
  void openClassic(BuildContext context) {
    final theme = ngClassicTheme(context);
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: kNowPlayingRouteName),
          builder: (_) => Theme(data: theme, child: const NowPlayingScreen()),
        ),
      ),
    );
  }

  @override
  Widget decorate(BuildContext context, MediaItem track, Widget child) => MediaContextMenu(
    item: track,
    presenter: (context, _, choices) => showNgMorePanel(
      context,
      title: track.displayTitle,
      info: NgMoreInfo(subtitle: track.trackArtistTitle ?? ''),
      choices: choices,
    ),
    child: child,
  );

  @override
  void showMenu(BuildContext focusContext) =>
      focusContext.findAncestorStateOfType<MediaContextMenuState>()?.showContextMenu(focusContext);

  @override
  void tell(BuildContext context, String message) {
    showNgMusicToast(context, message);
  }
}

class _Visualizer extends StatefulWidget {
  const _Visualizer({required this.service, required this.track});

  final MusicPlaybackService service;
  final MediaItem track;

  @override
  State<_Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<_Visualizer> {
  MusicVisualizerPreset _preset = MusicVisualizerPreset.bloom;

  @override
  Widget build(BuildContext context) => MusicVisualizer(
    service: widget.service,
    trackKey: widget.track.globalKey,
    duration: widget.service.duration ?? Duration.zero,
    preset: _preset,
    onPresetChanged: (p) => setState(() => _preset = p),
  );
}
