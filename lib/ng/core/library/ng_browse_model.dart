import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../media/library_filter_result.dart';
import '../../../media/library_query.dart';
import '../../../media/media_filter.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../media/media_library.dart';
import '../../../media/media_sort.dart';
import '../../../screens/libraries/alpha_jump_helper.dart';
import '../../../services/library_query_translator.dart';
import '../../../services/storage_service.dart';
import '../../../utils/app_logger.dart';
import '../titles/library_roles.dart';
import '../titles/title_group.dart';
import 'merged_library_index.dart';
import 'ng_copy_watch_sync.dart';
import 'ng_library_data.dart';

/// What a library page shows: one library, or a merged group of copies (Movies + Movies4k + Movies3D).
@immutable
class NgLibrarySubject {
  NgLibrarySubject.single(MediaLibrary library) : group = null, members = List.unmodifiable([library]);

  NgLibrarySubject.merged(NgLibraryGroup this.group) : members = List.unmodifiable(group.members);

  final NgLibraryGroup? group;
  final List<MediaLibrary> members;

  bool get isMerged => group != null;

  /// The library the page is "about": the group's standard member, else the only one.
  MediaLibrary get primary => group?.primary ?? members.first;

  /// The rail and tab-memory key: the group key, else the library's global key.
  String get key => group?.key ?? primary.globalKey;
  String get title => primary.title;
  MediaKind get kind => primary.kind;

  /// Secondary members, in order (empty for a single library).
  List<MediaLibrary> get secondaries => [
    for (final library in members)
      if (library.globalKey != primary.globalKey) library,
  ];

  NgLibraryRole roleOf(MediaLibrary library) => group?.roleOf(library) ?? detectLibraryRole(library.title);

  Map<String, NgLibraryRole> get roles => {for (final library in members) library.globalKey: roleOf(library)};

  @override
  bool operator ==(Object other) =>
      other is NgLibrarySubject &&
      other.key == key &&
      listEquals([for (final m in other.members) m.globalKey], [for (final m in members) m.globalKey]);

  @override
  int get hashCode => Object.hash(key, Object.hashAll(members.map((m) => m.globalKey)));
}

/// Where the library page keeps a library's sort and filters: the same keys as Keith's library screen, so both
/// views agree.
abstract interface class NgBrowseStore {
  Future<({MediaSortChoice? sort, List<LibraryFilter> filters})> read(String libraryGlobalKey);
  Future<void> saveSort(String libraryGlobalKey, MediaSortChoice? sort);
  Future<void> saveFilters(String libraryGlobalKey, List<LibraryFilter> filters);
}

/// A stored sort: its key and direction.
@immutable
class MediaSortChoice {
  const MediaSortChoice(this.key, {this.descending = false});
  final String key;
  final bool descending;
}

/// [NgBrowseStore] over [StorageService].
class AppBrowseStore implements NgBrowseStore {
  const AppBrowseStore();

  @override
  Future<({MediaSortChoice? sort, List<LibraryFilter> filters})> read(String libraryGlobalKey) async {
    final storage = await StorageService.getInstance();
    final saved = storage.getLibrarySort(libraryGlobalKey);
    final key = saved?['key'];
    return (
      sort: key is String && key.isNotEmpty ? MediaSortChoice(key, descending: saved?['descending'] == true) : null,
      filters: storage.getLibraryFilters(sectionId: libraryGlobalKey),
    );
  }

  @override
  Future<void> saveSort(String libraryGlobalKey, MediaSortChoice? sort) async {
    final storage = await StorageService.getInstance();
    if (sort == null) {
      await storage.clearLibrarySort(libraryGlobalKey);
    } else {
      await storage.saveLibrarySort(libraryGlobalKey, sort.key, descending: sort.descending);
    }
  }

  @override
  Future<void> saveFilters(String libraryGlobalKey, List<LibraryFilter> filters) async {
    final storage = await StorageService.getInstance();
    await storage.saveLibraryFilters(filters, sectionId: libraryGlobalKey);
  }
}

/// The Browse grid's data (S2 library.png): every title of a library or of a merged group, sorted and filtered,
/// with the A-Z strip.
///
/// A single library pages on demand (sparse pages, so an A-Z jump loads only around the letter). A merged group
/// loads every member in the background and merges client-side ([MergedLibraryIndex]): the primary in server
/// order, copies attached to their title, titles only in a 4K or 3D library added once the primary is complete.
/// Requests are bounded per member. A failed member does not invalidate its siblings.
///
/// The A-Z strip shows for the title sort only, with at least [alphaMinItems] titles and [alphaMinLetters]
/// letters (P4). Plex jumps to the letter's position; Jellyfin and Emby filter by first letter
/// (`NameStartsWith`), and picking the active letter again clears it.
class NgBrowseModel extends ChangeNotifier {
  NgBrowseModel({
    required this.data,
    required this.subject,
    this.store = const AppBrowseStore(),
    this.pageSize = 60,
    this.mergedPageSize = 200,
  }) : _groupingToken = NgCopyRegistry.instance.groupingToken(subject.key);

