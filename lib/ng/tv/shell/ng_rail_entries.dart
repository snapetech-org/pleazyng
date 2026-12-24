import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/widgets.dart';

import '../../../media/media_library.dart';
import '../../../navigation/navigation_tabs.dart';
import '../../../utils/library_grouping.dart';
import '../../core/titles/library_roles.dart';

/// What a rail entry does when chosen.
enum NgRailAction {
  tab,
  library,
  hiddenLibraries,
  music,
  findNext,
  savedPicks,
  connectors,
  librariesHeader,

  /// The expander row of the less-used destinations.
  more,
  nowPlaying,
  reconnect,
  profile,
  serverHeader,
}

/// One entry of the TV rail.
@immutable
class NgRailEntry {
  const NgRailEntry({
    required this.id,
    required this.action,
    required this.label,
    this.icon,
    this.tab,
    this.libraryKey,
    this.bottom = false,
  });

  /// Stable focus id, also the focus-memory key.
  final String id;
  final NgRailAction action;
  final String label;
  final IconData? icon;
  final NavigationTabId? tab;
  final String? libraryKey;

  /// Pinned to the bottom group (Settings, profile).
  final bool bottom;

  bool get focusable => action != NgRailAction.serverHeader || icon != null;

  @override
  bool operator ==(Object other) =>
      other is NgRailEntry &&
      other.id == id &&
      other.action == action &&
      other.label == label &&
      other.tab == tab &&
      other.libraryKey == libraryKey &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(id, action, label, tab, libraryKey, bottom);
}

/// Labels and icons the rail needs, resolved by the caller (translations, icon set).
@immutable
class NgRailVocabulary {
  const NgRailVocabulary({
    required this.libraryIcon,
    required this.music,
    required this.musicIcon,
    required this.findNext,
    required this.findNextIcon,
    required this.nowPlaying,
    required this.nowPlayingIcon,
    required this.reconnect,
    required this.reconnectIcon,
    required this.profileLabel,
    required this.profileIcon,
    this.libraryType,
  });

  final IconData Function(MediaLibrary library) libraryIcon;

  /// The section type's word (Movies, TV Shows, Music) that tells two same-named libraries of one server apart.
  /// Null: the kind's own name.
  final String Function(MediaLibrary library)? libraryType;
  final String music;
  final IconData musicIcon;
  final String findNext;
  final IconData findNextIcon;
  final String nowPlaying;
  final IconData nowPlayingIcon;
  final String reconnect;
  final IconData reconnectIcon;
  final String profileLabel;
  final IconData profileIcon;
}

