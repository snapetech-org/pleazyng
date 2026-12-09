import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/widgets/connector_brand_mark.dart';
import 'package:simple_icons/simple_icons.dart';

void main() {
  testWidgets('provider aliases retain their published icon and color', (tester) async {
    const providers = {
      'apple-tv-store': (icon: SimpleIcons.appletv, color: SimpleIconColors.appletv),
      'kobo-audiobooks': (icon: SimpleIcons.rakutenkobo, color: SimpleIconColors.rakutenkobo),
      'google-drive': (icon: SimpleIcons.googledrive, color: SimpleIconColors.googledrive),
      'netflix': (icon: SimpleIcons.netflix, color: SimpleIconColors.netflix),
    };

    for (final entry in providers.entries) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConnectorBrandMark(providerId: entry.key, name: entry.key),
          ),
        ),
      );

      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, entry.value.icon);
      expect(icon.color, entry.value.color);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('normalized curated slugs share the same provider artwork', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ConnectorBrandMark(providerId: 'Apple TV', name: 'Apple TV'),
        ),
      ),
    );

    final icon = tester.widget<Icon>(find.byType(Icon));
    expect(icon.icon, SimpleIcons.appletv);
    expect(icon.color, SimpleIconColors.appletv);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown providers remain readable without bundled artwork', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ConnectorBrandMark(providerId: 'future-provider', name: 'Future Provider'),
          ),
        ),
      );

      expect(find.text('FP'), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Future Provider')), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      // Flutter verifies handle ownership before package:test tearDown runs.
      semantics.dispose();
    }
  });
}
