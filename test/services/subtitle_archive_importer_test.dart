import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/subtitle_archive_importer.dart';

const _subtitle = '1\n00:00:01,000 --> 00:00:02,000\nHello\n';

Archive _archive({String name = 'captions/en.srt'}) {
  final bytes = utf8.encode(_subtitle);
  return Archive()..addFile(ArchiveFile(name, bytes.length, bytes));
}

SubtitleArchiveDocument _open(Uint8List bytes, String name) =>
    SubtitleArchiveImporter.open(bytes, fileName: name, supportedExtensions: const {'.srt'});

List<int> _zipCentralEntries(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  final endRecord = _zipEndRecord(bytes);
  final count = view.getUint16(endRecord + 10, Endian.little);
  final entries = <int>[];
  var cursor = view.getUint32(endRecord + 16, Endian.little);
  for (var index = 0; index < count; index++) {
    entries.add(cursor);
    cursor +=
        46 +
        view.getUint16(cursor + 28, Endian.little) +
        view.getUint16(cursor + 30, Endian.little) +
        view.getUint16(cursor + 32, Endian.little);
  }
  return entries;
}

int _zipEndRecord(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  for (var offset = bytes.length - 22; offset >= 0; offset--) {
    if (view.getUint32(offset, Endian.little) != 0x06054b50) continue;
    if (offset + 22 + view.getUint16(offset + 20, Endian.little) == bytes.length) return offset;
  }
  throw const FormatException('Test ZIP has no end-of-directory record.');
}

Uint8List _withUnsignedDataDescriptor(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  final entry = _zipCentralEntries(bytes).single;
  final endRecord = _zipEndRecord(bytes);
  final localHeader = view.getUint32(entry + 42, Endian.little);
  final nameLength = view.getUint16(localHeader + 26, Endian.little);
  final extraLength = view.getUint16(localHeader + 28, Endian.little);
  final compressedSize = view.getUint32(entry + 20, Endian.little);
  final uncompressedSize = view.getUint32(entry + 24, Endian.little);
  final crc32 = view.getUint32(entry + 16, Endian.little);
  final dataEnd = localHeader + 30 + nameLength + extraLength + compressedSize;

  view.setUint16(localHeader + 6, view.getUint16(localHeader + 6, Endian.little) | 0x0008, Endian.little);
  view.setUint32(localHeader + 14, 0, Endian.little);
  view.setUint32(localHeader + 18, 0, Endian.little);
  view.setUint32(localHeader + 22, 0, Endian.little);
  view.setUint16(entry + 8, view.getUint16(entry + 8, Endian.little) | 0x0008, Endian.little);

  final result = Uint8List(bytes.length + 12);
  result.setRange(0, dataEnd, bytes);
  result.setRange(dataEnd + 12, result.length, bytes, dataEnd);
  final output = ByteData.sublistView(result);
  output.setUint32(dataEnd, crc32, Endian.little);
  output.setUint32(dataEnd + 4, compressedSize, Endian.little);
  output.setUint32(dataEnd + 8, uncompressedSize, Endian.little);
  output.setUint32(endRecord + 12 + 16, view.getUint32(endRecord + 16, Endian.little) + 12, Endian.little);
  return result;
}

void _checksum(Uint8List tar) {
  tar.fillRange(148, 156, 32);
  final sum = tar.take(512).fold<int>(0, (value, byte) => value + byte);
  tar.setRange(148, 156, ascii.encode('${sum.toRadixString(8).padLeft(6, '0')}\u0000 '));
}

