import 'package:plezy/widgets/media_context_menu.dart';
import 'dart:async';

import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/ng/core/search/library_search.dart';
import 'package:plezy/ng/core/home/home_engine.dart';
import 'package:plezy/ng/core/home/home_row.dart';
import 'package:plezy/ng/tv/home/ng_home_view_all.dart';
import 'package:plezy/ng/tv/home/ng_hero_band.dart';
import 'package:plezy/services/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/library_filter_result.dart';
import 'package:plezy/media/library_first_character.dart';
import 'package:plezy/media/library_genre.dart';
import 'package:plezy/media/library_query.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_hub.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_library.dart';
import 'package:plezy/media/media_playlist.dart';
import 'package:plezy/media/media_sort.dart';
import 'package:plezy/media/media_version.dart';
import 'package:plezy/ng/core/library/ng_browse_model.dart';
import 'package:plezy/ng/core/library/ng_library_data.dart';
import 'package:plezy/ng/tv/library/ng_library_list.dart';
import 'package:plezy/ng/tv/library/ng_library_view.dart';
import 'package:plezy/services/settings_service.dart' show ViewMode, SettingsService, ContinueWatchingAction;
import 'package:plezy/ng/core/titles/library_roles.dart';
import 'package:plezy/ng/tv/focus/ng_back_ladder.dart';
import 'package:plezy/ng/tv/home/ng_home_cards.dart';
import 'package:plezy/ng/tv/kit/ng_states.dart';
import 'package:plezy/ng/tv/library/ng_library_actions.dart';
import 'package:plezy/ng/tv/library/ng_library_screen.dart';
import 'package:plezy/ng/tv/library/ng_library_search.dart';
import 'package:plezy/ng/tv/theme/ng_tokens.dart';
import 'package:plezy/ng/tv/widgets/ng_surfaces.dart';
import 'package:plezy/widgets/system_clock.dart';
import 'package:plezy/screens/libraries/alpha_jump_helper.dart';
import 'package:plezy/screens/libraries/libraries_screen.dart' show LibraryTabType, visibleLibraryTabs;

import '../../../test_helpers/media_items.dart';
import '../../../test_helpers/prefs.dart';
import '../../kit/kit_board.dart' show loadNgFonts;
import '../../harness/ng_tv_harness.dart';

/// R2 library page in the 960x540 harness: focus paths (S2 §4), the tab rule, A-Z (Plex jump, Jellyfin letter
/// filter), merged cards with their badges and quality line, and the scoped search.

const _movies = MediaLibrary(
  id: '1',
  backend: MediaBackend.plex,
  title: 'Movies',
  kind: MediaKind.movie,
  serverId: 'tower',
);
const _movies4k = MediaLibrary(
  id: '2',
  backend: MediaBackend.plex,
  title: 'Movies4k',
  kind: MediaKind.movie,
  serverId: 'tower',
);
const _jellyMovies = MediaLibrary(
  id: 'j1',
  backend: MediaBackend.jellyfin,
  title: 'Films',
  kind: MediaKind.movie,
  serverId: 'jelly',
);

const _hd = [MediaVersion(id: 'hd', width: 1920, height: 1080)];
const _uhd = [MediaVersion(id: 'uhd', width: 3840, height: 2160)];

MediaItem _film(
  MediaLibrary library,
  String id,
  String title, {
  String? guid,
  List<MediaVersion> versions = _hd,
  int year = 2009,
}) => testMediaItem(
  id: id,
  kind: MediaKind.movie,
  title: title,
  year: year,
  guid: guid ?? 'plex://movie/$id',
  serverId: library.serverId,
  libraryId: library.id,
  mediaVersions: versions,
);

/// [count] films whose titles run through the alphabet, sorted, in [library].
List<MediaItem> _alphabet(MediaLibrary library, int count) {
  const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  return [
    for (var i = 0; i < count; i++)
      _film(
        library,
        '${library.id}-$i',
        '${letters[i * letters.length ~/ count]} film ${i.toString().padLeft(3, '0')}',
      ),
  ];
}

class _FakeData implements NgLibraryData, NgFolderData {
  _FakeData(
    this.items, {
    this.hubList = const [],
    this.genreList = const [],
    this.collectionList = const [],
    this.playlistList = const [],
  });

  final List<LibraryGenre> genreList;
  final List<MediaItem> collectionList;
  final List<MediaPlaylist> playlistList;
  final Map<String, List<MediaItem>> items;
  final List<MediaHub> hubList;
  final List<LibraryQuery> queries = [];
  Completer<void>? laterPages;

  @override
  Future<LibraryPage<MediaItem>> page(MediaLibrary library, LibraryQuery query) async {
    queries.add(query);
    if (query.offset > 0 && laterPages != null) await laterPages!.future;
    var list = items[library.globalKey] ?? const <MediaItem>[];
    final search = query.search?.toLowerCase();
    if (search != null) {
      list = [
        for (final item in list)
          if (item.title!.toLowerCase().contains(search)) item,
      ];
    }
    final prefix = query.nameStartsWith;
    if (prefix != null) {
      list = [
        for (final item in list)
          if (item.title!.startsWith(prefix)) item,
      ];
    }
    return LibraryPage(
      items: list.skip(query.offset).take(query.limit).toList(),
      totalCount: list.length,
      offset: query.offset,
    );
  }

  @override
  Future<List<MediaHub>> hubs(MediaLibrary library) async => hubList;

  @override
  Future<List<MediaItem>> collections(MediaLibrary library, {int size = 200}) async => collectionList;

  @override
  Future<List<MediaPlaylist>> playlists(MediaLibrary library, {int size = 200}) async => playlistList;

  @override
  Future<List<LibraryGenre>> genres(MediaLibrary library) async => genreList;

  @override
  Future<AlphaJumpHelper?> letters(
    MediaLibrary library, {
    required List<LibraryFilter> filters,
    required bool descending,
  }) async {
    if (library.backend.usesMediaBrowserApi) return null;
    final counts = <String, int>{};
    for (final item in items[library.globalKey] ?? const <MediaItem>[]) {
      final letter = item.title![0];
      counts[letter] = (counts[letter] ?? 0) + 1;
    }
    return AlphaJumpHelper([
      for (final entry in counts.entries) LibraryFirstCharacter(key: entry.key, title: entry.key, size: entry.value),
    ]);
  }

  @override
  Future<List<MediaSort>> sortOptions(MediaLibrary library) async => const [];

  @override
  Future<LibraryFilterResult> filters(MediaLibrary library) async => LibraryFilterResult.empty;

  /// Folder tree: roots by library, children by folder id.
  final Map<String, List<MediaItem>> folderTree = {};

  @override
  Future<List<MediaItem>> folderRoots(MediaLibrary library) async => folderTree['root'] ?? const [];

  @override
  Future<List<MediaItem>> folderChildren(MediaLibrary library, MediaItem folder) async =>
      folderTree[folder.id] ?? const [];
}

class _View implements NgLibraryViewOptions {
  _View({this.grouping = 'movies', this.viewMode = ViewMode.grid, this.density = 3});

