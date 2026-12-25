import 'dart:io';
import 'dart:ui' as ui;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/presentation_formats.dart';
import 'package:provider/provider.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/lending/lending_service.dart';
import 'package:plezy/screens/lending/public_libraries_screen.dart';
import 'package:plezy/screens/sources/add_source_screen.dart';
import 'package:plezy/screens/sources/capture_share_screen.dart';
import 'package:plezy/screens/sources/local_media_converter_screen.dart';
import 'package:plezy/screens/sources/open_media_screen.dart';
import 'package:plezy/screens/sources/podcast_discover_screen.dart';
import 'package:plezy/screens/sources/source_navigation.dart';
import 'package:plezy/screens/sources/sources_screen.dart';
import 'package:plezy/screens/sources/source_widgets.dart';
import 'package:plezy/screens/sources/publication_reader_screen.dart';
import 'package:plezy/sources/source_controller.dart';
import 'package:plezy/providers/trackers_provider.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/publication_shelf.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/widgets/app_menu.dart';
import 'package:plezy/widgets/provider_mark.dart';
import 'fixtures/memory_sources.dart';
import 'package:plezy/providers/multi_server_provider.dart';
import 'package:plezy/providers/libraries_provider.dart';
import 'package:plezy/services/multi_server_manager.dart';
import '../test_helpers/multi_server_fixtures.dart';
import 'package:plezy/providers/hidden_libraries_provider.dart';

class _ShelfSources extends MemorySources {
  _ShelfSources(super.repository, super.directory);

  final scans = <String>[];
  final scanResults = <String, List<SourceEntry>>{};

