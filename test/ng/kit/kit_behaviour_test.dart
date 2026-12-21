import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/ng/tv/kit/ng_buttons.dart';
import 'package:plezy/ng/tv/kit/ng_kit_theme.dart';
import 'package:plezy/ng/tv/kit/ng_overlays.dart';
import 'package:plezy/ng/tv/kit/ng_rows.dart';
import 'package:plezy/ng/tv/kit/ng_side_drawer.dart';
import 'package:plezy/ng/tv/kit/ng_text_input.dart';
import 'package:plezy/ng/tv/kit/ng_transient.dart';
import 'package:plezy/ng/tv/kit/ng_value_dialogs.dart';
import 'package:provider/provider.dart';

import '../harness/ng_tv_harness.dart';
import 'kit_board.dart' show loadNgFonts;

Future<void> _tap(WidgetTester tester, LogicalKeyboardKey key, {Duration hold = Duration.zero}) async {
  await tester.sendKeyDownEvent(key);
  await tester.pump(hold);
  await tester.sendKeyUpEvent(key);
  await tester.pump();
}

void main() {
  setUpAll(loadNgFonts);
  setUp(() => NgKit.debugFreezeMotion = true);
  tearDown(() => NgKit.debugFreezeMotion = false);

  testWidgets('a pill fires on OK release, and Hold OK runs the long press instead', (tester) async {
    var pressed = 0, held = 0;
    await pumpNgTv(
      tester,
      NgPill(label: 'Play', autofocus: true, onPressed: () => pressed++, onLongPress: () => held++),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(pressed, 0, reason: 'nothing fires on key down');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(milliseconds: 100));
    expect(pressed, 1);
    await _tap(tester, LogicalKeyboardKey.select, hold: const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));
    expect(held, 1);
    expect(pressed, 1, reason: 'a hold does not also press');
  });

  testWidgets('a disabled pill never fires', (tester) async {
    var pressed = 0;
    await pumpNgTv(tester, NgPill(label: 'Play', enabled: false, onPressed: () => pressed++));
    await tester.tap(find.text('Play'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(pressed, 0);
  });

  testWidgets('a row opens its menu on Right as well as on Hold OK', (tester) async {
    var menus = 0;
    await pumpNgTv(tester, NgRow(label: 'Movies', autofocus: true, onPressed: () {}, onMenu: () => menus++));
    await tester.pump();
    await _tap(tester, LogicalKeyboardKey.arrowRight);
    expect(menus, 1);
    await _tap(tester, LogicalKeyboardKey.select, hold: const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));
    expect(menus, 2);
  });

  testWidgets('an adjust row: OK enters, Left / Right step live, Back restores the entry value', (tester) async {
    var value = 4;
    await pumpNgTv(
      tester,
      StatefulBuilder(
        builder: (context, setState) => NgAdjustRow(
          label: 'Skip forward',
          index: value,
          count: 10,
          autofocus: true,
          onChanged: (v) => setState(() => value = v),
          endBuilder: (context, i, adjusting) => NgRowEnd.custom(NgStepperView(value: '$i', adjusting: adjusting)),
        ),
      ),
    );
    await tester.pump();
    await _tap(tester, LogicalKeyboardKey.arrowRight);
    expect(value, 4, reason: 'Right does nothing until OK starts adjusting');
    await _tap(tester, LogicalKeyboardKey.select);
    await _tap(tester, LogicalKeyboardKey.arrowRight);
    await _tap(tester, LogicalKeyboardKey.arrowRight);
    expect(value, 6);
    await _tap(tester, LogicalKeyboardKey.escape);
    expect(value, 4, reason: 'Back undoes the change');
    await _tap(tester, LogicalKeyboardKey.select);
    await _tap(tester, LogicalKeyboardKey.arrowLeft);
    await _tap(tester, LogicalKeyboardKey.select);
    expect(value, 3, reason: 'OK keeps it');
  });

  testWidgets('the form keyboard types the ringed key and Back closes it, keeping the text', (tester) async {
    final controller = TextEditingController(text: 'tower');
    addTearDown(controller.dispose);
    var closed = 0, done = 0;
    await pumpNgTv(
      tester,
      NgFormKeyboard(controller: controller, initialKey: 'c', onDone: () => done++, onClose: () => closed++),
    );
    await tester.pump();
    await _tap(tester, LogicalKeyboardKey.select);
    expect(controller.text, 'towerc');
    await _tap(tester, LogicalKeyboardKey.arrowRight);
    await _tap(tester, LogicalKeyboardKey.select);
    expect(controller.text, 'towercv');
    await _tap(tester, LogicalKeyboardKey.escape);
    expect(closed, 1);
    expect(controller.text, 'towercv');
    expect(done, 0);
  });

  testWidgets('the PIN pad reports digits from the ring and from number keys', (tester) async {
    final digits = <String>[];
    var deletes = 0;
    await pumpNgTv(tester, NgPinPad(onDigit: digits.add, onDelete: () => deletes++));
    await tester.pump();
    await _tap(tester, LogicalKeyboardKey.select);
    await _tap(tester, LogicalKeyboardKey.arrowUp);
    await _tap(tester, LogicalKeyboardKey.select);
    await _tap(tester, LogicalKeyboardKey.digit7);
    expect(digits, ['5', '2', '7']);
  });

  testWidgets('a kit overlay closes on Back and returns null', (tester) async {
    late BuildContext ctx;
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) {
          ctx = context;
          return const SizedBox();
        },
      ),
    );
    Object? result = 'open';
    var done = false;
    unawaited(
      showNgOverlay<String>(
        ctx,
        builder: (context) => const NgCentered(child: NgDialogCard(title: 'Exit?')),
      ).then((v) {
        result = v;
        done = true;
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Exit?'), findsOneWidget);
    await _tap(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(result, isNull);
    expect(find.text('Exit?'), findsNothing);
  });

  testWidgets('a side drawer keeps providers scoped above the nearest navigator', (tester) async {
    late BuildContext context;
    await pumpNgTv(
      tester,
      Provider<String>.value(
        value: 'profile scope',
        child: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => Builder(
              builder: (pageContext) {
                context = pageContext;
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    final pending = ngSideDrawer<void>(context, (drawerContext) => Text(drawerContext.read<String>()));
    expect(pending, isNotNull);
    unawaited(pending!);
    await tester.pumpAndSettle();
    expect(find.text('profile scope'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a value dialog steps with the arrows, OK saves and Back cancels', (tester) async {
    late BuildContext ctx;
    await pumpNgTv(
      tester,
      Builder(
        builder: (context) {
          ctx = context;
          return const SizedBox();
        },
      ),
    );
    Future<int?> open() => showNgValueDialog<int>(
      ctx,
      title: 'Skip forward',
      initial: 30,
      step: (v, d) => (v + d * 5).clamp(5, 120),
      builder: (context, v) => NgNumberValueView(value: '$v', unit: 'seconds'),
    );
    int? saved;
    unawaited(open().then((v) => saved = v));
    await tester.pumpAndSettle();
    await _tap(tester, LogicalKeyboardKey.arrowRight);
    await _tap(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('40'), findsOneWidget);
    await _tap(tester, LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(saved, 40);
    int? cancelled = -1;
    unawaited(open().then((v) => cancelled = v));
    await tester.pumpAndSettle();
    await _tap(tester, LogicalKeyboardKey.arrowLeft);
    await _tap(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(cancelled, isNull);
  });

  testWidgets('a snackbar ignores OK for 400 ms, then runs its action and gives focus back', (tester) async {
    final opener = FocusNode(debugLabel: 'opener');
    addTearDown(opener.dispose);
    var undone = 0;
    late BuildContext ctx;
    await pumpNgTv(
      tester,
      NgToastHost(
        child: Builder(
          builder: (context) {
            ctx = context;
            return Focus(focusNode: opener, autofocus: true, child: const SizedBox(width: 10, height: 10));
          },
        ),
      ),
    );
    await tester.pump();
    expect(opener.hasFocus, isTrue);
    showNgToast(ctx, NgToast('Removed', action: 'Undo', onAction: () => undone++));
    await tester.pump();
    await tester.pump();
    expect(opener.hasFocus, isFalse, reason: 'the action takes focus');
    await _tap(tester, LogicalKeyboardKey.select);
    expect(undone, 0, reason: 'too soon');
    await tester.pump(const Duration(milliseconds: 450));
    await _tap(tester, LogicalKeyboardKey.select);
    expect(undone, 1);
    expect(find.text('Removed'), findsNothing);
    expect(opener.hasFocus, isTrue);
  });

  testWidgets('a toast times out after 4 s and never takes focus', (tester) async {
    final opener = FocusNode(debugLabel: 'opener');
    addTearDown(opener.dispose);
    late BuildContext ctx;
    await pumpNgTv(
      tester,
      NgToastHost(
        child: Builder(
          builder: (context) {
            ctx = context;
            return Focus(focusNode: opener, autofocus: true, child: const SizedBox(width: 10, height: 10));
          },
        ),
      ),
    );
    await tester.pump();
    showNgToast(ctx, const NgToast('Added to watchlist', icon: 'check', kind: NgToastKind.done));
    await tester.pump();
    expect(find.text('Added to watchlist'), findsOneWidget);
    expect(opener.hasFocus, isTrue);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('Added to watchlist'), findsNothing);
  });

  testWidgets('a toast can be held for its own time (the press Back again to exit window)', (tester) async {
    late BuildContext ctx;
    await pumpNgTv(
      tester,
      NgToastHost(
        child: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox(width: 10, height: 10);
          },
        ),
      ),
    );
    await tester.pump();
    showNgToast(ctx, const NgToast('Press back again to exit', holdFor: Duration(seconds: 3)));
    await tester.pump();
    expect(find.text('Press back again to exit'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2900));
    expect(find.text('Press back again to exit'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('Press back again to exit'), findsNothing);
  });
}
