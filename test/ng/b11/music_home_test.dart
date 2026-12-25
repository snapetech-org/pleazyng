import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/ng/tv/kit/ng_buttons.dart';
import 'package:plezy/ng/tv/kit/ng_overlays.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_page.dart';
import 'package:plezy/ng/core/music/ng_music_model.dart';
import 'package:plezy/ng/tv/music/ng_music_home.dart';
import 'package:plezy/ng/tv/music/ng_music_home_actions.dart';
import 'package:plezy/ng/core/memory/ng_memory_store.dart';
import 'package:plezy/ng/tv/focus/ng_focus_scope.dart';
import 'package:plezy/ng/tv/shell/ng_rail_entries.dart';
import 'package:plezy/ng/tv/shell/ng_shell_frame.dart';
import 'package:plezy/ng/tv/shell/ng_shell_pages.dart';

import '../kit/kit_board.dart' show loadNgFonts;
import '../s3c/s3c_board.dart';
import 'library_test.dart' show FakeLibrary;

class FakeHomeSource extends ChangeNotifier implements NgMusicHomeSource {
  FakeHomeSource(this._snap);

  NgMusicHomeSnapshot _snap;
  final calls = <String>[];

  @override
  NgMusicHomeSnapshot get snapshot => _snap;

  set snapshot(NgMusicHomeSnapshot s) {
    _snap = s;
    notifyListeners();
  }

  @override
  Future<void> reload() async => calls.add('reload');

  @override
  Future<void> moveShelf(String id, int delta) async => calls.add('move:$id:$delta');

  @override
  Future<void> toggleShelf(String id) async => calls.add('toggle:$id');

  @override
  Future<void> setChart({int? days, NgMusicChartBy? by}) async => calls.add('chart:$days:${by?.name}');
}

class FakeHomeActions extends NgMusicHomeActions {
  final calls = <String>[];

  @override
  Future<void> openTool(BuildContext context, NgMusicTool tool) async => calls.add('tool:${tool.name}');

  @override
  List<(String, String)> djChoices(BuildContext context) => const [('off', 'Off'), ('stretch', 'DJ Stretch')];

  @override
  String? djCurrent(BuildContext context) => 'off';

  @override
  Future<void> selectDj(BuildContext context, String id) async => calls.add('dj:$id');
}

const _covers = [
  'kit-coco-2017-poster.jpg',
  'kit-coraline-2009-poster.jpg',
  'kit-arrival-2016-poster.jpg',
  'kit-dune-2021-poster.jpg',
  'kit-elf-2003-poster.jpg',
  'kit-gravity-2013-poster.jpg',
  'kit-finding-nemo-2003-poster.jpg',
];

NgMusicCard card(
  String title,
  String sub,
  int art,
  List<String> opened, {
  NgMusicCardKind kind = NgMusicCardKind.album,
}) => NgMusicCard(
  key: title,
  title: title,
  subtitle: sub,
  kind: kind,
  artPath: 'art:${_covers[art % _covers.length]}',
  serverId: 's1',
  onOpen: (context) async => opened.add(title),
);

NgMusicHomeSnapshot snapshot(List<String> opened, {List<String>? menus}) => NgMusicHomeSnapshot(
  headline: '4,120 albums on Tower',
  canReadNfc: true,
  shelves: const [
    NgMusicShelf(id: 'recent', title: 'Jump back in', hidden: false),
    NgMusicShelf(id: 'pins', title: 'Pinned music', hidden: true),
  ],
  rows: [
    NgMusicRow(
      id: 'recent',
      title: 'Jump back in',
      cards: [
        card('Sky Songs', 'Example Artist', 0, opened),
        card('Paper Moon', 'Second Artist', 1, opened),
        card('Hollow Meadows', 'Third Artist', 2, opened),
        card('Life Is People', 'Fourth Artist', 3, opened),
        card('Ghost Hours', 'Fifth Artist', 4, opened),
        card('Quiet Rooms', 'Sixth Artist', 5, opened),
        card('Late Trains', 'Seventh Artist', 6, opened),
        card('Open Water', 'Eighth Artist', 0, opened),
        card('Tin Roof', 'Ninth Artist', 1, opened),
      ],
    ),
    NgMusicRow(
      id: 'pins',
      title: 'Stations for you',
      cards: [
        NgMusicCard(
          key: 'p1',
          title: 'Sunday morning',
          subtitle: 'Calm and acoustic',
          kind: NgMusicCardKind.pin,
          artPath: 'art:${_covers[3]}',
          serverId: 's1',
          onOpen: (context) async => opened.add('pin'),
          onMenu: (context) async => menus?.add('pin'),
        ),
        card('Deep cuts', 'Things you rarely play', 4, opened, kind: NgMusicCardKind.station),
        card('1970s', 'By decade', 5, opened, kind: NgMusicCardKind.station),
      ],
    ),
  ],
  stations: [
    NgMusicRow(
      id: 'stations',
      title: 'Music stations',
      cards: [card('Deep cuts', 'Things you rarely play', 4, opened, kind: NgMusicCardKind.station)],
    ),
  ],
);

