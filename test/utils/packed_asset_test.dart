import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/utils/bundled_font_manifest.g.dart';
import 'package:plezy/utils/packed_asset.dart';

void main() {
  final original = Uint8List.fromList(
    List.generate(
      4,
      (_) => [...utf8.encode('Pleazyng Unicode font fixture'), 0, 1, 255],
    ).expand((bytes) => bytes).toList(),
  );
  // Python's standard XZ encoder; CRC64 and a 4 MiB LZMA2 dictionary.
  final packed = base64Decode(
    '/Td6WFoAAATm1rRGAgAhARQAAAD/5+wJ4AB/ACddACgbCKYlRdvVZR7ugiKY7+5c4wXHWeokBsNa7ChA3ioq07WEsXoAAAAANqs+7m0ftnwAAUOAAQAAAOh7w0OxxGf7AgAAAAAEWVo=',
  );

  PackedAsset pin({Uint8List? source, Uint8List? container, int? length, int? packedLength, String? sourceHash}) {
    final raw = source ?? original;
    final compressed = container ?? packed;
    return PackedAsset(
      asset: 'fixture.ttf.xz',
      length: length ?? raw.length,
      sha256Digest: sourceHash ?? sha256.convert(raw).toString(),
      packedLength: packedLength ?? compressed.length,
      packedSha256Digest: sha256.convert(compressed).toString(),
    );
  }

  test('restores the exact original bytes', () {
    expect(decodePackedAsset((pin(), packed)), orderedEquals(original));
  });

  test('accepts a byte view with a nonzero offset', () {
    final storage = Uint8List(packed.length + 12)..setRange(7, 7 + packed.length, packed);
    final view = Uint8List.sublistView(storage, 7, 7 + packed.length);
    expect(decodePackedAsset((pin(), view)), orderedEquals(original));
  });

  test('rejects a truncated or extended packed payload', () {
    expect(
      () => decodePackedAsset((pin(), Uint8List.sublistView(packed, 0, packed.length - 1))),
      throwsFormatException,
    );
    expect(() => decodePackedAsset((pin(), Uint8List.fromList([...packed, 0]))), throwsFormatException);
  });

  test('rejects a same-length packed payload with changed bytes', () {
    final corrupted = Uint8List.fromList(packed)..[40] ^= 1;
    expect(() => decodePackedAsset((pin(), corrupted)), throwsFormatException);
  });

  test('checks the XZ checksum even when the packed hash matches', () {
    final corrupted = Uint8List.fromList(packed)..[72] ^= 1;
    expect(() => decodePackedAsset((pin(container: corrupted), corrupted)), throwsA(isA<ArchiveException>()));
  });

  test('bounds decompression by the original length', () {
    expect(() => decodePackedAsset((pin(length: original.length - 1), packed)), throwsA(isA<ArchiveException>()));
  });

  test('rejects decoded bytes whose length or hash does not match', () {
    expect(() => decodePackedAsset((pin(length: original.length + 1), packed)), throwsFormatException);
    expect(() => decodePackedAsset((pin(sourceHash: '0' * 64), packed)), throwsFormatException);
  });

  test('rejects an XZ stream asking for an oversized dictionary', () {
    final oversized = base64Decode(
      '/Td6WFoAAATm1rRGAgAhARYAAAB0L+Wj4AB/ACddACgbCKYlRdvVZR7ugiKY7+5c4wXHWeokBsNa7ChA3ioq07WEsXoAAAAANqs+7m0ftnwAAUOAAQAAAOh7w0OxxGf7AgAAAAAEWVo=',
    );
    expect(() => decodePackedAsset((pin(container: oversized), oversized)), throwsA(isA<ArchiveException>()));
  });

  for (final font in bundledFontAssets) {
    test('${font.asset} restores the source font byte for byte', () {
      final decoded = decodePackedAsset((font, File(font.asset).readAsBytesSync()));
      final source = File(font.asset.substring(0, font.asset.length - 3)).readAsBytesSync();
      expect(decoded, orderedEquals(source));
      expect(font.matches(decoded), isTrue);
    });
  }
}
