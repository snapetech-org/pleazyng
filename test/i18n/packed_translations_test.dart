import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/packed_translations.dart';

typedef _Fixture = ({String encoded, int length, String sha256, int packedLength, String packedSha256});

// Independently generated with Python's JSON encoder and liblzma, CRC64 with
// a 4 MiB dictionary. Test fixtures do not use the production Dart decoder to
// construct their expected values or their hashes.
const _unicode = (
  encoded:
      '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJAQAqWyJDYWbDqSDwn5iAXG4iLG51bGwsIiR2YWx1ZSIsItmF2LHYrdio2KciXQAA8XNdHX4e3lwAAUMrrVBuVx+2830BAAAAAARZWg==',
  length: 43,
  sha256: '5a4ce3f4e221c5fea52a59eca57e01428ce4b902f6009931a02df1c6bd84e938',
  packedLength: 100,
  packedSha256: '6f63f162d6dfe6cab341298036502b9a822142e2ae7fc81207cf0a38c4576086',
);
const _scalar = (
  encoded: '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJAQALIm5vdCBhIGxpc3QiACKVKCwzzJOZAAEkDKYY2NgftvN9AQAAAAAEWVo=',
  length: 12,
  sha256: 'c6f345c1d4bdc4cf054aef4ced8e63088c9301b51b508b6eb1bf52aa035db7ce',
  packedLength: 68,
  packedSha256: '980bd8a5f018ef183946ee3fd4cad4c91b6ad8f131e5244684fdb68ed7ff3546',
);
const _wrongValue = (
  encoded: '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJAQAKWyJ2YWxpZCIsN10AANe+rJ7IgmYZAAEjC8Ib/QkftvN9AQAAAAAEWVo=',
  length: 11,
  sha256: '1b0f904488f3855d05461532a876f5e89b3b8821176885de6286866139a96b2b',
  packedLength: 68,
  packedSha256: '8156cc153ed8a59902a67d2ed43a93b00e503ace9ddb40a819200a028f0f43dd',
);

PackedTranslationCatalog _catalog(_Fixture fixture, int entries, {String? packedHash}) => PackedTranslationCatalog(
  locale: 'fixture',
  encoded: fixture.encoded,
  entryCount: entries,
  length: fixture.length,
  sha256Digest: fixture.sha256,
  packedLength: fixture.packedLength,
  packedSha256Digest: packedHash ?? fixture.packedSha256,
);

void main() {
  test('synchronously preserves Unicode, literal dollars and parent fallback slots', () {
    final catalog = _catalog(_unicode, 4);
    expect(catalog[0], 'Café 😀\n');
    expect(catalog[1], isNull);
    expect(catalog[2], r'$value');
    expect(catalog[3], 'مرحبا');
  });

  test('reuses decoded strings for subsequent typed getter reads', () {
    final catalog = _catalog(_unicode, 4);
    final first = catalog[0];
    expect(identical(first, catalog[0]), isTrue);
    expect(identical(first, catalog[0]), isTrue);
  });

  test('construction stays lazy while first access checks the packed checksum', () {
    final catalog = _catalog(_unicode, 4, packedHash: '0' * 64);
    expect(() => catalog[0], throwsA(isA<FormatException>()));
  });

  test('rejects a valid packed table whose entry count disagrees with generated IDs', () {
    final catalog = _catalog(_unicode, 5);
    expect(() => catalog[0], throwsA(isA<FormatException>()));
  });

  test('rejects valid packed JSON with a non-list root', () {
    final catalog = _catalog(_scalar, 1);
    expect(() => catalog[0], throwsA(isA<FormatException>()));
  });

  test('rejects non-string entries instead of exposing incorrectly typed translations', () {
    final catalog = _catalog(_wrongValue, 2);
    expect(() => catalog[0], throwsA(isA<FormatException>()));
  });
}
