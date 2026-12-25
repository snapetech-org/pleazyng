import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_library.dart';
import 'package:plezy/navigation/navigation_tabs.dart';
import 'package:plezy/ng/core/titles/library_roles.dart';
import 'package:plezy/ng/tv/shell/ng_rail_entries.dart';

NgRailVocabulary _testVocabulary() => NgRailVocabulary(
  libraryIcon: (_) => Icons.folder,
  music: 'Music',
  musicIcon: Icons.music_note,
  findNext: 'Find your next',
  findNextIcon: Icons.explore,
  nowPlaying: 'Now playing',
  nowPlayingIcon: Icons.play_arrow,
  reconnect: 'Reconnect',
  reconnectIcon: Icons.refresh,
  profileLabel: 'Profile',
  profileIcon: Icons.person,
);

MediaLibrary _library({
  required String id,
  required String title,
  required MediaKind kind,
  String? serverId = 's1',
  String? serverName = 'Server One',
  MediaBackend backend = MediaBackend.plex,
}) => MediaLibrary(id: id, backend: backend, title: title, kind: kind, serverId: serverId, serverName: serverName);

String _tabLabel(List<NavigationTab> tabs, NavigationTabId id) => tabs.firstWhere((tab) => tab.id == id).getLabel();

void main() {
  qualifierTests();
  group('buildNgRailEntries', () {
    test('orders online entries with music, visible optional tabs, and bottom group', () {
      final visibleTabs = NavigationTab.getVisibleTabs(
        isOffline: false,
        hasLiveTv: true,
        hasExplore: true,
        hasRequests: true,
      );
      final libraries = [
        _library(id: 'm1', title: 'Movies', kind: MediaKind.movie, serverId: 's1'),
        _library(id: 's1', title: 'TV Shows', kind: MediaKind.show, serverId: 's1'),
        _library(id: 'a1', title: 'Albums', kind: MediaKind.artist, serverId: 's1'),
      ];

      final entries = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: libraries,
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      expect(entries.map((e) => e.id).toList(), [
        'profile',
        'tab:search',
        'tab:discover',
        'library:s1:m1',
        'library:s1:s1',
        'library:s1:a1',
        'music',
        'tab:liveTv',
        'tab:explore',
        'find-next',
        'tab:requests',
        'tab:downloads',
        'tab:settings',
      ]);
      expect(entries.map((e) => e.action).toList(), [
        NgRailAction.profile,
        NgRailAction.tab,
        NgRailAction.tab,
        NgRailAction.library,
        NgRailAction.library,
        NgRailAction.library,
        NgRailAction.music,
        NgRailAction.tab,
        NgRailAction.tab,
        NgRailAction.findNext,
        NgRailAction.tab,
        NgRailAction.tab,
        NgRailAction.tab,
      ]);
      expect(entries.map((e) => e.tab).toList(), [
        null,
        NavigationTabId.search,
        NavigationTabId.discover,
        NavigationTabId.libraries,
        NavigationTabId.libraries,
        NavigationTabId.libraries,
        null,
        NavigationTabId.liveTv,
        NavigationTabId.explore,
        null,
        NavigationTabId.requests,
        NavigationTabId.downloads,
        NavigationTabId.settings,
      ]);
      expect(entries.map((e) => e.label).toList(), [
        'Profile',
        _tabLabel(visibleTabs, NavigationTabId.search),
        _tabLabel(visibleTabs, NavigationTabId.discover),
        'Movies',
        'TV Shows',
        'Albums',
        'Music',
        _tabLabel(visibleTabs, NavigationTabId.liveTv),
        _tabLabel(visibleTabs, NavigationTabId.explore),
        'Find your next',
        _tabLabel(visibleTabs, NavigationTabId.requests),
        _tabLabel(visibleTabs, NavigationTabId.downloads),
        _tabLabel(visibleTabs, NavigationTabId.settings),
      ]);
      expect(entries.where((e) => e.bottom).map((e) => e.id).toList(), ['tab:settings']);
      expect(entries.where((e) => !e.bottom).length, entries.length - 1);
    });

    test('omits hidden optional tabs when not visible', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false);
      final entries = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: [_library(id: 'm1', title: 'Movies', kind: MediaKind.movie, serverId: 's1')],
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      expect(entries.map((e) => e.id).toList(), [
        'profile',
        'tab:search',
        'tab:discover',
        'library:s1:m1',
        'music',
        'find-next',
        'tab:downloads',
        'tab:settings',
      ]);
    });

    test('keeps Music Home for local and connected services without a server music library', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false);
      final libraries = [
        _library(id: 'm1', title: 'Movies', kind: MediaKind.movie, serverId: 's1'),
        _library(id: 's1', title: 'TV Shows', kind: MediaKind.show, serverId: 's1'),
      ];

      final entries = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: libraries,
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      expect(entries.any((e) => e.action == NgRailAction.music), isTrue);
      expect(entries.any((e) => e.id == 'music'), isTrue);
    });

    test('Music stays inside the Libraries group when collapsed', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false);
      List<NgRailEntry> entries(bool expanded) => buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: [_library(id: 'm1', title: 'Movies', kind: MediaKind.movie)],
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
        expanded: expanded,
        librariesLabel: 'Libraries',
      );
      expect(entries(true).map((e) => e.id), contains('music'));
      expect(entries(false).map((e) => e.id), isNot(contains('music')));
    });

    for (final offline in [false, true]) {
      test('Files and shelves without a server, offline=$offline', () {
        List<NgRailEntry> entries(bool expanded) => buildNgRailEntries(
          visibleTabs: NavigationTab.getVisibleTabs(isOffline: offline, hasFileSources: true),
          isOffline: offline,
          groupByServer: false,
          hasNowPlaying: false,
          words: _testVocabulary(),
          libraries: const [],
          sources: [
            const NgRailEntry(
              id: 'source:files',
              libraryKey: 'source:files',
              action: NgRailAction.library,
              label: 'Files',
            ),
          ],
          publicationEntries: [
            for (final key in [
              'source:ebooks',
              'source:audiobooks',
              'source:comics',
              'source:magazines',
              'source:podcasts',
            ])
              NgRailEntry(id: key, libraryKey: key, action: NgRailAction.library, label: key),
          ],
          expanded: expanded,
          librariesLabel: 'Libraries',
          connectorsLabel: 'Connectors',
          savedPicksLabel: 'Saved picks',
        );
        final ids = entries(true).map((e) => e.id);
        expect(ids, containsAll(['libraries', 'source:files', 'source:ebooks', 'connectors']));
        expect(ids.contains('saved-picks'), !offline);
        final collapsedIds = entries(false).map((e) => e.id);
        expect(collapsedIds, isNot(contains('source:files')));
        expect(
          collapsedIds,
          containsAll(['source:ebooks', 'source:audiobooks', 'source:comics', 'source:magazines', 'source:podcasts']),
        );
      });
    }
    test('places reconnect first and omits music and find-next when offline', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: true);
      final libraries = [
        _library(id: 'm1', title: 'Movies', kind: MediaKind.movie, serverId: 's1'),
        _library(id: 'a1', title: 'Albums', kind: MediaKind.artist, serverId: 's1'),
      ];

      final entries = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: libraries,
        groupByServer: false,
        isOffline: true,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      expect(entries[1].id, 'reconnect');
      expect(entries[1].action, NgRailAction.reconnect);
      expect(entries[1].tab, isNull);
      expect(entries[1].label, 'Reconnect');
      expect(entries.any((e) => e.action == NgRailAction.music), isFalse);
      expect(entries.any((e) => e.action == NgRailAction.findNext), isFalse);
      expect(entries.map((e) => e.id).toList(), ['profile', 'reconnect', 'tab:downloads', 'tab:settings']);
    });

    test('inserts focusable server headers only when grouping multiple servers', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false);
      final multiServerLibraries = [
        _library(id: 'm1', title: 'Movies', kind: MediaKind.movie, serverId: 'srv-1', serverName: 'Alpha'),
        _library(id: 'sh1', title: 'Shows', kind: MediaKind.show, serverId: 'srv-2', serverName: 'Beta'),
        _library(id: 'a1', title: 'Music Lib', kind: MediaKind.artist, serverId: 'srv-1', serverName: 'Alpha'),
      ];

      final grouped = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: multiServerLibraries,
        groupByServer: true,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      final headers = grouped.where((e) => e.action == NgRailAction.serverHeader).toList();
      expect(headers, hasLength(2));
      expect(headers.every((e) => e.focusable), isTrue);
      expect(headers.map((e) => (id: e.id, label: e.label, tab: e.tab)).toList(), [
        (id: 'server:srv-1', label: 'Alpha', tab: null),
        (id: 'server:srv-2', label: 'Beta', tab: null),
      ]);
      expect(grouped.map((e) => e.id).toList(), [
        'profile',
        'tab:search',
        'tab:discover',
        'server:srv-1',
        'library:srv-1:m1',
        'library:srv-1:a1',
        'server:srv-2',
        'library:srv-2:sh1',
        'music',
        'find-next',
        'tab:downloads',
        'tab:settings',
      ]);

      final singleServer = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: [
          _library(id: 'm1', title: 'Movies', kind: MediaKind.movie, serverId: 'srv-1', serverName: 'Alpha'),
          _library(id: 'sh1', title: 'Shows', kind: MediaKind.show, serverId: 'srv-1', serverName: 'Alpha'),
        ],
        groupByServer: true,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      expect(singleServer.any((e) => e.action == NgRailAction.serverHeader), isFalse);
    });

    test('adds now-playing entry right after Home when hasNowPlaying is true', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false);
      final libraries = [_library(id: 'm1', title: 'Movies', kind: MediaKind.movie, serverId: 's1')];

      final withNowPlaying = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: libraries,
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: true,
        words: _testVocabulary(),
      );

      final homeIndex = withNowPlaying.indexWhere((e) => e.tab == NavigationTabId.discover);
      final nowPlayingEntry = withNowPlaying[homeIndex + 1];
      expect(nowPlayingEntry.id, 'now-playing');
      expect(nowPlayingEntry.action, NgRailAction.nowPlaying);
      expect(nowPlayingEntry.tab, isNull);
      expect(nowPlayingEntry.label, 'Now playing');

      final withoutNowPlaying = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: libraries,
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );
      expect(withoutNowPlaying.any((e) => e.action == NgRailAction.nowPlaying), isFalse);
    });

    test('strips slashes from library entry id while keeping original globalKey in libraryKey', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false);
      final slashed = _library(
        id: 'sections/42',
        title: 'Anime',
        kind: MediaKind.show,
        serverId: 'srv-1',
        backend: MediaBackend.jellyfin,
      );

      final entries = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: [slashed],
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      final entry = entries.singleWhere((e) => e.action == NgRailAction.library);
      expect(entry.id, 'library:srv-1:sections_42');
      expect(entry.id.contains('/'), isFalse);
      expect(entry.libraryKey, slashed.globalKey);
      expect(entry.libraryKey, 'srv-1:sections/42');
      expect(entry.tab, NavigationTabId.libraries);
      expect(entry.label, 'Anime');
    });
  });

  group('currentNgRailEntryId', () {
    test('returns matching library entry, tab entry, or null when absent', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false);
      final entries = buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: [
          _library(id: 'm1', title: 'Movies', kind: MediaKind.movie, serverId: 's1'),
          _library(id: 'sections/42', title: 'Anime', kind: MediaKind.show, serverId: 's1'),
        ],
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      expect(currentNgRailEntryId(entries, tab: NavigationTabId.libraries, libraryKey: 's1:m1'), 'library:s1:m1');
      expect(
        currentNgRailEntryId(entries, tab: NavigationTabId.libraries, libraryKey: 's1:sections/42'),
        'library:s1:sections_42',
      );
      expect(currentNgRailEntryId(entries, tab: NavigationTabId.libraries, libraryKey: 's1:missing'), isNull);
      expect(currentNgRailEntryId(entries, tab: NavigationTabId.discover), 'tab:discover');
      expect(currentNgRailEntryId(entries, tab: NavigationTabId.search), 'tab:search');
      expect(currentNgRailEntryId(entries, tab: NavigationTabId.settings), 'tab:settings');
      expect(currentNgRailEntryId(entries, tab: NavigationTabId.liveTv), isNull);
      expect(currentNgRailEntryId(entries, tab: NavigationTabId.explore), isNull);
    });

    test('hidden libraries sit behind one expander row and show under it when open', () {
      final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false);
      final shown = [_library(id: 'm1', title: 'Movies', kind: MediaKind.movie)];
      final hidden = [
        _library(id: 'h1', title: 'Home videos', kind: MediaKind.movie),
        _library(id: 'h2', title: 'Old shows', kind: MediaKind.show),
      ];
      List<NgRailEntry> build({required bool open}) => buildNgRailEntries(
        visibleTabs: visibleTabs,
        libraries: shown,
        hiddenLibraries: hidden,
        showHiddenLibraries: open,
        hiddenLibrariesLabel: (count) => 'Hidden libraries ($count)',
        groupByServer: false,
        isOffline: false,
        hasNowPlaying: false,
        words: _testVocabulary(),
      );

      final closed = build(open: false).map((e) => e.id).toList();
      expect(closed.sublist(3, 5), ['library:s1:m1', 'hidden-libraries']);
      expect(closed.contains('library:s1:h1'), isFalse);
      expect(build(open: false)[4].label, 'Hidden libraries (2)');
      expect(build(open: false)[4].action, NgRailAction.hiddenLibraries);

      final open = build(open: true).map((e) => e.id).toList();
      expect(open.sublist(3, 7), ['library:s1:m1', 'hidden-libraries', 'library:s1:h1', 'library:s1:h2']);
    });
  });

  group('merged copy libraries (R2)', () {
    final movies = _library(id: 'm1', title: 'Movies', kind: MediaKind.movie);
    final movies4k = _library(id: 'm2', title: 'Movies4k', kind: MediaKind.movie);
    final movies3d = _library(id: 'm3', title: 'Movies3D', kind: MediaKind.movie);
    final shows = _library(id: 't1', title: 'TV Shows', kind: MediaKind.show);
    final libraries = [movies, shows, movies4k, movies3d];
    final groups = buildLibraryGroups(libraries);
    final visibleTabs = NavigationTab.getVisibleTabs(isOffline: false, hasLiveTv: false);

    List<NgRailEntry> build() => buildNgRailEntries(
      visibleTabs: visibleTabs,
      libraries: libraries,
      groupByServer: false,
      isOffline: false,
      hasNowPlaying: false,
      words: _testVocabulary(),
      groups: groups,
    );

    test('one Movies entry opens the group, at the primary place; the copy libraries go', () {
      final entries = build().where((e) => e.action == NgRailAction.library).toList();
      expect(entries.map((e) => e.label), ['Movies', 'TV Shows']);
      expect(entries.first.libraryKey, groups.single.key);
    });

    test('a single copy library opened from the menu lights the group entry', () {
      final entries = build();
      final groupEntry = entries.firstWhere((e) => e.libraryKey == groups.single.key);
      expect(
        currentNgRailEntryId(
          entries,
          tab: NavigationTabId.libraries,
          libraryKey: movies4k.globalKey,
          groupKeyOf: (key) => groupContaining(groups, key)?.key,
        ),
        groupEntry.id,
      );
    });
  });
}

