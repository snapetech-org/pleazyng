import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../profiles/active_profile_provider.dart';
import '../../../providers/companion_remote_provider.dart';
import '../../../screens/music/music_history_screen.dart';
import '../../../services/music/music_experience.dart';
import '../../../services/music/music_library_store.dart';
import '../../../services/music/music_playback_service.dart';
import '../../../services/plex_client.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/media_server_http_client.dart';
import '../../../utils/music_navigation.dart';
import '../../core/music/ng_history_model.dart';
import 'ng_history_actions.dart';
import 'ng_music_toast.dart';

/// The history data over Keith's store (this profile's listens), the Plex server history of the music libraries and
/// the device sync: the same reads and guards as his history screen, reshaped into lists.
class AppNgHistorySource extends ChangeNotifier implements NgHistorySource {
  AppNgHistorySource(this.context)
    : _store = context.read<MusicExperience>().store,
      _companion = context.read<CompanionRemoteProvider?>() {
    _changes = _store.historyChanges.listen((_) {
      _timer ??= Timer(const Duration(milliseconds: 150), () {
        _timer = null;
        unawaited(_loadLocal(refresh: true));
      });
    });
    _companion?.addListener(_tick);
  }

  final BuildContext context;
  final MusicLibraryStore _store;
  final CompanionRemoteProvider? _companion;
  StreamSubscription<void>? _changes;
  Timer? _timer;
  bool _disposed = false;

  List<MusicHistoryEntry> _local = [];
  (int, String)? _cursor;
  int _pages = 1;
  bool _localLoading = false;
  bool _localFailed = false;
  bool _localPending = false;

  List<({String key, MediaItem item, DateTime when})> _server = [];
  int? _next = 0;
  bool _serverLoading = false;
  bool _serverFailed = false;
  int _serverIndex = 0;
  List<({String name, String libraryId, PlexClient client, Object auth})> _sources = const [];
  final _abort = AbortController();

  bool _syncing = false;

  void _tick() {
    if (!_disposed) notifyListeners();
  }

  /// Plays a server-history entry after fetching and checking it, as Keith's server history screen does.
  Future<void> playServer(BuildContext context, NgHistoryEntry entry) async {
    final source = _sources.length > _serverIndex ? _sources[_serverIndex] : null;
    if (source == null) return;
    final music = context.read<MusicPlaybackService>();
    final intent = music.beginPlayIntent();
    try {
      final item = await source.client.fetchItem(entry.item.id);
      if (!context.mounted || !music.isPlayIntentCurrent(intent)) return;
      if (item == null ||
          item.kind != MediaKind.track ||
          item.id != entry.item.id ||
          item.serverId != entry.item.serverId ||
          item.libraryId != entry.item.libraryId) {
        throw StateError('History item no longer belongs to this library');
      }
      await playTracks(
        context,
        tracks: [item],
        playContext: MusicPlayContext(title: item.displayTitle, kind: MusicPlayContextKind.tracks),
      );
    } catch (error) {
      appLogger.w('History: could not play', error: error);
      showNgMusicToast(context, t.musicExperience.error);
    }
  }

  NgHistoryActions get actions => AppNgHistoryActions(serverPlay: playServer);

  @override
  NgHistorySnapshot get snapshot {
    final counts = <String, int>{};
    for (final e in _local) {
      counts.update(e.item.globalKey, (n) => n + 1, ifAbsent: () => 1);
    }
    final seen = <String>{};
    final localEntries = [
      for (final e in _local)
        NgHistoryEntry(key: e.id, item: e.item, when: e.startedAt, plays: counts[e.item.globalKey]),
    ];
    final most = <NgHistoryEntry>[
      for (final e in localEntries)
        if (seen.add(e.item.globalKey)) e,
    ]..sort((a, b) => (b.plays ?? 0).compareTo(a.plays ?? 0));
    return NgHistorySnapshot(
      thisTv: NgHistoryList(
        entries: localEntries,
        loading: _localLoading,
        failed: _localFailed,
        hasMore: _cursor != null,
      ),
      everywhere: NgHistoryList(
        entries: [for (final e in _server) NgHistoryEntry(key: e.key, item: e.item, when: e.when)],
        loading: _serverLoading,
        failed: _serverFailed,
        hasMore: _next != null,
      ),
      mostPlayed: [
        for (final e in most)
          if ((e.plays ?? 0) > 1) e,
      ],
      serverNames: [for (final s in _sources) s.name],
      serverIndex: _serverIndex,
      syncDevice: _companion?.supportsMusicHistory == true
          ? _companion!.connectedDevice?.name ?? t.companionRemote.unknownDevice
          : null,
      syncing: _syncing,
    );
  }