/// The rail in S1 order (CRITIQUE-1 5.1): the profile (Owner), Search, Home, the libraries as the user ordered
/// them (server headers when several servers are grouped; hidden libraries behind one expander row), Music, Live
/// TV, Explore, Find your next, Requests, Games, Downloads; Settings pinned at the bottom. Only tabs the shell
/// shows appear; offline adds Reconnect after the profile.
///
/// With [moreLabel], [configuredIds] stay in the main list and the remaining destinations
/// sit under More after Downloads while [showMore] is set. A page behind the collapsed
/// row lights the row itself ([currentNgRailEntryId]).
List<NgRailEntry> buildNgRailEntries({
  required List<NavigationTab> visibleTabs,
  required List<MediaLibrary> libraries,
  List<MediaLibrary> hiddenLibraries = const [],
  bool showHiddenLibraries = false,
  String Function(int count)? hiddenLibrariesLabel,
  IconData? hiddenLibrariesIcon,
  required bool groupByServer,
  required bool isOffline,
  required bool hasNowPlaying,
  required NgRailVocabulary words,
  String? librariesLabel,
  bool expanded = true,
  Set<String> collapsedServers = const {},
  List<NgRailEntry> sources = const [],
  List<NgRailEntry> publicationEntries = const [],
  String? connectorsLabel,
  String? savedPicksLabel,
  String? moreLabel,
  bool showMore = false,
  Set<String> configuredIds = const {},
  List<NgLibraryGroup> groups = const [],
}) {
  // Copy libraries of one title set show as one entry (the group, at its primary's place); the others go.
  final groupOfPrimary = {for (final group in groups) group.primary.globalKey: group};
  final folded = {
    for (final group in groups)
      for (final member in group.members)
        if (member.globalKey != group.primary.globalKey) member.globalKey,
  };
  NgRailEntry libraryEntry(MediaLibrary lib) {
    final group = groupOfPrimary[lib.globalKey];
    return group == null ? _library(lib, words) : _group(group, words);
  }

  final byId = {for (final tab in visibleTabs) tab.id: tab};
  final visible = byId.keys.toSet();
  NgRailEntry tab(NavigationTabId id, {bool bottom = false}) => NgRailEntry(
    id: 'tab:${id.name}',
    action: NgRailAction.tab,
    label: byId[id]!.getLabel(),
    // The S2 board draws Settings as a rayed gear (a ring with eight spokes), not the toothed cog.
    icon: id == NavigationTabId.settings ? Symbols.settings_rounded : byId[id]!.icon,
    tab: id,
    bottom: bottom,
  );

  final entries = <NgRailEntry>[
    // Owner first (S1 5.1): from Home it is Up, Up.
    NgRailEntry(id: 'profile', action: NgRailAction.profile, label: words.profileLabel, icon: words.profileIcon),
    if (isOffline)
      NgRailEntry(id: 'reconnect', action: NgRailAction.reconnect, label: words.reconnect, icon: words.reconnectIcon),
    if (visible.contains(NavigationTabId.search)) tab(NavigationTabId.search),
    if (visible.contains(NavigationTabId.discover)) tab(NavigationTabId.discover),
    if (hasNowPlaying)
      NgRailEntry(
        id: 'now-playing',
        action: NgRailAction.nowPlaying,
        label: words.nowPlaying,
        icon: words.nowPlayingIcon,
      ),
  ];

  if (visible.contains(NavigationTabId.libraries)) {
    if (librariesLabel != null) {
      entries.add(
        NgRailEntry(
          id: 'libraries',
          action: NgRailAction.librariesHeader,
          label: librariesLabel,
          icon: expanded ? Symbols.expand_more_rounded : Symbols.chevron_right_rounded,
        ),
      );
    }
    if (expanded) {
      final serverIds = {for (final lib in libraries) lib.serverId ?? ''};
      if (groupByServer && serverIds.length > 1) {
        final grouped = groupLibrariesByFirstAppearance(libraries);
        for (final serverKey in grouped.serverOrder) {
          final bucket = grouped.byServer[serverKey]!;
          if (serverKey.isNotEmpty) {
            entries.add(
              NgRailEntry(
                id: 'server:$serverKey',
                action: NgRailAction.serverHeader,
                label: bucket.first.serverName ?? serverKey,
                icon: collapsedServers.contains(serverKey)
                    ? Symbols.chevron_right_rounded
                    : Symbols.expand_more_rounded,
              ),
            );
          }
          if (collapsedServers.contains(serverKey)) continue;
          entries.addAll(bucket.where((lib) => !folded.contains(lib.globalKey)).map(libraryEntry));
        }
      } else {
        entries.addAll(libraries.where((lib) => !folded.contains(lib.globalKey)).map(libraryEntry));
      }
      if (moreLabel == null) entries.addAll(sources);
      // Hidden libraries stay reachable (parity 2.07): one expander row, the libraries under it when open.
      if (hiddenLibraries.isNotEmpty && hiddenLibrariesLabel != null) {
        entries.add(
          NgRailEntry(
            id: 'hidden-libraries',
            action: NgRailAction.hiddenLibraries,
            label: hiddenLibrariesLabel(hiddenLibraries.length),
            icon: hiddenLibrariesIcon,
          ),
        );
        if (showHiddenLibraries) entries.addAll(hiddenLibraries.map((lib) => _library(lib, words)));
      }
    }
  }
  final online = !isOffline;
  final savedPicks = online && visible.contains(NavigationTabId.discover) && savedPicksLabel != null
      ? NgRailEntry(
          id: 'saved-picks',
          action: NgRailAction.savedPicks,
          label: savedPicksLabel,
          icon: Symbols.bookmarks_rounded,
        )
      : null;
  final connectors = connectorsLabel == null
      ? null
      : NgRailEntry(
          id: 'connectors',
          action: NgRailAction.connectors,
          label: connectorsLabel,
          icon: Symbols.grid_view_rounded,
        );
  final hasLibraries = visible.contains(NavigationTabId.libraries);
  // What the More row holds, most used first.
  final secondary = moreLabel == null
      ? const <NgRailEntry>[]
      : [
          if (hasLibraries) ...sources,
          if (hasLibraries) ...publicationEntries,
          ?savedPicks,
          if (visible.contains(NavigationTabId.games)) tab(NavigationTabId.games),
          ?connectors,
        ];
  final more = secondary.where((entry) => !configuredIds.contains(entry.id));
  entries.addAll([
    if (online && (expanded || librariesLabel == null || !visible.contains(NavigationTabId.libraries)))
      NgRailEntry(id: 'music', action: NgRailAction.music, label: words.music, icon: words.musicIcon),
    if (visible.contains(NavigationTabId.liveTv)) tab(NavigationTabId.liveTv),
    if (visible.contains(NavigationTabId.explore)) tab(NavigationTabId.explore),
    if (online && visible.contains(NavigationTabId.discover))
      NgRailEntry(id: 'find-next', action: NgRailAction.findNext, label: words.findNext, icon: words.findNextIcon),
    if (moreLabel == null) ?savedPicks,
    if (visible.contains(NavigationTabId.requests)) tab(NavigationTabId.requests),
    if (moreLabel == null) ...[
      ?connectors,
      if (visible.contains(NavigationTabId.games)) tab(NavigationTabId.games),
      if (hasLibraries) ...publicationEntries,
    ],
    ...secondary.where((entry) => configuredIds.contains(entry.id)),
    if (visible.contains(NavigationTabId.downloads)) tab(NavigationTabId.downloads),
    if (moreLabel != null && more.isNotEmpty) ...[
      NgRailEntry(
        id: 'more',
        action: NgRailAction.more,
        label: moreLabel,
        icon: showMore ? Symbols.expand_more_rounded : Symbols.more_horiz_rounded,
      ),
      if (showMore) ...more,
    ],
    if (visible.contains(NavigationTabId.settings)) tab(NavigationTabId.settings, bottom: true),
  ]);
  return qualifyDuplicateRailLabels(
    entries,
    libraries: [...libraries, ...hiddenLibraries],
    groups: groups,
    typeOf: words.libraryType,
  );
}

