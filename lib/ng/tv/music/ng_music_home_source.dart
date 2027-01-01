import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/ids.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../profiles/active_profile_provider.dart';
import '../../../providers/download_provider.dart';
import '../../../providers/hidden_libraries_provider.dart';
import '../../../providers/libraries_provider.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../screens/music/music_discovery_screen.dart';
import 'ng_station_page.dart';
import '../../../services/music/music_account_scope.dart';
import '../../../services/music/music_anniversaries.dart';
import '../../../services/music/music_discovery.dart';
import '../../../services/music/music_experience.dart';
import '../../../services/music/music_home_pins.dart';
import '../../../services/music/music_library_store.dart';
import '../../../services/music/music_nfc_writer.dart';
import '../../../services/music/music_playback_service.dart';
import '../../../services/music/music_server_recommendations.dart';
import '../../../services/music/music_station.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/media_navigation_helper.dart';
import '../../../utils/media_server_http_client.dart' show AbortController;
import '../../../utils/music_navigation.dart';
import '../../../widgets/music/music_favorites_shelf.dart' show loadProfileMusicFavorites;
import '../../core/music/ng_music_model.dart';
import '../kit/ng_dialogs.dart';
import 'ng_music_toast.dart';

/// The app's Music home data: Keith's shelves (pins, the server's recommendations, recent, favorites, anniversaries,
/// rediscover, charts, saved recipes, stations, downloads) turned into rows of cards. The saved layout document
/// (`home/layout`) is the one Keith's classic home uses, so order and hidden shelves agree between the two.
class AppNgMusicHomeSource extends ChangeNotifier implements NgMusicHomeSource {
  AppNgMusicHomeSource._(this._context, this._experience);

  factory AppNgMusicHomeSource.of(BuildContext context) =>
      AppNgMusicHomeSource._(context, context.read<MusicExperience>());

  static const _defaultOrder = [
    'pins',
    'server',
    'recent',
    'favorites',
    'anniversaries',
    'rediscover',
    'charts',
    'recipes',
    'stations',
    'downloads',
  ];
  static const _maxCards = 24;

  final BuildContext _context;
  final MusicExperience _experience;
  NgMusicHomeSnapshot _snapshot = const NgMusicHomeSnapshot(loading: true);
  List<String> _order = [..._defaultOrder];
  final Set<String> _hidden = {};
  int _days = 30;
  NgMusicChartBy _by = NgMusicChartBy.tracks;
  int _revision = 0;
  bool _disposed = false;
  Future<bool>? _nfc;

  Future<bool> _nfcAvailable() async {
    try {
      return await const MusicNfcWriter().readAvailable;
    } catch (_) {
      return false;
    }
  }

  @override
  NgMusicHomeSnapshot get snapshot => _snapshot;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _publish(NgMusicHomeSnapshot s) {
    if (_disposed) return;
    _snapshot = s;
    notifyListeners();
  }

  String _label(String key) => switch (key) {
    'pins' => t.musicTools.pins,
    'server' => t.libraries.tabs.recommended,
    'recent' => t.ng.b11.music.jumpBackIn,
    'favorites' => t.libraries.filterCategories.favorites,
    'anniversaries' => t.musicTools.anniversaries,
    'rediscover' => t.musicTools.rediscover,
    'charts' => t.ng.b11.music.mostPlayed,
    'recipes' => t.musicExperience.saved,
    'stations' => t.musicTools.stations,
    _ => t.musicExperience.local,
  };

  Future<void> _saveLayout() =>
      _experience.store.saveDocument('home', 'layout', {'order': _order, 'hidden': _hidden.toList()});