  @override
  List<String> get groupings => const ['movies', 'folders'];
  @override
  String grouping;
  @override
  String get defaultGrouping => 'movies';
  @override
  ViewMode viewMode;
  @override
  int density;
  @override
  Future<void> setGrouping(String g) async => grouping = g;
  @override
  void setViewMode(ViewMode m) => viewMode = m;
  @override
  void setDensity(int d) => density = d;
}

class _FlakyData extends _FakeData {
  _FlakyData(super.items);

  bool failing = false;
  int calls = 0;

  @override
  Future<LibraryPage<MediaItem>> page(MediaLibrary library, LibraryQuery query) {
    if (failing && query.offset > 0) {
      calls++;
      return Future.error(StateError('offline'));
    }
    return super.page(library, query);
  }
}

class _GatedData extends _FakeData {
  _GatedData(super.items);

  Completer<void>? gate;

  @override
  Future<LibraryPage<MediaItem>> page(MediaLibrary library, LibraryQuery query) async {
    final g = gate;
    if (g != null) await g.future;
    return super.page(library, query);
  }
}

class _MemoryStore implements NgBrowseStore {
  _MemoryStore({this.filters = const []});

  final List<LibraryFilter> filters;

  @override
  Future<({MediaSortChoice? sort, List<LibraryFilter> filters})> read(String libraryGlobalKey) async =>
      (sort: null, filters: filters);

  @override
  Future<void> saveFilters(String libraryGlobalKey, List<LibraryFilter> filters) async {}

  @override
  Future<void> saveSort(String libraryGlobalKey, MediaSortChoice? sort) async {}
}

class _Actions implements NgLibraryActions {
  final List<Object> opened = [];
  final List<MediaItem> played = [];

  @override
  void open(BuildContext context, Object item, {bool details = false}) => opened.add(item);

  @override
  void play(BuildContext context, MediaItem item) => played.add(item);

  @override
  void showMenu(BuildContext focusContext) {}

  @override
  Widget decorate(
    BuildContext context,
    MediaItem item,
    Widget child, {
    bool continueWatching = false,
    VoidCallback? onChanged,
  }) => child;

  @override
  Widget? artworkFor(MediaItem item) => const ColoredBox(color: Color(0xFF333333));

  @override
  Future<bool> markWatched(BuildContext context, List<MediaItem> items, {required bool watched}) async => true;

  @override
  void manageLibraries(BuildContext context) {}

  @override
  void karaoke(BuildContext context) {}

  @override
  void findNext(BuildContext context, String libraryGlobalKey) {}

  @override
  void filesAndFolders(BuildContext context) {}

  @override
  Future<void> playRandom(BuildContext context, MediaLibrary library) async {}

  @override
  bool canShuffle(MediaLibrary library) => false;

  @override
  Future<void> shuffle(BuildContext context, MediaLibrary library) async {}
}

class _Rig {
  _Rig(this.screen, this.ladder, this.data, this.actions, this.searchedEverywhere);

  final GlobalKey<NgLibraryScreenState> screen;
  final NgBackLadder ladder;
  final _FakeData data;
  final _Actions actions;
  final List<String> searchedEverywhere;

  NgLibraryScreenState get state => screen.currentState!;
}

Future<_Rig> _pump(
  WidgetTester tester,
  NgLibrarySubject subject,
  _FakeData data, {
  NgPosterQualityMode? qualityMode,
  List<LibraryFilter> filters = const [],
  NgLibraryViewOptions? view,
}) async {
  final screen = GlobalKey<NgLibraryScreenState>();
  final ladder = NgBackLadder(onExit: () {});
  final actions = _Actions();
  final everywhere = <String>[];
  Widget child = NgLibraryScreen(
    key: screen,
    subject: subject,
    data: data,
    actions: actions,
    store: _MemoryStore(filters: filters),
    onSearchEverywhere: everywhere.add,
    viewOptions: view == null ? null : (context, subject) async => view,
  );
  if (qualityMode != null) child = NgPosterQualityScope(mode: qualityMode, child: child);
  await pumpNgTv(tester, NgBackLadderScope(ladder: ladder, child: child));
  screen.currentState!.focusFirst();
  await tester.pumpAndSettle();
  return _Rig(screen, ladder, data, actions, everywhere);
}

Future<void> _chooseTab(WidgetTester tester, LibraryTabType tab) async {
  ngTvController.focus(NgLibraryKeys.tab(tab));
  await tester.pump();
  await pressKey(tester, LogicalKeyboardKey.select);
}