void main() {
  for (final format in ['zip', 'tar', 'tar.gz', 'tgz']) {
    test('opens a bounded $format subtitle archive', () {
      final tar = TarEncoder().encode(_archive());
      final bytes = switch (format) {
        'zip' => ZipEncoder().encodeBytes(_archive()),
        'tar' => Uint8List.fromList(tar),
        _ => Uint8List.fromList(GZipEncoder().encode(tar)),
      };
      expect(_open(bytes, 'captions.$format').candidates.single.displayName, 'captions/en.srt');
    });
  }

  test('rejects non-octal TAR sizes even with a valid header checksum', () {
    final tar = Uint8List.fromList(TarEncoder().encode(_archive()));
    tar[124] = '8'.codeUnitAt(0);
    _checksum(tar);
    expect(() => _open(tar, 'captions.tar'), throwsFormatException);
  });

  test('rejects oversized TAR members before reading member data', () {
    final tar = Uint8List.fromList(TarEncoder().encode(_archive()));
    final size = SubtitleArchiveImporter.maximumMemberBytes + 1;
    tar.setRange(124, 136, ascii.encode('${size.toRadixString(8).padLeft(11, '0')}\u0000'));
    _checksum(tar);
    expect(() => _open(tar, 'captions.tar'), throwsFormatException);
  });

  test('requires both TAR end markers', () {
    final tar = Uint8List.fromList(TarEncoder().encode(_archive()));
    expect(() => _open(Uint8List.sublistView(tar, 0, 1536), 'captions.tar'), throwsFormatException);
  });

  for (final format in ['zip', 'tar']) {
    test('rejects traversal paths in $format', () {
      final archive = _archive(name: '../escape.srt');
      final bytes = format == 'zip'
          ? ZipEncoder().encodeBytes(archive)
          : Uint8List.fromList(TarEncoder().encode(archive));
      expect(() => _open(bytes, 'captions.$format'), throwsFormatException);
    });
  }

  test('rejects ZIP output that exceeds its declared uncompressed size', () {
    final bytes = ZipEncoder().encodeBytes(_archive());
    final view = ByteData.sublistView(bytes);
    var changed = 0;
    for (var offset = 0; offset + 46 <= bytes.length; offset++) {
      final signature = view.getUint32(offset, Endian.little);
      if (signature == 0x04034b50) {
        view.setUint32(offset + 22, 1, Endian.little);
        changed++;
      } else if (signature == 0x02014b50) {
        view.setUint32(offset + 24, 1, Endian.little);
        changed++;
      }
    }
    expect(changed, 2);
    expect(() => _open(bytes, 'captions.zip'), throwsFormatException);
  });

  test('rejects ZIP central and local filename mismatches before decoding', () {
    final bytes = ZipEncoder().encodeBytes(_archive());
    final entry = _zipCentralEntries(bytes).single;
    bytes[entry + 46] = 'x'.codeUnitAt(0);
    expect(() => _open(bytes, 'captions.zip'), throwsFormatException);
  });

  test('rejects duplicate ZIP central entries that overlap one local record', () {
    final payload = Uint8List.fromList(utf8.encode(_subtitle));
    final archive = Archive()
      ..addFile(ArchiveFile('a.srt', payload.length, payload))
      ..addFile(ArchiveFile('b.srt', payload.length, payload));
    final bytes = ZipEncoder().encodeBytes(archive);
    final entries = _zipCentralEntries(bytes);
    expect(entries, hasLength(2));

    final view = ByteData.sublistView(bytes);
    view.setUint32(entries[1] + 42, view.getUint32(entries[0] + 42, Endian.little), Endian.little);
    bytes[entries[1] + 46] = bytes[entries[0] + 46];

    expect(() => _open(bytes, 'captions.zip'), throwsFormatException);
  });

  test('accepts an unsigned ZIP data descriptor whose CRC equals the signature value', () {
    final payload = Uint8List.fromList(const [0xac, 0x0a, 0x7a, 0xd5]);
    final file = ArchiveFile('captions.srt', payload.length, payload)..compression = CompressionType.none;
    final archive = Archive()..addFile(file);
    final bytes = ZipEncoder().encodeBytes(archive);
    final entry = _zipCentralEntries(bytes).single;
    expect(ByteData.sublistView(bytes).getUint32(entry + 16, Endian.little), 0x08074b50);

    final withDescriptor = _withUnsignedDataDescriptor(bytes);
    expect(_open(withDescriptor, 'captions.zip').candidates.single.displayName, 'captions.srt');
  });
}
