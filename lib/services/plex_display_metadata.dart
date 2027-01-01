import '../media/media_display_criteria.dart';
import '../media/media_stream.dart';
import '../utils/json_utils.dart';

MediaDisplayCriteria? plexDisplayCriteriaFromStream(
  Map<String, dynamic>? media,
  Map<String, dynamic>? videoStream, {
  Map? part,
}) {
  if (videoStream == null) return null;

  final reportedProfile = flexibleInt(videoStream['DOVIProfile']);
  final tags = _plexDolbyCodecTags(videoStream);
  final doviProfile = reportedProfile != null && reportedProfile > 0
      ? reportedProfile
      : tags.map(dolbyVisionProfileFromCodecTag).whereType<int>().firstOrNull ?? reportedProfile;
  final tag = dolbyVisionCodecDetails(doviProfile, tags);
  final doviCompatibilityId =
      flexibleInt(videoStream['DOVIBLCompatID']) ??
      tag.compatibility ??
      (doviProfile == 8 && !flexibleBool(videoStream['DOVIELPresent'])
          ? dolbyRangeCompatibility(videoStream['videoRangeType'], videoStream['videoRange'])
          : null);
  final hasDolbyVision = _isDolbyVisionStream(videoStream, media: media, part: part);
  final transfer = _stringOrNull(videoStream['colorTrc']);
  final primaries = _stringOrNull(videoStream['colorPrimaries']);
  final matrix = _stringOrNull(videoStream['colorSpace']);
  final defaults = hasDolbyVision && doviCompatibilityId == null
      ? MediaDisplayColorType.dolbyVision.defaultTags
      : classifyMediaDisplayColor(
          isDolbyVision: hasDolbyVision,
          doviCompatibilityId: doviCompatibilityId,
          transfer: transfer,
          primaries: primaries,
          matrix: matrix,
          assumeSdr: !hasDolbyVision,
        ).defaultTags;
  final criteria = MediaDisplayCriteria.fromRaw(
    fps: videoStream['frameRate'],
    width: videoStream['width'] ?? media?['width'],
    height: videoStream['height'] ?? media?['height'],
    doviProfile: doviProfile,
    codecProfile: videoStream['profile'] ?? media?['videoProfile'],
    bitDepth: videoStream['bitDepth'],
    dolbyVisionPresent: hasDolbyVision,
    hdr10PlusPresent:
        MediaHdrType.fromTags(
              videoStream['videoRangeType'],
              videoStream['colorTrc'],
              secondary: videoStream['videoRange'],
            ) ==
            MediaHdrType.hdr10Plus ||
        plexDisplayHintTokens(videoStream, null).contains('hdr10plus'),
    doviLevel: flexibleInt(videoStream['DOVILevel']) ?? tag.level,
    doviCompatibilityId: doviCompatibilityId,
    doviBaseLayerPresent: videoStream['DOVIBLPresent'],
    doviEnhancementLayerPresent: videoStream['DOVIELPresent'],
    doviRpuPresent: videoStream['DOVIRPUPresent'],
    transfer: transfer ?? defaults.transfer,
    primaries: primaries ?? defaults.primaries,
    matrix: matrix ?? defaults.matrix,
  );
  return criteria.isUsable ? criteria : null;
}

Set<String> plexDisplayHintTokens(Map<String, dynamic> media, Map? part) {
  final text = [
    media['videoProfile'],
    media['displayTitle'],
    media['extendedDisplayTitle'],
    part?['file'],
  ].whereType<Object>().map((value) => value.toString()).join(' ');
  final lowerText = text.toLowerCase();
  final normalized = lowerText
      .replaceAll(RegExp(r'(?<![a-z0-9])hdr10\+{2,}'), 'hdr10invalid ')
      .replaceAll(RegExp(r'(?<![a-z0-9])hdr10\+(?!\+)'), 'hdr10plus ');
  return RegExp(r'[a-z0-9]+').allMatches(normalized).map((match) => match.group(0)!).toSet();
}

Iterable<String> _plexDolbyCodecTags(Map<String, dynamic> stream) sync* {
  for (final key in const ['codecID', 'codecTagString', 'codecTag', 'codec']) {
    if (stream[key] case final String value) yield value.trim();
  }
}

bool _isDolbyVisionStream(Map<String, dynamic> stream, {Map<String, dynamic>? media, Map? part}) {
  if ((flexibleInt(stream['DOVIProfile']) ?? 0) > 0 ||
      flexibleBool(stream['DOVIPresent']) ||
      flexibleBool(stream['DOVIRPUPresent']) ||
      flexibleBool(stream['DOVIELPresent'])) {
    return true;
  }
  if (isDolbyVisionRange(stream['videoRangeType']) || isDolbyVisionRange(stream['videoRange'])) return true;
  if (_plexDolbyCodecTags(stream).any(dolbyVisionCodecTagPattern.hasMatch)) return true;

  // Plex can omit DOVIProfile while retaining an explicit stream codec/profile
  // label or a DV marker in the selected media's display metadata.
  final text = [
    stream['profile'],
    stream['title'],
    stream['displayTitle'],
    stream['extendedDisplayTitle'],
    stream['videoRangeType'],
    stream['videoRange'],
    media?['videoProfile'],
    media?['displayTitle'],
    media?['extendedDisplayTitle'],
    part?['file'],
  ].whereType<Object>().map((value) => value.toString()).join(' ').toLowerCase();
  final tokens = RegExp(r'[a-z0-9]+').allMatches(text).map((match) => match.group(0)!).toSet();
  final compact = text.replaceAll(RegExp(r'[^a-z0-9]'), '');
  return compact.contains('dolbyvision') ||
      tokens.contains('dovi') ||
      tokens.contains('dolbyvision') ||
      tokens.contains('dv') ||
      tokens.contains('dvhe') ||
      tokens.contains('dvh1');
}

String? _stringOrNull(Object? value) {
  final string = value?.toString().trim();
  return string == null || string.isEmpty ? null : string;
}
