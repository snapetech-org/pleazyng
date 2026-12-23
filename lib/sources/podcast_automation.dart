import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../services/connectivity_probe.dart';
import '../services/new_episode_notification_service.dart';
import '../services/remote_streams/preparation_scheduler.dart';
import '../utils/app_logger.dart';
import 'podcast_library.dart';
import 'adapters/podcast_rss_source.dart';
import 'podcast_metadata.dart';
import 'podcast_background_consent.dart';
import 'podcast_work_lease.dart';
import 'source_foreground_lease.dart';
import 'source_controller.dart';
import 'source_models.dart';

final class PodcastPolicy {
  const PodcastPolicy({
    this.keepLatest = 0,
    this.removeFinishedDays = 0,
    this.notify = false,
    this.wifiOnly = true,
    this.background = false,
  });
  final int keepLatest, removeFinishedDays;
  final bool notify, wifiOnly;
  final bool background;
  factory PodcastPolicy.fromJson(Map<String, dynamic> value) => PodcastPolicy(
    keepLatest: (sourceInt(value['keepLatest']) ?? 0).clamp(0, 50).toInt(),
    removeFinishedDays: (sourceInt(value['removeFinishedDays']) ?? 0).clamp(0, 365).toInt(),
    notify: value['notify'] == true,
    wifiOnly: value['wifiOnly'] != false,
    background: value['background'] == true,
  );
  Map<String, dynamic> toJson() => {
    'keepLatest': keepLatest,
    'removeFinishedDays': removeFinishedDays,
    'notify': notify,
    'wifiOnly': wifiOnly,
    'background': background,
  };
}

/// Foreground and explicitly authorized OS-worker discovery share one journal,
/// download budget and retention policy. Scheduling is conditional on the OS;
/// a saved policy does not promise a particular wake-up or closed-TV operation.
final class PodcastAutomation with WidgetsBindingObserver {
  PodcastAutomation(
    this.sources, {
    required this.onUpdate,
    this.backgroundWorker = false,
    Future<bool> Function()? scheduleBackground,
  }) : _scheduleBackground = scheduleBackground ?? PreparationScheduler.schedule {
    try {
      if (!backgroundWorker) {
        WidgetsBinding.instance.addObserver(this);
        _observing = true;
      }
    } on Object {
      /* headless source owner */
    }
    if (!backgroundWorker) _timer = Timer.periodic(const Duration(minutes: 30), (_) => unawaited(refresh()));
  }
  final SourceController sources;
  final Future<bool> Function() _scheduleBackground;
  final bool backgroundWorker;
  DateTime? _backgroundDeadline;
  Future<bool> Function()? _backgroundAuthorized;
  bool _backgroundRequiresUnmetered = false;
  PodcastWorkLease? _lease;
  final void Function() onUpdate;
  int revision = 0;
  int lastFailedCount = 0;
  final Set<String> _manualClaims = {};
  bool _manualClaimsOverflow = false;
  Timer? _timer;
  Future<void>? _pass;
  Future<void> _manualQueue = Future.value();
  int _manualRequests = 0;
  ({String profile, String source, PublicationFile file})? _automaticDownload;
  bool _disposed = false, _observing = false, _foreground = true;
  static const _dailyBytes = 512 * 1024 * 1024;
  static String policyKey(String source) => '$podcastPolicyPrefix$source';
  static String _stateKey(String source) => 'podcast-automation-v1:$source';

  Future<PodcastPolicy> policy(String source) async {
    sources.requireSession();
    final epoch = sources.generation, profile = sources.profileId!;
    final value = await sources.repository.preference(profile, policyKey(source));
    sources.requireSession(epoch);
    return PodcastPolicy.fromJson(value);
  }

  Future<DateTime?> lastRefresh(String source) async {
    sources.requireSession();
    final epoch = sources.generation, profile = sources.profileId!;
    final state = await sources.repository.preference(profile, _stateKey(source));
    final background = await sources.repository.preference(profile, '$podcastBackgroundStatePrefix$source');
    sources.requireSession(epoch);
    final foregroundTime = sourceInt(state['lastRefresh']) ?? 0,
        backgroundTime = sourceInt(background['lastRefresh']) ?? 0;
    final timestamp = foregroundTime > backgroundTime ? foregroundTime : backgroundTime;
    return timestamp <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(timestamp);
  }

