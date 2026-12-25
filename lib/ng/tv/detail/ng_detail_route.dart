import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/library/ng_library_prefs.dart';

import '../../../media/ids.dart';
import '../../../services/settings_service.dart';
import '../../../utils/platform_detector.dart';
import '../theme/ng_canvas.dart';
import 'ng_first_focus.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../navigation/ui_hooks.dart';
import '../../../utils/provider_extensions.dart';
import '../../core/detail/ng_detail_app_source.dart';
import '../../core/detail/ng_detail_controller.dart';
import '../../core/detail/ng_episode_controller.dart';
import '../../core/detail/ng_extras.dart';
import '../../core/detail/ng_person_app_source.dart';
import '../../core/detail/ng_person_controller.dart';
import '../debug/ng_legacy_detector.dart';
import 'ng_detail_actions.dart';
import 'ng_detail_states.dart';
import 'ng_episode_page.dart';
import 'ng_movie_page.dart';
import 'ng_offline_detail_page.dart';
import 'ng_person_page.dart';
import 'ng_season_page.dart';
import 'ng_refresh_on_return.dart';
import 'ng_theme_song.dart';
import 'ng_show_page.dart';

/// The kinds the NG detail pages draw; everything else keeps the existing screen.
bool ngDetailHandles(MediaItem item) => switch (item.kind) {
  MediaKind.movie || MediaKind.show || MediaKind.season || MediaKind.episode => true,
  _ => false,
};

PageRoute<T> _fade<T>(String name, Widget page) => PageRouteBuilder<T>(
  opaque: true,
  settings: RouteSettings(name: name),
  pageBuilder: (_, _, _) => PlatformDetector.isDesktopOS()
      ? NgCanvasScale(
          desktop: true,
          child: Stack(
            fit: StackFit.expand,
            children: [
              page,
              const Positioned(
                left: 4,
                top: 12,
                child: Material(
                  color: Colors.black54,
                  shape: CircleBorder(),
                  child: SizedBox.square(dimension: 40, child: BackButton(color: Colors.white)),
                ),
              ),
            ],
          ),
        )
      : page,
  transitionsBuilder: (_, animation, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic),
    child: child,
  ),
  transitionDuration: const Duration(milliseconds: 300),
  reverseTransitionDuration: const Duration(milliseconds: 300),
);

/// [UiHooks.detailRoute] for the new TV UI: the NG movie, show, season or episode page in a fade route, or null (the
/// existing screen) for other kinds. Downloaded items use the local detail page.
/// An online show requested with an episode opens that episode's page.
PageRoute<bool>? buildNgDetailRoute(DetailRouteRequest request) {
  if (!ngDetailHandles(request.metadata)) return null;
  if (request.isOffline) {
    return _fade<bool>(
      'ng-offline-detail',
      NgOfflineDetailPage(
        item: request.metadata,
        initialEpisodeId: request.initialEpisodeId,
        initialSeasonId: request.initialSeasonId,
      ),
    );
  }
  final item = request.metadata;
  final episodeId = request.initialEpisodeId;
  if (item.kind == MediaKind.episode) return ngEpisodeRoute(item);
  if (item.kind == MediaKind.show && episodeId != null) {
    return ngEpisodeRoute(
      MediaItem(
        id: episodeId,
        backend: item.backend,
        kind: MediaKind.episode,
        parentId: request.initialSeasonId,
        libraryId: item.libraryId,
        libraryTitle: item.libraryTitle,
        serverId: item.serverId,
        serverName: item.serverName,
      ).copyWith(
        grandparentId: item.id,
        grandparentTitle: item.displayTitle,
        grandparentThumbPath: item.thumbPath,
        grandparentArtPath: item.artPath,
        parentIndex: request.initialSeasonIndex,
      ),
    );
  }
  if (item.kind == MediaKind.season) return ngSeasonRoute(item);
  return _fade<bool>(
    'ng-detail',
    NgDetailPage(item: item, initialSeasonId: request.initialSeasonId, initialSeasonIndex: request.initialSeasonIndex),
  );
}

/// A season of the show [controller] holds, on the season page (it shares the show's data).
PageRoute<bool> ngSeasonRouteFor(NgDetailController controller, NgDetailActions actions) => _fade<bool>(
  'ng-season',
  NgThemeSong(
    item: controller.item,
    child: NgSurface(
      name: 'detail-season',
      child: NgFirstFocus(
        child: NgSeasonPage(controller: controller, actions: actions),
      ),
    ),
  ),
);

/// A season opened on its own (a link into a season): the show it belongs to loads first.
PageRoute<bool> ngSeasonRoute(MediaItem season, {NgDetailSource? source, NgDetailActions? actions}) => _fade<bool>(
  'ng-season',
  NgSeasonRoutePage(season: season, source: source, actions: actions ?? const AppDetailActions()),
);

