import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/ng/core/music/ng_history_model.dart';
import 'package:plezy/ng/core/music/ng_speakers_model.dart';
import 'package:plezy/ng/tv/music/ng_history_actions.dart';
import 'package:plezy/ng/tv/music/ng_music_home.dart';
import 'package:plezy/ng/tv/music/ng_history_page.dart';
import 'package:plezy/ng/tv/music/ng_speakers_panel.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_page.dart';

import '../../test_helpers/media_items.dart';
import 'music_home_test.dart' show FakeHomeActions, FakeHomeSource, snapshot;
import '../kit/kit_board.dart' show loadNgFonts;
import '../s3c/s3c_board.dart';

class FakeSpeakers extends ChangeNotifier implements NgSpeakersSource {
  FakeSpeakers(this._snap);
  final NgSpeakersSnapshot _snap;
  final calls = <String>[];

  @override
  NgSpeakersSnapshot get snapshot => _snap;

  @override
  Future<void> reload() async => calls.add('reload');

  @override
  Future<void> choose(BuildContext context, NgSpeaker speaker) async => calls.add('choose:${speaker.id}');

  @override
  Future<void> forget(NgSpeaker speaker) async => calls.add('forget:${speaker.id}');

  @override
  Future<void> cast(BuildContext context) async => calls.add('cast');

  @override
  Future<void> sync(BuildContext context) async => calls.add('sync');

  @override
  Future<void> advanced(BuildContext context) async => calls.add('advanced');
}

class FakeHistory extends ChangeNotifier implements NgHistorySource {
  FakeHistory(this.snap);
  NgHistorySnapshot snap;
  final calls = <String>[];

  @override
  NgHistorySnapshot get snapshot => snap;

  @override
  Future<void> reload() async => calls.add('reload');
  @override
  Future<void> more(NgHistoryTab tab) async => calls.add('more:${tab.name}');
  @override
  Future<void> selectServer(int index) async => calls.add('server:$index');
  @override
  Future<void> sync(BuildContext context) async => calls.add('sync');
  @override
  Future<void> clear() async => calls.add('clear');
}

class FakeHistoryActions extends NgHistoryActions {
  final calls = <String>[];

  @override
  Future<void> play(BuildContext context, NgHistoryTab tab, NgHistoryEntry entry) async =>
      calls.add('play:${tab.name}:${entry.item.title}');

  @override
  Future<void> playAll(BuildContext context, NgHistoryTab tab, List<NgHistoryEntry> entries) async =>
      calls.add('all:${entries.length}');
}

MediaItem _track(String id, String title, String artist) =>
    testMediaItem(id: id, kind: MediaKind.track, title: title, grandparentTitle: artist, serverId: 's1');

NgHistorySnapshot _history() {
  final now = DateTime(2026, 12, 10, 21, 0);
  final items = [
    ('1', 'Sky Songs', 'Example Artist', now.subtract(const Duration(hours: 11, minutes: 48)), 14),
    ('2', 'Paper Moon', 'Second Artist', now.subtract(const Duration(hours: 13)), 9),
    ('3', 'Hollow Meadows', 'Third Artist', now.subtract(const Duration(days: 1, hours: 2)), 6),
    ('4', 'Life Is People', 'Fourth Artist', now.subtract(const Duration(days: 3)), 3),
    ('5', 'Ghost Hours', 'Fifth Artist', now.subtract(const Duration(days: 12)), 2),
  ];
  final entries = [
    for (final e in items) NgHistoryEntry(key: e.$1, item: _track(e.$1, e.$2, e.$3), when: e.$4, plays: e.$5),
  ];
  return NgHistorySnapshot(
    thisTv: NgHistoryList(entries: entries),
    everywhere: NgHistoryList(entries: entries.take(2).toList()),
    mostPlayed: entries,
    serverNames: const ['Music · Tower'],
    syncDevice: 'Example Phone',
  );
}

Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 300));
}

NgSpeakersSnapshot _speakers({bool busy = false, bool canPick = true}) => NgSpeakersSnapshot(
  loading: false,
  busy: busy,
  canPick: canPick,
  canCast: true,
  speakers: const [
    NgSpeaker(id: 'this', name: 'This TV', kind: NgSpeakerKind.thisDevice, chosen: true),
    NgSpeaker(id: 'a:1', name: 'Kitchen display', kind: NgSpeakerKind.nearby, detail: 'Android'),
    NgSpeaker(id: 'a:2', name: 'Office desktop', kind: NgSpeakerKind.remembered, detail: 'Linux'),
  ],
);

