import 'dart:ui' show SemanticsAction;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/discovery/discovery_controls.dart';
import 'package:plezy/screens/discovery/discovery_deck_view.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/utils/platform_detector.dart';

Widget app(
  Widget child, {
  TargetPlatform platform = TargetPlatform.linux,
  TextDirection direction = TextDirection.ltr,
  double scale = 1,
  bool accessible = false,
  bool reduced = false,
}) => TranslationProvider(
  child: InputModeTracker(
    child: MaterialApp(
      theme: monoTheme(MonoPalette.dark).copyWith(platform: platform),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            accessibleNavigation: accessible,
            disableAnimations: reduced,
          ),
          child: Directionality(
            textDirection: direction,
            child: Scaffold(
              appBar: AppBar(title: const Text('Find your next')),
              body: child,
            ),
          ),
        ),
      ),
    ),
  ),
);

Widget deck({
  String choiceId = 'one',
  VoidCallback? onSave,
  VoidCallback? onSkip,
  VoidCallback? onOpen,
  VoidCallback? onDetails,
  String? feedback,
}) => DiscoveryDeckView(
  choiceId: choiceId,
  title: List.filled(5, 'A long title that can wrap over many lines ').join(),
  subtitle: List.filled(100, 'Subtitle ').join(),
  facts: 'Movie · 120 minutes',
  summary: List.filled(2000, 'Synopsis ').join(),
  artwork: const ColoredBox(color: Colors.indigo),
  artworkAspectRatio: 2 / 3,
  primaryLabel: 'Play',
  primaryIcon: Symbols.play_arrow_rounded,
  onSave: onSave,
  onSkip: onSkip,
  onOpen: onOpen ?? () {},
  onDetails: onDetails ?? () {},
  onUndo: () {},
  feedback: feedback,
);

Finder get card => find.byType(DiscoverySwipeCard);
Finder get saveButton => find.widgetWithText(OutlinedButton, t.common.save);
Finder get skipButton => find.widgetWithText(OutlinedButton, t.discover.findNext.notNow);

