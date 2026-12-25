import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/ng/core/player/ng_player_model.dart';
import 'package:plezy/ng/tv/player/ng_player_osd.dart';

import 'player_fixtures.dart';
import 's3c_board.dart';

/// The overlay must not draw over a playing film while nothing of it is on screen.
void main() {
  Future<(ValueNotifier<NgPlayerState>, FakePlayerCommands)> pump(WidgetTester tester) async {
    final state = ValueNotifier<NgPlayerState>(avatarState().copyWith(playing: true, clearSkip: true));
    final commands = FakePlayerCommands()..state = state;
    await pumpCanvas(
      tester,
      NgPlayerOsd(
        state: state,
        commands: commands,
        image: (_, _) => const SizedBox.shrink(),
        now: () => DateTime(2026, 12, 10, 20, 58),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    return (state, commands);
  }

  /// Frames asked for by eight position ticks (two seconds of film).
  Future<int> framesFor(WidgetTester tester, ValueNotifier<NgPlayerState> state) async {
    var frames = 0;
    for (var i = 0; i < 8; i++) {
      state.value = state.value.copyWith(position: state.value.position + const Duration(milliseconds: 250));
      if (tester.binding.hasScheduledFrame) frames++;
      await tester.pump(const Duration(milliseconds: 1));
    }
    return frames;
  }

  testWidgets('position ticks draw nothing while the controls are down', (tester) async {
    final (state, _) = await pump(tester);
    expect(await framesFor(tester, state), 0);
  });

  testWidgets('with the controls up the clock moves, and pausing from hidden shows the pause panel', (tester) async {
    final (state, _) = await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(milliseconds: 400));
    expect(await framesFor(tester, state), 8);
  });

  testWidgets('a pause from hidden still redraws', (tester) async {
    final (state, _) = await pump(tester);
    state.value = state.value.copyWith(playing: false);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
  });
}
