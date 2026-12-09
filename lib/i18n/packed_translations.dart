import 'dart:convert';

import '../utils/packed_asset.dart';

/// Plain translation values, packed by the canonical localization generator.
///
/// Each generated locale owns one lazy top-level instance. Keeping decoding
/// synchronous preserves direct constructors, buildSync and deferred-library
/// behavior. Copies of a translation instance share the same decoded table.
/// Null slots retain the generated class's existing parent-language fallback.
class PackedTranslationCatalog {
  PackedTranslationCatalog({
    required String locale,
    required String encoded,
    required int entryCount,
    required int length,
    required String sha256Digest,
    required int packedLength,
    required String packedSha256Digest,
  }) : _encoded = encoded,
       _entryCount = entryCount,
       _asset = PackedAsset(
         asset: 'translations:$locale',
         length: length,
         sha256Digest: sha256Digest,
         packedLength: packedLength,
         packedSha256Digest: packedSha256Digest,
       );

  final String _encoded;
  final int _entryCount;
  final PackedAsset _asset;
  late final List<String?> _values = _decode();

  String? operator [](int index) => _values[index];

  List<String?> _decode() {
    final bytes = decodePackedAsset((_asset, base64Decode(_encoded)));
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List ||
        decoded.length != _entryCount ||
        decoded.any((value) => value != null && value is! String)) {
      throw FormatException('Invalid plain translation table: ${_asset.asset}');
    }
    return List<String?>.unmodifiable(decoded.cast<String?>());
  }
}
