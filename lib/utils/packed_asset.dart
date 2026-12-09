import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

/// A losslessly packed, build-time-pinned asset. The original bytes are the
/// contract: packing never changes font tables, glyphs or shader source.
class PackedAsset {
  const PackedAsset({
    required this.asset,
    required this.length,
    required this.sha256Digest,
    required this.packedLength,
    required this.packedSha256Digest,
  });

  final String asset;
  final int length;
  final String sha256Digest;
  final int packedLength;
  final String packedSha256Digest;

  bool matches(Uint8List bytes) => bytes.length == length && sha256.convert(bytes).toString() == sha256Digest;
}

/// Run through compute/Isolate.run for large assets. Reject damaged input
/// before decoding, bound both dictionary and output allocation, then verify
/// the exact original bytes independently of the container checksum.
Uint8List decodePackedAsset((PackedAsset, Uint8List) input) {
  final (asset, packed) = input;
  if (packed.length != asset.packedLength || sha256.convert(packed).toString() != asset.packedSha256Digest) {
    throw FormatException('Packed asset checksum mismatch: ${asset.asset}');
  }
  final decoded = XZDecoder(
    maxPreallocateSize: asset.length,
    maxDictionarySize: 4 * 1024 * 1024,
  ).decodeBytes(packed, verify: true, throwOnError: true, maxOutputSize: asset.length);
  if (!asset.matches(decoded)) {
    throw FormatException('Decoded asset checksum mismatch: ${asset.asset}');
  }
  return decoded;
}
