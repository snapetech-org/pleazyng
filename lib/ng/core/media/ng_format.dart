import 'package:flutter/foundation.dart';

import '../../../media/media_item.dart';
import '../../../media/media_stream.dart';
import '../../../media/media_version.dart';

/// The four resolution words the TV UI uses (TV-SPEC §5), best first.
enum NgResolution { uhd, fullHd, hd, sd }

/// Dynamic range worth naming; SDR names nothing.
enum NgDynamicRange { dolbyVision, hdr }

/// The resolution word of [version]: 4K at 2160 lines or wider than 3200, then 1080p, 720p, SD.
NgResolution? ngResolutionOf(MediaVersion version) {
  final width = version.width ?? 0;
  final height = version.resolutionHeight ?? 0;
  if (width == 0 && height == 0) return null;
  if (height >= 2000 || width > 3200) return NgResolution.uhd;
  if (height >= 1000 || width >= 1900) return NgResolution.fullHd;
  if (height >= 700 || width >= 1260) return NgResolution.hd;
  return NgResolution.sd;
}

final _stereoMarker = RegExp(
  r'(^|[^a-z0-9])(3d|h-?sbs|f-?sbs|sbs|h-?ou|h-?tab|tab|mvc)([^a-z0-9]|$)',
  caseSensitive: false,
);

/// Whether [version] is a 3D copy: its edition name or a file name carries a 3D marker
/// (3D, SBS, HSBS, OU, TAB, MVC), or it sits in a library whose name says 3D.
bool ngIs3D(MediaVersion version, {String? libraryTitle}) {
  if (libraryTitle != null &&
      _stereoMarker.hasMatch(libraryTitle.replaceAll(RegExp('(?<=[a-z])(?=3d)', caseSensitive: false), ' '))) {
    return true;
  }
  final name = version.name;
  if (name != null && _stereoMarker.hasMatch(name)) return true;
  for (final part in version.parts) {
    final file = part.file;
    if (file == null) continue;
    final base = file.split(RegExp(r'[\\/]')).last;
    if (_stereoMarker.hasMatch(base.replaceAll('.', ' '))) return true;
  }
  return false;
}

Iterable<MediaStream> _streams(MediaVersion version, MediaStreamKind kind) sync* {
  for (final part in version.parts) {
    for (final stream in part.streams) {
      if (stream.kind == kind) yield stream;
    }
  }
}

bool _audioMentions(MediaStream stream, bool Function(String text) test) =>
    [stream.codec, stream.title, stream.displayTitle].whereType<String>().map((v) => v.toLowerCase()).any(test);

/// The format facts of one copy.
@immutable
class NgCopyFormat {
  const NgCopyFormat({this.resolution, this.dynamicRange, this.is3D = false, this.atmos = false, this.dtsX = false});

  final NgResolution? resolution;
  final NgDynamicRange? dynamicRange;
  final bool is3D;
  final bool atmos;
  final bool dtsX;

  factory NgCopyFormat.of(MediaVersion version, {String? libraryTitle}) {
    final video = version.playbackVideo();
    final range = video == null
        ? null
        : video.dolbyVision
        ? NgDynamicRange.dolbyVision
        : video.hdr
        ? NgDynamicRange.hdr
        : null;
    final audio = _streams(version, MediaStreamKind.audio).toList();
    return NgCopyFormat(
      resolution: ngResolutionOf(version),
      dynamicRange: range,
      is3D: ngIs3D(version, libraryTitle: libraryTitle),
      atmos: audio.any((s) => _audioMentions(s, (text) => text.contains('atmos'))),
      dtsX: audio.any((s) => _audioMentions(s, (text) => text.contains('dts:x') || text.contains('dts-x'))),
    );
  }
}

/// What a title's copies add up to, in TV-SPEC §5 terms: the best 2D copy's resolution (any copy when
/// all are 3D), whether any copy is 3D, and the best copy's range and audio.
@immutable
class NgTitleFormat {
  const NgTitleFormat({this.best, this.any3D = false, this.copies = 0});

  static const empty = NgTitleFormat();

  /// The copy that plays by default (best non-3D resolution), or null when nothing is known.
  final NgCopyFormat? best;
  final bool any3D;
  final int copies;

  NgResolution? get resolution => best?.resolution;

  factory NgTitleFormat.of(MediaItem item) {
    final versions = item.mediaVersions;
    if (versions == null || versions.isEmpty) return empty;
    final formats = [for (final v in versions) NgCopyFormat.of(v, libraryTitle: item.libraryTitle)];
    final flat = formats.where((f) => !f.is3D).toList();
    final pool = flat.isNotEmpty ? flat : formats;
    NgCopyFormat? best;
    for (final f in pool) {
      if (best == null || _rank(f.resolution) < _rank(best.resolution)) best = f;
    }
    return NgTitleFormat(best: best, any3D: formats.any((f) => f.is3D), copies: formats.length);
  }

  static int _rank(NgResolution? r) => r?.index ?? NgResolution.values.length;
}

/// The resolution word (TV-SPEC §5). Technical tokens, the same in every language.
String ngResolutionWord(NgResolution resolution) => switch (resolution) {
  NgResolution.uhd => '4K',
  NgResolution.fullHd => '1080p',
  NgResolution.hd => '720p',
  NgResolution.sd => 'SD',
};

/// The resolution word where it is shown at all: plain 1080p is silent everywhere (Nick), so null for it.
String? ngQuietResolutionWord(NgResolution resolution) =>
    resolution == NgResolution.fullHd ? null : ngResolutionWord(resolution);

/// The 3D word.
const String ngThreeDWord = '3D';
