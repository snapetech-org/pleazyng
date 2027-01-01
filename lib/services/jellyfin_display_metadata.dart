import '../media/media_display_criteria.dart';
import '../media/media_stream.dart' show MediaHdrType;
import '../utils/json_utils.dart';

MediaDisplayCriteria? jellyfinDisplayCriteriaFromStream(
  Map<String, dynamic> source,
  Map<String, dynamic>? videoStream,
) {
  if (videoStream == null) return null;

  final doviProfile = jellyfinDolbyVisionProfile(videoStream);
  final dolbyVisionPresent = jellyfinVideoStreamIsDolbyVision(videoStream);
  final videoRangeType = videoStream['VideoRangeType']?.toString().trim().toLowerCase();
  final title = _jellyfinDolbyTitle(videoStream);
  final tag = dolbyVisionCodecDetails(doviProfile, _jellyfinDolbyCodecTags(videoStream));
  final doviCompatibilityId =
      flexibleInt(videoStream['DvBlSignalCompatibilityId']) ??
      tag.compatibility ??
      (doviProfile == 8 && !flexibleBool(videoStream['ElPresentFlag'] ?? videoStream['DvElPresentFlag'])
          ? dolbyRangeCompatibility(videoRangeType, videoStream['VideoRange']) ?? (title?.$1 == 8 ? title?.$2 : null)
          : null);
  final videoRange = videoStream['VideoRange']?.toString().toLowerCase();
  final transfer = _stringOrNull(videoStream['ColorTransfer']);
  final primaries = _stringOrNull(videoStream['ColorPrimaries']);
  final matrix = _stringOrNull(videoStream['ColorSpace']);
  final range = '${videoRangeType ?? ''} ${videoRange ?? ''}';
  final defaults = dolbyVisionPresent && doviCompatibilityId == null
      ? MediaDisplayColorType.dolbyVision.defaultTags
      : classifyMediaDisplayColor(
          isDolbyVision: dolbyVisionPresent,
          doviCompatibilityId: doviCompatibilityId,
          range: range,
          transfer: transfer,
          primaries: primaries,
          matrix: matrix,
          assumeSdr: range.trim().isEmpty,
        ).defaultTags;
  final criteria = MediaDisplayCriteria.fromRaw(
    fps: videoStream['RealFrameRate'] ?? videoStream['AverageFrameRate'],
    width: videoStream['Width'] ?? source['Width'],
    height: videoStream['Height'] ?? source['Height'],
    doviProfile: doviProfile,
    codecProfile: videoStream['Profile'],
    bitDepth: videoStream['BitDepth'],
    dolbyVisionPresent: dolbyVisionPresent,
    hdr10PlusPresent:
        const {'doviwithhdr10plus', 'doviwithelhdr10plus'}.contains(videoRangeType) ||
        MediaHdrType.fromTags(videoRangeType, videoStream['ColorTransfer'], secondary: videoStream['VideoRange']) ==
            MediaHdrType.hdr10Plus,
    doviLevel: flexibleInt(videoStream['DvLevel']) ?? tag.level,
    doviCompatibilityId: doviCompatibilityId,
    doviBaseLayerPresent: videoStream['BlPresentFlag'] ?? videoStream['DvBlPresentFlag'],
    doviEnhancementLayerPresent: videoStream['ElPresentFlag'] ?? videoStream['DvElPresentFlag'],
    doviRpuPresent: videoStream['RpuPresentFlag'] ?? videoStream['DvRpuPresentFlag'],
    transfer: transfer ?? defaults.transfer,
    primaries: primaries ?? defaults.primaries,
    matrix: matrix ?? defaults.matrix,
  );
  return criteria.isUsable ? criteria : null;
}

bool jellyfinVideoStreamIsDolbyVision(Map<String, dynamic> videoStream) {
  final profile = jellyfinDolbyVisionProfile(videoStream);
  if (profile != null && profile > 0) return true;
  if (flexibleBool(videoStream['RpuPresentFlag'] ?? videoStream['DvRpuPresentFlag']) ||
      flexibleBool(videoStream['ElPresentFlag'] ?? videoStream['DvElPresentFlag'])) {
    return true;
  }
  if ((flexibleInt(videoStream['DvVersionMajor']) ?? 0) > 0) return true;
  if ((flexibleInt(videoStream['DvVersionMinor']) ?? 0) > 0) return true;
  if (isDolbyVisionRange(videoStream['VideoRangeType']) || isDolbyVisionRange(videoStream['VideoRange'])) return true;
  if (_jellyfinDolbyCodecTags(videoStream).any((tag) => dolbyVisionCodecTagPattern.hasMatch(tag))) return true;

  final text = [
    videoStream['VideoRangeType'],
    videoStream['VideoRange'],
    videoStream['VideoDoViTitle'],
    videoStream['ExtendedVideoType'],
    videoStream['Profile'],
    videoStream['Title'],
    videoStream['DisplayTitle'],
  ].whereType<Object>().map((value) => value.toString().toLowerCase()).join(' ');
  final tokens = RegExp(r'[a-z0-9]+').allMatches(text).map((match) => match.group(0)!).toSet();
  final compact = text.replaceAll(RegExp(r'[^a-z0-9]'), '');
  return compact.contains('dolbyvision') ||
      tokens.contains('dovi') ||
      tokens.contains('dolbyvision') ||
      tokens.contains('dv') ||
      tokens.contains('dvhe') ||
      tokens.contains('dvh1');
}

Iterable<String> _jellyfinDolbyCodecTags(Map<String, dynamic> videoStream) sync* {
  for (final key in const ['Codec', 'CodecTag', 'CodecTagString']) {
    if (videoStream[key] case final String value) yield value.trim();
  }
}

int? jellyfinDolbyVisionProfile(Map<String, dynamic> videoStream) {
  final reported = flexibleInt(videoStream['DvProfile']);
  if (reported != null && reported > 0) return reported;
  for (final tag in _jellyfinDolbyCodecTags(videoStream)) {
    final profile = dolbyVisionProfileFromCodecTag(tag);
    if (profile != null) return profile;
  }
  return _jellyfinDolbyTitle(videoStream)?.$1 ?? reported;
}

final _dolbyTitle = RegExp(
  r'\bDolby Vision Profile ([0-9]{1,2})(?:\.([0-9]{1,2}))?(?=\s|$|[()])',
  caseSensitive: false,
);

(int, int?)? _jellyfinDolbyTitle(Map<String, dynamic> videoStream) {
  final match = _dolbyTitle.firstMatch(videoStream['VideoDoViTitle']?.toString() ?? '');
  if (match == null) return null;
  final profile = int.parse(match[1]!);
  final id = int.tryParse(match[2] ?? '');
  return (profile, const {1, 2, 4}.contains(id) ? id : null);
}

bool jellyfinVideoStreamIsHdr(Map<String, dynamic> source, Map<String, dynamic> videoStream) {
  if (jellyfinVideoStreamIsDolbyVision(videoStream)) return true;
  final criteria = jellyfinDisplayCriteriaFromStream(source, videoStream);
  if (criteria?.isHdr == true) return true;

  final range = [
    videoStream['VideoRangeType'],
    videoStream['VideoRange'],
  ].whereType<Object>().map((value) => value.toString().toLowerCase()).join(' ');
  return range.contains('hdr') || range.contains('hlg');
}

String? _stringOrNull(Object? value) {
  final string = value?.toString().trim();
  return string == null || string.isEmpty ? null : string;
}
