import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:plezy/models/plex/plex_home_user.dart';
import 'package:plezy/profiles/profile.dart';
import 'package:plezy/sources/podcast_automation.dart';
import 'package:plezy/sources/podcast_background_refresh.dart';
import 'package:plezy/sources/source_controller.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/sources/source_foreground_lease.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

import '../test_helpers/io_fakes.dart';

const _feed = FileSource(
  id: 'show',
  profileId: 'p',
  name: 'Show',
  endpoint: 'https://feed.example',
  kind: FileSourceKind.podcastRss,
);
const _oldFile = PublicationFile(id: 'old', name: 'old.mp3', mimeType: 'audio/mpeg', size: 3);
const _newFile = PublicationFile(id: 'new', name: 'new.mp3', mimeType: 'audio/mpeg', size: 3);
const _oldEpisode = SourceEntry(
  sourceId: 'show',
  id: 'old',
  title: 'Old',
  kind: SourceItemKind.audiobook,
  identifiers: {'podcast': 'episode', 'publishedAt': '1000000000000'},
  files: [_oldFile],
);
const _newEpisode = SourceEntry(
  sourceId: 'show',
  id: 'new',
  title: 'New',
  kind: SourceItemKind.audiobook,
  identifiers: {'podcast': 'episode', 'publishedAt': '1100000000000'},
  files: [_newFile],
);

class _Network extends ConnectivityPlatform with MockPlatformInterfaceMixin {
  List<ConnectivityResult> connection = [ConnectivityResult.wifi];
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => connection;
}

class _AudioAdapter extends SourceAdapter {
  _AudioAdapter({http.Client? client})
    : super(_feed, SourceTransport(client: client ?? MockClient((_) async => http.Response('mp3', 200))));
  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
  @override
  Future<SourcePage> browse({String? parent, String? cursor, String? query}) async => const SourcePage([]);
  @override
  Future<ContentLease> resolve(PublicationFile file) async =>
      ContentLease(Uri.parse('https://feed.example/${file.id}'), size: 3);
}