  final NgLibraryData data;
  final NgLibrarySubject subject;
  final NgBrowseStore store;
  final int pageSize;
  final int mergedPageSize;

  static const int alphaMinItems = 80;
  static const int alphaMinLetters = 6;
  static const List<String> mediaBrowserLetters = [
    '#',
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
  ];

  List<MediaSort> _sorts = const [];
  MediaSort? _sort;
  bool _descending = false;
  List<LibraryFilter> _filters = const [];
  LibraryFilterResult _filterDefs = LibraryFilterResult.empty;
  String? _prefix;

  int _epoch = 0;
  bool _loading = true;
  Object? _error;
  bool _disposed = false;
  final _unavailable = <String, MediaLibrary>{};
  Iterable<MediaLibrary> get unavailable => _unavailable.values;
  String? _typeParam;

  // Single library: sparse pages.
  int _total = 0;
  final Map<int, List<MediaItem>> _pages = {};
  final Set<int> _loadingPages = {};
  final Set<int> _failedPages = {};

  // Merged group.
  MergedLibraryIndex? _index;

  // A-Z.
  AlphaJumpHelper? _plexLetters;
  List<String> _mergedLetters = const [];
  Map<String, int> _mergedLetterIndex = const {};

  List<MediaSort> get sortOptions => _sorts;
  MediaSort? get sort => _sort;
  bool get descending => _descending;
  List<LibraryFilter> get filters => _filters;
  LibraryFilterResult get filterDefinitions => _filterDefs;

  /// Active first-letter filter (Jellyfin, Emby), or null.
  String? get letterFilter => _prefix;

  bool get isLoading => _loading;
  Object? get error => _error;

  bool get _merged => subject.isMerged && _typeParam == null;

  /// Whether the titles shown are a merged group's, with the copies of one film counted once.
  bool get isMerged => _merged;

  /// The Plex metadata type a typed grouping browses (Seasons, Episodes, Albums, Tracks), or null for the library's
  /// own titles.
  String? get typeParam => _typeParam;

  /// Metadata type of each of his typed groupings; the library's own kind (movies, shows, artists, all) is null.
  static String? typeParamForGrouping(String grouping) => switch (grouping) {
    'seasons' => '3',
    'episodes' => '4',
    'albums' => '9',
    'tracks' => '10',
    _ => null,
  };

  /// Browses [grouping] (his Group by): a typed grouping lists that kind of item from this library alone.
  Future<void> applyGrouping(String grouping) async {
    final next = typeParamForGrouping(grouping);
    if (next == _typeParam) return;
    _typeParam = next;
    _prefix = null;
    // [start] loads the titles itself, with this grouping, once it has the saved sort.
    if (_restoring != null) return;
    await _reload();
  }

  /// Whether every member has finished loading (always true for a single library once the first page is in).
  bool get isComplete => _merged ? (_index?.isComplete ?? false) && _unavailable.isEmpty : !_loading;

  int get count => _merged ? (_index?.count ?? 0) : _total;

  /// The query's sort as the client comparator understands it.
  LibrarySort? get librarySort => LibraryQueryTranslator.parseSortParam(_sort?.getSortKey(descending: _descending));

