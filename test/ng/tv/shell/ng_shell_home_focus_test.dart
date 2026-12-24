import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_hub.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/navigation/navigation_tabs.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/core/home/home_cache.dart';
import 'package:plezy/ng/core/home/home_feed.dart';
import 'package:plezy/ng/core/home/home_row.dart';
import 'package:plezy/ng/tv/focus/ng_focus_key.dart';
import 'package:plezy/ng/tv/focus/ng_focus_target.dart';
import 'package:plezy/ng/tv/home/ng_home_actions.dart';
import 'package:plezy/ng/tv/home/ng_home_cards.dart';
import 'package:plezy/ng/tv/home/ng_home_screen.dart';
import 'package:plezy/ng/tv/home/ng_spotlight.dart';
import 'package:plezy/ng/tv/kit/ng_rows.dart';
import 'package:plezy/ng/tv/shell/ng_menu_panel.dart';
import 'package:plezy/ng/tv/shell/ng_rail.dart';
import 'package:plezy/ng/tv/shell/ng_rail_entries.dart';
import 'package:plezy/ng/tv/shell/ng_shell_frame.dart';
import 'package:plezy/ng/tv/theme/ng_tokens.dart';
import 'package:plezy/ng/tv/widgets/ng_surfaces.dart';

import '../../../test_helpers/media_items.dart';
import '../../harness/ng_tv_harness.dart';

const _titles = HomeRowTitles(
  keepWatching: 'Keep watching',
  justAddedMovies: 'Just added: movies',
  newEpisodes: 'New episodes of your shows',
  justAddedShows: 'Just added: TV',
);

const _summary = 'A long enough synopsis for the spotlight, well past the sixty characters it asks for.';

class _Source extends ChangeNotifier implements HomeShelfSource {
  _Source(this.onDeck, this.hubs);

  @override
  final List<MediaItem> onDeck;

  @override
  final List<MediaHub> hubs;

  @override
  bool get isOnDeckLoading => false;

  @override
  bool get areHubsLoading => false;

  @override
  Future<void> load() async {}
}

class _Actions implements NgHomeActions {
  final List<String> calls = [];

  @override
  void open(BuildContext context, MediaItem item, {required bool keepWatching}) =>
      calls.add('open:${item.id}:$keepWatching');

  @override
  void play(BuildContext context, MediaItem item) => calls.add('play:${item.id}');

  @override
  void details(BuildContext context, MediaItem item) => calls.add('details:${item.id}');

  @override
  void showMenu(BuildContext focusContext) => calls.add('menu');

  @override
  Widget decorate(
    BuildContext context,
    MediaItem item, {
    required bool keepWatching,
    required VoidCallback onRemovedFromKeepWatching,
    required Widget child,
  }) => child;

  @override
  Widget? artworkFor(MediaItem item) => const ColoredBox(color: Color(0xFF333333));
}

MediaItem _episode(String id, String show, {int? offset}) => testMediaItem(
  id: id,
  kind: MediaKind.episode,
  title: 'Episode $id',
  parentId: 'season-$show',
  grandparentId: show,
  grandparentTitle: 'Show $show',
  parentIndex: 1,
  index: 2,
  serverId: 's1',
  durationMs: 1000,
  viewOffsetMs: offset,
);

MediaItem _movie(String id, {bool spotlight = false, int addedAt = 0}) => testMediaItem(
  id: id,
  kind: MediaKind.movie,
  title: 'Movie $id',
  year: 2020,
  serverId: 's1',
  addedAt: addedAt,
  summary: spotlight ? _summary : null,
  artPath: spotlight ? '/art/$id' : null,
);

HomeFeed _feed() {
  final onDeck = [
    _episode('kw1', 'a', offset: 300),
    _episode('kw2', 'b', offset: 500),
    _episode('kw3', 'c', offset: 200),
  ];
  final recent = MediaHub(
    id: 'recent',
    identifier: 'movie.recentlyadded',
    title: 'Recently Added Movies',
    type: 'movie',
    serverId: 's1',
    items: [for (var i = 1; i <= 24; i++) _movie('new$i', spotlight: true, addedAt: 1000 + i)],
  );
  final top = MediaHub(
    id: 'top',
    identifier: 'movie.topwatched',
    title: 'Top in Movies',
    type: 'movie',
    serverId: 's1',
    items: [for (var i = 1; i <= 8; i++) _movie('top$i')],
  );
  return HomeFeed(
    source: _Source(onDeck, [recent, top]),
    cache: MemoryHomeCacheStore(),
    profileKey: 'test',
    titles: _titles,
    clock: () => DateTime(2026, 12, 10, 20),
  );
}