PageRoute<bool> ngEpisodeRoute(MediaItem episode, {NgDetailSource? source, NgDetailActions? actions}) => _fade<bool>(
  'ng-episode',
  NgEpisodeRoutePage(item: episode, source: source, actions: actions ?? const AppDetailActions()),
);

/// [UiHooks.personRoute] for the new TV UI.
PageRoute<void>? buildNgPersonRoute(PersonRouteRequest request, {NgPersonSource? source, NgDetailActions? actions}) =>
    _fade<void>(
      'ng-person',
      NgPersonRoutePage(request: request, source: source, actions: actions ?? const AppDetailActions()),
    );

/// The NG title page: owns the controller, loads it, and pops with whether the watched state changed (the
/// contract of the existing detail route). Until more than the card is known it shows the loading state; a title
/// the server says is gone shows that state.
class NgDetailPage extends StatefulWidget {
  const NgDetailPage({
    super.key,
    required this.item,
    this.source,
    this.actions = const AppDetailActions(),
    this.initialSeasonId,
    this.initialSeasonIndex,
  });

  final MediaItem item;
  final String? initialSeasonId;
  final int? initialSeasonIndex;

  /// Replaces the app's media clients (tests).
  final NgDetailSource? source;
  final NgDetailActions actions;

  @override
  State<NgDetailPage> createState() => _NgDetailPageState();
}

class _NgDetailPageState extends State<NgDetailPage> {
  late final NgDetailController _controller = NgDetailController(
    item: widget.item,
    source: widget.source ?? AppDetailSource.of(context),
    initialSeasonId: widget.initialSeasonId,
    initialSeasonIndex: widget.initialSeasonIndex,
  );
  late bool _watchedAtOpen;
  NgExtras? _extras;
  bool _extrasStarted = false;

