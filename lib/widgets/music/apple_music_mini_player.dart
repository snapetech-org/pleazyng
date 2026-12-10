import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../screens/settings/apple_music_connector_screen.dart';
import '../../services/music/apple_music_playback_service.dart';

/// Persistent native subscription controls, shared by every navigation shell.
class AppleMusicMiniPlayer extends StatefulWidget {
  const AppleMusicMiniPlayer({super.key, this.onOpen});
  final VoidCallback? onOpen;

  @override
  State<AppleMusicMiniPlayer> createState() => _AppleMusicMiniPlayerState();
}

class _AppleMusicMiniPlayerState extends State<AppleMusicMiniPlayer> with WidgetsBindingObserver {
  final _playback = AppleMusicPlaybackService.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profiles = context.read<ActiveProfileProvider?>();
    if (profiles != null) _playback.bindProfile(profiles);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _playback.setVisible(state == AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _playback,
    builder: (context, _) {
      final song = _playback.current;
      if (song == null) return const SizedBox.shrink();
      return Material(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: SafeArea(
          top: false,
          bottom: false,
          child: Row(
            children: [
              Expanded(
                child: ListTile(
                  title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap:
                      widget.onOpen ??
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => AppleMusicConnectorScreen(client: _playback.client)),
                      ),
                ),
              ),
              IconButton(
                tooltip: _playback.playing ? t.common.pause : t.common.play,
                onPressed: _playback.toggle,
                icon: Icon(_playback.playing ? Icons.pause : Icons.play_arrow),
              ),
              IconButton(
                tooltip: t.companionRemote.remote.next,
                onPressed: _playback.next,
                icon: const Icon(Icons.skip_next),
              ),
              IconButton(
                tooltip: t.companionRemote.remote.stop,
                onPressed: _playback.stop,
                icon: const Icon(Icons.stop),
              ),
            ],
          ),
        ),
      );
    },
  );
}
