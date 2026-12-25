import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../media/media_rating.dart';
import '../../../media/media_role.dart';
import '../../../media/primary_trailer.dart';
import '../../../services/catalog/community_ratings.dart';
import '../../../utils/app_logger.dart';
import '../../../widgets/media_rating_badge.dart' show mediaRatingsFor;
import '../titles/library_roles.dart';
import '../titles/title_group.dart';
import '../titles/title_grouper.dart';
import 'ng_versions.dart';

/// Someone in the cast and crew row.
@immutable
class NgPerson {
  const NgPerson({required this.id, required this.name, this.role, this.thumbPath, this.isDirector = false});

  final String? id;
  final String name;
  final String? role;
  final String? thumbPath;
  final bool isDirector;
}

/// What a detail page needs from the servers. The app version calls the media clients; tests feed fixtures.
abstract interface class NgDetailSource {
  /// The full metadata of [item] (streams, cast, ratings), or null when it can't be had.
  Future<MediaItem?> full(MediaItem item);

  /// The other copies of [item] in other libraries or servers (the item itself may be included).
  Future<List<MediaItem>> copies(MediaItem item);

  Future<List<MediaItem>> related(MediaItem item);

  Future<List<MediaItem>> extras(MediaItem item);

  /// A show's seasons, or a season's episodes.
  Future<List<MediaItem>> children(MediaItem parent);

  /// The item [item] sits under (an episode's season, a season's show), or null when it has none or it can't be had.
  Future<MediaItem?> parent(MediaItem item);

  /// The episode a show continues with, when the server knows it.
  Future<MediaItem?> onDeck(MediaItem show);

  /// Whether the title is on a watchlist; null when no connected source can hold it.
  Future<bool?> inWatchlist(MediaItem item);

  /// The connected trackers' scores for the title (IMDb, TMDB, Trakt and the rest), each answer merged in as it
  /// arrives; empty when none is connected.
  Stream<List<MediaRatingSource>> communityRatings(MediaItem item);
}

/// The data of one movie or show page. Every part loads on its own; the page draws what is there.
class NgDetailController extends ChangeNotifier {
  NgDetailController({required MediaItem item, required this.source, this.initialSeasonId, this.initialSeasonIndex})
    : _item = item {
    _group = TitleGroup.single(item, role: _roleOf(item));
    _options = ngVersionOptions(_group);
  }

  final NgDetailSource source;

  /// The season to open on (a link into one season); else the season of the next episode.
  final String? initialSeasonId;
  final int? initialSeasonIndex;

  MediaItem _item;
  late TitleGroup _group;
  late List<NgVersionOption> _options;
  List<MediaItem> _related = const [];
  MediaItem? _trailer;
  List<MediaItem> _extras = const [];
  bool _extrasLoaded = false;
  bool? _watchlist;
  List<MediaRatingSource> _community = const [];
  StreamSubscription<List<MediaRatingSource>>? _communitySub;
  bool _loadedFull = false;
  bool _gone = false;
  bool _disposed = false;

  // Shows.
  List<MediaItem> _seasons = const [];
  int _seasonIndex = 0;
  final Map<String, List<MediaItem>> _episodes = {};
  MediaItem? _nextEpisode;

  MediaItem get item => _item;
  TitleGroup get group => _group;
  List<NgVersionOption> get options => _options;
  List<MediaItem> get related => _related;
  MediaItem? get trailer => _trailer;

  /// The extras the server lists for the title (the trailer is one of them).
  List<MediaItem> get extras => _extras;
  bool get extrasLoaded => _extrasLoaded;
  bool? get inWatchlist => _watchlist;
  bool get loadedFull => _loadedFull;

  /// The server answered that the title is not there (any more): the page shows the "gone" state.
  bool get isGone => _gone;

  /// Only the card is known: nothing the page needs beyond its title has come in yet.
  bool get isLoading => !_loadedFull && (isShow ? _seasons.isEmpty : (_item.mediaVersions ?? const []).isEmpty);

  bool get isShow => _item.kind == MediaKind.show;
  bool get watched => _group.watched;
  List<MediaItem> get seasons => _seasons;
  int get seasonIndex => _seasonIndex;
  MediaItem? get season => _seasonIndex < _seasons.length ? _seasons[_seasonIndex] : null;
  List<MediaItem>? episodesOf(MediaItem season) => _episodes[season.globalKey];
  MediaItem? get nextEpisode => _nextEpisode;

  /// The season after the chosen one, when the show has one (the Specials, season 0, are not "next").
  MediaItem? get nextSeason {
    for (var i = _seasonIndex + 1; i < _seasons.length; i++) {
      final s = _seasons[i];
      if (s.index == 0) continue;
      return s;
    }
    return null;
  }

  /// The year of the newest episode the server has. The seasons' own years can be years behind on a show that is still
  /// running, so the air dates of the episodes read so far count too ([_loadNewestSeason] reads the last season's).
  int? get lastAiredYear {
    int? last;
    void add(int? year) {
      if (year != null && (last == null || year > last!)) last = year;
    }

    for (final s in _seasons) {
      add(s.year);
    }
    for (final e in _episodes.values.expand((eps) => eps)) {
      add(DateTime.tryParse(e.originallyAvailableAt ?? '')?.year);
    }
    return last;
  }

