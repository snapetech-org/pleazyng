import '../../utils/automotive_media_profile.dart';
import '../../providers/hidden_libraries_provider.dart';
import '../../media/media_library.dart';
import '../../media/canonical_video_identity.dart';
import '../../utils/external_ids.dart';
import '../../media/canonical_library.dart';
import '../../media/ids.dart';
import '../../media/library_query.dart';
import '../../media/media_kind.dart';
import '../../media/media_backend.dart';
import '../../providers/libraries_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../widgets/media_card.dart';
import 'canonical_library_navigation.dart';

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/focusable_button.dart';
import '../../navigation/ui_hooks.dart';
import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../../i18n/presentation_formats.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../sources/offline_readiness.dart';
import '../../sources/publication_library.dart';
import '../../services/remote_streams/remote_stream_models.dart';
import '../../services/remote_streams/remote_streaming_provider.dart';
import '../../services/jellyfin_client.dart';
import '../../sources/adapters/jellyfin_publication_source.dart';
import '../../sources/source_transport.dart';
import '../../utils/dialogs.dart';
import '../../utils/apple_store_profile.dart';
import '../../utils/formatters.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/provider_mark.dart';
import '../../widgets/music/mini_player.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import 'add_source_screen.dart';
import 'source_detail_screen.dart';
import 'comic_reading_lists_screen.dart';
import '../../utils/platform_detector.dart';
import 'source_widgets.dart';
import 'open_media_screen.dart';
import '../../sources/publication_shelf.dart';
import 'source_navigation.dart';
import 'source_sync_screen.dart';
import 'podcasts_screen.dart';
import 'podcast_actions.dart';
import '../lending/public_libraries_screen.dart';
import '../remote_streams/remote_cloud_files_screen.dart';
import '../settings/remote_streaming_settings_screen.dart';

String sourceTransportLabel(FileSource source) {
  final type = sourceKindName(source.kind);
  final scheme = Uri.tryParse(source.endpoint)?.scheme.toLowerCase();
  final transport = switch (source.kind) {
    FileSourceKind.nfs =>
      source.options['rpcTls'] == 'required' ? t.sourceSetup.nfsTlsRequired : t.sourceSetup.nfsUnencrypted,
    FileSourceKind.ftp => scheme == 'ftpes' || scheme == 'ftps' ? t.sourceSetup.tlsEncrypted : t.sourceSetup.ftpPlain,
    FileSourceKind.sftp => t.sourceSetup.sshPinned,
    FileSourceKind.smb =>
      source.options['encryptSmb'] == 'true' ? t.sourceSetup.smbEncrypted : t.sourceSetup.smbUnencrypted,
    FileSourceKind.webdav ||
    FileSourceKind.opds ||
    FileSourceKind.dlna ||
    FileSourceKind.s3 ||
    FileSourceKind.audiobookshelf ||
    FileSourceKind.bookorbit ||
    FileSourceKind.komga ||
    FileSourceKind.openSubsonic ||
    FileSourceKind.podcastRss =>
      scheme == 'https'
          ? 'HTTPS'
          : scheme == 'http'
          ? t.sourceSetup.httpUnencrypted
          : t.sourceSetup.checkEndpointSecurity,
    FileSourceKind.local => null,
    FileSourceKind.googleDrive || FileSourceKind.oneDrive || FileSourceKind.dropbox => t.fileSources.signIn,
    FileSourceKind.remoteCloud => t.streaming.cloudFiles,
  };
  return transport == null ? type : '$type · $transport';
}

class SourcesScreen extends StatefulWidget {
  const SourcesScreen({
    super.key,
    this.source,
    this.folder,
    this.offlineOnly = false,
    this.shelf,
    this.title,
    this.embedded = false,
  });
  final FileSource? source;
  final SourceEntry? folder;
  final bool offlineOnly;
  final PublicationShelf? shelf;
  final Widget? title;
  final bool embedded;
  @override
  State<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<SourcesScreen> {
  List<SourceEntry> _entries = [];
  final Map<String, CanonicalLibraryCard> _canonicalCards = {};
  int _canonicalLimit = 120;
  bool _canonicalIndexing = false;
  String? _canonicalIndexedProfile;
  DateTime? _canonicalIndexedAt;
  String? _jellyfinLibrarySignature;
  String? _jellyfinIndexedProfile;
  final Set<String> _indexedJellyfinSources = {};
  bool get _mergedVideos => widget.shelf == PublicationShelf.videos && widget.source == null && !widget.offlineOnly;

  Future<void> _indexCanonicalServers(SourceController sources) async {
    if (!_mergedVideos || _canonicalIndexing || !mounted) return;
    final profile = sources.profileId, epoch = sources.generation;
    if (profile == null ||
        (_canonicalIndexedProfile == profile &&
            _canonicalIndexedAt != null &&
            DateTime.now().difference(_canonicalIndexedAt!) < const Duration(minutes: 5))) {
      return;
    }
    final hidden = context.read<HiddenLibrariesProvider>().hiddenLibraryKeys;
    final libraries = visibleMediaLibraries(
      context.read<LibrariesProvider>().libraries,
      hiddenKeys: hidden,
      hideEmpty: false,
    );
    if (libraries.isEmpty) return;
    final servers = context.read<MultiServerProvider>();
    final identity = CanonicalLibrary(sources.repository.database);
    final seriesIds = ExternalIdsLruCache();
    setState(() => _canonicalIndexing = true);
    var succeeded = true;
    try {
      for (final library in libraries) {
        if (library.serverId == null || (library.kind != MediaKind.movie && library.kind != MediaKind.show)) continue;
        final client = servers.getClientForServer(ServerId(library.serverId!));
        if (client == null) continue;
        var offset = 0;
        final scanStarted = DateTime.now().microsecondsSinceEpoch;
        final scanGeneration = CanonicalLibrary.newScanGeneration();
        var complete = false;
        String? previousPage;
        try {
          while (mounted && sources.current(epoch) && sources.profileId == profile) {
            final page = await client.fetchLibraryPagedContent(
              library.id,
              query: LibraryQuery(
                kind: library.kind == MediaKind.show ? MediaKind.episode : MediaKind.movie,
                offset: offset,
                limit: 100,
              ),
              libraryKind: library.kind,
            );
            if (!mounted || !sources.current(epoch) || sources.profileId != profile) return;
            if (page.items.isEmpty) {
              complete = offset >= page.totalCount;
              break;
            }
            final pageIdentity = page.items.map((item) => item.id).join('|');
            if (pageIdentity == previousPage) break;
            previousPage = pageIdentity;
            final aliases = <String, Set<String>>{};
            for (final item in page.items) {
              if (item.kind != MediaKind.episode || item.grandparentId == null) continue;
              final showKey = '${library.serverId}:${item.grandparentId}';
              final ids = await seriesIds.getOrLoad(showKey, () => client.fetchExternalIds(item.grandparentId!));
              if (!mounted || !sources.current(epoch) || sources.profileId != profile) return;
              aliases[item.globalKey] = canonicalVideoIdentitiesForExternalIds(
                identifiers: {
                  if (ids.imdb != null) 'imdb': ids.imdb!,
                  if (ids.tmdb != null) 'tmdb': '${ids.tmdb}',
                  if (ids.tvdb != null) 'tvdb': '${ids.tvdb}',
                },
                mediaType: 'show',
                season: item.parentIndex,
                episode: item.index,
              );
            }
            await identity.recordServerItems(
              profile,
              page.items,
              identities: aliases,
              libraryId: library.id,
              scanGeneration: scanGeneration,
            );
            offset += page.items.length;
            if (offset >= page.totalCount) {
              complete = true;
              break;
            }
          }
          if (complete && sources.current(epoch) && sources.profileId == profile) {
            await identity.reconcileServerLibrary(profile, library.serverId!, library.id, scanGeneration, scanStarted);
          } else {
            succeeded = false;
          }
        } on Object {
          succeeded = false;
        }
      }
      if (succeeded && sources.profileId == profile) {
        _canonicalIndexedProfile = profile;
        _canonicalIndexedAt = DateTime.now();
      }
    } finally {
      if (mounted) {
        setState(() => _canonicalIndexing = false);
        if (sources.current(epoch) && sources.profileId == profile) await _load(reindex: false);
      }
    }
  }

  Widget _poster(SourceEntry entry) {
    final card = _canonicalCards[entry.key];
    final count = card?.copies.length ?? 1;
    final poster = card?.serverItem == null
        ? SourcePosterCard(
            key: ValueKey(card?.id ?? entry.key),
            entry: entry,
            onTap: () => _open(entry),
            progress: _progress.where((p) => p.entryKey == entry.key && !p.finished).firstOrNull?.fraction,
          )
        : MediaCard(
            key: ValueKey(card!.id),
            item: card.serverItem!,
            onTap: () => _open(entry),
            semanticValue: t.streaming.availableCopiesCount(count: count),
          );
    if (count < 2) return poster;
    return Stack(
      children: [
        Positioned.fill(child: poster),
        PositionedDirectional(
          top: 10,
          end: 10,
          child: IgnorePointer(
            child: Tooltip(
              message: t.streaming.availableCopiesCount(count: count),
              child: Chip(avatar: const AppIcon(Symbols.layers_rounded, size: 16), label: Text('$count')),
            ),
          ),
        ),
      ],
    );
  }

  List<PublicationProgress> _progress = [];
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _offline = {};
  List<Map<String, dynamic>> _downloadJobs = const [];
  List<Map<String, dynamic>> _retiredDownloads = const [];
  bool _loading = true;
  bool _usingIndexFallback = false;
  Object? _error;
  String? _next;
  String _query = '';
  Timer? _searchTimer;
  SourceItemKind? _filter;
  int _request = 0;
  late PublicationSort _sort = _defaultSort;
  List<({String source, String publication})> _magazinePublications = const [];
  ({String source, String publication})? _magazine;

  PublicationSort get _defaultSort =>
      widget.shelf == PublicationShelf.magazines ? PublicationSort.issueDate : PublicationSort.title;
  List<PublicationSort> get _sortOptions => switch (widget.shelf) {
    PublicationShelf.ebooks || PublicationShelf.comics => const [
      PublicationSort.title,
      PublicationSort.author,
      PublicationSort.series,
      PublicationSort.recent,
    ],
    PublicationShelf.audiobooks => const [
      PublicationSort.title,
      PublicationSort.author,
      PublicationSort.narrator,
      PublicationSort.series,
      PublicationSort.recent,
    ],
    PublicationShelf.music => const [
      PublicationSort.title,
      PublicationSort.author,
      PublicationSort.series,
      PublicationSort.recent,
    ],
    PublicationShelf.magazines => const [PublicationSort.title, PublicationSort.issueDate, PublicationSort.recent],
    PublicationShelf.videos => const [PublicationSort.title, PublicationSort.recent],
    null => PublicationSort.values,
  };
  String _sortLabel(PublicationSort value) => switch ((widget.shelf, value)) {
    (PublicationShelf.music, PublicationSort.author) => t.common.mediaKind.artist,
    (PublicationShelf.music, PublicationSort.series) => t.common.mediaKind.album,
    (PublicationShelf.music, PublicationSort.recent) => t.musicTools.recent,
    (_, PublicationSort.title) => t.audiobook.sortTitle,
    (_, PublicationSort.author) => t.audiobook.sortAuthor,
    (_, PublicationSort.narrator) => t.audiobook.sortNarrator,
    (_, PublicationSort.series) => t.audiobook.sortSeries,
    (_, PublicationSort.recent) => t.audiobook.sortRecent,
    (_, PublicationSort.issueDate) => t.fileSources.issueDate,
  };
  bool get _globalShelfOrder => widget.shelf != null && widget.source == null && !_mergedVideos;
  Map<SourceItemKind?, String> get _kindFilters => widget.shelf != null
      ? const {}
      : {
          null: t.fileSources.all,
          if (!automotiveMediaOnly) SourceItemKind.ebook: t.fileSources.ebooks,
          SourceItemKind.audiobook: t.fileSources.audiobooks,
          SourceItemKind.music: t.fileSources.audio,
          if (!automotiveMediaOnly) SourceItemKind.video: t.fileSources.video,
        };
  bool get _usesBookSortLabel => widget.shelf == PublicationShelf.ebooks || widget.shelf == PublicationShelf.audiobooks;
  String get _sortMenuHeader => _usesBookSortLabel ? t.audiobook.librarySort : t.libraries.sort;
  PublicationMode? get _shelfMode => switch (widget.shelf) {
    PublicationShelf.audiobooks || PublicationShelf.music => PublicationMode.listening,
    PublicationShelf.videos => PublicationMode.watching,
    PublicationShelf.ebooks || PublicationShelf.comics || PublicationShelf.magazines => PublicationMode.reading,
    null => null,
  };
  PublicationStatus _status = PublicationStatus.all;
  String? _preferenceProfile;
  String get _browsePreference => 'publication-browse:${widget.source?.id ?? widget.shelf?.name ?? 'all'}';
  Future<void> _saveBrowsePreference() async {
    final sources = context.read<SourceController>();
    await sourceAction(context, () async {
      sources.requireSession();
      await sources.repository.savePreference(sources.profileId!, _browsePreference, {
        'sort': _sort.name,
        'status': _status.name,
      });
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final libraries = context.watch<LibrariesProvider>().libraries;
    final profile = context.watch<SourceController>().profileId ?? '';
    final signatureItems =
        libraries
            .where(
              (library) =>
                  library.backend == MediaBackend.jellyfin &&
                  const {'books', 'music'}.contains(library.collectionType?.trim().toLowerCase()) &&
                  library.serverId != null,
            )
            .map((library) => '${library.globalKey}:${library.collectionType}:${library.title}')
            .toList()
          ..sort();
    final signature = '$profile|${signatureItems.join('|')}';
    if (_jellyfinLibrarySignature != null && signature != _jellyfinLibrarySignature) {
      _jellyfinLibrarySignature = signature;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load(refresh: true));
      });
    } else {
      _jellyfinLibrarySignature = signature;
    }
  }

