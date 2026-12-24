import '../../../utils/platform_detector.dart';
import 'dart:async';
import 'dart:math' as math;

import '../../../media/ids.dart';
import '../../../utils/provider_extensions.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_hub.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../mixins/refreshable.dart';
import '../../../mixins/tab_visibility_aware.dart';
import '../../../navigation/main_screen_scope.dart';
import '../../../media/media_library.dart';
import '../../../profiles/active_profile_provider.dart';
import '../../../providers/discover_provider.dart';
import '../../../providers/hidden_libraries_provider.dart';
import '../../../providers/libraries_provider.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../providers/offline_mode_provider.dart';
import '../../../screens/settings/home_layout_settings_screen.dart';
import '../../../services/settings_service.dart';
import '../../core/home/home_hero_prefs.dart';
import '../../../widgets/system_clock.dart';
import '../../core/home/app_home_data_port.dart';
import '../../core/home/home_cache.dart';
import '../../core/home/home_deduper.dart';
import '../../core/home/home_extras.dart';
import '../../core/home/home_feed.dart';
import '../../core/home/home_row.dart';
import '../../core/home/home_title_key.dart';
import '../../core/home/spotlight_picker.dart';
import '../../core/library/ng_library_data.dart';
import '../../core/library/ng_library_prefs.dart';
import '../../core/prefs/ng_prefs.dart';
import '../kit/ng_buttons.dart' show NgPill;
import '../kit/ng_states.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_frost.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_cloud_rail.dart';
import 'ng_home_actions.dart';
import 'ng_hero_band.dart';
import 'ng_home_cards.dart';
import 'ng_home_view_all.dart';
import 'ng_spotlight.dart';
import '../library/ng_library_screen.dart' show NgLibraryTabCache;

/// Next episodes from the show libraries' own Continue Watching hubs (Plex `tv.inprogress`): a show the viewer is
/// part way through, whose next episode the server-wide On Deck can leave out (it applies its own window). The
/// TV Shows page lists them, so Home's Keep watching takes them too: a finished episode is followed by the next
/// one (12-17).
class NgLibraryNextUp extends ChangeNotifier {
  NgLibraryNextUp(this._load);

  /// Loads the episodes; [force] skips the library pages' cache (back from playback, progress just changed).
  final Future<List<MediaItem>> Function({bool force}) _load;
  List<MediaItem> _items = const [];
  int _generation = 0;
  bool _disposed = false;

  List<MediaItem> get items => _items;

