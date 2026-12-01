import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Local OCR for desktop builds with Tesseract and at least one trained language.
class ScannedPublication {
  static bool get desktopOcr => Platform.isLinux || Platform.isMacOS || Platform.isWindows;

  static Future<String?> recognize(Uint8List pixels, int width, int height, {String? language}) async {
    if (!desktopOcr || width <= 0 || height <= 0 || width * height > 5000000 || pixels.length != width * height * 4) {
      return null;
    }
    final gray = Uint8List(width * height);
    for (var i = 0; i < gray.length; i++) {
      final offset = i * 4;
      gray[i] = (29 * pixels[offset] + 150 * pixels[offset + 1] + 77 * pixels[offset + 2]) >> 8;
    }
    final args = ['stdin', 'stdout', '--psm', '3'];
    if (language != null) args.addAll(['-l', language]);
    Process? process;
    try {
      final child = process = await Process.start('tesseract', args);
      final error = child.stderr.drain<void>();
      final output = BytesBuilder(copy: false);
      final read = child.stdout.forEach((chunk) {
        if (output.length + chunk.length > 1024 * 1024) {
          child.kill();
          throw const FormatException('OCR output exceeds page limit');
        }
        output.add(chunk);
      });
      final write = () async {
        child.stdin.add(ascii.encode('P5\n$width $height\n255\n'));
        child.stdin.add(gray);
        await child.stdin.close();
      }();
      await Future.wait<void>([
        read,
        write,
        error,
        child.exitCode.then((code) {
          if (code != 0) throw const FormatException('OCR failed');
        }),
      ]).timeout(const Duration(seconds: 25));
      return utf8.decode(output.takeBytes(), allowMalformed: true).trim();
    } on Object {
      process?.kill();
      return null;
    }
  }
}

/// Recognizes conservative printed contents leads. Page numbers are still
/// printed numbers until the reader supplies the scan's page offset.
List<({String title, int page})> scannedArticleLeads(String text) {
  final result = <({String title, int page})>[];
  final seen = <(String, int)>{};
  final row = RegExp(r'^(.{3,160}?)(?:\s*(?:[.·…]\s*){2,}|\s{2,})([0-9]{1,4})\s*$');
  for (final line in const LineSplitter().convert(text).take(500)) {
    final match = row.firstMatch(line.trim());
    if (match == null) continue;
    final title = match[1]!.trim(), page = int.parse(match[2]!);
    if (title.isEmpty || page < 1 || !seen.add((title, page))) continue;
    result.add((title: title, page: page));
    if (result.length == 100) break;
  }
  return result;
}