  @override
  Future<void> scan(String sourceId, {bool podcastsOnly = false}) async {
    scans.add(sourceId);
    final entries = scanResults[sourceId];
    if (entries == null) throw const SourceException(SourceFailure.unavailable);
    await repository.cacheEntries(profileId!, entries);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SourceDatabase db;
  late _ShelfSources sources;
  late Directory directory;
  late MultiServerManager multiServerManager;
  late MultiServerProvider multiServerProvider;
  late LibrariesProvider librariesProvider;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('plezy-source-ui-');
    db = SourceDatabase(NativeDatabase.memory());
    sources = _ShelfSources(SourceRepository(db), directory);
    multiServerManager = MultiServerManager();
    multiServerProvider = testMultiServerProvider(multiServerManager);
    librariesProvider = LibrariesProvider();
    sources.sources = [
      for (final kind in [FileSourceKind.googleDrive, FileSourceKind.oneDrive, FileSourceKind.dropbox])
        FileSource(
          id: kind.name,
          profileId: 'alice',
          kind: kind,
          name: switch (kind) {
            FileSourceKind.googleDrive => 'Google Drive',
            FileSourceKind.oneDrive => 'OneDrive',
            _ => 'Dropbox',
          },
        ),
    ];
    LocaleSettings.setLocaleSync(AppLocale.en);
    final screenshotFontPath = [
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/noto/NotoSans-Regular.ttf',
    ].firstWhere((path) => File(path).existsSync());
    final font = FontLoader('Roboto')
      ..addFont(File(screenshotFontPath).readAsBytes().then((b) => ByteData.sublistView(b)));
    await font.load();
    if (Platform.environment['PLEZY_UI_SCREENSHOTS'] != null) {
      final material = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await material.load();
      for (final face in ['Rounded', 'Outlined']) {
        final f = FontLoader('packages/material_symbols_icons/MaterialSymbols$face')
          ..addFont(rootBundle.load('packages/material_symbols_icons/lib/fonts/MaterialSymbols$face.ttf'));
        await f.load();
      }
    }
  });
  tearDown(() async {
    multiServerProvider.dispose();
    multiServerManager.dispose();
    librariesProvider.dispose();
    sources.dispose();
    await db.close();
    await directory.delete(recursive: true);
  });
  Future<void> pump(WidgetTester tester, Widget screen, MonoPalette palette, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SourceController>.value(value: sources),
          ChangeNotifierProvider<TrackersProvider>(create: (_) => TrackersProvider()),
          ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
          ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
          ChangeNotifierProvider<HiddenLibrariesProvider>(create: (_) => HiddenLibrariesProvider(profileId: 'alice')),
        ],
        child: RepaintBoundary(
          key: const ValueKey('capture'),
          child: InputModeTracker(
            child: MaterialApp(
              theme: monoTheme(palette).copyWith(
                textTheme: monoTheme(palette).textTheme.apply(fontFamily: 'Roboto'),
                primaryTextTheme: monoTheme(palette).primaryTextTheme.apply(fontFamily: 'Roboto'),
                appBarTheme: monoTheme(palette).appBarTheme.copyWith(
                  titleTextStyle: monoTheme(palette).appBarTheme.titleTextStyle?.copyWith(fontFamily: 'Roboto'),
                ),
              ),
              debugShowCheckedModeBanner: false,
              home: screen,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (Platform.environment['PLEZY_UI_SCREENSHOTS'] != null) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  }

  Future<void> capture(WidgetTester tester, String name) async {
    final root = Platform.environment['PLEZY_UI_SCREENSHOTS'];
    if (root == null) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('capture')));
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File('$root/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    });
  }

  for (final light in [false, true]) {
    for (final narrow in [false, true]) {
      testWidgets('sources and approved marks fit ${light ? 'light' : 'dark'} ${narrow ? 'phone' : 'desktop'}', (
        tester,
      ) async {
        await pump(
          tester,
          const SourcesScreen(),
          light ? MonoPalette.light : MonoPalette.dark,
          Size(narrow ? 390 : 1200, narrow ? 844 : 900),
        );
        expect(find.byType(FileSourceMark), findsNWidgets(3));
        expect(find.byType(FilterChip), findsNWidgets(5));
        expect(find.text(isolateDisplayText('Google Drive')), findsWidgets);
        await capture(tester, 'sources-${light ? 'light' : 'dark'}-${narrow ? 'phone' : 'desktop'}');
      });
    }
  }
  testWidgets('shelf pages hide unrelated kind filters and use generic sort and progress labels', (tester) async {
    await pump(tester, const SourcesScreen(shelf: PublicationShelf.music), MonoPalette.dark, const Size(1200, 900));
    expect(find.byType(FilterChip), findsNothing);

    await tester.tap(find.byTooltip(t.common.options));
    await tester.pumpAndSettle();

    expect(find.text(t.libraries.sort), findsOneWidget);
    expect(find.text(t.libraries.filters), findsOneWidget);
    expect(find.text(t.libraries.all), findsOneWidget);
    expect(find.text(t.common.mediaKind.artist), findsOneWidget);
    expect(find.text(t.common.mediaKind.album), findsOneWidget);
    expect(find.text(t.musicTools.recent), findsOneWidget);
    expect(find.text(t.audiobook.sortAuthor), findsNothing);
    expect(find.text(t.audiobook.sortNarrator), findsNothing);
    expect(find.text(t.audiobook.sortSeries), findsNothing);
    expect(find.text(t.fileSources.issueDate), findsNothing);
    expect(find.text(t.audiobook.librarySort), findsNothing);
    expect(find.text(t.audiobook.statusFilter), findsNothing);
    expect(find.text('All books'), findsNothing);
  });
  testWidgets('book shelves keep the book-specific sort label', (tester) async {
    await pump(tester, const SourcesScreen(shelf: PublicationShelf.ebooks), MonoPalette.dark, const Size(1200, 900));

    await tester.tap(find.byTooltip(t.common.options));
    await tester.pumpAndSettle();

    expect(find.text(t.audiobook.librarySort), findsOneWidget);
    expect(find.text(t.libraries.sort), findsNothing);
    expect(find.text(t.audiobook.sortAuthor), findsOneWidget);
    expect(find.text(t.audiobook.sortSeries), findsOneWidget);
    expect(find.text(t.audiobook.sortNarrator), findsNothing);
  });
  testWidgets('audiobook shelves expose narrator sort', (tester) async {
    await pump(
      tester,
      const SourcesScreen(shelf: PublicationShelf.audiobooks),
      MonoPalette.dark,
      const Size(1200, 900),
    );
    await tester.tap(find.byTooltip(t.common.options));
    await tester.pumpAndSettle();
    expect(find.text(t.audiobook.sortNarrator), findsOneWidget);
    expect(find.text(t.fileSources.issueDate), findsNothing);
  });

  testWidgets('magazine shelves expose issue date sort', (tester) async {
    await pump(tester, const SourcesScreen(shelf: PublicationShelf.magazines), MonoPalette.dark, const Size(1200, 900));
    await tester.tap(find.byTooltip(t.common.options));
    await tester.pumpAndSettle();
    expect(find.text(t.fileSources.issueDate), findsOneWidget);
    expect(find.text(t.audiobook.sortNarrator), findsNothing);
  });

  testWidgets('video shelves expose only video sort choices', (tester) async {
    await pump(tester, const SourcesScreen(shelf: PublicationShelf.videos), MonoPalette.dark, const Size(1200, 900));
    await tester.tap(find.byTooltip(t.common.options));
    await tester.pumpAndSettle();
    expect(find.text(t.audiobook.sortRecent), findsOneWidget);
    expect(find.text(t.audiobook.sortAuthor), findsNothing);
    expect(find.text(t.audiobook.sortNarrator), findsNothing);
    expect(find.text(t.audiobook.sortSeries), findsNothing);
  });
  testWidgets('Open media uses one Files and books entry and focus-aware source rows for nested tools', (tester) async {
    await pump(tester, const SourcesScreen(), MonoPalette.dark, const Size(390, 844));
    final openMediaEntry = find.descendant(
      of: find.byType(SourcesScreen),
      matching: find.text(isolateDisplayText(t.universalMedia.title)),
    );
    expect(openMediaEntry, findsOneWidget);

    await tester.tap(openMediaEntry);
    await tester.pumpAndSettle();

    final openMedia = find.byType(OpenMediaScreen);
    expect(openMedia, findsOneWidget);
    expect(find.descendant(of: openMedia, matching: find.text(t.universalMedia.intro)), findsOneWidget);
    expect(find.descendant(of: openMedia, matching: find.byType(SourceTile)), findsNWidgets(3));
    expect(
      find.descendant(of: openMedia, matching: find.text(isolateDisplayText(t.universalMedia.wifiTransfer))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: openMedia, matching: find.text(isolateDisplayText(t.universalMedia.converterTitle))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: openMedia, matching: find.text(isolateDisplayText(t.universalMedia.converterHelp))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: openMedia, matching: find.text(isolateDisplayText(t.universalMedia.mediaToolsTitle))),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await capture(tester, 'open-media-phone-dark');

    // The selected label opens the existing choice control without coupling
    // this flow test to Flutter's generic DropdownButtonFormField runtime type.
    await tester.tap(find.text(t.universalMedia.stream).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.universalMedia.files).last);
    await tester.pumpAndSettle();
    final chooseFiles = find.text(t.universalMedia.chooseFiles);
    final chooseFolder = find.text(t.fileSources.localFolder);
    expect(chooseFiles, findsOneWidget);
    expect(chooseFolder, PlatformDetector.isDesktopOS() ? findsOneWidget : findsNothing);
    tester.view.physicalSize = const Size(320, 844);
    await tester.pumpAndSettle();
    await capture(tester, 'open-media-device-files-phone-dark');
    for (final action in [chooseFiles, if (PlatformDetector.isDesktopOS()) chooseFolder]) {
      await tester.ensureVisible(action);
      final actionRect = tester.getRect(action);
      expect(actionRect.left, greaterThanOrEqualTo(0));
      expect(actionRect.right, lessThanOrEqualTo(320));
    }
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();

    final openMediaScrollables = find.descendant(of: openMedia, matching: find.byType(Scrollable));
    Future<void> bringIntoView(Finder target) async {
      final scrollable = openMediaScrollables.first;
      for (var attempt = 0; attempt < 4; attempt++) {
        final rect = tester.getRect(target);
        if (rect.top >= 0 && rect.bottom <= tester.view.physicalSize.height) return;
        await tester.drag(scrollable, Offset(0, rect.bottom > tester.view.physicalSize.height ? -600 : 600));
        await tester.pumpAndSettle();
      }
      expect(tester.getRect(target).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(target).bottom, lessThanOrEqualTo(tester.view.physicalSize.height));
    }

    final converter = find.text(isolateDisplayText(t.universalMedia.converterTitle));
    await bringIntoView(converter);
    await capture(tester, 'open-media-tools-phone-dark');
    await tester.tap(converter);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byType(LocalMediaConverterScreen), findsOneWidget);
    await capture(tester, 'local-converter-phone-dark');

    await tester.pageBack();
    await tester.pumpAndSettle();
    final mediaTools = find.text(isolateDisplayText(t.universalMedia.mediaToolsTitle));
    await bringIntoView(mediaTools);
    await tester.tap(mediaTools);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 8));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump();
    expect(find.byType(MediaToolsScreen), findsOneWidget);
    await capture(tester, 'media-tools-phone-dark');
    final mediaToolsLayoutError = tester.takeException();
    expect(mediaToolsLayoutError, isNull);

    final modePicker = find
        .descendant(
          of: find.byType(MediaToolsScreen),
          matching: find.byWidgetPredicate((widget) => widget is DropdownButtonFormField),
        )
        .first;
    Future<void> selectMode(String label) async {
      await tester.tap(modePicker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await selectMode(t.universalMedia.shareMode);
    expect(find.text(t.universalMedia.shareIntro), findsOneWidget);
    expect(find.text(t.universalMedia.sharePrivacy), findsOneWidget);
    expect(find.text(isolateDisplayText(t.universalMedia.shareChooseHelp)), findsOneWidget);
    expect(tester.takeException(), isNull);
    await capture(tester, 'media-tools-share-phone-dark');

    await selectMode(t.universalMedia.extensionsMode);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.text(t.universalMedia.extensionsIntro), findsOneWidget);
    expect(find.text(t.universalMedia.extensionImport), findsOneWidget);
    expect(find.text(t.universalMedia.extensionEmpty), findsOneWidget);
    expect(find.text(t.universalMedia.cliHelp), findsOneWidget);
    expect(tester.takeException(), isNull);
    await capture(tester, 'media-tools-extensions-phone-dark');
  });
  testWidgets('Public libraries lists supported external library links', (tester) async {
    await sources.repository.savePreference('alice', 'lending:libraries', {
      'libraries': [
        const LendingLibrary(
          id: 'card',
          provider: LendingProvider.hoopla,
          name: 'Public library',
          home: 'https://www.hoopladigital.com',
        ).toJson(),
      ],
    });
    await pump(tester, const PublicLibrariesScreen(), MonoPalette.dark, const Size(1200, 900));
    expect(find.text(isolateDisplayText('Public library')), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    await capture(tester, 'public-libraries-dark');
    await tester.tap(find.widgetWithText(ActionChip, 'Hoopla'));
    await tester.pumpAndSettle();
    expect(find.text(t.lending.handoff), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final (fixed, comic) in [(false, false), (true, false), (true, true)]) {
    testWidgets('reader preferences fit large text and show applicable controls ($fixed, $comic)', (tester) async {
      await pump(
        tester,
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: ReaderSettingsScreen(settings: const {}, fixed: fixed, comic: comic, onChanged: (_) async {}),
        ),
        MonoPalette.dark,
        const Size(390, 844),
      );
      expect(find.text(t.fileSources.pageLayout), fixed ? findsWidgets : findsNothing);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('book cover grid reflows at large text on a narrow display', (tester) async {
    await sources.repository.cacheEntries('alice', [
      for (var i = 0; i < 4; i++)
        SourceEntry(
          sourceId: 'googleDrive',
          id: 'book$i',
          title: 'A longer book title to read comfortably',
          author: 'A named author',
          kind: SourceItemKind.ebook,
          files: [PublicationFile(id: '$i', name: '$i.epub', mimeType: 'application/epub+zip')],
        ),
    ]);
    await pump(
      tester,
      const MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(2)),
        child: SourcesScreen(shelf: PublicationShelf.ebooks),
      ),
      MonoPalette.dark,
      const Size(390, 844),
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await capture(tester, 'books-large-text-phone');
  });
  testWidgets('reading shelves are available before connecting a source', (tester) async {
    sources.sources = [];
    sources.shelves = {};
    await pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Column(
            children: [
              for (final item in sourceLibraryMenu(context).whereType<AppMenuItem<String>>()) Text(item.label!),
            ],
          ),
        ),
      ),
      MonoPalette.dark,
      const Size(390, 844),
    );
    expect(find.text(t.fileSources.ebooks), findsOneWidget);
    expect(find.text(t.fileSources.audiobooks), findsOneWidget);
    expect(find.text(t.fileSources.comics), findsOneWidget);
    expect(find.text(t.fileSources.magazines), findsOneWidget);
  });

  testWidgets('empty reading shelves open the setup for a suitable source', (tester) async {
    sources.sources = [];
    for (final (shelf, label, kind) in [
      (PublicationShelf.ebooks, 'OPDS', FileSourceKind.opds),
      (PublicationShelf.audiobooks, 'Audiobookshelf', FileSourceKind.audiobookshelf),
      (PublicationShelf.comics, 'Komga', FileSourceKind.komga),
      (PublicationShelf.magazines, 'OPDS', FileSourceKind.opds),
    ]) {
      await pump(tester, SourcesScreen(key: ValueKey(shelf), shelf: shelf), MonoPalette.dark, const Size(390, 844));
      final source = find.byWidgetPredicate((widget) => widget is SourceTile && widget.title == label);
      for (var attempt = 0; attempt < 50 && source.evaluate().isEmpty; attempt++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      expect(find.text(t.fileSources.add), findsOneWidget);
      expect(tester.widget<SourceTile>(source).subtitle, isNotEmpty);
      expect(find.textContaining(t.fileSources.importFiles), findsOneWidget);
      await tester.tap(source);
      await tester.pumpAndSettle();
      expect(tester.widget<AddSourceScreen>(find.byType(AddSourceScreen)).initialKind, kind);
      final shelfChoice = find.widgetWithText(FilterChip, shelfLabel(shelf));
      expect(tester.widget<FilterChip>(shelfChoice).selected, isTrue);
      Navigator.of(tester.element(find.byType(AddSourceScreen))).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('populated shelves can add another source and refresh across connectors', (tester) async {
    const first = FileSource(id: 'opds-a', profileId: 'alice', kind: FileSourceKind.opds, name: 'First OPDS');
    const second = FileSource(id: 'bookorbit-b', profileId: 'alice', kind: FileSourceKind.bookorbit, name: 'BookOrbit');
    const third = FileSource(id: 'opds-c', profileId: 'alice', kind: FileSourceKind.opds, name: 'Second OPDS');

    SourceEntry book(FileSource source, String title) => SourceEntry(
      sourceId: source.id,
      id: 'book',
      title: title,
      kind: SourceItemKind.ebook,
      files: const [PublicationFile(id: 'epub', name: 'book.epub', mimeType: 'application/epub+zip')],
    );

    sources.sources = [first, second];
    await tester.runAsync(() => sources.repository.cacheEntries('alice', [book(first, 'Cached first book')]));
    sources.scanResults[second.id] = [book(second, 'Second connector book')];
    sources.scanResults[third.id] = [book(third, 'New source book')];
    await pump(tester, const SourcesScreen(shelf: PublicationShelf.ebooks), MonoPalette.dark, const Size(820, 860));

    Future<void> waitForText(String title) async {
      final result = find.text(isolateDisplayText(title));
      for (var attempt = 0; attempt < 60 && result.evaluate().isEmpty; attempt++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      expect(result, findsOneWidget);
    }

    await waitForText('Cached first book');
    await tester.tap(find.byTooltip(t.fileSources.refresh));
    await waitForText('Second connector book');
    expect(find.text(isolateDisplayText('Cached first book')), findsOneWidget);
    expect(sources.scans, [first.id, second.id]);

    await tester.tap(find.byTooltip(t.fileSources.add));
    await tester.pumpAndSettle();
    final form = find.byType(AddSourceScreen);
    expect(tester.widget<AddSourceScreen>(form).initialShelf, PublicationShelf.ebooks);
    final kind = tester.widget<DropdownButtonFormField<FileSourceKind>>(
      find.byType(DropdownButtonFormField<FileSourceKind>),
    );
    expect(kind.initialValue, FileSourceKind.opds);
    sources.sources = [first, second, third];
    Navigator.of(tester.element(form)).pop(true);
    await tester.pumpAndSettle();
    await waitForText('New source book');
    expect(sources.scans, [first.id, second.id, third.id]);
  });

  testWidgets('refresh does not scan a suggested source excluded by its configured shelves', (tester) async {
    const booksOnly = FileSource(
      id: 'opds-books-only',
      profileId: 'alice',
      kind: FileSourceKind.opds,
      name: 'Books only',
      options: {'shelves': 'ebooks'},
    );
    sources.sources = [booksOnly];
    await pump(tester, const SourcesScreen(shelf: PublicationShelf.magazines), MonoPalette.dark, const Size(820, 860));

    final refresh = find.byTooltip(t.fileSources.refresh);
    expect(refresh, findsOneWidget);
    await tester.tap(refresh);
    await tester.pumpAndSettle();

    expect(sources.scans, isEmpty);
  });

  testWidgets('cloud setup exposes missing registration and uses Microsoft sign-in artwork', (tester) async {
    await pump(tester, AddSourceScreen(existing: sources.sources[1]), MonoPalette.light, const Size(390, 844));
    expect(find.text(t.fileSources.microsoftSignIn), findsOneWidget);
    expect(find.text(t.fileSources.clientId), findsOneWidget);
    expect(find.byType(ProviderMark), findsWidgets);
    await capture(tester, 'onedrive-setup-light');
  });

  testWidgets('Open media clears validation errors when the mode or address changes', (tester) async {
    await pump(tester, const OpenMediaScreen(), MonoPalette.dark, const Size(390, 844));

    final playNow = find.widgetWithText(FilledButton, t.universalMedia.playNow);
    expect(tester.widget<FilledButton>(playNow).onPressed, isNull);
    await tester.tap(playNow);
    await tester.pumpAndSettle();
    expect(find.byType(SourceErrorMessage), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'not a media address');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(playNow).onPressed, isNotNull);
    await tester.tap(playNow);
    await tester.pumpAndSettle();
    expect(find.byType(SourceErrorMessage), findsOneWidget);

    await tester.tap(find.text(t.universalMedia.stream).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.universalMedia.files).last);
    await tester.pumpAndSettle();
    expect(find.byType(SourceErrorMessage), findsNothing);

    await tester.tap(find.text(t.universalMedia.files).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.universalMedia.playlist).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    final openPlaylist = find.widgetWithText(FilledButton, t.universalMedia.openPlaylist);
    expect(tester.widget<FilledButton>(openPlaylist).onPressed, isNull);
    await tester.tap(openPlaylist);
    await tester.pumpAndSettle();
    expect(find.byType(SourceErrorMessage), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'not a playlist address');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(openPlaylist).onPressed, isNotNull);
    await tester.tap(openPlaylist);
    await tester.pumpAndSettle();
    expect(find.byType(SourceErrorMessage), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'https://radio.example/stations.m3u');
    await tester.pumpAndSettle();
    expect(find.byType(SourceErrorMessage), findsNothing);
    expect(tester.widget<FilledButton>(openPlaylist).onPressed, isNotNull);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(openPlaylist).onPressed, isNull);
  });

  testWidgets('switching source kinds clears validation from replaced fields', (tester) async {
    await pump(
      tester,
      const AddSourceScreen(initialKind: FileSourceKind.local),
      MonoPalette.dark,
      const Size(1200, 900),
    );

    tester.state<FormState>(find.byType(Form).first).validate();
    await tester.pumpAndSettle();
    final localFolderRequired = t.sourceSetup.fieldRequired(label: t.fileSources.root);
    expect(find.text(localFolderRequired), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<FileSourceKind>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(sourceKindName(FileSourceKind.smb)).last);
    await tester.pumpAndSettle();

    expect(find.text(localFolderRequired), findsNothing);
    expect(find.text(t.fileSources.smbEndpointInvalid), findsNothing);
    tester.state<FormState>(find.byType(Form).first).validate();
    await tester.pumpAndSettle();
    expect(find.text(t.fileSources.smbEndpointInvalid), findsOneWidget);
    expect(find.text(localFolderRequired), findsNothing);
  });

  testWidgets('S3 folder guidance is hidden from SFTP and WebDAV forms', (tester) async {
    await pump(
      tester,
      const AddSourceScreen(key: ValueKey('sftp-root-help'), initialKind: FileSourceKind.sftp),
      MonoPalette.dark,
      const Size(390, 844),
    );
    expect(find.text(t.fileSources.folderHelp), findsNothing);

    await pump(
      tester,
      const AddSourceScreen(key: ValueKey('s3-root-help'), initialKind: FileSourceKind.s3),
      MonoPalette.dark,
      const Size(390, 844),
    );
    expect(find.text(t.fileSources.folderHelp), findsOneWidget);

    await pump(
      tester,
      const AddSourceScreen(key: ValueKey('webdav-root-help'), initialKind: FileSourceKind.webdav),
      MonoPalette.dark,
      const Size(390, 844),
    );
    expect(find.text(t.fileSources.folderHelp), findsNothing);
  });

  testWidgets('Podcast Index discovery explains its missing API credentials', (tester) async {
    await pump(tester, const PodcastDiscoverScreen(), MonoPalette.dark, const Size(1200, 900));
    await tester.tap(find.text('Podcast Index'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'NPR');
    await tester.tap(find.text(t.common.search));
    await tester.pumpAndSettle();

    expect(find.text(t.podcasts.indexHelp), findsOneWidget);
    expect(find.text(t.fileSources.errorAuthentication), findsNothing);
  });
}
