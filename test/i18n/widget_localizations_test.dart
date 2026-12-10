import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' as intl;
import 'package:intl/number_symbols_data.dart';
import 'package:plezy/i18n/app_locale_utils.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/i18n/widget_localizations.g.dart';

import 'widget_localization_surface.dart';
import 'widget_localization_variants.dart';

Locale taggedLocale(String tag) {
  final parts = tag.split('_');
  return Locale.fromSubtags(
    languageCode: parts.first,
    scriptCode: parts.length > 1 && parts[1].length == 4 ? parts[1] : null,
    countryCode: parts.length > 1 && parts.last.length != 4 ? parts.last : null,
  );
}

void main() {
  setUpAll(() async => initializeDateFormatting());

  test('all app UI languages have both delegates independently of format locales', () {
    expect(appWidgetLocalizationLanguages, AppLocale.values.map((locale) => locale.languageCode).toSet());
    for (final locale in supportedLocalizationsLocales) {
      expect(appMaterialLocalizationsDelegate.isSupported(locale), isTrue);
      expect(appCupertinoLocalizationsDelegate.isSupported(locale), isTrue);
    }
    // A format-only choice remains available, even though it is not an app UI
    // language. The widget registry does not constrain Intl's format selector.
    expect(appWidgetLocalizationLanguages.contains('fi'), isFalse);
    expect(numberFormatSymbols.containsKey('fi'), isTrue);
    expect(intl.NumberFormat.decimalPattern('fi').format(12345.67), isNotEmpty);
    expect(intl.DateFormat.yMMMd('fi').format(DateTime(2026, 12, 9)), isNotEmpty);
  });

  test('official classes, complete public surface and regional formatting remain identical', () async {
    final locales = {...supportedLocalizationsLocales, ...officialAppWidgetLocaleTags.map(taggedLocale)};
    final materialClasses = <Type>{};
    final cupertinoClasses = <Type>{};
    for (final locale in locales) {
      final oldMaterial = await GlobalMaterialLocalizations.delegate.load(locale);
      final material = await appMaterialLocalizationsDelegate.load(locale);
      final oldCupertino = await GlobalCupertinoLocalizations.delegate.load(locale);
      final cupertino = await appCupertinoLocalizationsDelegate.load(locale);
      final tag = locale.toLanguageTag();
      expect(material.runtimeType, oldMaterial.runtimeType, reason: tag);
      expect(cupertino.runtimeType, oldCupertino.runtimeType, reason: tag);
      materialClasses.add(material.runtimeType);
      cupertinoClasses.add(cupertino.runtimeType);
      expect(readMaterialSurface(material), readMaterialSurface(oldMaterial), reason: tag);
      expect(readCupertinoSurface(cupertino), readCupertinoSurface(oldCupertino), reason: tag);
      for (final count in [0, 1, 2, 3, 5, 11, 21, 100, 101, 1000]) {
        expect(material.selectedRowCountTitle(count), oldMaterial.selectedRowCountTitle(count), reason: tag);
        expect(material.licensesPackageDetailText(count), oldMaterial.licensesPackageDetailText(count), reason: tag);
        expect(
          material.remainingTextFieldCharacterCount(count),
          oldMaterial.remainingTextFieldCharacterCount(count),
          reason: tag,
        );
      }
      for (final date in [DateTime(1900), DateTime(2000, 2, 29), DateTime(2026, 12, 9), DateTime(2099, 12, 31)]) {
        expect(material.formatFullDate(date), oldMaterial.formatFullDate(date), reason: tag);
        expect(material.formatCompactDate(date), oldMaterial.formatCompactDate(date), reason: tag);
        expect(cupertino.datePickerMediumDate(date), oldCupertino.datePickerMediumDate(date), reason: tag);
      }
      for (final value in [0, 1, 2, 3, 5, 11, 21, 23]) {
        expect(
          cupertino.datePickerHourSemanticsLabel(value),
          oldCupertino.datePickerHourSemanticsLabel(value),
          reason: tag,
        );
        expect(cupertino.timerPickerHourLabel(value), oldCupertino.timerPickerHourLabel(value), reason: tag);
        expect(cupertino.timerPickerMinuteLabel(value), oldCupertino.timerPickerMinuteLabel(value), reason: tag);
        expect(cupertino.timerPickerSecondLabel(value), oldCupertino.timerPickerSecondLabel(value), reason: tag);
      }
    }
    expect(materialClasses, hasLength(67));
    expect(cupertinoClasses, hasLength(67));
  });

  test('upstream country, script and unknown-region fallback is preserved', () async {
    for (final language in appWidgetLocalizationLanguages) {
      for (final script in [null, 'Latn', 'Hans', 'Hant']) {
        for (final country in [null, 'US', 'GB', 'CA', 'CH', '419', 'BR', 'PT', 'CN', 'HK', 'TW', 'ZZ']) {
          final locale = Locale.fromSubtags(languageCode: language, scriptCode: script, countryCode: country);
          final oldMaterial = await GlobalMaterialLocalizations.delegate.load(locale);
          final material = await appMaterialLocalizationsDelegate.load(locale);
          final oldCupertino = await GlobalCupertinoLocalizations.delegate.load(locale);
          final cupertino = await appCupertinoLocalizationsDelegate.load(locale);
          final tag = locale.toLanguageTag();
          expect(material.runtimeType, oldMaterial.runtimeType, reason: tag);
          expect(cupertino.runtimeType, oldCupertino.runtimeType, reason: tag);
          expect(
            material.formatCompactDate(DateTime(2026, 12, 9)),
            oldMaterial.formatCompactDate(DateTime(2026, 12, 9)),
            reason: tag,
          );
          expect(material.formatDecimal(12345), oldMaterial.formatDecimal(12345), reason: tag);
          expect(cupertino.datePickerMinute(9), oldCupertino.datePickerMinute(9), reason: tag);
        }
      }
    }
  });

  test('delegate cache, synchronous completion and reload match the upstream contract', () async {
    const locale = Locale('en', 'US');
    for (final delegate in [appMaterialLocalizationsDelegate, appCupertinoLocalizationsDelegate]) {
      expect(identical(delegate.load(locale), delegate.load(locale)), isTrue);
      var completed = false;
      unawaited(delegate.load(locale).then((_) => completed = true));
      expect(completed, isTrue);
      expect(delegate.shouldReload(delegate), isFalse);
      expect(delegate.isSupported(const Locale('xx')), isFalse);
    }
  });

  testWidgets('widget directionality, semantics and license-page English fallback remain available', (tester) async {
    for (final locale in [const Locale('ar'), const Locale('he'), const Locale('en', 'US')]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: [...supportedLocalizationsLocales, const Locale('en', 'US')],
          localizationsDelegates: appLocalizationsDelegates,
          home: Builder(
            builder: (context) {
              return Text(MaterialLocalizations.of(context).cancelButtonLabel);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Text));
      expect(Directionality.of(context), locale.languageCode == 'en' ? TextDirection.ltr : TextDirection.rtl);
      expect(MaterialLocalizations.of(context).cancelButtonLabel, isNotEmpty);
      expect(CupertinoLocalizations.of(context).cancelButtonLabel, isNotEmpty);
    }
  });
}