class _Sources extends SourceController {
  _Sources(SourceRepository repository, {bool background = true})
    : super(repository: repository, backgroundWorker: background);
  _AudioAdapter audio = _AudioAdapter();
  List<SourceEntry> episodes = [_oldEpisode];
  void Function()? onBrowse;
  @override
  SourceAdapter adapter(String id) => audio;
  @override
  Future<SourcePage> browse(String source, {String? parent, String? cursor, String? query}) async {
    onBrowse?.call();
    return SourcePage(episodes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // These tests intentionally open separate worker-isolate SQLite connections
  // to the same WAL file. No QueryExecutor is shared across database objects.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late _Sources sources;
  late _Network network;
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('podcast-worker-');
    final paths = PathProviderPlatform.instance;
    final previousNetwork = ConnectivityPlatform.instance;
    PathProviderPlatform.instance = FakePathProvider(directory);
    network = _Network();
    ConnectivityPlatform.instance = network;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('disk_usage'),
      (_) async => 1024 * 1024 * 1024,
    );
    sources = _Sources(
      SourceRepository(await SourceDatabase.open(), protect: (value) async => value, reveal: (value) async => value),
    );
    addTearDown(() async {
      sources.audio.close();
      await sources.shutdown();
      PathProviderPlatform.instance = paths;
      ConnectivityPlatform.instance = previousNetwork;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('disk_usage'),
        null,
      );
      await directory.delete(recursive: true);
    });
    await sources.attachBackgroundPodcasts('p', [_feed]);
    await sources.repository.saveSource(_feed, {});
    await sources.repository.savePreference(
      'p',
      PodcastAutomation.policyKey('show'),
      const PodcastPolicy(background: true, keepLatest: 1).toJson(),
    );
  });

  Future<void> run({Future<bool> Function()? authorized}) => sources.podcastAutomation.runInBackground(
    DateTime.now().add(const Duration(minutes: 1)),
    authorized ?? () async => true,
    force: true,
  );

  test('headless automation downloads, rotates owned files, and preserves active foreground playback', () async {
    await run();
    final old = await sources.downloads.local('p', 'show', _oldFile);
    expect(old, isNotNull);
    sources.episodes = [_newEpisode, _oldEpisode];
    final foreground = await SourceForegroundLease.acquire(sources.repository, 'p');
    await run();
    expect(await sources.downloads.local('p', 'show', _newFile), isNotNull);
    expect(await old!.exists(), isTrue);
    await foreground.release();
    await run();
    expect(await old.exists(), isFalse);
    expect(await sources.downloads.local('p', 'show', _newFile), isNotNull);
  });

  test('revoked authorization during a feed request stops before downloading or advancing its journal', () async {
    var authorized = true;
    sources.onBrowse = () => authorized = false;
    await run(authorized: () async => authorized);
    expect(await sources.downloads.local('p', 'show', _oldFile), isNull);
    expect(await sources.repository.preference('p', 'podcast-automation-v1:show'), isEmpty);
  });

  test('Wi-Fi-only background work does not fetch or download on cellular', () async {
    network.connection = [ConnectivityResult.mobile];
    var browsed = false;
    sources.onBrowse = () => browsed = true;
    await run();
    expect(browsed, isFalse);
    expect(await sources.downloads.local('p', 'show', _oldFile), isNull);
  });

  test('manual downloads remain outside the automatic retention journal', () async {
    await sources.podcastAutomation.protectManualDownload(_oldEpisode, _oldFile);
    await sources.content(_oldEpisode, _oldFile, automaticPodcast: true);
    final old = await sources.downloads.local('p', 'show', _oldFile);
    sources.episodes = [_newEpisode, _oldEpisode];
    await run();
    expect(await old!.exists(), isTrue);
  });

  test('background consent is scoped to the exact profile and feed and can be revoked', () async {
    final key = podcastBackgroundConsentKey('show');
    expect(await hasPodcastBackgroundConsent(sources.repository, 'p', 'show'), isFalse);
    await sources.repository.savePrivatePreference('p', key, {
      'version': 1,
      'profile': 'other',
      'source': 'show',
      'authorized': true,
    });
    expect(await hasPodcastBackgroundConsent(sources.repository, 'p', 'show'), isFalse);
    await sources.repository.savePrivatePreference('p', key, {
      'version': 1,
      'profile': 'p',
      'source': 'show',
      'authorized': true,
      'revision': 'authorized-save',
      'policy': podcastPolicyFingerprint(const PodcastPolicy(background: true, keepLatest: 1).toJson()),
    });
    expect(await hasPodcastBackgroundConsent(sources.repository, 'p', 'show'), isTrue);
    await sources.repository.savePrivatePreference('p', key, {
      'version': 1,
      'profile': 'p',
      'source': 'show',
      'authorized': false,
    });
    expect(await hasPodcastBackgroundConsent(sources.repository, 'p', 'show'), isFalse);
  });

  test('exact-feed consent is valid for PIN-protected local and virtual Plex Home IDs', () async {
    final protectedHome = Profile.virtualPlexHome(
      connectionId: 'account',
      homeUser: PlexHomeUser(
        id: 2,
        uuid: '0123456789abcdef',
        title: 'Home user',
        thumb: '',
        hasPassword: true,
        restricted: false,
        updatedAt: null,
        admin: false,
        guest: false,
        protected: true,
      ),
    );
    final policy = const PodcastPolicy(background: true, keepLatest: 1).toJson();
    for (final profile in [
      Profile.local(id: 'protected-local', displayName: 'Protected', pinHash: 'fixture', createdAt: DateTime(2026)),
      protectedHome,
    ]) {
      await sources.repository.savePreference(profile.id, PodcastAutomation.policyKey('show'), policy);
      await sources.repository.savePrivatePreference(profile.id, podcastBackgroundConsentKey('show'), {
        'version': 1,
        'profile': profile.id,
        'source': 'show',
        'authorized': true,
        'revision': 'saved-in-foreground',
        'policy': podcastPolicyFingerprint(policy),
      });
      expect(await podcastBackgroundConsentRevision(sources.repository, profile.id, 'show'), 'saved-in-foreground');
    }
  });

  test('legacy metadata-only work is limited to known unlocked local profiles', () {
    expect(
      podcastProfileAllowsLegacyBackground(Profile.local(id: 'open', displayName: 'Open', createdAt: DateTime(2026))),
      isTrue,
    );
    expect(
      podcastProfileAllowsLegacyBackground(
        Profile.local(id: 'protected', displayName: 'Protected', pinHash: 'fixture', createdAt: DateTime(2026)),
      ),
      isFalse,
    );
    expect(
      podcastProfileAllowsLegacyBackground(
        Profile.virtualPlexHome(
          connectionId: 'account',
          homeUser: PlexHomeUser(
            id: 2,
            uuid: '0123456789abcdef',
            title: 'Home user',
            thumb: '',
            hasPassword: false,
            restricted: false,
            updatedAt: null,
            admin: false,
            guest: false,
            protected: false,
          ),
        ),
      ),
      isFalse,
    );
    expect(podcastProfileAllowsLegacyBackground(null), isFalse);
  });

  test('changing saved download rules invalidates older authorization', () async {
    final policy = const PodcastPolicy(background: true, keepLatest: 1).toJson();
    await sources.repository.savePrivatePreference('p', podcastBackgroundConsentKey('show'), {
      'version': 1,
      'profile': 'p',
      'source': 'show',
      'authorized': true,
      'revision': 'original-save',
      'policy': podcastPolicyFingerprint(policy),
    });
    expect(await podcastBackgroundConsentRevision(sources.repository, 'p', 'show'), 'original-save');
    await sources.repository.savePreference('p', PodcastAutomation.policyKey('show'), {...policy, 'keepLatest': 50});
    expect(await hasPodcastBackgroundConsent(sources.repository, 'p', 'show'), isFalse);
  });

  test('a headless worker cannot create or upgrade its own permission', () async {
    await sources.podcastAutomation.scheduleConfiguredFeeds();
    expect(await hasPodcastBackgroundConsent(sources.repository, 'p', 'show'), isFalse);
    await expectLater(
      sources.podcastAutomation.savePolicy('show', const PodcastPolicy(background: true)),
      throwsA(isA<SourceException>().having((error) => error.reason, 'reason', SourceFailure.permission)),
    );
  });

  test('unlocked startup preserves legacy scope; explicit settings save authorizes and revokes', () async {
    final foreground = _Sources(
      SourceRepository(await SourceDatabase.open(), protect: (value) async => value, reveal: (value) async => value),
      background: false,
    );
    await foreground.ready;
    foreground.profileId = 'p';
    foreground.blocked = false;
    foreground.loading = false;
    foreground.sources = [_feed];
    var schedules = 0;
    final automation = PodcastAutomation(
      foreground,
      onUpdate: () {},
      scheduleBackground: () async {
        schedules++;
        return true;
      },
    );
    addTearDown(() async {
      automation.dispose();
      await automation.settled;
      foreground.audio.close();
      await foreground.shutdown();
    });
    await automation.scheduleConfiguredFeeds();
    expect(schedules, 1);
    expect(await hasPodcastBackgroundConsent(sources.repository, 'p', 'show'), isFalse);
    await automation.savePolicy('show', const PodcastPolicy(background: true, keepLatest: 1));
    final first = await podcastBackgroundConsentRevision(sources.repository, 'p', 'show');
    expect(first, isNotNull);
    await automation.savePolicy('show', const PodcastPolicy(background: true, keepLatest: 1));
    expect(await podcastBackgroundConsentRevision(sources.repository, 'p', 'show'), isNot(first));
    await automation.savePolicy('show', const PodcastPolicy(background: false));
    expect(await hasPodcastBackgroundConsent(sources.repository, 'p', 'show'), isFalse);
  });

  test('background passes respect the persisted refresh interval', () async {
    await run();
    var browsed = false;
    sources.onBrowse = () => browsed = true;
    await sources.podcastAutomation.runInBackground(DateTime.now().add(const Duration(minutes: 1)), () async => true);
    expect(browsed, isFalse);
  });

  test('revocation interrupts an in-flight enclosure and leaves resumable, incomplete state', () async {
    final started = Completer<void>(), cancelled = Completer<void>();
    final body = StreamController<List<int>>(onListen: () => started.complete(), onCancel: () => cancelled.complete());
    sources.audio.close();
    sources.audio = _AudioAdapter(
      client: MockClient.streaming(
        (_, _) async =>
            http.StreamedResponse(body.stream, 200, headers: {'content-length': '3', 'etag': 'v1'}, contentLength: 3),
      ),
    );
    var authorized = true;
    final pass = run(authorized: () async => authorized);
    await started.future;
    body.add([1]);
    authorized = false;
    await pass.timeout(const Duration(seconds: 5));
    await cancelled.future;
    await body.close();
    expect(await sources.downloads.local('p', 'show', _oldFile), isNull);
    final row = await sources.repository.download('p', sources.downloads.key('show', _oldFile));
    expect(row?['complete'], 0);
    final state = await sources.repository.preference('p', 'podcast-automation-v1:show');
    expect(state['bytes'], 3);
    expect(state.containsKey('seen'), isFalse);
  });

  test('deadline aborts an in-flight download without publishing a completed file', () async {
    final started = Completer<void>(), cancelled = Completer<void>();
    final body = StreamController<List<int>>(onListen: () => started.complete(), onCancel: () => cancelled.complete());
    sources.audio.close();
    sources.audio = _AudioAdapter(
      client: MockClient.streaming(
        (_, _) async => http.StreamedResponse(body.stream, 200, headers: {'content-length': '3'}, contentLength: 3),
      ),
    );
    final pass = sources.podcastAutomation.runInBackground(
      DateTime.now().add(const Duration(seconds: 1)),
      () async => true,
      force: true,
    );
    await started.future;
    await pass.timeout(const Duration(seconds: 5));
    await cancelled.future;
    await body.close();
    expect(await sources.downloads.local('p', 'show', _oldFile), isNull);
  });

  test('daily allowance is durable before a failed transfer and cannot be exceeded on retry', () async {
    final day = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    await sources.repository.savePreference('p', 'podcast-automation-v1:show', {
      'day': day,
      'bytes': 512 * 1024 * 1024 - 3,
    });
    var requests = 0;
    sources.audio.close();
    sources.audio = _AudioAdapter(
      client: MockClient((_) async {
        requests++;
        return http.Response('', 503);
      }),
    );
    await run();
    await run();
    expect(requests, 1);
    expect((await sources.repository.preference('p', 'podcast-automation-v1:show'))['bytes'], 512 * 1024 * 1024);
  });

  test('a foreground manual request retires a separate worker before writing its partial file', () async {
    final started = Completer<void>(), cancelled = Completer<void>();
    final body = StreamController<List<int>>(onListen: () => started.complete(), onCancel: () => cancelled.complete());
    sources.audio.close();
    sources.audio = _AudioAdapter(
      client: MockClient.streaming(
        (_, _) async =>
            http.StreamedResponse(body.stream, 200, headers: {'content-length': '3', 'etag': 'v1'}, contentLength: 3),
      ),
    );
    final foreground = _Sources(
      SourceRepository(await SourceDatabase.open(), protect: (value) async => value, reveal: (value) async => value),
      background: false,
    );
    addTearDown(() async {
      foreground.audio.close();
      await foreground.shutdown();
    });
    await foreground.ready;
    foreground.profileId = 'p';
    foreground.blocked = false;
    foreground.loading = false;
    foreground.sources = [_feed];
    foreground.audio.close();
    foreground.audio = _AudioAdapter(
      client: MockClient((_) async {
        expect(cancelled.isCompleted, isTrue);
        return http.Response('mp3', 200);
      }),
    );
    final pass = run();
    await started.future;
    body.add([1]);
    final downloaded = await foreground.content(_oldEpisode, _oldFile).timeout(const Duration(seconds: 8));
    await pass;
    await body.close();
    expect(await downloaded.readAsString(), 'mp3');
    expect(await sources.downloads.local('p', 'show', _oldFile), isNotNull);
    expect((await sources.repository.download('p', sources.downloads.key('show', _oldFile)))?['complete'], 1);
  });

  test('an unmetered download is cancelled when the network becomes cellular', () async {
    final started = Completer<void>(), cancelled = Completer<void>();
    final body = StreamController<List<int>>(onListen: () => started.complete(), onCancel: () => cancelled.complete());
    sources.audio.close();
    sources.audio = _AudioAdapter(
      client: MockClient.streaming(
        (_, _) async => http.StreamedResponse(body.stream, 200, headers: {'content-length': '3'}, contentLength: 3),
      ),
    );
    final pass = run();
    await started.future;
    network.connection = [ConnectivityResult.mobile];
    await pass.timeout(const Duration(seconds: 5));
    await cancelled.future;
    await body.close();
    expect(await sources.downloads.local('p', 'show', _oldFile), isNull);
  });

  test('low storage preserves the previous offline episode when a replacement cannot download', () async {
    await run();
    final old = await sources.downloads.local('p', 'show', _oldFile);
    sources.episodes = [_newEpisode, _oldEpisode];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('disk_usage'),
      (_) async => 0,
    );
    await run();
    expect(await old!.exists(), isTrue);
    expect(await sources.downloads.local('p', 'show', _newFile), isNull);
  });

  test('profile deletion joins the other engine before deleting files and cannot resurrect rows', () async {
    final started = Completer<void>(), cancelled = Completer<void>();
    final body = StreamController<List<int>>(onListen: () => started.complete(), onCancel: () => cancelled.complete());
    sources.audio.close();
    sources.audio = _AudioAdapter(
      client: MockClient.streaming(
        (_, _) async =>
            http.StreamedResponse(body.stream, 200, headers: {'content-length': '3', 'etag': 'v1'}, contentLength: 3),
      ),
    );
    final foreground = _Sources(
      SourceRepository(await SourceDatabase.open(), protect: (value) async => value, reveal: (value) async => value),
      background: false,
    );
    addTearDown(() async {
      foreground.audio.close();
      await foreground.shutdown();
    });
    await foreground.ready;
    final pass = run();
    await started.future;
    body.add([1]);
    // Let the lease enforce its own takeover deadline. The test runner still bounds the full scenario.
    await foreground.forgetProfile('p');
    await cancelled.future;
    await pass;
    await body.close();
    expect(await sources.repository.sources('p'), isEmpty);
    expect(await sources.repository.downloads('p'), isEmpty);
    expect(await Directory('${sources.downloads.directory.path}/${sourceDigest('p')}').exists(), isFalse);
    // The durable tombstone keeps a surviving, stale engine from re-acquiring
    // its journal, and deleting twice is safe.
    await foreground.forgetProfile('p');
    await sources.attachBackgroundPodcasts('p', [_feed]);
    await run();
    expect(await sources.repository.downloads('p'), isEmpty);
  });
}
