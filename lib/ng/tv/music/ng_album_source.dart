// ignore_for_file: prefer_initializing_formals
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/ids.dart';
import '../../../media/media_item.dart';
import '../../../media/media_file_info.dart';
import '../../../media/media_kind.dart';
import '../../../models/download_models.dart';
import '../../../providers/download_provider.dart';
import '../../../screens/music/album_detail_screen.dart';
import '../../../screens/music/music_discovery_screen.dart';
import '../../../services/music/music_playback_service.dart';
import '../../../services/music/music_queue_items.dart';
import '../../../services/music/music_tracks_loader.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/download_deletion_confirmation.dart';
import '../../../utils/error_message_utils.dart';
import '../../../utils/music_navigation.dart';
import '../../../utils/music_read_scope.dart';
import '../../../utils/platform_detector.dart';
import '../../../utils/provider_extensions.dart';
import '../../../widgets/background_download_warning_banner.dart';
import '../../../widgets/media_context_menu.dart';
import '../../../widgets/music/music_pin_action.dart';
import '../../core/music/ng_music_model.dart';
import '../detail/ng_more_panel.dart';
import '../kit/ng_transient.dart' show NgToastKind;
import 'ng_album_page.dart';
import 'ng_music_toast.dart';
import '../theme/ng_classic_theme.dart';

/// The app's album data: Keith's track loading (his read scope and paging), the playing track and the download
/// state, as the album page needs them.
class AppNgAlbumSource extends ChangeNotifier implements NgAlbumSource {
  AppNgAlbumSource({
    required this.context,
    required MediaItem album,
    required this.offline,
    required MusicPlaybackService? music,
    required DownloadProvider? downloads,
  }) : _music = music,
       _downloads = downloads,
       _data = NgAlbumData(album: album, loading: true) {
    _music?.addListener(_tick);
    _downloads?.addListener(_tick);
  }

  factory AppNgAlbumSource.of(BuildContext context, MediaItem album, {required bool offline}) => AppNgAlbumSource(
    context: context,
    album: album,
    offline: offline,
    music: context.read<MusicPlaybackService?>(),
    downloads: context.read<DownloadProvider?>(),
  );

  final BuildContext context;
  final bool offline;
  final MusicPlaybackService? _music;
  final DownloadProvider? _downloads;
  NgAlbumData _data;
  MusicQueueItems? _spill;
  int _revision = 0;
  bool _disposed = false;

  @override
  NgAlbumData get data => _data;

  @override
  String? get playingKey => _music?.currentTrack?.globalKey;

  @override
  bool get isPlaying => _music?.isPlaying ?? false;

  void _tick() {
    if (!_disposed) notifyListeners();
  }

  DownloadProgress? get _progress => _downloads?.getProgress(_data.album.globalKey);

  @override
  NgAlbumDownloadState get download {
    final downloads = _downloads;
    final album = _data.album;
    if (PlatformDetector.isAppleTV() || album.serverId == null || downloads == null) return NgAlbumDownloadState.hidden;
    if (downloads.isQueueing(album.globalKey)) return NgAlbumDownloadState.queueing;
    return switch (_progress?.status) {
      DownloadStatus.queued => NgAlbumDownloadState.queued,
      DownloadStatus.downloading => NgAlbumDownloadState.downloading,
      DownloadStatus.completed => NgAlbumDownloadState.done,
      DownloadStatus.partial => NgAlbumDownloadState.partial,
      _ => NgAlbumDownloadState.none,
    };
  }

  @override
  double? get downloadFraction => _progress?.progressPercent;