/// Shield pass a59 item 7: two rail entries with one name get a qualifier.
void qualifierTests() {
  group('the More group', () {
    NgRailEntry shelf(String name) =>
        NgRailEntry(id: 'source:$name', action: NgRailAction.library, label: name, libraryKey: 'source:$name');
    List<NgRailEntry> build({String? more = 'More', bool open = false, Set<String> configured = const {}}) =>
        buildNgRailEntries(
          visibleTabs: NavigationTab.getVisibleTabs(isOffline: false, hasGames: true),
          libraries: [_library(id: 'm1', title: 'Movies', kind: MediaKind.movie)],
          groupByServer: false,
          isOffline: false,
          hasNowPlaying: false,
          words: _testVocabulary(),
          sources: [shelf('files'), shelf('music')],
          publicationEntries: [shelf('ebooks')],
          connectorsLabel: 'Connectors',
          savedPicksLabel: 'Saved picks',
          moreLabel: more,
          showMore: open,
          configuredIds: configured,
        );
    const inside = ['source:files', 'source:music', 'source:ebooks', 'saved-picks', 'tab:games', 'connectors'];

    test('configured entries stay visible once, even when More is collapsed', () {
      const configured = {'source:ebooks', 'tab:games', 'saved-picks', 'connectors'};
      for (final open in [false, true]) {
        final entries = build(open: open, configured: configured);
        final ids = entries.map((e) => e.id).toList();
        for (final id in configured) {
          expect(ids.where((value) => value == id), hasLength(1));
          expect(ids.indexOf(id), lessThan(ids.indexOf('more')));
        }
        expect(ids.contains('source:files'), open);
        expect(
          currentNgRailEntryId(entries, tab: NavigationTabId.libraries, libraryKey: 'source:ebooks'),
          'source:ebooks',
        );
      }
      expect(build(configured: inside.toSet()).map((e) => e.id), isNot(contains('more')));
    });

    test('closed, the rail keeps the everyday entries and one More row after Downloads', () {
      final ids = build().map((e) => e.id).toList();
      for (final id in inside) {
        expect(ids, isNot(contains(id)), reason: id);
      }
      expect(ids.indexOf('more'), ids.indexOf('tab:downloads') + 1);
      expect(ids.last, 'tab:settings');
      final row = build().firstWhere((e) => e.id == 'more');
      expect(row.label, 'More');
      expect(row.action, NgRailAction.more);
    });

    test('open, everything it holds is listed under it, and nothing is lost', () {
      final ids = build(open: true).map((e) => e.id).toList();
      final at = ids.indexOf('more');
      expect(ids.sublist(at + 1, at + 1 + inside.length).toSet(), inside.toSet());
      expect(ids.toSet(), build(more: null).map((e) => e.id).toSet()..add('more'));
    });

    test('a page behind the collapsed More row lights the row; open, it lights its own entry', () {
      String? current(List<NgRailEntry> entries, NavigationTabId tab, [String? key]) =>
          currentNgRailEntryId(entries, tab: tab, libraryKey: key);
      expect(current(build(), NavigationTabId.games), 'more');
      expect(current(build(), NavigationTabId.libraries, 'source:ebooks'), 'more');
      expect(current(build(open: true), NavigationTabId.games), 'tab:games');
      expect(current(build(open: true), NavigationTabId.libraries, 'source:ebooks'), 'source:ebooks');
      expect(current(build(), NavigationTabId.libraries, 's1:m1'), 'library:s1:m1');
      expect(current(build(), NavigationTabId.downloads), 'tab:downloads');
    });

    test('without a More label the rail lists every entry as before', () {
      final ids = build(more: null).map((e) => e.id).toList();
      expect(ids, isNot(contains('more')));
      expect(ids, containsAll(inside));
    });

    test('a file shelf named like the Music page keeps its name: it sits under Files and books', () {
      final labels = build(open: true).map((e) => e.label).toList();
      expect(labels.where((label) => label == 'Music'), hasLength(1), reason: 'the Music page');
      expect(labels, contains('music'), reason: 'the shelf, as the test names it');
      expect(labels.where((label) => label.contains('·')), isEmpty);
    });
  });

  group('duplicate rail names', () {
    List<NgRailEntry> build(List<MediaLibrary> libs) => buildNgRailEntries(
      visibleTabs: NavigationTab.getVisibleTabs(
        isOffline: false,
        hasLiveTv: false,
        hasExplore: false,
        hasRequests: false,
      ),
      libraries: libs,
      groupByServer: false,
      isOffline: false,
      hasNowPlaying: false,
      words: NgRailVocabulary(
        libraryIcon: (_) => Icons.folder,
        libraryType: (lib) => lib.kind == MediaKind.artist ? 'Music' : 'Movies',
        music: 'Music',
        musicIcon: Icons.music_note,
        findNext: 'Find your next',
        findNextIcon: Icons.explore,
        nowPlaying: 'Now playing',
        nowPlayingIcon: Icons.play_arrow,
        reconnect: 'Reconnect',
        reconnectIcon: Icons.refresh,
        profileLabel: 'Profile',
        profileIcon: Icons.person,
      ),
    );

    test('a library named like the Music page is qualified by its server', () {
      final labels = build([_library(id: 'a1', title: 'Music', kind: MediaKind.artist)]).map((e) => e.label).toList();
      expect(labels, contains('Music · Server One'));
      expect(labels, contains('Music'), reason: 'the Music page keeps its name');
    });

    test('two same-named libraries on different servers show their server', () {
      final labels = build([
        _library(id: 'a1', title: 'Films', kind: MediaKind.movie, serverId: 's1', serverName: 'Attic'),
        _library(id: 'a2', title: 'Films', kind: MediaKind.movie, serverId: 's2', serverName: 'Cellar'),
      ]).map((e) => e.label).toList();
      expect(labels, containsAll(['Films · Attic', 'Films · Cellar']));
    });

    test('same name on one server shows the section type; unique names stay as they are', () {
      final labels = build([
        _library(id: 'a1', title: 'Stuff', kind: MediaKind.movie),
        _library(id: 'a2', title: 'Stuff', kind: MediaKind.artist),
        _library(id: 'a3', title: 'Docs', kind: MediaKind.movie),
      ]).map((e) => e.label).toList();
      expect(labels, containsAll(['Stuff · Movies', 'Stuff · Music', 'Docs']));
    });
  });
}
