import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/packed_translations.dart';

typedef _Fixture = ({String encoded, int length, String sha256, int packedLength, String packedSha256});

// Independently encoded with Python JSON/liblzma. Arguments are represented by
// integers in the archive, never by strings that could collide with user text.
const _templates = (
  encoded:
      '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJ4AA1ADRdAC3ghIZhMZfEBTiL8qu9u+FdqTouTtGdfydX8pGMQ1hlgGSsW3JuM/08Ckl+uQ1PHEvRWwAAiOO074RJtQMAAVA25n2HVR+2830BAAAAAARZWg==',
  length: 54,
  sha256: '32ff8c677e24b504eb0aaa8ddaf1d652322ea3bd85b896b12f5e5f235b844b3e',
  packedLength: 112,
  packedSha256: '2119383f40798e57987907cad31d485c3ced6d379804dc5d79cc81b5171567c2',
);
const _negative = (
  encoded: '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJAQAFW1stMV1dAAAAQv0nPW7Kf4MAAR4GwS+kHR+2830BAAAAAARZWg==',
  length: 6,
  sha256: '3aa68b41fe21beb89166e0e32d3467a7e1dfa6923a33e9779ef226e3233da949',
  packedLength: 64,
  packedSha256: 'f38a81c0bd45c8962f30e96e93a1c3efdcef60cee933db52f04e31cf5ff45302',
);
const _boolean = (
  encoded: '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJAQAHW1t0cnVlXV0AS/gEkQ81ZqoAASAIuxnZux+2830BAAAAAARZWg==',
  length: 8,
  sha256: '351b8028fd97538c6eb946f4e4e8d7b7430b770c5e0b78006244f5fc4c6f4c3f',
  packedLength: 64,
  packedSha256: '70aff7d2904679cec562fb1b1776ee3cb69248541168b6a9d7eb1407726b3a17',
);
const _object = (
  encoded: '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJAQAFW1t7fV1dAAAATVUV+ZUsFMYAAR4GwS+kHR+2830BAAAAAARZWg==',
  length: 6,
  sha256: 'a01b6617ad47c79d3de82da6cb85134a43e3cee890a75f1f0e2d5f04744c272f',
  packedLength: 64,
  packedSha256: '1386f4981049b84a5e55e0612c799b242a4141f609ff5557414c116f04a39d74',
);
const _fraction = (
  encoded: '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJAQAGW1swLjVdXQAA0cEnBg2fKDwAAR8HFi64cx+2830BAAAAAARZWg==',
  length: 7,
  sha256: '3deee2da122f45dbc89e6009c14f16d2d4b01f20cb1460e8730c0638f24782d8',
  packedLength: 64,
  packedSha256: '713cc36e06e1dc4cc30fa9189980fe88cc5d00bfbca6fceb5c0e8b0ecdcdf00a',
);
const _row = (
  encoded: '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJAQATWyJub3QgYSB0b2tlbiBsaXN0Il0ArWjF74sU/kgAASwU+AptAx+2830BAAAAAARZWg==',
  length: 20,
  sha256: '3694e603f96a7dea47060bdcca30b3f932d8da0d2314515f34b8655cf345225e',
  packedLength: 76,
  packedSha256: '1cd3b9a8232660a0faa3d2a2142a98712333d7a112631e4cbbac887b656e7687',
);

PackedTranslationTemplateCatalog _catalog(_Fixture fixture, int entries) => PackedTranslationTemplateCatalog(
  locale: 'fixture',
  encoded: fixture.encoded,
  entryCount: entries,
  length: fixture.length,
  sha256Digest: fixture.sha256,
  packedLength: fixture.packedLength,
  packedSha256Digest: fixture.packedSha256,
);

class _Tracked {
  _Tracked(this.name, this.events, {this.throws = false});
  final String name;
  final List<String> events;
  final bool throws;
  int calls = 0;

  @override
  String toString() {
    events.add('$name:${++calls}');
    if (throws) throw StateError(name);
    return '$name[$calls]';
  }
}

void main() {
  test('preserves token types, Unicode, parent fallback and shared immutable rows', () {
    final catalog = _catalog(_templates, 3);
    expect(catalog[0], ['Café ', 0, ' / ', 1, ' / ', 0]);
    expect(catalog[1], isNull);
    expect(catalog[2], [r'literal $value']);
    expect(identical(catalog[0], catalog[0]), isTrue);
    expect(() => catalog[0]!.add('mutation'), throwsUnsupportedError);
  });

  test('rejects malformed token rows including bool, fractional and negative indexes', () {
    for (final fixture in [_negative, _boolean, _object, _fraction, _row]) {
      expect(() => _catalog(fixture, 1)[0], throwsA(isA<FormatException>()));
    }
  });

  test('matches interpolation conversion order and repeated toString calls', () {
    final events = <String>[];
    final a = _Tracked('a', events);
    final b = _Tracked('b', events);
    final expected = '$b/$a/$b';
    final originalEvents = List<String>.of(events);
    events.clear();
    a.calls = b.calls = 0;
    final actual = formatPackedTranslation(['', 1, '/', 0, '/', 1, ''], [a, b]);
    expect(actual, expected);
    expect(events, originalEvents);
  });

  test('preserves the first thrown conversion and stops before later placeholders', () {
    final events = <String>[];
    final a = _Tracked('a', events);
    final b = _Tracked('b', events, throws: true);
    String original() => 'prefix $a / $b / $a';
    expect(original, throwsA(isA<StateError>().having((error) => error.message, 'message', 'b')));
    final originalEvents = List<String>.of(events);
    events.clear();
    a.calls = b.calls = 0;
    expect(
      () => formatPackedTranslation(['prefix ', 0, ' / ', 1, ' / ', 0, ''], [a, b]),
      throwsA(isA<StateError>().having((error) => error.message, 'message', 'b')),
    );
    expect(events, originalEvents);
  });

  test('does not convert unused parameters or reinterpret marker-like input', () {
    final events = <String>[];
    final unused = _Tracked('unused', events, throws: true);
    final supplied =
        r'${name} [0] $value'
        ' 😀\n';
    expect(formatPackedTranslation(['<', 1, '>'], [unused, supplied]), '<$supplied>');
    expect(formatPackedTranslation(['fixed'], [unused]), 'fixed');
    expect(events, isEmpty);
  });
}
