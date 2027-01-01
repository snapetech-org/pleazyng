import 'dart:async';

import 'package:flutter/material.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/artist_discography.dart';
import '../../../media/ids.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../screens/music/artist_detail_screen.dart';
import '../../../screens/music/music_discovery_screen.dart';
import '../../../services/music/music_playback_service.dart';
import '../../../services/music/music_tracks_loader.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/error_message_utils.dart';
import '../../../utils/music_navigation.dart';
import '../../../utils/music_read_scope.dart';
import '../../../utils/provider_extensions.dart';
import '../../../widgets/media_context_menu.dart';
import '../../../widgets/music/music_pin_action.dart';
import '../../core/music/ng_music_model.dart';
import '../detail/ng_more_panel.dart';
import '../kit/ng_transient.dart' show NgToastKind;
import '../theme/ng_classic_theme.dart';
import 'ng_artist_page.dart';
import 'ng_music_toast.dart';

/// The app's artist data: Keith's discography call, grouped as he groups it.
class AppNgArtistSource extends ChangeNotifier implements NgArtistSource {
  AppNgArtistSource(this.context, MediaItem artist) : _data = NgArtistData(artist: artist, loading: true);

  final BuildContext context;
  NgArtistData _data;
  int _revision = 0;
  bool _disposed = false;

  @override
  NgArtistData get data => _data;

  static String _title(DiscographyGroupKind kind) => switch (kind) {
    DiscographyGroupKind.albums => t.libraries.groupings.albums,
    DiscographyGroupKind.singlesAndEps => t.music.discography.singlesAndEps,
    DiscographyGroupKind.live => t.music.discography.live,
    DiscographyGroupKind.compilations => t.music.discography.compilations,
  };

  @override
  Future<void> load() async {
    final revision = ++_revision;
    _data = NgArtistData(artist: _data.artist, groups: _data.groups, loading: true);
    notifyListeners();
    try {
      final client = context.tryGetMediaClientForServer(serverIdOrNull(_data.artist.serverId));
      if (client == null) throw StateError('No server for this artist');
      final groups = await client.fetchArtistDiscography(_data.artist);
      if (_disposed || revision != _revision) return;
      _data = NgArtistData(
        artist: _data.artist,
        groups: [
          for (final g in groups)
            if (g.items.isNotEmpty) NgArtistGroup(id: g.kind.name, title: _title(g.kind), albums: g.items),
        ],
      );
    } catch (error, stack) {
      appLogger.w('Artist discography failed to load', error: error, stackTrace: stack);
      if (_disposed || revision != _revision) return;
      _data = NgArtistData(artist: _data.artist, failed: true);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class AppNgArtistActions extends NgArtistActions {
  const AppNgArtistActions();

  /// Plays the artist's full track list, paged from the server like Keith's artist screen does.
  @override
  Future<void> play(BuildContext context, MediaItem artist, {bool shuffle = false}) async {
    final client = context.tryGetMediaClientForServer(serverIdOrNull(artist.serverId));
    if (client == null) return;
    MusicReadScope? scope;
    var preparing = true;
    await playFetchedTracks(
      context,
      fetch: (current) async {
        scope = await MusicReadScope.forItem(context, artist, selectedClient: client);
        preparing = false;
        if (!current()) return [];
        if (scope!.offline) return scope!.offlineTracks;
        return fetchMusicTracks(
          client,
          artist.id,
          kind: MediaKind.artist,
          libraryId: artist.libraryId,
          current: current,
          acceptsItem: scope!.ownsTrack,
        );
      },
      sourceCurrent: () => preparing || scope?.current == true,
      offline: client.isOfflineMode,
      playContext: MusicPlayContext(title: artist.displayTitle, kind: MusicPlayContextKind.artist),
      onError: (e, stackTrace) =>
          showNgMusicToast(context, localizedLoadErrorMessage(e, stackTrace, context: artist.displayTitle)),
      onEmpty: () => showNgMusicToast(context, t.messages.noItemsAvailable, kind: NgToastKind.neutral),
      shuffle: shuffle,
    );
  }

  @override
  bool canInstantMix(BuildContext context, MediaItem artist) =>
      context.tryGetMediaClientForServer(serverIdOrNull(artist.serverId))?.capabilities.instantMix ?? false;

  @override
  Future<void> instantMix(BuildContext context, MediaItem artist) => playInstantMix(context, artist);

  @override
  Future<void> discovery(BuildContext context, MediaItem artist) => openMusicDiscovery(context, artist);

  @override
  bool canPin(BuildContext context, MediaItem artist) => canPinMusicHomeItem(context, artist);

  @override
  Future<void> pin(BuildContext context, MediaItem artist) => saveMusicHomePin(context, artist);

  @override
  Future<void> openAlbum(BuildContext context, MediaItem album) => navigateToAlbum(context, album);

  @override
  void openClassic(BuildContext context, MediaItem artist) {
    final theme = ngClassicTheme(context);
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Theme(
            data: theme,
            child: ArtistDetailScreen(artist: artist),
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
