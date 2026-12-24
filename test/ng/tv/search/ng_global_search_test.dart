import 'package:plezy/media/media_person.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_library.dart';
import 'package:plezy/media/media_version.dart';
import 'package:plezy/ng/core/search/global_search.dart';
import 'package:plezy/ng/tv/focus/ng_back_ladder.dart';
import 'package:plezy/ng/tv/library/ng_library_actions.dart';
import 'package:plezy/ng/tv/search/ng_global_search.dart';
import 'package:plezy/ng/tv/theme/ng_tokens.dart';
import 'package:plezy/utils/platform_detector.dart';

import '../../../test_helpers/media_items.dart';
import '../../../test_helpers/prefs.dart';
import '../../harness/ng_tv_harness.dart';

const _hd = [MediaVersion(id: 'hd', width: 1920, height: 1080)];
const _uhd = [MediaVersion(id: 'uhd', width: 3840, height: 2160)];

MediaItem _movie(
  String id,
  String title, {
  String serverId = 'tower',
  String libraryId = '1',
  String? guid,
  List<MediaVersion> versions = _hd,
  int year = 2009,
}) => testMediaItem(
  id: id,
  kind: MediaKind.movie,
  title: title,
  year: year,
  guid: guid ?? 'plex://movie/$id',
  serverId: serverId,
  libraryId: libraryId,
  mediaVersions: versions,
);

MediaItem _show(String id, String title, {String serverId = 'tower', String libraryId = '2', int year = 2005}) =>
    testMediaItem(
      id: id,
      kind: MediaKind.show,
      title: title,
      year: year,
      guid: 'plex://show/$id',
      serverId: serverId,
      libraryId: libraryId,
    );

MediaItem _collection(String id, String title, {int count = 3}) => testMediaItem(
  id: id,
  kind: MediaKind.collection,
  title: title,
  childCount: count,
  serverId: 'tower',
  libraryId: '1',
);

class _FakeSearchSource implements NgSearchSource {
  _FakeSearchSource(this.handler);

  final Future<List<MediaItem>> Function(String query) handler;
  final List<String> queries = [];

  @override
  Future<List<MediaItem>> search(String query) {
    queries.add(query);
    return handler(query);
  }
}

class _MenuTarget extends StatelessWidget {
  const _MenuTarget(this.id, this.child);
  final String id;
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

class _Actions implements NgLibraryActions {
  final List<Object> opened = [];
  final List<MediaItem> played = [];

  @override
  void open(BuildContext context, Object item, {bool details = false}) => opened.add(item);

  @override
  void play(BuildContext context, MediaItem item) => played.add(item);

  @override
  void showMenu(BuildContext focusContext) => menus.add(focusContext.findAncestorWidgetOfExactType<_MenuTarget>()?.id);

  final menus = <String?>[];

  @override
  Widget decorate(
    BuildContext context,
    MediaItem item,
    Widget child, {
    bool continueWatching = false,
    VoidCallback? onChanged,
  }) => _MenuTarget(item.id, child);

  @override
  Widget? artworkFor(MediaItem item) => ColoredBox(color: NgTokens.tv.placeholder);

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
  _Rig(this.screen, this.ladder, this.source, this.actions, this.requests);

  final GlobalKey<NgGlobalSearchScreenState> screen;
  final NgBackLadder ladder;
  final _FakeSearchSource source;
  final _Actions actions;
  final List<String> requests;