  bool get _profileActive => context.mounted && context.read<ActiveProfileProvider?>()?.activeId == _store.profileId;

  @override
  Future<void> reload() async {
    _findSources();
    await Future.wait([_loadLocal(refresh: true), if (_sources.isNotEmpty) _loadServer(refresh: true)]);
  }

  void _findSources() {
    if (!_profileActive) {
      _sources = const [];
      return;
    }
    _sources = [
      for (final s in musicServerHistorySources(context, listen: false))
        (
          name: '${s.library.title} · ${s.client.serverName ?? t.common.unknown}',
          libraryId: s.library.id,
          client: s.client,
          auth: s.authentication,
        ),
    ];
    if (_serverIndex >= _sources.length) _serverIndex = 0;
  }

  Future<void> _loadLocal({bool refresh = false}) async {
    if (_disposed) return;
    if (_localLoading) {
      _localPending |= refresh;
      return;
    }
    if (!refresh && _cursor == null) return;
    _localLoading = true;
    _localFailed = false;
    _tick();
    try {
      final page = refresh ? await _store.historyWindow(_pages) : await _store.historyPage(before: _cursor);
      if (_disposed) return;
      if (!refresh) _pages++;
      _local = refresh ? page.entries : [..._local, ...page.entries];
      _cursor = page.cursor;
    } catch (error) {
      appLogger.w('History: could not load', error: error);
      _localFailed = true;
    } finally {
      _localLoading = false;
      _tick();
      if (_localPending && !_disposed) {
        _localPending = false;
        unawaited(_loadLocal(refresh: true));
      }
    }
  }

  Future<void> _loadServer({bool refresh = false}) async {
    final start = refresh ? 0 : _next;
    if (_serverLoading || start == null || _sources.isEmpty || !_profileActive) return;
    final source = _sources[_serverIndex];
    _serverLoading = true;
    _serverFailed = false;
    _tick();
    try {
      final page = await source.client.fetchMusicServerHistory(
        libraryId: source.libraryId,
        start: start,
        abort: _abort,
      );
      if (_disposed) return;
      if (refresh) _server = [];
      final have = {for (final e in _server) e.key};
      for (final entry in page.entries) {
        if (have.add(entry.id)) _server.add((key: entry.id, item: entry.item, when: entry.playedAt));
      }
      _next = page.nextStart;
    } catch (error) {
      appLogger.w('History: server history failed', error: error);
      _serverFailed = true;
    } finally {
      _serverLoading = false;
      _tick();
    }
  }

  @override
  Future<void> more(NgHistoryTab tab) async {
    switch (tab) {
      case NgHistoryTab.thisTv || NgHistoryTab.mostPlayed:
        await _loadLocal();
      case NgHistoryTab.everywhere:
        await _loadServer();
    }
  }

  @override
  Future<void> selectServer(int index) async {
    if (index == _serverIndex || index < 0 || index >= _sources.length) return;
    _serverIndex = index;
    _server = [];
    _next = 0;
    await _loadServer(refresh: true);
  }

  @override
  Future<void> sync(BuildContext context) async {
    final companion = _companion;
    if (companion == null || _syncing) return;
    _syncing = true;
    _tick();
    try {
      final ok = await companion.synchronizeMusicHistory();
      if (!ok) showNgMusicToast(context, t.musicExperience.error);
    } finally {
      _syncing = false;
      _tick();
    }
  }

  @override
  Future<void> clear() async {
    await _store.clearHistory();
    await _loadLocal(refresh: true);
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_changes?.cancel());
    _companion?.removeListener(_tick);
    _abort.abort();
    super.dispose();
  }
}
