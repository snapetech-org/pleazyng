import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../screens/settings/apple_music_connector_screen.dart';
import '../../services/music/apple_music_playback_service.dart';
import '../app_icon.dart';

/// Persistent native subscription controls, shared by every navigation shell.
class AppleMusicMiniPlayer extends StatefulWidget {
  const AppleMusicMiniPlayer({super.key, this.onOpen});
  final VoidCallback? onOpen;

  @override
  State<AppleMusicMiniPlayer> createState() => _AppleMusicMiniPlayerState();
}

class _AppleMusicMiniPlayerState extends State<AppleMusicMiniPlayer> {
  final _playback = AppleMusicPlaybackService.instance;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profiles = context.read<ActiveProfileProvider?>();
    if (profiles != null) _playback.bindProfile(profiles);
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
                icon: AppIcon(_playback.playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded),
              ),
              IconButton(
                tooltip: t.companionRemote.remote.next,
                onPressed: _playback.next,
                icon: const AppIcon(Symbols.skip_next_rounded),
              ),
              IconButton(
                tooltip: t.companionRemote.remote.stop,
                onPressed: _playback.stop,
                icon: const AppIcon(Symbols.stop_rounded),
              ),
            ],
          ),
        ),
      );
    },
  );
}
