// ignore_for_file: prefer_initializing_formals
// Keep the public named constructor arguments stable for generated locale catalogs.
import 'dart:convert';

import '../utils/packed_asset.dart';

abstract class _PackedCatalog {
  _PackedCatalog({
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

  List<dynamic> _decodeEntries() {
    final bytes = decodePackedAsset((_asset, base64Decode(_encoded)));
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List || decoded.length != _entryCount) {
      throw FormatException('Invalid translation table: ${_asset.asset}');
    }
    return decoded;
  }
}

/// Literal translation values from the canonical localization generator.
///
/// Each generated locale owns one lazy top-level instance. Synchronous decoding
/// preserves direct constructors, buildSync and deferred-library behavior.
/// Copies share decoded tables; null slots retain the parent-language fallback.
class PackedTranslationCatalog extends _PackedCatalog {
  PackedTranslationCatalog({
    required super.locale,
    required super.encoded,
    required super.entryCount,
    required super.length,
    required super.sha256Digest,
    required super.packedLength,
    required super.packedSha256Digest,
  });

  late final List<String?> _values = _decode();

  String? operator [](int index) => _values[index];

  List<String?> _decode() {
    final decoded = _decodeEntries();
    if (decoded.any((value) => value != null && value is! String)) {
      throw FormatException('Invalid literal translation table: ${_asset.asset}');
    }
    return List<String?>.unmodifiable(decoded.cast<String?>());
  }
}

/// Simple interpolation templates: literal strings and integer argument indexes.
///
/// No expression, plural rule or formatting function is evaluated from data.
/// Restricted feature templates live in separate generated catalogs, guarded by
/// the same compile-time Store flag as their typed caller methods.
class PackedTranslationTemplateCatalog extends _PackedCatalog {
  PackedTranslationTemplateCatalog({
    required super.locale,
    required super.encoded,
    required super.entryCount,
    required super.length,
    required super.sha256Digest,
    required super.packedLength,
    required super.packedSha256Digest,
  });

  late final List<List<Object>?> _values = _decode();

  List<Object>? operator [](int index) => _values[index];

  List<List<Object>?> _decode() {
    return List<List<Object>?>.unmodifiable(
      _decodeEntries().map((value) {
        if (value == null) return null;
        if (value is! List || value.any((part) => part is! String && (part is! int || part < 0))) {
          throw FormatException('Invalid translation template: ${_asset.asset}');
        }
        return List<Object>.unmodifiable(value.cast<Object>());
      }),
    );
  }
}

/// Render only direct parameter interpolation, in the original locale's order.
///
/// Arguments are not pre-converted or substituted as text. Repeated references
/// call toString repeatedly, unused parameters are untouched, exceptions stop
/// evaluation at the same placeholder, and marker-like user text stays literal.
String formatPackedTranslation(List<Object> parts, List<Object> arguments) {
  if (parts.length == 1 && parts.single is String) return parts.single as String;
  final output = StringBuffer();
  for (final part in parts) {
    switch (part) {
      case final int index:
        output.write(arguments[index]);
      case final String literal:
        output.write(literal);
      default:
        throw const FormatException('Invalid translation template part');
    }
  }
  return output.toString();
}
