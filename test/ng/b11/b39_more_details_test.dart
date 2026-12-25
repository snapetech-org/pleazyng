import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/ng/tv/detail/ng_more_panel.dart';
import 'package:plezy/ng/tv/kit/ng_glyph.dart';
import 'package:plezy/ng/tv/kit/ng_rows.dart';
import 'package:plezy/widgets/media_context_menu.dart';

import '../kit/kit_board.dart' show loadNgFonts;
import '../s3c/s3c_board.dart';

void main() {
  setUpAll(() async {
    await loadNgFonts();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  testWidgets('a strip episode lists Episode details first in the Details column', (tester) async {
    var opened = 0;
    final choices = [
      const MediaMenuChoice(value: 'watch', label: 'Mark as watched'),
      const MediaMenuChoice(value: 'fileinfo', label: 'File info'),
      const MediaMenuChoice(value: 'series', label: 'Go to series'),
      const MediaMenuChoice(value: 'extra_0', label: 'Episode details'),
      const MediaMenuChoice(value: 'extra_1', label: 'Links'),
    ];
    await pumpCanvas(
      tester,
      NgMorePanel(
        title: 'The episode',
        info: NgMoreInfo(subtitle: 'The show · S2 E13', onEpisodeDetails: () => opened++),
        choices: choices,
      ),
      canvas: tvCanvas,
    );
    final details = tester.getTopLeft(find.byKey(const ValueKey('ng-more-extra_0')));
    final file = tester.getTopLeft(find.byKey(const ValueKey('ng-more-fileinfo')));
    final series = tester.getTopLeft(find.byKey(const ValueKey('ng-more-series')));
    final links = tester.getTopLeft(find.byKey(const ValueKey('ng-more-extra_1')));
    expect(details.dx, file.dx);
    expect(details.dy, lessThan(file.dy));
    expect(details.dy, lessThan(series.dy));
    expect(details.dy, lessThan(links.dy));
    expect(find.text('Episode details'), findsOneWidget);
  });

  testWidgets('without an episode callback the extra entry keeps its own place and label', (tester) async {
    await pumpCanvas(
      tester,
      NgMorePanel(
        title: 'The show',
        info: const NgMoreInfo(subtitle: 'The show'),
        choices: const [
          MediaMenuChoice(value: 'fileinfo', label: 'File info'),
          MediaMenuChoice(value: 'extra_0', label: 'Links'),
        ],
      ),
      canvas: tvCanvas,
    );
    expect(find.text('Links'), findsOneWidget);
    expect(find.text('Episode details'), findsNothing);
  });

  testWidgets('the watchlist row shows a plus to add and a cross to remove', (tester) async {
    Future<String?> glyphFor(String label) async {
      await pumpCanvas(
        tester,
        NgMorePanel(
          title: 'The show',
          info: const NgMoreInfo(subtitle: 'The show'),
          choices: [MediaMenuChoice(value: 'toggle_watchlist', label: label)],
        ),
        canvas: tvCanvas,
      );
      final row = find.byKey(const ValueKey('ng-more-toggle_watchlist'));
      expect(tester.widget<NgRow>(row).label, label);
      return tester.widget<NgGlyph>(find.descendant(of: row, matching: find.byType(NgGlyph)).first).name;
    }

    expect(await glyphFor(t.explore.addToWatchlist), 'plus');
    expect(await glyphFor(t.explore.removeFromWatchlist), 'x');
  });
}
