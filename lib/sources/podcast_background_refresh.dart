import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import '../database/app_database.dart';
import '../profiles/profile_registry.dart';
import '../services/connectivity_probe.dart';
import '../services/storage_service.dart';
import '../utils/app_logger.dart';
import 'adapters/podcast_rss_source.dart';
import 'source_database.dart';
import 'source_models.dart';
import 'source_transport.dart';

const podcastPolicyPrefix = 'podcast-policy-v1:';
const podcastBackgroundStatePrefix = 'podcast-background-v1:';

/// The OS worker updates the active local profile's cached feed rows. The
/// foreground automation owns alerts, downloads and eviction, as it can see
/// active playback and hand-managed downloads.
Future<void> refreshScheduledPodcasts(DateTime deadline) async {
  final storage = await StorageService.getInstance();
  await storage.prefs.reloadCache();
  final active = storage.getActiveProfileId();
  if (active == null) return;
  final sources = await SourceDatabase.open();
  try {
    final repository = SourceRepository(sources);
    final feeds = (await repository.sources(active)).where((source) => source.kind == FileSourceKind.podcastRss);
    final eligible = <(FileSource, bool)>[];
    for (final source in feeds) {
      final policy = await repository.preference(active, '$podcastPolicyPrefix${source.id}');
      if (policy['background'] == true) eligible.add((source, policy['wifiOnly'] != false));
    }
    if (eligible.isEmpty) return;
    final profiles = (await AppDatabase.open()).database;
    try {
      final profile = (await ProfileRegistry(profiles).list()).where((p) => p.id == active).firstOrNull;
      if (profile == null || profile.isPinProtected) return;
      final connection = await ConnectivityProbe.check();
      final unmetered =
          connection.contains(ConnectivityResult.wifi) || connection.contains(ConnectivityResult.ethernet);
      if (connection.isEmpty || connection.every((item) => item == ConnectivityResult.none)) return;
      final ready = <(FileSource, int)>[];
      for (final (source, wifiOnly) in eligible) {
        if (wifiOnly && !unmetered) continue;
        final state = await repository.preference(active, '$podcastBackgroundStatePrefix${source.id}');
        final checked = sourceInt(state['checked']) ?? 0;
        if (DateTime.now().millisecondsSinceEpoch - checked >= const Duration(minutes: 25).inMilliseconds) {
          ready.add((source, checked));
        }
      }
      ready.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (source, _) in ready.take(10)) {
        await storage.prefs.reloadCache();
        final remaining = deadline.difference(DateTime.now());
        if (storage.getActiveProfileId() != active || remaining <= Duration.zero) break;
        final adapter = PodcastRssSourceAdapter(
          source,
          SourceTransport(allowHttp: source.options['allowHttp'] == 'true'),
          () => repository.credentials(source),
          protect: repository.protect,
          reveal: repository.reveal,
        );
        final key = '$podcastBackgroundStatePrefix${source.id}';
        try {
          final page = await adapter.browse(parent: 'podcast:episodes').timeout(remaining);
          await storage.prefs.reloadCache();
          if (storage.getActiveProfileId() != active) break;
          await sources.transaction(() async {
            final policy = await repository.preference(active, '$podcastPolicyPrefix${source.id}');
            if (policy['background'] != true ||
                !(await repository.sources(active)).any((entry) => entry.id == source.id)) {
              return;
            }
            await repository.cacheEntries(active, page.entries);
            final now = DateTime.now().millisecondsSinceEpoch;
            await repository.savePreference(active, key, {'checked': now, 'lastRefresh': now});
          });
        } on Object catch (error) {
          appLogger.d('Scheduled podcast refresh failed for one feed (${error.runtimeType})');
          if ((await repository.sources(active)).any((entry) => entry.id == source.id)) {
            await repository.updatePreferenceAtomically(active, key, (state) {
              return {...state, 'checked': DateTime.now().millisecondsSinceEpoch};
            });
          }
        } finally {
          adapter.close();
        }
      }
    } finally {
      await profiles.close();
    }
  } finally {
    await sources.close();
  }
}