/// Two rail entries with one name (two libraries called Music, or a library called Music beside the Music page) get a
/// qualifier: the server's name when the libraries live on different servers (as Keith's library picker shows it),
/// else the section type; a library that shares its name with a page entry gets its server's name. Entries whose
/// name is unique are left alone.
List<NgRailEntry> qualifyDuplicateRailLabels(
  List<NgRailEntry> entries, {
  required List<MediaLibrary> libraries,
  List<NgLibraryGroup> groups = const [],
  String Function(MediaLibrary library)? typeOf,
}) {
  String norm(String label) => label.trim().toLowerCase();
  final byKey = {for (final lib in libraries) lib.globalKey: lib, for (final g in groups) g.key: g.primary};
  final counts = <String, List<NgRailEntry>>{};
  for (final e in entries) {
    if (e.action == NgRailAction.serverHeader || e.action == NgRailAction.profile) continue;
    (counts[norm(e.label)] ??= []).add(e);
  }
  final relabel = <String, String>{};
  for (final dupes in counts.values) {
    if (dupes.length < 2) continue;
    final libs = [
      for (final e in dupes)
        if (byKey[e.libraryKey] != null) byKey[e.libraryKey]!,
    ];
    final servers = {for (final lib in libs) lib.serverName ?? lib.serverId ?? ''};
    for (final e in dupes) {
      final lib = byKey[e.libraryKey];
      if (lib == null) continue;
      final server = (lib.serverName ?? '').trim();
      // Different servers, or a page entry with the same name: the server. One server: the section type.
      final byServer = servers.length > 1 || libs.length < dupes.length;
      final qualifier = byServer && server.isNotEmpty ? server : (typeOf?.call(lib) ?? lib.kind.name);
      if (norm(qualifier) != norm(e.label)) relabel[e.id] = '${e.label} · $qualifier';
    }
  }
  if (relabel.isEmpty) return entries;
  return [
    for (final e in entries)
      relabel.containsKey(e.id)
          ? NgRailEntry(
              id: e.id,
              action: e.action,
              label: relabel[e.id]!,
              icon: e.icon,
              tab: e.tab,
              libraryKey: e.libraryKey,
              bottom: e.bottom,
            )
          : e,
  ];
}

