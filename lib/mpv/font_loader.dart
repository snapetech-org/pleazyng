import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../services/bundled_fonts.dart';
import '../utils/app_logger.dart';
import '../utils/packed_asset.dart';

/// Packed metadata and the original file name libass sees. The shared loader
/// verifies the full SHA-256, including when an older cache has the same size.
class SubtitleFont {
  const SubtitleFont(this.packed);

  final PackedAsset packed;
  String get asset => packed.asset;
  String get fileName => BundledFonts.fileName(packed);
  int get length => packed.length;
}

/// Extracts font files from Flutter assets to the cache directory for
/// comprehensive Unicode coverage (including CJK and Hangul characters) for
/// libass subtitles.
///
/// GoNotoCurrent (the primary font) covers every common script except Korean,
/// and the Android libmpv build has no fontconfig/system-font fallback, so
/// libass can only find glyphs in this directory. libass only considers fonts
/// whose name-table family equals the requested `sub-font` ([fontName]) and
/// then picks, per codepoint, the candidate that has the glyph. The Hangul
/// companion next to the primary therefore carries the primary's family name
/// (not its upstream one) and exactly the codepoints the primary lacks: the
/// 11172 Hangul syllables. It is generated from GoNotoKurrent-Regular
/// (satbyy/go-noto-universal v7.0) by
/// `scripts/codegen/generate_hangul_subtitle_font.py`, which also verifies
/// those invariants (`--check`).
class SubtitleFontLoader {
  static const String _fontName = 'Go Noto Current-Regular';

  /// Font files extracted to the subtitle fonts directory, in extraction order:
  /// the primary, then its Hangul-syllable companion (see class docs).
  static final List<SubtitleFont> fonts = List.unmodifiable(BundledFonts.assets.map(SubtitleFont.new));

  /// In-memory cache of the resolved font directory. The filesystem work
  /// (temp dir lookup, hashing, asset extraction) is idempotent per process.
  /// Warm calls only stat the files; a purged cache is extracted again.
  static Future<String?>? _cachedFontDir;

  static Future<String?> loadSubtitleFont() async {
    final cached = _cachedFontDir;
    if (cached != null) {
      final directory = await cached;
      if (directory != null) {
        var complete = true;
        for (final font in fonts) {
          final stat = await File(path.join(directory, font.fileName)).stat();
          if (stat.type != FileSystemEntityType.file || stat.size != font.length) {
            complete = false;
            break;
          }
        }
        if (complete) return directory;
      }
      if (identical(_cachedFontDir, cached)) _cachedFontDir = null;
    }
    return _cachedFontDir ??= _loadSubtitleFontOnce();
  }

  /// Forget the resolved directory so the next [loadSubtitleFont] re-runs the
  /// extraction against the current temp directory.
  @visibleForTesting
  static void resetForTesting() {
    _cachedFontDir = null;
    BundledFonts.resetForTesting();
  }

  static Future<String?> _loadSubtitleFontOnce() async {
    try {
      final cacheDir = await getTemporaryDirectory();
      final fontDir = Directory(path.join(cacheDir.path, 'subtitle_fonts'));
      await fontDir.create(recursive: true);

      // libass scans this directory. Remove old companions and interrupted
      // legacy writes; the shared cache verifies/replaces the current names.
      final expected = {for (final font in fonts) font.fileName};
      await for (final entry in fontDir.list(followLinks: false)) {
        final name = path.basename(entry.path);
        if (entry is! File || !expected.contains(name)) {
          await entry.delete(recursive: true);
        }
      }

      for (final font in fonts) {
        await BundledFonts.file(font.packed);
      }

      return fontDir.path;
    } catch (e, st) {
      _cachedFontDir = null;
      appLogger.w('Failed to load subtitle font', error: e, stackTrace: st);
      return null;
    }
  }

  static String get fontName => _fontName;
}
