import 'package:flutter/foundation.dart';

import '../../../media/media_item.dart';

/// Classification of a row displayed on the TV Home screen.
enum HomeRowKind {
  keepWatching,
  justAddedMovies,
  newEpisodes,
  justAddedShows,
  serverHub,
  discovery,
  becauseYouWatched,
  seasonal,
  genre,
  collections,
  topRated,
}

/// Card silhouette used to render items in a [HomeRow].
enum HomeCardShape {
  landscape,
  poster,

  /// A wide collection tile (268 x 86): blurred art, a poster, the name and a count.
  collection,
}

/// A single shelf row on the TV Home screen.
@immutable
class HomeRow {
  final String id;
  final HomeRowKind kind;
  final String title;
  final String? serverName;
  final bool hero, nextUp, heroAutoSlide;
  // Keep the backend identity separate from the display key, whose suffix
  // changes when two shelves with the same identifier trade places.
  final String? sourceHubId, sourceServerId, sourceLibraryId;
  final bool? removable;
  bool get canRemoveFromWatching => removable ?? (kind == HomeRowKind.keepWatching && !nextUp);
  // Display-only. Folding a short Next Up shelf must not grant removal actions.
  final Set<String> foldedNextUp;
  bool canRemoveItem(MediaItem item) => canRemoveFromWatching && !foldedNextUp.contains(item.globalKey);
  final HomeCardShape shape;
  final List<MediaItem> items;

  /// Replaces the default minimum (collections show from 3 tiles).
  final int? minItemsOverride;

  const HomeRow({
    required this.id,
    required this.kind,
    required this.title,
    required this.shape,
    required this.items,
    this.minItemsOverride,
    this.serverName,
    this.hero = false,
    this.heroAutoSlide = true,
    this.sourceHubId,
    this.sourceServerId,
    this.sourceLibraryId,
    this.removable,
    this.foldedNextUp = const {},
    this.nextUp = false,
  });

  /// Minimum item count required for this row to remain visible after de-duplication.
  int get minItems => minItemsOverride ?? (kind == HomeRowKind.keepWatching ? 1 : 6);

  /// Returns a copy of this row with updated [items] and/or [title].
  HomeRow copyWith({List<MediaItem>? items, String? title, HomeCardShape? shape, Set<String>? foldedNextUp}) {
    return HomeRow(
      id: id,
      kind: kind,
      title: title ?? this.title,
      shape: shape ?? this.shape,
      serverName: serverName,
      hero: hero,
      heroAutoSlide: heroAutoSlide,
      sourceHubId: sourceHubId,
      sourceServerId: sourceServerId,
      sourceLibraryId: sourceLibraryId,
      removable: removable,
      foldedNextUp: foldedNextUp ?? this.foldedNextUp,
      nextUp: nextUp,
      items: items ?? this.items,
      minItemsOverride: minItemsOverride,
    );
  }

  /// Serializes this row to JSON, stripping raw payloads from its items.
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    if (serverName != null) 'serverName': serverName,
    if (hero) 'hero': true,
    if (!heroAutoSlide) 'heroAutoSlide': false,
    if (sourceHubId != null) 'sourceHubId': sourceHubId,
    if (sourceServerId != null) 'sourceServerId': sourceServerId,
    if (sourceLibraryId != null) 'sourceLibraryId': sourceLibraryId,
    if (removable != null) 'removable': removable,
    if (nextUp) 'nextUp': true,
    'shape': shape.name,
    if (minItemsOverride != null) 'minItems': minItemsOverride,
    'items': [for (final item in items) item.copyWith(raw: null).toJson()],
  };

  /// Restores a [HomeRow] from JSON, throwing [FormatException] on invalid shapes or unknown enum names.
  factory HomeRow.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final title = json['title'];
    final rawItems = json['items'];
    if (id is! String || title is! String || rawItems is! List) {
      throw const FormatException('Invalid HomeRow JSON');
    }

    final items = <MediaItem>[];
    for (final entry in rawItems) {
      if (entry is! Map) {
        throw const FormatException('Invalid MediaItem JSON in HomeRow');
      }
      items.add(MediaItem.fromJson(Map<String, dynamic>.from(entry)));
    }

    return HomeRow(
      id: id,
      kind: _parseEnum(HomeRowKind.values, json['kind'], 'kind'),
      title: title,
      serverName: json['serverName'] as String?,
      hero: json['hero'] == true,
      heroAutoSlide: json['heroAutoSlide'] != false,
      sourceHubId: json['sourceHubId'] as String?,
      sourceServerId: json['sourceServerId'] as String?,
      sourceLibraryId: json['sourceLibraryId'] as String?,
      removable: json['removable'] as bool?,
      nextUp: json['nextUp'] == true,
      shape: _parseEnum(HomeCardShape.values, json['shape'], 'shape'),
      items: items,
      minItemsOverride: json['minItems'] is int ? json['minItems'] as int : null,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! HomeRow) return false;
    if (id != other.id ||
        kind != other.kind ||
        title != other.title ||
        serverName != other.serverName ||
        nextUp != other.nextUp ||
        hero != other.hero ||
        heroAutoSlide != other.heroAutoSlide ||
        sourceHubId != other.sourceHubId ||
        sourceServerId != other.sourceServerId ||
        sourceLibraryId != other.sourceLibraryId ||
        !setEquals(foldedNextUp, other.foldedNextUp) ||
        canRemoveFromWatching != other.canRemoveFromWatching ||
        shape != other.shape) {
      return false;
    }
    if (items.length != other.items.length) return false;
    for (var i = 0; i < items.length; i++) {
      if (items[i].globalKey != other.items[i].globalKey) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    title,
    shape,
    serverName,
    hero,
    heroAutoSlide,
    sourceHubId,
    sourceServerId,
    sourceLibraryId,
    canRemoveFromWatching,
    Object.hashAllUnordered(foldedNextUp),
    nextUp,
    Object.hashAll(items.map((item) => item.globalKey)),
  );

  static T _parseEnum<T extends Enum>(List<T> values, Object? raw, String field) {
    if (raw is! String) {
      throw FormatException('Expected string for $field', raw);
    }
    try {
      return values.byName(raw);
    } on ArgumentError {
      throw FormatException('Unknown $field: $raw', raw);
    }
  }
}

/// Caller-supplied localized titles for built-in Home rows.
@immutable
class HomeRowTitles {
  final String keepWatching;
  final String justAddedMovies;
  final String newEpisodes;
  final String justAddedShows;

  const HomeRowTitles({
    required this.keepWatching,
    required this.justAddedMovies,
    required this.newEpisodes,
    required this.justAddedShows,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeRowTitles &&
          keepWatching == other.keepWatching &&
          justAddedMovies == other.justAddedMovies &&
          newEpisodes == other.newEpisodes &&
          justAddedShows == other.justAddedShows;

  @override
  int get hashCode => Object.hash(keepWatching, justAddedMovies, newEpisodes, justAddedShows);
}