  @override
  void initState() {
    super.initState();
    _watchedAtOpen = _controller.watched;
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _extras?.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Once the server has listed the extras, the curated extras session starts from them.
  void _startExtras(BuildContext context) {
    if (_extrasStarted || !_controller.extrasLoaded) return;
    _extrasStarted = true;
    final extras = widget.actions.extras(context, _controller.item);
    extras?.setLibrary(_controller.item, _controller.extras);
    _extras = extras;
  }

  @override
  Widget build(BuildContext context) {
    return NgRefreshOnReturn(
      onReturn: () => unawaited(_controller.refreshProgress()),
      child: PopScope<bool>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          Navigator.of(context).pop(_controller.watched != _watchedAtOpen);
        },
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final c = _controller;
            _startExtras(context);
            if (c.isGone) return _gone(context, c.item);
            if (c.isLoading) return _loading(c.item);
            return NgThemeSong(
              item: c.item,
              child: c.isShow
                  ? NgSurface(
                      name: 'detail-show',
                      child: NgShowPage(controller: c, actions: widget.actions, extras: _extras),
                    )
                  : NgSurface(
                      name: 'detail-movie',
                      child: NgMoviePage(controller: c, actions: widget.actions, extras: _extras),
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _gone(BuildContext context, MediaItem item) => ngGoneSurface(context, item, widget.actions);

  Widget _loading(MediaItem item) => ngLoadingSurface(item);
}

/// The loading state (st-11) for [item].
Widget ngLoadingSurface(MediaItem item) => NgSurface(
  name: 'detail-loading',
  child: NgDetailLoading(
    title: item.kind == MediaKind.episode ? (item.grandparentTitle ?? item.displayTitle) : item.displayTitle,
    year: item.year,
    posterPath: item.thumbPath,
    serverId: item.serverId,
    serverName: item.serverName,
  ),
);

/// The "not on the server any more" state (st-12); Go back leaves the page (the row it came from refreshes).
/// "Look for it" and "Request it" show once [actions] says they are available (a library search, Seerr).
Widget ngGoneSurface(BuildContext context, MediaItem item, NgDetailActions actions) =>
    NgGoneSurface(item: item, actions: actions);

class NgGoneSurface extends StatefulWidget {
  const NgGoneSurface({super.key, required this.item, required this.actions});

  final MediaItem item;
  final NgDetailActions actions;

  @override
  State<NgGoneSurface> createState() => _NgGoneSurfaceState();
}

class _NgGoneSurfaceState extends State<NgGoneSurface> {
  NgGoneOffers _offers = NgGoneOffers.none;

  @override
  void initState() {
    super.initState();
    unawaited(_loadOffers());
  }

  Future<void> _loadOffers() async {
    NgGoneOffers offers;
    try {
      offers = await widget.actions.goneOffers(context, widget.item);
    } catch (_) {
      offers = NgGoneOffers.none;
    }
    if (mounted) setState(() => _offers = offers);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final lookFor = _offers.lookFor;
    final request = _offers.request;
    return NgSurface(
      name: 'detail-gone',
      child: NgDetailGone(
        title: item.kind == MediaKind.episode ? (item.grandparentTitle ?? item.displayTitle) : item.displayTitle,
        year: item.year,
        posterPath: item.thumbPath,
        serverId: item.serverId,
        serverName: item.serverName,
        onBack: () => Navigator.of(context).pop(true),
        onLookFor: lookFor == null ? null : () => lookFor(context),
        onRequest: request == null ? null : () => request(context),
      ),
    );
  }
}

/// The NG episode page with its loading and gone states.
class NgEpisodeRoutePage extends StatefulWidget {
  const NgEpisodeRoutePage({super.key, required this.item, this.source, this.actions = const AppDetailActions()});

  final MediaItem item;
  final NgDetailSource? source;
  final NgDetailActions actions;

  @override
  State<NgEpisodeRoutePage> createState() => _NgEpisodeRoutePageState();
}

class _NgEpisodeRoutePageState extends State<NgEpisodeRoutePage> {
  late final NgEpisodeController _controller = NgEpisodeController(
    item: widget.item,
    source: widget.source ?? AppDetailSource.of(context),
  );
  late bool _watchedAtOpen;

  @override
  void initState() {
    super.initState();
    _watchedAtOpen = _controller.watched;
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NgRefreshOnReturn(
      onReturn: () => unawaited(_controller.refreshProgress()),
      child: PopScope<bool>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          Navigator.of(context).pop(_controller.watched != _watchedAtOpen);
        },
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final c = _controller;
            if (c.isGone) return ngGoneSurface(context, c.item, widget.actions);
            if (c.isLoading) return ngLoadingSurface(c.item);
            return NgThemeSong(
              item: c.item,
              child: NgSurface(
                name: 'detail-episode',
                child: NgFirstFocus(
                  child: NgEpisodePage(controller: c, actions: widget.actions),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The NG season page for a season opened on its own: the show loads first, then the page shows the season.
class NgSeasonRoutePage extends StatefulWidget {
  const NgSeasonRoutePage({super.key, required this.season, this.source, this.actions = const AppDetailActions()});

  final MediaItem season;
  final NgDetailSource? source;
  final NgDetailActions actions;

  @override
  State<NgSeasonRoutePage> createState() => _NgSeasonRoutePageState();
}

class _NgSeasonRoutePageState extends State<NgSeasonRoutePage> {
  late final NgDetailSource _source = widget.source ?? AppDetailSource.of(context);
  NgDetailController? _controller;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    MediaItem? show;
    try {
      show = await _source.parent(widget.season);
    } catch (_) {
      // best-effort: the "gone" state below covers a show that cannot be had.
    }
    if (!mounted) return;
    if (show == null) {
      setState(() => _gone = true);
      return;
    }
    final c = NgDetailController(item: show, source: _source, initialSeasonId: widget.season.id);
    setState(() => _controller = c);
    unawaited(c.load());
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (_gone) return ngGoneSurface(context, widget.season, widget.actions);
    if (c == null) return ngLoadingSurface(widget.season);
    return NgThemeSong(
      item: c.item,
      child: NgSurface(
        name: 'detail-season',
        child: NgFirstFocus(
          child: NgSeasonPage(controller: c, actions: widget.actions),
        ),
      ),
    );
  }
}

/// The NG person page: the person's details and titles from the server the cast row came from.
class NgPersonRoutePage extends StatefulWidget {
  const NgPersonRoutePage({super.key, required this.request, this.source, this.actions = const AppDetailActions()});

  final PersonRouteRequest request;

  /// Replaces the app's media client (tests).
  final NgPersonSource? source;
  final NgDetailActions actions;

  @override
  State<NgPersonRoutePage> createState() => _NgPersonRoutePageState();
}

class _NgPersonRoutePageState extends State<NgPersonRoutePage> {
  late final NgPersonController _controller = NgPersonController(
    name: widget.request.name,
    // A person route can be pushed above the shell's preferences provider.
    mergeCopies:
        context.read<NgLibraryPrefs?>()?.mergeCopies ??
        SettingsService.instanceOrNull?.read(NgLibraryPrefs.mergePref) ??
        true,
    excludedLibraries:
        context.read<NgLibraryPrefs?>()?.excluded ??
        SettingsService.instanceOrNull?.read(NgLibraryPrefs.excludedPref).toSet() ??
        const {},
    thumbPath: widget.request.thumbPath,
    role: widget.request.characterName,
    thumbServerId: widget.request.serverId,
    serverName: widget.request.serverName,
    source:
        widget.source ??
        AppPersonSource(
          client: context.tryGetMediaClientForServer(serverIdOrNull(widget.request.serverId)),
          personId: widget.request.personId,
        ),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_controller.load());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NgSurface(
    name: 'detail-person',
    child: NgFirstFocus(
      child: NgPersonPage(controller: _controller, actions: widget.actions),
    ),
  );
}
