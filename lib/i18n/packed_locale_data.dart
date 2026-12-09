import 'dart:collection';
import 'dart:convert';

import '../utils/packed_asset.dart';

typedef _LocaleValues = ({
  Map<String, String> languages,
  Map<String, String> territories,
  Map<String, String> scripts,
  Map<String, Map<String, Map<String, String>>> units,
  Map<String, List<String>> lists,
});

/// One lossless CLDR catalog shared by display-name and unit views.
///
/// The first read decodes only this locale. Typed values are deeply immutable,
/// preserving the old constant maps, insertion order and repeated-read identity.
/// The temporary untyped JSON maps are released after conversion.
class PackedLocaleData {
  PackedLocaleData({required this.encoded, required this.asset});

  final String encoded;
  final PackedAsset asset;
  late final _LocaleValues _values = _decode();

  Map<String, String> get languages => _values.languages;
  Map<String, String> get territories => _values.territories;
  Map<String, String> get scripts => _values.scripts;
  Map<String, Map<String, Map<String, String>>> get units => _values.units;
  Map<String, List<String>> get lists => _values.lists;

  _LocaleValues _decode() {
    final values = jsonDecode(utf8.decode(decodePackedAsset((asset, base64Decode(encoded))))) as Map<String, dynamic>;
    return (
      languages: _strings(values['languages']),
      territories: _strings(values['territories']),
      scripts: _strings(values['scripts']),
      units: Map<String, Map<String, Map<String, String>>>.unmodifiable(
        (values['units'] as Map<String, dynamic>).map(
          (unit, widths) => MapEntry(
            unit,
            Map<String, Map<String, String>>.unmodifiable(
              (widths as Map<String, dynamic>).map((width, forms) => MapEntry(width, _strings(forms))),
            ),
          ),
        ),
      ),
      lists: Map<String, List<String>>.unmodifiable(
        (values['lists'] as Map<String, dynamic>).map(
          (width, patterns) => MapEntry(width, List<String>.unmodifiable((patterns as List).cast<String>())),
        ),
      ),
    );
  }

  static Map<String, String> _strings(Object? value) =>
      Map<String, String>.unmodifiable((value as Map).cast<String, String>());
}

/// Preserve the immutable Map API without decoding any values to list keys,
/// check locale membership or read the number of supported locales.
class PackedLocaleView<V> extends UnmodifiableMapBase<String, V> {
  PackedLocaleView(this._catalogs, this._select);

  final Map<String, PackedLocaleData> _catalogs;
  final V Function(PackedLocaleData) _select;

  @override
  V? operator [](Object? key) {
    final value = _catalogs[key];
    return value == null ? null : _select(value);
  }

  @override
  Iterable<String> get keys => _catalogs.keys;

  @override
  int get length => _catalogs.length;

  @override
  bool containsKey(Object? key) => _catalogs.containsKey(key);
}