  @override
  Future<void> load() async {
    final revision = ++_revision;
    _data = NgAlbumData(album: _data.album, tracks: _data.tracks, loading: true);
    _tick();
    try {
      final tracks = await _fetch();
      if (_disposed || revision != _revision) return;
      final version = tracks.isEmpty ? null : tracks.first.mediaVersions?.firstOrNull;
      _data = NgAlbumData(
        album: _data.album,
        tracks: tracks,
        format: ngAudioQualityLine(container: version?.container, bitrate: version?.bitrate),
      );
      _tick();
      final format = await _quality(tracks);
      if (_disposed || revision != _revision) return;
      _data = NgAlbumData(album: _data.album, tracks: tracks, format: format);
    } catch (error, stack) {
      appLogger.w('Album tracks failed to load', error: error, stackTrace: stack);
      if (_disposed || revision != _revision) return;
      _data = NgAlbumData(album: _data.album, failed: true);
    }
    _tick();
  }

  /// "FLAC 44.1 kHz · 16 bit" from the first track's audio stream when the server reports it, else the file's
  /// bitrate. Best effort: any failure leaves just the container (or nothing).
  Future<String?> _quality(List<MediaItem> tracks) async {
    if (tracks.isEmpty) return null;
    final first = tracks.first;
    final version = first.mediaVersions?.firstOrNull;
    final rate = version?.bitrate;
    String? sampleRate;
    String? depth;
    if (!offline) {
      try {
        final client = context.tryGetMediaClientForServer(serverIdOrNull(first.serverId));
        final info = await client?.getFileInfo(first);
        final stream = info?.versions.firstOrNull?.parts.firstOrNull?.streamsOfKind(MediaStreamKind.audio).firstOrNull;
        sampleRate = stream?.sampleRateFormatted;
        depth = stream?.bitDepthFormatted;
      } catch (error) {
        appLogger.d('Album audio details unavailable', error: error);
      }
    }
    return ngAudioQualityLine(container: version?.container, sampleRate: sampleRate, bitDepth: depth, bitrate: rate);
  }

  Future<List<MediaItem>> _fetch() async {
    final album = _data.album;
    if (offline) return List.of(context.read<DownloadProvider>().getDownloadedTracksForAlbum(album.globalKey));
    final client = context.tryGetMediaClientForServer(serverIdOrNull(album.serverId));
    if (client == null) throw StateError('No server for this album');
    final scope = await MusicReadScope.forItem(context, album, selectedClient: client);
    if (scope == null) return const [];
    if (scope.offline) return List.of(scope.offlineTracks);
    final snapshot = await fetchMusicTracks(
      client,
      album.id,
      kind: MediaKind.album,
      libraryId: album.libraryId,
      current: () => scope.current,
      acceptsItem: scope.ownsTrack,
    );
    final bounded = MusicQueueItems(spill: true)..replaceWith(snapshot);
    _spill?.clear();
    _spill = bounded;
    return bounded;
  }

  @override
  void dispose() {
    _disposed = true;
    _music?.removeListener(_tick);
    _downloads?.removeListener(_tick);
    _spill?.clear();
    super.dispose();
  }
}

class AppNgAlbumActions extends NgAlbumActions {
  const AppNgAlbumActions();

  MusicPlayContext _ctx(MediaItem album) =>
      MusicPlayContext(title: album.displayTitle, kind: MusicPlayContextKind.album);

  @override
  Future<void> play(BuildContext context, NgAlbumData data, {bool shuffle = false}) async {
    if (data.tracks.isEmpty) {
      showNgMusicToast(context, t.messages.noItemsAvailable, kind: NgToastKind.neutral);
      return;
    }
    await playTracks(context, tracks: data.tracks, playContext: _ctx(data.album), shuffle: shuffle);
  }

  @override
  Future<void> playTrack(BuildContext context, NgAlbumData data, MediaItem track) =>
      playTracks(context, tracks: data.tracks, startTrack: track, playContext: _ctx(data.album));

