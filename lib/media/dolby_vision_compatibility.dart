import 'media_backend.dart';
import 'media_display_criteria.dart';
import '../mpv/models.dart';

/// Server backends are not interchangeable for Dolby Vision conversion.
/// These identifiers describe the source profile conversion each backend can
/// currently be asked to perform; they do not certify a particular server's
/// GPU, driver, or output pixels.
enum DolbyVisionSdrBackend {
  plex,
  jellyfin,
  emby;

  static DolbyVisionSdrBackend forBackend(MediaBackend backend) => switch (backend) {
    MediaBackend.plex => plex,
    MediaBackend.jellyfin => jellyfin,
    MediaBackend.emby => emby,
  };
}

enum DolbyVisionBaseLayer { hdr10, hlg, sdr }

/// Requested output for a server-side Dolby Vision compatibility encode.
/// HDR is attempted first; SDR is the final compatibility route.
enum DolbyVisionOutputTarget { hdr, sdr }

/// Selects the LG native video plane for an original Profile 7 source. The
/// platform's coarse Dolby Vision flag is deliberately not a profile gate:
/// NDL is attempted and the caller owns the bounded HDR10 fallback.
bool shouldAttemptWebOsProfile7NativeRoute({
  required MediaDisplayCriteria? source,
  required bool webOsBuild,
  required bool enabled,
  required bool dolbyVisionDisabled,
  required bool isTranscoding,
}) =>
    webOsBuild &&
    enabled &&
    !dolbyVisionDisabled &&
    !isTranscoding &&
    source?.hasDolbyVision == true &&
    source?.doviProfile == 7 &&
    source?.doviBaseLayerPresent != false &&
    source?.doviRpuPresent != false;

enum HlsVideoOutputRange { sdr, pq, hlg }

/// The picture that remains when a decoder ignores Dolby Vision metadata.
DolbyVisionBaseLayer? compatibleDolbyVisionBaseLayer(MediaDisplayCriteria? source) {
  if (source == null || !source.hasDolbyVision || source.doviBaseLayerPresent == false) return null;

  final profile = source.doviProfile;
  return switch ((profile, source.doviCompatibilityId)) {
    (7, 6) || (6 || 8 || 10, 1) => DolbyVisionBaseLayer.hdr10,
    (8 || 10 || 20, 4) => DolbyVisionBaseLayer.hlg,
    (0 || 2 || 4 || 8 || 9, 2) => DolbyVisionBaseLayer.sdr,
    // Use the source's exact color tags when the server omits the ID.
    // Profile 7 can only take the HDR10 inference.
    (7 || 8, null) => switch ((source.transfer?.trim().toLowerCase(), source.primaries?.trim().toLowerCase())) {
      ('smpte2084' || 'smpte-st-2084' || 'st2084' || 'st-2084' || 'pq', 'bt2020' || 'bt.2020') =>
        DolbyVisionBaseLayer.hdr10,
      ('arib-std-b67' || 'hlg', 'bt2020' || 'bt.2020') when profile != 7 => DolbyVisionBaseLayer.hlg,
      ('bt709' || 'bt.709', 'bt709' || 'bt.709') when profile != 7 => DolbyVisionBaseLayer.sdr,
      _ => null,
    },
    _ => null,
  };
}

String? dolbyVisionBaseLayerCodec(MediaDisplayCriteria? source) {
  if (compatibleDolbyVisionBaseLayer(source) == null) return null;
  return switch (source?.doviProfile) {
    2 || 4 || 6 || 7 || 8 || 20 => 'hevc',
    0 || 9 => 'h264',
    10 => 'av1',
    _ => null,
  };
}

