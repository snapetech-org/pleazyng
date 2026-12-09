import 'dart:async' show unawaited;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/app_logger.dart';
import '../utils/bundled_font_manifest.g.dart';
import '../utils/packed_asset.dart';

typedef _PreparedFont = ({Uint8List bytes, String? path});

/// The same original fonts serve libass, EPUB, PDF and Linux UI fallback.
/// Only the packed form ships. Decoding and cache verification run away from
/// the UI isolate, and overlapping consumers share one operation per font.
/// Bytes are released after callers finish; the service retains no large font
/// buffers. A missing/purged/corrupt cache is rebuilt from the bundled asset.
class BundledFonts {
  static const assets = bundledFontAssets;
  static const families = ['Go Noto Current', 'Go Noto Current Hangul'];
  static final _inFlight = <PackedAsset, Future<_PreparedFont>>{};
  static Future<void>? _uiRegistration;
  static AssetBundle _bundle = rootBundle;

  static String fileName(PackedAsset font) => p.basename(font.asset).replaceFirst(RegExp(r'\.xz$'), '');

  static Future<ByteData> load(PackedAsset font) async => ByteData.sublistView((await _prepare(font)).bytes);

  /// Native players require a real file. Other consumers can still use the
  /// verified bytes if cache storage is temporarily unavailable.
  static Future<File> file(PackedAsset font) async {
    final result = await _prepare(font);
    if (result.path == null) throw const FileSystemException('Bundled font cache is not writable');
    return File(result.path!);
  }

  static Future<_PreparedFont> _prepare(PackedAsset font) {
    if (!assets.contains(font)) throw ArgumentError.value(font.asset, 'font', 'Not a bundled font');
    return _inFlight.putIfAbsent(font, () async {
      try {
        String? cachePath;
        try {
          final temporary = await getTemporaryDirectory();
          cachePath = p.join(temporary.path, 'subtitle_fonts', fileName(font));
        } catch (error, stackTrace) {
          appLogger.w('Bundled font cache is unavailable', error: error, stackTrace: stackTrace);
        }
        if (cachePath != null) {
          final cached = await compute(_readCachedFont, (font, cachePath));
          if (cached != null) return (bytes: cached, path: cachePath);
        }
        final packed = await _bundle.load(font.asset);
        return await compute(_decodeAndCacheFont, (
          font,
          packed.buffer.asUint8List(packed.offsetInBytes, packed.lengthInBytes),
          cachePath,
        ));
      } finally {
        // Failed work is retryable; no failed future or 16 MB font buffer is
        // retained for the rest of the process.
        unawaited(_inFlight.remove(font));
      }
    });
  }

  /// Linux's minimal fontconfig installations need these before localized UI
  /// is displayed. The other platforms keep their existing system UI fonts;
  /// they decode the bundled fonts lazily for subtitles, reading or export.
  static Future<void> registerUiFallbacks() {
    return _uiRegistration ??= _registerUiFallbacks().catchError((Object error, StackTrace stackTrace) {
      _uiRegistration = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  static Future<void> _registerUiFallbacks() async {
    // Sequential loads bound peak decoder memory on small Linux TV devices.
    for (var i = 0; i < assets.length; i++) {
      await (FontLoader(families[i])..addFont(load(assets[i]))).load();
    }
  }

  @visibleForTesting
  static void resetForTesting({AssetBundle? bundle}) {
    _inFlight.clear();
    _uiRegistration = null;
    _bundle = bundle ?? rootBundle;
  }
}

Uint8List? _readCachedFont((PackedAsset, String) input) {
  final (font, path) = input;
  try {
    if (FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.file) return null;
    final file = File(path);
    if (file.lengthSync() != font.length) return null;
    final bytes = file.readAsBytesSync();
    return font.matches(bytes) ? bytes : null;
  } on FileSystemException {
    return null;
  }
}

_PreparedFont _decodeAndCacheFont((PackedAsset, Uint8List, String?) input) {
  final (font, packed, cachePath) = input;
  final bytes = decodePackedAsset((font, packed));
  if (cachePath == null) return (bytes: bytes, path: null);
  Directory? staging;
  try {
    final target = File(cachePath);
    target.parent.createSync(recursive: true);
    // A private same-filesystem directory avoids partial fonts and collisions
    // between background Flutter engines. libass never sees the staging file.
    staging = target.parent.parent.createTempSync('.pleazyng-font-');
    final pending = File(p.join(staging.path, 'font.ttf'));
    pending.writeAsBytesSync(bytes, flush: true);
    pending.renameSync(target.path);
    return (bytes: bytes, path: target.path);
  } on FileSystemException {
    return (bytes: bytes, path: null);
  } finally {
    try {
      staging?.deleteSync(recursive: true);
    } on FileSystemException {
      // A failed cleanup cannot invalidate the already-verified font bytes.
    }
  }
}
