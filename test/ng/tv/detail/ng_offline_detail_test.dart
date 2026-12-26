import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/ids.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/ng/tv/detail/ng_offline_detail_page.dart';
import 'package:plezy/providers/download_provider.dart';
import 'package:plezy/providers/offline_watch_provider.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/utils/media_navigation_helper.dart';
import 'package:provider/provider.dart';

import '../../../test_helpers/media_items.dart';
import '../../../test_helpers/prefs.dart';
import '../../harness/ng_tv_harness.dart';

class _Downloads extends ChangeNotifier implements DownloadProvider {
  final List<MediaItem> available = [];
  String? requestedShow;

  @override
  List<MediaItem> get downloadedEpisodes => available;

  @override
  List<MediaItem> getDownloadedEpisodesForShow(String showGlobalKey) {
    requestedShow = showGlobalKey;
    return List.unmodifiable(available);
  }

  @override
  Map<String, int> get downloadSizes => const {};

  @override
  String? getArtworkLocalPath(ServerId serverId, String? artworkPath) => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaItem _episode(String title, {String server = 'a', String season = 'season1', int index = 1}) => testMediaItem(
  kind: MediaKind.episode,
  serverId: server,
  id: 'episode-$index',
  title: title,
  parentId: season,
  parentIndex: 1,
  index: index,
  grandparentId: 'series',
);

Future<void> _open(WidgetTester tester, _Downloads downloads, MediaItem item) async {
  addTearDown(downloads.dispose);
  await pumpNgTv(
    tester,
    ChangeNotifierProvider<DownloadProvider>.value(
      value: downloads,
      child: NgOfflineDetailPage(item: item),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

class _Recorder extends ChangeNotifier implements OfflineWatchProvider {
  final calls = <String>[];
  @override
  Future<void> markAsWatched({
    required ServerId serverId,
    required String itemId,
    Object? copyWatchSyncOperation,
  }) async {
    calls.add('mark $serverId/$itemId');
  }

  @override
  Future<void> markAsUnwatched({
    required ServerId serverId,
    required String itemId,
    Object? copyWatchSyncOperation,
  }) async {
    calls.add('clear $serverId/$itemId');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(resetSharedPreferencesForTest);
  testWidgets('episode target via offline show route', (tester) async {
    final show = _episode(
      'Finale',
      index: 2,
    ).copyWith(durationMs: 3000000, viewOffsetMs: 44000, grandparentTitle: 'Show');
    final target = mediaDetailNavigationTargetFor(show);
    final downloads = _Downloads()..available.addAll([_episode('Pilot').copyWith(viewCount: 1), show]);
    final recorder = _Recorder();
    addTearDown(recorder.dispose);
    addTearDown(downloads.dispose);
    await pumpNgTv(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<DownloadProvider>.value(value: downloads),
          ChangeNotifierProvider<OfflineWatchProvider>.value(value: recorder),
        ],
        child: NgOfflineDetailPage(
          item: target.metadata,
          initialSeasonId: target.initialSeasonId,
          initialEpisodeId: target.initialEpisodeId,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('S1 E2 Finale'), findsOneWidget);
    await tester.tap(find.text(t.tooltips.markAsWatched));
    await tester.pump();
    expect(recorder.calls, ['mark a/episode-2']);
    await tester.pump(const Duration(seconds: 8));
  });

  for (final kind in [MediaKind.show, MediaKind.season]) {
    testWidgets('All episodes requires a deliberate choice for the selected ${kind.name}', (tester) async {
      final isShow = kind == MediaKind.show;
      final parent = isShow
          ? mediaDetailNavigationTargetFor(_episode('Pilot').copyWith(grandparentTitle: 'Series')).metadata
          : testMediaItem(kind: kind, serverId: 'a', id: 'season1', title: 'Season one');
      final recorder = _Recorder();
      final downloads = _Downloads()..available.add(_episode('Pilot').copyWith(viewCount: 1));
      addTearDown(recorder.dispose);
      addTearDown(downloads.dispose);
      await pumpNgTv(
        tester,
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DownloadProvider>.value(value: downloads),
            ChangeNotifierProvider<OfflineWatchProvider>.value(value: recorder),
          ],
          child: NgOfflineDetailPage(item: parent),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(t.tooltips.markAsUnwatched), findsOneWidget);
      Future<void> openAll() async {
        await tester.tap(find.text(t.downloads.allEpisodes));
        await tester.pumpAndSettle();
        expect(find.text('${t.downloads.allEpisodes} · ${kind.label} · ${parent.displayTitle}'), findsOneWidget);
      }

      await openAll();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(recorder.calls, isEmpty);
      expect(find.text(t.common.cancel), findsNothing);
      await openAll();
      await tester.tap(find.text(isShow ? t.tooltips.markAsWatched : t.tooltips.markAsUnwatched).last);
      await tester.pumpAndSettle();
      expect(recorder.calls, [isShow ? 'mark a/series' : 'clear a/season1']);
      await tester.pump(const Duration(seconds: 8));
    });
  }

  testWidgets('direct offline detail plot vs setting', (tester) async {
    final prefs = await SettingsService.getInstance();
    await prefs.write(SettingsService.hideSpoilers, true);
    final unwatched = testMediaItem(
      kind: MediaKind.episode,
      id: 'standalone',
      title: 'Loose episode',
      serverId: 'a',
      summary: 'SPOILER_SUMMARY',
      viewCount: 0,
    );
    final target = mediaDetailNavigationTargetFor(unwatched);
    await _open(tester, _Downloads(), target.metadata);
    expect(find.text('SPOILER_SUMMARY'), findsNothing);
  });
  testWidgets('offline series use completed, owned downloads for this server and sort them by episode', (tester) async {
    final show = testMediaItem(kind: MediaKind.show, serverId: 'a', id: 'series', title: 'Example');
    final downloads = _Downloads()..available.addAll([_episode('Finale', index: 2), _episode('Pilot')]);
    await _open(tester, downloads, show);
    expect(downloads.requestedShow, show.globalKey);
    expect(
      tester.getTopLeft(find.text('S1 E1 · Pilot')).dx,
      lessThan(tester.getTopLeft(find.textContaining('Finale')).dx),
    );
    expect(find.text(t.ng.s3c.detail.play), findsOneWidget);
  });

  testWidgets('a completed pilot never takes precedence over offline progress', (tester) async {
    final first = _episode('Pilot').copyWith(viewCount: 1);
    final second = _episode('Finale', index: 2).copyWith(durationMs: 3000000, viewOffsetMs: 800000);
    final downloads = _Downloads()..available.addAll([first, second]);
    await _open(tester, downloads, testMediaItem(kind: MediaKind.show, serverId: 'a', id: 'series', title: 'Series'));
    expect(find.text(t.ng.s3c.detail.resume), findsOneWidget);
    expect(find.text(t.ng.s3c.detail.startOver), findsOneWidget);
    expect(find.text(t.tooltips.markAsWatched), findsOneWidget);
    expect(ngOfflineTarget([first, second]), second);
    expect(ngOfflineTarget([first, second], episodeId: first.id), first);
    expect(ngOfflineTarget([first, second], episodeId: 'unavailable'), second);
  });

  testWidgets('an offline season cannot play a different season or another server with the same id', (tester) async {
    final season = testMediaItem(kind: MediaKind.season, serverId: 'a', id: 'season1', title: 'Season one');
    final downloads = _Downloads()
      ..available.addAll([_episode('Different server', server: 'b'), _episode('Next season', season: 'season2')]);
    await _open(tester, downloads, season);
    expect(find.text(t.downloads.noDownloads), findsOneWidget);
    expect(find.text(t.downloads.allEpisodes), findsNothing);
    expect(find.text(t.ng.s3c.detail.play), findsNothing);
    expect(find.text(t.downloads.deleteDownload), findsNothing);
  });
}