  Future<void> _syncJellyfinPublicationSources(
    SourceController controller,
    MultiServerProvider servers,
    String profile,
    int epoch, {
    required bool refresh,
  }) async {
    final libraries = context.read<LibrariesProvider>().libraries.where(
      (library) =>
          library.backend == MediaBackend.jellyfin &&
          const {'books', 'music'}.contains(library.collectionType?.trim().toLowerCase()) &&
          library.serverId != null,
    );
    final virtualSources = <FileSource>[];
    for (final library in libraries) {
      final serverId = ServerId(library.serverId!);
      final client = servers.getClientForServer(serverId);
      if (client != null && (client is! JellyfinClient || client.backend != MediaBackend.jellyfin)) continue;
      final id = 'jellyfin-publication-${sourceDigest(library.globalKey)}';
      final collectionType = library.collectionType!.trim().toLowerCase();
      virtualSources.add(
        FileSource(
          id: id,
          profileId: profile,
          kind: FileSourceKind.local,
          name: '${library.serverName ?? 'Jellyfin'} · ${library.title}',
          endpoint: client is JellyfinClient ? client.connection.baseUrl : '',
          root: library.id,
          options: {
            'serverId': library.serverId!,
            'collectionType': collectionType,
            'shelves': collectionType == 'books' ? 'ebooks,audiobooks,comics' : 'audiobooks',
          },
        ),
      );
    }
    await controller.replaceVirtualSources(
      virtualSources,
      createAdapter: (source) {
        final rawServerId = source.options['serverId'];
        if (rawServerId == null || rawServerId.isEmpty) throw const SourceException(SourceFailure.invalidData);
        final id = ServerId(rawServerId);
        JellyfinClient? currentClient() {
          final candidate = servers.getClientForServer(id);
          return candidate is JellyfinClient && candidate.backend == MediaBackend.jellyfin ? candidate : null;
        }

        final collectionType = source.options['collectionType'] ?? '';
        return JellyfinPublicationSourceAdapter(
          source,
          SourceTransport(allowHttp: true),
          collectionType: collectionType,
          fetchPage: (libraryId, query) {
            final client = currentClient();
            if (client == null) throw const SourceException(SourceFailure.unavailable);
            return client.fetchPublicationLibraryPage(libraryId, query: query);
          },
          fetchItem: (itemId) {
            final client = currentClient();
            if (client == null) throw const SourceException(SourceFailure.unavailable);
            return client.fetchItem(itemId);
          },
          bookUri: (itemId) {
            final client = currentClient();
            if (client == null) throw const SourceException(SourceFailure.unavailable);
            return Uri.parse(client.buildItemDownloadUrl(itemId));
          },
          audioUri: (itemId) {
            final client = currentClient();
            if (client == null) throw const SourceException(SourceFailure.unavailable);
            return Uri.parse(client.buildAudioDirectStreamUrl(itemId, containerExtension: true));
          },
          coverUri: (itemId) {
            final client = currentClient();
            if (client == null) throw const SourceException(SourceFailure.unavailable);
            return Uri.parse(client.buildItemPrimaryImageUrl(itemId));
          },
        );
      },
    );
    controller.requireSession(epoch);
    if (_jellyfinIndexedProfile != profile) {
      _indexedJellyfinSources.clear();
      _jellyfinIndexedProfile = profile;
    }
    if (refresh) _indexedJellyfinSources.clear();
    for (final source in virtualSources) {
      if (_indexedJellyfinSources.contains(source.id)) continue;
      try {
        await controller.scan(source.id);
        controller.requireSession(epoch);
        if (!controller.scanning.containsKey(source.id)) _indexedJellyfinSources.add(source.id);
      } catch (error) {
        if (error is! SourceException || error.reason != SourceFailure.cancelled) {
          _error ??= error;
        }
      }
      if (!mounted || !controller.current(epoch)) return;
    }
  }

