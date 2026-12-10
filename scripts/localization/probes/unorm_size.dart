// Qualification-only fixtures are deliberately excluded from this size probe.
import 'dart:convert';
import 'dart:io';

import 'package:unorm_dart/unorm_dart.dart';

void main(List<String> args) {
  final values = args.isEmpty
      ? ['Ångström', '가각간', 'ấ', 'ﬃ ① 𝕏', 'ε\u0313\u0301', 'a\u0315\u0300\u05AE\u0301', '𐐀𐀀𐎀 😀', 'éñ']
      : args;
  for (final value in values) {
    stdout.writeln(jsonEncode([value, nfd(value), nfkd(value), nfc(value), nfkc(value)]));
  }
}
