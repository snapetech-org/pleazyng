import '../media/media_stream.dart';
import '../utils/json_utils.dart';
import 'file_info_parser.dart';
import 'jellyfin_display_metadata.dart';

/// Plugins can serialize a capability as a boolean, number or string.
/// Missing or unrecognized values leave the decision to negotiation.
bool? jellyfinCapability(Object? value) => switch (value?.toString().trim().toLowerCase()) {
  'true' || '1' => true,
  'false' || '0' => false,
  _ => null,
};

/// Indexes in the picker, cache and multipart timeline refer to usable
/// source records, never placeholders left by a server plugin.
List<Map<String, dynamic>> jellyfinSourceRows(Object? raw) =>
    raw is List ? raw.whereType<Map<String, dynamic>>().toList(growable: false) : const [];

/// Prefer an exact opaque ID. Some servers change case during negotiation.
/// Never guess between multiple case variants. A primary file can have an
/// unrelated source ID, so multipart callers can supply a missing-ID fallback.
int jellyfinSourceIndex(List<Map<String, dynamic>> sources, String requested, {int ifMissing = -1}) {
  final id = requested.trim();
  if (id.isEmpty) return -1;
  final folded = id.toLowerCase();
  var match = -1;
  var ambiguous = false;
  for (final (i, source) in sources.indexed) {
    final value = source['Id'];
    if (value is! String) continue;
    if (value == id) return i;
    if (value.toLowerCase() == folded) {
      if (match >= 0) ambiguous = true;
      match = i;
    }
  }
  if (ambiguous) return -1;
  return match < 0 ? ifMissing : match;
}

List<MediaStream> jellyfinSourceStreams(Map<String, dynamic> source) {
  final raw = source['MediaStreams'];
  if (raw is! List) return const [];
  final result = <MediaStream>[];
  final defaultAudioStreamIndex = flexibleInt(source['DefaultAudioStreamIndex']);
  final defaultSubtitleStreamIndex = flexibleInt(source['DefaultSubtitleStreamIndex']);
  for (final s in raw) {
    if (s is! Map<String, dynamic>) continue;
    final f = parseJellyfinStreamFields(s, fallbackIndex: result.length);
    final kind = switch (f.type) {
      'video' => MediaStreamKind.video,
      'audio' => MediaStreamKind.audio,
      'subtitle' => MediaStreamKind.subtitle,
      _ => MediaStreamKind.unknown,
    };
    final isVideo = kind == MediaStreamKind.video;
    final isDolbyVision = isVideo && jellyfinVideoStreamIsDolbyVision(s);
    result.add(
      MediaStream(
        id: '${f.index}',
        kind: kind,
        externalVideo: isVideo && flexibleBool(s['IsExternal']),
        index: f.index,
        codec: f.codec,
        language: f.language,
        languageCode: f.languageCode,
        title: f.title,
        displayTitle: f.displayTitle,
        selected: _jellyfinStreamSelected(
          kind,
          f,
          defaultAudioStreamIndex: defaultAudioStreamIndex,
          defaultSubtitleStreamIndex: defaultSubtitleStreamIndex,
        ),
        isDefault: f.isDefault,
        channels: f.channels,
        frameRate: f.frameRate,
        hdrType: isVideo
            ? MediaHdrType.fromTags(s['VideoRangeType'], s['ColorTransfer'], secondary: s['VideoRange'])
            : null,
        hdr: isVideo && jellyfinVideoStreamIsHdr(source, s),
        dolbyVision: isDolbyVision,
        dolbyVisionProfile: isDolbyVision ? jellyfinDolbyVisionProfile(s) : null,
        interlaced: isVideo ? flexibleBoolNullable(s['IsInterlaced']) : null,
        forced: f.isForced,
        sidecarPath: f.isExternalFile ? f.deliveryUrl : null,
      ),
    );
  }
  return result;
}

bool _jellyfinStreamSelected(
  MediaStreamKind kind,
  JellyfinStreamFields stream, {
  int? defaultAudioStreamIndex,
  int? defaultSubtitleStreamIndex,
}) {
  return switch (kind) {
    MediaStreamKind.audio when defaultAudioStreamIndex != null => stream.index == defaultAudioStreamIndex,
    MediaStreamKind.subtitle when defaultSubtitleStreamIndex != null => stream.index == defaultSubtitleStreamIndex,
    _ => stream.isDefault,
  };
}