  Future<void> _chooseMagazine(SourceController sources) async {
    final list = _magazinePublications, epoch = sources.generation;
    final choice = await showScopedDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(t.fileSources.publicationName),
        content: SizedBox(
          width: 520,
          height: MediaQuery.sizeOf(dialog).height * .5,
          child: ListView.builder(
            itemCount: list.length + 1,
            itemBuilder: (context, index) {
              final value = index == 0 ? null : list[index - 1];
              final source = sources.sources.where((source) => source.id == value?.source).firstOrNull;
              return FocusableListTile(
                selected: value == _magazine,
                title: Text(value?.publication ?? t.fileSources.all),
                subtitle: source == null ? null : Text(source.name),
                onTap: () => Navigator.pop(dialog, index),
              );
            },
          ),
        ),
      ),
    );
    if (!mounted || choice == null || !sources.current(epoch)) return;
    setState(() => _magazine = choice == 0 ? null : list[choice - 1]);
    await _load();
  }

  Future<void> _load({
    bool more = false,
    bool reindex = true,
    bool refresh = false,
    Set<String> addedSources = const {},
  }) async {
    if (refresh) _canonicalIndexedAt = null;
    if (!mounted) return;
    final controller = context.read<SourceController>(), request = ++_request;
    final servers = context.read<MultiServerProvider>();
    final hidden = context.read<HiddenLibrariesProvider>().hiddenLibraryKeys;
    if (!more && widget.source != null) _usingIndexFallback = false;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await controller.ready;
      controller.requireSession();
      final epoch = controller.generation, profile = controller.profileId!;
      if (_preferenceProfile != profile) {
        _canonicalCards.clear();
        _canonicalIndexedProfile = null;
        _magazine = null;
        _magazinePublications = const [];
        final prefs = await controller.repository.preference(profile, _browsePreference);
        controller.requireSession(epoch);
        final savedSort = PublicationSort.values.where((v) => v.name == prefs['sort']).firstOrNull;
        _sort = savedSort != null && _sortOptions.contains(savedSort) ? savedSort : _defaultSort;
        _status = PublicationStatus.values.where((v) => v.name == prefs['status']).firstOrNull ?? PublicationStatus.all;
        _preferenceProfile = profile;
      }
      await _syncJellyfinPublicationSources(controller, servers, profile, epoch, refresh: refresh);
      if (!mounted || !controller.current(epoch) || request != _request) return;
      if (_isReadingShelf && (refresh || addedSources.isNotEmpty)) {
        final candidates = controller.sources.where((source) {
          if (refresh) return _canScanPublicationSource(source);
          return addedSources.contains(source.id) && _canScanPublicationSource(source);
        }).toList();
        Object? scanError;
        for (final source in candidates) {
          controller.requireSession(epoch);
          try {
            await controller.scan(source.id);
          } on SourceException catch (error) {
            if (error.reason != SourceFailure.cancelled) scanError ??= error;
          } catch (error) {
            scanError ??= error;
          }
          if (!mounted || !controller.current(epoch)) return;
        }
        if (request != _request) {
          if (candidates.isNotEmpty) unawaited(_load());
          return;
        }
        _error ??= scanError;
      }
      if (widget.shelf == PublicationShelf.magazines && !more) {
        final list = await controller.repository.magazinePublications(profile);
        controller.requireSession(epoch);
        if (!mounted || request != _request) return;
        _magazinePublications = list;
        if (!list.contains(_magazine)) _magazine = null;
      }
      List<SourceEntry> items;
      if (_mergedVideos) {
        _canonicalLimit = more ? _canonicalLimit + 120 : 120;
        final cards = await CanonicalLibrary(controller.repository.database).cards(
          profile,
          limit: _canonicalLimit + 1,
          query: _query,
          serverIds: servers.expectedServerIds.toSet(),
          hiddenLibraryKeys: hidden,
        );
        controller.requireSession(epoch);
        if (!mounted || request != _request) return;
        _next = cards.length > _canonicalLimit ? 'canonical' : null;
        _canonicalCards.clear();
        items = [];
        for (final card in cards.take(_canonicalLimit)) {
          final visible = card;
          final media = visible.serverItem;
          final entry =
              visible.entry ??
              (media == null
                  ? null
                  : SourceEntry(
                      sourceId: 'canonical',
                      id: card.id,
                      title: media.displayTitle,
                      kind: SourceItemKind.video,
                      releaseYear: media.year,
                    ));
          if (entry == null) continue;
          items.add(entry);
          _canonicalCards[entry.key] = visible;
        }
        if (reindex) unawaited(_indexCanonicalServers(controller));
      } else if (widget.source == null || widget.offlineOnly || _usingIndexFallback) {
        final page = await controller.repository.entriesPage(
          profile,
          source: widget.source?.id ?? _magazine?.source,
          periodicalTitle: _magazine?.publication,
          parent: widget.folder?.id ?? widget.source?.indexedRootParent,
          filterParent: widget.source != null,
          shelf: widget.shelf,
          query: _query,
          cursor: more ? _next : null,
          publicationSort: _globalShelfOrder ? _sort : null,
          publicationStatus: _status,
          publicationMode: _shelfMode,
        );
        items = more ? [..._entries, ...page.items] : page.items;
        _next = page.cursor;
      } else {
        try {
          final page = await controller.browse(
            widget.source!.id,
            parent: widget.folder?.id,
            cursor: more ? _next : null,
            query: _query.isEmpty ? null : _query,
          );
          items = more ? [..._entries, ...page.entries] : page.entries;
          _next = page.next;
        } catch (e) {
          if (more) rethrow;
          _usingIndexFallback = true;
          final page = await controller.repository.entriesPage(
            profile,
            source: widget.source!.id,
            parent: widget.folder?.id ?? widget.source?.indexedRootParent,
            filterParent: true,
            shelf: widget.shelf,
            query: _query,
          );
          items = page.items;
          _next = page.cursor;
          _error = e;
        }
      }
      if (widget.source == null && !widget.offlineOnly && widget.shelf == null && _query.isEmpty) {
        final recent = await controller.repository.recentProgressEntries(profile);
        items = [...items, ...recent.map((pair) => pair.$1)];
      }
      final uniqueItems = {for (final entry in items) entry.key: entry}.values.toList(growable: false);
      final progress = await controller.repository.progressForEntries(profile, uniqueItems.map((entry) => entry.key));
      final downloads = await controller.repository.downloads(profile);
      final retiredDownloads = await controller.repository.retiredDownloads(profile);
      final verified = await controller.downloads.verifiedFiles(
        profile,
        uniqueItems,
        records: downloads,
        retiredRecords: retiredDownloads,
      );
      controller.requireSession(epoch);
      if (!mounted || request != _request) return;
      _offline
        ..clear()
        ..addAll(verified);
      _downloadJobs = downloads
          .where((d) => d['complete'] != 1 && d['state'] != 'completed' && d['state'] != 'legacy')
          .toList(growable: false);
      _retiredDownloads = retiredDownloads;
      setState(() {
        _entries = uniqueItems;
        _progress = progress;
      });
    } catch (e) {
      if (mounted && request == _request) {
        setState(() {
          _error = e;
          if (more &&
              e is SourceException &&
              const {SourceFailure.cancelled, SourceFailure.invalidData}.contains(e.reason)) {
            _next = null;
          }
        });
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _importPodcastOpml() async {
    await importPodcastOpml(context);
    if (mounted) await _load();
  }

  Future<void> _exportPodcastOpml() => exportPodcastOpml(context);

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _open(SourceEntry entry) async {
    final card = _canonicalCards[entry.key];
    if (card != null) {
      await openCanonicalCard(context, card);
      if (mounted) await _load();
      return;
    }
    if (entry.isFolder) {
      final source = context.read<SourceController>().sources.where((s) => s.id == entry.sourceId).firstOrNull;
      if (source == null) return;
      if (entry.identifiers['podcast'] == 'show') {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PodcastsScreen(sourceId: source.id, parentId: entry.id, title: entry.title),
          ),
        );
        if (mounted) await _load();
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SourcesScreen(source: source, folder: entry),
        ),
      );
    } else {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => SourceDetailScreen(entry: entry)));
    }
    if (mounted) await _load();
  }

  Future<void> _import() async {
    final files = await FilePicker.pickFiles(allowMultiple: true, withReadStream: true);
    if (files == null || !mounted) return;
    await sourceAction(context, () async {
      await context.read<SourceController>().importFiles(files.files, name: t.fileSources.localFiles);
    });
    if (mounted) await _load();
  }

  String _remoteServiceName(RemoteStreamService service) => switch (service) {
    RemoteStreamService.realDebrid => t.streaming.realDebrid,
    RemoteStreamService.allDebrid => t.streaming.allDebrid,
    RemoteStreamService.premiumize => t.streaming.premiumize,
    RemoteStreamService.torbox => t.streaming.torbox,
    _ => service.name,
  };

  Future<void> _openRemoteCloud(RemoteStreamAccount account) async {
    if (appleStoreRestricted) return;
    final streaming = context.read<RemoteStreamingProvider>();
    final sources = context.read<SourceController>();
    final profileId = streaming.profileId;
    if (!streaming.isReady ||
        profileId == null ||
        sources.profileId != profileId ||
        streaming.accountFor(account.service)?.id != account.id) {
      return;
    }
    final remoteSource = sources.sources
        .where(
          (source) =>
              source.kind == FileSourceKind.remoteCloud &&
              source.options['accountId'] == account.id &&
              source.options['service'] == account.service.name &&
              source.profileId == profileId,
        )
        .firstOrNull;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => remoteSource == null
            ? RemoteCloudFilesScreen(
                service: account.service,
                onManageConnections: _manageRemoteStreaming,
                expectedAccountId: account.id,
                expectedProfileId: profileId,
              )
            : SourcesScreen(
                source: remoteSource,
                title: Text('${_remoteServiceName(account.service)} · ${account.displayName}'),
              ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _manageRemoteStreaming() async {
    if (appleStoreRestricted) return;
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const RemoteStreamingSettingsScreen()));
    if (mounted) await _load();
  }

  String _formatBytes(int bytes) {
    return ByteFormatter.formatBytes(bytes, decimals: 1);
  }

  Future<void> _editOfflineQuota(SourceController controller) async {
    await controller.ready;
    controller.requireSession();
    final profile = controller.profileId!;
    await controller.downloads.reconcileProfile(profile);
    final current = await controller.repository.downloadQuota(profile);
    final usage = await controller.repository.downloadStorageUsage(profile);
    if (!mounted) return;
    final choices = [1, 2, 5, 10, 20, 50, 100, 250, 500, 1024].map((gb) => gb * 1024 * 1024 * 1024).toList();
    var selected = choices.reduce((a, b) => (a - current).abs() <= (b - current).abs() ? a : b);
    final result = await showScopedDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(t.fileSources.offlineQuota),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.fileSources.offlineQuotaHelp),
              const SizedBox(height: 16),
              Text(
                '${t.fileSources.offlineStorageUsage}: ${_formatBytes(usage.usedBytes)} / ${_formatBytes(selected)}',
              ),
              if (usage.reservedBytes > usage.usedBytes)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${_formatBytes(usage.reservedBytes)} ${t.fileSources.reservedStorage}'),
                ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: selected,
                decoration: InputDecoration(labelText: t.fileSources.offlineQuota),
                items: [for (final value in choices) DropdownMenuItem(value: value, child: Text(_formatBytes(value)))],
                onChanged: (value) => setDialogState(() => selected = value ?? selected),
              ),
            ],
          ),
          actions: [
            DialogActionButton(autofocus: true, onPressed: () => Navigator.pop(dialogContext), label: t.common.cancel),
            DialogActionButton(
              isPrimary: true,
              onPressed: () => Navigator.pop(dialogContext, selected),
              label: t.common.save,
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await sourceAction(context, () => controller.repository.setDownloadQuota(profile, result));
    if (mounted) await _load();
  }

  Widget _downloadJobTile(SourceController sources, Map<String, dynamic> job) {
    final state = job['state'];
    final retryable = state == 'failed' || state == 'paused';
    final actionLabel = retryable ? t.common.retry : t.common.cancel;
    final statusLabel = switch (state) {
      'running' => t.fileSources.downloadRunning,
      'queued' => t.fileSources.downloadQueued,
      'paused' => t.fileSources.downloadPaused,
      'failed' => t.fileSources.downloadFailed,
      'importing' => t.fileSources.importing,
      'orphaned' => t.fileSources.importInterrupted,
      _ => t.fileSources.downloadQueued,
    };
    final label = (job['label'] as String?)?.trim() ?? '';
    final key = job['key'] as String;
    final action = _loading || state == 'orphaned'
        ? null
        : () => sourceAction(context, () async {
            if (retryable) {
              await sources.retryDownload(key);
            } else {
              await sources.cancelDownload(key);
            }
            if (mounted) await _load();
          });
    return FocusableListTile(
      contentPadding: EdgeInsets.zero,
      leading: const AppIcon(Symbols.downloading_rounded),
      title: Text(
        label.isEmpty ? t.fileSources.offline : isolateDisplayText(label),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(state == 'orphaned' ? statusLabel : '$statusLabel · $actionLabel'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state != 'orphaned')
            IconButton(
              tooltip: actionLabel,
              icon: AppIcon(retryable ? Symbols.refresh_rounded : Symbols.close_rounded),
              onPressed: action,
            ),
          IconButton(
            tooltip: t.fileSources.removeDownloadJob,
            icon: const AppIcon(Symbols.delete_outline_rounded),
            onPressed: _loading
                ? null
                : () => sourceAction(context, () async {
                    if (!await showConfirmDialog(
                      context,
                      title: t.fileSources.removeDownloadJob,
                      message: t.fileSources.confirmRemoveDownloadJob,
                      confirmText: t.fileSources.removeDownloadJob,
                      isDestructive: true,
                    )) {
                      return;
                    }
                    try {
                      await sources.removeDownloadJob(key);
                    } on SourceException catch (error) {
                      if (error.reason != SourceFailure.conflict) rethrow;
                      if (!mounted) return;
                      showSnackBar(context, t.fileSources.downloadAlreadyComplete);
                    }
                    if (mounted) await _load();
                  }),
          ),
        ],
      ),
      onTap: action,
    );
  }

  Widget _retiredDownloadTile(SourceController sources, String profile, Map<String, dynamic> copy) {
    final key = copy['key'] as String;
    final fingerprint = copy['fingerprint'] as String;
    final label = (copy['label'] as String?)?.trim() ?? '';
    final version = fingerprint.length > 12 ? fingerprint.substring(0, 12) : fingerprint;
    return FocusableListTile(
      contentPadding: EdgeInsets.zero,
      leading: const AppIcon(Symbols.bookmark_rounded),
      title: Text(
        label.isEmpty ? t.fileSources.offline : isolateDisplayText(label),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text('${t.fileSources.retiredOfflineCopyHelp} · $version'),
      trailing: IconButton(
        tooltip: t.fileSources.removeDownloadJob,
        icon: const AppIcon(Symbols.delete_outline_rounded),
        onPressed: _loading
            ? null
            : () => sourceAction(context, () async {
                if (!await showConfirmDialog(
                  context,
                  title: t.fileSources.removeDownloadJob,
                  message: t.fileSources.confirmRemoveDownloadJob,
                  confirmText: t.fileSources.removeDownloadJob,
                  isDestructive: true,
                )) {
                  return;
                }
                if (!mounted || sources.profileId != profile) {
                  return;
                }
                final removed = await sources.downloads.removeRetiredDownload(profile, key, fingerprint);
                if (!removed && mounted) {
                  showSnackBar(context, t.fileSources.retiredOfflineCopyHelp);
                }
                if (mounted) await _load();
              }),
      ),
    );
  }

  Future<void> _sourceAction(String action, FileSource source) async {
    final controller = context.read<SourceController>();
    if (action == 'scan') {
      await sourceAction(context, () => controller.scan(source.id));
    } else if (action == 'cancel-scan') {
      controller.cancelScan(source.id);
    } else if (action == 'remove') {
      final removesSyncSource = controller.syncConfig?.sourceId == source.id;
      if (!await showConfirmDialog(
        context,
        title: t.fileSources.removeSource,
        message: removesSyncSource
            ? '${t.fileSources.disconnectMessage}\n${t.audiobook.syncSourceDisconnect}'
            : t.fileSources.disconnectMessage,
        confirmText: t.fileSources.removeSource,
      )) {
        return;
      }
      if (!mounted) return;
      await sourceAction(context, () => controller.remove(source));
    } else {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => AddSourceScreen(existing: source)));
    }
    if (mounted) await _load();
  }

  bool downloaded(SourceEntry e) => PublicationOfflineReadiness.evaluate(e, _offline).isReady;
  String? _offlineLabel(SourceEntry entry) {
    final ready = PublicationOfflineReadiness.evaluate(entry, _offline);
    if (ready.isReady) return t.fileSources.offline;
    if (ready.isPartial) return '${t.seerr.statusPartiallyAvailable} (${ready.availableFiles}/${ready.totalFiles})';
    return null;
  }

  Future<void> _groupAudio(SourceController sources) => sourceAction(context, () async {
    final epoch = sources.generation;
    final (previous: previous, draft: draft) = await sources.reviewAudioGroup(widget.folder!);
    if (!mounted || !sources.current(epoch)) return;
    final order = await reviewSourceAudioOrder(context, draft.audio);
    if (order == null || !mounted) return;
    sources.requireSession(epoch);
    final book = draft.copyWith(files: [...order, ...draft.ebooks]);
    await sources.saveAudioGroup(book, previous: previous);
    if (mounted && sources.current(epoch)) await _open(book);
  });

  Future<void> _pushThenLoad(Widget page) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _load();
  }

  static TvSourcesGlyph _glyphFor(SourceItemKind kind) => switch (kind) {
    SourceItemKind.comic => TvSourcesGlyph.comic,
    SourceItemKind.folder => TvSourcesGlyph.folder,
    SourceItemKind.ebook => TvSourcesGlyph.book,
    SourceItemKind.audiobook => TvSourcesGlyph.audio,
    SourceItemKind.music => TvSourcesGlyph.music,
    SourceItemKind.video => TvSourcesGlyph.video,
    SourceItemKind.unknown => TvSourcesGlyph.file,
  };

  TvSourcesRow _entryRow(SourceEntry e, {PublicationProgress? progress}) => TvSourcesRow(
    title: e.displayTitle,
    subtitle: [
      e.author,
      e.series,
      ?e.periodical?.label,
      ?_offlineLabel(e),
      if ((_canonicalCards[e.key]?.copies.length ?? 0) > 1)
        t.streaming.availableCopiesCount(count: _canonicalCards[e.key]!.copies.length),
    ].where((s) => s.isNotEmpty).join(' · '),
    glyph: _glyphFor(e.kind),
    progress: progress?.fraction,
    onTap: () => _open(e),
  );

  TvSourcesRow _jobRow(SourceController sources, Map<String, dynamic> job) {
    final state = job['state'];
    final retryable = state == 'failed' || state == 'paused';
    final actionLabel = retryable ? t.common.retry : t.common.cancel;
    final statusLabel = switch (state) {
      'running' => t.fileSources.downloadRunning,
      'queued' => t.fileSources.downloadQueued,
      'paused' => t.fileSources.downloadPaused,
      'failed' => t.fileSources.downloadFailed,
      'importing' => t.fileSources.importing,
      'orphaned' => t.fileSources.importInterrupted,
      _ => t.fileSources.downloadQueued,
    };
    final label = (job['label'] as String?)?.trim() ?? '';
    final key = job['key'] as String;
    final action = _loading || state == 'orphaned'
        ? null
        : () => sourceAction(context, () async {
            if (retryable) {
              await sources.retryDownload(key);
            } else {
              await sources.cancelDownload(key);
            }
            if (mounted) await _load();
          });
    return TvSourcesRow(
      title: label.isEmpty ? t.fileSources.offline : isolateDisplayText(label),
      subtitle: state == 'orphaned' ? statusLabel : '$statusLabel · $actionLabel',
      glyph: TvSourcesGlyph.download,
      onTap: action,
      menu: [
        if (state != 'orphaned' && action != null) TvSourcesMenuItem(label: actionLabel, onTap: action),
        TvSourcesMenuItem(
          label: t.fileSources.removeDownloadJob,
          destructive: true,
          enabled: !_loading,
          onTap: () => sourceAction(context, () async {
            if (!await showConfirmDialog(
              context,
              title: t.fileSources.removeDownloadJob,
              message: t.fileSources.confirmRemoveDownloadJob,
              confirmText: t.fileSources.removeDownloadJob,
              isDestructive: true,
            )) {
              return;
            }
            try {
              await sources.removeDownloadJob(key);
            } on SourceException catch (error) {
              if (error.reason != SourceFailure.conflict) rethrow;
              if (!mounted) return;
              showSnackBar(context, t.fileSources.downloadAlreadyComplete);
            }
            if (mounted) await _load();
          }),
        ),
      ],
    );
  }

  TvSourcesRow _retiredRow(SourceController sources, String profile, Map<String, dynamic> copy) {
    final key = copy['key'] as String;
    final fingerprint = copy['fingerprint'] as String;
    final label = (copy['label'] as String?)?.trim() ?? '';
    final version = fingerprint.length > 12 ? fingerprint.substring(0, 12) : fingerprint;
    Future<void> remove() => sourceAction(context, () async {
      if (!await showConfirmDialog(
        context,
        title: t.fileSources.removeDownloadJob,
        message: t.fileSources.confirmRemoveDownloadJob,
        confirmText: t.fileSources.removeDownloadJob,
        isDestructive: true,
      )) {
        return;
      }
      if (!mounted || sources.profileId != profile) return;
      final removed = await sources.downloads.removeRetiredDownload(profile, key, fingerprint);
      if (!removed && mounted) showSnackBar(context, t.fileSources.retiredOfflineCopyHelp);
      if (mounted) await _load();
    });
    return TvSourcesRow(
      title: label.isEmpty ? t.fileSources.offline : isolateDisplayText(label),
      subtitle: '${t.fileSources.retiredOfflineCopyHelp} · $version',
      glyph: TvSourcesGlyph.bookmark,
      onTap: _loading ? null : () => unawaited(remove()),
      menu: [
        TvSourcesMenuItem(
          label: t.fileSources.removeDownloadJob,
          destructive: true,
          enabled: !_loading,
          onTap: () => unawaited(remove()),
        ),
      ],
    );
  }

  bool get _isReadingShelf =>
      widget.source == null &&
      widget.folder == null &&
      !widget.offlineOnly &&
      readingPublicationShelves.contains(widget.shelf);

  bool _canScanPublicationSource(FileSource source) {
    if (source.options['imported'] == 'true' ||
        source.id.startsWith('jellyfin-publication-') ||
        source.kind == FileSourceKind.podcastRss ||
        source.kind == FileSourceKind.remoteCloud) {
      return false;
    }
    final configured = source.options['shelves'];
    if (configured != null) return configured.split(',').contains(widget.shelf!.name);
    return defaultPublicationShelves(source.kind).contains(widget.shelf) ||
        suggestedPublicationSources(widget.shelf).contains(source.kind);
  }

  List<FileSourceKind> _publicationSetupOptions(SourceController sources) {
    if (!_isReadingShelf || sources.blocked || _loading || _entries.isNotEmpty || _query.isNotEmpty) {
      return const [];
    }
    return suggestedPublicationSources(widget.shelf);
  }

  String _publicationSetupHelp(FileSourceKind kind) => switch (kind) {
    FileSourceKind.opds when widget.shelf == PublicationShelf.magazines => t.fileSources.endpoint,
    FileSourceKind.opds => t.connectorBrowser.opds,
    FileSourceKind.audiobookshelf => t.connectorBrowser.audiobookshelf,
    FileSourceKind.komga => t.connectorBrowser.komga,
    FileSourceKind.bookorbit => t.connectorBrowser.bookorbit,
    _ => '',
  };

  Future<void> _addPublicationSource([FileSourceKind? kind]) async {
    final controller = context.read<SourceController>();
    final epoch = controller.generation;
    final existing = controller.sources.map((source) => source.id).toSet();
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddSourceScreen(initialKind: kind, initialShelf: widget.shelf),
      ),
    );
    if (!mounted || !controller.current(epoch) || added != true) return;
    await _load(addedSources: controller.sources.map((source) => source.id).toSet().difference(existing));
  }

  /// The data of the TV front end's page: the same rows, filters, options and actions as the Material build.
  TvSources _tvData({
    required SourceController sources,
    required List<SourceEntry> entries,
    required List<PublicationProgress> continuations,
    required bool root,
    required List<FileSource> configuredSources,
    required List<RemoteStreamAccount> remoteAccounts,
    required int remoteAddonCount,
    required bool streamingReady,
    required RemoteStreamingProvider? streaming,
  }) {
    final grid = widget.shelf != null || widget.source?.kind == FileSourceKind.remoteCloud;
    final sections = <TvSourcesSection>[];
    final publicationSetup = _publicationSetupOptions(sources);
    if (publicationSetup.isNotEmpty) {
      sections.add(
        TvSourcesSection(
          title: t.fileSources.add,
          rows: [
            for (final kind in publicationSetup)
              TvSourcesRow(
                title: sourceKindName(kind),
                subtitle: _publicationSetupHelp(kind),
                glyph: TvSourcesGlyph.source,
                marker: FileSourceMark(kind),
                chevron: true,
                onTap: () => unawaited(_addPublicationSource(kind)),
              ),
            TvSourcesRow(
              title: t.fileSources.importFiles,
              glyph: TvSourcesGlyph.file,
              onTap: () => unawaited(sourceAction(context, _import)),
            ),
          ],
        ),
      );
    }
    if (widget.offlineOnly && _downloadJobs.isNotEmpty) {
      sections.add(
        TvSourcesSection(
          title: t.fileSources.downloadQueue,
          rows: [for (final job in _downloadJobs) _jobRow(sources, job)],
        ),
      );
    }
    if (widget.offlineOnly && _retiredDownloads.isNotEmpty) {
      sections.add(
        TvSourcesSection(
          title: t.fileSources.retiredOfflineCopies,
          rows: [for (final copy in _retiredDownloads) _retiredRow(sources, sources.profileId!, copy)],
        ),
      );
    }
    if (root) {
      sections.add(
        TvSourcesSection(
          rows: [
            TvSourcesRow(
              title: t.podcasts.title,
              subtitle: t.podcasts.discover,
              glyph: TvSourcesGlyph.podcast,
              chevron: true,
              onTap: () => unawaited(_pushThenLoad(const PodcastsScreen())),
            ),
            if (!automotiveMediaOnly)
              TvSourcesRow(
                title: t.universalMedia.title,
                subtitle: t.universalMedia.shortcutHelp,
                glyph: TvSourcesGlyph.play,
                chevron: true,
                onTap: () => unawaited(
                  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const OpenMediaScreen())),
                ),
              ),
            TvSourcesRow(
              title: t.lending.title,
              glyph: TvSourcesGlyph.library,
              chevron: true,
              onTap: () => unawaited(
                Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PublicLibrariesScreen())),
              ),
            ),
          ],
        ),
      );
      if (!appleStoreRestricted) {
        sections.add(
          TvSourcesSection(
            title: t.streaming.title,
            rows: [
              if (!streamingReady || remoteAccounts.isEmpty)
                TvSourcesRow(
                  title: t.streaming.manageConnections,
                  subtitle: streaming?.loadFailed == true
                      ? t.streaming.settingsLoadFailed
                      : remoteAddonCount == 0
                      ? t.streaming.subtitle
                      : t.streaming.connectionsConfigured(count: remoteAddonCount),
                  glyph: TvSourcesGlyph.play,
                  chevron: true,
                  onTap: () => unawaited(_manageRemoteStreaming()),
                )
              else ...[
                for (final account in remoteAccounts)
                  TvSourcesRow(
                    title: _remoteServiceName(account.service),
                    subtitle: [
                      t.streaming.browseCloud,
                      t.streaming.accountConnected(username: account.displayName),
                    ].join(' · '),
                    glyph: TvSourcesGlyph.cloud,
                    chevron: true,
                    onTap: () => unawaited(_openRemoteCloud(account)),
                  ),
                TvSourcesRow(
                  title: t.streaming.manageConnections,
                  subtitle: t.streaming.connectionsConfigured(count: remoteAccounts.length + remoteAddonCount),
                  glyph: TvSourcesGlyph.tune,
                  chevron: true,
                  onTap: () => unawaited(_manageRemoteStreaming()),
                ),
              ],
            ],
          ),
        );
      }
      sections.add(
        TvSourcesSection(
          rows: [
            for (final source in configuredSources)
              TvSourcesRow(
                title: source.name,
                subtitle: sourceTransportLabel(source),
                glyph: TvSourcesGlyph.source,
                marker: FileSourceMark(source.kind),
                onTap: () => unawaited(_pushThenLoad(SourcesScreen(source: source))),
                menu: [
                  TvSourcesMenuItem(
                    label: sources.scanning.containsKey(source.id) ? t.fileSources.cancelScan : t.fileSources.scan,
                    onTap: () => unawaited(
                      _sourceAction(sources.scanning.containsKey(source.id) ? 'cancel-scan' : 'scan', source),
                    ),
                  ),
                  TvSourcesMenuItem(
                    label: t.fileSources.reconnect,
                    onTap: () => unawaited(_sourceAction('reconnect', source)),
                  ),
                  TvSourcesMenuItem(
                    label: t.fileSources.removeSource,
                    destructive: true,
                    onTap: () => unawaited(_sourceAction('remove', source)),
                  ),
                ],
              ),
            TvSourcesRow(
              title: t.fileSources.downloads,
              glyph: TvSourcesGlyph.download,
              chevron: true,
              onTap: () => unawaited(_pushThenLoad(const SourcesScreen(offlineOnly: true))),
            ),
          ],
        ),
      );
      if (_query.isEmpty) {
        for (final mode in PublicationMode.values) {
          final of = continuations.where((p) => p.mode == mode).take(6).toList();
          if (of.isEmpty) continue;
          sections.add(
            TvSourcesSection(
              title: switch (mode) {
                PublicationMode.reading => t.fileSources.continueReading,
                PublicationMode.listening => t.fileSources.continueListening,
                PublicationMode.watching => t.fileSources.continueWatching,
              },
              rows: [
                for (final progress in of)
                  _entryRow(_entries.firstWhere((e) => e.key == progress.entryKey), progress: progress),
              ],
            ),
          );
        }
      }
    }

    TvSourcesMenuItem item(String label, VoidCallback onTap, {bool selected = false, bool enabled = true}) =>
        TvSourcesMenuItem(label: label, selected: selected, enabled: enabled, onTap: onTap);
    void run(String action) => unawaited(_optionsAction(action, sources));
    final menu = <TvSourcesMenuGroup>[
      TvSourcesMenuGroup(
        header: _sortMenuHeader,
        items: [
          for (final value in _sortOptions)
            item(_sortLabel(value), () => run('sort:${value.name}'), selected: _sort == value),
        ],
      ),
      TvSourcesMenuGroup(
        header: t.libraries.filters,
        items: [
          for (final value in PublicationStatus.values)
            item(
              switch (value) {
                PublicationStatus.all => t.libraries.all,
                PublicationStatus.unstarted => t.audiobook.statusNew,
                PublicationStatus.inProgress => t.audiobook.statusProgress,
                PublicationStatus.finished => t.audiobook.statusFinished,
              },
              () => run('status:${value.name}'),
              selected: _status == value,
            ),
        ],
      ),
      if (widget.source == null)
        TvSourcesMenuGroup(
          items: [
            item(t.audiobook.syncTitle, () => run('reading-listening-sync')),
            item(t.fileSources.offlineQuota, () => run('offline-quota')),
          ],
        ),
      if (_isReadingShelf && !sources.blocked)
        TvSourcesMenuGroup(items: [item(t.fileSources.title, () => run('manage-publication-sources'))]),
      if (widget.source?.kind == FileSourceKind.remoteCloud)
        TvSourcesMenuGroup(items: [item(t.streaming.manageConnections, () => run('manage-streaming-connections'))]),
      if (root)
        TvSourcesMenuGroup(
          items: [
            item(t.podcasts.title, () => run('podcasts')),
            item(t.podcasts.importOpml, () => run('import-podcast-opml')),
            item(
              t.podcasts.exportOpml,
              () => run('export-podcast-opml'),
              enabled: sources.sources.any((source) => source.kind == FileSourceKind.podcastRss),
            ),
          ],
        ),
      TvSourcesMenuGroup(items: [item(t.fileSources.refresh, () => run('refresh'), enabled: !_loading)]),
    ];

    final actions = <TvSourcesAction>[
      if (widget.shelf == PublicationShelf.magazines && _magazinePublications.isNotEmpty)
        TvSourcesAction(
          label: _magazine?.publication ?? t.fileSources.publicationName,
          glyph: 'filter',
          enabled: !_loading,
          onTap: () => unawaited(_chooseMagazine(sources)),
        ),
      if (widget.shelf == PublicationShelf.comics && PlatformDetector.canReadPublications)
        TvSourcesAction(
          label: t.comics.readLists,
          glyph: 'list',
          onTap: () => unawaited(
            Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ComicReadingListsScreen())),
          ),
        ),
      if (root || _isReadingShelf && !sources.blocked && publicationSetup.isEmpty)
        TvSourcesAction(
          label: t.fileSources.importFiles,
          glyph: 'file',
          enabled: !_loading,
          onTap: () => unawaited(sourceAction(context, _import)),
        ),
      if (root)
        TvSourcesAction(
          label: t.fileSources.add,
          glyph: 'plus',
          onTap: () => unawaited(_pushThenLoad(const AddSourceScreen())),
        ),
      if (_isReadingShelf && !sources.blocked && publicationSetup.isEmpty)
        TvSourcesAction(label: t.fileSources.add, glyph: 'plus', onTap: () => unawaited(_addPublicationSource())),
      if (_isReadingShelf)
        TvSourcesAction(
          label: t.fileSources.refresh,
          glyph: 'refresh',
          enabled: !_loading,
          onTap: () => run('refresh'),
        ),
      if (widget.folder != null && _entries.any((entry) => entry.isFolder || entry.audio.isNotEmpty))
        TvSourcesAction(
          label: t.fileSources.groupAudio,
          glyph: 'audio',
          enabled: !_loading,
          onTap: () => unawaited(_groupAudio(sources)),
        ),
      if (root)
        TvSourcesAction(
          label: t.fileSources.sync,
          glyph: 'refresh',
          onTap: () => unawaited(
            sourceAction(context, () async {
              await sources.sync();
              if (mounted) showSnackBar(context, t.fileSources.synced);
              await _load(refresh: true);
            }),
          ),
        ),
    ];

    final kinds = _kindFilters;
    return TvSources(
      title: widget.offlineOnly
          ? t.fileSources.downloads
          : widget.folder?.title ??
                widget.source?.name ??
                (widget.shelf == null ? t.fileSources.title : shelfLabel(widget.shelf!)),
      hint: root ? t.fileSources.subtitle : null,
      loading: _loading,
      indexing: _canonicalIndexing,
      error: _error == null ? null : sourceFailureText(_error!),
      sections: sections,
      rows: grid ? const [] : [for (final e in entries) _entryRow(e)],
      posters: grid ? [for (final e in entries) _poster(e)] : const [],
      kinds: [
        for (final pair in kinds.entries)
          TvSourcesKind(
            label: pair.value,
            selected: _filter == pair.key,
            onTap: () => setState(() => _filter = pair.key),
          ),
      ],
      actions: actions,
      menu: menu,
      optionsLabel: t.common.options,
      query: _query,
      searchLabel: root ? t.fileSources.searchCached : t.fileSources.search,
      onSearch: (v) {
        _searchController.text = v;
        setState(() => _query = v);
        if (widget.source == null || widget.offlineOnly || _usingIndexFallback) {
          _searchTimer?.cancel();
          _searchTimer = Timer(const Duration(milliseconds: 250), () => _load());
        }
      },
      emptyText: root ? t.fileSources.emptyHint : t.fileSources.empty,
      showEmpty: entries.isEmpty && !_loading && publicationSetup.isEmpty,
      onLoadMore: _next == null || _loading ? null : () => _load(more: true),
      loadMoreLabel: t.fileSources.loadMore,
    );
  }

  Future<void> _optionsAction(String action, SourceController sources) async {
    if (action.startsWith('sort:')) {
      final value = PublicationSort.values.firstWhere((value) => value.name == action.substring(5));
      setState(() => _sort = value);
      unawaited(_saveBrowsePreference());
      if (_globalShelfOrder) await _load();
    } else if (action.startsWith('status:')) {
      final value = PublicationStatus.values.firstWhere((value) => value.name == action.substring(7));
      setState(() => _status = value);
      unawaited(_saveBrowsePreference());
      if (_globalShelfOrder) await _load();
    } else if (action == 'reading-listening-sync') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const SourceSyncScreen()));
      if (mounted) await _load();
    } else if (action == 'offline-quota') {
      await _editOfflineQuota(sources);
    } else if (action == 'manage-publication-sources') {
      await _pushThenLoad(const SourcesScreen());
    } else if (action == 'manage-streaming-connections') {
      await _manageRemoteStreaming();
    } else if (action == 'podcasts') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const PodcastsScreen()));
      if (mounted) await _load();
    } else if (action == 'import-podcast-opml') {
      await sourceAction(context, _importPodcastOpml);
    } else if (action == 'export-podcast-opml') {
      await sourceAction(context, _exportPodcastOpml);
    } else if (action == 'refresh') {
      await _load(refresh: true);
    }
  }

  Widget itemTile(SourceEntry e, int index, int count, {PublicationProgress? progress}) => SourceTile(
    key: ValueKey('${_canonicalCards[e.key]?.id ?? e.key}:${progress?.mode.name ?? ''}'),
    title: e.displayTitle,
    subtitle: [
      e.author,
      e.series,
      ?e.periodical?.label,
      ?_offlineLabel(e),
      if ((_canonicalCards[e.key]?.copies.length ?? 0) > 1)
        t.streaming.availableCopiesCount(count: _canonicalCards[e.key]!.copies.length),
    ].where((s) => s.isNotEmpty).join(' · '),
    icon: sourceItemIcon(e.kind),
    onTap: () => _open(e),
    index: index,
    count: count,
    progress: progress?.fraction,
  );
  @override
  Widget build(BuildContext context) {
    final sources = context.watch<SourceController>();
    final streaming = context.watch<RemoteStreamingProvider?>();
    final streamingReadyForSource =
        !appleStoreRestricted && streaming?.isReady == true && streaming?.profileId == sources.profileId;
    final remoteAccounts = streamingReadyForSource ? streaming!.accounts : const <RemoteStreamAccount>[];
    final remoteAddonCount = streamingReadyForSource ? streaming!.addons.length : 0;
    final configuredSources = sources.sources.where((source) => source.kind != FileSourceKind.remoteCloud).toList();
    final root = widget.source == null && !widget.offlineOnly && widget.shelf == null;
    final filtered = _entries
        .where(
          (e) =>
              (!automotiveMediaOnly ||
                  e.isFolder ||
                  e.audio.isNotEmpty ||
                  e.kind == SourceItemKind.music ||
                  e.kind == SourceItemKind.audiobook) &&
              (!e.unavailable || downloaded(e)) &&
              (widget.shelf == null || widget.shelf!.includes(e)) &&
              (!widget.offlineOnly || downloaded(e)) &&
              (_filter == null || e.kind == _filter) &&
              (_mergedVideos ||
                  _globalShelfOrder ||
                  ('${e.title} ${e.author} ${e.narrator} ${e.series} ${e.periodical?.label ?? ''}')
                      .toLowerCase()
                      .contains(_query.toLowerCase())),
        )
        .toList();
    final entries = _globalShelfOrder
        ? filtered
        : organizePublications(filtered, _progress, sort: _sort, status: _status, mode: _shelfMode);
    final continuations =
        _progress
            .where(
              (p) =>
                  (!automotiveMediaOnly || p.mode == PublicationMode.listening) &&
                  !p.finished &&
                  p.fraction < 1 &&
                  _entries.any((e) => e.key == p.entryKey),
            )
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final tvHook = UiHooks.tvScreens?.sourcesPage;
    if (tvHook != null) {
      final tv = tvHook(
        context,
        _tvData(
          sources: sources,
          entries: entries,
          continuations: continuations,
          root: root,
          configuredSources: configuredSources,
          remoteAccounts: remoteAccounts,
          remoteAddonCount: remoteAddonCount,
          streamingReady: streamingReadyForSource,
          streaming: streaming,
        ),
      );
      if (tv != null) return tv;
    }
    final publicationSetup = _publicationSetupOptions(sources);
    return FocusedScrollScaffold(
      automaticallyImplyLeading: !widget.embedded,
      title:
          widget.title ??
          Text(
            widget.offlineOnly
                ? t.fileSources.downloads
                : widget.folder?.title ??
                      widget.source?.name ??
                      (widget.shelf == null ? t.fileSources.title : shelfLabel(widget.shelf!)),
          ),
      focusableAppBarActions: true,
      actions: [
        if (widget.shelf == PublicationShelf.magazines && _magazinePublications.isNotEmpty)
          IconButton(
            tooltip: _magazine?.publication ?? t.fileSources.publicationName,
            icon: const AppIcon(Symbols.filter_list_rounded),
            onPressed: _loading ? null : () => _chooseMagazine(sources),
          ),
        if (widget.shelf == PublicationShelf.comics && PlatformDetector.canReadPublications)
          IconButton(
            tooltip: t.comics.readLists,
            icon: const AppIcon(Symbols.library_books_rounded),
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ComicReadingListsScreen())),
          ),
        AppMenuButton<String>(
          tooltip: t.common.options,
          icon: const AppIcon(Symbols.more_vert_rounded),
          adaptiveSheet: true,
          entriesBuilder: (_) => [
            AppMenuHeader(label: _sortMenuHeader),
            for (final value in _sortOptions)
              AppMenuItem(value: 'sort:${value.name}', selected: _sort == value, label: _sortLabel(value)),
            AppMenuHeader(label: t.libraries.filters),
            for (final value in PublicationStatus.values)
              AppMenuItem(
                value: 'status:${value.name}',
                selected: _status == value,
                label: switch (value) {
                  PublicationStatus.all => t.libraries.all,
                  PublicationStatus.unstarted => t.audiobook.statusNew,
                  PublicationStatus.inProgress => t.audiobook.statusProgress,
                  PublicationStatus.finished => t.audiobook.statusFinished,
                },
              ),
            if (widget.source == null) ...[
              const AppMenuDivider(),
              AppMenuItem(
                value: 'reading-listening-sync',
                label: t.audiobook.syncTitle,
                icon: Symbols.cloud_sync_rounded,
              ),
              AppMenuItem(value: 'offline-quota', label: t.fileSources.offlineQuota, icon: Symbols.storage_rounded),
            ],
            if (_isReadingShelf && !sources.blocked)
              AppMenuItem(
                value: 'manage-publication-sources',
                label: t.fileSources.title,
                icon: Symbols.folder_open_rounded,
              ),
            if (widget.source?.kind == FileSourceKind.remoteCloud) ...[
              const AppMenuDivider(),
              AppMenuItem(
                value: 'manage-streaming-connections',
                label: t.streaming.manageConnections,
                icon: Symbols.tune_rounded,
              ),
            ],
            if (root) ...[
              const AppMenuDivider(),
              AppMenuItem(value: 'podcasts', label: t.podcasts.title, icon: Symbols.podcasts_rounded),
              AppMenuItem(value: 'import-podcast-opml', label: t.podcasts.importOpml, icon: Symbols.rss_feed_rounded),
              AppMenuItem(
                value: 'export-podcast-opml',
                label: t.podcasts.exportOpml,
                icon: Symbols.ios_share_rounded,
                enabled: sources.sources.any((source) => source.kind == FileSourceKind.podcastRss),
              ),
            ],
            const AppMenuDivider(),
            AppMenuItem(
              value: 'refresh',
              label: t.fileSources.refresh,
              icon: Symbols.refresh_rounded,
              enabled: !_loading,
            ),
          ],
          onSelected: (action) => _optionsAction(action, sources),
        ),
        if (root || _isReadingShelf && !sources.blocked && publicationSetup.isEmpty)
          IconButton(
            tooltip: t.fileSources.importFiles,
            onPressed: _loading ? null : () => sourceAction(context, _import),
            icon: const AppIcon(Symbols.file_open_rounded),
          ),
        if (root)
          IconButton(
            tooltip: t.fileSources.add,
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const AddSourceScreen()));
              if (mounted) await _load();
            },
            icon: const AppIcon(Symbols.add_rounded),
          ),
        if (_isReadingShelf && !sources.blocked && publicationSetup.isEmpty)
          IconButton(
            tooltip: t.fileSources.add,
            onPressed: () => unawaited(_addPublicationSource()),
            icon: const AppIcon(Symbols.add_rounded),
          ),
        if (_isReadingShelf)
          IconButton(
            tooltip: t.fileSources.refresh,
            onPressed: _loading ? null : () => _load(refresh: true),
            icon: const AppIcon(Symbols.refresh_rounded),
          ),
        if (widget.folder != null && _entries.any((entry) => entry.isFolder || entry.audio.isNotEmpty))
          IconButton(
            tooltip: t.fileSources.groupAudio,
            onPressed: _loading ? null : () => _groupAudio(sources),
            icon: const AppIcon(Symbols.library_music_rounded),
          ),
        if (root)
          IconButton(
            tooltip: t.fileSources.sync,
            onPressed: () => sourceAction(context, () async {
              await sources.sync();
              if (context.mounted) showSnackBar(context, t.fileSources.synced);
              await _load(refresh: true);
            }),
            icon: const AppIcon(Symbols.sync_rounded),
          ),
      ],
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.offlineOnly && _downloadJobs.isNotEmpty) ...[
                  Text(t.fileSources.downloadQueue, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  for (final job in _downloadJobs) _downloadJobTile(sources, job),
                  const SizedBox(height: 12),
                ],
                if (widget.offlineOnly && _retiredDownloads.isNotEmpty) ...[
                  Text(t.fileSources.retiredOfflineCopies, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  for (final copy in _retiredDownloads) _retiredDownloadTile(sources, sources.profileId!, copy),
                  const SizedBox(height: 12),
                ],
                if (root) ...[
                  Text(t.fileSources.subtitle, style: Theme.of(context).textTheme.bodyLarge),
                  const SizedBox(height: 24),
                  SourceTile(
                    title: t.podcasts.title,
                    subtitle: t.podcasts.discover,
                    icon: Symbols.podcasts_rounded,
                    onTap: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const PodcastsScreen()));
                      if (mounted) await _load();
                    },
                  ),
                  if (!automotiveMediaOnly)
                    SourceTile(
                      title: t.universalMedia.title,
                      subtitle: t.universalMedia.shortcutHelp,
                      icon: Symbols.play_circle_rounded,
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OpenMediaScreen())),
                    ),
                  SourceTile(
                    title: t.lending.title,
                    icon: Symbols.local_library_rounded,
                    onTap: () =>
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const PublicLibrariesScreen())),
                  ),
                  if (!appleStoreRestricted) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(t.streaming.title, style: Theme.of(context).textTheme.titleLarge),
                    ),
                    if (!streamingReadyForSource || remoteAccounts.isEmpty)
                      SourceTile(
                        title: t.streaming.manageConnections,
                        subtitle: streaming?.loadFailed == true
                            ? t.streaming.settingsLoadFailed
                            : remoteAddonCount == 0
                            ? t.streaming.subtitle
                            : t.streaming.connectionsConfigured(count: remoteAddonCount),
                        icon: Symbols.play_circle_rounded,
                        trailing: const AppIcon(Symbols.chevron_right_rounded),
                        onTap: _manageRemoteStreaming,
                      )
                    else ...[
                      for (var i = 0; i < remoteAccounts.length; i++)
                        SourceTile(
                          title: _remoteServiceName(remoteAccounts[i].service),
                          subtitle: [
                            t.streaming.browseCloud,
                            t.streaming.accountConnected(username: remoteAccounts[i].displayName),
                          ].join(' · '),
                          icon: Symbols.cloud_rounded,
                          trailing: const AppIcon(Symbols.chevron_right_rounded),
                          index: i,
                          count: remoteAccounts.length + 1,
                          onTap: () => _openRemoteCloud(remoteAccounts[i]),
                        ),
                      SourceTile(
                        title: t.streaming.manageConnections,
                        subtitle: t.streaming.connectionsConfigured(count: remoteAccounts.length + remoteAddonCount),
                        icon: Symbols.tune_rounded,
                        trailing: const AppIcon(Symbols.chevron_right_rounded),
                        index: remoteAccounts.length,
                        count: remoteAccounts.length + 1,
                        onTap: _manageRemoteStreaming,
                      ),
                    ],
                  ],
                  const SizedBox(height: 16),
                  for (var i = 0; i < configuredSources.length; i++)
                    SourceTile(
                      title: configuredSources[i].name,
                      subtitle: sourceTransportLabel(configuredSources[i]),
                      icon: Symbols.cloud_queue_rounded,
                      leading: FileSourceMark(configuredSources[i].kind),
                      index: i,
                      count: configuredSources.length,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => SourcesScreen(source: configuredSources[i])),
                        );
                        if (mounted) await _load();
                      },
                      trailing: AppMenuButton<String>(
                        icon: const AppIcon(Symbols.more_vert_rounded),
                        tooltip: t.fileSources.preferences,
                        adaptiveSheet: true,
                        entriesBuilder: (_) => [
                          AppMenuItem(
                            value: sources.scanning.containsKey(configuredSources[i].id) ? 'cancel-scan' : 'scan',
                            label: sources.scanning.containsKey(configuredSources[i].id)
                                ? t.fileSources.cancelScan
                                : t.fileSources.scan,
                          ),
                          AppMenuItem(value: 'reconnect', label: t.fileSources.reconnect),
                          AppMenuItem(value: 'remove', label: t.fileSources.removeSource, destructive: true),
                        ],
                        onSelected: (value) => _sourceAction(value, configuredSources[i]),
                      ),
                    ),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SourcesScreen(offlineOnly: true)),
                      );
                      if (mounted) await _load();
                    },
                    icon: const AppIcon(Symbols.download_done_rounded),
                    label: Text(t.fileSources.downloads),
                  ),
                  if (_query.isEmpty)
                    for (final mode in PublicationMode.values) ...[
                      if (continuations.any((p) => p.mode == mode))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(switch (mode) {
                            PublicationMode.reading => t.fileSources.continueReading,
                            PublicationMode.listening => t.fileSources.continueListening,
                            PublicationMode.watching => t.fileSources.continueWatching,
                          }, style: Theme.of(context).textTheme.titleLarge),
                        ),
                      for (final progress in continuations.where((p) => p.mode == mode).take(6))
                        itemTile(_entries.firstWhere((e) => e.key == progress.entryKey), 0, 1, progress: progress),
                    ],
                  const SizedBox(height: 16),
                ],
                if (publicationSetup.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(t.fileSources.add, style: Theme.of(context).textTheme.titleMedium),
                  ),
                  for (final kind in publicationSetup)
                    SourceTile(
                      title: sourceKindName(kind),
                      subtitle: _publicationSetupHelp(kind),
                      leading: FileSourceMark(kind),
                      onTap: () => unawaited(_addPublicationSource(kind)),
                    ),
                  SourceTile(
                    title: t.fileSources.importFiles,
                    icon: Symbols.file_open_rounded,
                    onTap: () => unawaited(sourceAction(context, _import)),
                  ),
                  const SizedBox(height: 12),
                ],
                FocusableTextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    prefixIcon: const AppIcon(Symbols.search_rounded),
                    labelText: root ? t.fileSources.searchCached : t.fileSources.search,
                  ),
                  onChanged: (v) {
                    setState(() => _query = v);
                    if (widget.source == null || widget.offlineOnly || _usingIndexFallback) {
                      _searchTimer?.cancel();
                      _searchTimer = Timer(const Duration(milliseconds: 250), () => _load());
                    }
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final pair in _kindFilters.entries)
                      FilterChip(
                        label: Text(pair.value),
                        selected: _filter == pair.key,
                        onSelected: (_) => setState(() => _filter = pair.key),
                      ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: SourceErrorMessage(message: sourceFailureText(_error!)),
                  ),
                if (_canonicalIndexing)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: LinearProgressIndicator(semanticsLabel: t.streaming.canonicalIndexing),
                  ),
                if (_loading)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator()),
                if (publicationSetup.isEmpty && entries.isEmpty && !_loading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Text(root ? t.fileSources.emptyHint : t.fileSources.empty),
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          sliver: widget.shelf != null || widget.source?.kind == FileSourceKind.remoteCloud
              ? SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final scaler = MediaQuery.textScalerOf(context);
                    final columns = (constraints.crossAxisExtent / (160 * (scaler.scale(14) / 14).clamp(1, 2)))
                        .floor()
                        .clamp(1, 8);
                    final width = (constraints.crossAxisExtent - (columns - 1) * 20) / columns;
                    return SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 24,
                        crossAxisSpacing: 20,
                        mainAxisExtent: width * 1.5 + scaler.scale(14) * 2.8 + scaler.scale(12) * 1.5 + 10,
                      ),
                      itemCount: entries.length,
                      itemBuilder: (context, i) => _poster(entries[i]),
                    );
                  },
                )
              : SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, i) => itemTile(entries[i], i, entries.length),
                ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              16,
              24,
              32 + (context.watch<MiniPlayerInsetController?>()?.overlayHeight ?? 88),
            ),
            child: Column(
              children: [
                if (_next != null)
                  FocusableButton(
                    onPressed: _loading ? null : () => _load(more: true),
                    child: OutlinedButton(
                      onPressed: _loading ? null : () => _load(more: true),
                      child: Text(t.fileSources.loadMore),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
