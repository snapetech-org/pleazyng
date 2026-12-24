import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/focus/focusable_text_field.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_routes.dart';
import 'package:plezy/providers/trackers_provider.dart';
import 'package:plezy/screens/sources/add_source_screen.dart';
import 'package:plezy/screens/sources/podcasts_screen.dart';
import 'package:plezy/screens/sources/source_widgets.dart';
import 'package:plezy/sources/podcast_automation.dart';
import 'package:plezy/sources/podcast_library.dart';
import 'package:plezy/sources/source_controller.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/widgets/focusable_list_tile.dart';
import 'package:provider/provider.dart';

import '../../ng/kit/kit_board.dart' show loadNgFonts;
import '../../sources/fixtures/memory_sources.dart';

/// Keith's Podcasts and Add source screens with the TV front end's hooks.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late SourceDatabase database;
  late _Sources sources;
  late TrackersProvider trackers;

  setUpAll(loadNgFonts);
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('pleazyng-tv-pages-');
    database = SourceDatabase(NativeDatabase.memory());
    sources = _Sources(SourceRepository(database), directory);
    trackers = TrackersProvider();
    LocaleSettings.setLocaleSync(AppLocale.en);
    UiHooks.tvScreens = ngTvScreens;
  });
  tearDown(() async {
    UiHooks.tvScreens = null;
    sources.dispose();
    trackers.dispose();
    await database.close();
    await directory.delete(recursive: true);
  });

  Future<void> pump(WidgetTester tester, Widget screen, {Size size = const Size(1200, 675)}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider<SourceController>.value(value: sources),
          ChangeNotifierProvider<TrackersProvider>.value(value: trackers),
        ],
        child: MaterialApp(theme: monoTheme(MonoPalette.dark), home: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Add source', () {
    final kinds = [
      for (final kind in FileSourceKind.values)
        if (kind != FileSourceKind.remoteCloud && kind != FileSourceKind.local) kind,
    ];

    TvScreenHooks capture(void Function(TvSourceForm) onForm) => TvScreenHooks(
      sourceForm: (_, form) {
        onForm(form);
        return const SizedBox();
      },
    );
    Iterable<TvSettingsFormField> flat(Iterable<TvSettingsFormField> fields) => fields.expand(
      (f) => switch (f) {
        TvSettingsFormPair() => [f.first, f.second],
        TvSettingsFormMore() => flat(f.fields),
        _ => [f],
      },
    );

    testWidgets('step one offers every kind of source', (tester) async {
      await pump(tester, const AddSourceScreen());
      for (final name in [
        'Audiobookshelf',
        'BookOrbit',
        'Komga',
        'OPDS catalog',
        'Podcast feed',
        'Google Drive',
        'OneDrive',
        'Dropbox',
        'WebDAV',
        'S3',
        'SMB / NAS',
        'NFS',
        'DLNA',
        'SFTP',
        'FTP',
        'OpenSubsonic',
      ]) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      late TvAddSource page;
      UiHooks.tvScreens = TvScreenHooks(
        addSource: (_, p) {
          page = p;
          return const SizedBox();
        },
      );
      await pump(tester, const AddSourceScreen());
      expect(page.kinds.toSet().difference({FileSourceKind.local}), kinds.toSet());
    });

    for (final kind in kinds) {
      testWidgets('the TV form has every field and switch of the phone form: ${kind.name}', (tester) async {
        final forms = <TvSourceForm>[];
        UiHooks.tvScreens = capture(forms.add);
        await pump(tester, AddSourceScreen(initialKind: kind));
        // The encrypted NFS fields show once the switch is on.
        for (final f in flat(forms.last.form.fields).whereType<TvSettingsFormSwitch>().toList()) {
          if (!f.value) f.onChanged!(true);
        }
        await tester.pump();
        final tv = flat(forms.last.form.fields).toList();
        final texts = {for (final f in tv.whereType<TvSettingsFormText>()) f.label};
        final switches = {for (final f in tv.whereType<TvSettingsFormSwitch>()) f.label};

        UiHooks.tvScreens = null;
        await pump(tester, AddSourceScreen(initialKind: kind), size: const Size(900, 9000));
        for (final tile in tester.widgetList<FocusableSwitchListTile>(find.byType(FocusableSwitchListTile)).toList()) {
          if (!tile.value) tile.onChanged!(true);
        }
        await tester.pumpAndSettle();
        for (var i = 0; i < tester.widgetList(find.byType(ExpansionTile)).length; i++) {
          await tester.tap(
            find.descendant(of: find.byType(ExpansionTile).at(i), matching: find.byType(ListTile)).first,
          );
          await tester.pumpAndSettle();
        }
        final phoneTexts = tester
            .widgetList<FocusableTextFormField>(find.byType(FocusableTextFormField))
            .map((f) => f.decoration!.labelText!)
            .toSet();
        final phoneSwitches = tester
            .widgetList<FocusableSwitchListTile>(find.byType(FocusableSwitchListTile))
            .map((f) => (f.title! as Text).data!)
            .toSet();
        expect(phoneTexts, isNotEmpty);
        expect(texts, phoneTexts);
        expect(switches, phoneSwitches);
        expect(tv.whereType<TvSettingsFormMulti>().single.options, hasLength(6));
      });
    }

    testWidgets('a refused form goes to the first refused field; a complete one connects', (tester) async {
      await pump(tester, const AddSourceScreen(initialKind: FileSourceKind.bookorbit));
      await tester.tap(find.text(t.fileSources.connect));
      await tester.pumpAndSettle();
      expect(find.text(t.sourceSetup.fieldRequired(label: t.fileSources.endpoint)), findsOneWidget);
      expect(find.text(t.sourceSetup.fieldRequired(label: t.fileSources.username)), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'form: ${t.fileSources.endpoint}');
      // Correcting it clears the message; the highlight stays.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: 'a');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text(t.sourceSetup.fieldRequired(label: t.fileSources.endpoint)), findsNothing);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'form: ${t.fileSources.endpoint}');
      expect(sources.connected, isNull);

      late TvSourceForm form;
      UiHooks.tvScreens = capture((f) => form = f);
      await pump(tester, const AddSourceScreen(initialKind: FileSourceKind.bookorbit));
      final fields = {
        for (final f in flat(form.form.fields))
          if (f is TvSettingsFormText) f.label: f.controller,
      };
      fields[t.fileSources.endpoint]!.text = 'https://books.example.com';
      fields[t.fileSources.username]!.text = 'reader';
      fields[t.fileSources.password]!.text = 'secret';
      form.form.onPrimary!();
      await tester.pumpAndSettle();
      expect(sources.connected?.kind, FileSourceKind.bookorbit);
      expect(sources.credentials, {'username': 'reader', 'password': 'secret'});
    });

    testWidgets('a missing audiobook server sign-in is named at the password', (tester) async {
      await pump(tester, const AddSourceScreen(initialKind: FileSourceKind.audiobookshelf));
      await tester.tap(find.text(t.fileSources.connect));
      await tester.pumpAndSettle();
      expect(find.text(t.sourceSetup.fieldRequired(label: t.fileSources.password)), findsOneWidget);
      expect(find.text(t.fileSources.token), findsNothing, reason: 'More options stays closed');
    });

    testWidgets('an http address brings up its switch', (tester) async {
      late TvSourceForm form;
      UiHooks.tvScreens = capture((f) => form = f);
      await pump(tester, const AddSourceScreen(initialKind: FileSourceKind.audiobookshelf));
      bool shown() => form.form.fields.whereType<TvSettingsFormSwitch>().any((f) => f.label == t.fileSources.allowHttp);
      expect(shown(), isFalse);
      final endpoint = form.form.fields.whereType<TvSettingsFormText>().firstWhere(
        (f) => f.label == t.fileSources.endpoint,
      );
      endpoint.controller.text = 'http://nas:13378';
      endpoint.onChanged!('http://nas:13378');
      await tester.pump();
      expect(shown(), isTrue);
    });

    testWidgets('an SMB domain is saved', (tester) async {
      late TvSourceForm form;
      UiHooks.tvScreens = capture((f) => form = f);
      await pump(tester, const AddSourceScreen(initialKind: FileSourceKind.smb));
      final fields = {
        for (final f in flat(form.form.fields))
          if (f is TvSettingsFormText) f.label: f.controller,
      };
      fields[t.fileSources.endpoint]!.text = 'smb://nas/Movies';
      fields[t.fileSources.smbDomain]!.text = 'WORKGROUP';
      form.form.onPrimary!();
      await tester.pumpAndSettle();
      expect(sources.credentials?['domain'], 'WORKGROUP');
    });

    testWidgets('the remote walks the form; More options opens in place', (tester) async {
      await pump(tester, const AddSourceScreen(initialKind: FileSourceKind.webdav));
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'form: ${t.fileSources.name}');
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      Focus.of(tester.element(find.text(t.ng.s3c.sources.showIn))).requestFocus();
      await tester.pumpAndSettle();
      await press(LogicalKeyboardKey.select);
      expect(find.text(t.fileSources.magazines), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      expect(find.text(t.fileSources.magazines), findsNothing);
      await press(LogicalKeyboardKey.arrowDown);
      expect(find.text(t.fileSources.syncLocation), findsNothing);
      await press(LogicalKeyboardKey.select);
      expect(find.text(t.fileSources.syncLocation), findsOneWidget);
      // Down from the opened row goes into it, and past its last field to Connect.
      var steps = 0;
      while (FocusManager.instance.primaryFocus?.debugLabel != 'form: primary' && steps++ < 30) {
        await press(LogicalKeyboardKey.arrowDown);
      }
      expect(steps, inInclusiveRange(6, 20));
    });

    test('PEM text gets its line breaks back', () {
      final body = 'A' * 100;
      expect(
        restorePemLines('-----BEGIN PRIVATE KEY-----$body-----END PRIVATE KEY-----'),
        '-----BEGIN PRIVATE KEY-----\n${'A' * 64}\n${'A' * 36}\n-----END PRIVATE KEY-----',
      );
      for (final same in [
        '',
        'not a key',
        '-----BEGIN X-----\nAAAA\n-----END X-----',
        '-----BEGIN X-----Proc-Type: 4,ENCRYPTEDAAAA-----END X-----',
      ]) {
        expect(restorePemLines(same), same);
      }
    });
  });

  group('Podcasts', () {
    SourceEntry episode(String show, int i) => SourceEntry(
      sourceId: show,
      id: 'episode-$i',
      title: '$show episode $i',
      kind: SourceItemKind.music,
      parentId: 'podcast:episodes',
      series: show,
      coverId: 'cover',
      files: [PublicationFile(id: 'f$i', name: '$i.mp3', mimeType: 'audio/mpeg', durationMs: 60 * 60000)],
      identifiers: {'podcast': 'episode', 'feed': show, 'publishedAt': '${1700000000000 + i * 86400000}'},
    );

    Future<void> seed(WidgetTester tester) => tester.runAsync(() async {
      sources.sources = [
        for (final id in ['alpha', 'beta'])
          FileSource(id: id, profileId: 'alice', kind: FileSourceKind.podcastRss, name: 'The $id show'),
      ];
      await sources.repository.cacheEntries('alice', [
        for (var i = 0; i < 30; i++) episode('alpha', i),
        episode('beta', 100),
      ]);
      // The oldest episode of all was started: it must still come up under Continue listening.
      await sources.repository.saveProgress(
        'alice',
        PodcastLibrary.seed(episode('alpha', 0)).copyWith(positionMs: 20 * 60000, fraction: 1 / 3),
      );
    });

    late TvPodcasts page;
    late List<String> toasts;
    void captureHook() {
      toasts = [];
      UiHooks.tvScreens = TvScreenHooks(
        podcasts: (_, p) {
          page = p;
          return const SizedBox();
        },
        toast: (message, _, _) {
          toasts.add(message);
          return true;
        },
      );
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
    }

    testWidgets('shelves at first; a filter, a search and a show give a list', (tester) async {
      await seed(tester);
      captureHook();
      await pump(tester, const PodcastsScreen());
      await settle(tester);
      expect(page.shelves.map((s) => s.id), ['continue', 'new', 'shows']);
      expect(page.shelves[0].cards.single.title, 'alpha episode 0');
      expect(page.shelves[0].cards.single.leftMs, 40 * 60000);
      expect(page.shelves[1].cards, hasLength(20));
      expect(page.shelves[1].cards.first.title, 'beta episode 100');
      expect(page.shelves[1].onMore, isNotNull);
      expect(page.shelves[2].cards.map((c) => c.title), ['The alpha show', 'The beta show']);
      expect(page.shelves[2].cards.every((c) => c.cover != null), isTrue);
      expect(page.filters, isEmpty);
      expect(page.episodes, isEmpty);

      TvSourcesMenuItem option(String label) =>
          page.menu.expand((g) => g.items).firstWhere((item) => item.label == label);
      for (final label in [
        t.fileSources.refresh,
        t.fileSources.offline,
        t.podcasts.oldest,
        t.podcasts.addFeed,
        'Audiobookshelf',
        t.podcasts.syncConnect,
        t.podcasts.importOpml,
        t.podcasts.exportOpml,
        t.common.settings,
      ]) {
        option(label);
      }
      option(t.audiobook.statusProgress).onTap();
      await settle(tester);
      expect(page.shelves, isEmpty);
      expect(page.episodes.map((c) => c.title), ['alpha episode 0']);
      page.filters.firstWhere((f) => f.label == t.fileSources.all).onTap();
      await settle(tester);
      expect(page.shelves, hasLength(3));

      page.onSearch('beta');
      await settle(tester);
      expect(page.episodes.map((c) => c.title), ['beta episode 100']);
      page.onSearch('');
      await settle(tester);

      page.tabs.last.onTap();
      await settle(tester);
      expect(page.shows, hasLength(2));
      expect(page.shows.first.menu, hasLength(2));

      page.shows.first.onTap!();
      await tester.pumpAndSettle();
      await settle(tester);
      expect(page.title, 'The alpha show');
      expect(page.tabs, isEmpty);
      expect(page.filters, hasLength(6));
      expect(page.episodes, hasLength(30));
      expect(page.episodes.first.subtitle, isNot(contains('alpha')));
    });

    testWidgets('a feed that was never read is read once, and shows its own title', (tester) async {
      await tester.runAsync(() async {
        sources.sources = [
          FileSource(
            id: 'gamma',
            profileId: 'alice',
            kind: FileSourceKind.podcastRss,
            name: sourceKindName(FileSourceKind.podcastRss),
          ),
        ];
        await sources.repository.cacheEntries('alice', [
          const SourceEntry(
            sourceId: 'gamma',
            id: 'podcast:episodes',
            title: 'Gamma Hour',
            kind: SourceItemKind.folder,
            coverId: 'cover',
          ),
        ]);
      });
      captureHook();
      await pump(tester, const PodcastsScreen());
      await settle(tester);
      expect(sources.browsed, [('gamma', null), ('gamma', 'podcast:episodes')]);
      expect(page.loading, isFalse);
      expect(page.shelves.single.cards.single.title, 'Gamma Hour');
      page.tabs.last.onTap();
      page.onSearch('gamma');
      await settle(tester);
      expect(page.shows.single.title, 'Gamma Hour');
      page.onSearch('delta');
      await settle(tester);
      expect(page.showEmpty, isTrue);
      expect(page.emptyText, t.podcasts.noResults);
    });

    testWidgets('offers feed, server and OPML setup before connecting a source', (tester) async {
      captureHook();
      await pump(tester, const PodcastsScreen());
      await settle(tester);
      expect(page.setupHint, t.podcasts.addFeedHelp);
      // The ways to add podcasts are their own list (the TV page draws them as tiles on an empty page).
      expect(page.setup.map((action) => action.label), [t.podcasts.addFeed, 'Audiobookshelf', t.podcasts.importOpml]);
      expect(page.actions.map((action) => action.label), [t.podcasts.discover]);
    });

    testWidgets('aggregates RSS and multiple Audiobookshelf servers despite an unreachable server', (tester) async {
      await seed(tester);
      await tester.runAsync(() async {
        sources.sources = [
          ...sources.sources,
          for (final id in ['offline', 'server-a', 'server-b'])
            FileSource(id: id, profileId: 'alice', kind: FileSourceKind.audiobookshelf, name: id),
        ];
        await sources.repository.cacheEntries('alice', [episode('offline', 93)]);
        sources.scanEpisodes = {'server-a': episode('server-a', 110), 'server-b': episode('server-b', 105)};
      });
      captureHook();
      await pump(tester, const PodcastsScreen(embedded: true));
      await settle(tester);
      expect(sources.scanned, ['offline', 'server-a', 'server-b']);
      expect(toasts, [t.podcasts.refreshPartial]);
      final latest = page.shelves.singleWhere((shelf) => shelf.id == 'new');
      expect(latest.cards.take(4).map((card) => card.title), [
        'server-a episode 110',
        'server-b episode 105',
        'beta episode 100',
        'offline episode 93',
      ]);
    });

    testWidgets('the real page draws the shelves without a phone widget', (tester) async {
      await seed(tester);
      await pump(tester, const PodcastsScreen());
      await settle(tester);
      expect(find.text(t.fileSources.continueListening), findsOneWidget);
      expect(find.text(t.ng.s3c.sources.newEpisodes), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

class _Sources extends MemorySources {
  _Sources(super.repository, super.directory) {
    podcastAutomation = PodcastAutomation(this, onUpdate: () {});
  }

  @override
  void dispose() {
    podcastAutomation.dispose();
    super.dispose();
  }

  FileSource? connected;
  Map<String, String>? credentials;
  final browsed = <(String, String?)>[];

  @override
  late final PodcastAutomation podcastAutomation;

  @override
  Future<SourcePage> browse(String source, {String? parent, String? cursor, String? query}) async {
    browsed.add((source, parent));
    return const SourcePage([]);
  }

  final scanned = <String>[];
  var scanEpisodes = <String, SourceEntry>{};

  @override
  Future<void> scan(String sourceId, {bool podcastsOnly = false}) async {
    expect(podcastsOnly, isTrue);
    scanned.add(sourceId);
    final episode = scanEpisodes[sourceId];
    if (episode == null) throw const SourceException(SourceFailure.unavailable);
    await repository.cacheEntries(profileId!, [episode]);
  }

  @override
  Future<void> connectSource(FileSource source, Map<String, String> credentials, {int? epoch}) async {
    connected = source;
    this.credentials = credentials;
  }
}
