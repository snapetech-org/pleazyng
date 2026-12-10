import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/product/product_capabilities.dart';
import 'package:plezy/screens/settings/product_capabilities_screen.dart';
import 'package:plezy/theme/mono_theme.dart';

void main() {
  testWidgets('edition differences are readable before a profile or account exists', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(MonoPalette.dark),
        home: ProductCapabilitiesScreen(
          edition: const ProductEdition(platform: 'ios', channel: 'appleStore'),
          probeReceivers: false,
        ),
      ),
    );
    expect(find.text(t.productCapabilities.title), findsOneWidget);
    expect(find.text(t.productCapabilities.storeNotice), findsOneWidget);
    expect(tester.takeException(), isNull);
    final games = find.byKey(const ValueKey('product-capability-gameLibrary'));
    await tester.ensureVisible(games);
    expect(find.descendant(of: games, matching: find.text(t.productCapabilities.restricted)), findsOneWidget);
  });

  testWidgets('large text remains scrollable and does not imply receiver output', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(MonoPalette.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const ProductCapabilitiesScreen(
          edition: ProductEdition(platform: 'linux', channel: 'direct'),
          probeReceivers: false,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.dragUntilVisible(
      find.text(t.productCapabilities.publicMatrix),
      find.byType(CustomScrollView).first,
      const Offset(0, -400),
    );
    expect(find.text(t.productCapabilities.publicMatrix), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a remote can read every capability without jumping to the external link', (tester) async {
    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: const ProductCapabilitiesScreen(
            edition: ProductEdition(platform: 'linux', channel: 'direct'),
            probeReceivers: false,
          ),
        ),
      ),
    );
    InputModeTracker.reportNonPointerInput();
    await tester.pumpAndSettle();
    for (var index = 0; index < ProductFeature.values.length; index++) {
      final feature = ProductFeature.values[index];
      final row = find.byKey(ValueKey('capability-focus-${feature.name}'));
      expect(
        tester.widget<Focus>(row).focusNode!.hasPrimaryFocus,
        isTrue,
        reason: '${feature.name}; focused: ${FocusManager.instance.primaryFocus}',
      );
      expect(row.hitTestable(), findsOneWidget, reason: '${feature.name} must scroll into view');
      if (index < ProductFeature.values.length - 1) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
    }
    expect(tester.takeException(), isNull);
  });
}