  @override
  Future<void> download(BuildContext context, MediaItem album) async {
    final provider = context.read<DownloadProvider>();
    final key = album.globalKey;
    final progress = provider.getProgress(key);
    if (provider.isQueueing(key) ||
        progress?.status == DownloadStatus.queued ||
        progress?.status == DownloadStatus.downloading) {
      return;
    }
    if (provider.isDownloaded(key)) {
      final confirmed = await confirmDownloadDeletion(
        context,
        title: t.downloads.deleteDownload,
        message: t.downloads.deleteConfirm(title: album.displayTitle),
      );
      if (!confirmed || !context.mounted) return;
      await provider.deleteDownload(key);
      showNgMusicToast(context, t.downloads.downloadDeleted, kind: NgToastKind.done);
      return;
    }
    if (!await confirmBackgroundDownloadRestrictions(context) || !context.mounted) return;
    final client = context.tryGetMediaClientForServer(serverIdOrNull(album.serverId));
    if (client == null) return;
    try {
      final count = await provider.queueDownload(album, client);
      if (!context.mounted) return;
      showNgMusicToast(
        context,
        count > 1 ? t.downloads.tracksQueued(count: count) : t.downloads.downloadQueued,
        kind: NgToastKind.done,
      );
    } on CellularDownloadBlockedException {
      showNgMusicToast(context, t.settings.cellularDownloadBlocked);
    } catch (e) {
      appLogger.e('Failed to queue album download', error: e);
      showNgMusicToast(context, t.messages.errorLoading(error: localizedErrorReason(e)));
    }
  }

  @override
  bool canInstantMix(BuildContext context, MediaItem album) =>
      context.tryGetMediaClientForServer(serverIdOrNull(album.serverId))?.capabilities.instantMix ?? false;

  @override
  Future<void> instantMix(BuildContext context, MediaItem album) => playInstantMix(context, album);

  @override
  Future<void> discovery(BuildContext context, MediaItem album) => openMusicDiscovery(context, album);

  @override
  bool canPin(BuildContext context, MediaItem album) => canPinMusicHomeItem(context, album);

  @override
  Future<void> pin(BuildContext context, MediaItem album) => saveMusicHomePin(context, album);

  @override
  Future<void> Function()? openArtist(BuildContext context, MediaItem album) {
    final parentId = album.parentId;
    if (parentId == null) return null;
    final client = context.tryGetMediaClientForServer(serverIdOrNull(album.serverId));
    if (client == null) return null;
    return () => openArtistById(context, client, parentId);
  }

  @override
  void openClassic(BuildContext context, MediaItem album, {required bool offline}) {
    final theme = ngClassicTheme(context);
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Theme(
            data: theme,
            child: AlbumDetailScreen(album: album, isOffline: offline),
          ),
        ),
      ),
    );
  }

  @override
  Widget decorate(BuildContext context, MediaItem item, Widget child) => MediaContextMenu(
    item: item,
    presenter: (context, _, choices) => showNgMorePanel(
      context,
      title: item.displayTitle,
      info: NgMoreInfo(subtitle: item.displaySubtitle ?? ''),
      choices: choices,
    ),
    child: child,
  );

  @override
  void showMenu(BuildContext focusContext) =>
      focusContext.findAncestorStateOfType<MediaContextMenuState>()?.showContextMenu(focusContext);
}

/// "FLAC 44.1 kHz · 16 bit" when the stream reports its rate and depth; the bitrate ("FLAC · 1411 kbps") only as
/// a fallback; the bare container when nothing else is known; null when there is nothing to say.
String? ngAudioQualityLine({String? container, String? sampleRate, String? bitDepth, int? bitrate}) {
  final name = (container ?? '').isEmpty ? null : container!.toUpperCase();
  final detail = [?sampleRate, ?bitDepth];
  if (detail.isNotEmpty) {
    return [if (name != null) '$name ${detail.first}' else detail.first, ...detail.skip(1)].join(' · ');
  }
  final kbps = (bitrate ?? 0) > 0 ? '$bitrate kbps' : null;
  final parts = [?name, ?kbps];
  return parts.isEmpty ? null : parts.join(' · ');
}
