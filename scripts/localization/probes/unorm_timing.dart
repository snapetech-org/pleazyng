import 'dart:convert';
import 'dart:io';

import 'package:unorm_dart/unorm_dart.dart';

void main(List<String> args) {
  final value = args.isEmpty ? 'Ångström Straße ﬃ ① 𝕏 가각간 a\u0315\u0300\u05ae\u0301' : args.first;
  final cold = Stopwatch()..start();
  final initial = nfkd(value);
  cold.stop();
  final warm = Stopwatch()..start();
  var length = initial.length;
  for (var repeat = 0; repeat < 10000; repeat++) {
    length += nfc(value).length + nfd(value).length + nfkc(value).length + nfkd(value).length;
  }
  warm.stop();
  stdout.writeln(
    jsonEncode({
      'cold_us': cold.elapsedMicroseconds,
      'warm_40000_calls_us': warm.elapsedMicroseconds,
      'result_length': length,
    }),
  );
}