const _home = NgRailEntry(id: 'tab:discover', action: NgRailAction.tab, label: 'Home', tab: NavigationTabId.discover);
const _search = NgRailEntry(id: 'tab:search', action: NgRailAction.tab, label: 'Search', tab: NavigationTabId.search);
const _movies = NgRailEntry(
  id: 'library:movies',
  action: NgRailAction.library,
  label: 'Movies',
  tab: NavigationTabId.libraries,
  libraryKey: 'movies',
);
const _settings = NgRailEntry(
  id: 'tab:settings',
  action: NgRailAction.tab,
  label: 'Settings',
  tab: NavigationTabId.settings,
  bottom: true,
);
const _profile = NgRailEntry(id: 'profile', action: NgRailAction.profile, label: 'Profile');

class _Harness {
  final frame = GlobalKey<NgShellFrameState>();
  final home = GlobalKey<NgHomeScreenState>();
  final actions = _Actions();
  final chosen = <String>[];
  final panelRuns = <String>[];
  late final HomeFeed feed = _feed();
  String current = _home.id;
  int goHome = 0;
  int exitBacks = 0;
  int extraMenuRows = 0;
  bool pinned = false;
  bool merge = true;
  late StateSetter rebuild;

  Widget build() => StatefulBuilder(
    builder: (context, setState) {
      rebuild = setState;
      return NgShellFrame(
        pinned: pinned,
        key: frame,
        entries: const [_profile, _search, _home, _movies, _settings],
        currentEntryId: current,
        homeEntryId: _home.id,
        content: NgHomeScreen(key: home, feed: feed, actions: actions, showClock: false),
        onChoose: (entry) => chosen.add(entry.id),
        onGoHome: () {
          goHome++;
          setState(() => current = _home.id);
        },
        onBackAtHome: () => exitBacks++,
        onContentNeedsFocus: () => home.currentState?.focusActiveTabIfReady(),
        profileMenuTitle: 'Sample',
        profileMenu: () => [
          NgMenuItem(
            id: 'switch',
            group: 'Switch to',
            label: 'Switch profile',
            onSelect: () => panelRuns.add('switch'),
          ),
          NgMenuItem(
            id: 'refresh',
            group: 'Libraries',
            label: 'Refresh libraries',
            onSelect: () => panelRuns.add('refresh'),
          ),
          NgMenuItem(
            id: 'merge',
            group: 'Libraries',
            label: 'Show copies as one title',
            checked: merge,
            onSelect: () => merge = !merge,
          ),
          for (var i = 0; i < extraMenuRows; i++)
            NgMenuItem(id: 'extra$i', label: 'Profile $i', onSelect: () => panelRuns.add('extra$i')),
        ],
      );
    },
  );

  NgShellFrameState get frameState => frame.currentState!;

  List<HomeRow> get rows => feed.model.rows;

  NgFocusKey card(int row, int item) => NgHomeKeys.item(rows[row], rows[row].items[item]);
}

/// Home at rest has the ring on the hero's Play (R9 P8); [toCards] presses Down once, onto the first Keep watching card.
Future<_Harness> _pump(WidgetTester tester, {int extraMenuRows = 0, bool toCards = true}) async {
  final h = _Harness()..extraMenuRows = extraMenuRows;
  await pumpNgTv(tester, h.build());
  h.home.currentState!.focusActiveTabIfReady();
  await tester.pumpAndSettle();
  // Home opens on the first Keep watching card (Nick 12-11); [toCards] is kept for the callers.
  return h;
}

Future<void> _back(WidgetTester tester) => pressKey(tester, LogicalKeyboardKey.escape);

