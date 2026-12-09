import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/games/romm/romm_text.dart';
import 'package:plezy/games/romm/romm_translations.g.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/utils/apple_store_profile.dart';

Map<String, String> _catalog(String locale) {
  final file = File('lib/i18n/$locale.i18n.json');
  expect(file.existsSync(), isTrue, reason: 'Missing source catalog for $locale');
  final source = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return Map<String, String>.from(source['romm'] as Map? ?? {});
}

void main() {
  test('every RomM ID retains its locale text and inherited fallback', () async {
    final english = _catalog('en');
    expect(english, isNotEmpty);
    for (final locale in AppLocale.values) {
      final expected = Map<String, String>.of(english);
      for (final tag in {locale.languageCode, locale.languageTag}) {
        expected.addEntries(_catalog(tag).entries.where((entry) => entry.value.isNotEmpty));
      }
      final translations = await locale.build();
      for (final entry in expected.entries) {
        expect(
          lookupRommTranslation(translations.romm, entry.key),
          appleStoreRestricted ? '' : entry.value,
          reason: '${locale.languageTag}: ${entry.key}',
        );
      }
      expect(lookupRommTranslation(translations.romm, 'kContinue'), appleStoreRestricted ? '' : expected['continue']);
      expect(lookupRommTranslation(translations.romm, 'unknown-message'), isNull);
    }
  });

  testWidgets('prefixed IDs and unknown IDs retain the existing caller behavior', (tester) async {
    await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.en));
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Column(
              children: [Text(rommText(context, 'romm.continue')), Text(rommText(context, 'unknown-message'))],
            ),
          ),
        ),
      ),
    );
    expect(find.text(appleStoreRestricted ? '' : 'Continue'), findsOneWidget);
    expect(find.text(rommEnglish['connectionFailed']!), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
