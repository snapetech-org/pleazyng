import 'package:plezy/focus/back_press.dart';
import 'package:plezy/services/settings_service.dart';
import '../../test_helpers/prefs.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/ng/core/player/ng_player_model.dart';
import 'package:plezy/ng/tv/kit/ng_kit_theme.dart' show NgKit;
import 'package:plezy/ng/tv/player/ng_player_osd.dart';

import '../kit/kit_board.dart' show loadNgFonts;
import 'player_fixtures.dart';
import 's3c_board.dart';

NgPlayerState _osdState({
  bool locked = false,
  Duration? position,
  NgSkipOffer? skip,
  String? notice,
  bool playing = true,
  String? summary,
}) {
  final s = avatarState();
  return NgPlayerState(
    title: s.title,
    logoPath: avatarLogo,
    facts: s.facts,
    position: position ?? s.position,
    duration: s.duration,
    playing: playing,
    locked: locked,
    summary: summary,
    chapters: s.chapters,
    versionLabel: s.versionLabel,
    audio: s.audio,
    subtitles: s.subtitles,
    skip: skip,
    notice: notice,
  );
}

Future<(FakePlayerCommands, ValueNotifier<NgPlayerState>)> _pumpOsd(
  WidgetTester tester,
  NgPlayerState initial, {
  Size canvas = boardCanvas,
  bool golden = false,
  bool is24Hour = false,
}) async {
  final commands = FakePlayerCommands();
  final state = ValueNotifier<NgPlayerState>(initial);
  commands.state = state;
  await BoardArt.prepare(tester, [avatarArt, avatarLogo]);
  await pumpCanvas(
    tester,
    Stack(
      fit: StackFit.expand,
      children: [
        playerFrame(avatarArt),
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: is24Hour),
            child: NgPlayerOsd(
              state: state,
              commands: commands,
              image: (context, path) => Image(image: BoardArt.resolve(path)!, fit: BoxFit.contain),
              now: () => DateTime(2026, 12, 10, 20, 58),
            ),
          ),
        ),
      ],
    ),
    canvas: canvas,
    golden: golden,
  );
  await tester.pump();
  await settleArt(tester);
  await tester.pump();
  return (commands, state);
}

Future<void> _key(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  Duration settle = const Duration(milliseconds: 300),
}) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
  await tester.pump(settle);
}

const _summary =
    'A young man is sent to a faraway moon to take the place of his late brother, and finds that the people '
    'he was sent to study have far more to teach him than he ever expected to learn from them.';

