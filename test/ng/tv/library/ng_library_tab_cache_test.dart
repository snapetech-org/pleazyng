import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_hub.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_library.dart';
import 'package:plezy/ng/core/library/ng_browse_model.dart';
import 'package:plezy/ng/core/library/ng_copy_watch_sync.dart';
import 'package:plezy/ng/core/library/ng_library_data.dart';
import 'package:plezy/ng/core/titles/library_roles.dart';
import 'package:plezy/ng/tv/library/ng_library_screen.dart';
import 'package:plezy/services/settings_service.dart';

import '../../../test_helpers/media_items.dart';
import '../../../test_helpers/prefs.dart';

const _shows = MediaLibrary(
  id: '7',
  backend: MediaBackend.plex,
  title: 'TV Shows',
  kind: MediaKind.show,
  serverId: 'tower',
);

/// Hub fetches that finish when the test says so.
class _Data implements AppLibraryData {
  final List<Completer<List<MediaHub>>> calls = [];

  @override
  Future<List<MediaHub>> hubs(MediaLibrary library) {
    final call = Completer<List<MediaHub>>();
    calls.add(call);
    return call.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<MediaHub> _hubs(String title) => [
  MediaHub(
    id: 'hub.tv.recent',
    title: 'Recently Added',
    type: 'show',
    size: 2,
    items: [
      testMediaItem(id: '1', kind: MediaKind.show, title: title, serverId: 'tower', libraryId: '7'),
      testMediaItem(
        id: '2',
        kind: MediaKind.show,
        title: '$title seen',
        serverId: 'tower',
        libraryId: '7',
        leafCount: 4,
        viewedLeafCount: 4,
        viewCount: 1,
      ),
    ],
  ),
];

void main() {
  late Directory root;
  final subject = NgLibrarySubject.single(_shows);
  final key = '${_shows.globalKey}|${subject.members.map((m) => m.globalKey).join(',')}';

  setUp(() async {
    resetSharedPreferencesForTest();
    await SettingsService.getInstance();
    root = await Directory.systemTemp.createTemp('ng_library_cache');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => root.path,
    );
  });

  tearDown(() async {
    NgLibraryTabCache.clear();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('Home leaves the server hubs in the cache, not the rows filtered by the current settings', () async {
    final settings = await SettingsService.getInstance();
    await settings.write(SettingsService.hideWatchedInHubs, true);
    final data = _Data();
    final loading = NgLibraryTabCache.hubsForLibrary(data, _shows);
    data.calls.single.complete(_hubs('Show'));
    final forHome = await loading;
    expect(forHome.single.items, hasLength(1), reason: 'Home itself hides the watched show');
    expect(NgLibraryTabCache.get(key)!.hubs!.single.items, hasLength(2));
  });

  test('a fetch started before a profile switch never lands in the next profile\'s cache', () async {
    final data = _Data();
    final home = NgLibraryTabCache.hubsForLibrary(data, _shows);
    NgLibraryTabCache.clear();
    data.calls.single.complete(_hubs('Other profile'));
    await home;
    expect(NgLibraryTabCache.get(key)?.hubs, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(await NgLibraryTabCache.readDiskHubs(key), isNull);
  });

  test('a prewarm started before a profile switch never lands in the next profile\'s cache', () async {
    final data = _Data();
    final warming = NgLibraryTabCache.prewarmSubjects(data, [subject]);
    while (data.calls.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    NgLibraryTabCache.clear();
    data.calls.single.complete(_hubs('Other profile'));
    await warming;
    expect(NgLibraryTabCache.get(key)?.hubs, isNull);
  });

  test('a cold start still finds the profile\'s rows after its re-bind; another profile never does', () async {
    NgLibraryTabCache.useProfile('ann');
    final data = _Data();
    final home = NgLibraryTabCache.hubsForLibrary(data, _shows);
    data.calls.single.complete(_hubs('Ann'));
    await home;
    // The write runs on its own.
    for (var i = 0; i < 1000 && await NgLibraryTabCache.readDiskHubs(key) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    NgLibraryTabCache.clear();
    expect(NgLibraryTabCache.get(key), isNull);
    expect((await NgLibraryTabCache.readDiskHubs(key))?.single.items.first.title, 'Ann');
    NgLibraryTabCache.useProfile('ben');
    expect(await NgLibraryTabCache.readDiskHubs(key), isNull);
  });

  test('profile identifiers that sanitize to the same text keep separate disk caches', () async {
    NgLibraryTabCache.useProfile('ann/profile');
    final data = _Data();
    final home = NgLibraryTabCache.hubsForLibrary(data, _shows);
    data.calls.single.complete(_hubs('Ann'));
    await home;
    for (var i = 0; i < 1000 && await NgLibraryTabCache.readDiskHubs(key) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    NgLibraryTabCache.useProfile('ann_profile');
    expect(await NgLibraryTabCache.readDiskHubs(key), isNull);
  });

  test('library identifiers that sanitize to the same text keep separate disk caches', () async {
    NgLibraryTabCache.useProfile('library-keys');
    final firstKey = 'server:a|library:1';
    final secondKey = 'server?a|library?1';
    final session = NgLibraryTabCache.session;
    NgLibraryTabCache.putHubs(firstKey, _hubs('First library'), session: session);
    for (var i = 0; i < 1000 && await NgLibraryTabCache.readDiskHubs(firstKey) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    NgLibraryTabCache.putHubs(secondKey, _hubs('Second library'), session: session);
    for (var i = 0; i < 1000 && await NgLibraryTabCache.readDiskHubs(secondKey) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    expect((await NgLibraryTabCache.readDiskHubs(firstKey))?.single.items.first.title, 'First library');
    expect((await NgLibraryTabCache.readDiskHubs(secondKey))?.single.items.first.title, 'Second library');
  });

  test('expired snapshots are pruned even when their libraries are not visited', () async {
    addTearDown(() => NgLibraryTabCache.now = DateTime.now);
    NgLibraryTabCache.useProfile('prune');
    final created = DateTime.now();
    NgLibraryTabCache.now = () => created;
    final data = _Data();
    final home = NgLibraryTabCache.hubsForLibrary(data, _shows);
    data.calls.single.complete(_hubs('Old snapshot'));
    await home;
    for (var i = 0; i < 1000 && await NgLibraryTabCache.readDiskHubs(key) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final cacheFolder = Directory('${root.path}/ng_library');
    expect(await cacheFolder.list(recursive: true).where((entry) => entry.path.endsWith('.json')).length, 1);

    NgLibraryTabCache.now = () => created.add(const Duration(days: 2));
    await NgLibraryTabCache.prewarmSubjects(_Data(), const []);
    expect(await cacheFolder.list(recursive: true).where((entry) => entry.path.endsWith('.json')).length, 0);
  });

  test('loading Genres does not make old rows count as fresh', () async {
    NgLibraryTabCache.putGenres(key, const [], session: NgLibraryTabCache.session);
    expect(NgLibraryTabCache.isStale(key), isTrue);
  });

  test('a parked group cannot return after merging is toggled', () {
    final registry = NgCopyRegistry.instance..clear();
    addTearDown(registry.clear);
    final group = NgLibraryGroup(
      kind: MediaKind.show,
      serverId: 'tower',
      stem: 'tv',
      members: [
        _shows,
        const MediaLibrary(
          id: '8',
          backend: MediaBackend.plex,
          title: 'TV Shows 4K',
          kind: MediaKind.show,
          serverId: 'tower',
        ),
      ],
    );
    registry.configure([group]);
    final merged = NgLibrarySubject.merged(group);
    final cacheKey = NgLibraryTabCache.keyOf(merged);
    NgLibraryTabCache.putBrowseModel(
      cacheKey,
      NgBrowseModel(data: _Data(), subject: merged),
      session: NgLibraryTabCache.session,
    );
    registry.configure([], merge: false);
    registry.configure([group]);
    expect(NgLibraryTabCache.takeBrowseModel(cacheKey), isNull);
  });

  test('a Browse page left minutes ago is loaded again, one left just now is not', () {
    addTearDown(() => NgLibraryTabCache.now = DateTime.now);
    final left = DateTime(2026, 12, 21, 20);
    NgLibraryTabCache.now = () => left;
    NgBrowseModel park() {
      final model = NgBrowseModel(data: _Data(), subject: subject);
      NgLibraryTabCache.putBrowseModel(key, model, session: NgLibraryTabCache.session);
      return model;
    }

    final fresh = park();
    NgLibraryTabCache.now = () => left.add(const Duration(minutes: 1));
    expect(NgLibraryTabCache.takeBrowseModel(key), same(fresh));
    fresh.dispose();
    NgLibraryTabCache.now = () => left;
    park();
    NgLibraryTabCache.now = () => left.add(const Duration(hours: 5));
    expect(NgLibraryTabCache.takeBrowseModel(key), isNull);
  });
}