NgRailEntry _library(MediaLibrary lib, NgRailVocabulary words) => NgRailEntry(
  id: 'library:${lib.globalKey.replaceAll('/', '_')}',
  action: NgRailAction.library,
  label: lib.title,
  icon: words.libraryIcon(lib),
  tab: NavigationTabId.libraries,
  libraryKey: lib.globalKey,
);

/// The rail entry of a merged group: one row for Movies, Movies4k and Movies3D, opening the group.
NgRailEntry _group(NgLibraryGroup group, NgRailVocabulary words) => NgRailEntry(
  id: 'library:${group.key.replaceAll('/', '_')}',
  action: NgRailAction.library,
  label: group.title,
  icon: words.libraryIcon(group.primary),
  tab: NavigationTabId.libraries,
  libraryKey: group.key,
);

/// The entry that marks the current page: the selected library on the Libraries tab, else the tab's entry.
String? currentNgRailEntryId(
  List<NgRailEntry> entries, {
  required NavigationTabId tab,
  String? libraryKey,
  String? Function(String libraryKey)? groupKeyOf,
}) {
  // A page behind the collapsed More row lights that row, as a library lights the collapsed Libraries header.
  final behindMore =
      tab == NavigationTabId.games ||
      (tab == NavigationTabId.libraries && (libraryKey?.startsWith('source:') ?? false));
  if (behindMore && entries.any((e) => e.action == NgRailAction.more)) {
    for (final entry in entries) {
      final own = tab == NavigationTabId.libraries
          ? entry.action == NgRailAction.library && entry.libraryKey == libraryKey
          : entry.action == NgRailAction.tab && entry.tab == tab;
      if (own) return entry.id;
    }
    return 'more';
  }
  if (tab == NavigationTabId.libraries) {
    for (final entry in entries) {
      if (entry.action == NgRailAction.library && entry.libraryKey == libraryKey) return entry.id;
    }
    if (!entries.any((e) => e.action == NgRailAction.library) &&
        entries.any((e) => e.action == NgRailAction.librariesHeader)) {
      return 'libraries';
    }
    // A single library of a merged group (opened from its long-press menu) lights the group's entry.
    final groupKey = libraryKey == null ? null : groupKeyOf?.call(libraryKey);
    if (groupKey != null) {
      for (final entry in entries) {
        if (entry.action == NgRailAction.library && entry.libraryKey == groupKey) return entry.id;
      }
    }
  }
  for (final entry in entries) {
    if (entry.action == NgRailAction.tab && entry.tab == tab) return entry.id;
  }
  return null;
}
