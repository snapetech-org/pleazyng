import 'dart:async';

import 'package:disk_usage/disk_usage.dart';
import 'package:flutter/foundation.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/ids.dart';
import '../../../media/media_item.dart';
import '../../../models/download_command.dart';
import '../../../media/media_item_types.dart';
import '../../../media/media_kind.dart';
import '../../../models/download_models.dart';
import '../../../providers/download_provider.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../providers/offline_mode_provider.dart';
import '../../../services/download_storage_service.dart';
import '../../../utils/global_key_utils.dart';
import '../../core/downloads/ng_downloads_model.dart';
import '../../core/media/ng_format.dart';

/// The app's [NgDownloadsSource]: reads Keith's [DownloadProvider] and runs his commands, so queue, pause, retry
/// and delete behave exactly as before.
class AppNgDownloadsSource extends ChangeNotifier implements NgDownloadsSource {
  AppNgDownloadsSource({required this.downloads, required this.servers, this.offline}) {
    downloads.addListener(_onChanged);
    offline?.addListener(_onChanged);
    _snapshot = _build();
    unawaited(_loadFree());
  }

  final DownloadProvider downloads;
  final MultiServerProvider servers;
  final OfflineModeProvider? offline;

  late NgDownloadsSnapshot _snapshot;
  int? _free;
  Timer? _throttle;
  bool _disposed = false;

  @override
  NgDownloadsSnapshot get snapshot => _snapshot;

  void _onChanged() {
    // Account changes invalidate open menus immediately, even if a progress
    // tick for the previous profile is still waiting.
    if (_snapshot.transferGeneration != downloads.transferGeneration) {
      _throttle?.cancel();
      _snapshot = _build();
      notifyListeners();
      return;
    }
    // Progress ticks arrive many times a second: rebuild at most four times a second.
    if (_throttle?.isActive ?? false) return;
    _throttle = Timer(const Duration(milliseconds: 250), () {
      if (_disposed) return;
      _snapshot = _build();
      notifyListeners();
    });
  }