  /// Cast and crew: directors first ("Director"), then the cast in billing order.
  List<NgPerson> get people {
    final out = <NgPerson>[];
    final directors = _item.directorRoles ?? const <MediaRole>[];
    for (final d in directors) {
      out.add(NgPerson(id: d.id, name: d.tag, thumbPath: d.thumbPath, isDirector: true));
    }
    if (directors.isEmpty) {
      for (final name in _item.directors ?? const <String>[]) {
        out.add(NgPerson(id: null, name: name, isDirector: true));
      }
    }
    for (final r in _item.roles ?? const <MediaRole>[]) {
      out.add(NgPerson(id: r.id, name: r.tag, role: r.role, thumbPath: r.thumbPath));
    }
    return out;
  }

  static NgLibraryRole _roleOf(MediaItem item) =>
      item.libraryTitle == null ? NgLibraryRole.standard : detectLibraryRole(item.libraryTitle!);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<T?> _guard<T>(String what, Future<T> Function() run) async {
    try {
      return await run();
    } catch (error, stackTrace) {
      appLogger.w('NG detail: $what failed', error: error, stackTrace: stackTrace);
      return null;
    }
  }

  /// Starts every load. Safe to call once.
  Future<void> load() async {
    await Future.wait([
      _loadFull(),
      _loadCopies(),
      _loadRelated(),
      _loadExtras(),
      _loadWatchlist(),
      Future.sync(_loadCommunity),
      if (isShow) _loadShow(),
    ]);
  }

  Future<void> _loadFull() async {
    var answered = true;
    final full = await _guard('metadata', () async {
      try {
        return await source.full(_item);
      } catch (_) {
        answered = false;
        rethrow;
      }
    });
    if (_disposed) return;
    _loadedFull = true;
    if (full != null) {
      _item = full;
      _replaceCopy(full);
    } else if (answered) {
      // fetchItem returns null only for a 404; a failed request throws and keeps the card.
      _gone = true;
    }
    _notify();
  }

  /// Reads every copy again (playback has saved a new position or watched state): Resume, time left and the
  /// watched mark follow. A failed read keeps what the page has.
  Future<void> refreshProgress() async {
    if (_disposed || _gone) return;
    if (isShow) return refreshShow();
    final fulls = await Future.wait([for (final c in _group.copies) _guard('refresh', () => source.full(c.item))]);
    if (_disposed) return;
    for (final full in fulls) {
      if (full == null) continue;
      if (full.globalKey == _item.globalKey) _item = full;
      _replaceCopy(full);
    }
    _notify();
  }

  void _replaceCopy(MediaItem copy) {
    final copies = [
      for (final c in _group.copies)
        if (c.item.globalKey == copy.globalKey) TitleCopy(item: copy, role: c.role) else c,
    ];
    _group = TitleGroup(copies);
    _options = ngVersionOptions(_group);
  }

  Future<void> _loadCopies() async {
    if (isShow || _item.kind != MediaKind.movie) return;
    final found = await _guard('copies', () => source.copies(_item));
    if (_disposed || found == null || found.isEmpty) return;
    final all = <String, MediaItem>{for (final c in _group.copies) c.item.globalKey: c.item};
    for (final f in found) {
      all.putIfAbsent(f.globalKey, () => f);
    }
    final groups = groupTitles(
      all.values.toList(),
      roles: {
        for (final i in all.values)
          if (i.libraryGlobalKey != null) i.libraryGlobalKey!: _roleOf(i),
      },
    );
    final mine = groups.firstWhere(
      (g) => g.copies.any((c) => c.item.globalKey == _item.globalKey),
      orElse: () => _group,
    );
    if (mine.copies.length <= _group.copies.length) return;
    _group = mine;
    _options = ngVersionOptions(_group);
    _notify();
    // Exact labels (HDR, sound) need each copy's streams: fetch the copies that came from list results.
    for (final copy in mine.copies) {
      if (copy.item.globalKey == _item.globalKey) continue;
      unawaited(
        _guard('copy metadata', () => source.full(copy.item)).then((full) {
          if (_disposed || full == null) return;
          _replaceCopy(full);
          _notify();
        }),
      );
    }
  }

  Future<void> _loadRelated() async {
    final related = await _guard('related', () => source.related(_item));
    if (_disposed || related == null) return;
    _related = related;
    _notify();
  }

  Future<void> _loadExtras() async {
    final extras = await _guard('extras', () => source.extras(_item));
    if (_disposed) return;
    _extrasLoaded = true;
    if (extras == null) return _notify();
    _extras = extras;
    _trailer = primaryTrailer(_item, extras);
    _notify();
  }

  Future<void> _loadWatchlist() async {
    final on = await _guard('watchlist', () => source.inWatchlist(_item));
    if (_disposed) return;
    _watchlist = on;
    _notify();
  }