void main() {
  lateFocusTests();
  testWidgets('the rail gutter is opaque page colour above the page, so nothing shows beside the rail', (tester) async {
    final h = await _pump(tester);
    final gutter = find.byKey(const ValueKey('ng-rail-gutter'));
    expect(gutter, findsOneWidget);
    final tokens = NgTokens.of(tester.element(gutter));
    final rect = tester.getRect(gutter);
    expect(rect.left, 0);
    expect(rect.width, tokens.railRestWidth);
    final box = tester.widget<ColoredBox>(find.descendant(of: gutter, matching: find.byType(ColoredBox)));
    expect(box.color.a, 1.0, reason: 'opaque');
    // Painted over the page (a later child of the same Stack) and under the rail.
    final stack = tester.widget<Stack>(find.ancestor(of: gutter, matching: find.byType(Stack)).first);
    int at(bool Function(Widget) test) => stack.children.indexWhere(test);
    final gutterAt = at((w) => w.key == const ValueKey('ng-rail-gutter'));
    expect(gutterAt, greaterThan(at((w) => w is Positioned && w.child is FocusScope)), reason: 'above the page');
    expect(h.frameState.isRailOpen, isFalse);
  });
  testWidgets('pinning reserves the expanded gutter without taking focus from Home', (tester) async {
    final h = await _pump(tester);
    final gutter = find.byKey(const ValueKey('ng-rail-gutter'));
    final tokens = NgTokens.of(tester.element(gutter));
    h.rebuild(() => h.pinned = true);
    await tester.pumpAndSettle();
    expect(tester.getSize(gutter).width, tokens.railSheetLeft + tokens.railOpenWidth);
    expect(h.frameState.isRailOpen, isFalse);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), h.card(0, 1));
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(h.frameState.isRailOpen, isTrue);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(h.frameState.isRailOpen, isFalse);
    expect(focusedNgKey(tester), h.card(0, 0));
    expect(tester.getSize(gutter).width, tokens.railSheetLeft + tokens.railOpenWidth);
    h.rebuild(() => h.pinned = false);
    await tester.pumpAndSettle();
    expect(tester.getSize(gutter).width, tokens.railRestWidth);
  });

  testWidgets('Home opens on the first Keep watching card; rows are Keep watching, Just added, the hub', (
    tester,
  ) async {
    final h = await _pump(tester, toCards: false);
    expect(h.rows.map((r) => r.kind).toList(), [
      HomeRowKind.keepWatching,
      HomeRowKind.justAddedMovies,
      HomeRowKind.serverHub,
    ]);
    expect(h.feed.model.spotlight, hasLength(6));
    expect(focusedNgKey(tester), h.card(0, 0));
    expect(find.text('Keep watching'), findsOneWidget);
  });

  testWidgets('Up and Down between rows come back to the card each row was left on', (tester) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), h.card(0, 1));

    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), h.card(1, 0));
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), h.card(1, 2));

    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedNgKey(tester), h.card(0, 1));
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), h.card(1, 2));

    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), h.card(2, 0));
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), h.card(2, 0), reason: 'Down on the last row stays put');
  });

  testWidgets('Left on a first card opens the rail on the current page; Right returns to that card', (tester) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedNgKey(tester), h.card(1, 0));
    expect(h.frameState.isRailOpen, isFalse, reason: 'Left inside a row moves along the row');

    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(h.frameState.isRailOpen, isTrue);
    expect(focusedNgKey(tester), NgRailKeys.entry(_home.id));
    expect(find.text('Search'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedNgKey(tester), NgRailKeys.entry(_search.id));
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(h.frameState.isRailOpen, isFalse);
    expect(focusedNgKey(tester), h.card(1, 0));
  });

  testWidgets('the rail at rest cannot take focus', (tester) async {
    final h = await _pump(tester);
    expect(h.frameState.isRailOpen, isFalse);
    expect(h.frameState.ladder, isNotNull);
    // Nothing in the rail is focusable while it is closed: focusing an entry is refused.
    expect(ngTvController.focus(NgRailKeys.entry(_search.id)), isFalse);
    expect(focusedNgKey(tester), h.card(0, 0));
  });

  testWidgets('the rail moves Up and Down through the top and bottom groups and chooses with Select', (tester) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    for (final id in [_movies.id, _settings.id]) {
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedNgKey(tester), NgRailKeys.entry(id));
    }
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgRailKeys.entry(_settings.id), reason: 'Down at the bottom stays');
    for (final id in [_movies.id, _home.id, _search.id, _profile.id]) {
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedNgKey(tester), NgRailKeys.entry(id));
    }
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedNgKey(tester), NgRailKeys.entry(_profile.id), reason: 'Up at the top stays');
    for (var i = 0; i < 3; i++) {
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(focusedNgKey(tester), NgRailKeys.entry(_movies.id));

    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.chosen, [_movies.id]);
    expect(h.frameState.isRailOpen, isFalse);
  });

  testWidgets('S3-SPEC rail geometry at rest holds on the 1200 x 675 canvas (within 2 dp)', (tester) async {
    await _pump(tester);
    void near(double actual, double spec, String what) =>
        expect((actual - spec).abs() <= 2, isTrue, reason: '$what: $actual, S3 says $spec');
    final mark = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == 'assets/pleazyng.webp',
      ),
    );
    near(mark.left, 52, 'mark left');
    near(mark.top, 27, 'mark top');
    near(mark.width, 24, 'mark size');
    // Icon circles x 48 to 80; the last (Settings) 59 to 27 above the bottom edge.
    final circles = find.descendant(
      of: find.byType(NgRail),
      matching: find.byWidgetPredicate(
        (w) => w is Container && w.constraints?.maxWidth == 32 && w.constraints?.maxHeight == 32,
      ),
    );
    final firstIcon = tester.getRect(circles.first);
    near(firstIcon.left, 48, 'icon left');
    near(firstIcon.right, 80, 'icon right');
    near(firstIcon.top, 61, 'first icon top');
    near(tester.getRect(circles.at(1)).top - firstIcon.top, 33, 'icon pitch');
    final settings = tester.getRect(circles.last);
    // Settings anchors to the bottom: 59 above the canvas edge.
    near(settings.top, 675 - 59, 'Settings top');
    near(settings.bottom, 675 - 27, 'Settings bottom');
  });

  testWidgets('S3-SPEC rail-open geometry holds on the 1200 x 675 canvas (within 2 dp)', (tester) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(h.frameState.isRailOpen, isTrue);
    await tester.pumpAndSettle();
    void near(double actual, double spec, String what) =>
        expect((actual - spec).abs() <= 2, isTrue, reason: '$what: $actual, S3 says $spec');

    // S3: sheet from x 36 (236 wide on the 1200 canvas), top and bottom 14; brand mark 22 at (52, 27); rows 30 tall, the owner first at y 62.
    final rail = tester.getRect(find.byType(NgRail));
    near(rail.right, 244, 'sheet right (208 wide, x 36 to 244, S2 rail-open)');
    final mark = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == 'assets/pleazyng.webp',
      ),
    );
    near(mark.left, 52, 'mark left');
    near(mark.top, 27, 'mark top');
    near(mark.width, 22, 'mark size');
    final rows = find.descendant(of: find.byType(NgRail), matching: find.byType(NgListRow));
    final owner = tester.getRect(rows.first);
    near(owner.top, 62, 'owner row top');
    near(owner.left, 44, 'row left');
    near(owner.height, 30, 'row height');
    near(tester.getRect(rows.at(1)).height, 30, 'second row height');
  });

  testWidgets('caption clicks open the named detail without activating the card', (tester) async {
    final previous = UiHooks.detailRoute;
    final requests = <DetailRouteRequest>[];
    UiHooks.detailRoute = (request) {
      requests.add(request);
      return MaterialPageRoute<bool>(builder: (_) => const Scaffold(body: Text('Opened detail')));
    };
    addTearDown(() => UiHooks.detailRoute = previous);

    final h = await _pump(tester);
    final card = find.ancestor(of: find.text('Show a'), matching: find.byType(NgHomeCard)).first;
    final labels = [
      (find.descendant(of: card, matching: find.text('Show a')), 'a', MediaKind.show, null),
      (find.descendant(of: card, matching: find.text('Season 1')), 'season-a', MediaKind.season, null),
      (find.descendant(of: card, matching: find.textContaining('E2')), 'kw1', MediaKind.episode, null),
    ];
    for (final (finder, id, kind, episodeId) in labels) {
      await tester.tap(finder);
      await tester.pumpAndSettle();
      expect(requests.last.metadata.id, id);
      expect(requests.last.metadata.kind, kind);
      expect(requests.last.initialEpisodeId, episodeId);
      expect(find.text('Opened detail'), findsOneWidget);
      Navigator.of(tester.element(find.text('Opened detail'))).pop();
      await tester.pumpAndSettle();
    }

    final spotlight = find.byType(NgSpotlight);
    final movie = h.feed.model.spotlight.first;
    await tester.tap(find.descendant(of: spotlight, matching: find.text(movie.displayTitle)));
    await tester.pumpAndSettle();
    expect(requests.last.metadata.id, movie.id);
    expect(requests.last.metadata.kind, MediaKind.movie);
    expect(h.actions.calls, isEmpty);
  });

  testWidgets('Back from the Home rail collapses it before asking to exit', (tester) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    final card = focusedNgKey(tester);
    expect(card, h.card(1, 0));
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(h.frameState.isRailOpen, isTrue);

    await _back(tester);
    expect(h.exitBacks, 0);
    expect(h.frameState.isRailOpen, isFalse);
    expect(focusedNgKey(tester), h.card(0, 0));
    await _back(tester);
    expect(h.exitBacks, 1, reason: 'Back on collapsed Home asks to exit');
    await _back(tester);
    expect(h.exitBacks, 2, reason: 'the second press confirms exit');
  });

  testWidgets('Back from Settings goes Home onto the first Keep watching card', (tester) async {
    final h = await _pump(tester);
    h.rebuild(() => h.current = _settings.id);
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), h.card(1, 0));

    await _back(tester);
    expect(h.goHome, 1);
    expect(h.exitBacks, 0);
    expect(h.frameState.isRailOpen, isFalse);
    expect(focusedNgKey(tester), h.card(0, 0));

    await _back(tester);
    expect(h.frameState.isRailOpen, isFalse);
    expect(h.exitBacks, 1);
  });

  testWidgets('Back with the rail open on another page returns to Home and collapses the rail', (tester) async {
    final h = await _pump(tester);
    h.rebuild(() => h.current = _movies.id);
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(h.frameState.isRailOpen, isTrue);
    await _back(tester);
    expect(h.frameState.isRailOpen, isFalse);
    expect(h.goHome, 1);
    expect(h.exitBacks, 0);
  });

  testWidgets('choosing Home from the rail goes back to the first Keep watching card', (tester) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    h.frameState.openRail();
    await tester.pumpAndSettle();
    expect(focusedNgKey(tester), NgRailKeys.entry(_home.id));
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.chosen, [_home.id]);
    expect(focusedNgKey(tester), h.card(0, 0));
  });

  testWidgets('the profile entry opens its panel; Back closes it onto the entry; a row runs and closes all', (
    tester,
  ) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedNgKey(tester), NgRailKeys.entry(_profile.id), reason: 'the profile is Up, Up from Home');
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.frameState.isPanelOpen, isTrue);
    expect(focusedNgKey(tester), NgMenuPanelKeys.item('switch'));

    await _back(tester);
    expect(h.frameState.isPanelOpen, isFalse);
    expect(h.frameState.isRailOpen, isTrue);
    expect(focusedNgKey(tester), NgRailKeys.entry(_profile.id));

    await pressKey(tester, LogicalKeyboardKey.select);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgMenuPanelKeys.item('refresh'));
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.panelRuns, ['refresh']);
    expect(h.frameState.isPanelOpen, isFalse);
    expect(h.frameState.isRailOpen, isFalse);
    expect(focusedNgKey(tester), h.card(0, 0));
  });

  testWidgets('S3 dlg-05: the profile menu is the side panel at the right; the rail sheet closes; checkboxes toggle', (
    tester,
  ) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.frameState.isPanelOpen, isTrue);
    expect(h.frameState.isRailOpen, isFalse, reason: 'the rail sheet closes while the side panel is open');

    final panel = tester.getRect(
      find.descendant(of: find.byType(NgMenuPanel), matching: find.byKey(const ValueKey('ng-sheet-surface'))).first,
    );
    void near(double actual, double expected, String what) =>
        expect((actual - expected).abs(), lessThanOrEqualTo(2), reason: '$what: $actual vs $expected');
    // S5: flush with the right edge and full height on the 1200 x 675 canvas, 350 wide (H6: 560 px).
    const w = 1200.0, hgt = 675.0;
    near(panel.left, w - 350, 'panel left');
    near(panel.right, w, 'panel right');
    near(panel.top, 0, 'panel top');
    near(panel.bottom, hgt, 'panel bottom');
    final title = tester.getTopLeft(find.text('Sample'));
    near(title.dx, w - 328, 'title x');
    near(title.dy, 24, 'title y');
    final first = tester.getRect(
      find.byWidgetPredicate((w) => w is NgFocusTarget && w.focusKey == NgMenuPanelKeys.item('switch')),
    );
    near(first.left, w - 336, 'row left');
    near(first.right, w - 14, 'row right');
    expect(find.text('Switch to'), findsOneWidget);
    expect(find.text('Libraries'), findsOneWidget, reason: 'one caption per group');
    expect(find.byType(NgSwitchView), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgMenuPanelKeys.item('merge'));
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.merge, isFalse);
    expect(h.frameState.isPanelOpen, isTrue, reason: 'a checkbox row toggles in place');
    expect(tester.widget<NgSwitchView>(find.byType(NgSwitchView)).on, isFalse);
    expect(focusedNgKey(tester), NgMenuPanelKeys.item('merge'));

    await _back(tester);
    expect(h.frameState.isPanelOpen, isFalse);
    expect(h.frameState.isRailOpen, isTrue, reason: 'Back reopens the rail it came from');
    expect(focusedNgKey(tester), NgRailKeys.entry(_profile.id));
  });

  testWidgets('a menu taller than the screen scrolls and keeps the focused row on screen', (tester) async {
    final h = await _pump(tester, extraMenuRows: 30);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    bool onScreen(NgFocusKey key) {
      final rect = tester.getRect(find.byWidgetPredicate((w) => w is NgFocusTarget && w.focusKey == key));
      return rect.top >= 0 && rect.bottom <= screen.height;
    }

    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.frameState.isPanelOpen, isTrue);
    expect(focusedNgKey(tester), NgMenuPanelKeys.item('switch'));
    expect(onScreen(NgMenuPanelKeys.item('switch')), isTrue, reason: 'the first row is not pushed off the top');

    for (var i = 0; i < 32; i++) {
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
    }
    await tester.pumpAndSettle();
    expect(focusedNgKey(tester), NgMenuPanelKeys.item('extra29'));
    expect(onScreen(NgMenuPanelKeys.item('extra29')), isTrue, reason: 'the list scrolled to the focused row');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Up from the first row reaches Play also after the hero has followed a card (12-17)', (tester) async {
    await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(seconds: 2));
    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    await tester.pump(const Duration(milliseconds: 500));
    expect(focusedNgKey(tester), NgSpotlightKeys.play);
    await tester.pump(const Duration(seconds: 3));
    expect(focusedNgKey(tester), NgSpotlightKeys.play, reason: 'nothing pulls focus back to the row');
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgSpotlightKeys.details);
  });

  testWidgets(
    'Up from the first row reaches the spotlight; Right past Details changes the pick, Left from Play opens the rail',
    (tester) async {
      final h = await _pump(tester);
      final picks = h.feed.model.spotlight;
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedNgKey(tester), NgSpotlightKeys.play);
      expect(find.text(picks[0].displayTitle), findsOneWidget);

      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedNgKey(tester), NgSpotlightKeys.details);
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedNgKey(tester), NgSpotlightKeys.details);
      expect(find.text(picks[1].displayTitle), findsOneWidget);

      await pressKey(tester, LogicalKeyboardKey.select);
      expect(h.actions.calls.last, 'details:${picks[1].id}');

      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(focusedNgKey(tester), NgSpotlightKeys.play);
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(
        h.frameState.isRailOpen,
        isTrue,
        reason: 'S2: Left from hero Play opens the rail, like every first column',
      );
      expect(find.text(picks[1].displayTitle), findsOneWidget, reason: 'the pick did not change');
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(h.frameState.isRailOpen, isFalse);
      expect(focusedNgKey(tester), NgSpotlightKeys.play);
      await pressKey(tester, LogicalKeyboardKey.select);
      expect(h.actions.calls.last, 'play:${picks[1].id}');

      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedNgKey(tester), h.card(0, 0));
    },
  );

  testWidgets('cards: Select opens (Keep watching as Continue Watching), Play plays, X opens the menu', (tester) async {
    final h = await _pump(tester);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.actions.calls.last, 'open:${h.rows[0].items[0].id}:true');
    await pressKey(tester, LogicalKeyboardKey.mediaPlay);
    expect(h.actions.calls.last, 'play:${h.rows[0].items[0].id}');
    await pressKey(tester, LogicalKeyboardKey.gameButtonX);
    expect(h.actions.calls.last, 'menu');

    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(h.actions.calls.last, 'open:${h.rows[1].items[0].id}:false');
  });

  testWidgets('a title shows at most once outside Keep watching, and spotlight picks are not repeated in rows', (
    tester,
  ) async {
    final h = await _pump(tester);
    final heroIds = {for (final p in h.feed.model.spotlight) p.id};
    final seen = <String>{};
    for (final row in h.rows.where((r) => r.kind != HomeRowKind.keepWatching)) {
      for (final item in row.items) {
        expect(heroIds.contains(item.id), isFalse);
        expect(seen.add(item.id), isTrue);
      }
      expect(row.items.length, greaterThanOrEqualTo(6));
    }
  });
}