  Future<void> savePolicy(String source, PodcastPolicy policy) async {
    if (backgroundWorker) throw const SourceException(SourceFailure.permission);
    sources.requireSession();
    final epoch = sources.generation, profile = sources.profileId!;
    final configuredSources = await sources.repository.sources(profile);
    sources.requireSession(epoch);
    if (!configuredSources.any((s) => s.id == source && s.kind == FileSourceKind.podcastRss)) {
      throw const SourceException(SourceFailure.unavailable);
    }
    await sources.repository.database.transaction(() async {
      sources.requireSession(epoch);
      await sources.repository.savePreference(profile, policyKey(source), policy.toJson());
      await sources.repository.savePrivatePreference(profile, podcastBackgroundConsentKey(source), {
        'profile': profile,
        'source': source,
        'authorized': policy.background,
        'version': 1,
        'revision': const Uuid().v4(),
        'policy': podcastPolicyFingerprint(policy.toJson()),
      });
      sources.requireSession(epoch);
    });
    sources.requireSession(epoch);
    if (policy.notify) {
      await NewEpisodeNotificationService.instance.requestPodcastPermission();
      sources.requireSession(epoch);
    }
    if (policy.background) unawaited(_scheduleBackground());
    unawaited(refresh(force: true));
  }

  Future<void> scheduleConfiguredFeeds() async {
    if (backgroundWorker) return;
    try {
      sources.requireSession();
      final epoch = sources.generation;
      var configured = false;
      for (final feed in sources.sources.where((source) => source.kind == FileSourceKind.podcastRss)) {
        sources.requireSession(epoch);
        // Legacy metadata-only permission cannot silently become permission to
        // download, notify or delete files. Only saving the explanatory dialog
        // in an unlocked foreground session creates the stronger consent.
        if ((await policy(feed.id)).background) configured = true;
      }
      sources.requireSession(epoch);
      if (configured) await _scheduleBackground();
    } on SourceException {
      // Profile changes retire this scheduling request.
    }
  }

  static String _manualKey(String key) => 'podcast-manual-file-v1:${sourceDigest(key)}';
  Future<void> protectManualDownload(SourceEntry entry, PublicationFile file) async {
    sources.requireSession();
    final epoch = sources.generation, profile = sources.profileId!;
    final key = sources.downloads.key(entry.sourceId, file);
    if (_manualClaims.length < 10000) {
      _manualClaims.add(sourceKey(profile, key));
    } else {
      _manualClaimsOverflow = true;
    }
    await sources.repository.savePreference(profile, _manualKey(key), {'manual': true});
    sources.requireSession(epoch);
  }

  bool _manualClaimed(String profile, String key) =>
      _manualClaimsOverflow || _manualClaims.contains(sourceKey(profile, key));
  Future<bool> _manuallyProtected(String profile, String key) async =>
      _manualClaimed(profile, key) || (await sources.repository.preference(profile, _manualKey(key)))['manual'] == true;

