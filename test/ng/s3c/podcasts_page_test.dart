import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/navigation/main_screen_scope.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/library/ng_podcasts_page.dart';

import '../../test_helpers/theme.dart';
import '../kit/kit_board.dart' show loadNgFonts;
import 's3c_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadNgFonts);
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  final log = <String>[];
  setUp(log.clear);

  const names = ['Example Radio', 'Money Matters', 'Old History', 'Science Questions', 'City Stories'];
  const titles = [
    'The box nobody opened',
    'Beware: the skincare sales trap, and how to spot the next one early',
    'Strength training: should everyone lift heavy?',
    'How fireplaces work',
    'One hundred objects, part twenty-nine',
  ];
  Widget cover(int i) => ColoredBox(
    color: const [Color(0xFFB3402A), Color(0xFF1F5C3A), Color(0xFF3B3F8F), Color(0xFF8A2F5B), Color(0xFF7A6A1F)][i % 5],
    child: Center(
      child: Text(
        '${i % 5 + 1}',
        style: const TextStyle(fontFamily: 'Inter', fontSize: 28, color: Colors.white),
      ),
    ),
  );
  TvPodcastCard episode(int i, {String shelf = 'new', bool started = false}) => TvPodcastCard(
    id: '$shelf:$i',
    title: titles[i % 5],
    subtitle: '${names[i % 5]} · Dec ${19 - i}',
    cover: cover(i),
    durationMs: (35 + i * 7) * 60000,
    leftMs: started ? 41 * 60000 : null,
    progress: started ? .4 : null,
    onTap: () => log.add('play $shelf:$i'),
    menu: [TvSourcesMenuItem(label: 'Mark finished', onTap: () => log.add('finished $shelf:$i'))],
  );
  TvPodcastCard show(int i) => TvPodcastCard(
    id: 'show:$i',
    title: names[i % 5],
    cover: i == 4 ? null : cover(i),
    onTap: () => log.add('show $i'),
  );

  TvPodcasts data({
    List<int> continuing = const [0, 1, 2],
    bool loaded = true,
    bool empty = false,
    bool subscriptions = false,
    bool rows = false,
    bool starting = false,
    String query = '',
  }) => TvPodcasts(
    setupHint: starting ? 'Add a podcast by its feed address, or connect a server.' : null,
    setup: [
      if (starting)
        for (final name in ['Add feed', 'Audiobookshelf', 'Import OPML'])
          TvSourcesAction(label: name, glyph: 'plus', onTap: () => log.add(name)),
    ],
    title: 'Podcasts',
    loading: !loaded,
    tabs: [
      TvSourcesKind(label: 'Latest episodes', selected: !subscriptions, onTap: () => log.add('latest')),
      TvSourcesKind(label: 'Subscriptions', selected: subscriptions, onTap: () => log.add('subscriptions')),
    ],
    actions: [TvSourcesAction(label: 'Discover podcasts', glyph: 'compass', onTap: () => log.add('discover'))],
    filters: [
      if (rows)
        for (final (i, f) in [
          'All',
          'Not started',
          'In progress',
          'Finished',
          'Available offline',
          'Newest first',
        ].indexed)
          TvSourcesKind(label: f, selected: i == 0, onTap: () => log.add(f)),
    ],
    menu: [
      TvSourcesMenuGroup(
        items: [TvSourcesMenuItem(label: 'Refresh', onTap: () => log.add('refresh'))],
      ),
    ],
    optionsLabel: 'Options',
    query: query,
    searchLabel: 'Search',
    onSearch: (_) {},
    shelves: [
      if (loaded && !empty && !subscriptions && !rows) ...[
        if (continuing.isNotEmpty)
          TvPodcastShelf(
            id: 'continue',
            title: 'Continue listening',
            cards: [for (final i in continuing) episode(i, shelf: 'continue', started: true)],
          ),
        TvPodcastShelf(
          id: 'new',
          title: 'New episodes',
          cards: [for (var i = 0; i < 12; i++) episode(i)],
          moreLabel: 'Show more episodes',
          onMore: () => log.add('more'),
        ),
        TvPodcastShelf(id: 'shows', title: 'Subscriptions', cards: [for (var i = 0; i < 5; i++) show(i)]),
      ],
    ],
    shows: [
      if (subscriptions)
        for (var i = 0; i < 12; i++) show(i),
    ],
    episodes: [
      if (rows)
        for (var i = 0; i < 40; i++) episode(i, shelf: 'row', started: i == 0),
    ],
    emptyText: 'Nothing here',
    showEmpty: false,
    loadMoreLabel: 'Show more episodes',
    onLoadMore: rows ? () => log.add('load') : null,
  );

  final page = ValueNotifier<TvPodcasts>(data());
  Widget host() => Theme(
    data: ThemeData(brightness: Brightness.dark, extensions: const [testMonoTokens]),
    child: Material(
      type: MaterialType.transparency,
      child: ValueListenableBuilder(
        valueListenable: page,
        builder: (context, value, _) => ngPodcastsPage(context, value)!,
      ),
    ),
  );

  String? focused() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return null;
    final texts = find.descendant(of: find.byWidget(context.widget), matching: find.byType(Text)).evaluate();
    return texts.map((e) => (e.widget as Text).data).firstWhere((s) => (s?.length ?? 0) > 1, orElse: () => null);
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  testWidgets('shelves of covers; golden', (tester) async {
    page.value = data();
    await pumpCanvas(tester, host(), canvas: tvCanvas, golden: true);
    await tester.pumpAndSettle();
    await expectCanvas('podcasts-shelves-1200');
  });

  testWidgets('the subscriptions grid; golden', (tester) async {
    page.value = data(subscriptions: true);
    await pumpCanvas(tester, host(), canvas: tvCanvas, golden: true);
    await tester.pumpAndSettle();
    await expectCanvas('podcasts-subscriptions-1200');
  });

  testWidgets('a list of episodes; golden', (tester) async {
    page.value = data(rows: true);
    await pumpCanvas(tester, host(), canvas: tvCanvas, golden: true);
    await tester.pumpAndSettle();
    await expectCanvas('podcasts-episodes-1200');
  });

  testWidgets('focus goes to the first episode when the list arrives, and the remote reaches everything', (
    tester,
  ) async {
    page.value = data(loaded: false);
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    expect(focused(), 'Search');
    page.value = data();
    await tester.pumpAndSettle();
    expect(focused(), titles[0]);
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['play continue:0']);

    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), titles[0]);
    await press(tester, LogicalKeyboardKey.select);
    expect(log.last, 'play new:0');
    for (var i = 0; i < 12; i++) {
      await press(tester, LogicalKeyboardKey.arrowRight);
    }
    await press(tester, LogicalKeyboardKey.select);
    expect(log.last, 'more');

    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(log.last, startsWith('show '));
    // Back up: the title of the page and of each shelf comes into view with its cards.
    for (var i = 0; i < 4; i++) {
      await press(tester, LogicalKeyboardKey.arrowUp);
    }
    expect(tester.getTopLeft(find.text('Podcasts')).dy, greaterThanOrEqualTo(0));
  });

  testWidgets('focus stays where the viewer put it when the list arrives later', (tester) async {
    page.value = data(loaded: false);
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'Discover podcasts');
    page.value = data();
    await tester.pumpAndSettle();
    expect(focused(), 'Discover podcasts');
  });

  testWidgets('focus follows an episode that moves, and stays on the page when one leaves', (tester) async {
    page.value = data();
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), titles[1]);
    // It was played, so it comes first now.
    page.value = data(continuing: [1, 0, 2]);
    await tester.pumpAndSettle();
    expect(focused(), titles[1]);
    // It was finished.
    page.value = data(continuing: [0, 2]);
    await tester.pumpAndSettle();
    expect(focused(), titles[0]);
    page.value = data(continuing: []);
    await tester.pumpAndSettle();
    expect(focused(), titles[0]);
    page.value = data(empty: true);
    await tester.pumpAndSettle();
    expect(focused(), 'Search');
  });

  testWidgets('Up and Down go to the next shelf, also when it is short', (tester) async {
    page.value = data();
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowDown);
    for (var i = 0; i < 5; i++) {
      await press(tester, LogicalKeyboardKey.arrowRight);
    }
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.select);
    expect(log.last, 'play continue:2', reason: 'the last card of the short shelf');
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'Options');
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(log.last, 'play continue:2');
  });

  testWidgets('a new shelf above does not take the highlight', (tester) async {
    page.value = data(continuing: []);
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.select);
    page.value = data();
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['play new:0', 'play new:0']);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.select);
    expect(log.last, 'play continue:0');
  });

  testWidgets('Left from the first card of a row opens the sidebar instead of stopping', (tester) async {
    page.value = data();
    await pumpCanvas(
      tester,
      MainScreenFocusScope(focusSidebar: () => log.add('sidebar'), sideNavigationWidth: 0, child: host()),
      canvas: tvCanvas,
    );
    await tester.pumpAndSettle();
    expect(focused(), titles[0]);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focused(), titles[0]);
    expect(log, isEmpty, reason: 'inside a row Left only moves along it');
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(log, ['sidebar']);
  });

  testWidgets('an empty search never displays first-visit setup tiles', (tester) async {
    page.value = data(empty: true, starting: true, query: 'missing');
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    expect(find.text('Add a podcast by its feed address, or connect a server.'), findsNothing);
    expect(find.text('Import OPML'), findsNothing);
  });

  testWidgets('with nothing set up the page offers the ways to start as named tiles', (tester) async {
    page.value = data(empty: true, starting: true);
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    expect(find.text('Add a podcast by its feed address, or connect a server.'), findsOneWidget);
    for (final name in ['Discover podcasts', 'Add feed', 'Audiobookshelf', 'Import OPML']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(focused(), 'Discover podcasts');
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'Add feed');
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['Add feed']);
  });

  testWidgets('removing a first-visit action restores focus to Search', (tester) async {
    page.value = data(empty: true, starting: true);
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'Add feed');
    page.value = data(empty: true);
    await tester.pumpAndSettle();
    expect(focused(), 'Search');
  });

  testWidgets('the menu key opens what can be done with an episode', (tester) async {
    page.value = data(rows: true);
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.contextMenu);
    expect(find.text('Mark finished'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['finished row:0']);
  });

  testWidgets('holding Down walks a long list to its last row', (tester) async {
    page.value = data(rows: true);
    await pumpCanvas(tester, host(), canvas: tvCanvas);
    await tester.pumpAndSettle();
    for (var i = 0; i < 40; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['load']);
  });
}
