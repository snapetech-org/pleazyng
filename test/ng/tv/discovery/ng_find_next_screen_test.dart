import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/discovery/discovery_choice.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/ng/tv/discovery/ng_find_next_screen.dart';
import 'package:plezy/ng/tv/focus/ng_focus_scope.dart';
import 'package:plezy/ng/tv/kit/ng_kit_theme.dart';
import 'package:plezy/ng/tv/kit/ng_progress.dart';

import '../../harness/ng_tv_harness.dart';

DiscoveryChoice _fakePick({
  required String id,
  required String title,
  required String reason,
  String summary = 'A crew aboard a quiet freighter follows an unexpected signal.',
  int year = 2024,
  String? serverName = 'Tower',
}) {
  final media = MediaItem(
    id: id,
    backend: MediaBackend.plex,
    kind: MediaKind.movie,
    title: title,
    summary: summary,
    year: year,
    contentRating: 'PG-13',
    durationMs: 95 * 60 * 1000,
    genres: const ['Sci-Fi'],
    serverId: 'srv-1',
    serverName: serverName,
  );
  return DiscoveryChoice(
    id: id,
    type: DiscoveryChoiceType.video,
    title: title,
    subtitle: serverName ?? '',
    reason: reason,
    summary: summary,
    durationMs: media.durationMs,
    totalDurationMs: media.durationMs,
    isEstimate: false,
    serverId: 'srv-1',
    mediaId: id,
    mediaKind: MediaKind.movie,
    sourceId: null,
    entryId: null,
    year: year,
    mediaItem: media,
  );
}

class _FakeFindNextDelegate extends NgFindNextDelegate {
  _FakeFindNextDelegate(List<DiscoveryChoice> initialDeck, {this.initialSavedCount = 0, this.initialLoading = false})
    : _deck = [...initialDeck],
      _savedCount = initialSavedCount,
      _loading = initialLoading;

  final List<DiscoveryChoice> _deck;
  final int initialSavedCount;
  final bool initialLoading;

  bool _loading;
  int _savedCount;
  (DiscoveryChoice choice, int index)? _lastSkip;

  final List<String> openedIds = [];
  final List<String> savedIds = [];
  final List<String> skippedIds = [];
  final List<String> hiddenIds = [];
  bool savedScreenOpened = false;
  bool historyScreenOpened = false;
  bool tuneScreenOpened = false;
  bool refreshed = false;

  @override
  bool get loading => _loading;

  @override
  bool get committing => false;

  @override
  bool get hasActiveFilters => false;

  @override
  List<DiscoveryChoice> get deck => List.unmodifiable(_deck);

  @override
  int get savedCount => _savedCount;

  @override
  bool get canUndoLastSkip => _lastSkip != null;

  @override
  bool get noMatches => false;

  @override
  bool get allSeen => false;

  @override
  Future<void> load({bool fresh = false}) async {
    refreshed = true;
    _loading = false;
    notifyListeners();
  }

  @override
  Future<void> openPick(DiscoveryChoice choice) async {
    openedIds.add(choice.id);
  }

  @override
  Future<void> savePick(DiscoveryChoice choice) async {
    savedIds.add(choice.id);
    _deck.removeWhere((item) => item.id == choice.id);
    _savedCount++;
    _lastSkip = null;
    notifyListeners();
  }

  @override
  Future<void> skipPick(DiscoveryChoice choice) async {
    final index = _deck.indexWhere((item) => item.id == choice.id);
    if (index < 0) return;
    skippedIds.add(choice.id);
    _lastSkip = (choice, index);
    _deck.removeAt(index);
    notifyListeners();
  }

  @override
  Future<void> hidePick(DiscoveryChoice choice) async {
    hiddenIds.add(choice.id);
    _deck.removeWhere((item) => item.id == choice.id);
    _lastSkip = null;
    notifyListeners();
  }

  @override
  Future<bool> undoLastSkip() async {
    final skipped = _lastSkip;
    if (skipped == null) return false;
    final insertAt = skipped.$2.clamp(0, _deck.length);
    _deck.insert(insertAt, skipped.$1);
    _lastSkip = null;
    notifyListeners();
    return true;
  }

  @override
  Future<void> clearFilters() async {
    notifyListeners();
  }

  @override
  Future<void> openSaved(BuildContext context) async {
    savedScreenOpened = true;
  }