  /// Foreground downloads take over the cross-engine lease before touching a
  /// partial file. The worker retires when it sees this durable request.
  Future<T> withForegroundOwnership<T>(Future<T> Function() operation) {
    sources.requireSession();
    if (backgroundWorker) throw const SourceException(SourceFailure.permission);
    final epoch = sources.generation, profile = sources.profileId!;
    _manualRequests++;
    final transfer = _automaticDownload;
    if (transfer != null) sources.downloads.cancel(transfer.profile, transfer.source, transfer.file);
    final previous = _manualQueue;
    final pending = () async {
      await previous;
      sources.requireSession(epoch);
      return PodcastWorkLease.withForegroundPriority(
        sources.repository,
        profile,
        operation,
        retireLocal: _pass,
        check: () => sources.requireSession(epoch),
      );
    }();
    _manualQueue = pending.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      _manualRequests--;
    });
    return pending;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      unawaited(refresh());
    }
  }

  Future<void> runInBackground(DateTime deadline, Future<bool> Function() authorized, {bool force = false}) async {
    if (!backgroundWorker ||
        _disposed ||
        _backgroundDeadline != null ||
        !DateTime.now().isBefore(deadline) ||
        !await authorized()) {
      return;
    }
    _foreground = true;
    _backgroundDeadline = deadline;
    _backgroundAuthorized = authorized;
    Future<void>? verification;
    void cancel() {
      if (!_foreground) return;
      _foreground = false;
      // Close feed transports as well as byte writers, invalidating their
      // session before a late request can publish cache or download state.
      sources.cancelBackgroundPodcasts();
    }

    Future<void> verify() async {
      try {
        if (!DateTime.now().isBefore(deadline) ||
            !await authorized() ||
            await PodcastWorkLease.manualRequested(sources.repository, sources.profileId!) ||
            (_lease != null && !_lease!.valid)) {
          cancel();
          return;
        }
        final connection = await ConnectivityProbe.check();
        if (connection.isEmpty ||
            connection.every((item) => item == ConnectivityResult.none) ||
            (_backgroundRequiresUnmetered &&
                !connection.any((item) => item == ConnectivityResult.wifi || item == ConnectivityResult.ethernet))) {
          cancel();
        }
      } on Object {
        cancel();
      }
    }

    final cancellation = Timer(deadline.difference(DateTime.now()), cancel);
    final watchdog = Timer.periodic(const Duration(seconds: 1), (_) {
      verification ??= verify().whenComplete(() => verification = null);
    });
    try {
      await refresh(force: force);
    } finally {
      cancellation.cancel();
      watchdog.cancel();
      await verification;
      sources.downloads.cancelAll();
      await sources.downloads.settleCancelled();
      _backgroundDeadline = null;
      _backgroundAuthorized = null;
      _backgroundRequiresUnmetered = false;
    }
  }

  Future<void> refresh({bool force = false}) {
    if (_disposed ||
        !_foreground ||
        _manualRequests > 0 ||
        sources.blocked ||
        sources.loading ||
        sources.profileId == null) {
      return Future.value();
    }
    if (_pass != null) {
      return _pass!;
    }
    final epoch = sources.generation;
    return _pass =
        (() async {
              final lease = await PodcastWorkLease.acquire(sources.repository, sources.profileId!);
              if (lease == null) return;
              _lease = lease;
              try {
                await _refresh(epoch, force: force);
              } finally {
                _lease = null;
                await lease.release();
              }
            })()
            .catchError((Object error) {
              if (sources.current(epoch)) {
                appLogger.w('Podcast discovery stopped (${error.runtimeType})');
              }
            })
            .whenComplete(() {
              _pass = null;
              if (!_disposed && sources.generation != epoch) {
                unawaited(refresh());
              }
            });
  }

  Future<void> _refresh(int epoch, {required bool force}) async {
    final profile = sources.profileId!;
    lastFailedCount = 0;
    Future<void> check() async {
      sources.requireSession(epoch);
      if (_disposed ||
          !_foreground ||
          _manualRequests > 0 ||
          _lease?.valid != true ||
          (backgroundWorker &&
              (_backgroundDeadline == null ||
                  !DateTime.now().isBefore(_backgroundDeadline!) ||
                  !await (_backgroundAuthorized?.call() ?? Future.value(false))))) {
        throw const SourceException(SourceFailure.cancelled);
      }
    }

    final connection = await ConnectivityProbe.check();
    await check();
    if (connection.isEmpty || connection.every((item) => item == ConnectivityResult.none)) return;
    final unmetered = connection.contains(ConnectivityResult.wifi) || connection.contains(ConnectivityResult.ethernet);
    // Rotate bounded batches so a large subscription list does not monopolize
    // the network and every show eventually receives a turn.
    final feeds = sources.sources.where((s) => s.kind == FileSourceKind.podcastRss).toList();
    final rotation = await sources.repository.preference(profile, 'podcast-poll-rotation-v1');
    await check();
    final start = (sourceInt(rotation['offset']) ?? 0) % (feeds.isEmpty ? 1 : feeds.length);
    for (var i = 0; i < feeds.length && i < 50; i++) {
      await check();
      final source = feeds[(start + i) % feeds.length];
      try {
        final rules = await policy(source.id);
        if (backgroundWorker && (!rules.background || (rules.wifiOnly && !unmetered))) continue;
        _backgroundRequiresUnmetered = backgroundWorker && rules.wifiOnly;
        var state = await sources.repository.preference(profile, _stateKey(source.id));
        await check();
        final now = DateTime.now();
        final last = sourceInt(state['lastRefresh']) ?? 0;
        if (!force && now.millisecondsSinceEpoch - last < const Duration(minutes: 25).inMilliseconds) {
          continue;
        }
        await sources.browse(source.id);
        await check();
        var page = await sources.browse(source.id, parent: 'podcast:episodes');
        await check();
        final rootEntries = [...page.entries];
        final adapter = sources.adapter(source.id);
        while (page.next != null &&
            adapter is PodcastRssSourceAdapter &&
            await adapter.cursorIsLatestFeed(page.next!)) {
          await check();
          page = await sources.browse(source.id, parent: 'podcast:episodes', cursor: page.next);
          rootEntries.addAll(page.entries);
          if (rootEntries.length > 10000) {
            throw const SourceException(SourceFailure.invalidData);
          }
        }
        await check();
        final episodes = rootEntries.where((e) => !e.isFolder).toList()
          ..sort(
            (a, b) => (podcastPublishedAt(b)?.millisecondsSinceEpoch ?? 0).compareTo(
              podcastPublishedAt(a)?.millisecondsSinceEpoch ?? 0,
            ),
          );
        final seen = (state['seen'] as List? ?? const []).whereType<String>().toSet();
        final hasBaseline = state.containsKey('seen');
        final fresh = episodes.where((episode) => !seen.contains(episode.id)).toList();
        if (hasBaseline && rules.notify && fresh.isNotEmpty) {
          await NewEpisodeNotificationService.instance.notifyPodcastEpisode(
            profileId: profile,
            sourceId: source.id,
            show: source.name,
            episode: fresh.first.title,
            isCurrent: () =>
                sources.current(epoch) && !sources.blocked && !_disposed && _foreground && _lease?.valid == true,
            background: backgroundWorker,
            backgroundAuthorized: _backgroundAuthorized,
          );
        }
        await check();
        final managedKeys = sourceMap(
          state['managed'],
        ).values.map((value) => sourceMap(value)['entry']).whereType<String>();
        final progress = await sources.repository.progressForEntries(profile, {
          ...episodes.map((e) => e.key),
          ...managedKeys,
        });
        final latest = <String, PublicationProgress>{};
        for (final value in progress) {
          if ((latest[value.entryKey]?.updatedAt ?? -1) < value.updatedAt) {
            latest[value.entryKey] = value;
          }
        }
        final candidates = episodes
            .where((entry) => latest[entry.key]?.finished != true)
            .take(rules.keepLatest)
            .toList();
        final desired = candidates.map((e) => e.key).toSet();
        final managed = <String, dynamic>{...sourceMap(state['managed'])};
        final day = now.toUtc().toIso8601String().substring(0, 10);
        var used = state['day'] == day ? sourceInt(state['bytes']) ?? 0 : 0;
        if (rules.keepLatest > 0 && (!rules.wifiOnly || unmetered)) {
          for (final episode in candidates) {
            await check();
            for (final file in episode.files.where((f) => !f.sampleOnly)) {
              final length = file.size;
              if (length == null || length <= 0 || length > _dailyBytes - used) {
                continue;
              }
              if (await sources.downloads.local(profile, source.id, file) != null) {
                continue;
              }
              await check();
              final key = sources.downloads.key(source.id, file);
              if (await _manuallyProtected(profile, key)) {
                continue;
              }
              await check();
              final existing = await sources.repository.download(profile, key);
              if (existing != null && !managed.containsKey(key)) {
                continue;
              }
              if (!managed.containsKey(key) && managed.length >= 2000) {
                continue;
              }
              managed[key] = {'entry': episode.key, 'file': file.toJson()};
              // Reserve the declared bytes before starting, so engine death or
              // an interrupted transfer cannot reset this feed's daily budget.
              used += length;
              state = {...state, 'managed': managed, 'day': day, 'bytes': used};
              await sources.repository.savePreference(profile, _stateKey(source.id), state);
              await check();
              try {
                _automaticDownload = (profile: profile, source: source.id, file: file);
                await sources.content(episode, file, automaticPodcast: true);
                await check();
              } on SourceException catch (error) {
                if (error.reason == SourceFailure.cancelled) {
                  rethrow;
                }
                break;
              } finally {
                _automaticDownload = null;
              }
            }
          }
        }
        // Only rotate unplayed files once the desired episodes are usable offline.
        // A metered connection, failed fetch, quota or incomplete feed may leave gaps.
        var replacementsReady = candidates.isNotEmpty;
        for (final candidate in candidates) {
          final files = candidate.files.where((file) => !file.sampleOnly);
          if (files.isEmpty) replacementsReady = false;
          for (final file in files) {
            if (await sources.downloads.local(profile, source.id, file) == null) replacementsReady = false;
          }
          if (!replacementsReady) break;
        }
        final byKey = {for (final episode in episodes) episode.key: episode};
        for (final record in managed.entries.toList()) {
          await check();
          final data = sourceMap(record.value), entryKey = data['entry'] as String?;
          if (entryKey == null) {
            continue;
          }
          final entry = byKey[entryKey];
          if (entry == null && sources.activeProgressKeys.isNotEmpty) {
            continue;
          }
          if (entry != null && sources.activeProgressKeys.contains(PodcastLibrary.seed(entry).key)) {
            continue;
          }
          final currentProgress = latest[entryKey];
          if (currentProgress != null && sources.activeProgressKeys.contains(currentProgress.key)) {
            continue;
          }
          final finishedExpired =
              rules.removeFinishedDays > 0 &&
              currentProgress?.finished == true &&
              now.millisecondsSinceEpoch - currentProgress!.updatedAt >=
                  Duration(days: rules.removeFinishedDays).inMilliseconds;
          final outside = replacementsReady && !desired.contains(entryKey) && (currentProgress?.fraction ?? 0) == 0;
          if (!finishedExpired && !outside) {
            continue;
          }
          if (await _manuallyProtected(profile, record.key)) {
            managed.remove(record.key);
            continue;
          }
          await check();
          final file = PublicationFile.fromJson(sourceMap(data['file']));
          // Only files claimed by this automation journal are eligible. A
          // manual download discovered before claiming is never enrolled.
          await sources.downloads.cancelAndWait(profile, source.id, file);
          await check();
          await SourceForegroundLease.runWhenUnused(sources.repository, profile, () async {
            await check();
            if (await _manuallyProtected(profile, record.key)) return;
            await sources.downloads.remove(
              profile,
              source.id,
              file,
              shouldRemove: () =>
                  !_disposed &&
                  _foreground &&
                  sources.current(epoch) &&
                  !sources.blocked &&
                  sources.activeProgressKeys.isEmpty &&
                  !_manualClaimed(profile, record.key) &&
                  _lease?.valid == true,
            );
          }, allowedOwner: backgroundWorker ? null : sources.foregroundOwnerId);
          if (await sources.repository.download(profile, record.key) == null) {
            managed.remove(record.key);
          }
        }
        await check();
        await sources.repository.savePreference(profile, _stateKey(source.id), {
          'lastRefresh': now.millisecondsSinceEpoch,
          'seen': episodes.map((e) => e.id).take(10000).toList(),
          'managed': managed,
          'day': day,
          'bytes': used,
        });
      } on SourceException catch (error) {
        if (error.reason == SourceFailure.cancelled) {
          rethrow;
        }
        lastFailedCount++;
        appLogger.w('Podcast discovery could not refresh one show (${error.reason.name})');
      } on Object catch (error) {
        lastFailedCount++;
        appLogger.w('Podcast discovery could not refresh one show (${error.runtimeType})');
      }
    }
    await check();
    await sources.repository.savePreference(profile, 'podcast-poll-rotation-v1', {'offset': start + 50});
    await check();
    revision++;
    onUpdate();
  }

  Future<void> get settled => Future.wait([?_pass, _manualQueue]);
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
    }
  }
}
