import '../database/app_database.dart';
import '../i18n/strings.g.dart';
import '../services/offline_watch_sync_service.dart';
import 'formatters.dart';

String offlineWatchLabel(OfflineWatchProgressItem row) {
  final action = row.actionType == OfflineActionType.unwatched.id
      ? t.mediaMenu.markAsUnwatched
      : row.shouldMarkWatched || row.actionType == OfflineActionType.watched.id
      ? t.mediaMenu.markAsWatched
      : '${t.common.resume} · ${formatDurationTimestamp(Duration(milliseconds: row.viewOffset ?? 0))}';
  return switch (OfflineWatchFailure.classify(row.lastError)) {
    OfflineWatchFailure.signIn => '$action · ${t.fileSources.signIn}',
    OfflineWatchFailure.network => '$action · ${t.errors.connectionFailed}',
    OfflineWatchFailure.other => action,
  };
}
