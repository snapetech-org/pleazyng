import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/locale_lists.g.dart';
import 'package:plezy/i18n/locale_names.g.dart';
import 'package:plezy/i18n/locale_units.g.dart';
import 'package:plezy/i18n/packed_locale_data.dart';
import 'package:plezy/utils/packed_asset.dart';

void compareOrdered(Object? actual, Object? expected) {
  expect(actual, expected);
  if (expected is Map) {
    final map = actual as Map;
    expect(map.keys.toList(), expected.keys.toList());
    for (final key in expected.keys) {
      compareOrdered(map[key], expected[key]);
    }
  } else if (expected is List) {
    for (var index = 0; index < expected.length; index++) {
      compareOrdered((actual as List)[index], expected[index]);
    }
  }
}

void expectImmutable<K, V>(Map<K, V> map) {
  expect(() => map.clear(), throwsUnsupportedError);
  expect(() => map.remove('missing key'), throwsUnsupportedError);
  expect(() => map.addAll(<K, V>{}), throwsUnsupportedError);
  expect(() => map.addEntries(<MapEntry<K, V>>[]), throwsUnsupportedError);
  expect(() => map.removeWhere((_, _) => false), throwsUnsupportedError);
  expect(() => map.updateAll((_, value) => value), throwsUnsupportedError);
  final key = map.keys.first;
  final value = map[key] as V;
  expect(() => map[key] = value, throwsUnsupportedError);
  expect(() => map.putIfAbsent(key, () => value), throwsUnsupportedError);
  expect(() => map.update(key, (value) => value), throwsUnsupportedError);
}

void main() {
  test('every CLDR value and map insertion order match the readable source', () {
    final source = jsonDecode(File('scripts/codegen/data/locale_display_data.json').readAsStringSync()) as Map;
    compareOrdered(localeEndonyms, source['endonyms']);
    final locales = source['locales'] as Map;
    for (final map in [
      localizedLanguageNames,
      localizedTerritoryNames,
      localizedScriptNames,
      localizedUnitPatterns,
      localizedUnitLists,
    ]) {
      expect(map.keys.toList(), locales.keys.toList());
      expect(map['unknown-locale'], isNull);
    }
    for (final tag in locales.keys) {
      compareOrdered({
        'languages': localizedLanguageNames[tag],
        'territories': localizedTerritoryNames[tag],
        'scripts': localizedScriptNames[tag],
        'units': localizedUnitPatterns[tag],
        'lists': localizedUnitLists[tag],
      }, locales[tag]);
    }
  });

  test('all exposed maps and nested lists retain their immutable API', () {
    // Keep each map's exact value type, so its empty mutation arguments are
    // valid inputs and rejection tests immutability rather than covariance.
    expectImmutable(localizedLanguageNames);
    expectImmutable(localizedTerritoryNames);
    expectImmutable(localizedScriptNames);
    expectImmutable(localizedUnitPatterns);
    expectImmutable(localizedUnitLists);
    expectImmutable(localizedLanguageNames['ar']!);
    expectImmutable(localizedTerritoryNames['en']!);
    expectImmutable(localizedScriptNames['zh-Hant']!);
    expectImmutable(localizedUnitPatterns['ar']!);
    expectImmutable(localizedUnitPatterns['ar']!['hour']!);
    expectImmutable(localizedUnitPatterns['ar']!['hour']!['long']!);
    expectImmutable(localizedUnitLists['fr']!);
    final list = localizedUnitLists['fr']!['long']!;
    expect(() => list[0] = list[0], throwsUnsupportedError);
    expect(() => list.add('extra'), throwsUnsupportedError);
  });

  test('views share cached locale values across repeated reads', () {
    expect(identical(localizedLanguageNames['fr'], localizedLanguageNames['fr']), isTrue);
    expect(identical(localizedUnitPatterns['fr'], localizedUnitPatterns['fr']), isTrue);
    expect(identical(localizedUnitLists['fr'], localizedUnitLists['fr']), isTrue);
  });

  test('keys and mutation rejection do not decode an unrequested locale', () {
    final bad = PackedLocaleData(
      encoded: 'invalid base64!',
      asset: const PackedAsset(asset: 'fixture', length: 0, sha256Digest: '', packedLength: 0, packedSha256Digest: ''),
    );
    final view = PackedLocaleView({'bad': bad}, (data) => data.languages);
    expect(view.length, 1);
    expect(view.keys.toList(), ['bad']);
    expect(view.containsKey('bad'), isTrue);
    expect(view['missing'], isNull);
    expect(() => view.addAll({}), throwsUnsupportedError);
    expect(() => view['bad'], throwsFormatException);
    expect(() => view['bad'], throwsFormatException);
  });
}
