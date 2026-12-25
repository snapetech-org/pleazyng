import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/navigation/tv_screen_hooks.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_page.dart' show NgClock;
import 'package:plezy/ng/tv/discovery/ng_discovery_pages.dart';

import '../kit/kit_board.dart' show loadNgFonts;
import 's3c_board.dart';

/// Find your next, saved picks and history (hb-02) and the shortlist vote stages (hb-03 language) over Keith's screens.

const _posters = [
  'art:kit-coraline-2009-poster.jpg',
  'art:kit-dune-2021-poster.jpg',
  null,
  'art:kit-elf-2003-poster.jpg',
  'art:kit-gravity-2013-poster.jpg',
];

MediaItem _art(String poster, {String? backdrop}) => MediaItem(
  id: 'x',
  backend: MediaBackend.plex,
  kind: MediaKind.movie,
  title: 'x',
  thumbPath: poster,
  artPath: backdrop ?? poster,
  serverId: 's',
);

TvDiscoveryRow _row(int i, List<String> log, {bool? selected, bool menu = true}) => TvDiscoveryRow(
  id: 'pick$i',
  title: const ['How to Train Your Dragon', "Howl's Moving Castle", 'Humint', 'Hundreds of Beavers', 'Hungry'][i],
  subtitle: 'Movie · ${2000 + i} · 1h 40m',
  glyph: 'film',
  art: _posters[i] == null ? null : _art(_posters[i]!),
  selected: selected,
  onOpen: () => log.add('open:$i'),
  menu: menu ? [TvListAction(label: t.common.delete, icon: 'trash', onPressed: () => log.add('remove:$i'))] : const [],
);

TvDiscoveryListRequest _list(
  List<String> log, {
  bool selecting = false,
  String query = '',
  List<TvDiscoveryRow>? rows,
  String? emptyText,
  bool loading = false,
}) => TvDiscoveryListRequest(
  title: selecting ? 'Selected 2' : t.discover.findNext.saved,
  loading: loading,
  selecting: selecting,
  emptyText: emptyText,
  query: query,
  onQuery: (q) => log.add('query:$q'),
  actions: [
    if (!selecting) ...[
      TvListAction(label: t.discover.findNext.selectToCompare, icon: 'swap', onPressed: () => log.add('compare')),
      TvListAction(label: t.discover.findNext.selectToVote, icon: 'users', onPressed: null),
      TvListAction(label: t.common.shuffle, icon: 'shuffle', onPressed: () => log.add('shuffle')),
      TvListAction(label: t.discover.findNext.undo, icon: 'restart', onPressed: null),
    ] else ...[
      TvListAction(label: t.common.close, icon: 'x', onPressed: () => log.add('close')),
      TvListAction(label: t.discover.findNext.startVote, icon: 'users', onPressed: () => log.add('start')),
    ],
  ],
  rows: rows ?? [for (var i = 0; i < 5; i++) _row(i, log, selected: selecting ? i < 2 : null, menu: !selecting)],
);

