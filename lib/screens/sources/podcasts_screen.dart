import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../../i18n/locale_preferences.dart';
import '../../navigation/ui_hooks.dart';
import '../../sources/podcast_library.dart';
import '../../sources/podcast_metadata.dart';
import '../../sources/offline_readiness.dart';
import '../../sources/publication_library.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../sources/source_playback.dart';
import '../../utils/dialogs.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../focus/focusable_button.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/music/mini_player.dart';
import 'add_source_screen.dart';
import 'podcast_actions.dart';
import 'podcast_settings_screen.dart';
import 'podcast_sync_screen.dart';
import 'podcast_discover_screen.dart';
import 'source_detail_screen.dart';
import 'source_player_screen.dart';
import 'source_widgets.dart';
import 'source_video_navigation.dart';
import 'sources_screen.dart';

String podcastPublicationStatusLabel(PublicationStatus status) => switch (status) {
  PublicationStatus.all => t.libraries.all,
  PublicationStatus.unstarted => t.audiobook.statusNew,
  PublicationStatus.inProgress => t.audiobook.statusProgress,
  PublicationStatus.finished => t.audiobook.statusFinished,
};

String podcastEmptyStateMessage({required bool hasQuery}) => hasQuery ? t.podcasts.noResults : t.podcasts.empty;

class PodcastsScreen extends StatefulWidget {
  const PodcastsScreen({
    super.key,
    this.sourceId,
    this.parentId,
    this.title,
    this.allEpisodes = false,
    this.embedded = false,
  });
  final String? sourceId, parentId, title;

  /// Every episode of every show as one list (the TV page's "Show more episodes").
  final bool allEpisodes;
  final bool embedded;
  @override
  State<PodcastsScreen> createState() => _PodcastsScreenState();
}

class _PodcastsScreenState extends State<PodcastsScreen> {
  final _search = TextEditingController();
  SourceController? _sources;
  int? _epoch;
  int _automationRevision = -1;
  List<SourceEntry> _episodes = const [];
  Map<String, PublicationProgress> _progress = {};
  Set<String> _offline = {}, _actions = {};

  /// TV page: the started episodes, last played first, and one entry per show whose cover stands for the show.
  List<SourceEntry> _continuing = const [];
  final _showArt = <String, SourceEntry>{};

  /// The shows' own titles, for a feed that was added without a name; and the new feeds that were read here.
  final _showTitles = <String, String>{};
  final _readFeeds = <String>{};
  final _indexedServers = <(String, String, String)>{};

  static (String, String, String) _serverKey(FileSource source) => (source.id, source.endpoint, source.root);