  Future<void> refresh({bool force = false}) async {
    final generation = ++_generation;
    try {
      final items = await _load(force: force);
      if (_disposed || generation != _generation) return;
      _items = List.unmodifiable(items);
      notifyListeners();
    } catch (_) {
      // best-effort: Keep watching still has the server's Continue Watching and On Deck.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A Next Up row too short to fill its row (under [min] cards) joins the Continue Watching row of the same server:
/// its episodes follow the titles in progress, instead of standing as a nearly empty row of their own. A longer
/// Next Up row, and a Home without Continue Watching, stay as the viewer ordered them.
List<HomeRow> ngFoldShortNextUp(List<HomeRow> rows, {int min = 4, List<MediaHub> hubs = const []}) {
  final updated = List<HomeRow>.of(rows);
  final removed = <int>{};
  for (var up = 0; up < rows.length; up++) {
    final short = rows[up];
    // A short preview can still lead to a longer list. Keep its View all tile.
    if (short.kind != HomeRowKind.keepWatching ||
        !short.nextUp ||
        short.items.length >= min ||
        NgHomeViewAll.hubFor(short, hubs)?.more == true) {
      continue;
    }
    final into = rows.indexWhere(
      (r) =>
          r.kind == HomeRowKind.keepWatching &&
          !r.nextUp &&
          r.shape == short.shape &&
          r.sourceServerId == short.sourceServerId &&
          r.sourceLibraryId == short.sourceLibraryId &&
          (r.sourceServerId != null || r.serverName == short.serverName),
    );
    if (into < 0) continue;
    final target = updated[into];
    final have = {for (final item in target.items) item.globalKey};
    final appended = short.items.where((item) => have.add(item.globalKey)).toList();
    updated[into] = target.copyWith(
      items: [...target.items, ...appended],
      foldedNextUp: {...target.foldedNextUp, for (final item in appended) item.globalKey},
    );
    removed.add(up);
  }
  if (removed.isEmpty) return rows;
  return [
    for (final (i, row) in updated.indexed)
      if (!removed.contains(i)) row,
  ];
}

/// The unwatched episodes of a library's Continue Watching hubs, one per show.
@visibleForTesting
List<MediaItem> ngLibraryNextUpEpisodes(List<MediaHub> hubs) {
  final seen = <String>{};
  return [
    for (final hub in hubs)
      if (_isLibraryContinueHub(hub))
        for (final item in hub.items)
          if (item.kind == MediaKind.episode && !item.hasActiveProgress && seen.add(homeTitleKey(item))) item,
  ];
}

bool _isLibraryContinueHub(MediaHub hub) {
  final key = '${hub.identifier ?? ''} ${hub.id} ${hub.title}'.toLowerCase();
  return key.contains('inprogress') || key.contains('continue') || key.contains('ondeck') || key.contains('on deck');
}

/// [onDeck] then the [extra] episodes of shows it does not already hold.
@visibleForTesting
List<MediaItem> ngMergeKeepWatching(List<MediaItem> onDeck, List<MediaItem> extra) {
  if (extra.isEmpty) return onDeck;
  final seen = {for (final item in onDeck) homeTitleKey(item)};
  final added = [
    for (final item in extra)
      if (seen.add(homeTitleKey(item))) item,
  ];
  return added.isEmpty ? onDeck : [...onDeck, ...added];
}

/// Adapts `DiscoverProvider` (Keith's Home data: Continue Watching / Next Up and the server hubs) to the feed.
class DiscoverShelfSource implements HomeShelfSource {
  DiscoverShelfSource(this.discover, {this.nextUp});

  final DiscoverProvider discover;

  /// Next episodes from the show libraries, appended to Continue Watching.
  final NgLibraryNextUp? nextUp;

  List<MediaItem>? _base;
  List<MediaItem>? _extra;
  List<MediaItem> _merged = const [];

  /// The same list instance until either part changes: the feed rebuilds only on a new list.
  @override
  List<MediaItem> get onDeck {
    final base = discover.onDeck;
    final extra = nextUp?.items ?? const <MediaItem>[];
    if (!identical(base, _base) || !identical(extra, _extra)) {
      _base = base;
      _extra = extra;
      // While Continue Watching itself is still out, wait for it: the extra row alone would flash first.
      _merged = base.isEmpty && discover.isLoading ? base : ngMergeKeepWatching(base, extra);
    }
    return _merged;
  }

  @override
  List<MediaHub> get hubs => discover.hubs;

  @override
  bool get isOnDeckLoading => discover.isLoading;

  @override
  bool get areHubsLoading => discover.areHubsLoading;

  @override
  Future<void> load() {
    unawaited(nextUp?.refresh());
    return discover.load();
  }

  @override
  void addListener(VoidCallback listener) {
    discover.addListener(listener);
    nextUp?.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    discover.removeListener(listener);
    nextUp?.removeListener(listener);
  }
}

/// Focus keys of Home.
abstract final class NgHomeKeys {
  static final NgFocusKey root = NgFocusKey('home');

  /// A control of the Home state block (offline, empty).
  static NgFocusKey state(int index) => root.child('state-$index');

  static NgFocusKey row(HomeRow row) => root.child('row:${_segment(row.id)}');

  static NgFocusKey item(HomeRow homeRow, MediaItem item) => row(homeRow).child('item:${_segment(item.globalKey)}');

  static String _segment(String value) => value.replaceAll('/', '_');
}

/// The new TV Home (TV-SPEC §9, Home v2): a rotating spotlight, then Keep watching, Just added, New episodes,
/// the Home v2 rows (because you watched, seasonal, genres, collections, highly rated not seen) between them and
/// the server's hubs, and discovery last; painted from the cache first. It plays the Home tab's part for the
/// shell: refresh on return, full refresh after a rebind, and focus on the first Keep watching card when opened
/// from the rail.
///
/// The extra rows load lazily, three at a time as focus nears the end of what is shown. All rows are
/// de-duplicated together: a title shows in at most one row besides Keep watching. The spotlight rotates every
/// [NgTokens.heroInterval] only while focus is in the rows and the remote has been idle, never while focus is
/// on it, and stops after [NgTokens.heroCycles] rounds.
class NgHomeScreen extends StatefulWidget {
  const NgHomeScreen({super.key, this.feed, this.extras, this.actions, this.showClock = true, this.clock});

  /// Overrides the feed (tests); by default one over `DiscoverProvider` with the on-device cache.
  final HomeFeed? feed;

  /// Overrides the Home v2 rows (tests); by default loaded from the servers. Null with an injected [feed] means
  /// no extra rows.
  final HomeExtras? extras;
  final NgHomeActions? actions;
  final bool showClock;

  /// The time source for the spotlight's idle rule (tests); defaults to the wall clock.
  final DateTime Function()? clock;

  /// Sort order of a base row among the extra rows ([HomeExtraKind.order]): Keep watching 0, movies 10,
  /// episodes and shows 20, server hubs from 100.
  static int baseOrder(HomeRow row, int hubIndex) => switch (row.kind) {
    HomeRowKind.keepWatching => 0,
    HomeRowKind.justAddedMovies => 10,
    HomeRowKind.newEpisodes => 20,
    HomeRowKind.justAddedShows => 21,
    _ => 100 + hubIndex,
  };

  /// Base rows and extra rows in order, de-duplicated together against the spotlight.
  /// The solid page tone (12-10: the page vignette is gone; see [NgWarmVignette]).
  static const Color pageTone = Color(0xFF07080B);

  static List<HomeRow> compose(List<HomeRow> base, List<HomeExtraRow> extras, {List<MediaItem> spotlight = const []}) {
    if (extras.isEmpty) return base;

    final ordered = <(int, int, HomeRow)>[];
    var hub = 0;
    for (var i = 0; i < base.length; i++) {
      final row = base[i];
      final order = baseOrder(row, hub);
      if (order >= 100) hub++;
      ordered.add((order, i, row));
    }
    for (var i = 0; i < extras.length; i++) {
      ordered.add((extras[i].order, base.length + i, extras[i].row));
    }
    ordered.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    return dedupeHomeRows(
      [for (final entry in ordered) entry.$3],
      heroKeys: {for (final item in spotlight) homeTitleKey(item)},
      maxRows: 24,
    );
  }

  @override
  State<NgHomeScreen> createState() => NgHomeScreenState();
}

class NgHomeScreenState extends State<NgHomeScreen>
    with Refreshable, ManualRefreshable, FullRefreshable, TabVisibilityAware, FocusableTab {
  late final HomeFeed _feed;
  Listenable? _homeSettings;
  void _preferencesChanged() {
    if (!mounted) return;
    _follow.release();
    setState(_compose);
  }

  late final bool _ownsFeed;
  HomeExtras? _extras;

  /// The spotlight picks: the feed's, or, when history and hubs give none (a new profile), picks from the
  /// library-wide extra rows so Home is never bare.
  List<MediaItem> _spotlight = const [];
  String _seed = 'default';
  bool _ownsExtras = false;
  int _extrasWanted = 0;
  List<HomeRow> _rows = const [];

  /// Automatic spotlight steps since the picks last changed; rotation stops at picks x [NgTokens.heroCycles].
  int _autoSteps = 0;
  String _spotlightSignature = '';
  late final NgHomeActions _actions = NgCloudHomeActions.wrap(widget.actions ?? const AppHomeActions(), _cloud);
  NgCloudFeed? _cloud;
  DiscoverProvider? _discover;
  NgLibraryNextUp? _nextUp;
  LibrariesProvider? _libraries;
  String _showLibraryKeys = '';

  /// The libraries usually land after Home's first load: ask again once the show libraries are known (or change).
  void _onLibraries() {
    final libraries = _libraries;
    if (libraries == null || !mounted) return;
    final keys = [
      for (final library in libraries.libraries)
        if (library.kind == MediaKind.show) library.globalKey,
    ].join(',');
    if (keys == _showLibraryKeys) return;
    _showLibraryKeys = keys;
    if (keys.isNotEmpty) unawaited(_nextUp?.refresh());
  }

  /// The show libraries' Continue Watching hubs, from the library pages' cache when warm (fetching fills it, so
  /// opening TV Shows next is instant). At most three libraries, the order the rail lists them.
  Future<List<MediaItem>> _loadLibraryNextUp({bool force = false}) async {
    if (!mounted) return const [];
    final hidden = context.read<HiddenLibrariesProvider>().hiddenLibraryKeys;
    final shows = context
        .read<LibrariesProvider>()
        .libraries
        .where((library) => library.kind == MediaKind.show && !hidden.contains(library.globalKey))
        .take(3)
        .toList();
    if (shows.isEmpty) return const [];
    final data = AppLibraryData(context.read<MultiServerProvider>());
    final result = <MediaItem>[];
    for (final library in shows) {
      try {
        result.addAll(ngLibraryNextUpEpisodes(await NgLibraryTabCache.hubsForLibrary(data, library, force: force)));
      } catch (_) {
        // best-effort: one library failing leaves the others.
      }
    }
    return result;
  }

  final NgHeroFollow _follow = NgHeroFollow();

  Future<MediaItem?> _resolveLogo(MediaItem item) {
    final id = item.serverId;
    if (id == null || !mounted) return Future.value();
    return context.tryGetMediaClientForServer(ServerId(id))?.fetchItem(item.id) ?? Future.value();
  }

  final NgHeroSync _heroSync = NgHeroSync();
  final GlobalKey<NgBandRowsState> _band = GlobalKey();
  int _heroIndex = 0;

  int _visibleRows = 4;
  bool _tabVisible = true;
  late DateTime _lastInput;

  /// Home was asked for its first focus before Keep watching had loaded; it takes it when the row lands,
  /// unless the viewer has pressed a key since.
  bool _wantsFirstFocus = false;

  /// Back from playback with the ring on a Keep watching card: the title just played moves to slot 1 when the row
  /// reorders, so the ring goes to slot 1 with it (not on to slot 2 with the same title), and the hero follows.
  String? _keepWatchingFirstBefore;

  /// The Keep watching title the ring was on when Home was left (the player or a page opened over it). The cards
  /// are index-based, so after the row reorders Flutter hands the ring back to the same slot with ANOTHER title
  /// (the one just played having moved to slot 1, off the left of a row scrolled to its 4th card). Each feed pass
  /// until a key is pressed puts the ring back on this title, wherever the row now has it.
  String? _returnTitle;

  /// The card the ring is on in any row, noted on leaving Home and on each feed pass, until a key is pressed. A row
  /// can drop out for a moment while Home refreshes after playback (Next Up does); Flutter then hands the ring to
  /// the card focused before, which may be scrolled off the screen. [_returnLost] says that has happened.
  ({String row, int rowIndex, String item})? _returnCard;
  bool _returnLost = false;
  Timer? _rotation;

  /// The active profile's binding state, for the feed's one retry after a re-bind settles.
  ActiveProfileProvider? _profiles;
  final ValueNotifier<bool> _binding = ValueNotifier(false);

  static const _rowsPerStep = 3;

  @override
  void initState() {
    super.initState();
    _lastInput = _now();
    // Every key counts as input, including the ones a card or the rail handles (they never bubble up here).
    HardwareKeyboard.instance.addHandler(_onAnyKey);
    final injected = widget.feed;
    _ownsFeed = injected == null;
    if (injected == null) _cloud = NgCloudFeed.of(context)..addListener(_onExtras);
    if (injected != null) {
      _feed = injected;
    } else {
      final discover = context.read<DiscoverProvider>();
      _discover = discover;
      final profiles = context.read<ActiveProfileProvider?>();
      _profiles = profiles;
      if (profiles != null) {
        _binding.value = profiles.isBinding;
        profiles.addListener(_onProfiles);
      }
      final profileId = profiles?.activeId ?? 'default';
      _seed = profileId;
      _feed = HomeFeed(
        binding: _binding,
        configured: true,
        source: DiscoverShelfSource(discover, nextUp: _nextUp = NgLibraryNextUp(_loadLibraryNextUp)),
        cache: const FileHomeCacheStore(),
        profileKey: profileId,
        titles: HomeRowTitles(
          keepWatching: t.ng.keepWatching,
          justAddedMovies: t.ng.justAddedMovies,
          newEpisodes: t.ng.newEpisodes,
          justAddedShows: t.ng.justAddedShows,
        ),
      );
      unawaited(discover.load());
      try {
        _libraries = context.read<LibrariesProvider>()..addListener(_onLibraries);
      } on ProviderNotFoundException {
        // No libraries above Home (a test shell): Keep watching is the server's rows only.
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _onLibraries());
      _extras = _defaultExtras(profileId);
      _ownsExtras = _extras != null;
    }
    _extras ??= widget.extras;
    _extras?.addListener(_onExtras);
    final settings = SettingsService.instanceOrNull;
    if (settings != null) {
      _homeSettings = Listenable.merge([
        settings.listenable(SettingsService.showHomeBackdrop),
        settings.listenable(SettingsService.showHeroSection),
        settings.listenable(SettingsService.tvCornerSpotlightBackdrop),
        settings.listenable(SettingsService.heroCardTapAction),
        settings.listenable(SettingsService.managedHubHeroOverrides),
        settings.listenable(SettingsService.homeSections),
        settings.listenable(SettingsService.continueWatchingOnHome),
        settings.listenable(SettingsService.nextUpOnHome),
        settings.listenable(SettingsService.showServerNameOnHubs),
        settings.listenable(SettingsService.hideSpoilers),
        settings.listenable(SettingsService.tvFullCardLayout),
        settings.listenable(SettingsService.libraryDensity),
        settings.listenable(SettingsService.episodePosterMode),
        settings.listenable(SettingsService.gridSpacing),
        settings.listenable(SettingsService.showWatchedIndicators),
        settings.listenable(SettingsService.showUnwatchedCount),
      ])..addListener(_preferencesChanged);
    }
    _feed.addListener(_onFeed);
    unawaited(_feed.start());
    _compose();
    _rotation = Timer.periodic(NgTokens.tv.heroInterval, (_) => _maybeRotate());
    _follow.resolveLogo = _resolveLogo;
    _follow.addListener(_onFollow);
  }

  bool _followingLast = false;

  /// The hero follows the focused card through its own listeners (below); the page (the rows) rebuilds only when
  /// following starts or stops, because that moves the rows' top.
  void _onFollow() {
    final following = _follow.item != null;
    if (mounted && following != _followingLast) setState(() {});
  }

  HomeExtras? _defaultExtras(String profileId) {
    final servers = context.read<MultiServerProvider?>();
    final libraries = context.read<LibrariesProvider?>();
    if (servers == null || libraries == null) return null;
    final hidden = context.read<HiddenLibrariesProvider?>();
    final prefs = context.read<NgLibraryPrefs?>();
    List<MediaLibrary> visible() => visibleMediaLibraries(
      libraries.libraries,
      hiddenKeys: hidden?.hiddenLibraryKeys ?? const {},
      hideEmpty: SettingsService.instanceOrNull?.read(SettingsService.hideEmptyLibraries) ?? false,
    );
    return HomeExtras(
      port: AppHomeDataPort(servers: servers, libraries: visible, groupsFor: prefs?.groupsFor),
      words: HomeExtrasWords(
        becauseYouWatched: (title) => t.ng.becauseYouWatched(title: title),
        genreForYou: (genre) => t.ng.genreForYou(genre: genre),
        collections: t.ng.collections,
        topRated: t.ng.topRated,
        seasonal: (id) => switch (id) {
          'christmas' => t.ng.forDecember,
          'halloween' => t.ng.forHalloween,
          'thanksgiving' => t.ng.forThanksgiving,
          'valentines' => t.ng.forValentines,
          _ => t.ng.forSummer,
        },
        discovery: t.ng.somethingDifferent,
      ),
      seed: profileId,
    );
  }

  void _onExtras() {
    if (!mounted) return;
    setState(_compose);
  }

  /// Rebuilds the shown rows from the feed and the extra rows.
  void _compose() {
    final model = _feed.model;
    final extraRows = _extras?.rows ?? const <HomeExtraRow>[];
    // The feed's picks, topped up to six from the library-wide extra rows (a profile with thin hubs still gets the
    // S2 pager: one lone pick left the hero without its dots).
    final settings = SettingsService.instanceOrNull;
    final continuing = settings?.read(SettingsService.continueWatchingOnHome) ?? true;
    final nextUp = settings?.read(SettingsService.nextUpOnHome) ?? true;
    final hiddenDeck = {
      for (final item in _feed.source.onDeck)
        if (!(item.hasActiveProgress ? continuing : nextUp)) item.globalKey,
    };
    final picks = [
      for (final item in model.spotlight)
        if (!hiddenDeck.contains(item.globalKey)) item,
    ];
    if (picks.length < 6) {
      final have = {for (final item in picks) homeTitleKey(item)};
      final more = pickSpotlight(
        [
          for (final extra in extraRows)
            for (final item in extra.row.items)
              if ((item.kind == MediaKind.movie || item.kind == MediaKind.show) && !have.contains(homeTitleKey(item)))
                item,
        ],
        day: _now(),
        seed: _seed,
        count: 6 - picks.length,
      );
      picks.addAll(more);
    }
    _spotlight = picks;
    final posterMode = settings?.read(SettingsService.episodePosterMode) ?? EpisodePosterMode.episodeThumbnail;
    final shown = <HomeRow>[];
    for (var row in model.rows) {
      if (row.kind == HomeRowKind.keepWatching) {
        final items = row.items.where((item) => item.hasActiveProgress ? continuing : nextUp).toList();
        if (items.isEmpty) continue;
        row = row.copyWith(items: items);
      }
      if (posterMode != EpisodePosterMode.episodeThumbnail && row.items.any((item) => item.kind == MediaKind.episode)) {
        row = row.copyWith(shape: HomeCardShape.poster);
      }
      shown.add(row);
    }
    final base = ngFoldShortNextUp(shown, hubs: _feed.source.hubs);
    if (_feed.configured) {
      final reserved = {
        for (final row in base)
          for (final item in row.items) homeTitleKey(item),
        for (final item in _spotlight) homeTitleKey(item),
      };
      final recommendations = dedupeHomeRows([for (final extra in extraRows) extra.row], heroKeys: reserved);
      _rows = [...base, ...recommendations];
    } else {
      _rows = NgHomeScreen.compose(base, extraRows, spotlight: _spotlight);
    }
    _rows = _cloud?.insertInto(_rows) ?? _rows;
    final signature = _spotlight.map((item) => item.globalKey).join('|');
    if (signature != _spotlightSignature) {
      _spotlightSignature = signature;
      _autoSteps = 0;
    }
    // The first extra rows start once Home has something to show, or once history and hubs came back
    // empty (a new profile still gets a full Home from library-wide rows).
    if (_extrasWanted == 0 && _extras != null && (model.rows.isNotEmpty || !_feed.isWaiting)) _wantMoreExtras();
  }

  /// Extra rows asked for whose load has not started yet (the request runs in a microtask).
  bool _extrasPending = false;

  void _wantMoreExtras() {
    final extras = _extras;
    if (extras == null || _extrasWanted >= extras.plan.length) return;
    _extrasWanted += _rowsPerStep;
    final wanted = _extrasWanted;
    _extrasPending = true;
    // Outside the build: loading notifies synchronously.
    scheduleMicrotask(() {
      _extrasPending = false;
      if (mounted) unawaited(extras.ensureLoaded(wanted));
    });
  }

  DateTime _now() => (widget.clock ?? DateTime.now)();

  bool _onAnyKey(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _lastInput = _now();
      _wantsFirstFocus = false;
      // Keys pressed in the player over Home (Back, seeking) are not the viewer steering Home: they must not
      // forget which title to come back to.
      if (_tabVisible) {
        _keepWatchingFirstBefore = null;
        _returnTitle = null;
        _returnCard = null;
        _returnLost = false;
      }
    }
    return false;
  }

  void _onProfiles() {
    final profiles = _profiles;
    if (profiles != null) _binding.value = profiles.isBinding;
  }

  @override
  void dispose() {
    _rotation?.cancel();
    _follow.dispose();
    _heroSync.dispose();
    HardwareKeyboard.instance.removeHandler(_onAnyKey);
    _homeSettings?.removeListener(_preferencesChanged);
    _feed.removeListener(_onFeed);
    if (_ownsFeed) _feed.dispose();
    _libraries?.removeListener(_onLibraries);
    _nextUp?.dispose();
    _extras?.removeListener(_onExtras);
    if (_ownsExtras) _extras?.dispose();
    _cloud?.dispose();
    _profiles?.removeListener(_onProfiles);
    _binding.dispose();
    super.dispose();
  }

  void _onFeed() {
    if (!mounted) return;
    final focused = FocusManager.instance.primaryFocus?.context;
    final hadFocus = focused != null && focused.findAncestorStateOfType<NgHomeScreenState>() == this;
    if (hadFocus && _tabVisible) _returnCard ??= _focusedCard();
    setState(() {
      final picks = _spotlight.length;
      if (_heroIndex >= picks) _heroIndex = 0;
      _compose();
    });
    final rows = _rows;
    final before = _keepWatchingFirstBefore;
    final keep = rows.isNotEmpty && rows.first.kind == HomeRowKind.keepWatching && rows.first.items.isNotEmpty
        ? rows.first
        : null;
    final back = _returnTitle;
    if (back != null && keep != null) {
      final at = keep.items.indexWhere((item) => item.globalKey == back);
      if (at >= 0) {
        // The title just played: the ring goes back to it (slot 1 when the server now lists it first), and the
        // hero shows it.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _tabVisible && _returnTitle == back) _refocusKeepWatching(keep, at);
        });
        return;
      }
    }
    if (keep != null && ((before != null && keep.items.first.globalKey != before) || (back != null))) {
      // The title is gone from the row (finished, or the server dropped it) or the row's head changed under the
      // ring: slot 1 takes it, and the hero with it.
      _keepWatchingFirstBefore = null;
      _returnTitle = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tabVisible) _refocusKeepWatching(keep, 0);
      });
      return;
    }
    if (_settleReturnCard()) return;
    if (hadFocus && !_wantsFirstFocus) {
      // The focused card may be gone (removed from Keep watching): focus must land on a neighbour, never get lost.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_tabVisible) return;
        final primary = FocusManager.instance.primaryFocus;
        if (primary == null || primary is FocusScopeNode) focusActiveTabIfReady();
      });
    }
    if (_wantsFirstFocus && (_spotlight.isNotEmpty || (rows.isNotEmpty && rows.first.items.isNotEmpty))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_wantsFirstFocus || !_tabVisible) return;
        final primary = FocusManager.instance.primaryFocus;
        final inHome = primary?.context?.findAncestorStateOfType<NgHomeScreenState>() == this;
        if (primary == null || primary is FocusScopeNode || inHome) focusActiveTabIfReady();
      });
    }
  }

  /// The ring goes to card [at] of the Keep watching row [keep] (the row scrolls to it) and the hero follows it, so
  /// the hero never names a title the ring is not on.
  void _refocusKeepWatching(HomeRow keep, int at) {
    final controller = NgFocusScope.maybeOf(context);
    if (controller == null) return;
    final item = keep.items[at];
    final target = NgHomeKeys.item(keep, item);
    _follow.markNavigated();
    if (at == 0) _band.currentState?.jumpTop(rowId: keep.id);
    if (controller.focusedKey == target) {
      // Already on it: no focus event will tell the hero, so tell it here.
      _follow.follow(item, keep.items, at);
    } else if (!controller.focus(target)) {
      focusActiveTabIfReady();
    }
  }

  ({String row, int rowIndex, String item})? _focusedCard() {
    final focused = NgFocusScope.maybeOf(context)?.focusedKey;
    if (focused == null) return null;
    for (final (r, row) in _rows.indexed) {
      if (!focused.isWithin(NgHomeKeys.row(row))) continue;
      for (final item in row.items) {
        if (focused == NgHomeKeys.item(row, item)) return (row: row.id, rowIndex: r, item: item.globalKey);
      }
    }
    return null;
  }

  /// Once [_returnCard] has dropped out of the rows, the ring goes to the same title in another row, else to the row
  /// now in its place, and back to the card when it returns. True when it took care of the ring.
  bool _settleReturnCard() {
    final card = _returnCard;
    final rows = _rows;
    if (card == null || _wantsFirstFocus || rows.isEmpty) return false;
    var r = rows.indexWhere((row) => row.id == card.row && row.items.any((item) => item.globalKey == card.item));
    if (r >= 0) {
      if (!_returnLost) return false;
      // Back while the player is still open: the ring is put on it when Home shows again.
      if (_tabVisible) _returnLost = false;
    } else {
      _returnLost = true;
      r = rows.indexWhere((row) => row.items.any((item) => item.globalKey == card.item));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_tabVisible || _returnCard != card) return;
      final primary = FocusManager.instance.primaryFocus;
      final inHome = primary?.context?.findAncestorStateOfType<NgHomeScreenState>() == this;
      if (primary != null && primary is! FocusScopeNode && !inHome) return;
      final controller = NgFocusScope.maybeOf(context);
      if (controller == null) return;
      _follow.markNavigated();
      final band = _band.currentState;
      if (r < 0) {
        band?.focusRow(math.min(card.rowIndex, rows.length - 1));
        return;
      }
      final item = rows[r].items.firstWhere((item) => item.globalKey == card.item);
      band?.scrollToRow(r);
      if (!controller.focus(NgHomeKeys.item(rows[r], item))) band?.focusRow(r);
    });
    return true;
  }

  // ---- Shell capabilities ----

  @override
  void refresh() {
    // Back from a page: focus has usually not come back yet, so what was remembered on leaving stands.
    _rememberKeepWatchingFocus(keepRemembered: true);
    final discover = _discover;
    if (discover == null) return;
    unawaited(_nextUp?.refresh(force: true));
    if (discover.refreshIfStale()) return;
    unawaited(discover.refreshContinueWatching());
  }

  void _rememberKeepWatchingFocus({bool keepRemembered = false}) {
    final focused = NgFocusScope.maybeOf(context)?.focusedKey;
    final first = _rows.isEmpty ? null : _rows.first;
    final onRow =
        focused != null &&
        first != null &&
        first.kind == HomeRowKind.keepWatching &&
        first.items.isNotEmpty &&
        focused.isWithin(NgHomeKeys.row(first));
    if (!onRow) {
      if (!keepRemembered) {
        _keepWatchingFirstBefore = null;
        _returnTitle = null;
      }
      return;
    }
    _keepWatchingFirstBefore = first.items.first.globalKey;
    _returnTitle = null;
    for (final item in first.items) {
      if (focused == NgHomeKeys.item(first, item)) _returnTitle = item.globalKey;
    }
  }

  @override
  void manualRefresh() {
    _resetExtras();
    unawaited(_discover?.refreshNow());
  }

  @override
  void fullRefresh() {
    _resetExtras();
    unawaited(_feed.source.load());
  }

  void _resetExtras() {
    final extras = _extras;
    if (extras == null) return;
    extras.reset();
    _extrasWanted = 0;
    _compose();
  }

  @override
  void primeRefresh() {
    if (_discover?.isLoadInFlight ?? false) return;
    fullRefresh();
  }

  @override
  void onTabShown() {
    _tabVisible = true;
    if (_returnLost) _settleReturnCard();
    _discover?.refreshIfStale();
  }

  @override
  void onTabHidden() {
    // Leaving Home (the player or a page opens over it): note the card the ring is on, before focus goes.
    _rememberKeepWatchingFocus();
    _returnCard = _focusedCard();
    _returnLost = false;
    _tabVisible = false;
  }

  /// Back to the top: the first card of the first row (Nick 12-11: Home starts on Keep watching, not the hero's
  /// Play), else the hero's Play while no row has loaded.
  @override
  void focusActiveTabIfReady() {
    _returnCard = null;
    _returnLost = false;
    _follow.release();
    final controller = NgFocusScope.maybeOf(context);
    if (controller == null) return;
    final rows = _rows;
    final first = rows.isNotEmpty && rows.first.items.isNotEmpty ? rows.first : null;
    _band.currentState?.jumpTop(rowId: rows.isNotEmpty ? rows.first.id : null);
    if (first != null && controller.focus(NgHomeKeys.item(first, first.items.first))) {
      // Another row first (Keep watching still out): the ring moves up when Keep watching lands, until a key is pressed.
      _wantsFirstFocus = first.kind != HomeRowKind.keepWatching;
      return;
    }
    // Nothing to land on yet: wait for the first row (or the picks) and take the ring then.
    _wantsFirstFocus = true;
    if (_showHero && _spotlight.isNotEmpty && controller.focus(NgSpotlightKeys.play)) return;
    if (rows.isNotEmpty) {
      controller.focusRegion(NgHomeKeys.row(rows.first));
    } else if (!controller.focus(NgHomeKeys.state(0)) && _showHero) {
      controller.focusRegion(NgSpotlightKeys.region);
    }
  }

  /// Nothing to show and nothing loading: offline (Downloads and Reconnect) or empty (Refresh).
  Widget _stateBlock(BuildContext context, double left) {
    final scope = MainScreenFocusScope.of(context, listen: false);
    final offline = context.read<OfflineModeProvider?>()?.isOffline ?? false;
    final settings = SettingsService.instanceOrNull;
    final hiddenRows =
        !offline &&
        (_feed.source.onDeck.isNotEmpty ||
            _feed.source.hubs.isNotEmpty ||
            settings?.read(SettingsService.continueWatchingOnHome) == false ||
            settings?.read(SettingsService.nextUpOnHome) == false);
    final words = t.ng.b11.home;
    final actions = <Widget>[
      if (offline) ...[
        if (scope?.openDownloads != null)
          NgPill(
            key: const ValueKey('ng-home-downloads'),
            label: words.downloads,
            icon: 'download',
            focusKey: NgHomeKeys.state(0),
            onPressed: scope!.openDownloads!,
          ),
        if (scope?.reconnect != null)
          NgPill(
            key: const ValueKey('ng-home-reconnect'),
            label: words.reconnect,
            icon: 'refresh',
            focusKey: NgHomeKeys.state(scope?.openDownloads != null ? 1 : 0),
            onPressed: scope!.reconnect!,
          ),
      ] else ...[
        if (hiddenRows)
          NgPill(
            key: const ValueKey('ng-home-layout'),
            label: t.ng.s3.set.home.rowsOnHome,
            focusKey: NgHomeKeys.state(0),
            onPressed: () => unawaited(
              Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const HomeLayoutSettingsScreen())),
            ),
          ),
        NgPill(
          key: const ValueKey('ng-home-refresh'),
          label: t.common.refresh,
          icon: 'refresh',
          focusKey: NgHomeKeys.state(hiddenRows ? 1 : 0),
          onPressed: manualRefresh,
        ),
      ],
    ];
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final controller = NgFocusScope.maybeOf(context);
        if (event.logicalKey == LogicalKeyboardKey.arrowRight && actions.length > 1) {
          controller?.focus(NgHomeKeys.state(1));
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          if (controller?.focusedKey == NgHomeKeys.state(1)) {
            controller?.focus(NgHomeKeys.state(0));
            return KeyEventResult.handled;
          }
          MainScreenFocusScope.focusSidebarOf(context);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Padding(
        padding: EdgeInsets.only(left: left, top: 24),
        child: Align(
          alignment: Alignment.topLeft,
          child: NgStateBlock(
            icon: offline ? 'alert' : 'inbox',
            kind: offline ? NgStateKind.offline : NgStateKind.empty,
            title: offline
                ? words.offlineTitle
                : hiddenRows
                ? t.homeLayout.noRowsHere
                : t.discover.addMediaToLibraries,
            body: offline ? words.offlineBody : null,
            actions: actions,
          ),
        ),
      ),
    );
  }

  // ---- Spotlight ----

  void _step(int delta) {
    final picks = _spotlight.length;
    if (picks < 2) return;
    setState(() => _heroIndex = (_heroIndex + delta) % picks);
  }

  /// Whether focus is on Home's own page (the hero's Play, Details or a row; not the rail or a panel). At rest the ring
  /// is on the hero Play (R9 P8). The picks rotate there too, but not while Play or Details itself has focus.
  bool get _focusInRows {
    final focused = NgFocusScope.maybeOf(context)?.focusedKey;
    if (focused == null) return false;
    return focused.isWithin(NgHomeKeys.root);
  }

  void _maybeRotate() {
    if (!mounted || !_tabVisible) return;
    final picks = _spotlight.length;
    if (picks < 2 || _autoSteps >= picks * NgTokens.tv.heroCycles) return;
    final item = _spotlight[_heroIndex.clamp(0, picks - 1)];
    final owner = _rows.where((row) => row.hero && row.items.any((e) => e.globalKey == item.globalKey)).firstOrNull;
    if (!ngSpotlightMayAutoSlide(SettingsService.instanceOrNull, rowAutoSlide: owner?.heroAutoSlide)) return;
    if (!_focusInRows || _follow.item != null) return;
    // Play or Details has focus: what the viewer read is what OK starts, so the pick holds still (usability a58).
    final focused = NgFocusScope.maybeOf(context)?.focusedKey;
    if (focused == NgSpotlightKeys.play || focused == NgSpotlightKeys.details) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (_now().difference(_lastInput) < NgTokens.tv.heroIdle) return;
    _autoSteps++;
    _step(1);
  }

  /// Automatic spotlight steps taken (tests).
  @visibleForTesting
  int get autoSteps => _autoSteps;

  /// The rows shown, in order (tests).
  @visibleForTesting
  List<HomeRow> get rows => _rows;

  bool _onSpotlightKey(NgSpotlightKey key) {
    final picks = _spotlight;
    final item = picks.isEmpty ? null : picks[_heroIndex.clamp(0, picks.length - 1)];
    switch (key) {
      case NgSpotlightKey.down:
        final rows = _rows;
        if (rows.isEmpty) return true;
        return _focusRow(0);
      case NgSpotlightKey.left:
        MainScreenFocusScope.focusSidebarOf(context);
        return true;
      case NgSpotlightKey.play:
        if (item != null) _actions.play(context, item);
        return true;
      case NgSpotlightKey.details:
        if (item != null) _actions.details(context, item);
        return true;
      case NgSpotlightKey.menu:
        return false;
    }
  }

  // ---- Rows ----

  bool _focusRow(int index) {
    final rows = _rows;
    if (index < 0 || index >= rows.length) return false;
    _ensureRowsVisible(index);
    return _band.currentState?.focusRow(index) ?? false;
  }

  void _ensureRowsVisible(int focusedRow) {
    final total = _rows.length;
    if (focusedRow >= _visibleRows - 2 && _visibleRows < total) {
      setState(() => _visibleRows = (_visibleRows + _rowsPerStep).clamp(0, total));
    }
    // Near the end of what is loaded: the next extra rows.
    if (focusedRow >= total - 3) _wantMoreExtras();
  }

  /// The card size of a Home row in the band: Plex-size posters (R7 R3, Nick's reference photo).
  static Size cardSize(HomeRow row, NgTokens tokens) => NgHomeCard.bandSizeOf(row.shape, tokens);

  /// The keys the band leaves to Home: select, play, menu, Left on a first card, Up on the first row.
  bool _onBandKey(int rowIndex, int itemIndex, NgCardKey key) {
    final row = _rows[rowIndex];
    final item = row.items[itemIndex];
    final controller = NgFocusScope.of(context);
    switch (key) {
      case NgCardKey.left:
        MainScreenFocusScope.focusSidebarOf(context);
        return true;
      case NgCardKey.up:
        _follow.release();
        if (_showHero && _spotlight.isNotEmpty) {
          _band.currentState?.animateTop();
          // While the hero follows a card it is in band mode; release() switches it back, and that rebuild undid a
          // focus request made in the same frame (focus went to Play, then straight back to the card, so the hero
          // showed its pick with the ring left on the row). Focus Play now and again once the hero has rebuilt.
          void take(int framesLeft) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final at = controller.focusedKey;
              if (at != NgSpotlightKeys.play && at != NgSpotlightKeys.details) {
                if (!controller.focus(NgSpotlightKeys.play)) controller.focusRegion(NgSpotlightKeys.region);
              }
              // Held for a few frames: the band's own rebuild can land a frame after the hero's.
              if (framesLeft > 0) take(framesLeft - 1);
            });
          }

          controller.focus(NgSpotlightKeys.play);
          take(3);
        }
        return true;
      case NgCardKey.select:
        if (row.hero && row.kind != HomeRowKind.keepWatching) {
          if (SettingsService.instanceOrNull?.read(SettingsService.heroCardTapAction) == HeroCardTapAction.play) {
            _actions.play(context, item);
          } else {
            _actions.details(context, item);
          }
        } else {
          _actions.open(context, item, keepWatching: row.kind == HomeRowKind.keepWatching);
        }
        return true;
      case NgCardKey.play:
        _actions.play(context, item);
        return true;
      case NgCardKey.menu:
        final focusContext = FocusManager.instance.primaryFocus?.context;
        if (focusContext != null) _actions.showMenu(focusContext);
        return true;
      case NgCardKey.right:
      case NgCardKey.down:
        return true;
    }
  }

  List<HomeRow> _visibleCache = const [];
  List<HomeRow>? _visibleSrc;
  int _visibleN = -1;

  /// The shown rows, the same list instance until the rows or the count change.
  List<HomeRow> _visibleRowList() {
    if (!identical(_visibleSrc, _rows) || _visibleN != _visibleRows) {
      _visibleSrc = _rows;
      _visibleN = _visibleRows;
      _visibleCache = _rows.take(_visibleRows).toList();
    }
    return _visibleCache;
  }

  bool get _showHero => ngShowHomeHero(SettingsService.instanceOrNull);

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final showHero = _showHero;
    final settings = SettingsService.instanceOrNull;
    final backdrop = settings?.read(SettingsService.showHomeBackdrop) ?? true;
    final corner = settings?.read(SettingsService.tvCornerSpotlightBackdrop) ?? false;
    final attribution = settings?.read(SettingsService.showServerNameOnHubs) ?? false;
    String rowTitle(HomeRow row) {
      final name = row.serverName ?? row.items.firstOrNull?.serverName;
      if (name == null || name.isEmpty || row.kind != HomeRowKind.serverHub) return row.title;
      final duplicate = _rows.any((other) => other.id != row.id && other.title == row.title);
      return attribution || duplicate ? '${row.title} · $name' : row.title;
    }

    // While focus browses the rows, the hero shows the focused card's item (a one-item pick list: no pager).
    final focusItem = showHero ? _follow.item : null;
    _followingLast = focusItem != null;
    final rows = _visibleRowList();
    // Page content sits right of the rail at rest; x positions in the spec are screen positions.
    final left = tokens.contentLeft - tokens.railRestWidth;
    // +8: a little more air above row 1 (S4 round 2).
    final rowsTop = !showHero || (_spotlight.isEmpty && focusItem == null) ? 56.0 : NgSpotlightLayout.height + 8;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      // Always the whole page, whatever is in it (an empty Home once drew as a small box mid-screen).
      // Transparent: the shell's one vignette runs under the rail and the page alike, so there is no seam at the
      // rail's edge (S2: no strip behind the rail).
      child: SizedBox.expand(
        child: Stack(
          // Unclipped: the art runs on under the rail, to the screen's left edge (S2).
          clipBehavior: Clip.none,
          children: [
            // The hero never goes away while browsing (Nick 12-10): its art stays under the rows.
            if (showHero && backdrop)
              Positioned.fill(
                child: ListenableBuilder(
                  listenable: _follow,
                  builder: (context, _) {
                    final focused = _follow.item;
                    final picks = focused != null ? [focused] : _spotlight;
                    final heroIndex = focused != null ? 0 : _heroIndex;
                    final heroItem = picks.isEmpty ? null : picks[heroIndex.clamp(0, picks.length - 1)];
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        NgSpotlightBackdrop(
                          key: ValueKey(settings?.read(SettingsService.hideSpoilers)),
                          item: heroItem,
                          left: corner ? MediaQuery.sizeOf(context).width * 0.34 : -tokens.railRestWidth,
                          height: corner ? NgSpotlightLayout.height : NgSpotlightBackdrop.boxHeight,
                          neighbors: _follow.neighbors,
                          sync: _heroSync,
                          art: heroItem == null ? null : _actions.artworkFor(heroItem),
                        ),
                      ],
                    );
                  },
                ),
              ),
            NgFocusRegion(
              regionKey: NgHomeKeys.root,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // The rows scroll up through a fixed band under the hero (NgBandRows, shared with the library
                  // Recommended pages): what passes above it is cut under the hero's pills, the next row peeks.
                  Positioned.fill(
                    child: NgBandRows(
                      key: _band,
                      rows: [
                        for (final r in rows)
                          NgBandRow(
                            id: r.id,
                            title: rowTitle(r),
                            showCaptions: !showHero,
                            autoSlide: r.hero && r.heroAutoSlide && showHero,
                            shape: r.shape,
                            items: r.items,
                            onViewAll: NgHomeViewAll.actionFor(context, r, _discover),
                          ),
                      ],
                      left: left,
                      rowsTop: rowsTop,
                      rowKey: (i) => NgHomeKeys.row(rows[i]),
                      itemKey: (r, i) => NgHomeKeys.item(rows[r], rows[r].items[i]),
                      onNavigate: _follow.markNavigated,
                      onKey: _onBandKey,
                      onItemFocused: (r, i) {
                        _ensureRowsVisible(r);
                        _follow.follow(rows[r].items[i], rows[r].items, i);
                      },
                      header: rows.isEmpty
                          ? (_feed.isWaiting || (_extras?.isAnyLoading ?? false) || _extrasPending)
                                ? _NgPlaceholderRows(left: left)
                                : _stateBlock(context, left)
                          : null,
                      cardBuilder: (context, row, r, i, card) {
                        final item = row.items[i];
                        final keepWatching = rows[r].canRemoveItem(item);
                        return _actions.decorate(
                          context,
                          item,
                          keepWatching: keepWatching,
                          onRemovedFromKeepWatching: () => unawaited(_discover?.refreshContinueWatching()),
                          child: NgHomeCard(
                            item: item,
                            shape: row.shape,
                            size: card.size,
                            focusKey: card.focusKey,
                            onKey: card.onKey,
                            fullCard: settings?.read(SettingsService.tvFullCardLayout) ?? false,
                            captionOnFocus: !showHero,
                            captionAlways: !showHero,
                            onFocused: card.onFocused,
                            artwork: _actions.artworkFor(item),
                          ),
                        );
                      },
                    ),
                  ),
                  if (showHero && (_spotlight.isNotEmpty || focusItem != null))
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: NgSpotlightLayout.height,
                      child: Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        child: Padding(
                          padding: EdgeInsets.only(left: left),
                          child: ListenableBuilder(
                            listenable: _follow,
                            builder: (context, _) {
                              final focused = _follow.item;
                              final picks = focused != null ? [focused] : _spotlight;
                              if (picks.isEmpty) return const SizedBox.shrink();
                              return NgSpotlight(
                                picks: picks,
                                index: focused != null ? 0 : _heroIndex,
                                // The kicker names a pick: shown on the pills, hidden while the hero follows the focused card (R7 R2).
                                kicker: (item) => focused != null ? '' : _kickerFor(item),
                                onKey: _onSpotlightKey,
                                onStep: _step,
                                actionsVisible: focused == null,
                                sync: backdrop ? _heroSync : null,
                                bandMode: focused != null,
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            NgBandBottomFade(left: -tokens.railRestWidth),
            if (widget.showClock) const Positioned(top: 0, right: 0, child: NgClockTone()),
            if (widget.showClock)
              Positioned(
                top: 22,
                right: tokens.contentRightInset,
                child: RepaintBoundary(
                  child: _ClockFormat(
                    child: SystemClock(
                      style: tokens
                          .text(13, 18, const Color(0xFFE2E8F0), weight: FontWeight.w600)
                          .copyWith(
                            shadows: const [Shadow(color: Color(0xBF000000), blurRadius: 8, offset: Offset(0, 1))],
                          ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _kickerFor(MediaItem item) {
    final justAdded =
        _rows.any((r) => r.kind == HomeRowKind.justAddedMovies) &&
        item.addedAt != null &&
        DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(item.addedAt! * 1000)).inDays <= 7;
    return justAdded ? t.ng.heroJustAdded : t.ng.heroPick;
  }
}

/// Quiet static stand-ins in the card shapes while nothing is cached yet; never a shimmer.
class _NgPlaceholderRows extends StatelessWidget {
  const _NgPlaceholderRows({required this.left});

  final double left;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    Widget row(Size size, int count) => Padding(
      padding: EdgeInsets.only(left: left, bottom: 44, top: 24),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
        child: Row(
          children: [
            for (var i = 0; i < count; i++)
              Container(
                width: size.width,
                height: size.height,
                margin: EdgeInsets.only(right: tokens.cardGap),
                decoration: BoxDecoration(
                  color: tokens.placeholder,
                  borderRadius: BorderRadius.circular(tokens.landscapeRadius),
                ),
              ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [row(tokens.landscapeSize, 5), row(tokens.posterSize, 8)],
    );
  }
}

/// Applies the clock choice of [NgPrefs] (12 or 24 hours) to the clock inside; "system" leaves it alone.
class _ClockFormat extends StatelessWidget {
  const _ClockFormat({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => switch (NgPrefs.clock) {
    NgClockFormat.system => child,
    final f => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: f == NgClockFormat.h24),
      child: child,
    ),
  };
}