void main() {
  setUpAll(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await loadNgFonts();
    NgClock.debugNow = () => DateTime(2026, 12, 10, 20, 55);
  });
  tearDownAll(() => NgClock.debugNow = null);

  testWidgets('saved picks: title, chips with his enabling, one row per pick; golden', (tester) async {
    final log = <String>[];
    await BoardArt.prepare(tester, _posters);
    await pumpCanvas(tester, NgDiscoveryList(request: _list(log)), canvas: tvCanvas, golden: true);
    await settleArt(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(t.discover.findNext.saved), findsOneWidget);
    expect(find.text("Howl's Moving Castle"), findsOneWidget);
    expect(find.text('Movie · 2001 · 1h 40m'), findsOneWidget);
    expect(find.byKey(const ValueKey('ng-discovery-search')), findsOneWidget);
    await expectCanvas('s3c-discovery-saved-1200');
  });

  testWidgets('Back pops the list on release, and the release never reaches the page below (12-17)', (tester) async {
    final below = <String>[];
    late BuildContext root;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            root = context;
            return Focus(
              autofocus: true,
              onKeyEvent: (node, event) {
                below.add(event.runtimeType.toString());
                return KeyEventResult.handled;
              },
              child: const SizedBox.expand(),
            );
          },
        ),
      ),
    );
    final log = <String>[];
    Navigator.of(root).push<void>(
      MaterialPageRoute(
        builder: (_) => NgDiscoveryList(
          request: _list(log, rows: const [], emptyText: 'Nothing saved yet.'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NgDiscoveryList), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byType(NgDiscoveryList), findsOneWidget, reason: 'nothing pops on the press');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NgDiscoveryList), findsNothing);
    expect(below, isEmpty, reason: 'the release was spent on the list, not passed to the page under it');
  });

  testWidgets('chips run his actions (a disabled one does nothing); OK opens; Right opens the row actions', (
    tester,
  ) async {
    final log = <String>[];
    await pumpCanvas(tester, NgDiscoveryList(request: _list(log)), canvas: tvCanvas);

    await tester.tap(find.byKey(const ValueKey('ng-discovery-action-0')));
    await tester.tap(find.byKey(const ValueKey('ng-discovery-action-1')));
    await tester.tap(find.byKey(const ValueKey('ng-discovery-action-2')));
    await tester.tap(find.byKey(const ValueKey('ng-discovery-action-3')));
    await tester.tap(find.byKey(const ValueKey('ng-pick-pick2')));
    expect(log, ['compare', 'shuffle', 'open:2']);

    // Move to the first row and open its actions with Right.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(t.common.delete), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 400));
    expect(log.last, startsWith('remove:'));
  });

  testWidgets('picking shows checkboxes and the pick count; OK toggles through his tap', (tester) async {
    final log = <String>[];
    await pumpCanvas(tester, NgDiscoveryList(request: _list(log, selecting: true)), canvas: tvCanvas);
    expect(find.text('Selected 2'), findsOneWidget);
    expect(find.text(t.discover.findNext.startVote), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ng-pick-pick3')));
    expect(log, ['open:3']);
  });

  testWidgets('an empty list draws no dead action pills; the saved and history empty states have their own copy', (
    tester,
  ) async {
    final log = <String>[];
    await pumpCanvas(
      tester,
      NgDiscoveryList(
        request: _list(log, rows: const [], emptyText: t.ng.s3c.discovery.noSaved),
      ),
      canvas: tvCanvas,
    );
    // The first sentence is the headline, the rest the explanation, in the middle of the page.
    expect(find.text('Nothing saved yet'), findsOneWidget);
    expect(find.text('Save a pick from Find your next and it waits here.'), findsOneWidget);
    expect(t.ng.s3c.discovery.noSaved, isNot(t.ng.s3c.discovery.noHistory));
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final block = tester.getRect(find.byKey(const ValueKey('ng-discovery-empty')));
    expect((block.center.dx - screen.width / 2).abs(), lessThan(80), reason: 'centred, not at the left edge');
    expect(block.center.dy, greaterThan(screen.height * .3));
    // The fixture's disabled pills (Vote, Undo) are not drawn; the live ones stay.
    expect(find.text(t.discover.findNext.selectToVote), findsNothing);
    expect(find.text(t.discover.findNext.undo), findsNothing);
    expect(find.text(t.common.shuffle), findsOneWidget);
  });

  testWidgets('empty, loading and search states', (tester) async {
    final log = <String>[];
    await pumpCanvas(
      tester,
      NgDiscoveryList(
        request: _list(log, rows: const [], emptyText: t.discover.findNext.noPicks),
      ),
      canvas: tvCanvas,
    );
    expect(find.text(t.discover.findNext.noPicks), findsOneWidget);

    await pumpCanvas(
      tester,
      NgDiscoveryList(
        request: _list(log, rows: const [], emptyText: 'x', loading: true),
      ),
      canvas: tvCanvas,
    );
    expect(find.text('x'), findsNothing);

    await pumpCanvas(
      tester,
      NgDiscoveryList(request: _list(log, query: 'how')),
      canvas: tvCanvas,
    );
    await tester.tap(find.text('how'));
    expect(log, ['query:']);
  });

  testWidgets('vote stages: setup with counts, voting with progress, hand-off, result; golden of voting', (
    tester,
  ) async {
    final log = <String>[];
    TvVoteStageRequest stage(TvVoteStage s) => switch (s) {
      TvVoteStage.setup => TvVoteStageRequest(
        stage: s,
        title: t.discover.findNext.chooseTogether,
        glyph: 'users',
        headline: t.discover.findNext.voteSetup,
        body: t.discover.findNext.votePrivacy,
        counts: [for (var c = 2; c <= 8; c++) (c, '$c')],
        selectedCount: 3,
        onCount: (c) => log.add('count:$c'),
        buttons: [
          TvListAction(label: t.discover.findNext.beginVoting, icon: 'play', onPressed: () => log.add('begin')),
        ],
        onClose: () => log.add('close'),
      ),
      TvVoteStage.voting => TvVoteStageRequest(
        stage: s,
        title: t.discover.findNext.chooseTogether,
        glyph: 'users',
        headline: "Howl's Moving Castle",
        progressLabel: 'Guest 1 of 3',
        progress: 0.4,
        subject: "Howl's Moving Castle",
        subjectDetail: 'Movie · 2004',
        art: _art('art:kit-dune-2021-poster.jpg', backdrop: 'art:kit-avatar-2009-backdrop.jpg'),
        buttons: [
          TvListAction(label: t.common.yes, icon: 'heart', onPressed: () => log.add('yes')),
          TvListAction(label: t.discover.findNext.maybe, icon: 'help', onPressed: () => log.add('maybe')),
          TvListAction(label: t.discover.findNext.notTonight, icon: 'x', onPressed: () => log.add('no')),
        ],
        onClose: () => log.add('close'),
      ),
      TvVoteStage.handoff => TvVoteStageRequest(
        stage: s,
        title: t.discover.findNext.chooseTogether,
        glyph: 'lock',
        headline: t.discover.findNext.passDevice,
        body: t.discover.findNext.passDeviceHint,
        buttons: [TvListAction(label: t.discover.findNext.readyNextGuest, onPressed: () => log.add('next'))],
        onClose: () => log.add('close'),
      ),
      TvVoteStage.result => TvVoteStageRequest(
        stage: s,
        title: t.discover.findNext.chooseTogether,
        glyph: 'star',
        headline: t.discover.findNext.sharedPick,
        body: t.discover.findNext.sharedPickHint(title: 'Humint'),
        buttons: [
          TvListAction(label: t.discover.findNext.useSharedPick, icon: 'plus', onPressed: () => log.add('use')),
        ],
        onClose: () => log.add('close'),
      ),
    };

    await pumpCanvas(tester, NgVoteStage(request: stage(TvVoteStage.setup)), canvas: tvCanvas);
    await tester.tap(find.byKey(const ValueKey('ng-vote-count-5')));
    await tester.tap(find.byKey(const ValueKey('ng-vote-button-0')));
    expect(log, ['count:5', 'begin']);

    await BoardArt.prepare(
      tester,
      ['art:kit-dune-2021-poster.jpg', 'art:kit-avatar-2009-backdrop.jpg'],
      frosts: ['art:kit-avatar-2009-backdrop.jpg'],
    );
    await pumpCanvas(tester, NgVoteStage(request: stage(TvVoteStage.voting)), canvas: tvCanvas, golden: true);
    await settleArt(tester);
    expect(find.byKey(const ValueKey('ng-vote-poster')), findsOneWidget);
    expect(find.byType(NgClock), findsOneWidget);
    expect(find.text('Guest 1 of 3'), findsOneWidget);
    expect(find.text('Movie · 2004'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(log.last, 'yes');
    await expectCanvas('s3c-discovery-vote-1200');

    await pumpCanvas(tester, NgVoteStage(request: stage(TvVoteStage.handoff)), canvas: tvCanvas);
    await tester.tap(find.text(t.discover.findNext.readyNextGuest));
    await pumpCanvas(tester, NgVoteStage(request: stage(TvVoteStage.result)), canvas: tvCanvas);
    await tester.tap(find.text(t.discover.findNext.useSharedPick));
    expect(log.sublist(log.length - 2), ['next', 'use']);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
  });
}