class _LateSource extends ChangeNotifier implements HomeShelfSource {
  @override
  List<MediaItem> onDeck = const [];

  @override
  List<MediaHub> hubs = const [];

  bool loading = true;

  @override
  bool get isOnDeckLoading => loading;

  @override
  bool get areHubsLoading => loading;

  @override
  Future<void> load() async {}

  void land(List<MediaItem> deck) {
    onDeck = deck;
    loading = false;
    notifyListeners();
  }
}

void lateFocusTests() {
  testWidgets('Home asked for focus before anything loaded takes the first Keep watching card when it lands', (
    tester,
  ) async {
    final source = _LateSource();
    final feed = HomeFeed(
      source: source,
      cache: MemoryHomeCacheStore(),
      profileKey: 'late',
      titles: _titles,
      clock: () => DateTime(2026, 12, 10, 20),
    );
    final home = GlobalKey<NgHomeScreenState>();
    await pumpNgTv(tester, NgHomeScreen(key: home, feed: feed, actions: _Actions(), showClock: false));
    home.currentState!.focusActiveTabIfReady();
    await tester.pumpAndSettle();
    expect(focusedNgKey(tester), isNull);

    source.land([_episode('kw1', 'a', offset: 300), _episode('kw2', 'b', offset: 200)]);
    await tester.pumpAndSettle();
    final row = feed.model.rows.first;
    expect(focusedNgKey(tester), NgHomeKeys.item(row, row.items.first));
  });

  for (final dropped in ['before', 'after', 'during']) {
    testWidgets('a row that drops out ($dropped the player closing) never leaves the ring off the screen', (
      tester,
    ) async {
      MediaHub hub(String id) => MediaHub(
        id: id,
        identifier: 'movie.$id',
        title: 'Row $id',
        type: 'movie',
        serverId: 's1',
        items: [for (var i = 1; i <= 8; i++) _movie('$id$i')],
      );
      final next = hub('next');
      final others = [hub('top'), hub('more')];
      final source = _LateSource()..hubs = [next, ...others];
      final feed = HomeFeed(
        source: source,
        cache: MemoryHomeCacheStore(),
        profileKey: 'return-$dropped',
        titles: _titles,
        clock: () => DateTime(2026, 12, 10, 20),
      );
      final home = GlobalKey<NgHomeScreenState>();
      await pumpNgTv(tester, NgHomeScreen(key: home, feed: feed, actions: _Actions(), showClock: false));
      source.land([_episode('kw1', 'a', offset: 300), _episode('kw2', 'b', offset: 200)]);
      await tester.pumpAndSettle();
      home.currentState!.focusActiveTabIfReady();
      await tester.pumpAndSettle();
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      final row = feed.model.rows[1];
      final card = NgHomeKeys.item(row, row.items.first);
      expect(row.title, 'Row next');
      expect(focusedNgKey(tester), card);

      void drop() {
        source.hubs = others;
        source.land(source.onDeck);
      }

      home.currentState!.onTabHidden();
      final navigator = Navigator.of(home.currentContext!);
      unawaited(
        navigator.push<void>(
          PageRouteBuilder(pageBuilder: (_, _, _) => const Focus(autofocus: true, child: SizedBox.expand())),
        ),
      );
      await tester.pumpAndSettle();
      if (dropped != 'after') drop();
      if (dropped == 'during') {
        await tester.pumpAndSettle();
        source.hubs = [next, ...others];
        source.land(source.onDeck);
        await tester.pumpAndSettle();
      }
      navigator.pop();
      home.currentState!.onTabShown();
      await tester.pumpAndSettle();
      if (dropped == 'during') {
        expect(focusedNgKey(tester), card, reason: 'dropped out and came back behind the player');
        return;
      }
      if (dropped == 'after') drop();
      await tester.pumpAndSettle();

      final ring = tester.getRect(find.byWidget(FocusManager.instance.primaryFocus!.context!.widget));
      expect(focusedNgKey(tester), isNot(card));
      expect(ring.top, greaterThan(0), reason: 'on the screen');
      expect(
        focusedNgKey(tester)!.isWithin(NgHomeKeys.row(feed.model.rows[1])),
        isTrue,
        reason: 'the row in its place',
      );

      source.hubs = [next, ...others];
      source.land(source.onDeck);
      await tester.pumpAndSettle();
      expect(focusedNgKey(tester), card, reason: 'back with its row');
    });
  }

  Widget frame(GlobalKey<NgShellFrameState> key, List<NgRailEntry> entries, String current, Widget content) =>
      NgShellFrame(
        key: key,
        entries: entries,
        currentEntryId: current,
        homeEntryId: _home.id,
        content: content,
        onChoose: (_) {},
        onGoHome: () {},
        onBackAtHome: () {},
        onContentNeedsFocus: () {},
        profileMenuTitle: 'Profile',
        profileMenu: () => const [],
      );

  testWidgets('Left at the edge of a page that does not handle it opens the rail', (tester) async {
    final key = GlobalKey<NgShellFrameState>();
    final first = FocusNode();
    final second = FocusNode();
    final field = FocusNode();
    final text = TextEditingController(text: 'ab');
    addTearDown(() {
      first.dispose();
      second.dispose();
      field.dispose();
      text.dispose();
    });
    await pumpNgTv(
      tester,
      frame(
        key,
        const [_search, _home, _settings],
        _home.id,
        Material(
          child: Column(
            children: [
              Row(
                children: [
                  TextButton(focusNode: first, onPressed: () {}, child: const Text('One')),
                  TextButton(focusNode: second, onPressed: () {}, child: const Text('Two')),
                ],
              ),
              TextField(focusNode: field, controller: text),
            ],
          ),
        ),
      ),
    );
    second.requestFocus();
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(first.hasPrimaryFocus, isTrue);
    expect(key.currentState!.isRailOpen, isFalse);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(key.currentState!.isRailOpen, isTrue);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(key.currentState!.isRailOpen, isFalse);
    expect(first.hasPrimaryFocus, isTrue, reason: 'back where it was');

    field.requestFocus();
    await tester.pumpAndSettle();
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(key.currentState!.isRailOpen, isFalse, reason: 'Left moves the caret in a text field');
  });

  testWidgets('a page behind More: the strip at rest stays short, the open list lands on the page itself', (
    tester,
  ) async {
    final key = GlobalKey<NgShellFrameState>();
    const more = NgRailEntry(id: 'more', action: NgRailAction.more, label: 'More');
    const games = NgRailEntry(id: 'tab:games', action: NgRailAction.tab, label: 'Games', tab: NavigationTabId.games);
    // As the shell does it: what More holds is listed only while the rail is open.
    var open = false;
    late StateSetter rebuild;
    await pumpNgTv(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          rebuild = setState;
          final entries = [_search, _home, more, if (open) games, _settings];
          return NgShellFrame(
            key: key,
            entries: entries,
            currentEntryId: currentNgRailEntryId(entries, tab: NavigationTabId.games),
            homeEntryId: _home.id,
            content: const SizedBox.expand(),
            onChoose: (_) {},
            onGoHome: () {},
            onBackAtHome: () {},
            onContentNeedsFocus: () {},
            onRailOpenChanged: (value) => rebuild(() => open = value),
            profileMenuTitle: 'Profile',
            profileMenu: () => const [],
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(ngTvController.nodeFor(NgRailKeys.entry('tab:games')), isNull, reason: 'not in the strip at rest');
    expect(ngTvController.nodeFor(NgRailKeys.entry('more')), isNotNull);

    key.currentState!.openRail();
    await tester.pumpAndSettle();
    expect(focusedNgKey(tester), NgRailKeys.entry('tab:games'), reason: 'the page in front, not the More row');

    key.currentState!.closeRail();
    await tester.pumpAndSettle();
    expect(ngTvController.nodeFor(NgRailKeys.entry('tab:games')), isNull);
  });

  testWidgets('the last entry of a long rail is whole, at rest and in the open sheet', (tester) async {
    final key = GlobalKey<NgShellFrameState>();
    final entries = [
      _profile,
      _home,
      for (var i = 1; i <= 17; i++) NgRailEntry(id: 'lib$i', action: NgRailAction.library, label: 'Library $i'),
      _settings,
    ];
    await pumpNgTv(tester, frame(key, entries, 'lib17', const SizedBox.expand()));
    await tester.pumpAndSettle();
    Rect entry() =>
        tester.getRect(find.byWidgetPredicate((w) => w is NgFocusTarget && w.focusKey == NgRailKeys.entry('lib17')));
    Rect room() =>
        tester.getRect(find.descendant(of: find.byType(NgRail), matching: find.byType(SingleChildScrollView)));
    expect(entry().bottom, lessThanOrEqualTo(room().bottom + .5), reason: 'at rest');
    key.currentState!.openRail();
    await tester.pumpAndSettle();
    expect(focusedNgKey(tester), NgRailKeys.entry('lib17'));
    expect(entry().bottom, lessThanOrEqualTo(room().bottom + .5), reason: 'open');
  });
}
