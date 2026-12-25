import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/library/ng_connectors_page.dart';

import '../../test_helpers/theme.dart';
import '../kit/kit_board.dart' show loadNgFonts;
import 's3c_board.dart';

/// The Connectors page opened from the sidebar: every connector of every group as a tile, in the Add source design.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadNgFonts);
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  final log = <String>[];
  setUp(log.clear);

  TvConnectorTile tile(String name, {String? status, bool connected = false, bool usable = true}) => TvConnectorTile(
    id: name,
    title: name,
    caption: 'Browse and play your $name libraries.',
    mark: const SizedBox.square(dimension: 34),
    status: status,
    connected: connected,
    onOpen: usable ? () => log.add(name) : null,
  );

  TvConnectors page({int files = 10}) => TvConnectors(
    title: 'Connectors',
    groups: [
      TvConnectorGroup(
        title: 'Servers & live TV',
        tiles: [
          tile('Plex', status: 'Connected', connected: true),
          tile('Jellyfin'),
          tile('Emby'),
          tile('IPTV'),
        ],
      ),
      TvConnectorGroup(
        title: 'Files & storage',
        tiles: [for (var i = 0; i < files; i++) tile('Share $i', status: i == 0 ? 'Setup required' : null)],
      ),
      TvConnectorGroup(title: 'Games', tiles: [tile('Games', usable: false)]),
    ],
  );

  Widget host(TvConnectors value) => Theme(
    data: ThemeData(brightness: Brightness.dark, extensions: const [testMonoTokens]),
    child: Material(
      type: MaterialType.transparency,
      child: Builder(builder: (context) => ngConnectorsPage(context, value)!),
    ),
  );

  String? focused() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return null;
    final texts = find.descendant(of: find.byWidget(context.widget), matching: find.byType(Text)).evaluate();
    return texts.map((e) => (e.widget as Text).data).firstWhere((s) => (s?.length ?? 0) > 1, orElse: () => null);
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  testWidgets('empty results keep category and clear controls available', (tester) async {
    await pumpCanvas(
      tester,
      host(
        TvConnectors(
          title: 'Connectors',
          groups: const [],
          query: 'missing',
          onSearch: (value) => log.add(value),
          categories: [TvSourcesKind(label: 'Servers', selected: false, onTap: () => log.add('servers'))],
        ),
      ),
      canvas: tvCanvas,
    );
    await tester.pumpAndSettle();
    expect(find.text(t.messages.noResultsFound), findsOneWidget);
    await tester.tap(find.text('Servers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.common.clear));
    await tester.pumpAndSettle();
    expect(log, ['servers', '']);
  });

  testWidgets('groups, names, what each is for and its status; the first tile has focus and OK opens it', (
    tester,
  ) async {
    await pumpCanvas(tester, host(page()), canvas: tvCanvas);
    await tester.pumpAndSettle();
    expect(find.text('Connectors'), findsOneWidget);
    for (final title in ['Servers & live TV', 'Files & storage']) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Browse and play your Jellyfin libraries.'), findsOneWidget);
    expect(focused(), 'Plex');
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focused(), 'Jellyfin');
    await press(tester, LogicalKeyboardKey.select);
    expect(log, ['Jellyfin']);
  });

  testWidgets('walking down a group taller than the screen keeps the tile with focus whole on screen', (tester) async {
    await pumpCanvas(tester, host(page(files: 24)), canvas: tvCanvas);
    await tester.pumpAndSettle();
    final screen = tester.getRect(find.byType(ListView));
    for (var i = 0; i < 9; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
      final name = focused();
      expect(name, isNotNull);
      final box = tester.getRect(find.byKey(ValueKey('connector-$name')));
      expect(box.top, greaterThanOrEqualTo(screen.top), reason: 'step $i, $name');
      expect(box.bottom, lessThanOrEqualTo(screen.bottom), reason: 'step $i, $name');
    }
    expect(focused(), startsWith('Share'));
  });

  testWidgets('a connector this device cannot set up can be reached but not opened', (tester) async {
    await pumpCanvas(tester, host(page(files: 1)), canvas: tvCanvas);
    await tester.pumpAndSettle();
    for (var i = 0; i < 4 && focused() != 'Games'; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(focused(), 'Games');
    await press(tester, LogicalKeyboardKey.select);
    expect(log, isEmpty);
  });
}
