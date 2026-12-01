import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/settings/connector_grid.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/widgets/connector_artwork.dart';

void main() {
  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));

  Widget app({required ValueChanged<String> open, double textScale = 1, TextDirection direction = TextDirection.ltr}) {
    ConnectorCardEntry entry(String id, String title, String description, {ConnectorStatus? status}) =>
        ConnectorCardEntry(
          id: id,
          title: title,
          description: description,
          artwork: id == 'books' ? ConnectorArtwork.podcasts : ConnectorArtwork.plex,
          action: status == ConnectorStatus.connected ? 'Manage' : 'Connect',
          status: status,
          onOpen: () => open(id),
        );
    return TranslationProvider(
      child: InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(MonoPalette.dark),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: Directionality(
                textDirection: direction,
                child: ConnectorGrid(
                  groups: [
                    ConnectorGroup(
                      id: 'media',
                      title: 'Servers',
                      entries: [
                        entry(
                          'plex',
                          'Plex',
                          'Browse and play your Plex libraries.',
                          status: ConnectorStatus.connected,
                        ),
                        entry('jellyfin', 'Jellyfin', 'Stream movies and music from your Jellyfin server.'),
                      ],
                    ),
                    ConnectorGroup(
                      id: 'audio',
                      title: 'Reading & audio',
                      entries: [entry('books', 'Audiobookshelf', 'Listen to audiobooks and find new podcasts.')],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void screen(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('lays out provider cards as a grid and opens the selected integration', (tester) async {
    screen(tester, const Size(900, 800));
    final opened = <String>[];
    await tester.pumpWidget(app(open: opened.add));
    await tester.pumpAndSettle();

    final plex = tester.getTopLeft(find.byKey(const ValueKey('plex')));
    final jellyfin = tester.getTopLeft(find.byKey(const ValueKey('jellyfin')));
    expect(plex.dy, jellyfin.dy);
    expect(plex.dx, lessThan(jellyfin.dx));
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Browse and play your Plex libraries.'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('plex')), matching: find.byType(ConnectorArtworkBand)),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('jellyfin')));
    expect(opened, ['jellyfin']);
  });

  testWidgets('filters by category and description with a clear empty state', (tester) async {
    screen(tester, const Size(800, 750));
    await tester.pumpWidget(app(open: (_) {}));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'Reading & audio'));
    await tester.pumpAndSettle();
    expect(find.text('Plex'), findsNothing);
    expect(find.text('Audiobookshelf'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'podcasts');
    await tester.pumpAndSettle();
    expect(find.text('Audiobookshelf'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pumpAndSettle();
    expect(find.text('No results found'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Audiobookshelf'), findsOneWidget);
  });

  testWidgets('uses one column at large text sizes and preserves RTL direction', (tester) async {
    screen(tester, const Size(380, 900));
    await tester.pumpWidget(app(open: (_) {}, textScale: 1.9, direction: TextDirection.rtl));
    await tester.pumpAndSettle();

    final plex = tester.getTopLeft(find.byKey(const ValueKey('plex')));
    final jellyfin = tester.getTopLeft(find.byKey(const ValueKey('jellyfin')));
    expect(plex.dx, jellyfin.dx);
    expect(plex.dy, lessThan(jellyfin.dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('moves between tiles and activates a provider with a remote', (tester) async {
    screen(tester, const Size(900, 800));
    final opened = <String>[];
    await tester.pumpWidget(app(open: opened.add));
    await tester.pumpAndSettle();

    final focus = tester
        .widgetList<Focus>(find.descendant(of: find.byKey(const ValueKey('plex')), matching: find.byType(Focus)))
        .firstWhere((widget) => widget.focusNode != null)
        .focusNode!;
    focus.requestFocus();
    InputModeTracker.reportNonPointerInput();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(opened, ['jellyfin']);
  });
}