void resize(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  testWidgets('empty deck keeps restart reachable in a small window with large text', (tester) async {
    resize(tester, const Size(320, 320));
    var refreshes = 0;
    await tester.pumpWidget(
      app(
        Column(
          children: [
            Expanded(
              child: DiscoveryEmptyView(
                heading: 'Nothing matches this moment',
                hint: 'Try another format or give yourself more time.',
                icon: Symbols.explore_rounded,
                onRefresh: () => refreshes++,
              ),
            ),
            const SizedBox(height: 72),
          ],
        ),
        scale: 2,
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(Scrollable), findsNothing);
    await tester.tap(find.text(t.discover.findNext.refresh));
    expect(refreshes, 1);
  });

  for (final platform in [TargetPlatform.linux, TargetPlatform.windows, TargetPlatform.macOS]) {
    testWidgets('$platform places its mouse decisions on either side of the card', (tester) async {
      resize(tester, const Size(1280, 720));
      var saved = 0, skipped = 0, details = 0;
      await tester.pumpWidget(
        app(
          deck(onSave: () => saved++, onSkip: () => skipped++, onDetails: () => details++),
          platform: platform,
        ),
      );
      final bounds = tester.getRect(card);
      expect(tester.getRect(skipButton).right, lessThan(bounds.left));
      expect(tester.getRect(saveButton).left, greaterThan(bounds.right));
      expect(find.byIcon(Symbols.swipe_right_rounded), findsNothing);
      expect(find.text(t.discover.findNext.swipeHint), findsNothing);

      await tester.drag(card, const Offset(240, 0), kind: PointerDeviceKind.mouse);
      final trackpad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
      final center = tester.getCenter(card);
      await trackpad.panZoomStart(center);
      await trackpad.panZoomUpdate(center, pan: const Offset(240, 0));
      await trackpad.panZoomEnd();
      expect(saved + skipped + details, 0);
      await tester.tap(saveButton, kind: PointerDeviceKind.mouse);
      await tester.tap(skipButton, kind: PointerDeviceKind.mouse);
      await tester.tap(card, kind: PointerDeviceKind.mouse);
      expect((saved, skipped, details), (1, 1, 1));
    });
  }

  for (final size in [
    const Size(320, 320),
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
    const Size(1280, 720),
    const Size(3840, 2160),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('desktop actions fit without scrolling at $size and text scale $scale', (tester) async {
        resize(tester, size);
        await tester.pumpWidget(
          app(
            deck(onSave: () {}, onSkip: () {}),
            scale: scale,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(Scrollable), findsNothing);
        for (final finder in [
          saveButton,
          skipButton,
          find.text('Play'),
          find.text('Details'),
          find.text('Undo'),
          find.byTooltip(t.common.options),
        ]) {
          expect(finder, findsOneWidget);
          final rect = tester.getRect(finder);
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.bottom, lessThanOrEqualTo(size.height));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
        }
        if (size.width < 760) {
          expect(tester.getRect(saveButton).top, greaterThanOrEqualTo(tester.getRect(card).bottom));
        }
      });
    }
  }

  for (final configuration in [
    (platform: TargetPlatform.android, size: const Size(320, 320), rtl: false),
    (platform: TargetPlatform.iOS, size: const Size(844, 390), rtl: true),
  ]) {
    testWidgets('${configuration.platform} gestures match visual cues in ${configuration.rtl ? 'RTL' : 'LTR'}', (
      tester,
    ) async {
      resize(tester, configuration.size);
      var saved = 0, skipped = 0;
      await tester.pumpWidget(
        app(
          deck(onSave: () => saved++, onSkip: () => skipped++),
          platform: configuration.platform,
          direction: configuration.rtl ? TextDirection.rtl : TextDirection.ltr,
          scale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(saveButton, findsNothing);
      expect(skipButton, findsNothing);
      expect(find.text(t.discover.findNext.swipeHint), findsNothing);
      expect(find.byIcon(Symbols.swipe_right_rounded), findsOneWidget);
      expect(find.byIcon(Symbols.swipe_left_rounded), findsOneWidget);
      final saveX = tester.getCenter(find.text(t.common.save)).dx;
      final skipX = tester.getCenter(find.text(t.discover.findNext.notNow)).dx;
      expect(saveX > skipX, !configuration.rtl);

      final saveDirection = configuration.rtl ? -1.0 : 1.0;
      await tester.drag(card, Offset(175 * saveDirection, 0));
      await tester.pump();
      await tester.drag(card, Offset(-175 * saveDirection, 0));
      await tester.pump();
      await tester.drag(card, const Offset(28, 0));
      await tester.pump();
      await tester.drag(card, const Offset(0, 100));
      await tester.pump();
      expect((saved, skipped), (1, 1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('touch decisions are exposed as card actions and through the single-tap Options menu', (tester) async {
    var saved = 0, skipped = 0;
    await tester.pumpWidget(
      app(
        deck(onSave: () => saved++, onSkip: () => skipped++),
        platform: TargetPlatform.android,
      ),
    );

    final actionSemantics = find.descendant(
      of: card,
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.customSemanticsActions?.isNotEmpty == true,
      ),
    );
    final node = tester.getSemantics(actionSemantics);
    final actions = tester.widget<Semantics>(actionSemantics).properties.customSemanticsActions!;
    expect(actions.keys.map((action) => action.label), unorderedEquals([t.common.save, t.discover.findNext.notNow]));
    expect(node.getSemanticsData().label, contains('A long title'));
    final skip = actions.keys.singleWhere((action) => action.label == t.discover.findNext.notNow);
    node.owner!.performAction(node.id, SemanticsAction.customAction, CustomSemanticsAction.getIdentifier(skip));

    await tester.tap(find.byTooltip(t.common.options));
    await tester.pumpAndSettle();
    final pick = find.text(t.common.save).hitTestable().last;
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect((saved, skipped), (1, 1));
  });

  testWidgets('touch desktop accepts the first swipe, then restores mouse and keyboard controls', (tester) async {
    resize(tester, const Size(1280, 720));
    var saves = 0;
    await tester.pumpWidget(
      app(
        deck(onSave: () => saves++, onSkip: () {}),
        platform: TargetPlatform.windows,
      ),
    );
    expect(saveButton, findsOneWidget);

    final touch = await tester.startGesture(tester.getCenter(card));
    await tester.pump();
    expect(saveButton, findsNothing);
    expect(find.byIcon(Symbols.swipe_right_rounded), findsOneWidget);
    await touch.moveBy(const Offset(180, 0));
    await tester.pump();
    expect(find.textContaining(t.discover.findNext.releaseToConfirm), findsOneWidget);
    await touch.up();
    await tester.pump();
    expect(saves, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(saveButton, findsOneWidget);
    expect(find.byIcon(Symbols.swipe_right_rounded), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(saves, 1, reason: 'Desktop arrows move focus');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(saves, 2, reason: 'The focused Save button activates with Enter');
  });

  testWidgets('mouse hover on a tablet restores buttons and a touch returns to cues', (tester) async {
    var skipped = 0;
    await tester.pumpWidget(
      app(
        deck(onSave: () {}, onSkip: () => skipped++),
        platform: TargetPlatform.iOS,
      ),
    );
    expect(skipButton, findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(card));
    await mouse.moveBy(const Offset(15, 0));
    await tester.pump();
    expect(skipButton, findsOneWidget);
    await tester.tap(skipButton, kind: PointerDeviceKind.mouse);
    await mouse.removePointer();
    expect(skipped, 1);

    await tester.drag(card, const Offset(-180, 0));
    await tester.pump();
    expect(skipButton, findsNothing);
    expect(skipped, 2);
  });

  testWidgets('decision button keeps keyboard focus while the next pick loads', (tester) async {
    var saves = 0;
    var busy = false;
    var choice = 'one';
    late StateSetter rebuild;
    await tester.pumpWidget(
      app(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return deck(
              choiceId: choice,
              onSave: busy
                  ? null
                  : () => rebuild(() {
                      busy = true;
                      saves++;
                    }),
            );
          },
        ),
      ),
    );
    final focus = Focus.of(tester.element(saveButton));
    focus.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(focus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(saves, 1);
    rebuild(() {
      choice = 'two';
      busy = false;
    });
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(saves, 2);
  });

  for (final direction in TextDirection.values) {
    testWidgets('TV arrows agree with button positions in $direction and held keys decide once', (tester) async {
      TvDetectionService.debugSetAppleTVOverride(true);
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      addTearDown(() {
        TvDetectionService.debugSetAppleTVOverride(null);
        PlatformDetector.debugSetIsDesktopOSOverride(null);
      });
      var saved = 0, skipped = 0, opened = 0;
      late StateSetter rebuild;
      var choiceId = 'one';
      await tester.pumpWidget(
        app(
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return deck(
                choiceId: choiceId,
                onSave: () => saved++,
                onSkip: () => skipped++,
                onDetails: () => opened++,
              );
            },
          ),
          direction: direction,
        ),
      );
      await tester.pumpAndSettle();
      final rtl = direction == TextDirection.rtl;
      expect(find.byIcon(Symbols.swipe_left_rounded), findsNothing);
      expect(tester.getCenter(saveButton).dx < tester.getCenter(skipButton).dx, rtl);
      final saveKey = rtl ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight;
      final skipKey = rtl ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft;
      await tester.sendKeyDownEvent(saveKey);
      expect(saved, 1);
      rebuild(() => choiceId = 'two');
      await tester.pump();
      await tester.sendKeyRepeatEvent(saveKey);
      await tester.sendKeyUpEvent(saveKey);
      expect(saved, 1);
      await tester.sendKeyEvent(skipKey);
      expect(skipped, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(opened, 1);
      await tester.drag(card, const Offset(240, 0));
      expect(saved, 1, reason: 'Touch does not decide on a remote-driven TV');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(saveKey);
      expect(saved, 1, reason: 'Horizontal keys navigate normally away from the focused card');
    });
  }

  testWidgets('accessible navigation uses actionable buttons and avoids swipe interception', (tester) async {
    var saves = 0;
    await tester.pumpWidget(
      app(
        deck(onSave: () => saves++, onSkip: () {}),
        platform: TargetPlatform.android,
        accessible: true,
      ),
    );
    await tester.drag(card, const Offset(240, 0));
    await tester.pump();
    expect(saves, 0);
    expect(find.byIcon(Symbols.swipe_right_rounded), findsNothing);
    expect(
      tester.getSemantics(saveButton),
      matchesSemantics(
        isButton: true,
        isEnabled: true,
        hasEnabledState: true,
        hasTapAction: true,
        hasFocusAction: true,
        label: 'Save',
        isFocusable: true,
      ),
    );
    await tester.tap(saveButton);
    expect(saves, 1);
  });

  testWidgets('desktop help is available during a populated deck and uses keyboard guidance', (tester) async {
    await tester.pumpWidget(app(deck(onSave: () {}, onSkip: () {})));
    await tester.tap(find.byTooltip(t.common.options), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.discover.findNext.howItWorks), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text(t.discover.findNext.notNowHelp), findsOneWidget);
    expect(find.text(t.discover.findNext.saveHelp), findsOneWidget);
    expect(find.text(t.discover.findNext.controlsHelp), findsOneWidget);
    expect(find.text(t.discover.findNext.remoteHint), findsNothing);
    expect(find.byIcon(Symbols.swipe_left_rounded), findsNothing);
    await tester.ensureVisible(find.text(t.common.close));
    await tester.tap(find.text(t.common.close), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text(t.discover.findNext.saveHelp), findsNothing);
  });

  testWidgets('reduced motion keeps the card still during a drag and cancellation clears progress', (tester) async {
    var decisions = 0;
    await tester.pumpWidget(
      app(
        deck(onSave: () => decisions++, onSkip: () => decisions++),
        platform: TargetPlatform.android,
        reduced: true,
      ),
    );
    final gesture = await tester.startGesture(tester.getCenter(card));
    await gesture.moveBy(const Offset(180, 0));
    await tester.pump();
    final transform = tester.widget<Transform>(find.descendant(of: card, matching: find.byType(Transform)).last);
    expect(transform.transform.getTranslation().x, 0);
    expect(find.textContaining(t.discover.findNext.releaseToConfirm), findsOneWidget);
    expect(decisions, 0);
    await gesture.cancel();
    await tester.pump();
    expect(find.textContaining(t.discover.findNext.releaseToConfirm), findsNothing);
    expect(decisions, 0);
  });

  testWidgets('a drag cannot commit the replacement card or a disabled decision', (tester) async {
    var decisions = 0;
    await tester.pumpWidget(
      app(
        deck(onSave: () => decisions++, onSkip: () {}),
        platform: TargetPlatform.android,
      ),
    );
    final gesture = await tester.startGesture(tester.getCenter(card));
    await gesture.moveBy(const Offset(180, 0));
    await tester.pump();
    await tester.pumpWidget(
      app(
        deck(choiceId: 'two', onSave: () => decisions++, onSkip: () {}),
        platform: TargetPlatform.android,
      ),
    );
    await gesture.moveBy(const Offset(180, 0));
    await gesture.up();
    expect(decisions, 0);

    await tester.pumpWidget(app(deck(choiceId: 'two'), platform: TargetPlatform.android));
    await tester.drag(card, const Offset(240, 0));
    expect(decisions, 0);
    expect(find.textContaining(t.discover.findNext.releaseToConfirm), findsNothing);
  });
}
