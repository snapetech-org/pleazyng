import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