  /// The tracker scores of a movie or show, merged into the server's own as each tracker answers.
  void _loadCommunity() {
    if (_item.kind != MediaKind.movie && _item.kind != MediaKind.show) return;
    try {
      _communitySub = source.communityRatings(_item).listen((ratings) {
        if (_disposed) return;
        _community = ratings;
        _notify();
      }, onError: (Object _) {});
    } catch (_) {
      // best-effort: no scores without a tracker.
    }
  }

  /// The server's scores with the connected trackers' merged in (the app's own merge).
  List<MediaRatingSource> get scores => withCommunityRatings(mediaRatingsFor(_item), _community);

  Future<void> _loadShow() async {
    final results = await Future.wait([
      _guard('seasons', () => source.children(_item)),
      _guard('on deck', () => source.onDeck(_item)),
    ]);
    if (_disposed) return;
    final seasons = (results[0] as List<MediaItem>?) ?? const [];
    _seasons = seasons.where((s) => s.kind == MediaKind.season).toList();
    if (_seasons.isEmpty) _seasons = seasons;
    _nextEpisode = results[1] as MediaItem?;
    final next = _nextEpisode;
    final asked = initialSeasonId != null
        ? _seasons.indexWhere((s) => s.id == initialSeasonId)
        : initialSeasonIndex != null
        ? _seasons.indexWhere((s) => s.index == initialSeasonIndex)
        : -1;
    if (asked >= 0) {
      _seasonIndex = asked;
    } else if (next != null) {
      final i = _seasons.indexWhere((s) => s.id == next.parentId || (s.index != null && s.index == next.parentIndex));
      if (i >= 0) _seasonIndex = i;
    } else {
      final firstUnwatched = _seasons.indexWhere((s) => !s.isWatched);
      if (firstUnwatched >= 0) _seasonIndex = firstUnwatched;
    }
    _notify();
    final s = season;
    if (s != null) await _loadEpisodes(s);
    final following = nextSeason;
    if (following != null) unawaited(_loadEpisodes(following));
    unawaited(_loadNewestSeason());
    if (_nextEpisode == null && s != null) {
      final eps = episodesOf(s) ?? const [];
      _nextEpisode = eps.firstWhere((e) => !e.isWatched, orElse: () => eps.isEmpty ? s : eps.first);
      if (_nextEpisode == s) _nextEpisode = null;
      _notify();
    }
  }

  /// Loads the chosen season's episodes again (after something changed on another page).
  Future<void> refreshSeason() async {
    final s = season;
    if (s == null) return;
    _episodes.remove(s.globalKey);
    await _loadEpisodes(s);
  }

  /// A show after playback: the on-deck episode and the chosen and next season's episodes are read again, so Resume
  /// or Next, the watched marks and the progress bars follow. A failed read keeps what the page has.
  Future<void> refreshShow() async {
    if (_disposed || _gone || !isShow || _seasons.isEmpty) return;
    final deck = await _guard('on deck', () => source.onDeck(_item));
    if (_disposed) return;
    if (deck != null) _nextEpisode = deck;
    for (final s in [season, nextSeason]) {
      if (s == null) continue;
      final eps = await _guard('episodes', () => source.children(s));
      if (_disposed) return;
      if (eps != null) _episodes[s.globalKey] = eps;
    }
    _notify();
  }

  Future<void> _loadEpisodes(MediaItem season) async {
    if (_episodes.containsKey(season.globalKey)) return;
    final eps = await _guard('episodes', () => source.children(season));
    if (_disposed) return;
    _episodes[season.globalKey] = eps ?? const [];
    _notify();
  }

  /// The last season's episodes, for [lastAiredYear]. A failed read is not kept: opening that season reads it again.
  Future<void> _loadNewestSeason() async {
    MediaItem? newest;
    for (final s in _seasons) {
      if ((s.index ?? 0) > (newest?.index ?? 0)) newest = s;
    }
    if (newest == null || _episodes.containsKey(newest.globalKey) || newest.globalKey == nextSeason?.globalKey) return;
    final key = newest.globalKey;
    final eps = await _guard('newest season', () => source.children(newest!));
    if (_disposed || eps == null || _episodes.containsKey(key)) return;
    _episodes[key] = eps;
    _notify();
  }

  /// Shows another season's episodes (they load the first time).
  void selectSeason(int index) {
    if (index < 0 || index >= _seasons.length || index == _seasonIndex) return;
    _seasonIndex = index;
    _notify();
    unawaited(_loadEpisodes(_seasons[index]));
    final following = nextSeason;
    if (following != null) unawaited(_loadEpisodes(following));
  }

  /// Marks every copy watched or not, here at once; the server calls are the caller's.
  void applyWatched(bool watched) {
    _group = TitleGroup([
      for (final c in _group.copies) TitleCopy(item: c.item.withWatchedFlag(watched), role: c.role),
    ]);
    _options = ngVersionOptions(_group);
    _item = _item.withWatchedFlag(watched);
    _notify();
  }

  void applyWatchlist(bool on) {
    _watchlist = on;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_communitySub?.cancel());
    super.dispose();
  }
}