/// Profile-aware gate shared by the playback backends. A color range alone is
/// not enough to request Dolby Vision conversion: HDR10 and HLG streams can
/// carry similar color tags without being Dolby Vision sources.
bool shouldRequestCompatibleDolbyVisionRendition({
  required bool requested,
  required MediaDisplayCriteria? source,
  Set<int> supportedNativeProfiles = const {},
  Set<int> appleNativeCompatibilityIds = const {},
  bool allowProfile5Reshape = false,
  bool allowExperimentalProfile7 = false,
  bool allowCompatibleBaseLayer = false,
  bool? webosDolbyVision,
  bool webosHdr10 = false,
  String? container,
}) {
  if (!requested || source?.hasDolbyVision != true) return false;

  final profile = source!.doviProfile;
  final hasDolbyPicture = source.doviBaseLayerPresent != false && source.doviRpuPresent != false;
  final isProfile5 = profile == 5 && (source.doviCompatibilityId == null || source.doviCompatibilityId == 0);
  if (hasDolbyPicture && profile != null && (profile != 5 || isProfile5) && supportedNativeProfiles.contains(profile)) {
    return false;
  }
  if (hasDolbyPicture && isProfile5 && source.doviEnhancementLayerPresent != true && allowProfile5Reshape) {
    return false;
  }
  final format = container?.trim().toLowerCase();
  if (appleNativeCompatibilityIds.isNotEmpty &&
      const {'mp4', 'm4v', 'mov'}.contains(format) &&
      hasDolbyPicture &&
      source.doviEnhancementLayerPresent != true) {
    final compatibilityId = switch ((profile, source.doviCompatibilityId)) {
      (5, null || 0) => 0,
      (8, 1) => 1,
      (8, 4) => 4,
      _ => null,
    };
    if (appleNativeCompatibilityIds.contains(compatibilityId)) return false;
  }
  if (hasDolbyPicture && profile == 7 && source.doviEnhancementLayerPresent != false && allowExperimentalProfile7) {
    return false;
  }
  if (allowCompatibleBaseLayer && compatibleDolbyVisionBaseLayer(source) != null) return false;
  // LG's device API measures the set's DV capability, not individual
  // profiles. Limit the native trial to the LG media player's DV containers.
  // Its P7 base layer can be ordinary HDR10; never imply FEL composition.
  if (webosDolbyVision == true &&
      hasDolbyPicture &&
      source.doviEnhancementLayerPresent != true &&
      const {'mp4', 'm4v', 'mov', 'ts', 'mpegts', 'm2ts', 'mts'}.contains(format) &&
      (isProfile5 || (profile == 8 && const {null, 1, 2, 4}.contains(source.doviCompatibilityId)))) {
    return false;
  }
  // A panel's HDR10 report and missing EL metadata do not prove that a P7
  // source is base-layer-only. The LG Flutter media path has no per-open
  // control that strips an enhancement layer; require explicit compatibility
  // conversion unless the source confirms that no EL is present.
  if (webosHdr10 &&
      const {'mkv', 'mp4', 'm4v', 'mov', 'ts', 'mpegts', 'mts', 'm2ts'}.contains(format) &&
      (profile == 7 || profile == 8) &&
      source.doviEnhancementLayerPresent == false &&
      compatibleDolbyVisionBaseLayer(source) == DolbyVisionBaseLayer.hdr10) {
    return false;
  }
  return true;
}

/// Whether this backend has a known Dolby Vision compatibility conversion
/// route for this source profile. The returned HLS range is verified separately.
///
/// Jellyfin documents P5/P8 Dolby Vision to SDR tone mapping. Profile 7 is
/// accepted only when the source carries its HDR10-compatible base layer.
/// Plex documents tone mapping for HDR10 and Dolby Vision formats compatible
/// with HDR10, so only the P7.6/P8.1 compatibility IDs are accepted. Emby's
/// known P5 limitation is fail-closed; its HDR10-compatible P7/P8.1 base
/// layer routes remain usable.
/// An SDR-compatible base layer can be encoded by any of these backends
/// without requiring Dolby Vision tone mapping.
///
/// A true result means the server has a supported route to request. It does
/// not prove that the server's configured transcoder or driver produced
/// correct pixels; the HLS output is checked separately for its requested
/// HDR or SDR signaling.
bool serverHasDolbyVisionCompatibilityRoute({
  required DolbyVisionSdrBackend backend,
  required MediaDisplayCriteria? source,
}) {
  if (source?.hasDolbyVision != true) return false;
  final profile = source!.doviProfile;
  final hasBaseLayer = source.doviBaseLayerPresent != false;
  final baseLayer = compatibleDolbyVisionBaseLayer(source);
  if (baseLayer == DolbyVisionBaseLayer.sdr) return true;

  return switch (backend) {
    DolbyVisionSdrBackend.jellyfin => switch (profile) {
      5 =>
        hasBaseLayer &&
            source.doviRpuPresent != false &&
            (source.doviCompatibilityId == null || source.doviCompatibilityId == 0),
      7 => baseLayer == DolbyVisionBaseLayer.hdr10,
      8 => hasBaseLayer,
      _ => false,
    },
    DolbyVisionSdrBackend.plex ||
    DolbyVisionSdrBackend.emby => (profile == 7 || profile == 8) && baseLayer == DolbyVisionBaseLayer.hdr10,
  };
}

// ignore: unused-code
/// Backwards-compatible name for callers and fixtures that specifically
/// describe the final SDR recovery route.
bool serverHasDolbyVisionSdrRoute({required DolbyVisionSdrBackend backend, required MediaDisplayCriteria? source}) =>
    serverHasDolbyVisionCompatibilityRoute(backend: backend, source: source);

