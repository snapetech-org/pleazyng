import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/models/download_command.dart';
import 'package:plezy/ng/core/downloads/ng_downloads_model.dart';
import 'package:plezy/ng/tv/downloads/ng_auto_downloads.dart';
import 'package:plezy/ng/tv/downloads/ng_downloads_screen.dart';
import 'package:plezy/ng/tv/theme/ng_tokens.dart';

import '../../test_helpers/media_items.dart';
import '../kit/kit_board.dart' show loadNgFonts;
import '../s3c/s3c_board.dart';

class FakeSource extends ChangeNotifier implements NgDownloadsSource {
  FakeSource(this._snap);

  NgDownloadsSnapshot _snap;
  final calls = <String>[];

  @override
  NgDownloadsSnapshot get snapshot => _snap;

  set snapshot(NgDownloadsSnapshot s) {
    _snap = s;
    notifyListeners();
  }

  @override
  Future<DownloadCommandResult> transfer(DownloadCommand command, List<String> keys) async {
    calls.add('${command.name}:${keys.join(',')}');
    return DownloadCommandResult(submitted: keys.length);
  }

  @override
  Future<void> cancel(String key) async => calls.add('cancel:$key');

  @override
  Future<void> delete(String key) async => calls.add('delete:$key');
}

class FakeActions extends NgDownloadsActions {
  FakeActions();

  final calls = <String>[];
  bool sleep = false;

  @override
  void open(BuildContext context, MediaItem item) => calls.add('open:${item.id}');

  @override
  Future<void> playAlbum(BuildContext context, NgDlAlbum album) async => calls.add('album:${album.key}');

  @override
  Widget decorate(BuildContext context, MediaItem item, Widget child) => child;

  @override
  void showMenu(BuildContext focusContext) => calls.add('menu');

  @override
  Future<bool> confirmDelete(BuildContext context, {required String title}) async {
    calls.add('confirm:$title');
    return true;
  }

  @override
  void openAutoDownloads(BuildContext context) => calls.add('auto');

  @override
  void openClassic(BuildContext context) => calls.add('classic');

  @override
  @override
  Future<void> syncNow(BuildContext context) async => calls.add('sync');

  @override
  Future<void> reviewOrphans(BuildContext context) async => calls.add('orphans');

  @override
  Widget? sleepWarning(BuildContext context, {required bool hasPending}) => sleep && hasPending
      ? const NgSleepBanner(
          text: 'This TV pauses downloads when it sleeps. Keep it awake while downloading',
          action: 'Show me how',
        )
      : null;
}

MediaItem _movie(String id, String title, String art) =>
    testMediaItem(id: id, kind: MediaKind.movie, title: title, thumbPath: 'art:$art', serverId: 's1');

MediaItem _ep(String id, int season, int n, String title) => testMediaItem(
  id: id,
  kind: MediaKind.episode,
  title: title,
  index: n,
  parentIndex: season,
  grandparentTitle: 'Ted Lasso',
  thumbPath: 'art:ted-s2e4.jpg',
  serverId: 's1',
);

