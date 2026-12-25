import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/detail/ng_catalog_detail_page.dart';
import 'package:plezy/ng/tv/kit/ng_buttons.dart';

import '../../test_helpers/theme.dart';
import '../kit/kit_board.dart' show loadNgFonts;
import 's3c_board.dart';

/// The Explore / Search title page of something that is not (or not only) in the library: one row of the kit's
/// pills, the viewer's own copy first.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadNgFonts);
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  final log = <String>[];
  setUp(log.clear);

  TvCatalogDetailRequest request({List<TvCatalogCopy> copies = const []}) => TvCatalogDetailRequest(
    title: 'A Sample Film',
    metaLine: '2024 · 1h 52m',
    overview: 'Two people meet on a train.',
    actions: [
      TvCatalogAction(
        id: 'request',
        glyph: 'plus',
        label: 'Request',
        onPressed: () => log.add('request'),
        primary: true,
      ),
      TvCatalogAction(id: 'trailer', glyph: 'play', label: 'Trailer', onPressed: () => log.add('trailer')),
    ],
    libraryCopies: copies,
    onBack: () => log.add('back'),
  );

  Widget host(TvCatalogDetailRequest value) => Theme(
    data: ThemeData(brightness: Brightness.dark, extensions: const [testMonoTokens]),
    child: Material(
      type: MaterialType.transparency,
      child: Builder(builder: (context) => ngCatalogDetail(context, value)!),
    ),
  );

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  testWidgets('a title the viewer does not have: the catalog actions as kit pills, the first with focus', (
    tester,
  ) async {
    await pumpCanvas(tester, host(request()), canvas: tvCanvas);
    await tester.pumpAndSettle();
    expect(find.byType(NgPill), findsNWidgets(2));
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['request']);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['request', 'trailer']);
  });

  testWidgets('a title already in a library leads with that copy, so OK opens the page that plays it', (tester) async {
    await pumpCanvas(
      tester,
      host(
        request(
          copies: [TvCatalogCopy(title: 'Movies', subtitle: '4K', onOpen: () => log.add('copy'))],
        ),
      ),
      canvas: tvCanvas,
    );
    await tester.pumpAndSettle();
    expect(find.text(t.ng.inLibrary(title: 'Movies')), findsOneWidget);
    expect(find.byType(NgPill), findsNWidgets(3));
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['copy']);
    // The catalog actions follow it in the same row.
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['copy', 'request']);
  });

  testWidgets('several copies each get a pill that says which', (tester) async {
    await pumpCanvas(
      tester,
      host(
        request(
          copies: [
            TvCatalogCopy(title: 'Movies', subtitle: '4K', onOpen: () => log.add('a')),
            TvCatalogCopy(title: 'Kids', subtitle: '1080p', onOpen: () => log.add('b')),
          ],
        ),
      ),
      canvas: tvCanvas,
    );
    await tester.pumpAndSettle();
    expect(find.text(t.ng.inLibrary(title: 'Movies')), findsOneWidget);
    expect(find.text(t.ng.inLibrary(title: 'Kids')), findsOneWidget);
    expect(find.text('4K'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['b']);
  });
}