void main() {
  setUpAll(loadNgFonts);
  setUp(resetSharedPreferencesForTest);

  test('merged 6001, narrowing to secondary two only', () async {
    final model = NgBrowseModel(
      data: _Grouped(),
      subject: NgLibrarySubject.merged(buildLibraryGroups([_movies, _movies4k]).single),
      store: _MemoryStore(),
    );
    await model.start();
    expect(model.count, 6001);
    expect(model.isComplete, isTrue);
    await model.applyGenre('SF');
    expect(model.count, 2);
    expect(model.titleAt(1)?.display.libraryId, _movies4k.id);
    model.dispose();
  });
  test('member error in Browse', () async {
    final data = _Grouped(fail: true);
    final model = NgBrowseModel(
      data: data,
      subject: NgLibrarySubject.merged(buildLibraryGroups([_movies, _movies4k]).single),
      store: _MemoryStore(),
    );
    await model.start();
    expect(model.count, 5999);
    expect(model.unavailable.single, _movies4k);
    expect(model.error, isNull);
    data.fail = false;
    await model.retryUnavailable();
    expect(model.count, 6001);
    expect(model.unavailable, isEmpty);
    model.dispose();
  });
  testWidgets('a merged library opened with a filter on names no total that counts copies twice', (tester) async {
    await _pump(
      tester,
      NgLibrarySubject.merged(buildLibraryGroups([_movies, _movies4k]).single),
      _Grouped(),
      filters: const [
        LibraryFilter(field: 'genre', values: ['SF']),
      ],
    );
    await _chooseTab(tester, LibraryTabType.browse);
    await tester.pumpAndSettle();
    expect(find.textContaining(t.ng.titlesCount(count: '2')), findsOneWidget);
    expect(find.textContaining('6,001'), findsNothing);
  });
  testWidgets('collections failed', (tester) async {
    await _pump(tester, NgLibrarySubject.single(_movies), _Broken());
    await _chooseTab(tester, LibraryTabType.collections);
    await tester.pumpAndSettle();
    expect(find.text(t.ng.loadFailed), findsOneWidget);
    expect(find.text(t.common.retry), findsOneWidget);
    expect(find.text(t.hubDetail.noItemsFound), findsNothing);
  });
  testWidgets('collections with equal names use server IDs for identity', (tester) async {
    final lists = [
      for (final id in ['1', '2', '2']) _film(_movies, id, 'Favourites').copyWith(kind: MediaKind.collection),
    ];
    final rig = await _pump(tester, NgLibrarySubject.single(_movies), _FakeData({}, collectionList: lists));
    await _chooseTab(tester, LibraryTabType.collections);
    await tester.pumpAndSettle();
    expect(find.textContaining('Favourites'), findsNWidgets(2));
    ngTvController.focus(NgLibraryKeys.cell(LibraryTabType.collections, 1));
    await tester.pump();
    await pressKey(tester, LogicalKeyboardKey.select);
    expect((rig.actions.opened.single as MediaItem).id, '2');
  });
  testWidgets('merged search failure', (tester) async {
    final subject = NgLibrarySubject.merged(buildLibraryGroups([_movies, _movies4k]).single);
    final data = _Broken();
    final search = NgLibrarySearch(data: data, subject: subject);
    search.setQuery('honey', immediate: true);
    await tester.pumpAndSettle();
    expect(search.results.single.display.title, 'Honey');
    expect(search.unavailable.single, _movies4k);
    expect(search.failed, isFalse);
    search.dispose();
  });
  testWidgets('library search pages every match and names the available sort options', (tester) async {
    final data = _FakeData({_movies.globalKey: _alphabet(_movies, 115)});
    await _pump(tester, NgLibrarySubject.single(_movies), data);
    await _chooseTab(tester, LibraryTabType.browse);
    ngTvController.focus(NgLibraryKeys.search);
    await tester.pump();
    await pressKey(tester, LogicalKeyboardKey.select);
    final inner = tester.state<NgLibrarySearchPanelState>(find.byType(NgLibrarySearchPanel));
    inner.search.setQuery('film', immediate: true);
    await tester.pumpAndSettle();
    expect(inner.search.results.length, 115);
    expect(data.queries.where((q) => q.search == 'film').map((q) => q.offset), [0, 60]);
    ngTvController.focus(NgSearchKeys.sort);
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.text(t.metadataEdit.newestFirst), findsWidgets);
    await tester.tap(find.text(t.metadataEdit.newestFirst).first);
    await tester.pumpAndSettle();
    expect(find.text(t.metadataEdit.newestFirst), findsOneWidget);
    inner.search.setQuery('unrelated');
    expect(inner.search.results, isEmpty);
    await tester.pump(const Duration(seconds: 1));
  });
  MediaHub h(String ident, String title, List<MediaItem> items) =>
      MediaHub(id: ident, identifier: ident, title: title, type: 'movie', serverId: 'tower', items: items);
  final cont = h('movie.inprogress.1', 'Continue Watching', [
    _film(_movies, 'a', 'Arrival').copyWith(durationMs: 90000, viewOffsetMs: 20000),
  ]);
  final recent = h('movie.recentlyadded', 'Recently Added', _alphabet(_movies, 7));

  test('configured viewing and duplicated shelves retain distinct menu and grid targets', () {
    final hubs = [
      for (var i = 0; i < 2; i++)
        MediaHub(
          id: 'series$i',
          identifier: 'custom.common',
          title: 'Highlights',
          type: 'movie',
          serverId: 'tower',
          items: _alphabet(i == 0 ? _movies : _movies4k, 8),
          more: true,
        ),
      cont,
      h('tv.nextup', 'Next up', cont.items),
    ];
    final rows = configuredHomeRows(hubs);
    expect(rows[2].canRemoveFromWatching, isTrue);
    expect(rows[3].canRemoveFromWatching, isFalse);
    expect(rows.map((row) => NgHomeViewAll.hubFor(row, hubs)?.id), hubs.map((h) => h.id));
  });
  test('View all keeps split shelves scoped to their library and server across refresh and cache reload', () {
    final hubs = [
      for (final lib in [_movies, _movies4k, _jellyMovies])
        MediaHub(
          id: 'shared',
          identifier: 'custom.repeated',
          title: 'Favorites',
          type: 'movie',
          serverId: lib.serverId,
          libraryId: lib.id,
          items: [_film(lib, 'a', 'A')],
          more: true,
        ),
    ];
    final rows = configuredHomeRows(hubs);
    for (final (index, row) in rows.indexed) {
      final cached = HomeRow.fromJson(row.copyWith().toJson());
      expect(cached, row);
      expect(NgHomeViewAll.hubFor(cached, hubs.reversed.toList()), same(hubs[index]));
      expect(NgHomeViewAll.hubFor(cached, [...hubs]..removeAt(index)), isNull);
    }
  });

  testWidgets('library viewing action and live visibility follow settings', (tester) async {
    final settings = await SettingsService.getInstance();
    await settings.write(SettingsService.continueWatchingAction, ContinueWatchingAction.play);
    final rig = await _pump(tester, NgLibrarySubject.single(_movies), _FakeData({}, hubList: [recent, cont]));
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(rig.actions.played.single.title, 'Arrival');
    expect(rig.actions.opened, isEmpty);
    await settings.write(SettingsService.continueWatchingAction, ContinueWatchingAction.details);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect((rig.actions.opened.single as MediaItem).title, 'Arrival');
    await settings.write(SettingsService.libraryContinueWatchingHidden, {_movies.globalKey});
    await tester.pumpAndSettle();
    expect(find.text('Continue watching'), findsNothing);
    expect(tester.widget<NgBandRows>(find.byType(NgBandRows)).rows.single.items.length, 7);
  });
  testWidgets('managed row order, watched filtering and View all apply to short rows', (tester) async {
    final settings = await SettingsService.getInstance();
    await settings.write(SettingsService.hideWatchedInHubs, true);
    await settings.write(SettingsService.libraryManagedRowOrder, {
      _movies.globalKey: ['custom', 'movie.recentlyadded'],
    });
    final custom = h('custom', 'New stories', [
      _film(_movies, 'already', 'Already watched').copyWith(viewCount: 1),
      _film(_movies, 'new', 'New story'),
    ]).copyWith(more: true);
    final local = h('movie.inprogress.1', 'Weiterschauen', cont.items);
    await _pump(tester, NgLibrarySubject.single(_movies), _FakeData({}, hubList: [recent, local, custom]));
    final rows = tester.widget<NgBandRows>(find.byType(NgBandRows)).rows;
    expect(rows.first.items.single.title, 'Arrival');
    expect(rows[1].items.single.id, 'new');
    expect(rows[1].onViewAll, isNotNull);
    expect(rows.last.onViewAll, isNull);
  });
  testWidgets('late hubs after library switch', (tester) async {
    final data = _Changing();
    final screen = GlobalKey<NgLibraryScreenState>();
    final actions = _Actions();
    final subject = ValueNotifier(NgLibrarySubject.single(_movies));
    final ladder = NgBackLadder(onExit: () {});
    await pumpNgTv(
      tester,
      NgBackLadderScope(
        ladder: ladder,
        child: ValueListenableBuilder<NgLibrarySubject>(
          valueListenable: subject,
          builder: (_, value, child) =>
              NgLibraryScreen(key: screen, subject: value, data: data, actions: actions, store: _MemoryStore()),
        ),
      ),
    );
    subject.value = NgLibrarySubject.single(_jellyMovies);
    await tester.pumpAndSettle();
    screen.currentState!.focusFirst();
    await tester.pumpAndSettle();
    final current = screen.currentState!.subject.primary.title;
    expect(current, _jellyMovies.title);
    expect(find.textContaining('Newest shelf'), findsWidgets);
    data.old.complete([_hub(_movies, 'First shelf')]);
    await tester.pumpAndSettle();
    ngTvController.focus(NgLibraryKeys.rowItem(0, 0));
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(find.textContaining('First shelf'), findsNothing);
    expect((actions.opened.single as MediaItem).serverId, _jellyMovies.serverId);
  });

  final hubs = [
    MediaHub(
      id: 'recent',
      identifier: 'movie.recentlyadded',
      title: 'Recently Added Movies',
      type: 'movie',
      serverId: 'tower',
      items: [for (var i = 0; i < 9; i++) _film(_movies, 'r$i', 'Recent $i')],
    ),
    MediaHub(
      id: 'top',
      identifier: 'movie.toprated',
      title: 'Top Rated',
      type: 'movie',
      serverId: 'tower',
      items: [for (var i = 0; i < 9; i++) _film(_movies, 't$i', 'Top $i')],
    ),
  ];

  testWidgets('opens on Recommended; Down reaches the first row, Up the tab; Right walks the tabs to the pills', (
    tester,
  ) async {
    final rig = await _pump(
      tester,
      NgLibrarySubject.single(_movies),
      _FakeData({_movies.globalKey: _alphabet(_movies, 30)}, hubList: hubs),
    );
    final tabs = visibleLibraryTabs(_movies);
    expect(rig.state.currentTab, LibraryTabType.recommended);
    // R8 L1: Recommended opens with the ring on the first poster.
    expect(focusedNgKey(tester), NgLibraryKeys.rowItem(0, 0));
    expect(find.text('Recently added'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgLibraryKeys.rowItem(1, 0));
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedNgKey(tester), NgLibraryKeys.tab(LibraryTabType.recommended));

    // A fast pass along the tabs (under the 250 ms pause on each) shows none of them; past the last come the pills.
    for (var i = 1; i < tabs.length; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 60));
      expect(focusedNgKey(tester), NgLibraryKeys.tab(tabs[i]));
    }
    expect(rig.state.currentTab, LibraryTabType.recommended, reason: 'passing over the tabs shows none of them');
    // S4: Recommended has no Search / Sort & filter / More pills, just the round "..." beside the clock, so Right
    // past the last tab lands on it.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 60));
    expect(focusedNgKey(tester), NgLibraryKeys.more);
    await tester.pump(const Duration(milliseconds: 500));
    expect(rig.state.currentTab, LibraryTabType.recommended, reason: 'focus left the last tab before its pause ended');
    expect(find.text('Sort & filter'), findsNothing);
    // On Browse they are back, and Right past the last tab walks them.
    await _chooseTab(tester, LibraryTabType.browse);
    expect(find.text('Sort & filter'), findsOneWidget);
    ngTvController.focus(NgLibraryKeys.tab(tabs.last));
    await tester.pump();
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgLibraryKeys.search);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgLibraryKeys.sort);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgLibraryKeys.more);
    await _chooseTab(tester, LibraryTabType.recommended);
    await tester.pumpAndSettle();

    // Back from the body returns to the current tab.
    ngTvController.focus(NgLibraryKeys.rowItem(0, 3));
    await tester.pump();
    rig.ladder.handleBack();
    await tester.pump();
    expect(focusedNgKey(tester), NgLibraryKeys.tab(LibraryTabType.recommended));
  });

  testWidgets('header pills: hidden on Recommended, Search and Sort & filter (and More) on Browse', (tester) async {
    final rig = await _pump(
      tester,
      NgLibrarySubject.single(_movies),
      _FakeData({_movies.globalKey: _alphabet(_movies, 30)}, hubList: hubs),
    );
    expect(rig.state.currentTab, LibraryTabType.recommended);
    expect(find.text('Sort & filter'), findsNothing);
    expect(find.text('Search'), findsNothing);
    expect(find.text('More'), findsNothing);
    // The clock stays, with the round glass "..." button beside it.
    expect(find.byType(SystemClock), findsOneWidget);
    expect(find.byKey(const ValueKey('ng-library-more-round')), findsOneWidget);
    await _chooseTab(tester, LibraryTabType.browse);
    await tester.pumpAndSettle();
    expect(find.text('Sort & filter'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(find.byKey(const ValueKey('ng-library-more-round')), findsNothing);
    // S4: the sort reads inside the Sort & filter pill, (the A-Z glass capsule is covered by the strip geometry tests).
    expect(find.textContaining('Title A to Z'), findsWidgets);
    await _chooseTab(tester, LibraryTabType.recommended);
    await tester.pumpAndSettle();
    expect(find.text('Sort & filter'), findsNothing);
  });

  group('Genres, Collections and Playlists are wide art tiles across the page', () {
    Future<_Rig> open(WidgetTester tester, LibraryTabType tab, _FakeData data) async {
      final rig = await _pump(tester, NgLibrarySubject.single(_movies), data);
      await _chooseTab(tester, tab);
      await tester.pumpAndSettle();
      return rig;
    }

    testWidgets('Genres: four tiles to a row spanning the page, a tint with the name when there is no art', (
      tester,
    ) async {
      final data = _FakeData(
        {_movies.globalKey: <MediaItem>[]},
        genreList: [
          for (final g in ['Action', 'Comedy', 'Drama', 'Horror', 'Sci-Fi']) LibraryGenre(title: g, filterValue: g),
        ],
      );
      await open(tester, LibraryTabType.genres, data);
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final first = tester.getRect(find.byKey(const ValueKey('ng-art-tile-Action')));
      final fourth = tester.getRect(find.byKey(const ValueKey('ng-art-tile-Horror')));
      final fifth = tester.getRect(find.byKey(const ValueKey('ng-art-tile-Sci-Fi')));
      expect(fourth.top, first.top, reason: 'four on a row');
      expect(fifth.top, greaterThan(first.top), reason: 'the fifth starts the next row');
      expect(
        fourth.right,
        greaterThan(screen.width * .85),
        reason: 'the row reaches across the page, no empty right half',
      );
      expect((first.width * 9 / 16 - first.height).abs(), lessThan(2), reason: '16:9 tiles');
      expect(find.text('Action'), findsOneWidget);
      // Down from the first tile goes to the tile below it.
      ngTvController.focus(NgLibraryKeys.cell(LibraryTabType.genres, 0));
      await tester.pump();
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedNgKey(tester), NgLibraryKeys.cell(LibraryTabType.genres, 4));
    });

    testWidgets('Playlists: tiles with the count; none yet: the empty state is centred', (tester) async {
      final some = _FakeData(
        {_movies.globalKey: <MediaItem>[]},
        playlistList: [
          const MediaPlaylist(
            id: 'p1',
            backend: MediaBackend.plex,
            title: 'Friday night',
            playlistType: 'video',
            leafCount: 12,
          ),
        ],
      );
      await open(tester, LibraryTabType.playlists, some);
      expect(find.text('Friday night'), findsOneWidget);
      expect(find.text('12 items'), findsOneWidget);
      final menu = tester.widget<MediaContextMenu>(
        find.ancestor(of: find.text('Friday night'), matching: find.byType(MediaContextMenu)),
      );
      expect((menu.item as MediaPlaylist).id, 'p1');
    });

    testWidgets('an empty Playlists tab is centred on the page', (tester) async {
      await open(tester, LibraryTabType.playlists, _FakeData({_movies.globalKey: <MediaItem>[]}));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final block = tester.getRect(find.byType(NgStateBlock));
      expect((block.center.dx - (screen.width + NgTokens.tv.railRestWidth) / 2).abs(), lessThan(80));
      expect(block.center.dy, greaterThan(screen.height * .3));
    });

    testWidgets('Collections: wide tiles, not a poster grid', (tester) async {
      final c1 = testMediaItem(id: 'c1', kind: MediaKind.collection, title: 'Trilogies', serverId: 's1');
      final data = _FakeData(
        {_movies.globalKey: <MediaItem>[]},
        collectionList: [
          c1,
          testMediaItem(id: 'c2', kind: MediaKind.collection, title: 'Holiday', serverId: 's1'),
        ],
      );
      await open(tester, LibraryTabType.collections, data);
      final menu = tester.widget<MediaContextMenu>(
        find.ancestor(of: find.text('Trilogies'), matching: find.byType(MediaContextMenu)),
      );
      expect(menu.item, same(c1));
      final a = tester.getRect(find.text('Trilogies'));
      expect(find.text('Holiday'), findsOneWidget);
      final tile = tester.getRect(find.byKey(ValueKey('ng-art-tile-${c1.globalKey}')));
      expect(tile.width / tile.height, closeTo(16 / 9, .1));
      expect(a.top, greaterThan(tile.top));
    });
  });

  testWidgets('Browse grid captions and the A-Z strip use the 15% larger sizes', (tester) async {
    await _pump(
      tester,
      NgLibrarySubject.single(_movies),
      _FakeData({_movies.globalKey: _alphabet(_movies, 30)}, hubList: hubs),
    );
    await _chooseTab(tester, LibraryTabType.browse);
    await tester.pumpAndSettle();
    final title = tester
        .widget<Text>(
          find
              .descendant(of: find.byKey(const ValueKey('ng-card-title-line')).first, matching: find.byType(Text))
              .first,
        )
        .style!
        .fontSize!;
    expect(title, NgHomeCard.gridTitleSize);
    expect(NgHomeCard.gridTitleSize, closeTo(11.25 * 1.15, .1));
    expect(NgTokens.tv.alphaLetter(const Color(0xFFFFFFFF)).fontSize, closeTo(11 * 1.15, .1));
  });

  testWidgets('a tab that keeps focus for 250 ms shows its page (no OK); a pass shorter than that shows nothing', (
    tester,
  ) async {
    final rig = await _pump(
      tester,
      NgLibrarySubject.single(_movies),
      _FakeData({_movies.globalKey: _alphabet(_movies, 30)}, hubList: hubs),
    );
    expect(rig.state.currentTab, LibraryTabType.recommended);
    ngTvController.focus(NgLibraryKeys.tab(LibraryTabType.browse));
    await tester.pump(const Duration(milliseconds: 120));
    expect(rig.state.currentTab, LibraryTabType.recommended, reason: 'not yet: under the pause');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(rig.state.currentTab, LibraryTabType.browse, reason: 'focus alone shows the tab');
  });

  testWidgets('rail opt-in restores this profile’s visible tab and falls back on a missing tab', (tester) async {
    final storage = await StorageService.getInstance();
    await storage.setActiveProfileId('profile-a');
    await storage.setRememberTvLibraryTab(true);
    await storage.saveLibraryTab(_movies.globalKey, LibraryTabType.browse.name);
    final rig = await _pump(
      tester,
      NgLibrarySubject.single(_movies),
      _FakeData({_movies.globalKey: _alphabet(_movies, 30)}, hubList: hubs),
    );
    await tester.pumpAndSettle();
    expect(rig.state.currentTab, LibraryTabType.browse);
    await _chooseTab(tester, LibraryTabType.collections);
    rig.state.openFromRail();
    await tester.pumpAndSettle();
    expect(rig.state.currentTab, LibraryTabType.collections);
    await storage.saveLibraryTab(_movies.globalKey, 'not-a-tab');
    rig.state.openFromRail();
    await tester.pumpAndSettle();
    expect(rig.state.currentTab, LibraryTabType.recommended);
    await storage.setActiveProfileId('profile-b');
    expect(storage.rememberTvLibraryTab, isFalse);
  });

  testWidgets('tab rule: a chosen tab stays while the page lives; opening from the rail goes back to Recommended', (
    tester,
  ) async {
    final rig = await _pump(
      tester,
      NgLibrarySubject.single(_movies),
      _FakeData({_movies.globalKey: _alphabet(_movies, 30)}, hubList: hubs),
    );
    await _chooseTab(tester, LibraryTabType.browse);
    expect(rig.state.currentTab, LibraryTabType.browse);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgLibraryKeys.cell(LibraryTabType.browse, 1));

    rig.state.openFromRail();
    await tester.pump();
    expect(rig.state.currentTab, LibraryTabType.recommended);
    await tester.pumpAndSettle();
    expect(rig.state.currentTab, LibraryTabType.recommended, reason: 'the old tab is not focused again');
    expect(focusedNgKey(tester), NgLibraryKeys.tab(LibraryTabType.recommended));
  });

  testWidgets('an empty Browse grid shows the NG empty state; with filters on it offers a focused Clear filters', (
    tester,
  ) async {
    final rig = await _pump(
      tester,
      NgLibrarySubject.single(_movies),
      _FakeData({_movies.globalKey: <MediaItem>[]}),
      filters: const [
        LibraryFilter(field: 'unwatched', values: ['1']),
      ],
    );
    await _chooseTab(tester, LibraryTabType.browse);
    await tester.pumpAndSettle();
    expect(find.text('No items found'), findsOneWidget);
    expect(find.text('No titles match these filters.'), findsOneWidget);
    expect(find.byKey(const ValueKey('ng-library-clear-filters')), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgLibraryKeys.clearFilters);
    await pressKey(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ng-library-clear-filters')), findsNothing);
    expect(find.text('This library has no titles yet.'), findsOneWidget);
    expect(rig.state.mounted, isTrue);
  });

  group('a page that fails to load', () {
    test('is marked failed (no retry storm) and loads again on retry', () async {
      final data = _FlakyData({_movies.globalKey: _alphabet(_movies, 130)});
      final model = NgBrowseModel(
        data: data,
        subject: NgLibrarySubject.single(_movies),
        store: _MemoryStore(),
        pageSize: 60,
      );
      await model.start();
      data.failing = true;
      model.ensureRange(60, 70);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(model.pageFailed(65), isTrue);
      expect(model.pageFailed(5), isFalse);
      final calls = data.calls;
      model.ensureRange(60, 70);
      model.titleAt(65);
      await Future<void>.delayed(Duration.zero);
      expect(data.calls, calls, reason: 'a failed page is not asked for again until Retry');
      data.failing = false;
      await model.retryPage(65);
      expect(model.pageFailed(65), isFalse);
      expect(model.titleAt(65), isNotNull);
      model.dispose();
    });
  });

  group('his library view', () {
    testWidgets('card size scales the posters and the row pitch from his density', (tester) async {
      final films = _alphabet(_movies, 30);
      await _pump(
        tester,
        NgLibrarySubject.single(_movies),
        _FakeData({_movies.globalKey: films}),
        view: _View(density: 5),
      );
      await _chooseTab(tester, LibraryTabType.browse);
      await tester.pumpAndSettle();
      final size = tester.getSize(find.byType(NgHomeCard).first);
      expect(size.width, closeTo(115 * 1.2, 0.5));
    });

    testWidgets('list view: one row per title; Up from the first goes to the tab, Down walks the rows', (tester) async {
      final films = _alphabet(_movies, 30);
      await _pump(
        tester,
        NgLibrarySubject.single(_movies),
        _FakeData({_movies.globalKey: films}),
        view: _View(viewMode: ViewMode.list),
      );
      await _chooseTab(tester, LibraryTabType.browse);
      await tester.pumpAndSettle();
      expect(find.byType(NgTitleRow), findsWidgets);
      expect(find.byType(NgHomeCard), findsNothing);
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedNgKey(tester), NgLibraryKeys.cell(LibraryTabType.browse, 0));
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedNgKey(tester), NgLibraryKeys.cell(LibraryTabType.browse, 1));
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedNgKey(tester), NgLibraryKeys.tab(LibraryTabType.browse));
    });

    testWidgets('a typed grouping (Seasons) browses that kind of item', (tester) async {
      final data = _FakeData({_movies.globalKey: _alphabet(_movies, 10)});
      await _pump(tester, NgLibrarySubject.single(_movies), data, view: _View(grouping: 'seasons'));
      await tester.pumpAndSettle();
      expect(data.queries.last.kind, MediaKind.season);
    });

    testWidgets('folders: rows open in place, Back goes one folder up', (tester) async {
      final data = _FakeData({_movies.globalKey: _alphabet(_movies, 5)});
      data.folderTree['root'] = [
        testMediaItem(id: 'f1', kind: MediaKind.folder, title: 'Extras folder', serverId: 'tower'),
      ];
      data.folderTree['f1'] = [_film(_movies, 'in1', 'Inside film')];
      final rig = await _pump(tester, NgLibrarySubject.single(_movies), data, view: _View(grouping: 'folders'));
      await _chooseTab(tester, LibraryTabType.browse);
      await tester.pumpAndSettle();
      expect(find.text('Extras folder'), findsOneWidget);
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      await pressKey(tester, LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.text('Inside film (2009)'), findsOneWidget);
      rig.ladder.handleBack();
      await tester.pumpAndSettle();
      expect(find.text('Extras folder'), findsOneWidget);
    });
  });

  testWidgets('Browse grid: Up goes to the control above the column, Right from the last column to A-Z, Plex jump', (
    tester,
  ) async {
    final films = _alphabet(_movies, 120);
    final rig = await _pump(tester, NgLibrarySubject.single(_movies), _FakeData({_movies.globalKey: films}));
    await _chooseTab(tester, LibraryTabType.browse);
    expect(find.text('120'), findsNothing, reason: 'the count shares the head line with the title');
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgLibraryKeys.cell(LibraryTabType.browse, 0));

    Future<void> upFrom(int index, Object expected) async {
      ngTvController.focus(NgLibraryKeys.cell(LibraryTabType.browse, index));
      await tester.pump();
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedNgKey(tester), expected, reason: 'Up from column ${index + 1}');
    }

    // Eight columns on the 1200 canvas; the controls are counted from the right edge.
    await upFrom(0, NgLibraryKeys.tab(LibraryTabType.browse));
    await upFrom(3, NgLibraryKeys.tab(LibraryTabType.browse));
    await upFrom(4, NgLibraryKeys.search);
    await upFrom(5, NgLibraryKeys.search);
    await upFrom(6, NgLibraryKeys.sort);
    await upFrom(7, NgLibraryKeys.more);

    // Right along row one, then off its end onto the A-Z strip at the current letter; Left comes back.
    ngTvController.focus(NgLibraryKeys.cell(LibraryTabType.browse, 0));
    await tester.pump();
    for (var i = 1; i < 8; i++) {
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(focusedNgKey(tester), NgLibraryKeys.cell(LibraryTabType.browse, 7));
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgLibraryKeys.letter('B'));
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgLibraryKeys.letter('C'));
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedNgKey(tester), NgLibraryKeys.cell(LibraryTabType.browse, 7));

    // Plex: OK on a letter jumps the grid to that letter's first title.
    final firstM = films.indexWhere((film) => film.title!.startsWith('M'));
    ngTvController.focus(NgLibraryKeys.letter('M'));
    await tester.pump();
    await pressKey(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(focusedNgKey(tester), NgLibraryKeys.cell(LibraryTabType.browse, firstM));

    // Back: grid to the tab.
    rig.ladder.handleBack();
    await tester.pump();
    expect(focusedNgKey(tester), NgLibraryKeys.tab(LibraryTabType.browse));
  });

  for (final cancel in [false, true]) {
    testWidgets('A-Z waits for a distant page and respects Back (cancel=$cancel)', (tester) async {
      final films = _alphabet(_movies, 1500);
      final data = _FakeData({_movies.globalKey: films})..laterPages = Completer<void>();
      final rig = await _pump(tester, NgLibrarySubject.single(_movies), data);
      await _chooseTab(tester, LibraryTabType.browse);
      ngTvController.focus(NgLibraryKeys.letter('N'));
      await tester.pump();
      await pressKey(tester, LogicalKeyboardKey.select);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      if (cancel) {
        rig.ladder.handleBack();
        await tester.pump();
      }
      data.laterPages!.complete();
      await tester.pumpAndSettle();
      final target = films.indexWhere((film) => film.title!.startsWith('N'));
      expect(
        focusedNgKey(tester),
        cancel ? NgLibraryKeys.tab(LibraryTabType.browse) : NgLibraryKeys.cell(LibraryTabType.browse, target),
      );
    });
  }

  testWidgets('last-column badges and focus ring stay clear of the A-Z strip', (tester) async {
    final films = [
      for (final film in _alphabet(_movies, 120))
        testMediaItem(
          id: film.id,
          kind: MediaKind.movie,
          title: film.title,
          year: 2009,
          serverId: 'tower',
          libraryId: _movies.id,
          mediaVersions: _uhd,
        ),
    ];
    await _pump(tester, NgLibrarySubject.single(_movies), _FakeData({_movies.globalKey: films}));
    await _chooseTab(tester, LibraryTabType.browse);
    ngTvController.focus(NgLibraryKeys.cell(LibraryTabType.browse, 7));
    await tester.pumpAndSettle();
    final card = find.byKey(ValueKey('ng-grid-${films[9].globalKey}'));
    final badge = find.descendant(of: card, matching: find.byKey(const ValueKey('ng-quality-badges')));
    final strip = tester.getRect(find.byKey(const ValueKey('ng-alpha-strip')));
    final tokens = NgTokens.tv;
    final poster = tester.getRect(card);
    // Focused: the poster grows by the card scale, the ring sits outside it.
    final grown = poster.width * (tokens.focus.cardScale - 1) / 2;
    final ringRight = poster.right + grown + tokens.focus.cardRingWidth;
    // S3 puts the strip box at x 896 to 912 with the letters centred on 904 (11/600, about 7 wide): the ring stays
    // clear of the letters.
    expect(
      ringRight,
      lessThan(strip.center.dx - 4),
      reason: 'ring right ${ringRight.toStringAsFixed(1)} vs strip ${strip.left}',
    );
    expect(tester.getRect(badge).right, lessThan(strip.left));
  });

  testWidgets('S3-SPEC library geometry holds on the 1200 x 675 canvas (within 2 dp)', (tester) async {
    final films = [
      for (final film in _alphabet(_movies, 120))
        testMediaItem(
          id: film.id,
          kind: MediaKind.movie,
          title: film.title,
          year: 2009,
          serverId: 'tower',
          libraryId: _movies.id,
        ),
    ];
    await _pump(tester, NgLibrarySubject.single(_movies), _FakeData({_movies.globalKey: films}));
    await _chooseTab(tester, LibraryTabType.browse);
    await tester.pumpAndSettle();
    // The page sits right of the rail at rest; the spec's x values are screen positions.
    final rail = NgTokens.tv.railRestWidth;
    Rect screen(Finder finder) => tester.getRect(finder).shift(Offset(rail, 0));
    void near(double actual, double spec, String what) =>
        expect((actual - spec).abs() <= 2, isTrue, reason: '$what: $actual, S2 says $spec');

    // S5 grid: 115 x 172 at a 127 x 222 pitch from (104, 98); 8 columns on the 1200 canvas.
    Rect cell(int i) => screen(
      find.descendant(of: find.byKey(ValueKey('ng-grid-${films[i].globalKey}')), matching: find.byType(NgCardFrame)),
    );
    final first = cell(0);
    near(first.left, 104 + 14, 'grid left');
    near(first.top, 98, 'grid top');
    near(first.width, 115, 'poster width');
    near(first.height, 172, 'poster height');
    near(cell(1).left - first.left, 127, 'column pitch');
    near(cell(8).top - first.top, 226, 'row pitch (172 + title and year, captions 15% larger)');
    near(cell(7).left, 104 + 14 + 7 * 127, 'eighth column');
    // A-Z strip 64 to 48 from the canvas's right edge.
    final strip = screen(find.byKey(const ValueKey('ng-alpha-strip')));
    near(strip.left, 1200 - 64, 'A-Z left');
    near(strip.right, 1200 - 48, 'A-Z right');
    near(screen(find.textContaining('titles', findRichText: true).first).left, 104, 'count line left');
  });

  for (final asEpisode in [true, false]) {
    testWidgets(
      'K6: the TV Shows hero synopsis keeps about 16 dp above the Continue watching title (${asEpisode ? "episode" : "film"} hero)',
      (tester) async {
        const shows = MediaLibrary(
          id: '9',
          backend: MediaBackend.plex,
          title: 'TV Shows',
          kind: MediaKind.show,
          serverId: 'tower',
        );
        const synopsis =
            'A long enough synopsis for the hero, well past the sixty characters it asks for, so that it takes both '
            'of the two lines it is allowed and nothing is left over on a third line.';
        MediaItem episode(int i) => testMediaItem(
          id: 'e$i',
          kind: asEpisode ? MediaKind.episode : MediaKind.movie,
          title: 'Episode $i',
          grandparentTitle: asEpisode ? 'Example Show' : null,
          parentIndex: asEpisode ? 2 : null,
          index: asEpisode ? i : null,
          summary: synopsis,
          serverId: 'tower',
          libraryId: shows.id,
        );
        final continueHub = MediaHub(
          id: 'continue',
          identifier: 'home.continue',
          title: 'Continue Watching',
          type: 'episode',
          serverId: 'tower',
          items: [for (var i = 1; i <= 6; i++) episode(i)],
        );
        NgLibraryScreen.debugNow = () => DateTime(2026, 12, 10, 20, 41);
        addTearDown(() => NgLibraryScreen.debugNow = null);
        await _pump(tester, NgLibrarySubject.single(shows), _FakeData(const {}, hubList: [continueHub]));
        await tester.pumpAndSettle();
        final rail = NgTokens.tv.railRestWidth;
        Rect screen(Finder finder) => tester.getRect(finder).shift(Offset(rail, 0));
        final synopsisBox = screen(find.textContaining('A long enough synopsis', findRichText: true).first);
        final title = screen(find.text('Continue watching').first);
        final gap = title.top - synopsisBox.bottom;
        expect(gap, inInclusiveRange(14, 18), reason: 'synopsis bottom ${synopsisBox.bottom}, title top ${title.top}');
        if (asEpisode) {
          await expectLater(
            find.byType(NgLibraryScreen),
            matchesGoldenFile('../../goldens/k6-tv-recommended-1200.png'),
          );
        }
      },
    );
  }

  testWidgets('Jellyfin A-Z filters by letter; picking the same letter again clears it', (tester) async {
    final films = _alphabet(_jellyMovies, 104);
    final rig = await _pump(tester, NgLibrarySubject.single(_jellyMovies), _FakeData({_jellyMovies.globalKey: films}));
    await _chooseTab(tester, LibraryTabType.browse);
    expect(rig.state.model.letters.first, '#');

    ngTvController.focus(NgLibraryKeys.letter('C'));
    await tester.pump();
    await pressKey(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(rig.data.queries.last.nameStartsWith, 'C');
    expect(rig.state.model.count, films.where((film) => film.title!.startsWith('C')).length);
    expect(focusedNgKey(tester), NgLibraryKeys.letter('C'), reason: 'focus stays on the strip');

    await pressKey(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(rig.data.queries.last.nameStartsWith, isNull);
    expect(rig.state.model.count, films.length);
  });

  group('merged Movies', () {
    final avatar = _film(_movies, 'a1', 'Avatar', guid: 'plex://movie/avatar');
    final avatar4k = _film(_movies4k, 'a2', 'Avatar', guid: 'plex://movie/avatar', versions: _uhd);
    final alien = _film(_movies, 'b1', 'Alien', year: 1979);
    final dune4k = _film(_movies4k, 'c2', 'Dune', versions: _uhd, year: 2021);
    final group = buildLibraryGroups([_movies, _movies4k]).single;
    _FakeData data() => _FakeData({
      _movies.globalKey: [alien, avatar],
      _movies4k.globalKey: [avatar4k, dune4k],
    });

    testWidgets('one card per film; badges name the special copies; focused shows one caption line', (tester) async {
      final rig = await _pump(tester, NgLibrarySubject.merged(group), data());
      await _chooseTab(tester, LibraryTabType.browse);
      expect(rig.state.model.count, 3, reason: 'Avatar in Movies and Movies4k is one card');

      final avatarCard = find.byKey(ValueKey('ng-grid-${avatar.globalKey}'));
      expect(avatarCard, findsOneWidget, reason: 'the standard copy is the card');
      final badges = find.descendant(of: avatarCard, matching: find.byKey(const ValueKey('ng-quality-badges')));
      expect(find.descendant(of: badges, matching: find.text('4K')), findsOneWidget);
      // S4: a frosted badge at the top-right, 6 in, inside the poster (it was bottom-right, 5 in).
      final badgeBox = tester.getRect(badges);
      final posterBox = tester.getRect(avatarCard);
      expect(posterBox.right - badgeBox.right, closeTo(6, 0.5));
      expect(badgeBox.top - posterBox.top, closeTo(6, 0.5));
      expect(badgeBox.left, greaterThan(posterBox.center.dx));
      final alienCard = find.byKey(ValueKey('ng-grid-${alien.globalKey}'));
      expect(
        find.descendant(of: alienCard, matching: find.byKey(const ValueKey('ng-quality-badges'))),
        findsNothing,
        reason: '1080p is silent',
      );

      // Grid order is title order: Alien, Avatar, Dune. Focus Avatar: one line, title and year.
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(
        find.byKey(const ValueKey('ng-card-title-line')),
        findsWidgets,
        reason: 'S5: every poster carries its title and year',
      );
      expect(find.textContaining('Avatar', findRichText: true), findsOneWidget);
      expect(find.text('4K · 1080p'), findsNothing, reason: 'badge mode has no quality line');

      await pressKey(tester, LogicalKeyboardKey.select);
      expect(rig.actions.opened.single, isA<MediaItem>());
    });

    testWidgets('a reload (a sort change) keeps naming the full title count until every copy is back', (tester) async {
      final data = _GatedData({
        _movies.globalKey: [alien, avatar],
        _movies4k.globalKey: [avatar4k, dune4k],
      });
      final rig = await _pump(tester, NgLibrarySubject.merged(group), data);
      await _chooseTab(tester, LibraryTabType.browse);
      expect(find.textContaining('3 titles', findRichText: true), findsOneWidget);
      data.gate = Completer<void>();
      unawaited(rig.state.model.reload());
      await tester.pump(const Duration(milliseconds: 50));
      expect(rig.state.model.count, lessThan(3), reason: 'mid-load the model only holds part of the titles');
      expect(
        find.textContaining('3 titles', findRichText: true),
        findsOneWidget,
        reason: 'the head line must not drop',
      );
      data.gate!.complete();
      data.gate = null;
      await tester.pumpAndSettle();
      expect(rig.state.model.count, 3);
      expect(find.textContaining('3 titles', findRichText: true), findsOneWidget);
    });

    testWidgets('quality line mode: the resting line under each special poster, 1080p silent', (tester) async {
      await _pump(tester, NgLibrarySubject.merged(group), data(), qualityMode: NgPosterQualityMode.line);
      await _chooseTab(tester, LibraryTabType.browse);
      expect(find.byKey(const ValueKey('ng-quality-badges')), findsNothing);
      final dune = find.byKey(ValueKey('ng-grid-${dune4k.globalKey}'));
      final caption = find.descendant(of: dune, matching: find.text('Dune'));
      final details = find.descendant(of: dune, matching: find.text('2021 · 4K'));
      expect(details, findsOneWidget);
      expect(tester.getTopLeft(details).dy, greaterThanOrEqualTo(tester.getBottomLeft(caption).dy));
      final alienCard = find.byKey(ValueKey('ng-grid-${alien.globalKey}'));
      expect(find.descendant(of: alienCard, matching: find.text('1080p')), findsNothing);
    });

    testWidgets('scoped search: keyboard first, results merged, Search everything, Back to keyboard then out', (
      tester,
    ) async {
      final rig = await _pump(tester, NgLibrarySubject.merged(group), data());
      // S4: the Search pill lives on Browse (Recommended shows the clock alone).
      await _chooseTab(tester, LibraryTabType.browse);
      ngTvController.focus(NgLibraryKeys.search);
      await tester.pump();
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(rig.state.isSearchOpen, isTrue);
      expect(find.byKey(const ValueKey('ng-search-panel')), findsOneWidget);
      expect(focusedNgKey(tester), NgSearchKeys.key(0));
      // S3: the panel x 92 to 410 clears the rail; its first key sits on the content edge, x 104 (screen).
      final rail = NgTokens.tv.railRestWidth;
      final panel = tester.getRect(find.byKey(const ValueKey('ng-search-panel'))).shift(Offset(rail, 0));
      expect((panel.left - 92).abs() <= 2 && (panel.right - 410).abs() <= 2, isTrue, reason: 'panel $panel');
      // G13: the card wraps its content (no recents: 353 tall).
      expect((panel.top - 14).abs() <= 2 && (panel.height - 353).abs() <= 2, isTrue, reason: 'panel $panel');

      // a, then v (row 4, column 4).
      await pressKey(tester, LogicalKeyboardKey.select);
      ngTvController.focus(NgSearchKeys.key(21));
      await tester.pump();
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(find.text('av'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      final searches = rig.data.queries.where((query) => query.search == 'av').toList();
      expect(searches.length, 2, reason: 'each member library is asked once');
      expect(find.byKey(const ValueKey('ng-search-results')), findsOneWidget);

      // Right from the keyboard's last column: the one result (both Avatars are one title), then the tile.
      for (var i = 0; i < 3; i++) {
        await pressKey(tester, LogicalKeyboardKey.arrowRight);
      }
      expect(focusedNgKey(tester), NgSearchKeys.result(0));
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedNgKey(tester), NgSearchKeys.searchEverything);
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(rig.searchedEverywhere, ['av']);

      // Up from the results: the scope tabs.
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedNgKey(tester), NgSearchKeys.inLibrary);

      // Back: to the keyboard, then out to Search Movies.
      rig.ladder.handleBack();
      await tester.pump();
      expect(focusedNgKey(tester)?.isWithin(NgSearchKeys.keyboard), isTrue);
      rig.ladder.handleBack();
      await tester.pumpAndSettle();
      expect(rig.state.isSearchOpen, isFalse);
      expect(focusedNgKey(tester), NgLibraryKeys.search);
    });
  });
}

MediaHub _hub(MediaLibrary lib, String title) =>
    MediaHub(id: lib.globalKey, title: title, type: 'movie', serverId: lib.serverId, items: _alphabet(lib, 8));

class _Changing extends _FakeData {
  _Changing() : super({});
  final old = Completer<List<MediaHub>>();
  @override
  Future<List<MediaHub>> hubs(MediaLibrary library) async {
    if (library == _movies) return old.future;
    return [_hub(library, 'Newest shelf')];
  }
}

class _Grouped extends _FakeData {
  _Grouped({this.fail = false}) : super({});
  bool fail;
  @override
  Future<LibraryPage<MediaItem>> page(MediaLibrary library, LibraryQuery query) async {
    final primary = library == _movies;
    if (fail && !primary) throw StateError('partial outage');
    final n = !query.filters.any((f) => f.field.startsWith('genre')) ? (primary ? 5999 : 2) : (primary ? 0 : 2);
    final list = [
      for (int i = query.offset; i < n && i < query.offset + query.limit; i++)
        _film(library, '${library.id}-$i', '${primary ? 'A' : 'B'}$i'),
    ];
    return LibraryPage(items: list, totalCount: n, offset: query.offset);
  }
}

class _Broken extends _FakeData {
  _Broken()
    : super({
        _movies.globalKey: [_film(_movies, 'x', 'Honey')],
      });
  final calls = <String>[];
  @override
  Future<LibraryPage<MediaItem>> page(MediaLibrary library, LibraryQuery query) async {
    if (library == _movies4k) {
      calls.add('failed');
      throw StateError('source gone');
    }
    final a = await super.page(library, query);
    calls.add('answered ${a.items.length}');
    return a;
  }

  @override
  Future<List<MediaItem>> collections(MediaLibrary library, {int size = 200}) async => throw StateError('unavailable');
}
