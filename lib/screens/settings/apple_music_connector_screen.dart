import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/music/apple_music_kit_client.dart';
import '../../services/music/music_playback_service.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/focused_scroll_scaffold.dart';

class AppleMusicConnectorScreen extends StatefulWidget {
  const AppleMusicConnectorScreen({super.key, required this.client});

  final AppleMusicKitClient client;

  @override
  State<AppleMusicConnectorScreen> createState() => _AppleMusicConnectorScreenState();
}

class _AppleMusicConnectorScreenState extends State<AppleMusicConnectorScreen> with WidgetsBindingObserver {
  final _query = TextEditingController();
  bool _initialized = false;
  bool? _authorized;
  bool _busy = false;
  bool _searched = false;
  String? _profileId;
  String? _error;
  int _generation = 0;
  List<AppleMusicSong> _songs = const [];
  AppleMusicSong? _playing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) unawaited(_readAuthorization(_generation));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = context.watch<ActiveProfileProvider?>()?.activeId;
    if (_initialized && profile == _profileId) return;
    _initialized = true;
    _profileId = profile;
    if (_playing != null) unawaited(_stopSilently());
    _playing = null;
    _authorized = null;
    _error = null;
    _query.clear();
    _searched = false;
    _songs = const [];
    unawaited(_readAuthorization(++_generation));
  }

  bool _current(int generation) => mounted && generation == _generation;

  Future<void> _readAuthorization(int generation) async {
    try {
      final authorized = await widget.client.isAuthorized();
      if (_current(generation) && !_busy) {
        if (!authorized && _playing != null) unawaited(_stopSilently());
        setState(() {
          _authorized = authorized;
          if (authorized) {
            if (_error == t.services.appleMusicPermission) _error = null;
          } else {
            _playing = null;
            _songs = const [];
            _searched = false;
          }
        });
      }
    } on Object {
      if (_current(generation) && !_busy) {
        setState(() {
          _authorized = false;
          _error = t.services.appleMusicUnavailable;
        });
      }
    }
  }

  Future<void> _perform(Future<void> Function(int generation) action) async {
    if (_busy) return;
    final generation = _generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(generation);
    } on AppleMusicKitException catch (error) {
      if (_current(generation)) {
        setState(() {
          _error = switch (error.code) {
            'SUBSCRIPTION_REQUIRED' => t.services.appleMusicSubscription,
            'INVALID_OR_UNAUTHORIZED' => t.services.appleMusicPermission,
            'UNAVAILABLE' || 'CATALOG_UNAVAILABLE' || 'SUBSCRIPTION_UNAVAILABLE' => t.services.appleMusicUnavailable,
            'PLAYBACK_UNAVAILABLE' || 'SONG_NOT_FOUND' => t.messages.playbackFailed,
            _ => t.common.error,
          };
        });
      }
    } on Object {
      if (_current(generation)) setState(() => _error = t.common.error);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (generation != _generation) unawaited(_readAuthorization(_generation));
      }
    }
  }

  Future<void> _connect() => _perform((generation) async {
    final authorized = await widget.client.requestAuthorization();
    if (!_current(generation)) return;
    setState(() {
      _authorized = authorized;
      if (!authorized) _error = t.services.appleMusicPermission;
    });
  });

  Future<void> _search() {
    final term = _query.text.trim();
    if (term.isEmpty) return Future<void>.value();
    return _perform((generation) async {
      final songs = await widget.client.search(term);
      if (!_current(generation)) return;
      setState(() {
        _songs = songs;
        _searched = true;
      });
    });
  }

  Future<void> _play(AppleMusicSong song) => _perform((generation) async {
    final localPlayer = context.read<MusicPlaybackService?>();
    final canPlay = await widget.client.canPlayCatalogContent();
    if (!_current(generation)) return;
    if (!canPlay) throw const AppleMusicKitException('SUBSCRIPTION_REQUIRED');
    if (localPlayer != null && localPlayer.status != MusicPlaybackStatus.idle) await localPlayer.stop();
    if (!_current(generation)) return;
    await widget.client.play(song);
    if (_current(generation)) {
      setState(() => _playing = song);
    } else {
      await _stopSilently();
    }
  });

  Future<void> _stopSilently() async {
    try {
      await widget.client.stop();
    } on Object {
      // The native channel may already be gone when the screen closes.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    if (_playing != null) unawaited(_stopSilently());
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusedScrollScaffold(
    title: Text(t.externalAccessUi.appleMusic),
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverList.list(
          children: [
            if (_authorized == null || _busy) const LinearProgressIndicator(),
            if (_authorized == false)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(onPressed: _busy ? null : _connect, child: Text(t.common.connect)),
              ),
            if (_authorized == true) ...[
              FocusableTextField(
                controller: _query,
                enabled: !_busy,
                maxLength: 80,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: t.common.search,
                  suffixIcon: IconButton(
                    tooltip: t.common.search,
                    icon: const AppIcon(Symbols.search_rounded),
                    onPressed: _busy ? null : _search,
                  ),
                ),
                onSubmitted: (_) => _search(),
              ),
              if (_playing case final song?)
                FocusableListTile(
                  leading: const AppIcon(Symbols.music_note_rounded),
                  title: Text(song.title),
                  subtitle: Text(song.artist),
                  trailing: IconButton(
                    tooltip: t.companionRemote.remote.stop,
                    icon: const AppIcon(Symbols.stop_rounded),
                    onPressed: _busy
                        ? null
                        : () => _perform((generation) async {
                            await widget.client.stop();
                            if (_current(generation)) setState(() => _playing = null);
                          }),
                  ),
                ),
              if (_searched && _songs.isEmpty) Text(t.messages.noResultsFound),
              for (final song in _songs)
                FocusableListTile(
                  leading: const AppIcon(Symbols.play_circle_rounded),
                  title: Text(song.title),
                  subtitle: Text([song.artist, ?song.album].join(' · ')),
                  onTap: _busy ? null : () => _play(song),
                ),
            ],
            if (_error case final message?) Semantics(liveRegion: true, child: Text(message)),
          ],
        ),
      ),
    ],
  );
}
