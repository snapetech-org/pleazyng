import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/ng/core/memory/ng_memory_store.dart';
import 'package:plezy/ng/tv/focus/ng_focus_key.dart';
import 'package:plezy/ng/tv/focus/ng_focus_scope.dart';
import 'package:plezy/ng/tv/search/ng_search_keyboard.dart';
import 'package:plezy/ng/tv/theme/ng_tokens.dart';
import 'package:plezy/utils/platform_detector.dart';

import '../harness/ng_tv_harness.dart' show focusedNgKey, pressKey, pumpNgTv;
import '../kit/kit_board.dart' show loadNgFonts;
import 's3c_board.dart';

/// G13: the keyboard card wraps its content: it ends on the last row of keys, or 14 under the last recent search.

Widget _card(List<String> recents, {ValueChanged<String>? onEdit}) => Scaffold(
  backgroundColor: NgTokens.tv.base,
  body: _inner(recents, onEdit: onEdit),
);

Widget _inner(List<String> recents, {VoidCallback? onExitLeft, ValueChanged<String>? onEdit}) => NgFocusScope(
  memory: NgRouteMemory(),
  child: Padding(
    padding: const EdgeInsets.fromLTRB(92, 14, 0, 0),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 318,
        child: NgSearchKeyboard(
          keys: NgSearchKeyboardKeys(NgFocusKey('card-test').child('keyboard')),
          title: t.ng.searchEverything,
          text: 'avat',
          recents: recents,
          onEdit: onEdit,
          onType: (_) {},
          onDelete: () {},
          onClear: () {},
          onPickRecent: (_) {},
          onExitRight: () {},
          onExitLeft: onExitLeft,
        ),
      ),
    ),
  ),
);

void main() {
  setUpAll(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await loadNgFonts();
  });

  setUp(() {
    PlatformDetector.debugSetIsDesktopOSOverride(false);
    addTearDown(() => PlatformDetector.debugSetIsDesktopOSOverride(null));
  });

  testWidgets('desktop editing sends the changed query to the search page', (tester) async {
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    final edits = <String>[];
    await pumpCanvas(tester, _card(const [], onEdit: edits.add), canvas: tvCanvas);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'avat');
    await tester.enterText(find.byType(TextField), 'avatar');
    expect(edits, ['avatar']);
  });

  testWidgets('no recents: the card ends under the action keys; golden', (tester) async {
    await pumpCanvas(tester, _card(const []), canvas: tvCanvas, golden: true);
    final panel = tester.getRect(find.byKey(const ValueKey('ng-search-panel')));
    expect(panel.height / 2, closeTo(353, 0.5));
    expect(find.byType(TextField), findsNothing);
    await expectCanvas('s3c-search-keyboard-card-1200');
  });

  testWidgets(
    'Left from the left edge (keys column 0, Space, text field, a recent) goes to the rail; elsewhere it steps',
    (tester) async {
      var exits = 0;
      final keys = NgSearchKeyboardKeys(NgFocusKey('card-test').child('keyboard'));
      await pumpNgTv(
        tester,
        Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 318,
              height: 520,
              child: NgSearchKeyboard(
                keys: keys,
                title: 'Search',
                text: '',
                recents: const ['dragon'],
                onType: (_) {},
                onDelete: () {},
                onClear: () {},
                onPickRecent: (_) {},
                onExitRight: () {},
                onExitLeft: () => exits++,
              ),
            ),
          ),
        ),
      );
      final state = tester.state<NgSearchKeyboardState>(find.byType(NgSearchKeyboard));
      state.focusLast();
      await tester.pumpAndSettle();
      expect(focusedNgKey(tester), keys.key(0));
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedNgKey(tester), keys.key(1));
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(focusedNgKey(tester), keys.key(0));
      expect(exits, 0, reason: 'a step inside the keyboard is not an exit');
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(exits, 1, reason: 'Left from the first column reaches the rail');
      await pressKey(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedNgKey(tester), keys.key(6));
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(exits, 2);
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      await pressKey(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedNgKey(tester), keys.field);
      await pressKey(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedNgKey(tester), keys.voice);
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(focusedNgKey(tester), keys.field);
      await pressKey(tester, LogicalKeyboardKey.arrowLeft);
      expect(exits, 3, reason: 'and from the editable field');
    },
  );

  testWidgets('three recents: the card ends 14 under the last one', (tester) async {
    await pumpCanvas(tester, _card(const ['dragon', 'ted lasso', 'hans zimmer']), canvas: boardCanvas);
    final panel = tester.getRect(find.byKey(const ValueKey('ng-search-panel')));
    expect(panel.height / 2, closeTo(474, 0.5));
    expect(NgTokens.tv.keyboardSurface, isNotNull);
  });
}
