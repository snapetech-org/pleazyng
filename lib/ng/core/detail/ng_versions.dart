import 'package:flutter/foundation.dart';

import '../../../media/media_item.dart';
import '../../../media/media_stream.dart';
import '../../../media/media_version.dart';
import '../media/ng_format.dart';
import '../titles/title_group.dart';

/// Where a copy came from, when its file name says (S2 movie-two4k: "Remux" and "WEB" tags).
enum NgSourceKind { remux, web, disc }

final RegExp _remux = RegExp(r'(^|[^a-z])remux([^a-z]|$)', caseSensitive: false);
final RegExp _web = RegExp(r'(^|[^a-z])(web-?dl|web-?rip|web)([^a-z]|$)', caseSensitive: false);
final RegExp _disc = RegExp(r'(^|[^a-z])(blu-?ray|bdrip|brrip|bd)([^a-z]|$)', caseSensitive: false);

/// The source of [version] from its file names, or null when they don't say.
NgSourceKind? ngSourceKindOf(MediaVersion? version) {
  if (version == null) return null;
  for (final part in version.parts) {
    final file = part.file;
    if (file == null) continue;
    final base = file.split(RegExp(r'[\\/]')).last.replaceAll('.', ' ');
    if (_remux.hasMatch(base)) return NgSourceKind.remux;
    if (_web.hasMatch(base)) return NgSourceKind.web;
    if (_disc.hasMatch(base)) return NgSourceKind.disc;
  }
  return null;
}

Iterable<MediaStream> _streams(MediaVersion version, MediaStreamKind kind) sync* {
  for (final part in version.parts) {
    for (final stream in part.streams) {
      if (stream.kind == kind) yield stream;
    }
  }
}

/// The channel layout word of a stream ("7.1", "5.1", "Stereo" is left to the caller as 2.0).
String? ngChannelsWord(int? channels) => switch (channels) {
  null || 0 => null,
  1 => '1.0',
  2 => '2.0',
  6 => '5.1',
  7 => '6.1',
  8 => '7.1',
  _ => '$channels ch',
};

/// The sound of [version] in TV-SPEC words, technical tokens only ("Atmos 7.1", "Dolby Digital 5.1",
/// "DTS-HD MA 5.1"); null when the server sent no audio streams.
String? ngAudioWords(MediaVersion version) {
  final audio = _streams(version, MediaStreamKind.audio).toList();
  if (audio.isEmpty) return null;
  final main = audio.firstWhere((s) => s.isDefault, orElse: () => audio.first);
  final text = [main.codec, main.title, main.displayTitle].whereType<String>().join(' ').toLowerCase();
  final codec = (main.codec ?? '').toLowerCase();
  final channels = ngChannelsWord(main.channels);
  final String name;
  if (text.contains('atmos')) {
    // Always "Atmos" (R3: the Dolby Vision picture word already says Dolby; "Dolby · Dolby Atmos" repeats it).
    name = 'Atmos';
  } else if (text.contains('dts:x') || text.contains('dts-x')) {
    name = 'DTS:X';
  } else {
    name = switch (codec) {
      'truehd' => 'TrueHD',
      'eac3' => 'DD+',
      'ac3' => 'Dolby Digital',
      'dca' || 'dts' => text.contains('ma') ? 'DTS-HD MA' : 'DTS',
      'aac' => 'AAC',
      'flac' => 'FLAC',
      'opus' => 'Opus',
      'mp3' => 'MP3',
      'pcm' => 'PCM',
      _ => codec.toUpperCase(),
    };
  }
  if (name.isEmpty) return channels;
  return channels == null ? name : '$name $channels';
}

/// Describe the source without assuming a particular HDR subtype.
String? ngRangeWord(NgCopyFormat format, MediaVersion? version) {
  if (version == null) return null;
  final video = _streams(version, MediaStreamKind.video).firstOrNull;
  if (video == null) return null;
  return switch (format.dynamicRange) {
    NgDynamicRange.dolbyVision => 'Dolby Vision',
    NgDynamicRange.hdr => video.hdrType?.label ?? 'HDR',
    null => 'SDR',
  };
}

/// One way to play a title: one version ([mediaIndex]) of one copy.
@immutable
class NgVersionOption {
  const NgVersionOption({
    required this.copy,
    required this.mediaIndex,
    required this.version,
    required this.format,
    required this.stereo3d,
    this.source,
  });

  final MediaItem copy;
  final int mediaIndex;
  final MediaVersion? version;
  final NgCopyFormat format;
  final bool stereo3d;
  final NgSourceKind? source;

  String get key => '${copy.globalKey}#$mediaIndex';

  /// The resolution word, or null when unknown.
  /// [resolutionWord] without plain 1080p, which is never shown on the detail pages.
  String? get quietResolutionWord => format.resolution == null ? null : ngQuietResolutionWord(format.resolution!);

  String? get resolutionWord => format.resolution == null ? null : ngResolutionWord(format.resolution!);

  /// The edition name, when the copy has one.
  String? get edition {
    final e = copy.editionTitle?.trim();
    return e == null || e.isEmpty ? null : e;
  }

  /// The resume fraction of this copy, when it is in progress.
  double? get progress {
    final offset = copy.viewOffsetMs ?? 0;
    final duration = copy.durationMs ?? 0;
    if (offset <= 0 || duration <= 0) return null;
    return (offset / duration).clamp(0.0, 1.0);
  }
}

/// Every way to play [group], best first: copies in the group's order (4K, 1080p, ..., 3D last), each copy's
/// versions by resolution. A 3D version always sorts after every 2D one.
List<NgVersionOption> ngVersionOptions(TitleGroup group) {
  final out = <NgVersionOption>[];
  for (final copy in group.copies) {
    final versions = copy.item.mediaVersions;
    if (versions == null || versions.isEmpty) {
      out.add(
        NgVersionOption(
          copy: copy.item,
          mediaIndex: 0,
          version: null,
          format: const NgCopyFormat(),
          stereo3d: copy.isStereo3d,
        ),
      );
      continue;
    }
    for (var i = 0; i < versions.length; i++) {
      final format = NgCopyFormat.of(versions[i], libraryTitle: copy.item.libraryTitle);
      out.add(
        NgVersionOption(
          copy: copy.item,
          mediaIndex: i,
          version: versions[i],
          format: format,
          stereo3d: copy.isStereo3d || format.is3D,
          source: ngSourceKindOf(versions[i]),
        ),
      );
    }
  }
  int rank(NgVersionOption o) => (o.stereo3d ? 100 : 0) + (o.format.resolution?.index ?? NgResolution.values.length);
  final indexed = [for (var i = 0; i < out.length; i++) (i, out[i])];
  indexed.sort((a, b) {
    final r = rank(a.$2).compareTo(rank(b.$2));
    return r != 0 ? r : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// The option to focus first: the copy last played (with progress or the latest view), else the viewer's
/// remembered choice ([preferredKey]), else the first one; never a 3D option unless there is nothing else.
NgVersionOption? ngStartOption(List<NgVersionOption> options, {String? preferredKey}) {
  if (options.isEmpty) return null;
  NgVersionOption? best;
  var bestAt = -1;
  for (final o in options) {
    if (o.stereo3d) continue;
    final at = o.copy.lastViewedAt ?? 0;
    if (o.progress != null && at >= bestAt) {
      best = o;
      bestAt = at;
    }
  }
  if (best != null) return best;
  final preferred = options.where((o) => o.key == preferredKey && !o.stereo3d).firstOrNull;
  if (preferred != null) return preferred;
  return options.firstWhere((o) => !o.stereo3d, orElse: () => options.first);
}
