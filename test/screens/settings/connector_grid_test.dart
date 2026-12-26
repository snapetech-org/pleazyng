import 'package:plezy/services/bundled_fonts.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/settings/connector_grid.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/widgets/connector_artwork.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));

  test('all six bundled connector logos decode', () async {
    final assets = ConnectorArtwork.values.map((entry) => entry.asset).nonNulls;
    expect(assets.toSet(), {
      'jellyfin.svg',
      'google_drive.png',
      'dropbox.png',
      'audiobookshelf.png',
      'komga.png',
      'seerr.png',
    });
    for (final asset in assets) {
      final path = 'assets/provider_marks/$asset';
      if (asset.endsWith('.svg')) {
        final picture = await vg.loadPicture(SvgAssetLoader(path), null);
        expect(picture.size.shortestSide, greaterThan(0), reason: asset);
        picture.picture.dispose();
      } else {
        final bytes = await rootBundle.load(path);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        final frame = await codec.getNextFrame();
        expect(frame.image.width, greaterThan(0), reason: asset);
        expect(frame.image.height, greaterThan(0), reason: asset);
        frame.image.dispose();
        codec.dispose();
      }
    }
  });

  Widget app({
    required ValueChanged<String> open,
    double textScale = 1,
    TextDirection direction = TextDirection.ltr,
    bool tv = false,
    String? fontFamily,
  }) {
    ConnectorCardEntry entry(
      String id,
      String title,
      String description, {
      ConnectorStatus? status,
      ConnectorArtwork artwork = ConnectorArtwork.plex,
    }) => ConnectorCardEntry(
      id: id,
      title: title,
      description: description,
      artwork: artwork,
      action: status == ConnectorStatus.connected ? 'Manage' : 'Connect',
      status: status,
      onOpen: () => open(id),
    );
    final theme = monoTheme(MonoPalette.dark);
    return TranslationProvider(
      child: InputModeTracker(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: fontFamily == null ? theme : theme.copyWith(textTheme: theme.textTheme.apply(fontFamily: fontFamily)),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: Directionality(
                textDirection: direction,
                child: ConnectorGrid(
                  groups: [
                    ConnectorGroup(
                      id: 'media',
                      title: tv ? 'Servers & live TV' : 'Servers',
                      entries: [
                        entry(
                          'plex',
                          'Plex',
                          'Browse and play your Plex libraries.',
                          status: ConnectorStatus.connected,
                        ),
                        entry(
                          'jellyfin',
                          'Jellyfin',
                          'Stream movies and music from your Jellyfin server.',
                          artwork: tv ? ConnectorArtwork.jellyfin : ConnectorArtwork.plex,
                        ),
                        if (tv) ...[
                          entry(
                            'emby',
                            'Emby',
                            'Browse and play your Emby media libraries.',
                            artwork: ConnectorArtwork.emby,
                          ),
                          entry(
                            'iptv',
                            'IPTV',
                            'Add live channels from an M3U playlist, Xtream, or a supported IPTV server.',
                            artwork: ConnectorArtwork.iptv,
                          ),
                        ],
                      ],
                    ),
                    ConnectorGroup(
                      id: 'audio',
                      title: 'Reading & audio',
                      entries: [
                        entry(
                          'books',
                          'Audiobookshelf',
                          'Listen to audiobooks and find new podcasts.',
                          artwork: tv ? ConnectorArtwork.audiobookshelf : ConnectorArtwork.podcasts,
                        ),
                      ],
                    ),
                    ConnectorGroup(
                      id: 'gaming',
                      title: 'Games',
                      entries: [
                        ConnectorCardEntry(
                          id: 'games',
                          title: 'Games',
                          description: 'Browse your games and connect gaming computers.',
                          artwork: ConnectorArtwork.games,
                          action: 'Set up',
                          searchTerms: const ['Steam', 'Sunshine', 'Moonlight', 'RomM'],
                          onOpen: () => open('games'),
                        ),
                      ],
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

  testWidgets('clears a category selection when its profile-dependent group disappears', (tester) async {
    final includeGames = ValueNotifier(true);
    addTearDown(includeGames.dispose);
    ConnectorCardEntry entry(String id) => ConnectorCardEntry(
      id: id,
      title: id,
      description: 'Browse $id',
      artwork: ConnectorArtwork.plex,
      action: 'Open',
      onOpen: () {},
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark),
            home: ValueListenableBuilder<bool>(
              valueListenable: includeGames,
              builder: (context, gamesVisible, _) => ConnectorGrid(
                groups: [
                  ConnectorGroup(id: 'media', title: 'Servers', entries: [entry('Plex')]),
                  if (gamesVisible) ConnectorGroup(id: 'gaming', title: 'Games', entries: [entry('Games')]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'Games'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Games')), findsOneWidget);

    includeGames.value = false;
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('Plex')), findsOneWidget);
    expect(find.text('No results found'), findsNothing);
  });

  testWidgets('gaming service searches reveal the Games setup action', (tester) async {
    screen(tester, const Size(900, 800));
    final opened = <String>[];
    await tester.pumpWidget(app(open: opened.add));
    for (final service in ['Steam', 'Sunshine', 'Moonlight', 'RomM']) {
      await tester.enterText(find.byType(TextField), service);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('games')), findsOneWidget);
      expect(find.byKey(const ValueKey('plex')), findsNothing);
    }
    await tester.tap(find.byKey(const ValueKey('games')));
    expect(opened, ['games']);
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

  testWidgets('TV enlarges cards and moves Down from search to the first result', (tester) async {
    TvDetectionService.debugSetAppleTVOverride(true);
    PlatformDetector.debugSetIsDesktopOSOverride(false);
    addTearDown(() {
      TvDetectionService.debugSetAppleTVOverride(null);
      PlatformDetector.debugSetIsDesktopOSOverride(null);
    });
    screen(tester, const Size(1920, 1080));
    final capture = Platform.environment['PLEAZYNG_CONNECTOR_TV_CAPTURE'];
    const previewFont = 'Connectors preview';
    if (capture != null) {
      await tester.runAsync(() async {
        await (FontLoader(previewFont)..addFont(BundledFonts.load(BundledFonts.assets.first))).load();
        await (FontLoader(
          'packages/material_symbols_icons/MaterialSymbolsRounded',
        )..addFont(rootBundle.load('packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf'))).load();
      });
    }
    const boundary = ValueKey('tv-grid-render');
    final opened = <String>[];
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: app(open: opened.add, tv: true, fontFamily: capture == null ? null : previewFont),
      ),
    );
    if (capture != null) {
      final context = tester.element(find.byType(ConnectorGrid));
      await tester.runAsync(() => precacheImage(const AssetImage('assets/provider_marks/audiobookshelf.png'), context));
    }
    await tester.pumpAndSettle();

    final cards = [
      for (final id in ['plex', 'jellyfin', 'emby', 'iptv']) find.byKey(ValueKey(id)),
    ];
    final first = tester.getRect(cards.first);
    expect(first.width, greaterThan(350));
    for (final card in cards.skip(1)) {
      final bounds = tester.getRect(card);
      expect(bounds.top, closeTo(first.top, 0.01));
      expect(bounds.width, closeTo(first.width, 0.01));
      expect(bounds.height, closeTo(first.height, 0.01));
    }
    expect(first.left, greaterThanOrEqualTo(56));
    expect(tester.getRect(cards.last).right, lessThanOrEqualTo(1920 - 56));
    expect(tester.widget<ConnectorArtworkBand>(find.byType(ConnectorArtworkBand).first).scale, greaterThan(1));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode?.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'First connector');
    if (capture != null) {
      await tester.runAsync(() async {
        final rendering = tester.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
        final image = await rendering.toImage();
        try {
          expect((image.width, image.height), (1920, 1080));
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File(capture).writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
        } finally {
          image.dispose();
        }
      });
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'Audiobookshelf');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'First connector');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(opened, ['jellyfin']);
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));
}
