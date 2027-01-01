import '../utils/json_utils.dart';

typedef MediaDisplayColorTags = ({String? transfer, String? primaries, String? matrix});

enum MediaDisplayColorType {
  dolbyVision(true),
  hlg(true),
  pq(true),
  sdr(false),
  unknown(false);

  const MediaDisplayColorType(this.isHdr);

  final bool isHdr;

  MediaDisplayColorTags get defaultTags => _defaultDisplayColorTags[this]!;
}

const _defaultDisplayColorTags = <MediaDisplayColorType, MediaDisplayColorTags>{
  MediaDisplayColorType.dolbyVision: (transfer: null, primaries: null, matrix: null),
  MediaDisplayColorType.hlg: (transfer: 'arib-std-b67', primaries: 'bt2020', matrix: 'bt2020nc'),
  MediaDisplayColorType.pq: (transfer: 'smpte2084', primaries: 'bt2020', matrix: 'bt2020nc'),
  MediaDisplayColorType.sdr: (transfer: 'bt709', primaries: 'bt709', matrix: 'bt709'),
  MediaDisplayColorType.unknown: (transfer: null, primaries: null, matrix: null),
};

/// A container sample entry or RFC 6381 codec tag, independent of the
/// source's display title. Plain "dv" is also used for DV/DVCPRO video.
final dolbyVisionCodecTagPattern = RegExp(
  r'^(?:(?:dvhe|dvh1|dva1|dvav|dav1)(?:[./]|$)|(?:dolby[-_ ]?vision|dovi)$)',
  caseSensitive: false,
);

/// Structured range labels can survive when the numeric profile is missing.
bool isDolbyVisionRange(Object? value) => const {
  'dovi',
  'doviinvalid',
  'doviwithel',
  'doviwithelhdr10plus',
  'doviwithhdr10',
  'doviwithhdr10plus',
  'doviwithhlg',
  'doviwithsdr',
}.contains(value?.toString().trim().toLowerCase());

/// Only a Dolby-specific range can identify a missing Profile 8 base.
/// Treat the two server fields as peers and reject contradictory labels.
int? dolbyRangeCompatibility(Object? type, Object? range) {
  int? id;
  bool dolby = false;
  for (final value in [type, range]) {
    final label = value?.toString().trim().toLowerCase();
    final current = switch (label) {
      'doviwithhdr10' || 'doviwithhdr10plus' || 'hdr10' || 'hdr 10' || 'hdr10+' || 'hdr10plus' => 1,
      'doviwithsdr' || 'sdr' => 2,
      'doviwithhlg' || 'hlg' => 4,
      'doviinvalid' || 'doviwithel' || 'doviwithelhdr10plus' => 0,
      _ => null,
    };
    if (current == null) continue;
    if (current == 0 || (id != null && current != id)) return null;
    id = current;
    dolby |= isDolbyVisionRange(label);
  }
  return dolby ? id : null;
}

final _dolbyVisionCodecProfile = RegExp(
  r'^(?:dvhe|dvh1|dva1|dvav|dav1)\.([0-9]{2})\.[0-9]{2}(?:[./]|$)',
  caseSensitive: false,
);

int? dolbyVisionProfileFromCodecTag(Object? tag) {
  final profile = _dolbyVisionCodecProfile.firstMatch(tag?.toString().trim() ?? '')?[1];
  return profile == null ? null : int.parse(profile);
}

/// A Dolby codec string carries a level. The optional slash-separated
/// registered brand identifies the compatible base, independently of level.
/// Never combine a brand from one profile with another profile's level.
final _dolbyCodecDetails = RegExp(
  r'^(dvhe|dvh1|dav1)\.([0-9]{2})\.([0-9]{2})(?:/([a-z0-9]{4}))?$',
  caseSensitive: false,
);

({int? level, int? compatibility}) dolbyVisionCodecDetails(int? profile, Iterable<Object?> tags) {
  const unknown = (level: null, compatibility: null);
  if (profile == null) return unknown;
  int? level;
  int? compatibility;
  for (final tag in tags.whereType<String>()) {
    final match = _dolbyCodecDetails.firstMatch(tag.trim().toLowerCase());
    if (match == null) continue;
    final signalled = int.parse(match[2]!);
    final currentLevel = int.parse(match[3]!);
    if (signalled != profile || currentLevel == 0 || (level != null && level != currentLevel)) return unknown;
    level = currentLevel;
    final id = switch ((match[1], profile, match[4])) {
      ('dvh1' || 'dvhe', 8, 'db1p') || ('dav1', 10, 'db1p') => 1,
      ('dvh1' || 'dvhe', 8, 'db2g') => 2,
      ('dvh1' || 'dvhe', 8, 'db4g' || 'db4h') || ('dav1', 10, 'db4h') => 4,
      _ => null,
    };
    if (id != null && compatibility != null && id != compatibility) return unknown;
    compatibility ??= id;
  }
  return (level: level, compatibility: compatibility);
}

