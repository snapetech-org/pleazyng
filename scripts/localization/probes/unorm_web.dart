// Pure Dart so the same scalar and malformed-UTF-16 probe runs under dart2js.
// Chunked binary output retains code units rather than replacing lone surrogates.
// ignore_for_file: avoid_print
// stdout is unavailable under dart2js.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:unorm_dart/unorm_dart.dart';

void main() {
  final forms = <String Function(String)>[nfc, nfd, nfkc, nfkd];
  final bytes = BytesBuilder(copy: false);
  var inputs = 0;

  void putInteger(int value) {
    bytes.add((ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List());
  }

  void putString(String value) {
    putInteger(value.length);
    final data = ByteData(value.length * 2);
    for (var index = 0; index < value.length; index++) {
      data.setUint16(index * 2, value.codeUnitAt(index), Endian.little);
    }
    bytes.add(data.buffer.asUint8List());
  }

  void inspect(String value) {
    inputs++;
    putString(value);
    for (final form in forms) {
      putString(form(value));
    }
    if (bytes.length >= 65536) print(base64Encode(bytes.takeBytes()));
  }

  for (var cp = 0; cp <= 0x10ffff; cp++) {
    if (cp >= 0xd800 && cp <= 0xdfff) continue;
    inspect(String.fromCharCode(cp));
  }
  for (var unit = 0xd800; unit <= 0xdfff; unit++) {
    inspect(String.fromCharCode(unit));
    inspect(String.fromCharCodes([0x41, unit, 0x301]));
  }
  for (final value in [
    '',
    'Ångström Straße ﬃ ① 𝕏',
    '\u1100\u1161\u11a8',
    '\uac00\u11a8',
    '\u1100\u1161\u11a7',
    'a\u0315\u0300\u05ae\u0301',
    '\u212b\u0327\u0301',
    'ε\u0313\u0301',
    '\u1e0a\u0323',
    '\u1e0c\u0307',
    '𐐀𐀀𐎀 😀 𑢠',
    '\ud800\ud800',
    '\udfff\ud800',
    '\ud800a\udfff',
  ]) {
    inspect(value);
  }
  final random = Random(0x7c0de);
  const pool = [
    0x41,
    0x65,
    0xc5,
    0xe9,
    0x301,
    0x315,
    0x327,
    0x5ae,
    0x1100,
    0x1161,
    0x11a8,
    0xac00,
    0xac01,
    0xd7a3,
    0xfb03,
    0x1d400,
    0x1f600,
    0x10ffff,
    0xd800,
    0xdfff,
  ];
  for (var index = 0; index < 4096; index++) {
    inspect(String.fromCharCodes(List.generate(1 + random.nextInt(24), (_) => pool[random.nextInt(pool.length)])));
  }
  if (bytes.length > 0) print(base64Encode(bytes.takeBytes()));
  print(jsonEncode({'inputs': inputs, 'normalizer_calls': inputs * 4, 'scalar_inputs': 1112064}));
}
