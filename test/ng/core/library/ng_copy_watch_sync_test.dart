import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_library.dart';
import 'package:plezy/services/watch_actions.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/ng/core/library/ng_copy_watch_sync.dart';
import 'package:plezy/ng/core/titles/library_roles.dart';
import 'package:plezy/ng/core/titles/title_group.dart';
import 'package:plezy/utils/watch_state_notifier.dart';

import '../../../test_helpers/media_items.dart';

MediaItem _copy(String id, String library, {bool watched = false}) => testMediaItem(
  id: id,
  kind: MediaKind.movie,
  title: 'Avatar',
  serverId: 'tower',
  libraryId: library,
  viewCount: watched ? 1 : 0,
);

TitleGroup _group(String ids) =>
    TitleGroup([for (final id in ids.split('')) TitleCopy(item: _copy(id, id), role: NgLibraryRole.standard)]);

void main() {
  test('refresh removes obsolete links and ignores old loads without losing other groups', () {
    final r = NgCopyRegistry.instance..clear();
    addTearDown(r.clear);
    NgLibraryGroup group(String key, String ids) => NgLibraryGroup(
      key: key,
      kind: MediaKind.movie,
      serverId: 'tower',
      stem: key,
      members: [
        for (final id in ids.split(''))
          MediaLibrary(id: id, backend: MediaBackend.plex, title: id, kind: MediaKind.movie, serverId: 'tower'),
      ],
    );
    final other = group('y', 'de');
    r.configure([group('x', 'abc'), other]);
    void publish(String key, List<String> ids) => r.replace(key, r.beginLoad(key), ids.map(_group));
    List<String> siblings(String id) => r.siblingsOf(_copy(id, id).globalKey).map((i) => i.id).toList();
    publish('y', ['de']);
    publish('x', ['ab']);
    final stale = r.beginLoad('x');
    publish('x', ['a', 'b']);
    r.replace('x', stale, [_group('ab')]);
    expect(siblings('a'), isEmpty);
    publish('x', ['ab']);
    publish('x', ['ac']);
    expect(siblings('b'), isEmpty);
    expect(siblings('a'), ['c']);
    final old = r.beginLoad('x');
    r.configure([group('x', 'ab'), other]);
    r.replace('x', old, [_group('ac')]);
    expect(siblings('a'), isEmpty);
    expect(siblings('d'), ['e']);
    publish('y', []);
    expect(siblings('d'), isEmpty);
  });

  for (final reset in [true, false]) {
    test('late failure cannot undo a newer mark (reset = $reset)', () async {
      final r = NgCopyRegistry.instance
        ..clear()
        ..addAll([_group('ab')]);
      addTearDown(r.clear);
      final delayed = Completer<WatchMarkOutcome>();
      var calls = 0;
      final sync = NgCopyWatchSync(
        enabled: () => true,
        mark: (item, watched, operation) async {
          if (++calls == 1) return delayed.future;
          return WatchMarkOutcome.marked;
        },
      );
      addTearDown(sync.dispose);
      Future<void> emit(bool value) async {
        WatchStateNotifier().notifyWatched(item: _copy('a', 'a'), isNowWatched: value);
        await pumpEventQueue();
      }

      await emit(true);
      if (reset) {
        sync.reset();
        r.addAll([_group('ab')]);
      } else {
        await emit(false);
      }
      await emit(true);
      delayed.completeError(StateError('old write'));
      await pumpEventQueue();
      await emit(true);
      expect(calls, reset ? 2 : 3);
    });
  }

  test('a late successful sibling write cannot undo the newer opposite mark', () async {
    final r = NgCopyRegistry.instance
      ..clear()
      ..addAll([_group('ab')]);
    addTearDown(r.clear);
    final olderWrite = Completer<void>();
    final serverState = <String, bool>{'a': false, 'b': false};
    final calls = <String>[];
    final sync = NgCopyWatchSync(
      enabled: () => true,
      mark: (item, watched, operation) async {
        calls.add('${item.id}:$watched');
        if (item.id == 'b' && watched) await olderWrite.future;
        serverState[item.id] = watched;
        WatchStateNotifier().notifyWatched(item: item, isNowWatched: watched, copyWatchSyncOperation: operation);
        return WatchMarkOutcome.marked;
      },
    );
    addTearDown(sync.dispose);

    WatchStateNotifier().notifyWatched(item: _copy('a', 'a'), isNowWatched: true);
    await pumpEventQueue();
    WatchStateNotifier().notifyWatched(item: _copy('a', 'a'), isNowWatched: false);
    await pumpEventQueue();
    expect(serverState['b'], isFalse);

    olderWrite.complete();
    await pumpEventQueue();
    expect(calls, ['b:true', 'b:false', 'b:false']);
    expect(serverState, {'a': false, 'b': false});
  });

  test('a newer explicit user event supersedes an in-flight sibling write', () async {
    final r = NgCopyRegistry.instance
      ..clear()
      ..addAll([_group('ab')]);
    addTearDown(r.clear);
    final olderWrite = Completer<void>();
    final serverState = <String, bool>{'a': false, 'b': false};
    final calls = <String>[];
    final sync = NgCopyWatchSync(
      enabled: () => true,
      mark: (item, watched, operation) async {
        calls.add('${item.id}:$watched');
        if (item.id == 'b' && watched) await olderWrite.future;
        serverState[item.id] = watched;
        WatchStateNotifier().notifyWatched(item: item, isNowWatched: watched, copyWatchSyncOperation: operation);
        return WatchMarkOutcome.marked;
      },
    );
    addTearDown(sync.dispose);

    WatchStateNotifier().notifyWatched(item: _copy('a', 'a'), isNowWatched: true);
    await pumpEventQueue();
    // A direct user mark on B must stay authoritative over the pending sync write.
    serverState['b'] = false;
    WatchStateNotifier().notifyWatched(item: _copy('b', 'b'), isNowWatched: false);
    await pumpEventQueue();

    olderWrite.complete();
    await pumpEventQueue();
    expect(calls, ['b:true', 'a:false', 'b:false']);
    expect(serverState, {'a': false, 'b': false});
  });

  test('skipped and failed marks retry, offline queue accepts once', () async {
    final r = NgCopyRegistry.instance
      ..clear()
      ..addAll([_group('ab')]);
    addTearDown(r.clear);
    var attempts = 0;
    final sync = NgCopyWatchSync(
      enabled: () => true,
      mark: (item, watched, operation) async {
        attempts++;
        if (attempts == 1) return WatchMarkOutcome.skipped;
        if (attempts == 2) throw StateError('offline');
        return WatchMarkOutcome.queuedOffline;
      },
    );
    addTearDown(sync.dispose);
    for (var i = 0; i < 4; i++) {
      WatchStateNotifier().notifyWatched(item: _copy('a', 'a'), isNowWatched: true);
      await pumpEventQueue();
    }
    expect(attempts, 3);
  });

  test('one copy watched marks the other copies once; their own events do not bounce back', () async {
    final hd = _copy('hd', '1');
    final uhd = _copy('uhd', '2');
    final stereo = _copy('3d', '3');
    final registry = NgCopyRegistry.instance..clear();
    addTearDown(registry.clear);
    registry.addAll([
      TitleGroup([
        TitleCopy(item: hd, role: NgLibraryRole.standard),
        TitleCopy(item: uhd, role: NgLibraryRole.uhd),
        TitleCopy(item: stereo, role: NgLibraryRole.stereo3d),
      ]),
    ]);
    final events = StreamController<WatchStateEvent>.broadcast(sync: true);
    addTearDown(events.close);
    final marked = <String>[];
    var enabled = true;
    final sync = NgCopyWatchSync(
      enabled: () => enabled,
      events: events.stream,
      mark: (item, watched, operation) async {
        marked.add('${item.id}:$watched');
        // The real watch action reports the copy it marked.
        WatchStateNotifier().notifyWatched(item: item, isNowWatched: watched, copyWatchSyncOperation: operation);
        return WatchMarkOutcome.marked;
      },
    );
    addTearDown(sync.dispose);
    final notifier = WatchStateNotifier().stream.listen(events.add);
    addTearDown(notifier.cancel);

    WatchStateNotifier().notifyWatched(item: uhd, isNowWatched: true);
    await pumpEventQueue();
    expect(marked, unorderedEquals(['hd:true', '3d:true']));

    // Unwatching follows too.
    marked.clear();
    WatchStateNotifier().notifyWatched(item: hd, isNowWatched: false);
    await pumpEventQueue();
    expect(marked, unorderedEquals(['uhd:false', '3d:false']));

    // Off: nothing follows.
    marked.clear();
    enabled = false;
    WatchStateNotifier().notifyWatched(item: hd, isNowWatched: true);
    await pumpEventQueue();
    expect(marked, isEmpty);
  });

  test('after a profile switch the watched marks of the profile before do not count', () async {
    final hd = _copy('hd', '1');
    final uhd = _copy('uhd', '2');
    final registry = NgCopyRegistry.instance..clear();
    addTearDown(registry.clear);
    final titles = [
      TitleGroup([TitleCopy(item: hd, role: NgLibraryRole.standard), TitleCopy(item: uhd, role: NgLibraryRole.uhd)]),
    ];
    registry.addAll(titles);
    final events = StreamController<WatchStateEvent>.broadcast(sync: true);
    addTearDown(events.close);
    final marked = <String>[];
    final sync = NgCopyWatchSync(
      enabled: () => true,
      events: events.stream,
      mark: (item, watched, operation) async {
        marked.add('${item.id}:$watched');
        return WatchMarkOutcome.marked;
      },
    );
    addTearDown(sync.dispose);
    final notifier = WatchStateNotifier().stream.listen(events.add);
    addTearDown(notifier.cancel);

    WatchStateNotifier().notifyWatched(item: hd, isNowWatched: true);
    await pumpEventQueue();
    expect(marked, ['uhd:true']);

    // Another profile, for whom neither copy is watched, finishes the same film.
    marked.clear();
    sync.reset();
    expect(registry.siblingsOf(hd.globalKey), isEmpty);
    registry.addAll(titles);
    WatchStateNotifier().notifyWatched(item: hd, isNowWatched: true);
    await pumpEventQueue();
    expect(marked, ['uhd:true']);
  });
}
