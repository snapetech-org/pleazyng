import '../media/media_part.dart';
import '../media/media_part_timeline.dart';
import '../utils/jellyfin_time.dart';
import '../utils/json_utils.dart';
import 'jellyfin_source.dart';

/// Full detail DTOs for the ordered children returned by AdditionalParts.
/// Kept in the account-scoped item cache so downloaded playback needs no server.
const jellyfinAdditionalPartDetails = 'PleazyngAdditionalPartDetails';

class JellyfinVideoPart {
  final String itemId;
  final Map<String, dynamic> source;
  final Map<String, dynamic> item;
  final MediaPart part;
  JellyfinVideoPart(this.item, this.source)
    : itemId = item['Id'] as String,
      part = MediaPart(
        id: item['Id'] as String,
        streams: jellyfinSourceStreams(source),
        file: source['Path'] as String?,
        container: source['Container'] as String?,
        durationMs: jellyfinTicksToMs(source['RunTimeTicks'] ?? item['RunTimeTicks']),
        sizeBytes: flexibleInt(source['Size']),
      );

  String? get sourceId => source['Id'] as String?;
}

class JellyfinMultipart {
  final List<JellyfinVideoPart> files;
  final List<MediaPart> parts;
  final MediaPartTimeline timeline;
  JellyfinMultipart._(this.files, this.parts, this.timeline);

  static int primaryIndex(List<Map<String, dynamic>> sources, String itemId) =>
      sources.isEmpty ? -1 : jellyfinSourceIndex(sources, itemId, ifMissing: 0);

  int sourceIndex(String id) => jellyfinSourceIndex([for (final file in files) file.source], id);

  /// AdditionalParts is attached to the primary video item, not every alternate cut.
  static JellyfinMultipart? fromItem(Map<String, dynamic> raw, int index, {List<Map<String, dynamic>>? sources}) {
    final count = flexibleInt(raw['PartCount']) ?? 1;
    if (count < 2) return null;
    final roots = sources ?? jellyfinSourceRows(raw['MediaSources']);
    if (index < 0 || index >= roots.length) return null;
    final rootId = raw['Id'];
    if (rootId is! String || index != primaryIndex(roots, rootId)) return null;
    final children = raw[jellyfinAdditionalPartDetails];
    if (children is! List || children.length != count - 1) {
      throw const FormatException('Incomplete MediaBrowser video parts');
    }
    final root = roots[index];
    final files = [JellyfinVideoPart(raw, root)];
    final ids = {raw['Id']};
    for (final child in children.whereType<Map<String, dynamic>>()) {
      final id = child['Id'];
      final sources = child['MediaSources'];
      if (id is! String || id.isEmpty || !ids.add(id) || sources is! List || sources.isEmpty) {
        throw const FormatException('Invalid MediaBrowser video part');
      }
      final matches = jellyfinSourceRows(sources);
      final selected = primaryIndex(matches, id);
      if (selected < 0) throw const FormatException('Missing or ambiguous MediaBrowser part source');
      files.add(JellyfinVideoPart(child, matches[selected]));
    }
    final parts = [for (final file in files) file.part];
    final timeline = MediaPartTimeline.fromParts(parts);
    if (files.length != count || timeline == null) throw const FormatException('Missing MediaBrowser part duration');
    return JellyfinMultipart._(files, parts, timeline);
  }

  MediaPartTimeline at(Duration? position) =>
      MediaPartTimeline.fromParts(parts, currentIndex: timeline.indexAt(position ?? Duration.zero))!;

  int get resumeMs {
    var resume = 0;
    for (final (index, file) in files.indexed) {
      final user = file.item['UserData'];
      if (user is! Map) continue;
      final span = timeline.parts[index];
      final ms = jellyfinTicksToMs(user['PlaybackPositionTicks']) ?? 0;
      // An end marker must not hide a later part's checkpoint or resume at EOF.
      if (ms > 0 && ms < span.duration.inMilliseconds) return span.start.inMilliseconds + ms;
      if ((user['Played'] == true || ms == span.duration.inMilliseconds) && resume == span.start.inMilliseconds) {
        resume = span.end.inMilliseconds;
      }
    }
    return resume >= timeline.duration.inMilliseconds ? 0 : resume;
  }
}