  NgGlobalSearchScreenState get state => screen.currentState!;
}

Future<_Rig> _pump(
  WidgetTester tester,
  _FakeSearchSource source, {
  bool canRequest = false,
  List<String>? requests,
  Future<List<MediaItem>> Function()? newestMovies,
  Duration debounce = const Duration(milliseconds: 500),
}) async {
  final screen = GlobalKey<NgGlobalSearchScreenState>();
  final ladder = NgBackLadder(onExit: () {});
  final actions = _Actions();
  final capturedRequests = requests ?? <String>[];
  await pumpNgTv(
    tester,
    NgBackLadderScope(
      ladder: ladder,
      child: NgGlobalSearchScreen(
        key: screen,
        source: source,
        actions: actions,
        canRequest: canRequest,
        onRequest: requests == null && !canRequest ? null : capturedRequests.add,
        newestMovies: newestMovies,
        debounce: debounce,
      ),
    ),
  );
  screen.currentState!.focusFirst();
  await tester.pumpAndSettle();
  return _Rig(screen, ladder, source, actions, capturedRequests);
}

Future<void> _typeAv(WidgetTester tester) async {
  // 'a' is key 0 (already focused at start).
  await pressKey(tester, LogicalKeyboardKey.select);
  // 'v' is key 21 (row 3, col 3).
  ngTvController.focus(NgGlobalSearchKeys.keyboard.key(21));
  await tester.pump();
  await pressKey(tester, LogicalKeyboardKey.select);
}

void main() {
  setUp(() {
    resetSharedPreferencesForTest();
  });

  group('before anything is typed', () {
    final newest = [for (var i = 0; i < 15; i++) _movie('n$i', 'Newest $i', year: 2026)];

    testWidgets('the newest movies fill the page: asked once, at most twelve, Left returns to the keys, OK opens', (
      tester,
    ) async {
      var asked = 0;
      final rig = await _pump(
        tester,
        _FakeSearchSource((_) async => const []),
        newestMovies: () async {
          asked++;
          return newest;
        },
      );
      expect(asked, 1);
      expect(find.text(t.ng.justAddedMovies), findsOneWidget);
      expect(find.text(t.ng.typeToSearch), findsOneWidget);
      expect(find.text('Newest 0'), findsOneWidget);
      expect(ngTvController.nodeFor(NgGlobalSearchKeys.start(11)), isNotNull);
      expect(ngTvController.nodeFor(NgGlobalSearchKeys.start(12)), isNull);

      // The keys keep focus; Right from the last key of a row reaches the first card.
      expect(ngTvController.focusedKey, NgGlobalSearchKeys.keyboard.key(0));
      ngTvController.focus(NgGlobalSearchKeys.start(0));
      await tester.pump();
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(ngTvController.focusedKey, NgGlobalSearchKeys.start(1));
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(rig.actions.opened, [newest[1]]);
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(ngTvController.focusedKey?.isWithin(NgGlobalSearchKeys.keyboard.keyboard), isTrue);

      // Coming back to the page does not ask again.
      rig.state.focusFirst();
      await tester.pumpAndSettle();
      expect(asked, 1);
    });

    testWidgets('typing replaces the row with results; clearing brings it back', (tester) async {
      await _pump(
        tester,
        _FakeSearchSource((_) async => [_movie('a1', 'Avatar')]),
        newestMovies: () async => newest,
        debounce: Duration.zero,
      );
      expect(find.text(t.ng.justAddedMovies), findsOneWidget);
      await _typeAv(tester);
      await tester.pumpAndSettle();
      expect(find.text(t.ng.justAddedMovies), findsNothing);
      expect(find.text('Avatar'), findsWidgets);
    });

    testWidgets('no newest movies anywhere: the hint alone, as before', (tester) async {
      await _pump(tester, _FakeSearchSource((_) async => const []), newestMovies: () async => const []);
      expect(find.text(t.ng.justAddedMovies), findsNothing);
      expect(find.text(t.ng.typeToSearch), findsOneWidget);
    });

    testWidgets('reopening Search retries a cold library', (tester) async {
      var attempts = 0;
      final rig = await _pump(
        tester,
        _FakeSearchSource((_) async => const []),
        newestMovies: () async => ++attempts == 1 ? [] : newest,
      );
      expect(find.text(t.ng.justAddedMovies), findsNothing);
      rig.state.focusFirst();
      await tester.pumpAndSettle();
      expect(find.text('Newest 0'), findsOneWidget);
    });

    testWidgets('a failing library leaves the page as it was', (tester) async {
      await _pump(
        tester,
        _FakeSearchSource((_) async => const []),
        newestMovies: () async => throw StateError('offline'),
      );
      expect(tester.takeException(), isNull);
      expect(find.text(t.ng.justAddedMovies), findsNothing);
    });
  });

  const kinds = [
    MediaKind.movie,
    MediaKind.show,
    MediaKind.collection,
    MediaKind.season,
    MediaKind.episode,
    MediaKind.artist,
    MediaKind.album,
    MediaKind.track,
    MediaKind.playlist,
    MediaKind.clip,
    MediaKind.photo,
  ];
  List<MediaItem> makeItems(Iterable<MediaKind> kk) => [
    for (final k in kk)
      testMediaItem(id: k.name, kind: k, title: 'Signal ${k.name}', serverId: 'one', libraryId: 'abc'),
  ];
  testWidgets('desktop search edits directly in its native text field', (tester) async {
    final rig = await _pump(tester, _FakeSearchSource((_) async => const []));
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    rig.state.searchFor('');
    await tester.pump();
    final field = find.byKey(const ValueKey('ng-search-field'));
    expect(field, findsOneWidget);
    await tester.enterText(field, 'signal');
    await tester.pump(const Duration(milliseconds: 600));
    expect(rig.source.queries, ['signal']);
  });

  testWidgets('new query immediately invalidates an old result', (tester) async {
    final later = Completer<List<MediaItem>>();
    final rig = await _pump(
      tester,
      _FakeSearchSource((q) async => q == 'Alien' ? [_movie('x', 'Alien')] : later.future),
    );
    rig.state.searchFor('Alien');
    await tester.pumpAndSettle();
    rig.state.searchFor('Arrival');
    await tester.pump(const Duration(milliseconds: 850));
    expect(rig.state.search.total, 0);
    expect(find.byKey(const ValueKey('ng-search-row-movies')), findsNothing);
    expect(ngTvController.nodeFor(NgGlobalSearchKeys.result(NgSearchKind.movies, 0)), isNull);
    expect(rig.actions.opened, isEmpty);
    later.complete([_movie('y', 'Arrival')]);
    await tester.pumpAndSettle();
  });

  testWidgets('fast source is selectable until the next source replies', (tester) async {
    final src = _Slow();
    final rig = await _pump(tester, src);
    rig.state.searchFor('Avatar');
    await tester.pumpAndSettle();
    ngTvController.focus(NgGlobalSearchKeys.result(NgSearchKind.movies, 0));
    await tester.pump();
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    final old = focusedNgKey(tester);
    src.release.complete();
    await tester.pumpAndSettle();
    final now = focusedNgKey(tester);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(now, old);
    expect((rig.actions.opened.single as MediaItem).title, 'Avatar Two');
  });
  testWidgets('partial no results', (tester) async {
    final src = _Slow(empty: true);
    final rig = await _pump(tester, src);
    rig.state.searchFor('Ocean');
    src.release.complete();
    await tester.pumpAndSettle();
    expect(rig.state.search.batch.partial, isTrue);
    expect(find.textContaining(t.messages.searchPartialResults), findsOneWidget);
    expect(find.text(t.common.retry), findsOneWidget);
  });

  testWidgets('All count given eleven unique kinds', (tester) async {
    final rig = await _pump(tester, _FakeSearchSource((_) async => makeItems(kinds)));
    rig.state.searchFor('signal');
    await tester.pumpAndSettle();
    expect(rig.source.queries, ['signal']);
    final tab = find.byKey(const ValueKey('ng-search-tab-all'));
    expect(find.descendant(of: tab, matching: find.textContaining('11', findRichText: true)), findsOneWidget);
    for (final k in [
      'movies',
      'shows',
      'collections',
      'episodes',
      'tracks',
      'seasons',
      'artists',
      'albums',
      'playlists',
      'clips',
      'photos',
    ]) {
      expect(find.byKey(ValueKey('ng-search-tab-$k')), findsOneWidget);
    }
  });
  testWidgets('One-character title and punctuation', (tester) async {
    final rig = await _pump(tester, _FakeSearchSource((_) async => [_movie('m', 'M')]));
    rig.state.searchFor('M');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(rig.source.queries, ['M']);
    await tester.sendKeyEvent(LogicalKeyboardKey.minus, character: '-');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(rig.source.queries, ['M', 'M-']);
  });
  testWidgets('Recents across independent screens and sources', (tester) async {
    final rig = await _pump(tester, _FakeSearchSource((_) async => [_movie('m', 'Profile A')]));
    rig.state.searchFor('first profile query');
    await tester.pumpAndSettle();
    ngTvController.focus(NgGlobalSearchKeys.result(NgSearchKind.movies, 0));
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.select);
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, _FakeSearchSource((_) async => []));
    expect(find.text('first profile query'), findsNothing);
  });
  testWidgets('half-typed searches are not kept as recent, the one used is', (tester) async {
    final rig = await _pump(tester, _FakeSearchSource((_) async => [_movie('m', 'The Simpsons Movie')]));
    rig.state.searchFor('s');
    await tester.pumpAndSettle();
    rig.state.searchFor('simps');
    await tester.pumpAndSettle();
    expect(rig.state.recentQueries, isEmpty);
    ngTvController.focus(NgGlobalSearchKeys.result(NgSearchKind.movies, 0));
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(rig.state.recentQueries, ['simps']);
  });
  test('Seerr survives a server failure', () async {
    final fake = _FailingMedia();
    final model = NgGlobalSearch(source: fake);
    addTearDown(model.dispose);
    model.setQuery('query', immediate: true);
    await Future<void>.delayed(Duration.zero);
    expect(model.failed, false);
    expect(model.count(NgSearchKind.requestable), 1);
    expect(fake.requestCount, 1);
  });
  testWidgets('opens on keyboard key a and preserves panel/tab geometry on 1200x675 canvas', (tester) async {
    final source = _FakeSearchSource((_) async => [_movie('m1', 'Avatar')]);
    final rig = await _pump(tester, source);

    expect(focusedNgKey(tester), NgGlobalSearchKeys.keyboard.key(0));
    expect(find.text(t.ng.typeToSearch), findsOneWidget);

    final rail = NgTokens.tv.railRestWidth;
    final panel = tester.getRect(find.byKey(const ValueKey('ng-search-panel'))).shift(Offset(rail, 0));
    expect((panel.left - 92).abs() <= 2, isTrue, reason: 'panel left ${panel.left}');
    expect((panel.right - 410).abs() <= 2, isTrue, reason: 'panel right ${panel.right}');
    expect((panel.top - 14).abs() <= 2, isTrue, reason: 'panel top ${panel.top}');
    expect((panel.height - 353).abs() <= 2, isTrue, reason: 'panel wraps its content, height ${panel.height}');

    rig.state.searchFor('av');
    await tester.pumpAndSettle();

    final firstTab = tester.getRect(find.byKey(const ValueKey('ng-search-tab-all'))).shift(Offset(rail, 0));
    expect((firstTab.left - 422).abs() <= 2, isTrue, reason: 'tab left ${firstTab.left}');
    expect((firstTab.top - 24).abs() <= 2, isTrue, reason: 'tab top ${firstTab.top}');
  });

  testWidgets('typing "av" searches once after debounce, merges copies, and hides empty tabs', (tester) async {
    final avatarHd = _movie('m1', 'Avatar', serverId: 'tower', libraryId: '1', guid: 'plex://movie/avatar');
    final avatar4k = _movie(
      'm2',
      'Avatar',
      serverId: 'nas',
      libraryId: '1',
      guid: 'plex://movie/avatar',
      versions: _uhd,
    );
    final alien = _movie('m3', 'Alien', year: 1979);
    final airbender = _show('s1', 'Avatar: The Last Airbender');
    final source = _FakeSearchSource((_) async => [avatarHd, avatar4k, alien, airbender]);

    await _pump(tester, source);
    await _typeAv(tester);
    expect(find.text('av'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(source.queries, ['av']);

    // Tabs show counts (Avatar copies merged -> 2 movies + 1 show = 3) and hide empty Collections.
    final allTab = find.byKey(const ValueKey('ng-search-tab-all'));
    final moviesTab = find.byKey(const ValueKey('ng-search-tab-movies'));
    final showsTab = find.byKey(const ValueKey('ng-search-tab-shows'));
    expect(allTab, findsOneWidget);
    expect(moviesTab, findsOneWidget);
    expect(showsTab, findsOneWidget);
    expect(find.byKey(const ValueKey('ng-search-tab-collections')), findsNothing);
    expect(find.descendant(of: allTab, matching: find.textContaining('3', findRichText: true)), findsOneWidget);
    expect(find.descendant(of: moviesTab, matching: find.textContaining('2', findRichText: true)), findsOneWidget);
    expect(find.descendant(of: showsTab, matching: find.textContaining('1', findRichText: true)), findsOneWidget);
    // The count line under the tabs (search-1080): "3 results . \u201cav\u201d".
    expect(find.byKey(const ValueKey('ng-search-count')), findsOneWidget);
    expect(find.textContaining('3 results'), findsOneWidget);
    expect(find.textContaining('av\u201d'), findsOneWidget);
  });

  testWidgets('focus moves: Right to first movie, Up to tabs, Right to Movies grid, Back to keyboard', (tester) async {
    final avatar = _movie('m1', 'Avatar');
    final wayOfWater = _movie('m2', 'Avatar: The Way of Water', year: 2022);
    final airbender = _show('s1', 'Avatar: The Last Airbender');
    final source = _FakeSearchSource((_) async => [avatar, wayOfWater, airbender]);

    final rig = await _pump(tester, source);
    await _typeAv(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(find.text('Avatar'), findsOneWidget);
    // Key 'v' is index 21 (col 3): 3 Right presses cross col 4, col 5, and exit to the first movie.
    for (var i = 0; i < 3; i++) {
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(focusedNgKey(tester), NgGlobalSearchKeys.result(NgSearchKind.movies, 0));

    await pressKey(tester, LogicalKeyboardKey.mediaPlay);
    expect(rig.actions.played.length, 1);

    await pressKey(tester, LogicalKeyboardKey.select);
    expect(rig.actions.opened.length, 1);

    // Up from first row reaches the All tab; Right switches to Movies and shows the grid.
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.tab(null));
    expect(rig.state.tab, isNull);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.tab(NgSearchKind.movies));
    expect(rig.state.tab, NgSearchKind.movies);
    expect(find.byKey(const ValueKey('ng-search-grid-movies')), findsOneWidget);

    // The tab shows after it keeps focus for 250 ms; a pass over it shows nothing.
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(rig.state.tab, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 80));
    expect(focusedNgKey(tester), NgGlobalSearchKeys.tab(NgSearchKind.movies));
    expect(rig.state.tab, isNull, reason: 'under the pause');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 500));
    expect(rig.state.tab, isNull, reason: 'focus left Movies before its pause ended');
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(rig.state.tab, NgSearchKind.movies);

    // Down from the Movies tab enters the grid; Left from col 0 returns to the keyboard.
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.result(NgSearchKind.movies, 0));
    await pressKey(tester, LogicalKeyboardKey.contextMenu);
    expect(rig.actions.menus, ['m1']);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedNgKey(tester)?.isWithin(NgGlobalSearchKeys.keyboard.keyboard), isTrue);

    // Back from results returns to the keyboard.
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.result(NgSearchKind.movies, 0));
    rig.ladder.handleBack();
    await tester.pump();
    expect(focusedNgKey(tester)?.isWithin(NgGlobalSearchKeys.keyboard.keyboard), isTrue);
  });

  testWidgets('All tab renders Movies, TV Shows, Collections sections and Up/Down walks rows', (tester) async {
    final source = _FakeSearchSource(
      (_) async => [
        _movie('m1', 'Avatar'),
        _show('s1', 'Avatar: The Last Airbender'),
        _collection('c1', 'Avatar Collection', count: 3),
      ],
    );
    final rig = await _pump(tester, source);
    rig.state.searchFor('av');
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ng-search-section-movies')), findsOneWidget);
    expect(find.byKey(const ValueKey('ng-search-section-shows')), findsOneWidget);
    expect(find.byKey(const ValueKey('ng-search-section-collections')), findsOneWidget);
    expect(find.text('Avatar Collection'), findsOneWidget);
    expect(find.text(t.ng.titleCount(n: 3)), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.arrowRight); // a -> b
    for (var i = 0; i < 5; i++) {
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
    }
    expect(focusedNgKey(tester), NgGlobalSearchKeys.result(NgSearchKind.movies, 0));

    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.result(NgSearchKind.shows, 0));

    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.result(NgSearchKind.collections, 0));

    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.result(NgSearchKind.shows, 0));
  });

  testWidgets('request tile appears only with canRequest and calls onRequest with the query', (tester) async {
    final noRequestSource = _FakeSearchSource((_) async => [_movie('m1', 'Avatar')]);
    final noRequestRig = await _pump(tester, noRequestSource, canRequest: false);
    noRequestRig.state.searchFor('av');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ng-search-request')), findsNothing);

    final requests = <String>[];
    final withRequestSource = _FakeSearchSource((q) async => q == 'empty' ? const [] : [_movie('m1', 'Avatar')]);
    final rig = await _pump(tester, withRequestSource, canRequest: true, requests: requests);
    rig.state.searchFor('av');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ng-search-request')), findsOneWidget);

    // On Movies tab, the request tile also appears in the grid.
    ngTvController.focus(NgGlobalSearchKeys.tab(NgSearchKind.movies));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ng-search-request')), findsOneWidget);

    // Back to All tab, exit keyboard to movie 0, Right to the request tile, OK requests.
    ngTvController.focus(NgGlobalSearchKeys.tab(null));
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.result(NgSearchKind.movies, 0));
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgGlobalSearchKeys.request);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(requests, ['av']);

    // Empty results also offer the lone request tile.
    rig.state.searchFor('empty');
    await tester.pumpAndSettle();
    expect(find.text(t.ng.noResults), findsOneWidget);
    expect(find.byKey(const ValueKey('ng-search-request')), findsOneWidget);
    ngTvController.focus(NgGlobalSearchKeys.request);
    await tester.pump();
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(requests, ['av', 'empty']);
  });

  for (final cancel in [false, true]) {
    testWidgets('Right during search waits for hits, cancelled by Left: $cancel', (tester) async {
      final gate = Completer<List<MediaItem>>();
      await _pump(tester, _FakeSearchSource((_) => gate.future));
      await _typeAv(tester);
      await tester.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 3; i++) {
        await pressKey(tester, LogicalKeyboardKey.arrowRight);
      }
      if (cancel) await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      gate.complete([_movie('av', 'Avatar')]);
      await tester.pumpAndSettle();
      expect(
        focusedNgKey(tester),
        cancel ? NgGlobalSearchKeys.keyboard.key(22) : NgGlobalSearchKeys.result(NgSearchKind.movies, 0),
      );
    });
  }

  testWidgets('searchFor fills query and searches immediately, dropping stale answers', (tester) async {
    final slow = Completer<List<MediaItem>>();
    final fast = Completer<List<MediaItem>>();
    final source = _FakeSearchSource((q) => q == 'ab' ? slow.future : fast.future);
    final rig = await _pump(tester, source);

    rig.state.searchFor('ab');
    expect(rig.state.text, 'ab');
    expect(source.queries, ['ab']);
    await tester.pump();
    expect(find.byKey(const ValueKey('ng-search-loading')), findsOneWidget);

    rig.state.searchFor('dune');
    expect(rig.state.text, 'dune');
    expect(source.queries, ['ab', 'dune']);

    fast.complete([_movie('d1', 'Dune'), _movie('d2', 'Dune: Part Two')]);
    await tester.pumpAndSettle();
    expect(rig.state.search.total, 2);

    // Late answer from older 'ab' query is dropped.
    slow.complete([_movie('a1', 'Abandoned')]);
    await tester.pumpAndSettle();
    expect(rig.state.search.total, 2);
    expect(rig.state.search.movies.first.display.title, 'Dune');
  });

  testWidgets('source error shows loadFailed', (tester) async {
    final source = _FakeSearchSource((_) async => throw StateError('offline'));
    final rig = await _pump(tester, source);
    rig.state.searchFor('av');
    await tester.pumpAndSettle();
    expect(find.text(t.ng.loadFailed), findsOneWidget);
    expect(find.byKey(const ValueKey('ng-search-request')), findsNothing);
  });
}

class _FailingMedia implements NgSearchSource, NgSearchExtras {
  int requestCount = 0;
  @override
  Future<List<MediaItem>> search(String query) async => throw StateError('test only: all media servers unresponsive');
  @override
  Future<List<MediaPerson>> people(String query) async => [];
  @override
  Future<List<MediaItem>?> requestable(String query) async {
    requestCount++;
    return [_movie('m1', 'Available from Seerr')];
  }
}

class _Slow extends _FakeSearchSource implements NgProfileSearchSource {
  _Slow({this.empty = false}) : super((_) async => []);
  final bool empty;
  final release = Completer<void>();
  @override
  void cancel({bool resetSources = false}) {}
  @override
  Future<void> run(String query, ValueChanged<NgSearchBatch> publish) async {
    final first = [_movie('m1', 'Avatar'), _movie('m2', 'Avatar Two')];
    if (!empty) publish(NgSearchBatch(items: first));
    await release.future;
    publish(empty ? const NgSearchBatch(partial: true) : NgSearchBatch(items: [...first, _show('s', 'Avatar Air')]));
  }
}
