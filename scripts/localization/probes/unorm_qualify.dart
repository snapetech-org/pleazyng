// Run against the unchanged published package and the const-table candidate.
// The binary transcript preserves UTF-16 code units, including lone surrogates.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:unorm_dart/src/uchar.dart';
import 'package:unorm_dart/src/unormdata.dart';
import 'package:unorm_dart/unorm_dart.dart';

final forms = <String Function(String)>[nfc, nfd, nfkc, nfkd];

Object? plainTable(Object? value) {
  if (value is Map) {
    return [
      for (final entry in value.entries) [entry.key, plainTable(entry.value)],
    ];
  }
  if (value is List) return value.map(plainTable).toList();
  return value;
}

Future<void> main(List<String> args) async {
  if (args.length != 2) throw ArgumentError('Expected NormalizationTest.txt and transcript path');
  final output = File(args[1]).openWrite();
  final bytes = BytesBuilder(copy: false);
  var inputs = 0;
  var errors = 0;

  void putInteger(int value) {
    bytes.add((ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List());
  }

  void putString(String value) {
    putInteger(value.length);
    final data = ByteData(value.length * 2);
    for (var i = 0; i < value.length; i++) {
      data.setUint16(i * 2, value.codeUnitAt(i), Endian.little);
    }
    bytes.add(data.buffer.asUint8List());
  }

  List<String?> inspect(String value) {
    inputs++;
    putString(value);
    final results = <String?>[];
    for (final form in forms) {
      try {
        final result = form(value);
        putInteger(0);
        putString(result);
        results.add(result);
      } catch (error) {
        errors++;
        putInteger(1);
        putString('${error.runtimeType}: $error');
        results.add(null);
      }
    }
    if (bytes.length >= 65536) {
      output.add(bytes.takeBytes());
    }
    return results;
  }

  final before = jsonEncode(plainTable(unormdata));
  var scalarInputs = 0;
  for (var cp = 0; cp <= 0x10ffff; cp++) {
    if (cp >= 0xd800 && cp <= 0xdfff) continue;
    inspect(String.fromCharCode(cp));
    scalarInputs++;
  }
  // Ill-formed UTF-16 behavior belongs to the existing Dart API as well.
  for (var unit = 0xd800; unit <= 0xdfff; unit++) {
    inspect(String.fromCharCode(unit));
    inspect(String.fromCharCodes([0x41, unit, 0x301]));
  }
  var officialRows = 0;
  var officialChecks = 0;
  var officialFailures = 0;
  for (final line in File(args[0]).readAsLinesSync()) {
    final content = line.split('#').first.trim();
    if (content.isEmpty || content.startsWith('@')) continue;
    final fields = content.split(';');
    if (fields.length != 6) throw FormatException('Unexpected normalization row');
    final columns = fields.take(5).map((field) {
      return String.fromCharCodes(field.trim().split(RegExp(r'\s+')).map((cp) => int.parse(cp, radix: 16)));
    }).toList();
    officialRows++;
    for (var column = 0; column < 5; column++) {
      final got = inspect(columns[column]);
      final expected = [columns[column < 3 ? 1 : 3], columns[column < 3 ? 2 : 4], columns[3], columns[4]];
      for (var form = 0; form < 4; form++) {
        officialChecks++;
        if (got[form] != expected[form]) officialFailures++;
      }
    }
  }
  final mixed = <String>[
    '',
    'ASCII 123',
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
  ];
  for (final value in mixed) {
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
  // Exercise cache insertion and mutable rule-based Hangul features. The
  // generated table itself must stay unchanged under these public operations.
  for (var repeat = 0; repeat < 64; repeat++) {
    for (final cp in [0xc5, 0x1eaf, 0x212b, 0xfb03, 0x1100, 0xac00, 0xac01, 0xd7a3]) {
      final value = UChar.fromCharCode(cp, true)!;
      value.getDecomp();
      value.getCanonicalClass();
      value.getComposite(UChar.fromCharCode(0x1161, true)!);
      inspect(value.toString());
    }
  }
  final after = jsonEncode(plainTable(unormdata));
  if (before != after) throw StateError('Normalizers modified their generated table');
  output.add(bytes.takeBytes());
  await output.close();
  stdout.writeln(
    jsonEncode({
      'inputs': inputs,
      'normalizer_calls': inputs * 4,
      'scalar_inputs': scalarInputs,
      'official_rows': officialRows,
      'official_checks': officialChecks,
      'official_failures': officialFailures,
      'caught_errors': errors,
      'table_unchanged': before == after,
      'table_json': before,
    }),
  );
}
