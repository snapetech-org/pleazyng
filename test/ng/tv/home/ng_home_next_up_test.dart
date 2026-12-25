import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_hub.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/ng/core/home/home_row.dart';
import 'package:plezy/ng/tv/home/ng_home_screen.dart';

import '../../../test_helpers/media_items.dart';

/// 12-17: Keep watching on Home also lists the next episode of shows the viewer is part way through, from the show
/// libraries' own Continue Watching hubs (what the TV Shows page shows), not only paused episodes.
void main() {
  MediaItem episode(String id, String show, {int? offset}) => testMediaItem(
    id: id,
    kind: MediaKind.episode,
    title: 'Episode $id',
    grandparentId: show,
    grandparentTitle: 'Show $show',
    serverId: 's1',
    durationMs: 1000,
    viewOffsetMs: offset,
  );
  MediaItem movie(String id) => testMediaItem(id: id, kind: MediaKind.movie, title: 'Movie $id', serverId: 's1');

  test('takes the unwatched episodes of the Continue Watching hub, one per show', () {
    final hubs = [
      MediaHub(
        id: '/hubs/sections/2/inprogress',
        identifier: 'tv.inprogress.2',
        title: 'Continue Watching',
        type: 'episode',
        serverId: 's1',
        items: [episode('a2', 'a'), episode('b5', 'b', offset: 300), episode('a3', 'a'), episode('c1', 'c')],
      ),
      MediaHub(
        id: '/hubs/sections/2/recent',
        identifier: 'tv.recentlyadded.2',
        title: 'Recently Added',
        type: 'episode',
        serverId: 's1',
        items: [episode('d1', 'd')],
      ),
    ];
    expect(ngLibraryNextUpEpisodes(hubs).map((item) => item.id), ['a2', 'c1']);
  });

  test('appends only shows Continue Watching does not already hold, keeping the list when nothing is new', () {
    final onDeck = [episode('a1', 'a', offset: 200), movie('m1')];
    expect(ngMergeKeepWatching(onDeck, [episode('a2', 'a'), episode('c1', 'c')]).map((item) => item.id), [
      'a1',
      'm1',
      'c1',
    ]);
    expect(identical(ngMergeKeepWatching(onDeck, [episode('a2', 'a')]), onDeck), isTrue);
    expect(identical(ngMergeKeepWatching(onDeck, const []), onDeck), isTrue);
  });

  group('a short Next Up row', () {
    HomeRow row(String id, List<MediaItem> items, {bool nextUp = false, String? server, String? serverId}) => HomeRow(
      id: id,
      kind: HomeRowKind.keepWatching,
      title: id,
      shape: HomeCardShape.landscape,
      items: items,
      nextUp: nextUp,
      serverName: server,
      sourceServerId: serverId,
    );
    final other = HomeRow(
      id: 'added',
      kind: HomeRowKind.justAddedMovies,
      title: 'Just added',
      shape: HomeCardShape.poster,
      items: [movie('m9')],
    );

    test('joins Continue Watching, after its cards and without a title twice', () {
      final rows = ngFoldShortNextUp([
        row('watching', [episode('a1', 'a', offset: 200), movie('m1')]),
        row('next', [episode('b1', 'b'), episode('a1', 'a'), episode('c1', 'c')], nextUp: true),
        other,
      ]);
      expect(rows.map((r) => r.id), ['watching', 'added']);
      expect(rows.first.items.map(rows.first.canRemoveItem), [true, true, false, false]);
      expect(rows.first.items.map((item) => item.id), ['a1', 'm1', 'b1', 'c1']);
    });

    test('a short preview keeps its View all entry', () {
      final items = [episode('b1', 'b')];
      final rows = [
        row('watching', [movie('m1')]),
        row('hub::home.nextup', items, nextUp: true),
      ];
      final hub = MediaHub(
        id: 'next_up',
        identifier: 'home.nextup',
        title: 'Next Up',
        type: 'episode',
        items: items,
        more: true,
      );
      expect(identical(ngFoldShortNextUp(rows, hubs: [hub]), rows), isTrue);
    });

    test('stays its own row from four cards, with no Continue Watching, or on another server', () {
      final four = [
        row('watching', [movie('m1')]),
        row('next', [
          for (final s in ['a', 'b', 'c', 'd']) episode('${s}1', s),
        ], nextUp: true),
      ];
      expect(identical(ngFoldShortNextUp(four), four), isTrue);
      final alone = [
        row('next', [episode('a1', 'a')], nextUp: true),
        other,
      ];
      expect(identical(ngFoldShortNextUp(alone), alone), isTrue);
      final sameName = [
        row('watching', [movie('m1')], server: 'Home', serverId: '1'),
        row('next', [episode('a1', 'a')], nextUp: true, server: 'Home', serverId: '2'),
      ];
      expect(identical(ngFoldShortNextUp(sameName), sameName), isTrue);
      final servers = [
        row('watching', [movie('m1')], server: 'One'),
        row('next', [episode('a1', 'a')], nextUp: true, server: 'Two'),
      ];
      expect(identical(ngFoldShortNextUp(servers), servers), isTrue);
    });

    test('folds every matching server row and leaves an unmatched row in place', () {
      final rows = [
        row('next-c', [episode('c1', 'c')], nextUp: true, server: 'Three'),
        row('watch-a', [movie('m1')], server: 'One'),
        row('next-a', [episode('a1', 'a')], nextUp: true, server: 'One'),
        row('watch-b', [movie('m2')], server: 'Two'),
        row('next-b', [episode('b1', 'b')], nextUp: true, server: 'Two'),
      ];

      final folded = ngFoldShortNextUp(rows);

      expect(folded.map((item) => item.id), ['next-c', 'watch-a', 'watch-b']);
      expect(folded[1].items.map((item) => item.id), ['m1', 'a1']);
      expect(folded[1].foldedNextUp, {'s1:a1'});
      expect(folded[2].items.map((item) => item.id), ['m2', 'b1']);
      expect(folded[2].foldedNextUp, {'s1:b1'});
    });
  });
}
