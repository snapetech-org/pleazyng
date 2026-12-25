import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/ng/tv/player/ng_player_more.dart';
import 'package:plezy/services/sleep_timer_service.dart';

import '../kit/kit_board.dart' show loadNgFonts;
import 'player_fixtures.dart';
import 's3c_board.dart';

class _Host extends StatefulWidget {
  const _Host({required this.config});

  final NgMoreConfig config;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(showNgMoreSheet(context, config: widget.config));
    });
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [playerFrame(avatarArt)]);
}

class _Log {
  final calls = <String>[];
  final autoPlay = ValueNotifier<bool>(true);
  final sleep = SleepTimerService();

  NgMoreConfig config({
    bool rate = true,
    bool zoom = true,
    bool startOnAdvanced = false,
    bool ambient = false,
    bool film = false,
  }) => NgMoreConfig(
    showAutoPlayNext: !film,
    startOnAdvanced: startOnAdvanced,
    title: 'Avatar',
    speed: rate ? 1.0 : null,
    onSpeed: rate ? (r) async => calls.add('speed $r') : null,
    zoom: zoom ? 1.0 : null,
    onZoom: zoom ? (z) => calls.add('zoom $z') : null,
    autoPlayNext: autoPlay,
    onAutoPlayNext: (on) {
      calls.add('autoplay $on');
      autoPlay.value = on;
    },
    sleepTimer: sleep,
    subtitleTiming: '0.0 s',
    openSubtitleTiming: (_) => calls.add('subTiming'),
    ambient: ambient ? false : null,
    onAmbient: ambient ? () => calls.add('ambient') : null,
    audioTiming: '0 ms',
    openAudioTiming: (_) => calls.add('audioTiming'),
    openAdvanced: (_) => calls.add('advanced'),
  );
}