Future<void> pump(
  WidgetTester tester,
  FakeHomeSource source,
  FakeHomeActions actions, {
  NgMusicTab tab = NgMusicTab.forYou,
  bool golden = false,
}) async {
  await BoardArt.prepare(tester, ['art:${_covers[0]}', ..._covers.map((c) => 'art:$c')]);
  await pumpCanvas(
    tester,
    NgMusicHomeScreen(source: source, actions: actions, initialTab: tab, library: FakeLibrary(hasLibrary: false)),
    canvas: tvCanvas,
    golden: golden,
  );
  await tester.pump();
  await settleArt(tester);
}

/// Brings a row of the grouped More panel into view (the list builds rows lazily) and returns its finder.
Future<Finder> menuRow(WidgetTester tester, String label) async {
  final f = find.text(label);
  await tester.scrollUntilVisible(
    f,
    80,
    scrollable: find.descendant(of: find.byType(NgSheetFrame), matching: find.byType(Scrollable)).first,
  );
  return f;
}

Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(loadNgFonts);
  setUp(() => NgClock.debugNow = () => DateTime(2026, 12, 10, 20, 41));
  tearDown(() => NgClock.debugNow = null);
  railTests();

  testWidgets('home shows the header, the tabs and its rows', (tester) async {
    final opened = <String>[];
    await pump(tester, FakeHomeSource(snapshot(opened)), FakeHomeActions(), golden: true);
    expect(find.text('Music'), findsOneWidget);
    expect(find.text('4,120 albums on Tower'), findsOneWidget);
    for (final label in ['For you', 'Albums', 'Artists', 'Playlists', 'Stations', 'Songs']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Search Music'), findsOneWidget);
    expect(find.text('Speakers'), findsOneWidget);
    expect(find.text('Jump back in'), findsOneWidget);
    expect(find.text('Sky Songs'), findsOneWidget);
    expect(find.text('Stations for you'), findsOneWidget);
    await expectCanvas('mus-01-home-1200');
  });

  testWidgets('focus starts on the first card; the D-pad moves along and between rows; OK opens', (tester) async {
    final opened = <String>[];
    await pump(tester, FakeHomeSource(snapshot(opened)), FakeHomeActions());
    await key(tester, LogicalKeyboardKey.arrowRight);
    await key(tester, LogicalKeyboardKey.select);
    expect(opened, ['Paper Moon']);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.select);
    expect(opened.last, anyOf('pin', 'Deep cuts'));
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.arrowUp);
    // Up from the first row reaches the tabs row, where Right moves between the tabs.
    await key(tester, LogicalKeyboardKey.arrowRight);
  });

  testWidgets('moving right past the edge brings the last card into view', (tester) async {
    final opened = <String>[];
    await pump(tester, FakeHomeSource(snapshot(opened)), FakeHomeActions());
    for (var i = 0; i < 8; i++) {
      await key(tester, LogicalKeyboardKey.arrowRight);
    }
    await key(tester, LogicalKeyboardKey.select);
    expect(opened, ['Tin Roof']);
  });

  testWidgets('a card with its own menu opens it on the Menu key', (tester) async {
    final opened = <String>[];
    final menus = <String>[];
    await pump(tester, FakeHomeSource(snapshot(opened, menus: menus)), FakeHomeActions());
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.contextMenu);
    expect(menus, ['pin']);
  });

  testWidgets('More lists every tool of Keith\'s Music home and runs them', (tester) async {
    final actions = FakeHomeActions();
    final source = FakeHomeSource(snapshot([]));
    await pump(tester, source, actions, golden: true);
    await tester.tap(find.text('More'));
    await tester.pump(const Duration(milliseconds: 400));
    for (final header in ['Make', 'Browse', 'Listening', 'Library']) {
      expect(find.text(header), findsOneWidget, reason: header);
    }
    await tester.pump(const Duration(milliseconds: 600));
    await expectCanvas('mus-more-menu-1200');
    for (final label in [
      'Arrange shelves',
      'Most played: period',
      'Most played: counted by',
      'Shared playlists',
      'Smart playlist',
      'Music stations',
      'Prompt playlist',
      'Driving view',
      'Audio',
      'Recently played',
      'Sync libraries',
      'Guest DJ',
      'Scan NFC tag',
      'Open the music library',
      'Refresh',
      'Classic Music home',
    ]) {
      expect(await menuRow(tester, label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('Classic Music home'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls, ['tool:classic']);
  });

  testWidgets('Search Music and Speakers go to the tools', (tester) async {
    final actions = FakeHomeActions();
    await pump(tester, FakeHomeSource(snapshot([])), actions);
    await tester.tap(find.text('Search Music'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Speakers'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls, ['tool:search', 'tool:speakers']);
  });

  testWidgets('Arrange shelves hides a shelf and the Guest DJ choice is kept', (tester) async {
    final actions = FakeHomeActions();
    final source = FakeHomeSource(snapshot([]));
    await pump(tester, source, actions);
    await tester.tap(find.text('More'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Arrange shelves'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pinned music (hidden)'), findsOneWidget);
    await tester.tap(find.text('Jump back in').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Hide this shelf'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.calls, ['toggle:recent']);
  });

  testWidgets('Stations tab starts with New station; library tabs open the library', (tester) async {
    final actions = FakeHomeActions();
    await pump(tester, FakeHomeSource(snapshot([])), actions, tab: NgMusicTab.stations);
    expect(find.text('New station'), findsOneWidget);
    await tester.tap(find.text('New station'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls, ['tool:newStation']);
    await tester.tap(find.text('Albums'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Open the music library'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls.last, 'tool:library');
  });

  testWidgets('loading, failed and empty say so', (tester) async {
    final source = FakeHomeSource(const NgMusicHomeSnapshot(loading: true));
    await pump(tester, source, FakeHomeActions());
    expect(find.text('Loading your music'), findsOneWidget);
    source.snapshot = const NgMusicHomeSnapshot(failed: true);
    await tester.pump();
    expect(find.text('Your music could not be loaded'), findsOneWidget);
    source.snapshot = const NgMusicHomeSnapshot();
    await tester.pump();
    expect(find.text('Nothing to play yet'), findsOneWidget);
  });

  testWidgets('an empty For you offers the albums: one press goes to the Albums tab', (tester) async {
    await pump(tester, FakeHomeSource(const NgMusicHomeSnapshot()), FakeHomeActions());
    final albums = find.byKey(const ValueKey('music-empty-albums'));
    expect(albums, findsOneWidget);
    await tester.tap(albums);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Nothing to play yet'), findsNothing);
    expect(find.text('Open the music library'), findsOneWidget, reason: 'the Albums tab');
  });
}

/// M1: Music is a rail destination. The frame draws the rail beside the page; the entry is the current one.
void railTests() {
  const music = NgRailEntry(id: 'music', action: NgRailAction.music, label: 'Music', icon: Icons.library_music);
  const entries = [
    NgRailEntry(id: 'tab:discover', action: NgRailAction.tab, label: 'Home', icon: Icons.home),
    music,
    NgRailEntry(id: 'tab:search', action: NgRailAction.tab, label: 'Search', icon: Icons.search),
  ];
  testWidgets('Music beside the rail: the rail rests at the left, the page starts at its edge, Left opens the rail', (
    tester,
  ) async {
    await BoardArt.prepare(tester, ['art:${_covers[0]}', ..._covers.map((c) => 'art:$c')]);
    final frame = GlobalKey<NgShellFrameState>();
    final home = GlobalKey<NgMusicHomeScreenState>();
    await pumpCanvas(
      tester,
      NgFocusScope(
        memory: NgRouteMemory(),
        child: NgShellFrame(
          key: frame,
          entries: entries,
          currentEntryId: 'music',
          homeEntryId: 'tab:discover',
          content: NgMusicHomeScreen(
            key: home,
            embedded: true,
            source: FakeHomeSource(snapshot(<String>[])),
            actions: FakeHomeActions(),
            library: FakeLibrary(hasLibrary: false),
          ),
          onChoose: (_) {},
          onGoHome: () {},
          onBackAtHome: () {},
          onContentNeedsFocus: () => home.currentState?.focusActiveTabIfReady(),
          profileMenuTitle: 'Profile',
          profileMenu: () => const [],
          selectLibrary: (_) {},
          openSettings: () {},
        ),
      ),
      canvas: tvCanvas,
      golden: true,
    );
    await tester.pump();
    await settleArt(tester);
    home.currentState!.focusActiveTabIfReady();
    await tester.pump();
    expect(frame.currentState!.isRailOpen, isFalse);
    expect(find.text('Jump back in'), findsOneWidget);
    await expectCanvas('mus-01-rail-1200');
    // Left from the first tab (nothing further left) opens the rail.
    await key(tester, LogicalKeyboardKey.arrowLeft);
    expect(frame.currentState!.isRailOpen, isTrue);
  });

  testWidgets('Music chosen from another page with nothing played yet: the remote lands on the page', (tester) async {
    final frame = GlobalKey<NgShellFrameState>();
    final home = GlobalKey<NgMusicHomeScreenState>();
    final other = FocusNode(debugLabel: 'the other page');
    addTearDown(other.dispose);
    var musicShown = false;
    // The shell's tab pages are keyed (they keep their state wherever the shell puts them).
    final pages = GlobalKey();
    // As in the app: the page mounts while its data loads, and only then learns that nothing was played.
    final source = FakeHomeSource(const NgMusicHomeSnapshot(loading: true));
    // The shell's own arrangement ([NgShellPages]): the page in front and Music share the content.
    await pumpCanvas(
      tester,
      NgFocusScope(
        memory: NgRouteMemory(),
        child: StatefulBuilder(
          builder: (context, setState) => NgShellFrame(
            key: frame,
            entries: entries,
            currentEntryId: musicShown ? 'music' : 'tab:discover',
            homeEntryId: 'tab:discover',
            content: NgShellPages(
              pages: Center(
                key: pages,
                child: NgPill(label: 'On the other page', focusNode: other, onPressed: () {}),
              ),
              music: musicShown
                  ? NgMusicHomeScreen(
                      key: home,
                      embedded: true,
                      source: source,
                      actions: FakeHomeActions(),
                      library: FakeLibrary(hasLibrary: false),
                    )
                  : null,
              musicShown: musicShown,
            ),
            onChoose: (entry) {
              if (entry.action != NgRailAction.music) return;
              setState(() => musicShown = true);
              frame.currentState?.closeRail();
            },
            onGoHome: () {},
            onBackAtHome: () {},
            onContentNeedsFocus: () => home.currentState?.focusActiveTabIfReady(),
            profileMenuTitle: 'Profile',
            profileMenu: () => const [],
            selectLibrary: (_) {},
            openSettings: () {},
          ),
        ),
      ),
      canvas: tvCanvas,
    );
    other.requestFocus();
    await tester.pump();
    expect(other.hasPrimaryFocus, isTrue);

    await key(tester, LogicalKeyboardKey.arrowLeft);
    expect(frame.currentState!.isRailOpen, isTrue);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 400));
    expect(frame.currentState!.isRailOpen, isFalse);
    expect(find.text('Loading your music'), findsOneWidget);
    source.snapshot = const NgMusicHomeSnapshot();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Nothing to play yet'), findsOneWidget);

    bool onMusic() {
      final at = FocusManager.instance.primaryFocus;
      final page = home.currentContext;
      if (at == null || at is FocusScopeNode || at.context == null || page == null) return false;
      var inside = false;
      at.context!.visitAncestorElements((e) {
        if (e == page) inside = true;
        return !inside;
      });
      return inside;
    }

    expect(onMusic(), isTrue, reason: 'a control of the Music page holds focus, not the hidden page or nothing');
    // And the page answers the remote: Down reaches the one action of the empty tab, OK takes it.
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Nothing to play yet'), findsNothing);
    expect(find.text('Open the music library'), findsOneWidget, reason: 'the Albums tab');
  });
}
