import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plezy/sources/gpodder_client.dart';
import 'package:plezy/sources/podcast_automation.dart';
import 'package:plezy/sources/podcast_library.dart';
import 'package:plezy/sources/podcast_sync.dart';
import 'package:plezy/sources/source_controller.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

import '../test_helpers/io_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SourceController controller;
  late PodcastSync sync;
  late Future<http.Response> Function(http.Request) respond;
  final config = GpodderConfig(
    endpoint: 'https://sync.example',
    username: 'user',
    password: 'example',
    device: 'player',
    progress: false,
  );

  setUp(() async {
    final previous = PathProviderPlatform.instance;
    final directory = await Directory.systemTemp.createTemp('podcast-sync-');
    PathProviderPlatform.instance = FakePathProvider(directory);
    final repository = SourceRepository(
      SourceDatabase(NativeDatabase.memory()),
      protect: (s) async => 'enc:v1:$s',
      reveal: (s) async => s.startsWith('enc:v1:') ? s.substring(7) : s,
    );
    controller = SourceController(repository: repository);
    await controller.ready;
    controller.profileId = 'profile';
    controller.loading = false;
    controller.blocked = false;
    sync = PodcastSync(
      controller,
      onUpdate: () {},
      newTransport: () => SourceTransport(client: MockClient(respond)),
    );
    addTearDown(() async {
      sync.cancel();
      await sync.settled;
      controller.dispose();
      await Future<void>.delayed(Duration.zero);
      PathProviderPlatform.instance = previous;
      await directory.delete(recursive: true);
    });
  });

  test('disconnect stays effective when an earlier login finishes late', () async {
    final started = Completer<void>(), release = Completer<void>();
    respond = (_) async {
      started.complete();
      await release.future;
      return http.Response('', 200);
    };
    final login = sync.configure(config).then<void>((_) {}, onError: (Object _) {});
    await started.future;
    final disconnect = sync.configure(null);
    await Future<void>.delayed(Duration.zero);
    release.complete();
    await Future.wait([login, disconnect]);
    expect(await sync.config(), isNull);
    expect(sync.phase, PodcastSyncPhase.disabled);
  });

  test('policy save uses a persisted subscription while the active source list refreshes', () async {
    const feed = FileSource(
      id: 'show',
      profileId: 'profile',
      kind: FileSourceKind.podcastRss,
      name: 'Podcast',
      endpoint: 'https://feed.example',
    );
    await controller.repository.saveSource(feed, {});
    controller.sources = const [];

    const policy = PodcastPolicy(wifiOnly: false);
    await controller.podcastAutomation.savePolicy(feed.id, policy);

    expect((await controller.podcastAutomation.policy(feed.id)).toJson(), policy.toJson());
  });

  test('a run after cancellation waits for cleanup and processes the new profile', () async {
    final started = Completer<void>(), release = Completer<void>();
    var reads = 0;
    respond = (request) async {
      if (request.method == 'GET' && ++reads == 1) {
        started.complete();
        await release.future;
      }
      return http.Response('{"add":[],"remove":[],"timestamp":1}', 200);
    };
    await sync.configure(config);
    await controller.repository.savePrivatePreference('second', PodcastSync.configKey, config.toJson());
    final first = sync.run();
    await started.future;
    sync.cancel();
    controller.generation++;
    controller.profileId = 'second';
    final second = sync.run();
    release.complete();
    await Future.wait([first, second]);
    expect(reads, 2);
    expect(sync.phase, PodcastSyncPhase.complete);
  });

  test('resubscribing cancels a remote removal deferred during playback', () async {
    const feed = 'https://feed.example/rss';
    const source = FileSource(
      id: 'rss',
      profileId: 'profile',
      kind: FileSourceKind.podcastRss,
      name: 'Podcast',
      endpoint: 'https://feed.example',
    );
    await controller.repository.saveSource(source, {'feedUrl': feed});
    controller.sources = [source];
    var reads = 0;
    respond = (request) async {
      if (request.method == 'POST') return http.Response('{}', 200);
      reads++;
      return http.Response(
        jsonEncode({
          'timestamp': reads,
          'add': [if (reads == 3) feed],
          'remove': [if (reads == 2) feed],
        }),
        200,
      );
    };
    await sync.configure(config);
    await sync.run();
    controller.activeProgressKeys.add('playing');
    await sync.run();
    expect(sync.pendingCount, 1);
    controller.activeProgressKeys.clear();
    await sync.run();
    expect(sync.phase, PodcastSyncPhase.complete);
    expect(sync.pendingCount, 0);
    expect((await controller.repository.sources('profile')).map((s) => s.id), [source.id]);
  });

  test('remote episode actions resolve through URL aliases', () async {
    const localFeed = 'https://feed.example/rss';
    const localEpisode = 'https://cdn.example/episode.mp3';
    const remoteFeed = 'https://sync.example/feed';
    const remoteEpisode = 'https://sync.example/episode';
    const entry = SourceEntry(
      sourceId: 'show',
      id: 'episode:one',
      title: 'Episode',
      kind: SourceItemKind.music,
      identifiers: {'podcast': 'episode', 'podcastSyncIdentity': 'placeholder'},
      files: [PublicationFile(id: 'episode:one', name: 'episode.mp3', mimeType: 'audio/mpeg', durationMs: 60000)],
    );
    final localEntry = entry.copyWith(
      identifiers: {'podcast': 'episode', 'podcastSyncIdentity': podcastSyncIdentity(localFeed, localEpisode)},
    );
    await controller.repository.cacheEntries('profile', [localEntry]);
    respond = (request) async {
      if (request.method == 'POST') return http.Response('{}', 200);
      return http.Response(
        jsonEncode({
          'timestamp': 1,
          'actions': [
            {'podcast': remoteFeed, 'episode': remoteEpisode, 'action': 'play', 'position': 20, 'total': 60},
          ],
        }),
        200,
      );
    };
    await sync.configure(
      GpodderConfig(
        endpoint: 'https://sync.example',
        username: 'user',
        password: 'example',
        device: 'player',
        subscriptions: false,
      ),
    );
    final activeConfig = await sync.config();
    await controller.repository.savePrivatePreference(
      'profile',
      'podcast-gpodder-state-v1:${PodcastSync.account(activeConfig!)}',
      {
        'aliases': {localFeed: remoteFeed, localEpisode: remoteEpisode},
      },
    );

    await sync.run();

    final progress = await controller.repository.progress('profile', PodcastLibrary.seed(localEntry).key);
    expect(progress?.positionMs, 20000);
  });

  test('remote alias candidates preserve the first three stored matches', () async {
    const localFeed = 'https://feed.example/fourth';
    const localEpisode = 'https://cdn.example/episode.mp3';
    const remoteFeed = 'https://sync.example/feed';
    const remoteEpisode = 'https://sync.example/episode';
    final entry = SourceEntry(
      sourceId: 'show',
      id: 'episode:one',
      title: 'Episode',
      kind: SourceItemKind.music,
      identifiers: {'podcast': 'episode', 'podcastSyncIdentity': podcastSyncIdentity(localFeed, localEpisode)},
      files: const [PublicationFile(id: 'episode:one', name: 'episode.mp3', mimeType: 'audio/mpeg', durationMs: 60000)],
    );
    await controller.repository.cacheEntries('profile', [entry]);
    respond = (request) async {
      if (request.method == 'POST') return http.Response('{}', 200);
      return http.Response(
        jsonEncode({
          'timestamp': 1,
          'actions': [
            {'podcast': remoteFeed, 'episode': remoteEpisode, 'action': 'play', 'position': 20, 'total': 60},
          ],
        }),
        200,
      );
    };
    await sync.configure(
      GpodderConfig(
        endpoint: 'https://sync.example',
        username: 'user',
        password: 'example',
        device: 'player',
        subscriptions: false,
      ),
    );
    final activeConfig = (await sync.config())!;
    await controller.repository.savePrivatePreference(
      'profile',
      'podcast-gpodder-state-v1:${PodcastSync.account(activeConfig)}',
      {
        'aliases': {
          'https://feed.example/first': remoteFeed,
          'https://feed.example/second': remoteFeed,
          'https://feed.example/third': remoteFeed,
          localFeed: remoteFeed,
          localEpisode: remoteEpisode,
        },
      },
    );

    await sync.run();

    expect(await controller.repository.progress('profile', PodcastLibrary.seed(entry).key), isNull);
    expect(sync.pendingCount, 1);
  });

  test('cyclic aliases still fail the remote action pass as invalid data', () async {
    respond = (request) async {
      if (request.method == 'POST') return http.Response('{}', 200);
      return http.Response(
        jsonEncode({
          'timestamp': 1,
          'actions': [
            {
              'podcast': 'https://sync.example/feed',
              'episode': 'https://sync.example/episode',
              'action': 'play',
              'position': 20,
              'total': 60,
            },
          ],
        }),
        200,
      );
    };
    await sync.configure(
      GpodderConfig(
        endpoint: 'https://sync.example',
        username: 'user',
        password: 'example',
        device: 'player',
        subscriptions: false,
      ),
    );
    final activeConfig = (await sync.config())!;
    await controller.repository.savePrivatePreference(
      'profile',
      'podcast-gpodder-state-v1:${PodcastSync.account(activeConfig)}',
      {
        'aliases': {
          'https://sync.example/old-a': 'https://sync.example/old-b',
          'https://sync.example/old-b': 'https://sync.example/old-a',
        },
      },
    );

    await sync.run();

    expect(sync.phase, PodcastSyncPhase.failed);
    expect(sync.failure, SourceFailure.invalidData);
  });

  test('an active outbound episode remains retryable on the next sync pass', () async {
    const feed = 'https://feed.example/rss';
    const episode = 'https://cdn.example/episode.mp3';
    final source = FileSource(
      id: 'show',
      profileId: 'profile',
      kind: FileSourceKind.podcastRss,
      name: 'Podcast',
      endpoint: 'https://feed.example',
    );
    final feedIdentity = Uri.parse(feed).replace(queryParameters: <String, String>{}, fragment: '').toString();
    final hint =
        'enc:v1:${jsonEncode({'schemaVersion': 1, 'profile': 'profile', 'source': 'show', 'feed': sourceDigest(feedIdentity), 'enclosure': episode})}';
    final entry = SourceEntry(
      sourceId: source.id,
      id: 'episode:one',
      title: 'Episode',
      kind: SourceItemKind.music,
      identifiers: {'podcast': 'episode', 'podcastSyncIdentity': podcastSyncIdentity(feed, episode)},
      files: [
        PublicationFile(
          id: 'episode:one',
          name: 'episode.mp3',
          mimeType: 'audio/mpeg',
          durationMs: 60000,
          sealedAccessHint: hint,
        ),
      ],
    );
    await controller.repository.saveSource(source, {'feedUrl': feed});
    controller.sources = [source];
    await controller.repository.cacheEntries('profile', [entry]);
    final progress = await controller.repository.saveProgress(
      'profile',
      PodcastLibrary.seed(entry).copyWith(positionMs: 15000),
    );
    var posts = 0;
    respond = (request) async {
      if (request.method == 'POST' && request.url.path.endsWith('/episodes/user.json')) {
        posts++;
        return http.Response('{}', 200);
      }
      return http.Response(jsonEncode({'actions': [], 'timestamp': 1}), 200);
    };
    await sync.configure(
      GpodderConfig(
        endpoint: 'https://sync.example',
        username: 'user',
        password: 'example',
        device: 'player',
        subscriptions: false,
      ),
    );
    final activeConfig = (await sync.config())!;
    await controller.repository.savePrivatePreference(
      'profile',
      'podcast-gpodder-state-v1:${PodcastSync.account(activeConfig)}',
      {'outboundCursorVersion': 2, 'outboundAfter': 999},
    );
    expect(
      await controller.repository.podcastSyncChanges('profile', PodcastSync.account((await sync.config())!)),
      hasLength(1),
    );
    controller.activeProgressKeys.add(progress.key);

    await sync.run();
    controller.activeProgressKeys.clear();
    await sync.run();

    expect(sync.phase, PodcastSyncPhase.complete, reason: 'failure: ${sync.failure}');
    expect(posts, 1);
  });

  test('choosing local progress in a gPodder conflict schedules an outbound retry', () async {
    const feed = 'https://feed.example/rss';
    const episode = 'https://cdn.example/episode.mp3';
    final source = FileSource(
      id: 'show',
      profileId: 'profile',
      kind: FileSourceKind.podcastRss,
      name: 'Podcast',
      endpoint: 'https://feed.example',
    );
    final feedIdentity = Uri.parse(feed).replace(queryParameters: <String, String>{}, fragment: '').toString();
    final entry = SourceEntry(
      sourceId: source.id,
      id: 'episode:one',
      title: 'Episode',
      kind: SourceItemKind.music,
      identifiers: {'podcast': 'episode', 'podcastSyncIdentity': podcastSyncIdentity(feed, episode)},
      files: [
        PublicationFile(
          id: 'episode:one',
          name: 'episode.mp3',
          mimeType: 'audio/mpeg',
          durationMs: 60000,
          sealedAccessHint:
              'enc:v1:${jsonEncode({'schemaVersion': 1, 'profile': 'profile', 'source': 'show', 'feed': sourceDigest(feedIdentity), 'enclosure': episode})}',
        ),
      ],
    );
    await controller.repository.saveSource(source, {'feedUrl': feed});
    controller.sources = [source];
    await controller.repository.cacheEntries('profile', [entry]);
    final local = await controller.repository.saveProgress(
      'profile',
      PodcastLibrary.seed(entry).copyWith(positionMs: 15000),
    );
    expect(
      await controller.repository.podcastEntryBySyncIdentity('profile', podcastSyncIdentity(feed, episode)),
      isNotNull,
    );
    var actionReads = 0;
    var posts = 0;
    respond = (request) async {
      if (request.method == 'POST' && request.url.path.endsWith('/episodes/user.json')) {
        posts++;
        return http.Response('{}', 200);
      }
      if (request.method != 'GET' || !request.url.path.endsWith('/episodes/user.json')) {
        return http.Response('{}', 200);
      }
      return http.Response(
        jsonEncode({
          'timestamp': 1,
          'actions': [
            if (actionReads++ == 0)
              {'podcast': feed, 'episode': episode, 'action': 'play', 'position': 25, 'total': 60},
          ],
        }),
        200,
      );
    };
    await sync.configure(
      GpodderConfig(
        endpoint: 'https://sync.example',
        username: 'user',
        password: 'example',
        device: 'player',
        subscriptions: false,
      ),
    );
    expect(
      await controller.repository.podcastSyncAck('profile', PodcastSync.account((await sync.config())!), local.key),
      isNull,
    );

    await sync.run();
    expect(sync.phase, PodcastSyncPhase.complete, reason: 'failure: ${sync.failure}');
    expect((await controller.repository.progress('profile', local.key))?.positionMs, 15000);
    final conflicts = await sync.conflicts();
    expect(conflicts, hasLength(1));
    expect(posts, 0);
    final conflict = conflicts.single;
    await sync.resolveConflict(
      local.key,
      useRemote: false,
      expectedRevision: local.revision,
      expectedRemoteHash: conflict['remoteHash'] as String,
    );
    await sync.run();

    expect(posts, 1);
    expect((await controller.repository.progress('profile', local.key))?.positionMs, 15000);
  });

  test('outbound pagination reaches eligible rows after a full deferred page', () async {
    const feed = 'https://feed.example/rss';
    final source = FileSource(
      id: 'show',
      profileId: 'profile',
      kind: FileSourceKind.podcastRss,
      name: 'Podcast',
      endpoint: 'https://feed.example',
    );
    final feedIdentity = Uri.parse(feed).replace(queryParameters: <String, String>{}, fragment: '').toString();
    final entries = [
      for (var index = 0; index < 501; index++)
        SourceEntry(
          sourceId: source.id,
          id: 'episode:$index',
          title: 'Episode $index',
          kind: SourceItemKind.music,
          identifiers: {
            'podcast': 'episode',
            'podcastSyncIdentity': podcastSyncIdentity(feed, 'https://cdn.example/$index.mp3'),
          },
          files: [
            PublicationFile(
              id: 'episode:$index',
              name: 'episode.mp3',
              mimeType: 'audio/mpeg',
              durationMs: 60000,
              sealedAccessHint:
                  'enc:v1:${jsonEncode({'schemaVersion': 1, 'profile': 'profile', 'source': source.id, 'feed': sourceDigest(feedIdentity), 'enclosure': 'https://cdn.example/$index.mp3'})}',
            ),
          ],
        ),
    ];
    await controller.repository.saveSource(source, {'feedUrl': feed});
    controller.sources = [source];
    await controller.repository.cacheEntries('profile', entries);
    for (var index = 0; index < entries.length; index++) {
      final entry = entries[index];
      final progress = await controller.repository.saveProgress(
        'profile',
        PodcastLibrary.seed(entry).copyWith(positionMs: 10000),
      );
      if (index < 500) controller.activeProgressKeys.add(progress.key);
    }
    var posts = 0;
    respond = (request) async {
      if (request.method == 'POST' && request.url.path.endsWith('/episodes/user.json')) {
        posts++;
        return http.Response('{}', 200);
      }
      return http.Response(jsonEncode({'actions': [], 'timestamp': 1}), 200);
    };
    await sync.configure(
      GpodderConfig(
        endpoint: 'https://sync.example',
        username: 'user',
        password: 'example',
        device: 'player',
        subscriptions: false,
      ),
    );

    await sync.run();
    await sync.run();

    expect(posts, 1);
  });
}
