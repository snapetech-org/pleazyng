import 'package:flutter/foundation.dart';

import '../../../media/media_item.dart';
import '../media/ng_format.dart';
import 'library_roles.dart';

/// A single library's copy of a merged title along with its library role.
@immutable
class TitleCopy {
  const TitleCopy({required this.item, required this.role});

  final MediaItem item;
  final NgLibraryRole role;

  /// True when the copy's library role is [NgLibraryRole.stereo3d] or every
  /// version on [item] is 3D by [ngIs3D].
  bool get isStereo3d {
    if (role == NgLibraryRole.stereo3d) return true;
    final versions = item.mediaVersions;
    if (versions == null || versions.isEmpty) return false;
    return versions.every((v) => ngIs3D(v, libraryTitle: item.libraryTitle));
  }

  /// Best resolution over [item]'s versions, or null when none is known.
  NgResolution? get resolution {
    final versions = item.mediaVersions;
    if (versions == null || versions.isEmpty) return null;
    NgResolution? best;
    for (final version in versions) {
      final res = ngResolutionOf(version);
      if (res != null && (best == null || res.index < best.index)) {
        best = res;
      }
    }
    return best;
  }
}

/// One title aggregated across one or more library copies.
@immutable
class TitleGroup {
  TitleGroup(List<TitleCopy> copies) : copies = _sortCopies(copies);

  factory TitleGroup.single(MediaItem item, {NgLibraryRole role = NgLibraryRole.standard}) =>
      TitleGroup([TitleCopy(item: item, role: role)]);

  final List<TitleCopy> copies;

  /// Stable identifier: the display copy's global key.
  String get key => display.globalKey;

  /// The standard-role copy's item if present, otherwise the best copy's item.
  MediaItem get display {
    for (final copy in copies) {
      if (copy.role == NgLibraryRole.standard) return copy.item;
    }
    return copies.first.item;
  }

  /// Combined format facts across every version of every copy.
  NgTitleFormat get format {
    final allFormats = <NgCopyFormat>[];
    for (final copy in copies) {
      final versions = copy.item.mediaVersions;
      if (versions == null || versions.isEmpty) continue;
      for (final version in versions) {
        final copyFormat = NgCopyFormat.of(version, libraryTitle: copy.item.libraryTitle);
        if (copy.role == NgLibraryRole.stereo3d && !copyFormat.is3D) {
          allFormats.add(
            NgCopyFormat(
              resolution: copyFormat.resolution,
              dynamicRange: copyFormat.dynamicRange,
              is3D: true,
              atmos: copyFormat.atmos,
              dtsX: copyFormat.dtsX,
            ),
          );
        } else {
          allFormats.add(copyFormat);
        }
      }
    }

    if (allFormats.isEmpty) return NgTitleFormat.empty;

    final flat = allFormats.where((f) => !f.is3D).toList();
    final pool = flat.isNotEmpty ? flat : allFormats;
    NgCopyFormat? best;
    for (final f in pool) {
      if (best == null || _resolutionRank(f.resolution) < _resolutionRank(best.resolution)) {
        best = f;
      }
    }
    final any3D = allFormats.any((f) => f.is3D) || copies.any((c) => c.isStereo3d);
    return NgTitleFormat(best: best, any3D: any3D, copies: allFormats.length);
  }

  bool get watched => copies.any((c) => c.item.isWatched);

  /// Copy with active progress and the largest [MediaItem.lastViewedAt].
  TitleCopy? get resumeCopy {
    TitleCopy? best;
    for (final copy in copies) {
      if (!copy.item.hasActiveProgress) continue;
      if (best == null || _isMoreRecent(copy.item.lastViewedAt, best.item.lastViewedAt)) {
        best = copy;
      }
    }
    return best;
  }

  /// Copy with the largest [MediaItem.lastViewedAt], or null if none recorded.
  TitleCopy? get lastPlayedCopy {
    TitleCopy? best;
    for (final copy in copies) {
      final ts = copy.item.lastViewedAt;
      if (ts == null) continue;
      if (best == null || ts > best.item.lastViewedAt!) {
        best = copy;
      }
    }
    return best;
  }

  /// Fractional playback progress of [resumeCopy], or null if none is active.
  double? get progress {
    final copy = resumeCopy;
    if (copy == null) return null;
    final offset = copy.item.viewOffsetMs;
    final duration = copy.item.durationMs;
    if (offset == null || duration == null || duration <= 0) return null;
    return (offset / duration).clamp(0.0, 1.0);
  }

  /// Keep the preferred artwork and metadata on the card.
  MediaItem cardItem({required bool shared}) =>
      shared && watched && !display.isWatched ? display.withWatchedFlag(true) : display;

  /// An offset belongs to its own edition, even when two cuts have similar runtimes.
  MediaItem watchItem({required bool shared}) {
    if (!shared) return display;
    final item = resumeCopy?.item ?? display;
    return watched && !item.isWatched ? item.withWatchedFlag(true) : item;
  }

  List<MediaItem> get items => [for (final copy in copies) copy.item];

  bool containsItem(MediaItem item) => copies.any((c) => c.item.globalKey == item.globalKey);

  static List<TitleCopy> _sortCopies(List<TitleCopy> copies) {
    if (copies.isEmpty) {
      throw ArgumentError.value(copies, 'copies', 'TitleGroup requires at least one copy');
    }
    final indexed = [for (var i = 0; i < copies.length; i++) (index: i, copy: copies[i], is3d: copies[i].isStereo3d)];
    indexed.sort((a, b) {
      final stereoCmp = (a.is3d ? 1 : 0).compareTo(b.is3d ? 1 : 0);
      if (stereoCmp != 0) return stereoCmp;
      final resCmp = _resolutionRank(a.copy.resolution).compareTo(_resolutionRank(b.copy.resolution));
      if (resCmp != 0) return resCmp;
      return a.index.compareTo(b.index);
    });
    return List.unmodifiable([for (final entry in indexed) entry.copy]);
  }

  static int _resolutionRank(NgResolution? r) => r?.index ?? NgResolution.values.length;

  static bool _isMoreRecent(int? candidate, int? current) {
    if (candidate == null) return false;
    if (current == null) return true;
    return candidate > current;
  }
}