Future<void> _openSpeakers(
  WidgetTester tester,
  FakeSpeakers source, {
  bool golden = false,
  Size canvas = tvCanvas,
}) async {
  await pumpCanvas(
    tester,
    Builder(
      builder: (context) => Scaffold(
        backgroundColor: const Color(0xFF14110F),
        body: Center(
          child: Opacity(
            opacity: 0,
            child: TextButton(
              autofocus: true,
              onPressed: () => showNgSpeakers(context, source: source),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
    canvas: canvas,
    golden: golden,
  );
  await key(tester, LogicalKeyboardKey.select);
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(loadNgFonts);
  setUp(() => NgClock.debugNow = () => DateTime(2026, 12, 10, 21, 0));
  tearDown(() => NgClock.debugNow = null);

  testWidgets('Speakers: the panel lists the places, ticks the chosen one', (tester) async {
    final source = FakeSpeakers(_speakers());
    await _openSpeakers(tester, source, golden: true);
    expect(find.text('Play on'), findsOneWidget);
    expect(find.text('Choose where the music plays'), findsOneWidget);
    for (final n in ['This TV', 'Kitchen display', 'Office desktop', 'Cast to a device', 'Advanced']) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    expect(source.calls, contains('reload'));
    await expectCanvas('mus-07-speakers-1200');
  });

  testWidgets('Speakers: OK moves the music, Advanced and Cast stay reachable, Hold forgets after a question', (
    tester,
  ) async {
    final source = FakeSpeakers(_speakers());
    await _openSpeakers(tester, source);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.select);
    expect(source.calls.last, 'choose:a:1');
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.select);
    expect(source.calls.last, 'cast');
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.select);
    expect(source.calls.last, 'advanced');
    // Right on a remembered device asks before forgetting.
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Forget this device?'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('Speakers: with nothing playing the panel says so and rows wait', (tester) async {
    final source = FakeSpeakers(_speakers(canPick: false));
    await _openSpeakers(tester, source);
    expect(find.text('Start some music first, then move it here'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.arrowDown);
    await key(tester, LogicalKeyboardKey.select);
    expect(source.calls.where((c) => c.startsWith('choose')), isEmpty);
  });

  testWidgets('Speakers: the empty-device caption fits at a 1280x720 desktop viewport', (tester) async {
    final source = FakeSpeakers(
      const NgSpeakersSnapshot(
        loading: false,
        speakers: [NgSpeaker(id: 'this', name: 'This device', kind: NgSpeakerKind.thisDevice, chosen: true)],
      ),
    );
    await _openSpeakers(tester, source, canvas: const Size(1280, 720));
    expect(find.text('No devices found on your network'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'the two-line empty-device row must not overflow');
  });

  testWidgets('Speakers: Back closes the panel', (tester) async {
    final source = FakeSpeakers(_speakers());
    await _openSpeakers(tester, source);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Play on'), findsNothing);
  });

  Future<(FakeHistory, FakeHistoryActions)> history(WidgetTester tester, {bool golden = false}) async {
    final source = FakeHistory(_history());
    final actions = FakeHistoryActions();
    await pumpCanvas(
      tester,
      NgHistoryPage(source: source, actions: actions),
      canvas: tvCanvas,
      golden: golden,
    );
    await tester.pump();
    await settleArt(tester);
    return (source, actions);
  }

  testWidgets('History: title, tabs, pills and rows', (tester) async {
    await history(tester, golden: true);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('5 songs'), findsOneWidget);
    for (final n in ['On this TV', 'Everywhere (Tower)', 'Most played', 'Play all again', 'Clear', 'More']) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    expect(find.text('Sky Songs'), findsOneWidget);
    expect(find.textContaining('Example Artist'), findsOneWidget);
    expect(find.textContaining('today, 9:12 AM'), findsOneWidget);
    await expectCanvas('mus-09-history-1200');
  });

  testWidgets('History: OK plays a row, Play all again plays the list, Clear asks first', (tester) async {
    final (source, actions) = await history(tester);
    // Focus lands on the first row.
    await key(tester, LogicalKeyboardKey.select);
    expect(actions.calls, ['play:thisTv:Sky Songs']);
    await key(tester, LogicalKeyboardKey.arrowUp);
    await key(tester, LogicalKeyboardKey.arrowUp);
    await tester.pump();
    final all = find.text('Play all again');
    await tester.tap(all);
    await tester.pump(const Duration(milliseconds: 300));
    expect(actions.calls.last, 'all:5');
    await tester.tap(find.text('Clear'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Clear the history?'), findsOneWidget);
    expect(source.calls, isNot(contains('clear')));
  });

  testWidgets('History: Most played shows the counts; More offers sync', (tester) async {
    final (source, _) = await history(tester);
    await tester.tap(find.text('Most played'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('14 plays'), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Sync with Example Phone'), findsOneWidget);
    await tester.tap(find.text('Sync with Example Phone'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(source.calls, contains('sync'));
  });

  testWidgets('Music home: More > Recently played opens History in place and Back returns', (tester) async {
    final hist = FakeHistory(_history());
    final histActions = FakeHistoryActions();
    await pumpCanvas(
      tester,
      NgMusicHomeScreen(
        source: FakeHomeSource(snapshot(<String>[])),
        actions: FakeHomeActions(),
        history: hist,
        historyActions: histActions,
      ),
      canvas: tvCanvas,
    );
    await tester.pump();
    await tester.tap(find.text('More'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Recently played'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Play all again'), findsOneWidget);
    // Focus opens on the first row, not the tab: OK plays it.
    await key(tester, LogicalKeyboardKey.select);
    expect(histActions.calls, ['play:thisTv:Sky Songs']);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Play all again'), findsNothing);
    expect(find.text('Search Music'), findsOneWidget);
  });
}