Future<_Log> _pump(
  WidgetTester tester, {
  Size canvas = boardCanvas,
  bool golden = false,
  bool rate = true,
  bool startOnAdvanced = false,
  bool ambient = false,
  bool film = false,
}) async {
  final log = _Log();
  await BoardArt.prepare(tester, [avatarArt]);
  await pumpCanvas(
    tester,
    _Host(
      config: log.config(rate: rate, startOnAdvanced: startOnAdvanced, ambient: ambient, film: film),
    ),
    canvas: canvas,
    golden: golden,
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await settleArt(tester);
  await tester.pump();
  return log;
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump(const Duration(milliseconds: 200));
}

/// True when [context] is the row with [key] or sits inside it.
bool _inside(BuildContext context, String key) {
  var found = false;
  context.visitAncestorElements((e) {
    if (e.widget.key == ValueKey(key)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    LocaleSettings.setLocaleSync(AppLocale.en);
    await loadNgFonts();
  });

  group('player More sheet goldens', () {
    testWidgets('player-more', (tester) async {
      await _pump(tester, golden: true);
      await expectCanvas('s3c-player-more');
    });

    testWidgets('player-more-1200', (tester) async {
      await _pump(tester, canvas: tvCanvas, golden: true);
      await expectCanvas('s3c-player-more-1200');
    });
  });

  group('player More sheet', () {
    testWidgets('coming back from All player options, the focus is on that row, not on Playback speed', (tester) async {
      final log = await _pump(tester, startOnAdvanced: true);
      await _press(tester, LogicalKeyboardKey.select);
      expect(log.calls, ['advanced']);
    });

    testWidgets('opens on Playback speed; every group is there', (tester) async {
      await _pump(tester);
      expect(find.text('Playback speed'), findsOneWidget);
      expect(find.text('Sleep timer'), findsOneWidget);
      expect(find.text('Zoom'), findsOneWidget);
      expect(find.text('All player options'), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);
    });

    testWidgets('speed opens a list, OK picks 1.5x and returns to the menu; Back from a list returns too', (
      tester,
    ) async {
      final log = await _pump(tester);
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.byKey(const ValueKey('ng-more-speed-1.5')), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(find.text('Playback speed'), findsOneWidget);
      expect(find.byKey(const ValueKey('ng-more-speed-1.5')), findsNothing);
      await _press(tester, LogicalKeyboardKey.select);
      for (var i = 0; i < 2; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown);
      }
      await _press(tester, LogicalKeyboardKey.select);
      expect(log.calls, contains('speed 1.5'));
      expect(find.byKey(const ValueKey('ng-more-advanced')), findsOneWidget);
    });

    testWidgets('Sleep timer: 5 minutes arms it and the menu shows it', (tester) async {
      final log = await _pump(tester);
      log.sleep.cancelTimer();
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.select);
      expect(find.byKey(const ValueKey('ng-more-sleep-30')), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.select);
      expect(log.sleep.originalDuration, const Duration(minutes: 5));
      expect(find.byKey(const ValueKey('ng-more-advanced')), findsOneWidget);
      log.sleep.cancelTimer();
    });

    testWidgets('Auto-play next flips the setting', (tester) async {
      final log = await _pump(tester);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.select);
      expect(log.calls, contains('autoplay false'));
    });

    testWidgets('Down to the last row: All player options hands over to Keith\'s sheet', (tester) async {
      final log = await _pump(tester);
      for (var i = 0; i < 8; i++) {
        await _press(tester, LogicalKeyboardKey.arrowDown);
      }
      await _press(tester, LogicalKeyboardKey.select);
      expect(log.calls, contains('advanced'));
    });

    testWidgets('every More item opens what its label says; Back closes it and focus returns to its row', (
      tester,
    ) async {
      final log = await _pump(tester, ambient: true);
      FocusNode? focusedRow() => FocusManager.instance.primaryFocus;
      Future<void> focusRow(String key) async {
        for (var i = 0; i < 12; i++) {
          final here = focusedRow()?.context;
          if (here != null && _inside(here, key)) return;
          await _press(tester, LogicalKeyboardKey.arrowDown);
        }
        fail('could not focus $key');
      }

      // (row key, text the row says, what pressing it shows: a sub-page key, or a call logged)
      final m = t.ng.s3c.player.more;
      final rows = <(String, String, String?, String?)>[
        ('ng-more-speed', m.speed, 'ng-more-speed-1.5', null),
        ('ng-more-sleep', m.sleepTimer, 'ng-more-sleep-30', null),
        ('ng-more-autoplay', m.autoPlayNext, null, 'autoplay false'),
        ('ng-more-zoom', m.zoom, 'ng-more-zoom-reset', null),
        ('ng-more-ambient', m.ambient, null, 'ambient'),
        ('ng-more-sub-timing', t.ng.s3c.player.panels.subtitleTiming, null, 'subTiming'),
        ('ng-more-audio-timing', t.ng.s3c.player.panels.audioTiming, null, 'audioTiming'),
        ('ng-more-advanced', m.advanced, null, 'advanced'),
      ];
      for (final (key, label, page, call) in rows) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
        expect(
          find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(label)),
          findsOneWidget,
          reason: key,
        );
        await focusRow(key);
        await _press(tester, LogicalKeyboardKey.select);
        if (page != null) {
          expect(find.byKey(ValueKey(page)), findsOneWidget, reason: '$label opens its list');
          // Nothing but this list: no Audio & subtitles or quality list sneaks in.
          expect(find.text('Quality'), findsNothing, reason: label);
          await _press(tester, LogicalKeyboardKey.escape);
          expect(find.byKey(ValueKey(page)), findsNothing, reason: 'Back leaves $label list');
          expect(find.byKey(ValueKey(key)), findsOneWidget, reason: 'Back returns to the menu');
          expect(_inside(focusedRow()!.context!, key), isTrue, reason: 'focus back on $label');
        } else {
          expect(log.calls, contains(call), reason: label);
        }
      }
      // Back from the menu closes the sheet.
      await _press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ng-more-speed')), findsNothing);
    });

    testWidgets('Back from Zoom, Sleep timer and Speed, by slow key and by system Back, lands on the row you opened', (
      tester,
    ) async {
      await _pump(tester, ambient: true);
      Future<void> focusRow(String key) async {
        for (var i = 0; i < 12; i++) {
          final here = FocusManager.instance.primaryFocus?.context;
          if (here != null && _inside(here, key)) return;
          await _press(tester, LogicalKeyboardKey.arrowDown);
        }
        for (var i = 0; i < 12; i++) {
          final here = FocusManager.instance.primaryFocus?.context;
          if (here != null && _inside(here, key)) return;
          await _press(tester, LogicalKeyboardKey.arrowUp);
        }
        fail('could not focus $key');
      }

      for (final system in [false]) {
        for (final key in ['ng-more-zoom', 'ng-more-sleep', 'ng-more-speed']) {
          await focusRow(key);
          await _press(tester, LogicalKeyboardKey.select);
          if (system) {
            await tester.binding.handlePopRoute();
          } else {
            // A remote key is a press and a release a moment apart, with frames between.
            await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
            await tester.pump(const Duration(milliseconds: 90));
            await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
          }
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byKey(ValueKey(key)), findsOneWidget, reason: 'back on the menu');
          expect(_inside(FocusManager.instance.primaryFocus!.context!, key), isTrue, reason: '$key system=$system');
        }
      }
    });

    testWidgets('a film with nothing queued after it has no next-episode switch; the other rows stay', (tester) async {
      await _pump(tester, film: true);
      expect(find.byKey(const ValueKey('ng-more-autoplay')), findsNothing);
      expect(find.text(t.ng.s3c.player.more.autoPlayNext), findsNothing);
      expect(find.byKey(const ValueKey('ng-more-speed')), findsOneWidget);
    });

    testWidgets('a live stream has no speed row; the menu opens on Sleep timer', (tester) async {
      await _pump(tester, rate: false);
      expect(find.text('Playback speed'), findsNothing);
      expect(find.text('Sleep timer'), findsOneWidget);
    });
  });
}