/// Read a server rendition's declared color range from its HLS multivariant
/// playlist. Untagged variants are accepted as SDR only, as HLS permits that
/// when every variant is SDR. Dolby Vision codec tags, mixed ranges, malformed
/// attributes, and unknown output ranges are rejected.
HlsVideoOutputRange? hlsMasterVideoOutputRange(String manifest) {
  final lines = manifest.trimLeft().split('\n');
  if (lines.first.trimRight() != '#EXTM3U') return null;
  final attribute = RegExp(r'\s*([A-Z0-9-]+)\s*=\s*(?:"([^"]*)"|([^,"\s]+))\s*', caseSensitive: false);
  final variants = RegExp(r'^#EXT-X-(STREAM-INF|I-FRAME-STREAM-INF):');
  bool? tagged;
  HlsVideoOutputRange? outputRange;
  var waitingForVariantUri = false;
  var hasPlayableVariant = false;
  for (final rawLine in lines.skip(1)) {
    final line = rawLine.trim();
    if (line.isEmpty || (line.startsWith('#') && !line.startsWith('#EXT'))) continue;
    if (waitingForVariantUri) {
      if (!_isHlsVariantUri(line)) return null;
      waitingForVariantUri = false;
      hasPlayableVariant = true;
      continue;
    }
    final variant = variants.matchAsPrefix(line);
    if (variant == null) continue;
    final attributes = line.substring(variant.end);
    final keys = <String>{};
    String? iframeUri;
    var offset = 0;
    do {
      final match = attribute.matchAsPrefix(attributes, offset);
      if (match == null) return null;
      final name = match[1]!.toUpperCase();
      final value = match[2] ?? match[3]!;
      if (!keys.add(name)) return null;
      if (name == 'VIDEO-RANGE') {
        final range = switch (value.toUpperCase()) {
          'SDR' => HlsVideoOutputRange.sdr,
          'PQ' => HlsVideoOutputRange.pq,
          'HLG' => HlsVideoOutputRange.hlg,
          _ => null,
        };
        if (range == null || outputRange != null && outputRange != range) return null;
        outputRange = range;
      }
      if (name == 'URI') iframeUri = value;
      if ((name == 'CODECS' || name == 'SUPPLEMENTAL-CODECS') &&
          value.split(',').any((codec) => dolbyVisionCodecTagPattern.hasMatch(codec.trim()))) {
        return null;
      }
      if (match.end == attributes.length) break;
      if (attributes[match.end] != ',' || match.end + 1 == attributes.length) return null;
      offset = match.end + 1;
    } while (offset < attributes.length);
    final hasRange = keys.contains('VIDEO-RANGE');
    if (tagged != null && tagged != hasRange) return null;
    tagged = hasRange;
    waitingForVariantUri = variant[1] == 'STREAM-INF';
    if (!waitingForVariantUri && !_isHlsVariantUri(iframeUri ?? '')) return null;
  }
  if (!hasPlayableVariant || waitingForVariantUri) return null;
  if (tagged == false) return HlsVideoOutputRange.sdr;
  return outputRange;
}

/// HLS range and codec signaling verify the encoded output format. They do not
/// certify Dolby-reference pixels or the server's configured transcoder.
bool hlsMasterDeclaresSdrVideoOutput(String manifest) => hlsMasterVideoOutputRange(manifest) == HlsVideoOutputRange.sdr;

bool hlsMasterDeclaresHdrVideoOutput(String manifest) {
  final range = hlsMasterVideoOutputRange(manifest);
  return range == HlsVideoOutputRange.pq || range == HlsVideoOutputRange.hlg;
}

bool _isHlsVariantUri(String value) =>
    value.isNotEmpty && !value.startsWith('#') && !value.contains(RegExp(r'\s')) && Uri.tryParse(value) != null;

/// Route and server eligibility checks for a bounded compatibility retry.
/// Generic startup failures and timeouts lack evidence of a video failure.
bool shouldAttemptAutomaticDolbyVisionCompatibilityFallback({
  required MediaDisplayCriteria? source,
  required bool isOnline,
  required bool isLive,
  required bool serverSupportsTranscoding,
  required bool alreadyTranscoding,
  required bool alreadyAttempted,
  required Set<int> fatalHttpStatuses,
  required String? failureCause,
}) {
  if (source?.hasDolbyVision != true ||
      !isOnline ||
      isLive ||
      !serverSupportsTranscoding ||
      alreadyTranscoding ||
      alreadyAttempted ||
      fatalHttpStatuses.isNotEmpty) {
    return false;
  }

  return isDolbyVisionVideoFailure(source, failureCause);
}

bool isDolbyVisionVideoFailure(MediaDisplayCriteria? source, String? cause) =>
    source?.hasDolbyVision == true &&
    (cause == PlayerError.dolbyVisionVideoRouteFailed ||
        cause == PlayerError.videoCodecUnsupported ||
        (cause == PlayerError.dolbyVisionFelRouteFailed && source?.doviProfile == 7) ||
        (cause == PlayerError.webOsProfile7NativeRouteFailed && source?.doviProfile == 7));
