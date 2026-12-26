import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import '../database/app_database.dart';
import '../profiles/profile.dart';
import '../profiles/profile_registry.dart';
import '../services/connectivity_probe.dart';
import '../services/storage_service.dart';
import '../utils/app_logger.dart';
import 'adapters/podcast_rss_source.dart';
import 'source_database.dart';
import 'source_controller.dart';
import 'source_models.dart';
import 'source_transport.dart';
import 'podcast_work_lease.dart';
import 'podcast_background_consent.dart';

export 'podcast_background_consent.dart';

/// Legacy metadata-only opt-ins have no exact-feed consent, so they only run
/// for a known, unprotected local profile.
bool podcastProfileAllowsLegacyBackground(Profile? localProfile) =>
    localProfile is LocalProfile && !localProfile.isPinProtected;

/// Explicitly authorized feeds use the same journal/download/notification
/// pipeline as foreground automation. Legacy opt-ins retain metadata refresh
/// until the user explicitly saves the explanatory foreground settings dialog.
Future<void> refreshScheduledPodcasts(DateTime deadline) async {
  final storage = await StorageService.getInstance();
  await storage.prefs.reloadCache();
  final active = storage.getActiveProfileId();
  if (active == null) return;
  // Exact consent is bound to this active profile ID, feed, rules and revision;
  // the worker lease also rejects the durable profile-deletion tombstone. This
  // lets consented work support PIN-protected and virtual Plex Home profiles
  // without opening the app profile database on every scheduled pass.
  final sources = await SourceDatabase.open();
  SourceController? controller;
  PodcastWorkLease? legacyLease;
  try {
    final repository = SourceRepository(sources);
    if (await PodcastWorkLease.profileRemoved(repository, active)) return;
    final feeds = (await repository.sources(active)).where((source) => source.kind == FileSourceKind.podcastRss);
    final eligible = <(FileSource, bool)>[];
    for (final source in feeds) {
      final policy = await repository.preference(active, '$podcastPolicyPrefix${source.id}');
      if (policy['background'] == true) eligible.add((source, policy['wifiOnly'] != false));
    }
    if (eligible.isEmpty) return;
    final authorized = <FileSource>[];
    final revisions = <String, String>{};
    for (final (source, _) in eligible) {
      try {
        final revision = await podcastBackgroundConsentRevision(repository, active, source.id);
        if (revision != null) {
          authorized.add(source);
          revisions[source.id] = revision;
        }
      } on Object {
        // One unreadable vault record cannot authorize that feed or prevent
        // independent feeds with readable consent from making progress.
      }
    }
    if (authorized.isNotEmpty) {
      Future<bool> stillAuthorized() async {
        if (!DateTime.now().isBefore(deadline)) return false;
        await storage.prefs.reloadCache();
        if (storage.getActiveProfileId() != active) return false;
        final current = await repository.sources(active);
        for (final source in authorized) {
          if (!current.any((item) => item.id == source.id && item.kind == FileSourceKind.podcastRss) ||
              (await repository.preference(active, '$podcastPolicyPrefix${source.id}'))['background'] != true ||
              await podcastBackgroundConsentRevision(repository, active, source.id) != revisions[source.id]) {
            return false;
          }
        }
        return true;
      }

      controller = SourceController(repository: repository, backgroundWorker: true);
      await controller.attachBackgroundPodcasts(active, authorized);
      await controller.podcastAutomation.runInBackground(deadline, stillAuthorized);
    }
    final legacy = eligible.where((item) => !revisions.containsKey(item.$1.id)).toList();
    if (legacy.isEmpty || !DateTime.now().isBefore(deadline)) return;
    final profiles = (await AppDatabase.open()).database;
    Future<bool> legacyProfileIsCurrent() async {
      await storage.prefs.reloadCache();
      if (storage.getActiveProfileId() != active) return false;
      final localProfile = (await ProfileRegistry(
        profiles,
      ).list()).where((profile) => profile.id == active).firstOrNull;
      return podcastProfileAllowsLegacyBackground(localProfile);
    }

    try {
      if (!await legacyProfileIsCurrent()) return;
      legacyLease = await PodcastWorkLease.acquire(repository, active);
      if (legacyLease == null) return;
      final connection = await ConnectivityProbe.check();
      final unmetered =
          connection.contains(ConnectivityResult.wifi) || connection.contains(ConnectivityResult.ethernet);
      if (connection.isEmpty || connection.every((item) => item == ConnectivityResult.none)) return;
      final ready = <(FileSource, int)>[];
      for (final (source, wifiOnly) in legacy) {
        if (wifiOnly && !unmetered) continue;
        final state = await repository.preference(active, '$podcastBackgroundStatePrefix${source.id}');
        final checked = sourceInt(state['checked']) ?? 0;
        if (DateTime.now().millisecondsSinceEpoch - checked >= const Duration(minutes: 25).inMilliseconds) {
          ready.add((source, checked));
        }
      }
      ready.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (source, _) in ready.take(10)) {
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero || !legacyLease.valid || !await legacyProfileIsCurrent()) {
          break;
        }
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
          if (!legacyLease.valid || !await legacyProfileIsCurrent()) break;
          await sources.transaction(() async {
            if (!await legacyProfileIsCurrent()) return;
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
          if (legacyLease.valid &&
              await legacyProfileIsCurrent() &&
              (await repository.sources(active)).any((entry) => entry.id == source.id)) {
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
    await legacyLease?.release();
    if (controller != null) {
      await controller.shutdown();
    } else {
      await sources.close();
    }
  }
}