void main() {
  setUpAll(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await loadNgFonts();
  });

  for (final system in [true, false]) {
    testWidgets('locked guests never receive a skip control, system=$system', (tester) async {
      final (commands, _) = await _pumpOsd(
        tester,
        _osdState(
          locked: true,
          position: const Duration(minutes: 1),
          skip: const NgSkipOffer(
            kind: NgSkipKind.intro,
            end: Duration(minutes: 2),
            shownFrom: Duration(seconds: 50),
            shownUntil: Duration(minutes: 1, seconds: 50),
          ),
        ),
      );
      expect(find.text(NgPlayerStrings.skipIntro), findsNothing);
      expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('ng-player-skip'));
      if (system) {
        expect(SystemBackIntent.dispatch(), true);
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape);
      }
      await tester.pump();
      expect(commands.calls, ['exit']);
    });
    testWidgets('Back declines a focused skip before leaving playback, system=$system', (tester) async {
      final (commands, _) = await _pumpOsd(
        tester,
        _osdState(
          position: const Duration(minutes: 1),
          skip: const NgSkipOffer(
            kind: NgSkipKind.intro,
            end: Duration(minutes: 2),
            shownFrom: Duration(seconds: 50),
            shownUntil: Duration(minutes: 1, seconds: 50),
          ),
        ),
      );
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'ng-player-skip');
      Future<void> back() async {
        if (system) {
          expect(SystemBackIntent.dispatch(), true);
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.escape);
        }
        await tester.pump();
      }

      await back();
      expect(commands.calls, isEmpty);
      await back();
      expect(commands.calls, ['exit']);
    });
  }
  testWidgets('display settings hide the finish time and timeline marks', (tester) async {
    resetSharedPreferencesForTest();
    final service = await SettingsService.getInstance();
    await service.write(SettingsService.showFinishTime, false);
    await service.write(SettingsService.showChapterMarkersOnTimeline, false);
    await _pumpOsd(tester, _osdState());
    await _key(tester, LogicalKeyboardKey.select);
    expect(find.textContaining('Ends'), findsNothing);
    expect(
      tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<NgTimelinePainter>()
          .single
          .marks,
      isEmpty,
    );
  });

  group('player overlay goldens', () {
    for (final (canvas, suffix) in [(boardCanvas, ''), (tvCanvas, '-1200')]) {
      testWidgets('player-osd$suffix', (tester) async {
        await _pumpOsd(tester, _osdState(), canvas: canvas, golden: true);
        await _key(tester, LogicalKeyboardKey.select);
        await expectCanvas('s3c-player-osd$suffix');
      });

      testWidgets('player-seek$suffix', (tester) async {
        await _pumpOsd(tester, _osdState(), canvas: canvas, golden: true);
        for (var i = 0; i < 3; i++) {
          await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 100));
        }
        await expectCanvas('s3c-player-seek$suffix');
      });

      testWidgets('player-skip$suffix', (tester) async {
        await _pumpOsd(
          tester,
          _osdState(
            position: const Duration(minutes: 1, seconds: 12),
            skip: const NgSkipOffer(
              kind: NgSkipKind.intro,
              end: Duration(minutes: 2, seconds: 30),
              shownFrom: Duration(seconds: 50),
              shownUntil: Duration(minutes: 1, seconds: 50),
            ),
          ),
          canvas: canvas,
          golden: true,
        );
        await expectCanvas('s3c-player-skip$suffix');
      });

      testWidgets('player-pause$suffix', (tester) async {
        await _pumpOsd(tester, _osdState(playing: false, summary: _summary), canvas: canvas, golden: true);
        await expectCanvas('s3c-player-pause$suffix');
      });

      testWidgets('player-pause-controls$suffix', (tester) async {
        await _pumpOsd(tester, _osdState(playing: false, summary: _summary), canvas: canvas, golden: true);
        await _key(tester, LogicalKeyboardKey.arrowDown);
        await expectCanvas('s3c-player-pause-controls$suffix');
      });

      testWidgets('player-feedback$suffix', (tester) async {
        await _pumpOsd(tester, _osdState(notice: 'Weak connection'), canvas: canvas, golden: true);
        await _key(tester, LogicalKeyboardKey.mediaPlayPause, settle: const Duration(milliseconds: 200));
        await expectCanvas('s3c-player-feedback$suffix');
      });
    }
  });

  group('player overlay behaviour', () {
    testWidgets('S5 transport: quiet rounded rectangles in a row 7.5 apart, none overlapping', (tester) async {
      await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.select);
      Rect at(String key) => tester.getRect(find.byKey(ValueKey(key)));
      final back = at('back10'), play = at('play'), fwd = at('forward30');
      // The test canvas may be drawn at a scale; compare in layout units.
      final k = play.height / NgPlayerLayout.playSize;
      expect(play.width / k, closeTo(NgPlayerLayout.playWidth, 0.01));
      expect(back.width / k, closeTo(NgPlayerLayout.transportWidth, 0.01));
      expect(back.height / k, closeTo(NgPlayerLayout.transport, 0.01));
      expect((play.left - back.right) / k, closeTo(NgPlayerLayout.transportGap, 0.01));
      expect((fwd.left - play.right) / k, closeTo(NgPlayerLayout.transportGap, 0.01));
      for (final key in ['previous', 'next', 'stop']) {
        final found = find.byKey(ValueKey(key));
        if (found.evaluate().isEmpty) continue;
        final r = tester.getRect(found);
        for (final other in [back, play, fwd]) {
          expect(r.overlaps(other), isFalse, reason: '$key must not overlap its neighbours');
        }
      }
    });

    testWidgets('OK shows the controls with Play focused; OK again plays', (tester) async {
      final (commands, _) = await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.select);
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsOneWidget);
      expect(focusLabel(), 'ng-player-play');
      await _key(tester, LogicalKeyboardKey.select);
      expect(commands.calls, contains('playPause'));
    });

    testWidgets('the times and the Ends line are 15% larger (13.2 and 12 dp)', (tester) async {
      await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.select);
      Finder sized(double size) => find.byWidgetPredicate((w) => w is Text && w.style?.fontSize == size);
      // Position, remaining and the clock.
      expect(sized(13.2), findsAtLeastNWidgets(3));
      expect(sized(12), findsAtLeastNWidgets(1), reason: 'the Ends line');
    });

    testWidgets('Left on visible controls walks focus to the first button, holds there, and never seeks or hides', (
      tester,
    ) async {
      final (commands, _) = await _pumpOsd(tester, _osdState());
      String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;
      await _key(tester, LogicalKeyboardKey.select);
      expect(focusLabel(), 'ng-player-play');
      final seen = <String?>[];
      for (var i = 0; i < 7; i++) {
        await _key(tester, LogicalKeyboardKey.arrowLeft, settle: const Duration(milliseconds: 100));
        seen.add(focusLabel());
        expect(
          find.text(NgPlayerStrings.audioAndSubtitles),
          findsOneWidget,
          reason: 'controls still up after Left #$i',
        );
      }
      expect(seen.first, isNot('ng-player-play'), reason: 'the first Left moved focus');
      expect(seen.last, 'ng-player-tracks', reason: 'the walk ends on Audio & subtitles and holds');
      expect(commands.calls.where((c) => c.startsWith('seek')), isEmpty, reason: 'Left on a control never seeks');
      // Right walks back.
      await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 100));
      expect(focusLabel(), isNot('ng-player-tracks'));
    });

    testWidgets('Left x5 from Pause with 1 s between presses keeps the controls up', (tester) async {
      await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.select);
      for (var i = 0; i < 5; i++) {
        await _key(tester, LogicalKeyboardKey.arrowLeft, settle: const Duration(milliseconds: 1200));
      }
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsOneWidget);
    });

    testWidgets('the controls hide after 5 s without a key', (tester) async {
      await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.select);
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsNothing);
    });

    testWidgets('after the controls auto-hide, the first key brings them back on the control that had focus', (
      tester,
    ) async {
      await _pumpOsd(tester, _osdState());
      String? focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;
      await _key(tester, LogicalKeyboardKey.select);
      expect(focusLabel(), 'ng-player-play');
      // Right to the Episodes button, then leave the remote alone until the controls hide.
      var guard = 0;
      while (focusLabel() != 'ng-player-chapters' && guard++ < 12) {
        await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 100));
      }
      expect(focusLabel(), 'ng-player-chapters');
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsNothing, reason: 'auto-hidden');

      // Down (or OK) wakes the controls, and focus is where it was, not on Pause.
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsOneWidget);
      expect(focusLabel(), 'ng-player-chapters', reason: 'the last focused control, not Pause');
      // And Right goes on to More from there.
      await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 100));
      expect(focusLabel(), 'ng-player-more');
    });

    testWidgets('Right twice while hidden, then OK, seeks 20 s ahead', (tester) async {
      final (commands, state) = await _pumpOsd(tester, _osdState());
      final from = state.value.position;
      await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 100));
      await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 100));
      await _key(tester, LogicalKeyboardKey.select);
      expect(commands.calls, contains('seekTo ${(from + const Duration(seconds: 20)).inSeconds}'));
    });

    NgTimelinePainter painter(WidgetTester tester) => tester
        .widgetList<CustomPaint>(
          find.descendant(of: find.byKey(const ValueKey('timeline')), matching: find.byType(CustomPaint)),
        )
        .map((paint) => paint.painter)
        .whereType<NgTimelinePainter>()
        .single;
    double lineOpacity(WidgetTester tester) => tester
        .widget<Opacity>(
          find.ancestor(of: find.byKey(const ValueKey('timeline')), matching: find.byType(Opacity)).first,
        )
        .opacity;

    testWidgets('a seek from hidden shows the line where the controls show theirs', (tester) async {
      await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.arrowDown);
      await _key(tester, LogicalKeyboardKey.arrowUp);
      await tester.pump(const Duration(milliseconds: 200));
      final controls = tester.getRect(find.byKey(const ValueKey('timeline')));
      final focused = painter(tester);
      expect(focused.ring, isTrue, reason: 'Up from the buttons focuses the line');
      await _key(tester, LogicalKeyboardKey.escape);
      expect(find.byKey(const ValueKey('timeline')), findsNothing);

      await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 200));
      expect(tester.getRect(find.byKey(const ValueKey('timeline'))), controls);
      final seeking = painter(tester);
      expect(
        (seeking.lineHeight, seeking.knob, seeking.ring, seeking.accent),
        (focused.lineHeight, focused.knob, focused.ring, focused.accent),
      );
    });

    testWidgets('the line stays solid from the controls into a seek and back', (tester) async {
      await _pumpOsd(tester, _osdState());
      NgKit.debugFreezeMotion = false;
      await _key(tester, LogicalKeyboardKey.arrowDown);
      await _key(tester, LogicalKeyboardKey.arrowUp);
      await tester.pump(const Duration(milliseconds: 200));
      expect(lineOpacity(tester), 1);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      // Into the seek, through its commit 600 ms later, and back onto the controls.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(lineOpacity(tester), 1, reason: 'frame $i');
      }
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'ng-player-timeline');
      // The controls still fade out with their line afterwards.
      await _key(tester, LogicalKeyboardKey.escape, settle: const Duration(milliseconds: 60));
      expect(lineOpacity(tester), lessThan(1));
    });

    testWidgets('the knob glides to a seek step instead of jumping', (tester) async {
      final (_, state) = await _pumpOsd(tester, _osdState());
      NgKit.debugFreezeMotion = false;
      final total = state.value.duration.inMilliseconds;
      await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 200));
      final first = painter(tester).played;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final end = first + 10000 / total;
      expect(painter(tester).played, allOf(greaterThan(first), lessThan(end)));
      await tester.pump(const Duration(milliseconds: 80));
      expect(painter(tester).played, moreOrLessEquals(end, epsilon: 1e-9));
    });

    testWidgets('Back while seeking returns without seeking', (tester) async {
      final (commands, _) = await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.arrowRight, settle: const Duration(milliseconds: 100));
      await _key(tester, LogicalKeyboardKey.escape);
      await tester.pump(const Duration(seconds: 2));
      expect(commands.calls.where((c) => c.startsWith('seekTo')), isEmpty);
      expect(commands.calls, isNot(contains('exit')));
    });

    testWidgets('Back while hidden leaves the player', (tester) async {
      final (commands, _) = await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.escape);
      expect(commands.calls, contains('exit'));
    });

    testWidgets('the skip pill takes focus; OK skips', (tester) async {
      final (commands, _) = await _pumpOsd(
        tester,
        _osdState(
          position: const Duration(minutes: 1),
          skip: const NgSkipOffer(
            kind: NgSkipKind.intro,
            end: Duration(minutes: 2),
            shownFrom: Duration(seconds: 50),
            shownUntil: Duration(minutes: 1, seconds: 50),
          ),
        ),
      );
      expect(find.text(NgPlayerStrings.skipIntro), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.select);
      expect(commands.calls, contains('skip'));
    });

    testWidgets('Ends at follows the 12 / 24 hour setting', (tester) async {
      await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.select);
      // 20:58 now, 1:29:20 left.
      expect(find.text('Ends 10:27 PM'), findsOneWidget);
      expect(find.text('8:58 PM'), findsOneWidget);
    });

    testWidgets('Ends at in 24 hour mode has no AM or PM', (tester) async {
      await _pumpOsd(tester, _osdState(), is24Hour: true);
      await _key(tester, LogicalKeyboardKey.select);
      expect(find.text('Ends 22:27'), findsOneWidget);
      expect(find.text('20:58'), findsOneWidget);
    });

    testWidgets('Back order: controls hide first, then the player is left', (tester) async {
      final (commands, _) = await _pumpOsd(tester, _osdState());
      await _key(tester, LogicalKeyboardKey.select);
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsNothing);
      expect(commands.calls, isNot(contains('exit')));
      await _key(tester, LogicalKeyboardKey.escape);
      expect(commands.calls, contains('exit'));
    });

    testWidgets('Back while paused hides the controls and stays paused', (tester) async {
      final (commands, _) = await _pumpOsd(tester, _osdState(playing: false, summary: _summary));
      await _key(tester, LogicalKeyboardKey.arrowDown);
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsNothing);
      expect(commands.calls, isNot(contains('exit')));
      expect(commands.calls, isNot(contains('playPause')));
    });

    testWidgets('paused: the controls stay 10 s, not 5', (tester) async {
      await _pumpOsd(tester, _osdState(playing: false));
      await _key(tester, LogicalKeyboardKey.select);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(NgPlayerStrings.audioAndSubtitles), findsNothing);
    });

    testWidgets('paused: scrim with the title and a two-line synopsis; playing: none', (tester) async {
      final (_, state) = await _pumpOsd(tester, _osdState(playing: false, summary: _summary));
      final summary = find.byKey(const ValueKey('pause-summary'));
      expect(
        tester.widget<AnimatedOpacity>(find.ancestor(of: summary, matching: find.byType(AnimatedOpacity))).opacity,
        1,
      );
      expect(tester.widget<Text>(find.descendant(of: summary, matching: find.byType(Text))).maxLines, 2);
      state.value = state.value.copyWith(playing: true);
      await tester.pump();
      expect(
        tester.widget<AnimatedOpacity>(find.ancestor(of: summary, matching: find.byType(AnimatedOpacity))).opacity,
        0,
      );
    });

    testWidgets('no pause panel behind the app Play next prompt', (tester) async {
      final s = _osdState(playing: false, summary: _summary);
      final prompted = NgPlayerState(
        title: s.title,
        facts: s.facts,
        position: s.position,
        duration: s.duration,
        summary: _summary,
        promptOpen: true,
      );
      await _pumpOsd(tester, prompted);
      final summary = find.byKey(const ValueKey('pause-summary'));
      expect(
        tester.widget<AnimatedOpacity>(find.ancestor(of: summary, matching: find.byType(AnimatedOpacity))).opacity,
        0,
      );
    });

    group('skip pill fade', () {
      const offer = NgSkipOffer(
        kind: NgSkipKind.intro,
        end: Duration(minutes: 2),
        shownFrom: Duration(seconds: 50),
        shownUntil: Duration(minutes: 1, seconds: 50),
      );
      double pillOpacity(WidgetTester tester) => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: find.text(NgPlayerStrings.skipIntro), matching: find.byType(AnimatedOpacity)).first,
          )
          .opacity;

      testWidgets('fades after 6 s and leaves the focus order; a D-pad press brings it back', (tester) async {
        final (commands, _) = await _pumpOsd(tester, _osdState(position: const Duration(minutes: 1), skip: offer));
        expect(pillOpacity(tester), 1);
        expect(focusLabel(), 'ng-player-skip');
        await tester.pump(const Duration(seconds: 5));
        expect(pillOpacity(tester), 1);
        await tester.pump(const Duration(seconds: 2));
        expect(pillOpacity(tester), 0);
        expect(focusLabel(), isNot('ng-player-skip'));
        await _key(tester, LogicalKeyboardKey.arrowUp);
        expect(pillOpacity(tester), 1);
        // Up took focus to the pill again; OK skips.
        await _key(tester, LogicalKeyboardKey.arrowUp);
        await _key(tester, LogicalKeyboardKey.select);
        expect(commands.calls, contains('skip'));
      });

      testWidgets('the pill returns again after the next offer starts', (tester) async {
        final (_, state) = await _pumpOsd(tester, _osdState(position: const Duration(minutes: 1), skip: offer));
        await tester.pump(const Duration(seconds: 7));
        expect(pillOpacity(tester), 0);
        state.value = state.value.copyWith(position: const Duration(minutes: 3), clearSkip: true);
        await tester.pump();
        state.value = state.value.copyWith(position: const Duration(minutes: 1), skip: offer);
        await tester.pump();
        expect(pillOpacity(tester), 1);
      });
    });

    test('finish time follows playback rate', () {
      final now = DateTime(2026, 12, 10, 20);
      for (final pair in {0.5: '22:00', 1.0: '21:00', 1.5: '20:40', 2.0: '20:30', 0.0: '21:00'}.entries) {
        expect(ngPlayerEnds(now, const Duration(hours: 1), rate: pair.key, is24Hour: true), 'Ends ${pair.value}');
      }
    });
    test('ngPlayerEnds in both clocks', () {
      final now = DateTime(2026, 12, 10, 20, 58);
      const left = Duration(hours: 1, minutes: 29, seconds: 20);
      expect(ngPlayerEnds(now, left), 'Ends 10:27 PM');
      expect(ngPlayerEnds(now, left, is24Hour: true), 'Ends 22:27');
      expect(ngPlayerEnds(DateTime(2026, 12, 10, 0, 5), const Duration(minutes: 3), is24Hour: true), 'Ends 00:08');
      expect(ngPlayerEnds(DateTime(2026, 12, 10, 0, 5), const Duration(minutes: 3)), 'Ends 12:08 AM');
    });
  });
}