/// Classifies already-extracted display metadata without relying on a backend
/// JSON shape. Compatibility IDs describe the Dolby Vision base layer.
MediaDisplayColorType classifyMediaDisplayColor({
  bool isDolbyVision = false,
  int? doviCompatibilityId,
  String? range,
  String? transfer,
  String? primaries,
  String? matrix,
  bool assumeSdr = false,
}) {
  final tags = _normalizedColorTags([range, transfer]);
  // The Dolby configuration record describes the base layer more exactly
  // than its container color hints, which often include the DV transfer.
  if (doviCompatibilityId == 2) return MediaDisplayColorType.sdr;
  if (doviCompatibilityId == 4) return MediaDisplayColorType.hlg;
  if (doviCompatibilityId == 1 || doviCompatibilityId == 6) return MediaDisplayColorType.pq;
  if (tags.contains('hlg') || tags.contains('arib')) {
    return MediaDisplayColorType.hlg;
  }
  if (tags.contains('hdr') || tags.contains('pq') || tags.contains('smpte2084') || tags.contains('st2084')) {
    return MediaDisplayColorType.pq;
  }
  if (isDolbyVision) return MediaDisplayColorType.dolbyVision;
  // Color gamut and matrix alone cannot distinguish HDR from wide-gamut SDR.
  final transferTag = _normalizedColorTags([transfer]);
  if (tags.contains('sdr') ||
      tags.contains('bt709') ||
      const {'bt202010', 'bt202012'}.contains(transferTag) ||
      _normalizedColorTags([primaries, matrix]).contains('bt709') ||
      assumeSdr) {
    return MediaDisplayColorType.sdr;
  }
  return MediaDisplayColorType.unknown;
}

/// Backend-neutral description of a source's video stream as the server
/// reports it. Display matching itself reads the stream from mpv, as
/// demuxed and then as decoded (server metadata is missing or wrong for
/// transcodes and Live TV, and cannot see what the filter chain does to the
/// rate); this feeds the HDR classification of stream details and
/// ExoPlayer's pre-open switch, which has no stream of its own to read
/// before it creates its renderers.
class MediaDisplayCriteria {
  final double? fps;
  final int? width;
  final int? height;
  final int? doviProfile;
  final String? codecProfile;
  final int? bitDepth;

  /// Positive Dolby Vision evidence without a reliable numeric profile.
  final bool dolbyVisionPresent;

  /// A hint about the selected source, independent of Dolby Vision and PQ.
  /// Never evidence that the output retained the ST 2094-40 payload.
  final bool hdr10PlusPresent;
  final int? doviLevel;
  final int? doviCompatibilityId;
  final bool? doviBaseLayerPresent;
  final bool? doviEnhancementLayerPresent;
  final bool? doviRpuPresent;
  final String? transfer;
  final String? primaries;
  final String? matrix;

  const MediaDisplayCriteria({
    this.fps,
    this.width,
    this.height,
    this.doviProfile,
    this.codecProfile,
    this.bitDepth,
    this.dolbyVisionPresent = false,
    this.hdr10PlusPresent = false,
    this.doviLevel,
    this.doviCompatibilityId,
    this.doviBaseLayerPresent,
    this.doviEnhancementLayerPresent,
    this.doviRpuPresent,
    this.transfer,
    this.primaries,
    this.matrix,
  });

  factory MediaDisplayCriteria.fromRaw({
    Object? fps,
    Object? width,
    Object? height,
    Object? doviProfile,
    Object? codecProfile,
    Object? bitDepth,
    bool dolbyVisionPresent = false,
    bool hdr10PlusPresent = false,
    Object? doviLevel,
    Object? doviCompatibilityId,
    Object? doviBaseLayerPresent,
    Object? doviEnhancementLayerPresent,
    Object? doviRpuPresent,
    Object? transfer,
    Object? primaries,
    Object? matrix,
  }) {
    return MediaDisplayCriteria(
      fps: flexibleDouble(fps),
      width: flexibleInt(width),
      height: flexibleInt(height),
      doviProfile: flexibleInt(doviProfile),
      codecProfile: _stringOrNull(codecProfile),
      bitDepth: flexibleInt(bitDepth),
      dolbyVisionPresent: dolbyVisionPresent || (flexibleInt(doviProfile) ?? 0) > 0,
      hdr10PlusPresent: hdr10PlusPresent,
      doviLevel: flexibleInt(doviLevel),
      doviCompatibilityId: flexibleInt(doviCompatibilityId),
      doviBaseLayerPresent: flexibleBoolNullable(doviBaseLayerPresent),
      doviEnhancementLayerPresent: flexibleBoolNullable(doviEnhancementLayerPresent),
      doviRpuPresent: flexibleBoolNullable(doviRpuPresent),
      transfer: _stringOrNull(transfer),
      primaries: _stringOrNull(primaries),
      matrix: _stringOrNull(matrix),
    );
  }

  bool get hasDimensions => (width ?? 0) > 0 && (height ?? 0) > 0;

  bool get hasFrameRate => (fps ?? 0) > 0;

  bool get hasDisplayMetadata =>
      dolbyVisionPresent || (doviProfile ?? 0) > 0 || _hasValue(transfer) || _hasValue(primaries) || _hasValue(matrix);

  /// True when the server supplied a DV profile or another explicit DV marker.
  /// Generic color tags alone cannot distinguish DV from HDR10/HLG.
  bool get hasDolbyVision => dolbyVisionPresent || (doviProfile ?? 0) > 0;

  /// Whether the server said enough to describe a stream. A positive Dolby
  /// Vision marker is sufficient for compatibility routing even when a
  /// server omitted dimensions and frame rate; other display classifications
  /// still need a rate or dimensions plus color metadata.
  bool get isUsable =>
      hasDolbyVision ||
      hasFrameRate ||
      (hasDimensions && hasDisplayMetadata) ||
      codecProfile != null ||
      bitDepth != null;

  MediaDisplayColorType get colorType => classifyMediaDisplayColor(
    isDolbyVision: hasDolbyVision,
    doviCompatibilityId: doviCompatibilityId,
    transfer: transfer,
    primaries: primaries,
    matrix: matrix,
  );

  bool get isHdr => colorType.isHdr;
}

String? _stringOrNull(Object? value) {
  final string = value?.toString().trim();
  return string == null || string.isEmpty ? null : string;
}

bool _hasValue(String? value) => value != null && value.isNotEmpty;

String _normalizedColorTags(List<String?> tags) =>
    tags.whereType<String>().join(' ').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
