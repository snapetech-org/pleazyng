import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/database/app_database.dart';
import 'package:plezy/services/media_controls_manager.dart';
import 'package:plezy/services/plex_api_cache.dart';
import 'package:plezy/services/plex_client.dart';

import '../test_helpers/backend_client_fixtures.dart';
import '../test_helpers/media_items.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.edde746.os_media_controls/methods');
  final calls = <MethodCall>[];
  TargetPlatform? previousPlatformOverride;

  setUp(() {
    previousPlatformOverride = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = previousPlatformOverride;
  });

  test('unsupported native TV integration makes no OS plugin calls or event subscriptions', () async {
    final manager = MediaControlsManager(platformSupported: false);
    addTearDown(manager.dispose);
    await manager.updateFileMetadata(title: 'File');
    await manager.updateMetadata(metadata: testMediaItem());
    for (var i = 0; i < 10; i++) {
      await manager.updatePlaybackState(
        isPlaying: true,
        position: Duration(seconds: i),
        speed: 1,
        force: i.isEven,
      );
    }
    await manager.setControlsEnabled(canPlayPause: true, canSeek: true, canStop: true);
    await manager.setBackgroundMode(true);
    await manager.clear();
    expect(await manager.controlEvents.toList(), isEmpty);
    expect(calls, isEmpty);
  });

  test('guest, anyone, and host capability snapshots advertise exact authority', () async {
    final manager = MediaControlsManager();
    addTearDown(manager.dispose);

    await manager.setControlsEnabled(
      canPlayPause: false,
      canGoNext: false,
      canGoPrevious: false,
      canSeek: false,
      canStop: true,
      canSkip: false,
      canSetSpeed: false,
    );

    _expectControlTransition(
      calls,
      enabled: const ['stop'],
      disabled: const ['play', 'pause', 'previous', 'next', 'seek', 'skipForward', 'skipBackward', 'changeSpeed'],
    );

    calls.clear();
    await manager.setControlsEnabled(
      canPlayPause: true,
      canGoNext: false,
      canGoPrevious: false,
      canSeek: true,
      canStop: true,
      canSkip: true,
      canSetSpeed: true,
    );
    _expectControlTransition(
      calls,
      enabled: const ['play', 'pause', 'seek', 'skipForward', 'skipBackward', 'changeSpeed'],
    );

    calls.clear();
    await manager.setControlsEnabled(
      canPlayPause: true,
      canGoNext: true,
      canGoPrevious: true,
      canSeek: true,
      canStop: true,
      canSkip: true,
      canSetSpeed: true,
    );
    _expectControlTransition(calls, enabled: const ['previous', 'next']);

    calls.clear();
    await manager.setControlsEnabled(
      canPlayPause: true,
      canGoNext: true,
      canGoPrevious: true,
      canSeek: true,
      canStop: true,
      canSkip: true,
      canSetSpeed: true,
    );
    expect(calls, isEmpty);
  });

  test('video-style sync advertises skip with intervals on iOS and resends only on change', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final manager = MediaControlsManager();
    addTearDown(manager.dispose);

    Future<void> syncVideoStyle(Duration interval) => manager.setControlsEnabled(
      canPlayPause: true,
      canGoNext: true,
      canGoPrevious: true,
      canSeek: true,
      canStop: true,
      canSkip: true,
      canSetSpeed: true,
      preferSkipOverTrackButtons: true,
      skipInterval: interval,
    );

    await syncVideoStyle(const Duration(seconds: 10));
    expect(calls.map((c) => c.method), ['setSkipIntervals', 'enableControls']);
    expect(calls[0].arguments, {'forward': 10, 'backward': 10});
    expect(calls[1].arguments, containsAll(['skipForward', 'skipBackward']));

    // Unchanged snapshot: nothing crosses the channel again.
    calls.clear();
    await syncVideoStyle(const Duration(seconds: 10));
    expect(calls, isEmpty);

    // An interval change alone re-advertises the new step.
    await syncVideoStyle(const Duration(seconds: 30));
    expect(calls.map((c) => c.method), ['setSkipIntervals']);
    expect(calls[0].arguments, {'forward': 30, 'backward': 30});

    // clear() drops the cached interval; the next session re-sends it.
    await manager.clear();
    calls.clear();
    await syncVideoStyle(const Duration(seconds: 30));
    expect(calls.map((c) => c.method), ['setSkipIntervals', 'enableControls']);
  });

  test('music-style sync keeps skip un-advertised on iOS so next/previous hold the lock screen', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final manager = MediaControlsManager();
    addTearDown(manager.dispose);

    await manager.setControlsEnabled(
      canPlayPause: true,
      canGoNext: true,
      canGoPrevious: true,
      canSeek: true,
      canStop: true,
      canSkip: true,
      skipInterval: const Duration(seconds: 10),
    );

    _expectControlTransition(
      calls,
      enabled: const ['play', 'pause', 'previous', 'next', 'seek', 'stop'],
      disabled: const ['skipForward', 'skipBackward', 'changeSpeed'],
    );
  });

  test('skip intervals never cross the channel on Android', () async {
    final manager = MediaControlsManager();
    addTearDown(manager.dispose);

    await manager.setControlsEnabled(
      canPlayPause: true,
      canStop: true,
      canSkip: true,
      preferSkipOverTrackButtons: true,
      skipInterval: const Duration(seconds: 10),
    );

    expect(calls.map((c) => c.method), isNot(contains('setSkipIntervals')));
    expect(calls.map((c) => c.method), ['enableControls', 'disableControls']);
    expect(calls[0].arguments, containsAll(['skipForward', 'skipBackward']));
  });

  group('artwork', () {
    late AppDatabase db;
    late PlexClient client;
    setUpAll(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      PlexApiCache.initialize(db);
      client = testPlexClient(token: 'secret-token');
    });
    tearDownAll(() async {
      client.close();
      await db.close();
    });
    final movie = testMediaItem(title: 'Movie', thumbPath: '/library/metadata/1/thumb/2');

    List<Map<Object?, Object?>> metadataCalls() => [
      for (final call in calls)
        if (call.method == 'setMetadata') call.arguments as Map<Object?, Object?>,
    ];

    const externalArtworkPaths = [
      'HTTPS://external.invalid/art.jpg',
      'hTtPs://external.invalid/art.jpg',
      '//external.invalid/art.jpg',
      'HtTpS://public-user@external.invalid/art.jpg',
    ];

    test('external Plex artwork never adds the account token to its proxy target', () async {
      final manager = MediaControlsManager();
      addTearDown(manager.dispose);
      for (final path in externalArtworkPaths) {
        await manager.updateMetadata(
          metadata: testMediaItem(thumbPath: path),
          client: client,
        );
      }

      final urls = metadataCalls().map((m) => Uri.parse(m['artworkUrl'] as String)).toList();
      expect(urls.map((url) => url.host), everyElement('plex.example.com'));
      expect(urls.map((url) => url.queryParameters['X-Plex-Token']), everyElement('secret-token'));
      expect(urls.map((url) => url.queryParameters['url']), externalArtworkPaths);
    });

    test('external Jellyfin artwork never receives the server account token', () async {
      final jellyfin = testJellyfinClient(connection: testJellyfinConnection(accessToken: 'private-account-token'));
      addTearDown(jellyfin.close);
      final manager = MediaControlsManager();
      addTearDown(manager.dispose);
      for (final path in externalArtworkPaths) {
        await manager.updateMetadata(
          metadata: testMediaItem(thumbPath: path),
          client: jellyfin,
        );
      }

      expect(metadataCalls().map((m) => m['artworkUrl']), externalArtworkPaths);
    });

    test('relative Jellyfin artwork retains server authentication and thumbnail dimensions', () async {
      final jellyfin = testJellyfinClient(connection: testJellyfinConnection(accessToken: 'private-account-token'));
      addTearDown(jellyfin.close);
      final manager = MediaControlsManager();
      addTearDown(manager.dispose);
      await manager.updateMetadata(
        metadata: testMediaItem(thumbPath: '/Items/1/Images/Primary'),
        client: jellyfin,
      );

      final url = Uri.parse(metadataCalls().single['artworkUrl'] as String);
      expect(url.host, 'jf.example.com');
      expect(url.path, '/Items/1/Images/Primary');
      expect(url.queryParameters, {'api_key': 'private-account-token', 'maxWidth': '512', 'maxHeight': '512'});
    });

    test('non-HTTP artwork schemes never enter the authenticated image proxy', () async {
      final manager = MediaControlsManager();
      addTearDown(manager.dispose);
      for (final path in ['file:///private/art.jpg', 'ftp://external.invalid/art.jpg', 'data:image/png;base64,AA==']) {
        await manager.updateMetadata(
          metadata: testMediaItem(thumbPath: path),
          client: client,
        );
      }

      expect(metadataCalls(), hasLength(3));
      expect(metadataCalls().map((m) => m['artworkUrl']), everyElement(isNull));
    });

    test('Linux publishes artwork bytes instead of the token-bearing URL', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final requested = <String>[];
      final manager = MediaControlsManager(
        artworkBytesLoader: (url) async {
          requested.add(url);
          return Uint8List.fromList([1, 2, 3]);
        },
      );
      addTearDown(manager.dispose);

      await manager.updateMetadata(metadata: movie, client: client);
      await pumpEventQueue();

      expect(requested.single, contains('secret-token'));
      final published = metadataCalls();
      expect(published, hasLength(2));
      expect(published.first['title'], 'Movie');
      expect(published.map((m) => m['artworkUrl']), everyElement(isNull));
      expect(published.last['artwork'], [1, 2, 3]);
    });

    test('late Linux artwork never lands on a newer item or a cleared session', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final pending = <Completer<Uint8List?>>[];
      final manager = MediaControlsManager(
        artworkBytesLoader: (_) {
          final completer = Completer<Uint8List?>();
          pending.add(completer);
          return completer.future;
        },
      );
      addTearDown(manager.dispose);

      await manager.updateMetadata(metadata: movie, client: client);
      await manager.updateMetadata(
        metadata: testMediaItem(id: 'item-2', title: 'Next', thumbPath: '/library/metadata/2/thumb/3'),
        client: client,
      );
      pending.first.complete(Uint8List.fromList([1]));
      await pumpEventQueue();
      expect(metadataCalls().map((m) => m['title']), ['Movie', 'Next']);

      await manager.clear();
      pending.last.complete(Uint8List.fromList([2]));
      await pumpEventQueue();
      expect(metadataCalls().map((m) => m['title']), ['Movie', 'Next']);
    });

    test('Windows receives encoded artwork without publishing its authenticated URL', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final manager = MediaControlsManager(artworkBytesLoader: (_) async => Uint8List.fromList([4, 5]));
      addTearDown(manager.dispose);
      await manager.updateMetadata(metadata: movie, client: client);
      await pumpEventQueue();
      expect(metadataCalls().map((m) => m['artworkUrl']), everyElement(isNull));
      expect(metadataCalls().last['artwork'], [4, 5]);
    });

    test('rapid desktop changes retain only the newest queued artwork request', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final pending = <Completer<Uint8List?>>[];
      final requested = <String>[];
      final manager = MediaControlsManager(
        artworkBytesLoader: (url) {
          requested.add(url);
          final gate = Completer<Uint8List?>();
          pending.add(gate);
          return gate.future;
        },
      );
      addTearDown(manager.dispose);
      await manager.updateMetadata(metadata: movie, client: client);
      for (var i = 2; i <= 20; i++) {
        await manager.updateMetadata(
          metadata: testMediaItem(id: '$i', title: 'Item $i', thumbPath: '/library/metadata/$i/thumb/1'),
          client: client,
        );
      }
      expect(requested, hasLength(1));
      pending.first.complete(Uint8List.fromList([1]));
      await pumpEventQueue();
      expect(requested, hasLength(2));
      expect(Uri.parse(requested.last).queryParameters['url'], contains('/20/thumb/1'));
      pending.last.complete(Uint8List.fromList([20]));
      await pumpEventQueue();
      final withArtwork = metadataCalls().where((m) => m.containsKey('artwork'));
      expect(withArtwork.single['title'], 'Item 20');
    });

    test('repeated desktop metadata shares one pending artwork decode', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final gate = Completer<Uint8List?>();
      var reads = 0;
      final manager = MediaControlsManager(
        artworkBytesLoader: (_) {
          reads++;
          return gate.future;
        },
      );
      addTearDown(manager.dispose);
      await manager.updateMetadata(metadata: movie, client: client);
      await manager.updateMetadata(metadata: movie, client: client);
      gate.complete(Uint8List.fromList([9]));
      await pumpEventQueue();
      expect(reads, 1);
      expect(metadataCalls().where((m) => m.containsKey('artwork')), hasLength(1));
    });

    test('dispose retires artwork and releases queued requests', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      final gate = Completer<Uint8List?>();
      final manager = MediaControlsManager(artworkBytesLoader: (_) => gate.future);
      await manager.updateMetadata(metadata: movie, client: client);
      manager.dispose();
      gate.complete(Uint8List.fromList([1]));
      await pumpEventQueue();
      expect(metadataCalls().where((m) => m.containsKey('artwork')), isEmpty);
    });

    test('other platforms keep handing the artwork URL to the plugin', () async {
      final manager = MediaControlsManager(artworkBytesLoader: (_) async => fail('no download expected'));
      addTearDown(manager.dispose);

      await manager.updateMetadata(metadata: movie, client: client);
      await pumpEventQueue();

      final published = metadataCalls();
      expect(published, hasLength(1));
      final url = Uri.parse(published.single['artworkUrl'] as String);
      expect(url.queryParameters['url'], contains('/library/metadata/1/thumb/2'));
      expect(url.queryParameters['width'], '512');
      expect(url.queryParameters['height'], '512');
      expect(url.queryParameters['minSize'], '0');
    });
  });
}

void _expectControlTransition(
  List<MethodCall> calls, {
  List<String> enabled = const [],
  List<String> disabled = const [],
}) {
  final expectedCalls = <({String method, List<String> controls})>[
    if (enabled.isNotEmpty) (method: 'enableControls', controls: enabled),
    if (disabled.isNotEmpty) (method: 'disableControls', controls: disabled),
  ];

  expect(calls, hasLength(expectedCalls.length));
  for (var index = 0; index < expectedCalls.length; index++) {
    expect(calls[index].method, expectedCalls[index].method);
    expect(calls[index].arguments, expectedCalls[index].controls);
  }
}
