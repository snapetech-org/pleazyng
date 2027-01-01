/// Type of an embedded or sidecar stream within a media file.
enum MediaStreamKind { video, audio, subtitle, image, data, lyric, unknown }

/// More specific source information than a generic HDR flag. PQ alone
/// describes the transfer function and does not establish HDR10 metadata.
enum MediaHdrType {
  hlg('HLG'),
  hdr10('HDR10'),
  hdr10Plus('HDR10+'),
  pq('PQ');

  const MediaHdrType(this.label);
  final String label;

  static MediaHdrType? fromTags(Object? range, Object? transfer) {
    final type = range?.toString().trim().toLowerCase();
    final trc = transfer?.toString().trim().toLowerCase();
    if (type == 'hlg' || trc == 'hlg' || trc == 'arib-std-b67') return hlg;
    if (type == 'hdr10plus' || type == 'hdr10+') return hdr10Plus;
    if (type == 'hdr10') return hdr10;
    if (type == 'pq' || trc == 'pq' || trc == 'smpte2084' || trc == 'st2084') return pq;
    return null;
  }
}

/// A single audio, video, or subtitle stream inside a media part.
class MediaStream {
  /// Backend-opaque stream identifier.
  final String id;
  final MediaStreamKind kind;
  final int? index;
  final String? codec;
  final String? language;
  final String? languageCode;
  final String? title;
  final String? displayTitle;

  /// The server's current pick for this user (Plex `selected`, Jellyfin's
  /// default-stream index). Distinct from [isDefault]: Plex marks the
  /// container's default track separately, and the player's selection ladder
  /// ranks the two differently.
  final bool selected;

  /// The container's own default flag (Plex `default`, Jellyfin `IsDefault`).
  final bool isDefault;

  // Audio
  final int? channels;

  // Video
  final double? frameRate;
  final bool hdr;
  final MediaHdrType? hdrType;
  final bool dolbyVision;
  final int? dolbyVisionProfile;

  /// Whether a video stream is interlaced. Null means the server did not
  /// report scan type; frame-processing paths that require progressive input
  /// must treat that as unknown rather than assuming progressive.
  final bool? interlaced;

  // Subtitle
  final bool forced;

  /// Backend-resolved location for true sidecar subtitle download. Null for
  /// embedded streams, even when Jellyfin can expose them through temporary
  /// external delivery URLs during playback negotiation.
  final String? sidecarPath;

  /// Jellyfin can mark a video external without providing a delivery URL.
  final bool externalVideo;

  const MediaStream({
    required this.id,
    required this.kind,
    this.index,
    this.codec,
    this.language,
    this.languageCode,
    this.title,
    this.displayTitle,
    this.selected = false,
    this.isDefault = false,
    this.channels,
    this.frameRate,
    this.hdr = false,
    this.hdrType,
    this.dolbyVision = false,
    this.dolbyVisionProfile,
    this.interlaced,
    this.forced = false,
    this.sidecarPath,
    this.externalVideo = false,
  });

  bool get isExternal => externalVideo || (sidecarPath?.isNotEmpty ?? false);
}

/// Shared by raw server metadata and mapped tracks. Zero excludes sidecars.
int videoStreamPriority({required bool selected, required bool isDefault, bool external = false}) => external
    ? 0
    : selected
    ? 3
    : isDefault
    ? 2
    : 1;

extension VideoSelection on Iterable<MediaStream> {
  /// Labels use file order to break ties. Processing can require a clear winner.
  MediaStream? preferredVideo({bool requireUnique = false}) {
    MediaStream? best;
    var rank = 0;
    var tied = false;
    for (final stream in this) {
      if (stream.kind != MediaStreamKind.video) continue;
      final priority = videoStreamPriority(
        selected: stream.selected,
        isDefault: stream.isDefault,
        external: stream.isExternal,
      );
      if (priority > rank) {
        best = stream;
        rank = priority;
        tied = false;
      } else if (priority == rank) {
        tied = true;
      }
    }
    return requireUnique && tied ? null : best;
  }
}
