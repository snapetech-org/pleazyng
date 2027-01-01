import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/database/app_database.dart';
import 'package:plezy/providers/offline_watch_recovery.dart';
import 'package:plezy/screens/downloads/offline_watch_retries.dart';
import 'package:plezy/services/offline_watch_sync_service.dart';

OfflineWatchProgressItem item(int id) => OfflineWatchProgressItem(
  id: id,
  serverId: 'srv',
  ratingKey: '$id',
  globalKey: 'srv:$id',
  actionType: 'progress',
  viewOffset: 72000,
  shouldMarkWatched: false,
  createdAt: 1,
  updatedAt: 2,
  syncAttempts: 5,
  lastError: '401 private-response',
);

class _Sync extends ChangeNotifier implements OfflineWatchSyncService {
  @override
  int playbackProfileGeneration = 0;
  @override
  bool isSyncing = false;
  final queue = [item(1), item(2)];
  final calls = <List<int>>[];
  final gate = Completer<void>();
  Completer<List<OfflineWatchProgressItem>>? read;
  @override
  Future<List<OfflineWatchProgressItem>> stalledWatchActions() async => read?.future ?? Future.value(queue);
  @override
  Future<void> retryWatchActions(Iterable<OfflineWatchProgressItem> rows) async {
    calls.add(rows.map((e) => e.id).toList());
    await gate.future;
    queue.removeWhere(rows.contains);
  }

  void switchUser() {
    playbackProfileGeneration++;
    queue.clear();
    read = null;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<_Sync> show(WidgetTester tester) async {
    final sync = _Sync();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [OfflineWatchRetries(sync: sync, titleFor: (key) => 'Title $key')],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    return sync;
  }

  testWidgets('bulk send uses a single snapshot, hides raw errors and clears success', (tester) async {
    final sync = await show(tester);
    expect(find.textContaining('1:12'), findsNWidgets(2));
    expect(find.textContaining('private-response'), findsNothing);
    await tester.tap(find.text('Retry all'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Retry all'));
    expect(sync.calls, [
      [1, 2],
    ]);
    sync.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ExpansionTile), findsNothing);
  });

  testWidgets('single send leaves the other action visible', (tester) async {
    final sync = await show(tester);
    sync.gate.complete();
    await tester.tap(find.text('Retry').first);
    await tester.pumpAndSettle();
    expect(sync.calls, [
      [1],
    ]);
    expect(find.text('Title srv:2'), findsOneWidget);
    expect(find.text('Retry all'), findsNothing);
  });

  test('a failed database read can recover without reopening Downloads', () async {
    final sync = _Sync();
    final read = sync.read = Completer<List<OfflineWatchProgressItem>>();
    final model = OfflineWatchRecovery(sync);
    addTearDown(model.dispose);
    read.completeError(StateError('private-response'));
    await Future<void>.delayed(Duration.zero);
    expect(model.loadFailed, isTrue);
    sync.read = null;
    await model.refresh();
    expect(model.loadFailed, isFalse);
    expect(model.rows, hasLength(2));
  });

  test('late reads after switch and disposal never repopulate the panel', () async {
    final sync = _Sync();
    final old = sync.read = Completer<List<OfflineWatchProgressItem>>();
    final model = OfflineWatchRecovery(sync);
    sync.switchUser();
    old.complete([item(1)]);
    await Future<void>.delayed(Duration.zero);
    expect(model.rows, isEmpty);
    final last = sync.read = Completer<List<OfflineWatchProgressItem>>();
    final pending = model.refresh();
    model.dispose();
    last.complete([item(2)]);
    await pending;
    expect(model.rows, isEmpty);
  });
}