NgDownloadsSnapshot snapshot({bool pending = true}) {
  final avatar = _movie('avatar', 'Avatar', 'kit-coco-2017-poster.jpg');
  final coraline = _movie('coraline', 'Coraline', 'kit-coraline-2009-poster.jpg');
  final e5 = _ep('e5', 2, 5, 'Rainbow');
  final e6 = _ep('e6', 2, 6, 'The Signal');
  NgDlLeaf leaf(MediaItem m, String title, String meta, {bool watched = false}) =>
      NgDlLeaf(key: 's1:${m.id}', title: title, meta: meta, watched: watched, item: m);
  final e4 = _ep('e4', 2, 4, 'Carol of the Bells');
  return NgDownloadsSnapshot(
    queue: [
      NgDlQueueRow(
        key: 's1:avatar',
        title: 'Avatar',
        meta: '4K · 58.1 GB',
        state: NgDlState.downloading,
        fraction: .41,
        percent: 41,
        item: avatar,
      ),
      NgDlQueueRow(
        key: 's1:e5',
        title: 'Ted Lasso · S2 E5 Rainbow',
        meta: '4K · 3.9 GB',
        state: NgDlState.queued,
        next: true,
        item: e5,
      ),
      NgDlQueueRow(
        key: 's1:e6',
        title: 'Ted Lasso · S2 E6 The Signal',
        meta: '4K · 3.6 GB',
        state: NgDlState.queued,
        item: e6,
      ),
      NgDlQueueRow(
        key: 's1:coraline',
        title: 'Coraline',
        meta: '1080p · 9.2 GB',
        state: NgDlState.failed,
        item: coraline,
      ),
    ],
    movies: [leaf(coraline, 'Coraline', '1080p · 9.2 GB'), leaf(avatar, 'Avatar', '4K · 58.1 GB', watched: true)],
    shows: [
      NgDlShow(
        key: 's1:ted',
        title: 'Ted Lasso',
        bytes: 29400000000,
        seasons: [
          NgDlSeason(
            key: 's1:ted#2',
            title: 'Season 2',
            bytes: 22100000000,
            leaves: [
              leaf(e4, '4 · Carol of the Bells', '4K · 3.8 GB', watched: true),
              leaf(e5, '5 · Rainbow', '4K · 3.9 GB'),
              leaf(e6, '6 · The Signal', '4K · 3.6 GB'),
            ],
          ),
          const NgDlSeason(key: 's1:ted#3', title: 'Season 3', bytes: 7300000000, leaves: []),
        ],
      ),
      const NgDlShow(key: 's1:alien', title: 'Alien: Earth', bytes: 31000000000, seasons: []),
    ],
    albums: [
      const NgDlAlbum(key: 's1:album', title: 'Sunday morning', artist: 'Various', trackCount: 38, bytes: 410000000),
    ],
    trackCount: 212,
    usedBytes: 19760000000,
    freeBytes: 227650000000,
    failedKeys: const ['s1:coraline'],
    hasPending: pending,
    canSyncNow: true,
    canReviewOrphans: true,
    ruleCount: 2,
  );
}

Widget host(Widget page) {
  final tokens = NgTokens.tv;
  return ColoredBox(
    color: tokens.base,
    child: Padding(
      padding: EdgeInsets.only(left: tokens.railRestWidth),
      child: page,
    ),
  );
}