  @override
  Future<void> moveShelf(String id, int delta) async {
    final i = _order.indexOf(id);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= _order.length) return;
    _order.insert(j, _order.removeAt(i));
    await _saveLayout();
    await reload(quiet: true);
  }

  @override
  Future<void> toggleShelf(String id) async {
    if (!_hidden.remove(id)) _hidden.add(id);
    await _saveLayout();
    await reload(quiet: true);
  }

  @override
  Future<void> setChart({int? days, NgMusicChartBy? by}) async {
    _days = days ?? _days;
    _by = by ?? _by;
    await reload(quiet: true);
  }

  // ---- Loading ----

  @override
  Future<void> reload({bool quiet = false}) async {
    final revision = ++_revision;
    if (!quiet) _publish(NgMusicHomeSnapshot(loading: true, chartDays: _days, chartBy: _by));
    try {
      await _experience.recorder.flush();
      final store = _experience.store;
      final layout = await store.document('home', 'layout');
      if (layout != null) {
        final order = (layout['order'] as List? ?? []).whereType<String>().where(_defaultOrder.contains).toSet();
        _order = [...order, ..._defaultOrder.where((key) => !order.contains(key))];
        _hidden
          ..clear()
          ..addAll((layout['hidden'] as List? ?? []).whereType<String>());
      }
      final byShelf = <String, List<NgMusicRow>>{};
      final stationRows = <NgMusicRow>[];
      Future<void> shelf(String key, Future<List<NgMusicRow>> Function() build) async {
        if (_hidden.contains(key)) return;
        try {
          // A shelf that never answers (a slow server, a dead speaker) must not hold the whole page on its loader.
          byShelf[key] = await build().timeout(const Duration(seconds: 12));
        } catch (error, stack) {
          appLogger.w('Music shelf $key failed', error: error, stackTrace: stack);
          byShelf[key] = const [];
        }
      }

      await Future.wait([
        shelf('pins', _pins),
        shelf('server', () async {
          final rows = await _server();
          stationRows.addAll(rows.where((r) => r.id.startsWith('radio:')));
          return rows;
        }),
        shelf('recent', _recent),
        shelf('favorites', _favorites),
        shelf('anniversaries', _anniversaries),
        shelf('rediscover', _rediscover),
        shelf('charts', _charts),
        shelf('recipes', _recipes),
        shelf('stations', () async {
          final rows = await _stations();
          stationRows.insertAll(0, rows);
          return rows;
        }),
        shelf('downloads', _downloads),
      ]);
      if (_disposed || revision != _revision) return;
      _nfc ??= _nfcAvailable();
      final canNfc = await _nfc!;
      if (_disposed || revision != _revision) return;
      _publish(
        NgMusicHomeSnapshot(
          rows: [
            for (final key in _order)
              if (!_hidden.contains(key))
                for (final row in byShelf[key] ?? const <NgMusicRow>[]) row,
          ],
          stations: stationRows,
          shelves: [for (final key in _order) NgMusicShelf(id: key, title: _label(key), hidden: _hidden.contains(key))],
          chartDays: _days,
          chartBy: _by,
          canReadNfc: canNfc,
        ),
      );
    } catch (error, stack) {
      appLogger.w('Music home failed to load', error: error, stackTrace: stack);
      if (!_disposed && revision == _revision) {
        _publish(NgMusicHomeSnapshot(failed: true, chartDays: _days, chartBy: _by));
      }
    }
  }

  // ---- Cards ----

  String? _cover(MediaItem item) => switch (item.kind) {
    MediaKind.track => item.parentThumbPath ?? item.thumbPath,
    _ => item.thumbPath,
  };

  NgMusicCard _trackCard(MediaItem track, List<MediaItem> list, String title, {bool offline = false, String? sub}) =>
      NgMusicCard(
        key: track.globalKey,
        title: track.displayTitle,
        subtitle: sub ?? track.trackArtistTitle,
        kind: NgMusicCardKind.track,
        item: track,
        artPath: _cover(track),
        serverId: track.serverId,
        onOpen: (context) => playTracks(
          context,
          tracks: list,
          startTrack: track,
          playContext: MusicPlayContext(title: title, kind: MusicPlayContextKind.tracks),
          offline: offline,
        ),
      );

  NgMusicCard _albumCard(MediaItem album) => NgMusicCard(
    key: album.globalKey,
    title: album.displayTitle,
    subtitle: album.albumArtistTitle ?? album.parentTitle,
    kind: NgMusicCardKind.album,
    item: album,
    artPath: album.thumbPath,
    serverId: album.serverId,
    onOpen: (context) => navigateToAlbum(context, album),
  );

  Future<void> _openParent(BuildContext context, MediaItem track, {required bool artist}) async {
    final id = artist ? track.grandparentId : track.parentId;
    final client = _experience.clientFor(track);
    if (id == null || id.isEmpty || client == null) {
      await playTracks(
        context,
        tracks: [track],
        playContext: MusicPlayContext(title: track.displayTitle, kind: MusicPlayContextKind.tracks),
      );
      return;
    }
    if (artist) {
      await openArtistById(context, client, id);
      return;
    }
    MediaItem? album;
    try {
      album = await client.fetchItem(id);
    } catch (error) {
      appLogger.w('Failed to fetch album $id', error: error);
    }
    if (album == null || !context.mounted) return;
    await navigateToAlbum(context, album);
  }

  NgMusicRow _row(String id, String title, List<NgMusicCard> cards, {String? caption}) =>
      NgMusicRow(id: id, title: title, cards: cards.take(_maxCards).toList(), caption: caption);

  // ---- Shelves ----

  Future<List<NgMusicRow>> _pins() async {
    final pins = await _experience.pins.load();
    return [
      _row('pins', _label('pins'), [
        for (final pin in pins)
          NgMusicCard(
            key: pin.id,
            title: pin.item.displayTitle,
            subtitle: switch (pin.item.kind) {
              MediaKind.artist => t.common.mediaKind.artist,
              MediaKind.album => t.common.mediaKind.album,
              _ => t.common.mediaKind.track,
            },
            kind: NgMusicCardKind.pin,
            artPath: _cover(pin.item),
            serverId: pin.item.serverId,
            onOpen: (context) => _openPin(context, pin),
            onMenu: (context) => _pinMenu(context, pin),
          ),
      ]),
    ];
  }

  Future<void> _pinMenu(BuildContext context, MusicHomePin pin) async {
    final pick = await showNgChoiceDialog<String>(
      context,
      title: pin.item.displayTitle,
      options: [('open', t.ng.b11.music.open), ('unpin', t.musicTools.unpin)],
    );
    if (!context.mounted || pick == null) return;
    if (pick == 'open') {
      await _openPin(context, pin);
      return;
    }
    try {
      await _experience.pins.remove(pin);
      await reload(quiet: true);
    } catch (_) {
      showNgMusicToast(context, t.musicExperience.error);
    }
  }

  Future<void> _openPin(BuildContext context, MusicHomePin pin) async {
    final music = _experience.music;
    final intent = pin.item.kind == MediaKind.track ? music.beginPlayIntent() : null;
    try {
      final item = await _experience.pins.resolve(pin);
      if (!context.mounted || !_experience.store.active) return;
      final client = _experience.clientFor(item);
      if (client == null || musicAccountScope(client) != pin.account) return;
      switch (item.kind) {
        case MediaKind.artist:
          await navigateToArtist(context, item);
        case MediaKind.album:
          await navigateToAlbum(context, item);
        case MediaKind.track:
          if (!music.isPlayIntentCurrent(intent!)) return;
          await music.playFromList(
            tracks: [item],
            playContext: MusicPlayContext(title: t.musicTools.pins, kind: MusicPlayContextKind.tracks),
          );
        default:
          return;
      }
    } catch (_) {
      showNgMusicToast(context, t.musicExperience.error);
    }
  }

  Future<List<NgMusicRow>> _recent() async {
    final tracks = await _experience.store.recent();
    final seen = <String>{};
    final cards = <NgMusicCard>[];
    for (final track in tracks) {
      final album = track.parentId;
      if (album == null || album.isEmpty) {
        cards.add(_trackCard(track, tracks, _label('recent')));
        continue;
      }
      if (!seen.add('${track.serverId}:$album')) continue;
      cards.add(
        NgMusicCard(
          key: '${track.serverId}:$album',
          title: track.albumTitle ?? track.displayTitle,
          subtitle: track.albumArtistTitle ?? track.trackArtistTitle,
          kind: NgMusicCardKind.album,
          artPath: _cover(track),
          serverId: track.serverId,
          onOpen: (context) => _openParent(context, track, artist: false),
        ),
      );
    }
    return [_row('recent', _label('recent'), cards)];
  }

  Future<List<NgMusicRow>> _rediscover() async {
    final tracks = await _experience.store.recent(rediscover: true);
    return [
      _row('rediscover', _label('rediscover'), [for (final t in tracks) _trackCard(t, tracks, _label('rediscover'))]),
    ];
  }

  Future<List<NgMusicRow>> _downloads() async {
    final tracks = _context.mounted ? _context.read<DownloadProvider>().downloadedTracks.toList() : <MediaItem>[];
    return [
      _row('downloads', _label('downloads'), [
        for (final t in tracks) _trackCard(t, tracks, _label('downloads'), offline: true),
      ]),
    ];
  }

  Future<List<NgMusicRow>> _favorites() async {
    if (!_context.mounted) return const [];
    final selection = await loadProfileMusicFavorites(_context);
    final tracks = selection.tracks;
    return [
      _row('favorites', _label('favorites'), [for (final t in tracks) _trackCard(t, tracks, _label('favorites'))]),
    ];
  }

  Future<List<NgMusicRow>> _anniversaries() async {
    if (!_context.mounted) return const [];
    final libraries = _context.read<LibrariesProvider?>();
    final servers = _context.read<MultiServerProvider?>();
    final hidden = _context.read<HiddenLibrariesProvider?>();
    if (libraries == null || servers == null || hidden == null) return const [];
    await hidden.ensureInitialized();
    final abort = AbortController();
    final albums = <MediaItem>[];
    for (final library in libraries.libraries) {
      if (library.kind != MediaKind.artist ||
          library.serverId == null ||
          hidden.hiddenLibraryKeys.contains(library.globalKey)) {
        continue;
      }
      final server = ServerId(library.serverId!);
      final client = servers.getClientForServer(server);
      if (client == null) continue;
      albums.addAll(
        await MusicAnniversaries(_experience.store).load(
          client,
          library.id,
          libraryRevision: library.updatedAt,
          contentEpoch: libraries.libraryContentEpoch(library.globalKey),
          abort: abort,
          isCurrent: () =>
              !_disposed &&
              servers.serverManager.isServerVisible(server) &&
              identical(client, servers.getClientForServer(server)) &&
              !hidden.hiddenLibraryKeys.contains(library.globalKey),
        ),
      );
    }
    return [
      _row('anniversaries', _label('anniversaries'), [for (final a in albums) _albumCard(a)]),
    ];
  }

  Future<List<NgMusicRow>> _charts() async {
    final group = switch (_by) {
      NgMusicChartBy.tracks => MusicChartGroup.tracks,
      NgMusicChartBy.albums => MusicChartGroup.albums,
      NgMusicChartBy.artists => MusicChartGroup.artists,
    };
    final now = DateTime.now();
    final chart = await _experience.store.chart(
      from: _days == 0 ? DateTime(1970) : now.subtract(Duration(days: _days)),
      until: now,
      group: group,
    );
    final title = _label('charts');
    return [
      _row('charts', title, [
        for (final entry in chart)
          switch (_by) {
            NgMusicChartBy.tracks => _trackCard(
              entry.item,
              [entry.item],
              title,
              sub: t.ng.b11.music.playsCount(n: entry.plays),
            ),
            NgMusicChartBy.albums => NgMusicCard(
              key: 'album:${entry.item.globalKey}',
              title: entry.item.albumTitle ?? entry.item.displayTitle,
              subtitle: t.ng.b11.music.playsCount(n: entry.plays),
              kind: NgMusicCardKind.album,
              artPath: _cover(entry.item),
              serverId: entry.item.serverId,
              onOpen: (context) => _openParent(context, entry.item, artist: false),
            ),
            NgMusicChartBy.artists => NgMusicCard(
              key: 'artist:${entry.item.globalKey}',
              title: entry.item.trackArtistTitle ?? entry.item.displayTitle,
              subtitle: t.ng.b11.music.playsCount(n: entry.plays),
              kind: NgMusicCardKind.artist,
              artPath: entry.item.grandparentThumbPath,
              serverId: entry.item.serverId,
              onOpen: (context) => _openParent(context, entry.item, artist: true),
            ),
          },
      ]),
    ];
  }

  Future<List<NgMusicRow>> _recipes() async {
    final store = _experience.store;
    final recipes = await MusicRecipeStore(store.database, store.profileId).load();
    return [
      _row('recipes', _label('recipes'), [
        for (final recipe in recipes)
          NgMusicCard(
            key: recipe.id,
            title: recipe.title,
            kind: NgMusicCardKind.recipe,
            artPath: _cover(recipe.seeds.first),
            serverId: recipe.seeds.first.serverId,
            onOpen: (context) => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => MusicDiscoveryScreen(seed: recipe.seeds.first, recipe: recipe),
              ),
            ),
          ),
      ]),
    ];
  }

  Future<List<NgMusicRow>> _stations() async {
    final stations = <MusicStation>[];
    for (final row in await _experience.store.documents('station')) {
      try {
        stations.add(MusicStation.fromJson(row));
      } on FormatException {
        continue;
      } on ArgumentError {
        continue;
      } on TypeError {
        continue;
      }
    }
    return [
      _row('stations', _label('stations'), [
        for (final station in stations)
          NgMusicCard(
            key: station.id,
            title: station.title,
            kind: NgMusicCardKind.station,
            onOpen: (context) async {
              await showNgStation(context, station: station);
              unawaited(reload(quiet: true));
            },
          ),
      ]),
    ];
  }

  Future<List<NgMusicRow>> _server() async {
    final libraries = _context.read<LibrariesProvider?>();
    final servers = _context.read<MultiServerProvider?>();
    final hidden = _context.read<HiddenLibrariesProvider?>();
    final profiles = _context.read<ActiveProfileProvider?>();
    if (libraries == null || servers == null || hidden == null) return const [];
    await hidden.ensureInitialized();
    final generation = profiles?.identityMutationGeneration;
    final revision = _revision;
    bool current() =>
        !_disposed &&
        revision == _revision &&
        _experience.store.active &&
        profiles != null &&
        profiles.identityMutationGeneration == generation &&
        profiles.activeId == _experience.store.profileId &&
        !profiles.isBinding &&
        profiles.lastBindingSucceeded;
    if (!current() || libraries.isDisposed || hidden.isDisposed) return const [];
    final manager = servers.serverManager;
    final sources = <MusicRecommendationSource>[];
    for (final library in libraries.libraries) {
      if (library.kind != MediaKind.artist ||
          library.serverId == null ||
          library.hidden ||
          hidden.hiddenLibraryKeys.contains(library.globalKey)) {
        continue;
      }
      final server = ServerId(library.serverId!);
      final client = manager.isServerVisible(server) && manager.isClientOnline(server)
          ? manager.getClient(server)
          : null;
      if (client == null || client.backend != library.backend) continue;
      if (sources.length == MusicServerRecommendations.maximumSources) break;
      sources.add(
        MusicRecommendationSource(
          client: client,
          libraryId: library.id,
          libraryName: library.title,
          isCurrent: () =>
              current() &&
              !libraries.isDisposed &&
              !hidden.isDisposed &&
              manager.isServerVisible(server) &&
              manager.isClientOnline(server) &&
              identical(manager.getClient(server), client) &&
              !hidden.hiddenLibraryKeys.contains(library.globalKey) &&
              libraries.libraries.any((row) => row.globalKey == library.globalKey && !row.hidden),
        ),
      );
    }
    final selection = await MusicServerRecommendations.load(sources);
    final rows = <NgMusicRow>[];
    var n = 0;
    for (final shelf in selection.shelves) {
      final from = [
        shelf.source.client.serverName,
        shelf.source.libraryName,
      ].whereType<String>().where((v) => v.isNotEmpty).join(' · ');
      rows.add(
        _row('server:${n++}', shelf.hub.title, [
          for (final item in shelf.hub.items)
            if (item.kind == MediaKind.track)
              NgMusicCard(
                key: item.globalKey,
                title: item.displayTitle,
                subtitle: item.trackArtistTitle,
                kind: NgMusicCardKind.track,
                item: item,
                artPath: _cover(item),
                serverId: item.serverId,
                onOpen: (context) async {
                  if (!shelf.isCurrent) return;
                  await playTrackWithAlbumContext(context, item);
                },
              )
            else
              NgMusicCard(
                key: item.globalKey,
                title: item.displayTitle,
                subtitle: item.trackArtistTitle ?? item.parentTitle,
                kind: item.kind == MediaKind.artist ? NgMusicCardKind.artist : NgMusicCardKind.album,
                item: item,
                artPath: _cover(item),
                serverId: item.serverId,
                onOpen: (context) async {
                  if (!shelf.isCurrent) return;
                  await navigateToMediaItem(context, item);
                },
              ),
        ], caption: from),
      );
    }
    final families = <(String, String, String?, String?), List<MusicServerRadioRecommendation>>{};
    for (final row in selection.radios) {
      final r = row.radio;
      (families[(r.serverId, r.libraryId, r.familyId, r.familyTitle)] ??= []).add(row);
    }
    var k = 0;
    for (final family in families.values) {
      rows.add(
        _row('radio:${k++}', family.first.radio.familyTitle ?? t.musicTools.stations, [
          for (final sel in family)
            NgMusicCard(
              key: sel.radio.key,
              title: sel.radio.title,
              subtitle: sel.source.libraryName,
              kind: NgMusicCardKind.radio,
              onOpen: (context) => _openRadio(context, sel),
            ),
        ]),
      );
    }
    return rows;
  }

  Future<void> _openRadio(BuildContext context, MusicServerRadioRecommendation selection) async {
    if (!selection.isCurrent) return;
    final music = _experience.music;
    if (music is! MusicServerRadioControls) {
      showNgMusicToast(context, t.musicExperience.error);
      return;
    }
    try {
      final outcome = await (music as MusicServerRadioControls).playServerRadio(selection.radio);
      if (!context.mounted || !selection.isCurrent) return;
      if (outcome == InstantMixOutcome.empty) {
        showNgMusicToast(context, t.music.instantMixEmpty);
      } else if (outcome == InstantMixOutcome.started) {
        await openNowPlaying(context);
      }
    } catch (_) {
      showNgMusicToast(context, t.musicExperience.error);
    }
  }
}