  Iterable<FileSource> _servers(SourceController sources) =>
      sources.sources.where((source) => source.kind == FileSourceKind.audiobookshelf);
  bool _reading = false;
  bool _loading = true, _shows = false, _oldest = false, _offlineOnly = false;
  PublicationStatus _status = PublicationStatus.all;
  Object? _error;
  int _request = 0, _limit = 200;
  bool _more = false;
  Timer? _searchTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final sources = context.watch<SourceController>();
    if (!identical(sources, _sources) || _epoch != sources.generation) {
      _sources = sources;
      _epoch = sources.generation;
      _automationRevision = -1;
      _request++;
      _searchTimer?.cancel();
      _episodes = const [];
      _progress = {};
      _offline = {};
      _actions = {};
      _continuing = const [];
      _showArt.clear();
      _showTitles.clear();
      _readFeeds.clear();
      _indexedServers.clear();
      _reading = false;
      _search.clear();
      _status = PublicationStatus.all;
      _shows = false;
      _offlineOnly = false;
      _oldest = false;
      _limit = 200;
      _more = false;
      _error = null;
      _loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(refresh: widget.sourceId != null));
    } else if (!sources.loading &&
        !_loading &&
        (_automationRevision != sources.podcastAutomation.revision ||
            _isRoot && _servers(sources).any((source) => !_indexedServers.contains(_serverKey(source))))) {
      _automationRevision = sources.podcastAutomation.revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _load();
        }
      });
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (!mounted) {
      return;
    }
    final sources = _sources!, epoch = sources.generation, request = ++_request;
    final status = _status, offlineOnly = _offlineOnly, oldest = _oldest, query = _search.text.trim();
    Object? refreshError;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await sources.ready;
      sources.requireSession(epoch);
      if (!mounted || request != _request) return;
      final profile = sources.profileId!;
      var refreshedSources = false;
      if (refresh && widget.sourceId != null) {
        final source = sources.sources.where((s) => s.id == widget.sourceId).firstOrNull;
        if (source != null) {
          try {
            if (source.kind == FileSourceKind.podcastRss) {
              await sources.browse(source.id);
            }
            await sources.browse(source.id, parent: widget.parentId);
          } catch (error) {
            refreshError = error;
          }
        }
      } else if (_isRoot || refresh) {
        final library = PodcastLibrary(sources);
        final servers = _servers(
          sources,
        ).where((source) => refresh || !_indexedServers.contains(_serverKey(source))).toList();
        _indexedServers.addAll(servers.map(_serverKey));
        refreshedSources = refresh || servers.isNotEmpty;
        final feedFailures = refresh ? await library.refreshFeeds() : 0;
        final serverFailures = servers.isEmpty ? 0 : await library.refreshServers(servers);
        sources.requireSession(epoch);
        if (mounted && request == _request && feedFailures + serverFailures > 0) {
          showSnackBar(context, t.podcasts.refreshPartial);
        }
      }
      sources.requireSession(epoch);
      if (mounted && request != _request && refreshedSources) {
        unawaited(_load());
        return;
      }
      final automationRevision = sources.podcastAutomation.revision;
      final entries = <SourceEntry>[];
      final latest = <String, PublicationProgress>{};
      final offline = <String>{};
      final records = await sources.repository.downloads(profile);
      var offset = 0;
      // Apply status/offline filters before taking the display page. A rare
      // unfinished episode must not disappear behind 200 finished episodes.
      while (entries.length <= _limit && offset < 10000) {
        sources.requireSession(epoch);
        if (!mounted || request != _request) {
          return;
        }
        final batch = await sources.repository.podcastEntries(
          profile,
          limit: 200,
          offset: offset,
          source: widget.sourceId,
          parent: widget.parentId,
          query: query,
          oldestFirst: oldest,
        );
        if (batch.isEmpty) {
          break;
        }
        offset += batch.length;
        final progress = await sources.repository.progressForEntries(profile, batch.map((e) => e.key));
        final downloads = await sources.downloads.verifiedFiles(profile, batch, records: records);
        final seeds = {for (final entry in batch) entry.key: PodcastLibrary.seed(entry).key};
        for (final value in progress) {
          if (value.key != seeds[value.entryKey]) {
            continue;
          }
          if ((latest[value.entryKey]?.updatedAt ?? -1) < value.updatedAt) {
            latest[value.entryKey] = value;
          }
        }
        for (final entry in batch) {
          final downloaded = PublicationOfflineReadiness.evaluate(entry, downloads).isReady;
          if (downloaded) {
            offline.add(entry.key);
          }
          if ((entry.unavailable && !downloaded) || (offlineOnly && !downloaded)) {
            continue;
          }
          final progress = latest[entry.key];
          final started = (progress?.positionMs ?? 0) > 0 || (progress?.fraction ?? 0) > 0;
          final matches = switch (status) {
            PublicationStatus.all => true,
            PublicationStatus.unstarted => progress?.finished != true && !started,
            PublicationStatus.inProgress => progress?.finished != true && started,
            PublicationStatus.finished => progress?.finished == true,
          };
          if (matches) {
            entries.add(entry);
          }
        }
        if (batch.length < 200) {
          break;
        }
      }
      var continuing = const <SourceEntry>[];
      var unread = const <String>[];
      if (_tvRoot) {
        continuing = await _loadContinuing(sources, profile, latest, offline, records);
        unread = await _loadShowArt(sources, profile, entries);
      }
      sources.requireSession(epoch);
      if (!mounted || request != _request) {
        return;
      }
      setState(() {
        _automationRevision = automationRevision;
        _error = refreshError;
        _continuing = continuing;
        _more = entries.length > _limit;
        _episodes = entries.take(_limit).toList();
        _progress = latest;
        _offline = offline;
      });
      if (unread.isNotEmpty) unawaited(_readNew(sources, epoch, unread));
    } catch (error) {
      if (mounted && request == _request && sources.current(epoch)) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted && request == _request) {
        setState(() => _loading = false);
      }
    }
  }

  bool get _isRoot => widget.sourceId == null && !widget.allEpisodes;

  bool get _tvRoot => _isRoot && UiHooks.tvScreens?.podcasts != null;

  bool _showSetup(SourceController sources) =>
      _isRoot && !sources.blocked && (_shows || sources.sources.every((source) => !_isPodcastSource(source)));

  static bool _isPodcastSource(FileSource source) =>
      source.kind == FileSourceKind.podcastRss || source.kind == FileSourceKind.audiobookshelf;

  /// The started episodes, however old: the list above holds only the newest. Adds what it finds to [latest] and
  /// [offline].
  Future<List<SourceEntry>> _loadContinuing(
    SourceController sources,
    String profile,
    Map<String, PublicationProgress> latest,
    Set<String> offline,
    List<Map<String, dynamic>> records,
  ) async {
    final started = await sources.repository.podcastEntries(
      profile,
      limit: 20,
      inProgressOnly: true,
      recentlyPlayedFirst: true,
    );
    if (started.isEmpty) return const [];
    final keys = {for (final entry in started) entry.key: PodcastLibrary.seed(entry).key};
    for (final value in await sources.repository.progressForEntries(profile, keys.keys)) {
      if (value.key == keys[value.entryKey] && (latest[value.entryKey]?.updatedAt ?? -1) < value.updatedAt) {
        latest[value.entryKey] = value;
      }
    }
    final files = await sources.downloads.verifiedFiles(profile, started, records: records);
    offline.addAll([
      for (final entry in started)
        if (PublicationOfflineReadiness.evaluate(entry, files).isReady) entry.key,
    ]);
    return [
      for (final entry in started)
        if (!entry.unavailable || offline.contains(entry.key)) entry,
    ];
  }

  /// A show has no picture of its own in the source list: its folder entry has one once the feed was read, and any
  /// episode does otherwise. Returns the feeds that were added and never read.
  Future<List<String>> _loadShowArt(SourceController sources, String profile, List<SourceEntry> episodes) async {
    final shows = [
      for (final source in sources.sources)
        if (source.kind == FileSourceKind.podcastRss && !_showArt.containsKey(source.id)) source.id,
    ];
    if (shows.isEmpty) return const [];
    final folders = await sources.repository.entriesByKeys(profile, [
      for (final id in shows) sourceKey(id, 'podcast:episodes'),
    ]);
    for (final folder in folders) {
      _showTitles[folder.sourceId] = folder.title;
    }
    for (final entry in [...folders, ...episodes]) {
      if (entry.coverId != null && shows.contains(entry.sourceId)) _showArt.putIfAbsent(entry.sourceId, () => entry);
    }
    final unread = <String>[];
    for (final id in shows) {
      final newest = (await sources.repository.podcastEntries(profile, source: id, limit: 1)).firstOrNull;
      if (newest == null) {
        unread.add(id);
      } else if (newest.coverId != null) {
        _showArt.putIfAbsent(id, () => newest);
      }
    }
    return unread.where(_readFeeds.add).toList();
  }

  Future<void> _route(Widget screen, {bool refresh = false}) async {
    final sources = _sources!, epoch = sources.generation;
    await Navigator.push(
      context,
      MaterialPageRoute(
        settings: screen is SourcePlayerScreen ? const RouteSettings(name: 'source-player') : null,
        builder: (_) => screen,
      ),
    );
    if (mounted && sources.current(epoch)) {
      await _load(refresh: refresh);
    }
  }

  Future<void> _play(SourceEntry entry) async {
    final sources = _sources!, epoch = sources.generation;
    var current = entry;
    try {
      current = await sources.hydrate(entry);
    } catch (_) {
      /* best-effort: Cached offline episode. */
    }
    sources.requireSession(epoch);
    if (!mounted) {
      return;
    }
    final video = current.files.where((file) => file.kind == SourceItemKind.video && !file.sampleOnly).toList();
    if (current.audio.isEmpty && video.isNotEmpty) {
      await openSourceVideo(context, current, video);
      if (mounted && sources.current(epoch)) await _load();
      return;
    }
    if (current.audio.isEmpty) throw const SourceException(SourceFailure.unsupported);
    await context.read<SourcePlayback>().start(current, current.audio);
    sources.requireSession(epoch);
    if (mounted) {
      await _route(const SourcePlayerScreen());
    }
  }

  Future<void> _episodeAction(SourceEntry entry, String action) async {
    if (_actions.contains(entry.key)) {
      return;
    }
    final sources = _sources!, epoch = sources.generation;
    setState(() => _actions.add(entry.key));
    try {
      if (action == 'play') {
        await _play(entry);
      } else if (action == 'download') {
        for (final file in entry.files.where((file) => !file.sampleOnly)) {
          sources.requireSession(epoch);
          await sources.content(entry, file);
        }
      } else if (action == 'finished') {
        final playback = context.read<SourcePlayback>();
        if (playback.entry?.key == entry.key) {
          await playback.stop();
        }
        sources.requireSession(epoch);
        await PodcastLibrary(sources).markFinished(entry, _progress[entry.key]?.finished != true);
      } else {
        await _route(SourceDetailScreen(entry: entry));
      }
    } finally {
      if (mounted && sources.current(epoch)) {
        setState(() => _actions.remove(entry.key));
        await _load();
      }
    }
  }

  Future<void> _disconnect(FileSource source) async {
    final sources = _sources!, epoch = sources.generation;
    if (!await showConfirmDialog(
      context,
      title: t.fileSources.removeSource,
      message: t.fileSources.disconnectMessage,
      confirmText: t.common.disconnect,
    )) {
      return;
    }
    sources.requireSession(epoch);
    await sources.remove(source);
    if (mounted && sources.current(epoch)) {
      await _load();
    }
  }

  /// A feed added elsewhere has no episodes until it is read once.
  Future<void> _readNew(SourceController sources, int epoch, List<String> feeds) async {
    setState(() => _reading = true);
    for (final id in feeds) {
      try {
        await sources.browse(id);
        await sources.browse(id, parent: 'podcast:episodes');
      } on Object {
        // Opening the show, or Refresh, says what is wrong with it.
      }
      if (!mounted || !sources.current(epoch)) return;
    }
    setState(() => _reading = false);
    await _load();
  }

  String _showName(FileSource source) {
    final title = _showTitles[source.id] ?? '';
    return source.name == sourceKindName(source.kind) && title.isNotEmpty ? title : source.name;
  }

  void _filter(VoidCallback change) {
    setState(() {
      change();
      _limit = 200;
    });
    _load();
  }

  Future<void> _option(String action) async {
    if (action == 'sync') {
      await _route(const PodcastSyncScreen());
    } else if (action == 'automation') {
      await _route(const PodcastSettingsScreen());
    } else if (action == 'discover') {
      await _route(const PodcastDiscoverScreen(), refresh: true);
    } else if (action == 'feed') {
      await _route(const AddSourceScreen(initialKind: FileSourceKind.podcastRss), refresh: true);
    } else if (action == 'server') {
      await _route(const AddSourceScreen(initialKind: FileSourceKind.audiobookshelf));
    } else if (action == 'import') {
      await importPodcastOpml(context);
      if (mounted) {
        await _load(refresh: true);
      }
    } else {
      await exportPodcastOpml(context);
    }
  }

  TvPodcastCard _tvEpisode(SourceEntry entry, {String shelf = '', bool withShow = true}) {
    final progress = _progress[entry.key];
    final busy = _actions.contains(entry.key), date = podcastPublishedAt(entry);
    final duration = entry.files.firstOrNull?.durationMs ?? 0;
    final started = progress?.finished != true && (progress?.positionMs ?? 0) > 0;
    void act(String action) => sourceAction(context, () => _episodeAction(entry, action));
    final locale = LocalePreferences.formattingLocaleName;
    return TvPodcastCard(
      id: '$shelf:${entry.key}',
      title: entry.title,
      subtitle: [
        if (withShow) entry.series,
        if (date != null)
          (date.year == DateTime.now().year ? DateFormat.MMMd(locale) : DateFormat.yMMMd(locale)).format(date),
        if (_offline.contains(entry.key)) t.fileSources.offline,
        if (progress?.finished == true) t.fileSources.finished,
        if (const {'yes', 'true', 'explicit'}.contains(entry.identifiers['explicit']?.toLowerCase()))
          t.podcasts.explicit,
      ].where((value) => value.isNotEmpty).join(' · '),
      cover: SourceCover(entry: entry),
      progress: started
          ? (duration > 0 ? progress!.positionMs / duration : progress!.fraction).clamp(0, 1).toDouble()
          : null,
      durationMs: duration > 0 ? duration : null,
      leftMs: started && duration > progress!.positionMs ? duration - progress.positionMs : null,
      onTap: busy ? null : () => act('play'),
      menu: [
        TvSourcesMenuItem(label: started ? t.common.resume : t.common.play, enabled: !busy, onTap: () => act('play')),
        TvSourcesMenuItem(
          label: t.fileSources.download,
          enabled: !busy && !_offline.contains(entry.key),
          onTap: () => act('download'),
        ),
        TvSourcesMenuItem(
          label: progress?.finished == true ? t.fileSources.markUnfinished : t.fileSources.markFinished,
          enabled: !busy,
          onTap: () => act('finished'),
        ),
        TvSourcesMenuItem(label: t.podcasts.inLibrary, onTap: () => act('details')),
      ],
    );
  }

  TvPodcastCard _tvShow(FileSource source) {
    final art = _showArt[source.id];
    return TvPodcastCard(
      id: 'show:${source.id}',
      title: _showName(source),
      cover: art == null ? null : SourceCover(entry: art),
      onTap: () => _route(PodcastsScreen(sourceId: source.id, parentId: 'podcast:episodes', title: _showName(source))),
      menu: [
        TvSourcesMenuItem(
          label: t.common.settings,
          onTap: () => sourceAction(context, () => _route(AddSourceScreen(existing: source), refresh: true)),
        ),
        TvSourcesMenuItem(
          label: t.common.disconnect,
          destructive: true,
          onTap: () => sourceAction(context, () => _disconnect(source)),
        ),
      ],
    );
  }

  /// The page for [UiHooks.tvScreens]: shelves at first, one list of episodes as soon as a filter, another order or
  /// a search narrows it (and for one show or all episodes).
  TvPodcasts _tvPage({
    required List<SourceEntry> visible,
    required List<FileSource> shows,
    required List<FileSource> servers,
    required bool showSetup,
  }) {
    const shelfLength = 20;
    final root = _tvRoot;
    final query = _search.text.trim();
    final narrowed = _status != PublicationStatus.all || _offlineOnly || _oldest || query.isNotEmpty;
    final shelves = root && !_shows && !narrowed;
    void run(String action) => sourceAction(context, () => _option(action));
    final filters = [
      for (final value in PublicationStatus.values)
        TvSourcesKind(
          label: podcastPublicationStatusLabel(value),
          selected: _status == value,
          onTap: () => _filter(() => _status = value),
        ),
      TvSourcesKind(
        label: t.fileSources.offline,
        selected: _offlineOnly,
        onTap: () => _filter(() => _offlineOnly = !_offlineOnly),
      ),
      TvSourcesKind(
        label: _oldest ? t.podcasts.oldest : t.podcasts.newest,
        selected: _oldest,
        onTap: () => _filter(() => _oldest = !_oldest),
      ),
    ];
    return TvPodcasts(
      title: widget.title ?? t.podcasts.title,
      loading: _loading || _reading,
      error: _error == null ? null : sourceFailureText(_error!),
      tabs: [
        if (root) ...[
          TvSourcesKind(label: t.podcasts.episodes, selected: !_shows, onTap: () => setState(() => _shows = false)),
          TvSourcesKind(label: t.podcasts.shows, selected: _shows, onTap: () => setState(() => _shows = true)),
        ],
      ],
      actions: [if (root) TvSourcesAction(label: t.podcasts.discover, glyph: 'compass', onTap: () => run('discover'))],
      setup: [
        if (showSetup) ...[
          TvSourcesAction(label: t.podcasts.addFeed, glyph: 'plus', onTap: () => run('feed')),
          TvSourcesAction(
            label: sourceKindName(FileSourceKind.audiobookshelf),
            glyph: 'server',
            onTap: () => run('server'),
          ),
          TvSourcesAction(label: t.podcasts.importOpml, glyph: 'file', onTap: () => run('import')),
        ],
      ],
      setupHint: showSetup && !narrowed && !context.read<SourceController>().sources.any(_isPodcastSource)
          ? t.podcasts.addFeedHelp
          : null,
      filters: shelves || _shows ? const [] : filters,
      menu: [
        TvSourcesMenuGroup(
          items: [
            TvSourcesMenuItem(
              label: t.fileSources.refresh,
              enabled: !_loading,
              onTap: () => unawaited(_load(refresh: true)),
            ),
          ],
        ),
        if (shelves)
          TvSourcesMenuGroup(
            header: t.libraries.filters,
            items: [
              for (final filter in filters)
                if (filter.label != t.podcasts.newest)
                  TvSourcesMenuItem(label: filter.label, selected: filter.selected, onTap: filter.onTap),
              TvSourcesMenuItem(label: t.podcasts.oldest, onTap: () => _filter(() => _oldest = true)),
            ],
          ),
        if (root)
          TvSourcesMenuGroup(
            items: [
              TvSourcesMenuItem(label: t.podcasts.addFeed, onTap: () => run('feed')),
              TvSourcesMenuItem(label: 'Audiobookshelf', onTap: () => run('server')),
              TvSourcesMenuItem(label: t.podcasts.syncConnect, onTap: () => run('sync')),
              TvSourcesMenuItem(label: t.podcasts.importOpml, onTap: () => run('import')),
              TvSourcesMenuItem(label: t.podcasts.exportOpml, onTap: () => run('export')),
            ],
          ),
        TvSourcesMenuGroup(
          items: [TvSourcesMenuItem(label: t.common.settings, onTap: () => run('automation'))],
        ),
      ],
      optionsLabel: t.common.options,
      query: query,
      searchLabel: t.common.search,
      onSearch: (text) => _filter(() => _search.text = text),
      shelves: [
        if (shelves) ...[
          if (_continuing.isNotEmpty)
            TvPodcastShelf(
              id: 'continue',
              title: t.fileSources.continueListening,
              cards: [for (final entry in _continuing) _tvEpisode(entry, shelf: 'continue')],
            ),
          if (visible.isNotEmpty)
            TvPodcastShelf(
              id: 'new',
              title: t.ng.s3c.sources.newEpisodes,
              cards: [for (final entry in visible.take(shelfLength)) _tvEpisode(entry, shelf: 'new')],
              moreLabel: t.podcasts.viewAll,
              onMore: visible.length <= shelfLength && !_more
                  ? null
                  : () => _route(PodcastsScreen(allEpisodes: true, title: t.podcasts.episodes)),
            ),
          if (shows.isNotEmpty)
            TvPodcastShelf(
              id: 'shows',
              title: t.podcasts.shows,
              cards: [for (final source in shows.take(shelfLength)) _tvShow(source)],
              moreLabel: t.podcasts.shows,
              onMore: shows.length <= shelfLength ? null : () => setState(() => _shows = true),
            ),
        ],
      ],
      shows: [
        if (root && _shows)
          for (final source in shows) _tvShow(source),
      ],
      episodes: [
        if (!shelves && !_shows)
          for (final entry in visible) _tvEpisode(entry, withShow: widget.sourceId == null),
      ],
      servers: [
        if (root && _shows)
          for (final server in servers)
            TvSourcesRow(
              title: server.name,
              subtitle: 'Audiobookshelf',
              glyph: TvSourcesGlyph.source,
              chevron: true,
              onTap: () => _route(SourcesScreen(source: server)),
            ),
      ],
      serversHint: t.podcasts.serverHelp,
      emptyText: podcastEmptyStateMessage(hasQuery: _shows ? query.isNotEmpty : narrowed),
      showEmpty:
          (!showSetup || narrowed) &&
          !_loading &&
          (_shows ? shows.isEmpty : visible.isEmpty && (!shelves || (_continuing.isEmpty && shows.isEmpty))),
      loadMoreLabel: t.podcasts.viewAll,
      onLoadMore: !shelves && !_shows && _more && _limit < 10000 && !_loading
          ? () {
              _limit = (_limit + 200).clamp(200, 10000);
              _load();
            }
          : null,
    );
  }

  @override
  void dispose() {
    _request++;
    _searchTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sources = context.watch<SourceController>();
    final query = _search.text.trim().toLowerCase();
    final narrowed = _status != PublicationStatus.all || _offlineOnly || _oldest || query.isNotEmpty;
    final visible = organizePublications(
      _episodes
          .where(
            (entry) =>
                (!entry.unavailable || _offline.contains(entry.key)) &&
                (!_offlineOnly || _offline.contains(entry.key)) &&
                '${entry.title} ${entry.series} ${entry.author} ${entry.description}'.toLowerCase().contains(query),
          )
          .toList(),
      _progress.values.toList(),
      status: _status,
    );
    visible.sort((a, b) {
      final time = (podcastPublishedAt(a)?.millisecondsSinceEpoch ?? 0).compareTo(
        podcastPublishedAt(b)?.millisecondsSinceEpoch ?? 0,
      );
      return time == 0
          ? a.key.compareTo(b.key)
          : _oldest
          ? time
          : -time;
    });
    final shows =
        sources.sources
            .where((s) => s.kind == FileSourceKind.podcastRss && _showName(s).toLowerCase().contains(query))
            .toList()
          ..sort((a, b) => _showName(a).toLowerCase().compareTo(_showName(b).toLowerCase()));
    final servers = _servers(sources).toList();
    final showSetup = _showSetup(sources);
    final hook = UiHooks.tvScreens?.podcasts;
    if (hook != null) {
      final page = hook(context, _tvPage(visible: visible, shows: shows, servers: servers, showSetup: showSetup));
      if (page != null) return page;
    }
    final root = widget.sourceId == null;
    final tv = PlatformDetector.isTVDevice();
    final resume = root && tv && !_shows && query.isEmpty
        ? visible.where((entry) {
                final progress = _progress[entry.key];
                return progress != null && !progress.finished && startedPublication(progress);
              }).firstOrNull ??
              visible.firstOrNull
        : null;
    return FocusedScrollScaffold(
      automaticallyImplyLeading: !widget.embedded,
      title: Text(widget.title ?? t.podcasts.title),
      focusableAppBarActions: true,
      actions: [
        IconButton(
          tooltip: t.fileSources.refresh,
          onPressed: _loading ? null : () => _load(refresh: true),
          icon: const AppIcon(Symbols.refresh_rounded),
        ),
        AppMenuButton<String>(
          tooltip: t.common.options,
          icon: const AppIcon(Symbols.more_vert_rounded),
          adaptiveSheet: true,
          entriesBuilder: (_) => [
            AppMenuItem(value: 'sync', label: t.podcasts.syncConnect, icon: Symbols.sync_rounded),
            AppMenuItem(value: 'automation', label: t.common.settings, icon: Symbols.settings_rounded),
            AppMenuItem(value: 'discover', label: t.podcasts.discover, icon: Symbols.search_rounded),
            AppMenuItem(value: 'feed', label: t.podcasts.addFeed, icon: Symbols.rss_feed_rounded),
            AppMenuItem(value: 'server', label: 'Audiobookshelf', icon: Symbols.dns_rounded),
            AppMenuItem(value: 'import', label: t.podcasts.importOpml, icon: Symbols.file_open_rounded),
            AppMenuItem(value: 'export', label: t.podcasts.exportOpml, icon: Symbols.ios_share_rounded),
          ],
          onSelected: (action) => sourceAction(context, () => _option(action)),
        ),
      ],
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(24),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (root)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(t.podcasts.episodes),
                        selected: !_shows,
                        onSelected: (_) => setState(() => _shows = false),
                      ),
                      ChoiceChip(
                        label: Text(t.podcasts.shows),
                        selected: _shows,
                        onSelected: (_) => setState(() => _shows = true),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _route(const PodcastDiscoverScreen(), refresh: true),
                        icon: const AppIcon(Symbols.search_rounded),
                        label: Text(t.podcasts.discover),
                      ),
                    ],
                  ),
                if (showSetup) ...[
                  const SizedBox(height: 16),
                  SourceTile(
                    title: t.podcasts.addFeed,
                    subtitle: t.podcasts.addFeedHelp,
                    icon: Symbols.rss_feed_rounded,
                    onTap: () => sourceAction(context, () => _option('feed')),
                  ),
                  SourceTile(
                    title: sourceKindName(FileSourceKind.audiobookshelf),
                    subtitle: t.connectorBrowser.audiobookshelf,
                    icon: Symbols.dns_rounded,
                    onTap: () => sourceAction(context, () => _option('server')),
                  ),
                  SourceTile(
                    title: t.podcasts.importOpml,
                    icon: Symbols.file_open_rounded,
                    onTap: () => sourceAction(context, () => _option('import')),
                  ),
                ],
                if (resume != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FocusableButton(
                        autofocus: true,
                        onPressed: () => sourceAction(context, () => _episodeAction(resume, 'play')),
                        child: FilledButton.icon(
                          onPressed: () => sourceAction(context, () => _episodeAction(resume, 'play')),
                          icon: const AppIcon(Symbols.play_arrow_rounded),
                          label: Text('${t.common.resume} · ${resume.displayTitle}', maxLines: 2),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                FocusableTextField(
                  controller: _search,
                  decoration: InputDecoration(labelText: t.common.search),
                  onChanged: (_) {
                    _searchTimer?.cancel();
                    _request++;
                    setState(() {
                      _limit = 200;
                      _loading = true;
                    });
                    _searchTimer = Timer(const Duration(milliseconds: 300), () => _load());
                  },
                ),
                if (!_shows || !root)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final value in PublicationStatus.values)
                          ChoiceChip(
                            label: Text(podcastPublicationStatusLabel(value)),
                            selected: _status == value,
                            onSelected: (_) {
                              setState(() {
                                _status = value;
                                _limit = 200;
                              });
                              _load();
                            },
                          ),
                        FilterChip(
                          label: Text(t.fileSources.offline),
                          selected: _offlineOnly,
                          onSelected: (value) {
                            setState(() {
                              _offlineOnly = value;
                              _limit = 200;
                            });
                            _load();
                          },
                        ),
                        ActionChip(
                          label: Text(_oldest ? t.podcasts.oldest : t.podcasts.newest),
                          onPressed: () {
                            setState(() {
                              _oldest = !_oldest;
                              _limit = 200;
                            });
                            _load();
                          },
                        ),
                      ],
                    ),
                  ),
                if (_loading) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: SourceErrorMessage(message: sourceFailureText(_error!)),
                  ),
                if (!showSetup && !_loading && (_shows ? shows.isEmpty : visible.isEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(podcastEmptyStateMessage(hasQuery: _shows ? query.isNotEmpty : narrowed)),
                  ),
                if (_shows && servers.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(t.podcasts.serverHelp),
                  for (final server in servers)
                    SourceTile(
                      title: server.name,
                      subtitle: 'Audiobookshelf',
                      onTap: () => _route(SourcesScreen(source: server)),
                    ),
                ],
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 24),
          sliver: _shows && root
              ? SliverList.builder(
                  itemCount: shows.length,
                  itemBuilder: (context, index) {
                    final source = shows[index];
                    return SourceTile(
                      title: source.name,
                      icon: Symbols.podcasts_rounded,
                      index: index,
                      count: shows.length,
                      onTap: () =>
                          _route(PodcastsScreen(sourceId: source.id, parentId: 'podcast:episodes', title: source.name)),
                      trailing: AppMenuButton<String>(
                        tooltip: t.common.options,
                        icon: const AppIcon(Symbols.more_vert_rounded),
                        adaptiveSheet: true,
                        entriesBuilder: (_) => [
                          AppMenuItem(value: 'edit', label: t.common.settings, icon: Symbols.settings_rounded),
                          AppMenuItem(value: 'remove', label: t.common.disconnect, icon: Symbols.link_off_rounded),
                        ],
                        onSelected: (action) => sourceAction(context, () async {
                          if (action == 'remove') {
                            await _disconnect(source);
                          } else {
                            await _route(AddSourceScreen(existing: source), refresh: true);
                          }
                        }),
                      ),
                    );
                  },
                )
              : SliverList.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final entry = visible[index], progress = _progress[visible[index].key];
                    final busy = _actions.contains(entry.key), date = podcastPublishedAt(entry);
                    final subtitle = [
                      entry.series,
                      if (date != null) DateFormat.yMMMd(LocalePreferences.formattingLocaleName).format(date),
                      if ((entry.files.firstOrNull?.durationMs ?? 0) > 0) sourceTime(entry.files.first.durationMs!),
                      if (_offline.contains(entry.key)) t.fileSources.offline,
                      if (progress?.finished == true) t.fileSources.finished,
                      if (const {'yes', 'true', 'explicit'}.contains(entry.identifiers['explicit']?.toLowerCase()))
                        t.podcasts.explicit,
                    ].where((value) => value.isNotEmpty).join(' · ');
                    return SourceTile(
                      title: entry.title,
                      subtitle: subtitle,
                      index: index,
                      count: visible.length,
                      leading: SizedBox.square(
                        dimension: tv ? 76 : 56,
                        child: SourceCover(entry: entry),
                      ),
                      progress: progress?.finished == true ? 1 : progress?.fraction,
                      onTap: () => tv
                          ? sourceAction(context, () => _episodeAction(entry, 'play'))
                          : _route(SourceDetailScreen(entry: entry)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!tv)
                            IconButton(
                              tooltip: t.common.play,
                              onPressed: busy ? null : () => sourceAction(context, () => _episodeAction(entry, 'play')),
                              icon: const AppIcon(Symbols.play_arrow_rounded),
                            ),
                          AppMenuButton<String>(
                            tooltip: t.common.options,
                            icon: const AppIcon(Symbols.more_vert_rounded),
                            adaptiveSheet: true,
                            entriesBuilder: (_) => [
                              AppMenuItem(
                                value: 'download',
                                label: t.fileSources.download,
                                icon: Symbols.download_rounded,
                                enabled: !busy && !_offline.contains(entry.key),
                              ),
                              AppMenuItem(
                                value: 'finished',
                                label: progress?.finished == true
                                    ? t.fileSources.markUnfinished
                                    : t.fileSources.markFinished,
                                icon: Symbols.check_circle_rounded,
                                enabled: !busy,
                              ),
                              AppMenuItem(value: 'details', label: t.podcasts.inLibrary, icon: Symbols.info_rounded),
                            ],
                            onSelected: (action) => sourceAction(context, () => _episodeAction(entry, action)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (_more && !_shows && _limit < 10000)
          SliverToBoxAdapter(
            child: Center(
              child: TextButton(
                onPressed: _loading
                    ? null
                    : () {
                        _limit = (_limit + 200).clamp(200, 10000);
                        _load();
                      },
                child: Text(t.podcasts.viewAll),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: SizedBox(height: 32 + (context.watch<MiniPlayerInsetController?>()?.overlayHeight ?? 88)),
        ),
      ],
    );
  }
}