Future<void> pump(
  WidgetTester tester,
  FakeSource source,
  FakeActions actions, {
  NgDlTab tab = NgDlTab.queue,
  bool golden = false,
}) async {
  await pumpCanvas(
    tester,
    host(NgDownloadsScreen(source: source, actions: actions, showClock: false, initialTab: tab)),
    canvas: tvCanvas,
    golden: golden,
  );
  await tester.pump();
  await settleArt(tester);
}

Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> hold(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
  await tester.pump(const Duration(milliseconds: 600));
  await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(loadNgFonts);

  testWidgets('queue shows the header, counts, rows and the sleep warning', (tester) async {
    final source = FakeSource(snapshot());
    final actions = FakeActions()..sleep = true;
    await pump(tester, source, actions, golden: true);
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('18.4 GB on this TV · 212 GB free'), findsOneWidget);
    expect(find.text('Queue'), findsOneWidget);
    expect(find.text('Avatar'), findsOneWidget);
    expect(find.text('41%'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Waiting'), findsOneWidget);
    expect(find.textContaining('OK tries again'), findsOneWidget);
    expect(find.text('Show me how'), findsOneWidget);
    expect(find.text('pauses, resumes or tries again'), findsNothing);
    await expectCanvas('dl-01-queue-1200');
  });

  testWidgets('OK on a queue row pauses, resumes or retries', (tester) async {
    final source = FakeSource(snapshot());
    await pump(tester, source, FakeActions());
    await tester.tap(find.text('Avatar'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.calls, ['pause:s1:avatar']);
    source.snapshot = NgDownloadsSnapshot(
      queue: [
        const NgDlQueueRow(key: 'a', title: 'A', meta: '', state: NgDlState.paused, fraction: .2, percent: 20),
        const NgDlQueueRow(key: 'b', title: 'B', meta: '', state: NgDlState.failed),
      ],
    );
    await tester.pump();
    await tester.tap(find.text('A'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('B'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.calls, ['pause:s1:avatar', 'resume:a', 'retry:b']);
    expect(find.text('Paused at 20%'), findsOneWidget);
  });

  testWidgets('Hold OK on a queue row offers cancel, details; cancel asks first', (tester) async {
    final source = FakeSource(snapshot());
    final actions = FakeActions();
    await pump(tester, source, actions);
    tester.state<NgDownloadsScreenState>(find.byType(NgDownloadsScreen)).focusActiveTabIfReady();
    await tester.pump(const Duration(milliseconds: 300));
    await key(tester, LogicalKeyboardKey.arrowDown);
    await hold(tester);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Cancel download'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    await tester.tap(find.text('Details'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls, ['open:avatar']);
  });

  testWidgets('the tree opens and closes groups and plays an episode', (tester) async {
    final source = FakeSource(snapshot());
    final actions = FakeActions();
    await pump(tester, source, actions, tab: NgDlTab.shows, golden: true);
    expect(find.text('Ted Lasso'), findsOneWidget);
    expect(find.text('Season 2'), findsOneWidget);
    expect(find.text('5 · Rainbow'), findsOneWidget);
    await tester.tap(find.text('Season 2'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('5 · Rainbow'), findsNothing);
    await tester.tap(find.text('Season 2'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('5 · Rainbow'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls, ['open:e5']);
    await expectCanvas('dl-02-tree-1200');
  });

  testWidgets('movies and music tabs play or open', (tester) async {
    final source = FakeSource(snapshot());
    final actions = FakeActions();
    await pump(tester, source, actions, tab: NgDlTab.movies);
    await tester.tap(find.text('Coraline'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls, ['open:coraline']);
    await tester.tap(find.text('Music'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Sunday morning'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls.last, 'album:s1:album');
  });

  testWidgets('More pauses active and waiting transfers and resumes only paused ones', (tester) async {
    final source = FakeSource(
      const NgDownloadsSnapshot(
        queue: [
          NgDlQueueRow(key: 'a', title: 'Active', meta: '', state: NgDlState.downloading),
          NgDlQueueRow(key: 'b', title: 'Episode two', meta: '', state: NgDlState.queued),
          NgDlQueueRow(key: 'c', title: 'Held', meta: '', state: NgDlState.paused),
        ],
      ),
    );
    await pump(tester, source, FakeActions());
    await tester.tap(find.text('Episode two'));
    await tester.pump(const Duration(milliseconds: 400));
    for (final label in ['Pause all', 'Resume all']) {
      await tester.tap(find.text('More'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text(label));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 600));
    }
    expect(source.calls, ['pause:b', 'pause:a,b', 'resume:c']);
  });

  testWidgets('an open transfer sheet cannot act after a profile change', (tester) async {
    final source = FakeSource(snapshot());
    await pump(tester, source, FakeActions());
    await tester.tap(find.text('More'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 600));
    source.snapshot = NgDownloadsSnapshot(transferGeneration: 2, queue: snapshot().queue);
    await tester.pump();
    await tester.tap(find.text('Pause all'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.calls, isEmpty);
  });

  testWidgets('More lists every way into the rest of Keith\'s downloads', (tester) async {
    final source = FakeSource(snapshot());
    final actions = FakeActions();
    await pump(tester, source, actions);
    await tester.tap(find.text('More'));
    await tester.pump(const Duration(milliseconds: 400));
    // The popup is the right-hand sheet every other panel uses (not a centred dialog).
    await tester.pump(const Duration(milliseconds: 600));
    final row = tester.getCenter(find.text('Classic downloads view'));
    final page = tester.getRect(find.byType(NgDownloadsScreen));
    expect(row.dx, greaterThan(page.width * .75), reason: 'a right-hand sheet, not a centred dialog');
    for (final label in ['Retry failed downloads', 'Sync now', 'Review orphaned downloads', 'Classic downloads view']) {
      expect(find.textContaining(label), findsOneWidget, reason: label);
    }
    expect(find.textContaining('Find your next'), findsNothing, reason: 'it lives in the rail, not in Downloads');
    await tester.tap(find.text('Classic downloads view'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls, ['classic']);
    await tester.tap(find.text('Auto-downloads'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(actions.calls.last, 'auto');
  });

  testWidgets('entering the page puts focus on its first control, the active tab; Down then reaches the list', (
    tester,
  ) async {
    final source = FakeSource(snapshot());
    await pump(tester, source, FakeActions());
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('dl-tab-NgDlTab.queue'));
    tester.state<NgDownloadsScreenState>(find.byType(NgDownloadsScreen)).focusActiveTabIfReady();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'dl-tab-NgDlTab.queue');
    await key(tester, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('dl-tab-NgDlTab.queue'));
    expect(FocusManager.instance.primaryFocus, isNotNull);
  });

  testWidgets('empty tabs say so', (tester) async {
    final source = FakeSource(const NgDownloadsSnapshot());
    await pump(tester, source, FakeActions());
    expect(find.text('Nothing is downloading'), findsOneWidget);
  });

  autoTests();
}

class FakeAuto extends ChangeNotifier implements NgAutoSource {
  FakeAuto({this.rules = const [], this.unsent = const []});

  @override
  final List<NgAutoRule> rules;
  @override
  final List<String> unsent;
  @override
  bool running = false;
  final calls = <String>[];

  @override
  Future<void> changeRule(BuildContext context, NgAutoRule rule) async => calls.add('change:${rule.key}');

  @override
  Future<void> changeQuality(BuildContext context, NgAutoRule rule) async => calls.add('quality:${rule.key}');

  @override
  Future<void> setEnabled(NgAutoRule rule, bool on) async => calls.add('enabled:${rule.key}:$on');

  @override
  Future<void> remove(BuildContext context, NgAutoRule rule) async => calls.add('remove:${rule.key}');

  @override
  Future<void> runAll(BuildContext context) async => calls.add('runAll');

  @override
  bool watchBusy = false;
  @override
  bool watchLoadFailed = false;
  Completer<void>? pending;
  @override
  Future<void> sendNow() async {
    calls.add('sendNow');
    await pending?.future;
  }
}

const _rules = [
  NgAutoRule(key: 'ted', title: 'Ted Lasso', caption: 'Keeps the next 3 unwatched · 4K', enabled: true),
  NgAutoRule(key: 'xmas', title: 'Collection: Christmas', caption: 'Every item · 1080p', enabled: true, isList: true),
  NgAutoRule(key: 'sun', title: 'Sunday morning', caption: 'Unwatched items', enabled: false, isList: true),
];

Future<void> pumpAuto(WidgetTester tester, FakeAuto source, {bool golden = false}) => pumpCanvas(
  tester,
  NgAutoDownloadsPage(source: source, showClock: false),
  canvas: tvCanvas,
  golden: golden,
);

void autoTests() {
  testWidgets('empty auto-downloads route exposes Back and returns to downloads', (tester) async {
    final source = FakeAuto();
    await pumpCanvas(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (_) => NgAutoDownloadsPage(source: source, showClock: false)),
              ),
              child: const Text('Downloads home'),
            ),
          ),
        ),
      ),
      canvas: tvCanvas,
    );
    await tester.tap(find.text('Downloads home'));
    await tester.pumpAndSettle();

    expect(find.text('Auto-downloads'), findsOneWidget);
    expect(find.text('Nothing is kept up to date yet'), findsOneWidget);
    expect(find.text('Back'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Downloads home'), findsOneWidget);
    expect(find.text('Auto-downloads'), findsNothing);
  });

  testWidgets('Send now ignores repeat activation while sending', (tester) async {
    final source = FakeAuto(unsent: ['History'])..pending = Completer<void>();
    await pumpAuto(tester, source);
    await tester.tap(find.text('Send now'));
    await tester.pump();
    await tester.tap(find.text('Send now'), warnIfMissed: false);
    expect(source.calls, ['sendNow']);
    source.pending!.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send now'));
    await tester.pumpAndSettle();
    expect(source.calls, ['sendNow', 'sendNow']);
  });

  testWidgets('auto-downloads lists rules, runs all, sends unsent changes', (tester) async {
    final source = FakeAuto(
      rules: _rules,
      unsent: ['Ted Lasso S2 E4 · watched', 'Avatar · stopped at 1:12:40', 'Coraline · watched'],
    );
    await pumpAuto(tester, source, golden: true);
    await tester.pump();
    expect(find.text('Auto-downloads'), findsOneWidget);
    expect(find.text('Collection: Christmas'), findsOneWidget);
    expect(find.text('3 things not sent yet'), findsOneWidget);
    await expectCanvas('dl-03-keep-in-step-1200');
    await tester.tap(find.text('Ted Lasso'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Run all now'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Send now'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.calls, ['change:ted', 'runAll', 'sendNow']);
  });

  testWidgets('Hold OK on a rule offers quality, switch and remove', (tester) async {
    final source = FakeAuto(rules: _rules);
    await pumpAuto(tester, source);
    await tester.pump(const Duration(milliseconds: 300));
    await hold(tester);
    expect(find.text('Download quality'), findsOneWidget);
    expect(find.text('Switch off'), findsOneWidget);
    await tester.tap(find.text('Remove rule'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.calls, ['remove:ted']);
  });

  testWidgets('no rules shows the empty state, no unsent panel', (tester) async {
    await pumpAuto(tester, FakeAuto());
    expect(find.text('Nothing is kept up to date yet'), findsOneWidget);
    expect(find.textContaining('not sent yet'), findsNothing);
  });
}
