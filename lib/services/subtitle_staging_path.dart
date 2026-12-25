import 'package:path/path.dart' as p;

/// Makes a bounded, per-item filename for app-owned subtitle staging.
///
/// The suffix and archive extension remain intact so ZIP/TAR detection still
/// works, even when an incoming basename is too long for the target filesystem.
String stagedSubtitleFileName(int batchId, int itemIndex, String sourcePath) {
  final basename = p.basename(sourcePath).replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '_');
  final lowercase = basename.toLowerCase();
  final extension = lowercase.endsWith('.tar.gz') ? basename.substring(basename.length - 7) : p.extension(basename);
  final stem = extension.isEmpty ? basename : basename.substring(0, basename.length - extension.length);
  final prefix = '${batchId}_$itemIndex';
  final maximumStemLength = (255 - prefix.length - 1 - extension.length).clamp(1, 255).toInt();
  final boundedStem = stem.substring(0, stem.length.clamp(0, maximumStemLength).toInt());
  return '${prefix}_${boundedStem.isEmpty ? 'subtitle' : boundedStem}$extension';
}
