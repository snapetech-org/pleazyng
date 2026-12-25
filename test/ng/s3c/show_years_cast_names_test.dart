import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/ng/core/detail/ng_detail_controller.dart';
import 'package:plezy/ng/tv/detail/ng_detail_parts.dart';

import '../../test_helpers/media_items.dart';
import '../harness/ng_tv_harness.dart';
import '../kit/kit_board.dart' show loadNgFonts;
import 'detail_fixtures.dart';

MediaItem _season(int index, int? year) => testMediaItem(
  id: 's$index',
  kind: MediaKind.season,
  title: index == 0 ? 'Specials' : 'Season $index',
  index: index,
  year: year,
  parentId: 'long',
  serverId: 's1',
);

MediaItem _episode(int season, String? aired) => testMediaItem(
  id: 's${season}e1',
  kind: MediaKind.episode,
  title: 'Episode',
  index: 1,
  parentIndex: season,
  parentId: 's$season',
  originallyAvailableAt: aired,
  serverId: 's1',
);

/// A long-running show opened on its first season, whose server knows no year for the last one.
Future<NgDetailController> _load(WidgetTester tester, {required String? newestAired}) async {
  final controller = NgDetailController(
    item: testMediaItem(id: 'long', kind: MediaKind.show, title: 'Long show', year: 1989, serverId: 's1'),
    source: FakeDetailSource(
      seasonsList: [_season(1, 1989), _season(2, 1990), _season(36, 2024), _season(38, null), _season(0, null)],
      episodesBySeason: {
        's1': [_episode(1, '1989-12-17')],
        's38': [_episode(38, newestAired)],
      },
    ),
  );
  addTearDown(controller.dispose);
  await controller.load();
  await tester.pump();
  return controller;
}

void main() {
  setUpAll(loadNgFonts);

  testWidgets('the last year follows the newest episode, not a season year that is behind', (tester) async {
    expect((await _load(tester, newestAired: '2026-12-20')).lastAiredYear, 2026);
  });

  testWidgets('with no air date the seasons still say', (tester) async {
    expect((await _load(tester, newestAired: null)).lastAiredYear, 2024);
  });

  testWidgets('a long cast name is drawn smaller to fit, and only the longest are cut', (tester) async {
    Future<({double size, bool cut, double height})> tile(String name) async {
      await pumpNgTv(
        tester,
        Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: NgPersonTile(
              person: NgPerson(id: '1', name: name, role: 'Homer Simpson / Krusty'),
              serverId: null,
              onPressed: null,
            ),
          ),
        ),
      );
      final line = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(name), matching: find.byType(RichText)),
      );
      return (
        size: tester.widget<Text>(find.text(name)).style!.fontSize!,
        cut: line.didExceedMaxLines || line.getMaxIntrinsicWidth(double.infinity) > line.size.width,
        height: tester.getSize(find.byType(NgPersonTile)).height,
      );
    }

    final short = await tile('Julie Kavner');
    expect((short.size, short.cut), (NgPersonTile.nameSize, false));
    for (final name in ['Dan Castellaneta', 'Sigourney Weaver', 'Leonardo DiCaprio']) {
      final long = await tile(name);
      expect(long.cut, isFalse, reason: name);
      expect(long.size, inExclusiveRange(NgPersonTile.minNameSize, NgPersonTile.nameSize), reason: name);
      expect(long.height, short.height, reason: 'every card in the row is as tall');
    }
    final longest = await tile('Mary Elizabeth Winstead');
    expect((longest.size, longest.cut), (NgPersonTile.minNameSize, true));
  });
}
