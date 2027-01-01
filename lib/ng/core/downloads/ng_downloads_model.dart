import 'package:flutter/foundation.dart';

import '../../../media/media_item.dart';
import '../../../models/download_command.dart';

/// Where a queue row stands (`dl-01`).
enum NgDlState { downloading, queued, paused, failed }

/// One line of the Queue tab: something being fetched, waiting, paused or failed.
@immutable
class NgDlQueueRow {
  const NgDlQueueRow({
    required this.key,
    required this.title,
    required this.meta,
    required this.state,
    this.fraction = 0,
    this.percent,
    this.item,
    this.localArt,
    this.next = false,
    this.minutesLeft,
  });

  /// The download's global key (`serverId:ratingKey`).
  final String key;
  final String title;

  /// "4K · 58.1 GB".
  final String meta;
  final NgDlState state;

  /// 0..1 while downloading or paused.
  final double fraction;
  final int? percent;
  final MediaItem? item;

  /// A file on this TV to draw instead of a server picture.
  final String? localArt;

  /// First in line after the one running: shows "Next" instead of "Waiting".
  final bool next;

  /// Minutes to go at the current speed, when it is known.
  final int? minutesLeft;
}

/// A finished movie, episode or track kept on this TV.
@immutable
class NgDlLeaf {
  const NgDlLeaf({
    required this.key,
    required this.title,
    required this.meta,
    this.watched = false,
    this.item,
    this.localArt,
    this.bytes,
  });

  final String key;
  final String title;
  final String meta;
  final bool watched;
  final MediaItem? item;
  final String? localArt;
  final int? bytes;
}

@immutable
class NgDlSeason {
  const NgDlSeason({required this.key, required this.title, required this.leaves, this.bytes = 0});

  final String key;
  final String title;
  final List<NgDlLeaf> leaves;
  final int bytes;
}

@immutable
class NgDlShow {
  const NgDlShow({required this.key, required this.title, required this.seasons, this.bytes = 0, this.item});

  final String key;
  final String title;
  final List<NgDlSeason> seasons;
  final int bytes;
  final MediaItem? item;

  int get episodeCount => seasons.fold(0, (n, s) => n + s.leaves.length);
}

@immutable
class NgDlAlbum {
  const NgDlAlbum({
    required this.key,
    required this.title,
    required this.artist,
    required this.trackCount,
    this.bytes = 0,
    this.item,
    this.localArt,
  });

  final String key;
  final String title;
  final String? artist;
  final int trackCount;
  final int bytes;
  final MediaItem? item;
  final String? localArt;
}

/// Everything the NG Downloads page draws, taken from the download provider at one moment.
@immutable
class NgDownloadsSnapshot {
  const NgDownloadsSnapshot({
    this.transferGeneration = 0,
    this.queue = const [],
    this.movies = const [],
    this.shows = const [],
    this.albums = const [],
    this.trackCount = 0,
    this.usedBytes = 0,
    this.freeBytes,
    this.failedKeys = const [],
    this.hasPending = false,
    this.syncing = false,
    this.canSyncNow = false,
    this.canReviewOrphans = false,
    this.offline = false,
    this.ruleCount = 0,
  });

  final int transferGeneration;
  final List<NgDlQueueRow> queue;
  final List<NgDlLeaf> movies;
  final List<NgDlShow> shows;
  final List<NgDlAlbum> albums;
  final int trackCount;
  final int usedBytes;
  final int? freeBytes;

  /// Keys of failed downloads: "Retry failed" in More.
  final List<String> failedKeys;

  /// Something is queued or running (the sleep warning only matters then).
  final bool hasPending;
  final bool syncing;

  /// A sync rule exists and the TV is online: "Sync now" in More.
  final bool canSyncNow;
  final bool canReviewOrphans;
  final bool offline;
  final int ruleCount;

  int get episodeCount => shows.fold(0, (n, s) => n + s.episodeCount);

  bool get isEmpty => queue.isEmpty && movies.isEmpty && shows.isEmpty && albums.isEmpty;
}

/// The data and commands behind the NG Downloads page. The app version wraps the download provider; tests use a
/// fake.
abstract class NgDownloadsSource implements Listenable {
  NgDownloadsSnapshot get snapshot;

  Future<DownloadCommandResult> transfer(DownloadCommand command, List<String> keys);

  Future<void> cancel(String key);

  Future<void> delete(String key);
}

/// "58.1 GB" style size for the page's rows (one decimal from a gigabyte, none below a megabyte).
String ngDlSize(int bytes) {
  if (bytes <= 0) return '0 MB';
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(bytes >= 100 * gb ? 0 : 1)} GB';
  if (bytes >= mb) return '${(bytes / mb).round()} MB';
  return '${(bytes / kb).round().clamp(1, 1023)} KB';
}