  bool get _titleSort {
    final key = _sort?.key ?? '';
    return key.isEmpty || key.startsWith('titleSort');
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// While [start] reads the saved sort and filters. A reload in the meantime would cancel it, and the page would keep
  /// neither the saved sort nor the list of sorts to choose from.
  Completer<void>? _restoring;

  /// Restores the saved sort and filters and loads the first titles.
  Future<void> start() async {
    final epoch = ++_epoch;
    final restoring = _restoring = Completer<void>();
    try {
      final saved = await store.read(subject.primary.globalKey);
      if (epoch != _epoch) return;
      _filters = saved.filters;
      final sorts = await data.sortOptions(subject.primary).catchError((Object _) => const <MediaSort>[]);
      if (epoch != _epoch) return;
      _sorts = sorts;
      final choice = saved.sort;
      if (choice != null) {
        for (final option in sorts) {
          if (option.key == choice.key || option.descKey == choice.key) {
            _sort = option;
            _descending = choice.descending;
          }
        }
      }
      unawaited(_loadFilterDefinitions());
    } catch (error) {
      appLogger.w('NG library: restoring sort and filters failed', error: error);
    } finally {
      if (identical(_restoring, restoring)) _restoring = null;
      restoring.complete();
    }
    if (epoch != _epoch) return;
    await _reload();
  }

  Future<void> _loadFilterDefinitions() async {
    try {
      _filterDefs = await data.filters(subject.primary);
      _notify();
    } catch (error) {
      appLogger.w('NG library: filter list failed', error: error);
    }
  }

  LibraryQuery _query(MediaLibrary library, {required int offset, required int limit}) {
    final base = libraryQueryFromSelection(
      clauses: _filters,
      libraryKind: _typeParam != null ? null : library.kind,
      typeParam: _typeParam,
      sortParam: _sort?.getSortKey(descending: _descending),
      alphaPrefix: _prefix,
      offset: offset,
      limit: limit,
    );
    final kinds = base.kind == null && library.defaultBrowseKinds.isNotEmpty
        ? base.copyWith(includeKinds: library.defaultBrowseKinds)
        : base;
    // The library has its own Collections tab, so Browse lists titles only (R3); Plex mixes collection tiles in
    // unless told not to.
    if (library.isShared || library.backend.usesMediaBrowserApi) return kinds;
    return kinds.copyWith(
      filters: [
        ...kinds.filters,
        const LibraryFilter(field: 'includeCollections', values: ['0']),
      ],
    );
  }

  /// How many titles the library holds with no filter or letter (null until known, and for a merged group; loaded once
  /// a filter is on).
  int? get unfilteredCount => _unfilteredCount;
  int? _unfilteredCount;
  bool _unfilteredLoading = false;

  Future<void> _loadUnfilteredCount() async {
    if (_merged || _unfilteredCount != null || _unfilteredLoading) return;
    _unfilteredLoading = true;
    try {
      final library = subject.primary;
      final base = libraryQueryFromSelection(
        clauses: const [],
        libraryKind: library.kind,
        sortParam: null,
        alphaPrefix: null,
        offset: 0,
        limit: 1,
      );
      final query = base.kind == null && library.defaultBrowseKinds.isNotEmpty
          ? base.copyWith(includeKinds: library.defaultBrowseKinds)
          : base;
      _unfilteredCount = (await data.page(library, query)).totalCount;
      _notify();
    } catch (error) {
      appLogger.w('NG library: unfiltered count failed', error: error);
    } finally {
      _unfilteredLoading = false;
    }
  }

  Future<void> _reload() async {
    if (_filters.isNotEmpty || _prefix != null) unawaited(_loadUnfilteredCount());
    final epoch = ++_epoch;
    _loading = true;
    _error = null;
    _unavailable.clear();
    _pages.clear();
    _loadingPages.clear();
    _failedPages.clear();
    _total = 0;
    _index = null;
    _plexLetters = null;
    _mergedLetters = const [];
    _mergedLetterIndex = const {};
    _notify();
    if (_merged) {
      await _loadMerged(epoch);
    } else {
      await _loadPage(0, epoch);
      if (epoch != _epoch) return;
      _loading = false;
      _notify();
      unawaited(_loadPlexLetters(epoch));
    }
  }

  // ---- Single library ----

  Future<void> _loadPage(int page, int epoch) async {
    if (_pages.containsKey(page) || !_loadingPages.add(page)) return;
    try {
      final result = await data.page(
        subject.primary,
        _query(subject.primary, offset: page * pageSize, limit: pageSize),
      );
      if (epoch != _epoch) return;
      _pages[page] = result.items;
      _total = result.totalCount;
    } catch (error) {
      if (epoch != _epoch) return;
      appLogger.w('NG library: page $page failed', error: error);
      if (page == 0) _error = error;
      _failedPages.add(page);
    } finally {
      if (epoch == _epoch) _loadingPages.remove(page);
    }
    _notify();
  }

  Future<void> _loadPlexLetters(int epoch) async {
    if (!_titleSort || _prefix != null) return;
    try {
      final helper = await data.letters(subject.primary, filters: _filters, descending: _descending);
      if (epoch != _epoch) return;
      _plexLetters = helper;
      _notify();
    } catch (error) {
      appLogger.w('NG library: A-Z counts failed', error: error);
    }
  }

  // ---- Merged group ----

  final Object _groupingToken;
  bool get hasCurrentGrouping =>
      !subject.isMerged || identical(_groupingToken, NgCopyRegistry.instance.groupingToken(subject.key));
  Object? _copyLoad;

  Future<void> _loadMerged(int epoch) async {
    _copyLoad = hasCurrentGrouping && _filters.isEmpty && _prefix == null
        ? NgCopyRegistry.instance.beginLoad(subject.key)
        : null;
    _index = MergedLibraryIndex(group: subject.group!, sort: librarySort);
    await _loadMembers(epoch, subject.members);
  }

  bool _retrying = false;
  Future<void> retryUnavailable() async {
    if (_retrying || _unavailable.isEmpty) return;
    _retrying = true;
    try {
      await _loadMembers(_epoch, _unavailable.values.toList());
    } finally {
      _retrying = false;
    }
  }

  Future<void> _loadMembers(int epoch, List<MediaLibrary> members) async {
    final index = _index!;
    Future<void> load(MediaLibrary library) async {
      final key = library.globalKey;
      final primary = key == subject.primary.globalKey;
      final items = <MediaItem>[];
      final retry = _unavailable.containsKey(key);
      int nextPreview = mergedPageSize;
      try {
        while (epoch == _epoch) {
          final page = await data
              .page(library, _query(library, offset: items.length, limit: mergedPageSize))
              .timeout(const Duration(seconds: 30));
          if (epoch != _epoch) return;
          if (page.items.isEmpty) break;
          if (page.offset != items.length && items.isNotEmpty && page.items.first.globalKey == items.first.globalKey) {
            throw const FormatException('Repeated library page');
          }
          items.addAll(page.items);
          if (items.length >= page.totalCount) break;
          // Rebuilding the merged index on every page becomes quadratic for
          // large servers. Publish the first page, then double the preview.
          if (primary && !retry && items.length >= nextPreview) {
            index.setPrimary(items, complete: false);
            nextPreview = items.length * 2;
            _loading = false;
            _afterMergedChange(epoch);
          }
        }
        _unavailable.remove(key);
      } catch (error) {
        if (epoch != _epoch) return;
        appLogger.w('NG library member failed', error: error);
        _unavailable[key] = library;
        if (retry) return; // Keep the previous snapshot on a failed retry.
      }
      if (epoch != _epoch) return;
      if (primary) {
        index.setPrimary(items, complete: true);
      } else {
        index.setMember(key, items);
      }
      if (index.count > 0) _loading = false;
      _afterMergedChange(epoch);
    }

    await Future.wait(members.map(load));
    if (epoch != _epoch) return;
    _error = _unavailable.length == subject.members.length && index.count == 0
        ? StateError('No library responded')
        : null;
    _loading = false;
    _notify();
  }

  void _afterMergedChange(int epoch) {
    if (epoch != _epoch) return;
    final index = _index;
    // Copies of one film, for shared watched state once everything is in.
    final load = _copyLoad;
    if (load != null && index != null && isComplete) NgCopyRegistry.instance.replace(subject.key, load, index.titles);
    if (index != null && index.isComplete && _titleSort) _buildMergedLetters(index.titles);
    _notify();
  }

  void _buildMergedLetters(List<TitleGroup> titles) {
    final letters = <String>[];
    final at = <String, int>{};
    for (var i = 0; i < titles.length; i++) {
      final letter = ngFirstLetter(titles[i].display);
      if (at.containsKey(letter)) continue;
      at[letter] = i;
      letters.add(letter);
    }
    _mergedLetters = letters;
    _mergedLetterIndex = at;
  }

  // ---- Reading ----

  /// The title at [index], or null while its page is loading (single libraries load it on demand).
  TitleGroup? titleAt(int index) {
    if (index < 0 || index >= count) return null;
    if (_merged) {
      final titles = _index!.titles;
      return index < titles.length ? titles[index] : null;
    }
    final page = index ~/ pageSize;
    final items = _pages[page];
    if (items == null) {
      if (!_failedPages.contains(page)) unawaited(_loadPage(page, _epoch));
      return null;
    }
    final offset = index - page * pageSize;
    if (offset >= items.length) return null;
    return TitleGroup.single(items[offset], role: subject.roleOf(subject.primary));
  }

  /// Loads the pages covering [first]..[last] (single libraries).
  void ensureRange(int first, int last) {
    if (_merged || count == 0) return;
    final from = (first.clamp(0, count - 1)) ~/ pageSize;
    final to = (last.clamp(0, count - 1)) ~/ pageSize;
    for (var page = from; page <= to; page++) {
      if (!_failedPages.contains(page)) unawaited(_loadPage(page, _epoch));
    }
  }

  /// Whether the page holding [index] failed to load (the grid shows a Retry tile there).
  bool pageFailed(int index) => !_merged && _failedPages.contains(index ~/ pageSize);

  /// Loads the failed page holding [index] again.
  Future<void> retryPage(int index) {
    final page = index ~/ pageSize;
    if (!_failedPages.remove(page)) return Future.value();
    _notify();
    return _loadPage(page, _epoch);
  }

  /// The position of [item] (any copy) in the grid, or -1 when it is not loaded.
  int indexOfItem(MediaItem item) {
    if (_merged) return _index?.indexOfItem(item) ?? -1;
    for (final entry in _pages.entries) {
      final at = entry.value.indexWhere((candidate) => candidate.globalKey == item.globalKey);
      if (at >= 0) return entry.key * pageSize + at;
    }
    return -1;
  }

  // ---- A-Z ----

  /// Whether the server filters by letter (Jellyfin, Emby) rather than jumping.
  bool get lettersFilter => subject.primary.backend.usesMediaBrowserApi && !_merged;

  /// The letters of the strip, empty when it does not show.
  List<String> get letters {
    if (!_titleSort) return const [];
    if (_merged) {
      if (count < alphaMinItems || _mergedLetters.length < alphaMinLetters) return const [];
      return _mergedLetters;
    }
    if (lettersFilter) {
      if (_prefix == null && _total < alphaMinItems) return const [];
      return mediaBrowserLetters;
    }
    final helper = _plexLetters;
    if (helper == null || helper.letters.length < alphaMinLetters || _total < alphaMinItems) return const [];
    return helper.letters;
  }

  /// The letter of the title at [index], for the strip's current mark.
  String? letterAt(int index) {
    if (lettersFilter) return _prefix;
    if (_merged) {
      final title = titleAt(index);
      return title == null ? null : ngFirstLetter(title.display);
    }
    final helper = _plexLetters;
    if (helper == null || helper.letters.isEmpty) return null;
    return helper.currentLetter(index);
  }

  /// Picks [letter]: returns the grid position to move to (jump), or null when the grid reloads with the letter
  /// filter (or cleared it, when [letter] was already active).
  Future<int?> pickLetter(String letter) async {
    if (lettersFilter) {
      _prefix = _prefix == letter ? null : letter;
      await _reload();
      return null;
    }
    if (_merged) return _mergedLetterIndex[letter];
    final index = _plexLetters?.letterToIndex[letter];
    if (index != null) ensureRange(index, index + pageSize);
    return index;
  }

  // ---- Sort & filter ----

  Future<void> applySort(MediaSort? sort, {required bool descending}) async {
    if (_restoring != null) await _restoring!.future;
    if (_disposed) return;
    if (sort?.key == _sort?.key && descending == _descending) return;
    _sort = sort;
    _descending = sort == null ? false : descending;
    unawaited(
      store.saveSort(
        subject.primary.globalKey,
        sort == null ? null : MediaSortChoice(sort.key, descending: descending),
      ),
    );
    if (!_titleSort) _prefix = null;
    await _reload();
  }

  Future<void> applyFilters(List<LibraryFilter> filters) async {
    if (_restoring != null) await _restoring!.future;
    if (_disposed) return;
    if (listEquals(filters, _filters)) return;
    _filters = List.unmodifiable(filters);
    unawaited(store.saveFilters(subject.primary.globalKey, _filters));
    await _reload();
  }

  /// Applies a genre from the Genres tab: only that genre, then Browse.
  Future<void> applyGenre(String filterValue) => applyFilters([
    for (final clause in _filters)
      if (clause.field != MediaFilterField.genre) clause,
    LibraryFilter(field: MediaFilterField.genre, values: [filterValue]),
  ]);

  /// Number of filter categories in use (a range is two clauses on one field).
  int get activeFilterCount => _filters.map((clause) => clause.field).toSet().length;

  /// Loads everything again (refresh, after marking watched).
  Future<void> reload() async {
    if (_restoring == null) await _reload();
  }
}

/// The A-Z letter a title files under: the first letter of its sort title, without a leading article; '#' for
/// digits and symbols.
String ngFirstLetter(MediaItem item) {
  var text = (item.titleSort ?? item.title ?? '').trim().toUpperCase();
  for (final article in const ['THE ', 'A ', 'AN ']) {
    if (text.startsWith(article) && item.titleSort == null) {
      text = text.substring(article.length).trimLeft();
      break;
    }
  }
  if (text.isEmpty) return '#';
  final first = text[0];
  return RegExp(r'[A-Z]').hasMatch(first) ? first : (RegExp(r'\p{L}', unicode: true).hasMatch(first) ? first : '#');
}