  Future<void> _loadFree() async {
    try {
      final dir = await DownloadStorageService.instance.getDownloadsDirectory();
      final free = await DiskUsage.freeSpace(dir.path).timeout(const Duration(seconds: 3));
      if (_disposed || free == null) return;
      _free = free;
      _snapshot = _build();
      notifyListeners();
    } on Object {
      // Free space is a nicety: the line simply omits it.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _throttle?.cancel();
    downloads.removeListener(_onChanged);
    offline?.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Future<DownloadCommandResult> transfer(DownloadCommand command, List<String> keys) =>
      downloads.runDownloadCommand(command, keys, (key) {
        final serverId = parseGlobalKey(key)?.serverId;
        return serverId == null ? null : servers.serverManager.getClient(serverId);
      });

  @override
  Future<void> cancel(String key) => downloads.cancelDownload(key);

  @override
  Future<void> delete(String key) => downloads.deleteDownload(key);

  String? _localArt(MediaItem? item) {
    final serverId = item?.serverId;
    final thumb = item?.thumbPath;
    if (serverId == null || thumb == null) return null;
    return downloads.getArtworkLocalPath(ServerId(serverId), thumb);
  }

  String _quality(MediaItem? item) {
    if (item == null) return '';
    final resolution = NgTitleFormat.of(item).resolution;
    return resolution == null ? '' : ngResolutionWord(resolution);
  }

  String _meta(MediaItem? item, int? bytes) {
    final parts = [_quality(item), if (bytes != null && bytes > 0) ngDlSize(bytes)].where((p) => p.isNotEmpty);
    return parts.join(' · ');
  }

  /// "Ted Lasso · S2 E5 Rainbow" for an episode, the title for anything else.
  String _title(MediaItem? item, String fallback) {
    if (item == null) return fallback;
    if (item.isEpisode && item.grandparentTitle != null) {
      final se = [
        if (item.parentIndex != null) 'S${item.parentIndex}',
        if (item.index != null) 'E${item.index}',
      ].join(' ');
      final name = item.title ?? '';
      return '${item.grandparentTitle} · ${[se, name].where((p) => p.isNotEmpty).join(' ')}';
    }
    if (item.kind == MediaKind.track) return item.title ?? fallback;
    return item.title ?? fallback;
  }

  NgDownloadsSnapshot _build() {
    final all = downloads.downloads;
    final meta = downloads.metadata;
    final sizes = downloads.downloadSizes;

    // Queue: everything not finished, running first, then waiting, paused and failed.
    final pending = [
      for (final e in all.entries)
        if (DownloadCommand.values.any((command) => command.accepts(e.value.status))) e,
    ];
    int rank(DownloadStatus s) => switch (s) {
      DownloadStatus.downloading => 0,
      DownloadStatus.queued => 1,
      DownloadStatus.paused => 2,
      DownloadStatus.failed => 3,
      _ => 4,
    };
    // Keep the provider's order within a state, including long queues.
    mergeSort(pending, compare: (a, b) => rank(a.value.status).compareTo(rank(b.value.status)));
    var seenQueued = false;
    final queue = <NgDlQueueRow>[];
    for (final e in pending) {
      final p = e.value;
      final item = meta[e.key];
      final state = switch (p.status) {
        DownloadStatus.downloading => NgDlState.downloading,
        DownloadStatus.paused => NgDlState.paused,
        DownloadStatus.failed => NgDlState.failed,
        _ => NgDlState.queued,
      };
      final first = state == NgDlState.queued && !seenQueued;
      if (state == NgDlState.queued) seenQueued = true;
      queue.add(
        NgDlQueueRow(
          key: e.key,
          title: _title(item, e.key),
          meta: _meta(item, p.totalBytes > 0 ? p.totalBytes : sizes[e.key]),
          state: state,
          fraction: (p.progress.clamp(0, 100)) / 100,
          percent: p.progress.clamp(0, 100),
          item: item,
          localArt: _localArt(item),
          next: first,
          minutesLeft: p.status == DownloadStatus.downloading && p.speed > 0 && p.totalBytes > p.downloadedBytes
              ? ((p.totalBytes - p.downloadedBytes) / p.speed / 60).ceil()
              : null,
        ),
      );
    }

    NgDlLeaf leaf(MediaItem m, {String? title}) {
      final key = buildGlobalKey(ServerId(m.serverId ?? ''), m.id);
      final bytes = sizes[key];
      return NgDlLeaf(
        key: key,
        title: title ?? m.title ?? key,
        meta: _meta(m, bytes),
        watched: m.isWatched,
        item: m,
        localArt: _localArt(m),
        bytes: bytes,
      );
    }

    final movies = [for (final m in downloads.downloadedMovies) leaf(m)]
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    final shows = <NgDlShow>[];
    for (final show in downloads.downloadedShows) {
      final showKey = buildGlobalKey(ServerId(show.serverId ?? ''), show.id);
      final episodes = downloads.getDownloadedEpisodesForShow(showKey);
      final bySeason = <int, List<MediaItem>>{};
      for (final ep in episodes) {
        bySeason.putIfAbsent(ep.parentIndex ?? 0, () => []).add(ep);
      }
      final seasons = <NgDlSeason>[];
      for (final number in (bySeason.keys.toList()..sort())) {
        final eps = bySeason[number]!..sort((a, b) => (a.index ?? 0).compareTo(b.index ?? 0));
        final leaves = [
          for (final ep in eps)
            leaf(ep, title: '${ep.index ?? ''} · ${ep.title ?? ''}'.replaceFirst(RegExp(r'^ · '), '')),
        ];
        seasons.add(
          NgDlSeason(
            key: '$showKey#$number',
            title: number == 0 ? t.ng.b6.downloads.specials : t.ng.b6.downloads.season(n: number),
            leaves: leaves,
            bytes: leaves.fold(0, (n, l) => n + (l.bytes ?? 0)),
          ),
        );
      }
      shows.add(
        NgDlShow(
          key: showKey,
          title: show.title ?? showKey,
          seasons: seasons,
          bytes: seasons.fold(0, (n, s) => n + s.bytes),
          item: show,
        ),
      );
    }
    shows.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    final albums = <NgDlAlbum>[];
    var trackCount = 0;
    for (final album in downloads.downloadedAlbums) {
      final key = buildGlobalKey(ServerId(album.serverId ?? ''), album.id);
      final tracks = downloads.getDownloadedTracksForAlbum(key);
      trackCount += tracks.length;
      albums.add(
        NgDlAlbum(
          key: key,
          title: album.title ?? key,
          artist: album.albumArtistTitle,
          trackCount: tracks.length,
          bytes: tracks.fold(0, (n, tr) => n + (sizes[buildGlobalKey(ServerId(tr.serverId ?? ''), tr.id)] ?? 0)),
          item: album,
          localArt: _localArt(album),
        ),
      );
    }

    final usage = downloads.completedDownloadUsage(
      where: (item) => item.isEpisode || item.isMovie || item.kind == MediaKind.track,
    );
    final isOffline = offline?.isOffline ?? false;
    return NgDownloadsSnapshot(
      transferGeneration: downloads.transferGeneration,
      queue: queue,
      movies: movies,
      shows: shows,
      albums: albums,
      trackCount: trackCount,
      usedBytes: usage.bytes,
      freeBytes: _free,
      failedKeys: downloads.failedDownloadKeys,
      hasPending: all.values.any((p) => p.status == DownloadStatus.downloading || p.status == DownloadStatus.queued),
      syncing: downloads.isReconciling,
      canSyncNow: !isOffline && downloads.syncRules.values.any((r) => r.enabled),
      canReviewOrphans: downloads.canReviewOrphanDownloads,
      offline: isOffline,
      ruleCount: downloads.syncRules.values.where((r) => r.targetType != 'continueWatching').length,
    );
  }
}
