import 'dart:convert' show utf8;

import '../media/library_query.dart';
import '../media/media_item.dart';

/// Entry identity is independent of media identity: two copies of a song can
/// be selected and removed separately. Missing entry IDs never fall back.
String? playlistOccurrenceId(MediaItem item) => switch (item) {
  PlexMediaItem(:final playlistItemId?) when playlistItemId > 0 => 'p:$playlistItemId',
  JellyfinMediaItem(:final playlistItemId?) => _boundedJellyfinOccurrenceId(playlistItemId),
  _ => null,
};

String? _boundedJellyfinOccurrenceId(String id) {
  const prefixBytes = 2;
  final maxValueBytes = PlaylistMembership.maxOccurrenceIdBytes - prefixBytes;
  // Check code units before UTF-8 encoding so a huge untrusted string never
  // causes another huge buffer or prefixed copy here.
  if (id.isEmpty || id.length > maxValueBytes || utf8.encode(id).length > maxValueBytes) return null;
  return 'j:$id';
}

/// Validates what a playlist read has observed, including windows read out of
/// order. A backend's one-row lookahead asks for another page without promising
/// that another entry exists.
class PlaylistMembership {
  static const maxAllowedEntries = 100000;
  static const maxOccurrenceIdBytes = 256;
  static const maxAggregateOccurrenceIdBytes = 8 * 1024 * 1024;

  PlaylistMembership({this.maxEntries = maxAllowedEntries, this.requireOccurrenceIds = false}) {
    if (maxEntries < 1 || maxEntries > maxAllowedEntries) {
      throw ArgumentError.value(maxEntries, 'maxEntries');
    }
  }

  final int maxEntries;
  final bool requireOccurrenceIds;
  int? _exactTotal;
  int _observedEnd = 0;
  int _retainedOccurrenceIdBytes = 0;
  // Retain only small occurrence IDs, not caller MediaItem payloads. Entry,
  // per-ID, and aggregate byte caps bound these maps for malformed replies.
  final _occurrences = <String>{};
  final _pages = <int, List<String?>>{};

  int check(LibraryPage<MediaItem> page, {required int start, required int size}) {
    final length = page.items.length;
    final end = start + length;
    final count = page.totalCount;
    final exact = _exactTotal;
    if (start < 0 ||
        size <= 0 ||
        page.offset != start ||
        length > size ||
        end > maxEntries ||
        (!page.hasEstimatedTotal && count > maxEntries) ||
        end > count ||
        (length == 0 && end < count) ||
        (page.hasEstimatedTotal && (length != size || count != end + 1)) ||
        (exact != null && (end > exact || (!page.hasEstimatedTotal && count != exact))) ||
        (!page.hasEstimatedTotal && count < _observedEnd)) {
      throw const FormatException('Inconsistent playlist membership');
    }
    final occurrences = page.items.map(playlistOccurrenceId).toList(growable: false);
    if (requireOccurrenceIds && occurrences.any((entry) => entry == null)) {
      throw const FormatException('Missing playlist occurrence identity');
    }
    final currentPage = <String>{};
    var currentPageBytes = 0;
    for (final entry in occurrences) {
      if (entry == null) continue;
      final bytes = _occurrenceByteLength(entry);
      if (!currentPage.add(entry)) throw const FormatException('Repeated playlist occurrence');
      currentPageBytes += bytes;
    }
    final previousPage = _pages[start];
    if (previousPage != null) {
      if (!_samePageOccurrences(previousPage, occurrences)) {
        throw const FormatException('Changed playlist page');
      }
    } else {
      if (_retainedOccurrenceIdBytes + currentPageBytes > maxAggregateOccurrenceIdBytes) {
        throw const FormatException('Playlist occurrence identity budget exceeded');
      }
      for (final entry in currentPage) {
        if (_occurrences.contains(entry)) throw const FormatException('Overlapping playlist pages');
      }
      _occurrences.addAll(currentPage);
      _pages[start] = occurrences;
      _retainedOccurrenceIdBytes += currentPageBytes;
    }
    if (end > _observedEnd) _observedEnd = end;
    if (!page.hasEstimatedTotal) _exactTotal = count;
    return _exactTotal ?? count;
  }

  bool _samePageOccurrences(List<String?> left, List<String?> right) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }

  int _occurrenceByteLength(String id) {
    // Bound the temporary UTF-8 conversion too; a very long untrusted value
    // is rejected from its UTF-16 length before allocating encoded bytes.
    if (id.length > maxOccurrenceIdBytes) throw const FormatException('Playlist occurrence identity is too large');
    final bytes = utf8.encode(id).length;
    if (bytes > maxOccurrenceIdBytes) throw const FormatException('Playlist occurrence identity is too large');
    return bytes;
  }
}