  @override
  Future<void> openHistory(BuildContext context) async {
    historyScreenOpened = true;
  }

  @override
  Future<void> openTune(BuildContext context) async {
    tuneScreenOpened = true;
  }
}

void main() {
  testWidgets('renders hero, board positions, initial Open focus, ', (tester) async {
    final delegate = _FakeFindNextDelegate([
      _fakePick(id: 'pick-1', title: 'Signal Horizon', reason: 'Because you finished Drift Station'),
      _fakePick(id: 'pick-2', title: 'Glass Harbor', reason: 'From your Movies library'),
      _fakePick(id: 'pick-3', title: 'Orbit Nine', reason: 'Critically acclaimed'),
    ], initialSavedCount: 4);

    await pumpNgTv(tester, NgFindNextScreen(delegate: delegate));

    expect(find.text('Find your next · pick 1 of 3'), findsOneWidget);
    expect(find.textContaining('Signal'), findsOneWidget);
    expect(find.textContaining('2024'), findsOneWidget);
    expect(find.textContaining('Because you finished'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('On Tower'), findsOneWidget);
    expect(find.text('Save for later'), findsOneWidget);
    expect(find.text('Show me another'), findsOneWidget);
    expect(find.text(t.ng.findNextDontSuggest), findsOneWidget);
    expect(find.text('Saved · 4'), findsOneWidget);
    expect(find.text(t.fileSources.history), findsOneWidget);
    expect(find.text('Tune my picks'), findsOneWidget);
    expect(find.text('Left / Right'), findsNothing);
    expect(find.text('previous or next pick'), findsNothing);

    expect(focusedNgKey(tester), NgFindNextKeys.open);

    final labelTopLeft = tester.getTopLeft(find.byKey(const ValueKey('find-next-label')));
    expect(labelTopLeft.dx, 48);
    expect(labelTopLeft.dy, 27);

    // 1200 x 675: one column on the left, centred on the page's height, a poster of the pick on the right.
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final title = tester.getRect(find.byKey(const ValueKey('find-next-title')));
    final subPills = tester.getRect(find.byKey(const ValueKey('find-next-subpills')));
    final block = Rect.fromLTRB(title.left, title.top, title.right, subPills.bottom);
    expect(title.left, 48);
    expect(
      (block.center.dy - screen.height / 2).abs(),
      lessThan(40),
      reason: 'the column is centred on the page: no empty bottom half',
    );
    final poster = tester.getRect(find.byKey(const ValueKey('find-next-poster')));
    expect(poster.right, greaterThan(screen.width - 100), reason: 'the poster stands on the right');
    expect(poster.width / poster.height, closeTo(2 / 3, .02));
    expect((poster.center.dy - block.center.dy).abs(), lessThan(40), reason: 'balanced against the column');

    // The two rows of buttons sit together (no wide gap), and the buttons are normal size.
    final actions = tester.getRect(find.byKey(const ValueKey('find-next-actions')));
    expect(subPills.top - actions.bottom, lessThan(40));
    expect(tester.getSize(find.byKey(const ValueKey('ng-find-next-save'))).height, greaterThanOrEqualTo(40));
    expect(tester.getSize(find.byKey(const ValueKey('ng-find-next-history'))).height, greaterThanOrEqualTo(40));
  });

  testWidgets('Left/Right navigates row and turns deck past either end; Down reaches small pills', (tester) async {
    final delegate = _FakeFindNextDelegate([
      _fakePick(id: 'pick-1', title: 'Signal Horizon', reason: 'Reason 1'),
      _fakePick(id: 'pick-2', title: 'Glass Harbor', reason: 'Reason 2'),
      _fakePick(id: 'pick-3', title: 'Orbit Nine', reason: 'Reason 3'),
    ]);

    await pumpNgTv(tester, NgFindNextScreen(delegate: delegate));
    expect(focusedNgKey(tester), NgFindNextKeys.open);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.save);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.skip);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.hide);

    // Past the right end turns to the next pick.
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.hide);
    expect(find.text('Find your next · pick 2 of 3'), findsOneWidget);
    expect(find.textContaining('Glass'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Find your next · pick 3 of 3'), findsOneWidget);
    expect(find.textContaining('Orbit'), findsOneWidget);

    // Down moves to small pills; Up returns to the main row key.
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgFindNextKeys.saved);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.history);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.tune);

    await pressKey(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedNgKey(tester), NgFindNextKeys.hide);

    // Return to Open and press Left past the start to turn back.
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedNgKey(tester), NgFindNextKeys.skip);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedNgKey(tester), NgFindNextKeys.save);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedNgKey(tester), NgFindNextKeys.open);

    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedNgKey(tester), NgFindNextKeys.open);
    expect(find.text('Find your next · pick 2 of 3'), findsOneWidget);
    expect(find.textContaining('Glass'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('Find your next · pick 1 of 3'), findsOneWidget);
    expect(find.textContaining('Signal'), findsOneWidget);

    // Already on pick 1: Left keeps pick 1.
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.text('Find your next · pick 1 of 3'), findsOneWidget);
  });

  testWidgets('main actions and small pills trigger delegate handlers', (tester) async {
    final delegate = _FakeFindNextDelegate([
      _fakePick(id: 'pick-1', title: 'Signal Horizon', reason: 'Reason 1'),
      _fakePick(id: 'pick-2', title: 'Glass Harbor', reason: 'Reason 2'),
      _fakePick(id: 'pick-3', title: 'Orbit Nine', reason: 'Reason 3'),
    ]);

    await pumpNgTv(tester, NgFindNextScreen(delegate: delegate));

    await pressKey(tester, LogicalKeyboardKey.select);
    expect(delegate.openedIds, ['pick-1']);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.save);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(delegate.savedIds, ['pick-1']);
    expect(find.text('Saved · 1'), findsOneWidget);
    expect(find.textContaining('Glass'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.skip);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(delegate.skippedIds, ['pick-2']);
    expect(find.textContaining('Orbit'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.hide);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(delegate.hiddenIds, ['pick-3']);
    expect(find.text(t.discover.findNext.noPicks), findsOneWidget);

    // Small pills remain accessible in empty state.
    await pressKey(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedNgKey(tester), NgFindNextKeys.saved);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(delegate.savedScreenOpened, isTrue);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.history);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(delegate.historyScreenOpened, isTrue);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedNgKey(tester), NgFindNextKeys.tune);
    await pressKey(tester, LogicalKeyboardKey.select);
    expect(delegate.tuneScreenOpened, isTrue);
    await tester.pumpAndSettle();
    expect(focusedNgKey(tester), NgFindNextKeys.tune);
  });

  testWidgets('Back undoes the last skip first, then pops the pushed route', (tester) async {
    final delegate = _FakeFindNextDelegate([
      _fakePick(id: 'pick-1', title: 'Signal Horizon', reason: 'Reason 1'),
      _fakePick(id: 'pick-2', title: 'Glass Harbor', reason: 'Reason 2'),
    ]);

    await pumpNgTv(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () {
              unawaited(
                Navigator.of(
                  context,
                ).push<void>(MaterialPageRoute<void>(builder: (_) => NgFindNextScreen(delegate: delegate))),
              );
            },
            child: const Text('host-shell'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('host-shell'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Signal'), findsOneWidget);
    final routeContext = tester.element(find.textContaining('Signal'));
    expect(NgFocusScope.of(routeContext).focusedKey, NgFindNextKeys.open);

    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    expect(NgFocusScope.of(routeContext).focusedKey, NgFindNextKeys.skip);

    await pressKey(tester, LogicalKeyboardKey.select);
    expect(find.textContaining('Glass'), findsOneWidget);
    expect(find.textContaining('Signal'), findsNothing);

    // First Back undoes the last skip without leaving the route.
    await pressKey(tester, LogicalKeyboardKey.escape);
    expect(find.textContaining('Signal'), findsOneWidget);
    expect(find.text('host-shell'), findsNothing);

    // Second Back leaves (pops the route).
    await pressKey(tester, LogicalKeyboardKey.escape);
    expect(find.text('host-shell'), findsOneWidget);
    expect(find.textContaining('Signal'), findsNothing);
  });

  testWidgets('shows loading spinner while deck loads', (tester) async {
    NgKit.debugFreezeMotion = true;
    addTearDown(() => NgKit.debugFreezeMotion = false);

    final delegate = _FakeFindNextDelegate(const [], initialLoading: true);
    await pumpNgTv(tester, NgFindNextScreen(delegate: delegate));

    expect(find.byType(NgSpinner), findsOneWidget);
    expect(find.text(t.discover.findNext.title), findsOneWidget);
  });
}
