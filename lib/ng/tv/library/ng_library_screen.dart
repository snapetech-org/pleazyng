import '../../../utils/platform_detector.dart';
import '../../../utils/home_section_builder.dart';
import '../home/ng_home_view_all.dart';
import '../../../widgets/media_context_menu.dart';
import '../detail/ng_more_panel.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_symbols_icons/symbols.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../focus/dpad_navigator.dart';
import '../../../i18n/strings.g.dart';
import '../../../karaoke/karaoke_strings.dart';
import '../../../media/library_query.dart' show LibraryFilter;
import '../../../media/library_genre.dart';
import '../../../media/media_hub.dart';
import '../../../media/media_library.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../media/media_playlist.dart';
import '../../../media/media_sort.dart';
import '../../../navigation/main_screen_scope.dart';
import '../../../screens/libraries/libraries_screen.dart' show LibraryTabType, visibleLibraryTabs;
import '../../../services/storage_service.dart';
import '../../../utils/app_logger.dart';
import '../../../media/ids.dart' show ServerId, serverIdOrNull;
import '../../../utils/media_image_helper.dart';
import '../../../utils/provider_extensions.dart';
import '../../../widgets/optimized_media_image.dart';
import '../../../widgets/system_clock.dart';
import '../../core/home/home_row.dart';
import '../../core/library/library_tab_rule.dart';
import '../../core/library/ng_browse_model.dart';
import '../../core/library/ng_library_data.dart';
import '../../core/titles/title_group.dart';
import '../focus/ng_back_ladder.dart';
import '../focus/ng_focus_controller.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../home/ng_hero_band.dart';
import '../kit/ng_buttons.dart' show NgPill;
import '../kit/ng_rows.dart' show NgRowEnd;
import '../../../services/settings_service.dart'
    show LibraryDensity, ViewMode, SettingsService, EpisodePosterMode, ContinueWatchingAction, HeroCardTapAction;
import 'ng_folder_browser.dart';
import 'ng_library_view.dart';
import '../kit/ng_states.dart';
import '../widgets/ng_top_shade.dart';
import '../widgets/ng_frost.dart';
import '../home/ng_home_cards.dart';
import '../home/ng_spotlight.dart';
import '../shell/ng_menu_panel.dart';
import '../shell/ng_shell_frame.dart';
import '../theme/ng_obsidian.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';
import '../kit/ng_tab_settle.dart';
import '../widgets/ng_tab_bar.dart';
import 'ng_library_actions.dart';
import 'ng_library_grid.dart';
import 'ng_library_search.dart';
import 'ng_filters_panel.dart';
import 'ng_sort_panel.dart';

/// Focus keys of the library page.
abstract final class NgLibraryKeys {
  static final NgFocusKey root = NgFocusKey('library');
  static final NgFocusKey tabs = root.child('tabs');
  static final NgFocusKey pills = root.child('pills');
  static final NgFocusKey body = root.child('body');
  static final NgFocusKey alpha = root.child('az');

  static NgFocusKey tab(LibraryTabType tab) => tabs.child(tab.name);
  static final NgFocusKey search = pills.child('search');
  static final NgFocusKey sort = pills.child('sort');
  static final NgFocusKey more = pills.child('more');
  static final NgFocusKey markWatched = pills.child('mark-watched');
  static final NgFocusKey markUnwatched = pills.child('mark-unwatched');
  static final NgFocusKey done = pills.child('done');

  static NgFocusKey region(LibraryTabType tab) => body.child(tab.name);

  /// The Clear filters action of an empty filtered Browse grid.
  static final NgFocusKey clearFilters = region(LibraryTabType.browse).child('clear-filters');

  /// A grid cell (Browse, Collections) by position.
  static NgFocusKey cell(LibraryTabType tab, int index) => region(tab).child('i$index');

  /// A card of a Recommended row.
  static NgFocusKey rowItem(int row, int item) => region(LibraryTabType.recommended).child('r$row').child('i$item');
  static NgFocusKey row(int row) => region(LibraryTabType.recommended).child('r$row');
  static NgFocusKey letter(String letter) => alpha.child('l${letter.codeUnits.join('-')}');
}

// ignore: unused-code
/// How the page was opened (TV-SPEC §14 tab rule): from the rail it always opens on the first tab (Recommended);
/// coming back to a page that stayed alive restores everything by itself.
enum NgLibraryOpen { rail, other }

/// The NG library page (S2 library.png / library-recommended.png): the title with its count and sort, the tabs,
/// Search / Sort & filter / More on the right, then the tab: Recommended rows, the Browse grid with the A-Z strip,
/// Collections, Playlists or Genres.
///
/// D-pad (S2 §4): the page opens on the current tab; Down goes to the first row or the grid's remembered poster;
/// Up from the grid's first row goes to the control above the column (columns 1-4 the tab, 5-6 Search, 7 Sort &
/// filter, 8 More); Right from the tabs reaches the pills, Right from the last column the A-Z strip. Back: grid to
/// tabs to rail. Selection mode (from More) marks titles; Back leaves it.
class NgLibraryScreen extends StatefulWidget {
  /// Tests pin the clock's time so goldens do not change by the minute.
  @visibleForTesting
  static DateTime Function()? debugNow;

  const NgLibraryScreen({
    super.key,
    required this.subject,
    required this.data,
    this.actions = const AppLibraryActions(),
    this.store = const AppBrowseStore(),
    this.shareWatched = true,
    this.onSearchEverywhere,
    this.onOpenClassic,
    this.libraryMenu,
    this.viewOptions,
  });

  final NgLibrarySubject subject;
  final NgLibraryData data;
  final NgLibraryActions actions;
  final NgBrowseStore store;
  final bool shareWatched;

  /// "Search everything" with the typed text (the shell's search page).
  final ValueChanged<String>? onSearchEverywhere;

  /// Opens Keith's library screen for this library (folders, list view, grouping).
  final VoidCallback? onOpenClassic;

  /// His view choices (Group by, View mode, Card size) for this library; the stored settings by default.
  final Future<NgLibraryViewOptions?> Function(BuildContext context, NgLibrarySubject subject)? viewOptions;

  /// Extra rows for the More panel (single libraries of a merged group, the Libraries choices).
  final List<NgMenuItem> Function()? libraryMenu;

  @override
  State<NgLibraryScreen> createState() => NgLibraryScreenState();
}

class NgLibraryScreenState extends State<NgLibraryScreen> {
  late NgBrowseModel _model;
  late List<LibraryTabType> _tabs;
  late LibraryTabType _tab;
  final ScrollController _grid = ScrollController();
  final NgHeroFollow _follow = NgHeroFollow();
  final NgHeroSync _heroSync = NgHeroSync();
  final GlobalKey<NgBandRowsState> _band = GlobalKey();
  final Map<LibraryTabType, ScrollController> _tileScroll = {};
  final List<VoidCallback> _removeSteps = [];
  final FocusNode _pageFocus = FocusNode(debugLabel: 'NG library', canRequestFocus: false, skipTraversal: true);

  /// The grid position the viewer last focused, by position and by title, so a merged list that grows keeps
  /// focus on the same film.
  int _gridIndex = 0;
  String? _gridTitleKey;
  ({String letter, int index})? _pendingJump;

  // His library view choices (Group by, View mode, Card size), read from his stored settings.
  NgLibraryViewOptions? _view;
  int _viewEpoch = 0;
  final GlobalKey<NgFolderBrowserState> _folderKey = GlobalKey();

  double get _scale => ngScaleOfDensity(_view?.density ?? LibraryDensity.defaultValue);
  bool get _listMode => _view?.viewMode == ViewMode.list;
  String get _grouping => _view?.grouping ?? '';
  bool get _foldersMode => _grouping == 'folders' && widget.data is NgFolderData;

  /// Grid columns of the Browse tab: one in the list view.
  int get _cols => _listMode ? 1 : NgTitleGrid.columnsFor(context, scale: _scale);

  bool _selecting = false;
  final Set<String> _selected = {};
  bool _searchOpen = false;

  // Lazily loaded tabs.
  List<MediaHub>? _hubs;
  List<MediaHub>? _rawHubs;
  Listenable? _layoutPrefs;

  void _rebuildRecommended() {
    final raw = _rawHubs;
    if (!mounted || raw == null) return;
    final focused = _focusIn(NgLibraryKeys.region(LibraryTabType.recommended));
    _follow.release();
    setState(() => _hubs = ngPrepareHubs(raw, libraryKey: subject.primary.globalKey));
    if (focused && _tab == LibraryTabType.recommended) {
      if (_hubs!.isEmpty) {
        _focusCurrentTab();
      } else {
        _focusFirstCard();
      }
    }
  }

  List<TitleGroup>? _collections;
  final _missingCollections = <String>{};
  final _ambiguousTitles = <String>{};
  final _collectionLabels = <String, String>{};
  List<MediaPlaylist>? _playlists;
  List<LibraryGenre>? _genres;
  final Set<LibraryTabType> _loading = {};
  final Set<LibraryTabType> _failed = {};
  bool _modelStarted = false;

  bool get _useTabCache => widget.data is AppLibraryData;
  String get _subjectCacheKey => NgLibraryTabCache.keyOf(subject);

  void _hydrateFromCache() {
    if (!_useTabCache) return;
    final entry = NgLibraryTabCache.get(_subjectCacheKey);
    if (entry != null) {
      final raw = entry.hubs;
      _rawHubs = raw;
      _hubs = raw == null ? null : ngPrepareHubs(raw, libraryKey: subject.primary.globalKey);
      _collections = entry.collections;
      _playlists = entry.playlists;
      _genres = entry.genres;
    }
    if (_hubs == null) {
      unawaited(_hydrateDiskHubs(_subjectCacheKey));
    }
  }

  Future<void> _hydrateDiskHubs(String cacheKey) async {
    final session = NgLibraryTabCache.session;
    final diskHubs = await NgLibraryTabCache.readDiskHubs(cacheKey);
    if (!mounted ||
        session != NgLibraryTabCache.session ||
        cacheKey != _subjectCacheKey ||
        _hubs != null ||
        diskHubs == null) {
      return;
    }
    setState(() {
      _rawHubs = diskHubs;
      _hubs = ngPrepareHubs(diskHubs, libraryKey: subject.primary.globalKey);
    });
    if (_wantFirstCard && _tab == LibraryTabType.recommended && (_hubs?.isNotEmpty ?? false)) {
      if (!_focusIn(NgLibraryKeys.pills) && !_focusIn(NgLibraryKeys.body)) {
        _focusFirstCard();
      } else {
        _wantFirstCard = false;
      }
    }
  }

  void _ensureModelStarted() {
    if (_modelStarted) return;
    _modelStarted = true;
    unawaited(_model.start());
  }

  int _modelSession = 0;

  void _releaseModel(String oldKey) {
    _model.removeListener(_onModel);
    if (_useTabCache && _modelStarted) {
      NgLibraryTabCache.putBrowseModel(oldKey, _model, session: _modelSession);
    } else {
      _model.dispose();
    }
  }

  NgLibrarySubject get subject => widget.subject;
  LibraryTabType get currentTab => _tab;
  bool get isSelecting => _selecting;
  bool get isSearchOpen => _searchOpen;
  NgBrowseModel get model => _model;

  @override
  void initState() {
    super.initState();
    _tabs = visibleLibraryTabs(subject.primary);
    _tab = resolveLibraryEntryTab(entry: NgLibraryEntry.rail, visibleTabs: _tabs);
    _model = _newModel();
    _hydrateFromCache();
    final settings = SettingsService.instanceOrNull;
    if (settings != null) {
      _layoutPrefs = Listenable.merge([
        settings.listenable(SettingsService.libraryContinueWatchingHidden),
        settings.listenable(SettingsService.libraryManagedRowOrder),
        settings.listenable(SettingsService.hideWatchedInHubs),
        settings.listenable(SettingsService.managedHubHeroOverrides),
        settings.listenable(SettingsService.showHeroSection),
      ])..addListener(_rebuildRecommended);
    }
    _follow.resolveLogo = _resolveHeroItem;
    if (_tab == LibraryTabType.browse) _ensureModelStarted();
    unawaited(_restoreEntry());
    unawaited(_loadTab(_tab));
    unawaited(_loadView());
  }

  Future<void> _loadView() async {
    final epoch = ++_viewEpoch;
    NgLibraryViewOptions? options;
    try {
      options = await (widget.viewOptions ?? (c, s) => AppLibraryViewOptions.of(c, s.primary))(context, subject);
    } catch (_) {
      options = null;
    }
    if (!mounted || epoch != _viewEpoch || options == null) return;
    setState(() => _view = options);
    final grouping = options.grouping;
    if (NgBrowseModel.typeParamForGrouping(grouping) != null) {
      _ensureModelStarted();
      unawaited(_model.applyGrouping(grouping));
    }
  }

  /// The full item behind a hero card that came without its logo or synopsis, so the hero fills in whole.
  Future<MediaItem?> _resolveHeroItem(MediaItem item) {
    final id = item.serverId;
    if (id == null || !mounted) return Future.value();
    try {
      return context.tryGetMediaClientForServer(ServerId(id))?.fetchItem(item.id) ?? Future.value();
    } on Object {
      return Future.value();
    }
  }

  NgBrowseModel _newModel() {
    _modelSession = NgLibraryTabCache.session;
    if (_useTabCache) {
      final cached = NgLibraryTabCache.takeBrowseModel(_subjectCacheKey);
      if (cached != null) {
        _modelStarted = true;
        cached.addListener(_onModel);
        return cached;
      }
    }
    _modelStarted = false;
    final model = NgBrowseModel(data: widget.data, subject: subject, store: widget.store)..addListener(_onModel);
    return model;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_removeSteps.isEmpty) _registerBackSteps();
  }

  @override
  void didUpdateWidget(NgLibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.subject != widget.subject) {
      _releaseModel(NgLibraryTabCache.keyOf(oldWidget.subject));
      _resetForSubject();
      _model = _newModel();
      _hydrateFromCache();
      if (_tab == LibraryTabType.browse) _ensureModelStarted();
      unawaited(_restoreEntry());
      unawaited(_loadTab(_tab));
      _view = null;
      unawaited(_loadView());
    }
  }

  int _subjectEpoch = 0;
  void _resetForSubject() {
    _subjectEpoch++;
    _fullCount = null;
    _missingCollections.clear();
    _ambiguousTitles.clear();
    _collectionLabels.clear();
    _tabSettle.cancel();
    _pendingJump = null;
    _tabs = visibleLibraryTabs(subject.primary);
    _tab = resolveLibraryEntryTab(entry: NgLibraryEntry.rail, visibleTabs: _tabs);
    _rawHubs = null;
    _hubs = null;
    // A different library opens on its first poster too, whenever focus is asked for around the switch.
    _wantFirstCard = true;
    _collections = null;
    _playlists = null;
    _genres = null;
    _loading.clear();
    _failed.clear();
    _gridIndex = 0;
    _gridTitleKey = null;
    _selecting = false;
    _selected.clear();
    _searchOpen = false;
    if (_grid.hasClients) _grid.jumpTo(0);
    _follow.release();
    _band.currentState?.jumpTop();
  }

  int _entryRevision = 0;
  bool _rememberTab = false;

  Future<void> _restoreEntry() async {
    final revision = ++_entryRevision;
    final key = subject.primary.globalKey;
    try {
      final storage = await StorageService.getInstance();
      if (!mounted || revision != _entryRevision || key != subject.primary.globalKey) return;
      final saved = storage.getLibraryTab(key);
      final target = resolveLibraryEntryTab(
        entry: NgLibraryEntry.rail,
        visibleTabs: _tabs,
        savedTab: _tabs.where((tab) => tab.name == saved).firstOrNull,
        restoreOnRail: storage.rememberTvLibraryTab,
      );
      _rememberTab = storage.rememberTvLibraryTab;
      if (target == _tab) return;
      _tabSettle.cancel();
      _wantFirstCard = false;
      setState(() => _tab = target);
      unawaited(_loadTab(target));
      if (_hasFocus) _focusCurrentTab();
    } catch (error) {
      appLogger.w('Unable to restore library tab', error: error);
    }
  }

  Future<void> _toggleTabMemory() async {
    final key = subject.primary.globalKey;
    final storage = await StorageService.getInstance();
    if (!mounted || subject.primary.globalKey != key) return;
    final enabled = !storage.rememberTvLibraryTab;
    setState(() => _rememberTab = enabled);
    if (enabled) unawaited(_saveTab(_tab));
    await storage.setRememberTvLibraryTab(enabled);
  }

  /// A rail entry resets the scroll position and honors this profile's tab policy.
  void openFromRail() {
    setState(() {
      _tab = resolveLibraryEntryTab(entry: NgLibraryEntry.rail, visibleTabs: _tabs);
      _selecting = false;
      _selected.clear();
      _searchOpen = false;
    });
    unawaited(_restoreEntry());
    unawaited(_loadTab(_tab));
    _follow.release();
    _band.currentState?.jumpTop();
    _tabSettle.cancel();
    // Re-anchor focus on the selected tab after its old content goes away.
    if (_hasFocus) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focusCurrentTab() : null);
  }

  @override
  void dispose() {
    for (final remove in _removeSteps) {
      remove();
    }
    _releaseModel(_subjectCacheKey);
    _tabSettle.dispose();
    _grid.dispose();
    _layoutPrefs?.removeListener(_rebuildRecommended);
    _follow.dispose();
    _heroSync.dispose();
    for (final c in _tileScroll.values) {
      c.dispose();
    }
    _pageFocus.dispose();
    super.dispose();
  }

  void _onModel() {
    if (!mounted) return;
    if (_pendingJump != null) _scheduleLetterFocus();
    // A merged list that grew can move the focused film: follow it.
    final key = _gridTitleKey;
    if (key != null && _tab == LibraryTabType.browse && _focusIn(NgLibraryKeys.region(LibraryTabType.browse))) {
      final at = _indexOfTitleKey(key);
      if (at >= 0 && at != _gridIndex) {
        _gridIndex = at;
        final epoch = _subjectEpoch;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && epoch == _subjectEpoch && _tab == LibraryTabType.browse && _gridTitleKey == key) {
            _focusCell(at, animate: false);
          }
        });
      }
    }
    setState(() {});
  }

  int _indexOfTitleKey(String key) {
    final limit = _model.count;
    if (subject.isMerged && _model.typeParam == null) {
      for (var i = 0; i < limit; i++) {
        if (_model.titleAt(i)?.copies.any((copy) => copy.item.globalKey == key) ?? false) return i;
      }
      return -1;
    }
    for (var i = (_gridIndex - 30).clamp(0, limit); i < limit && i < _gridIndex + 400; i++) {
      final title = _model.titleAt(i);
      if (title != null && title.key == key) return i;
    }
    return -1;
  }

  NgFocusController? get _focus => NgFocusScope.maybeOf(context);

  bool _focusIn(NgFocusKey region) => _focus?.focusedKey?.isWithin(region) ?? false;

  bool get _hasFocus => _pageFocus.hasFocus;

  // ---- Back ----

  void _registerBackSteps() {
    final ladder = NgBackLadderScope.maybeOf(context);
    if (ladder == null) return;
    _removeSteps
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.closeOverlay,
            isActive: () => _hasFocus && _searchOpen,
            run: () => _searchKey.currentState?.back(),
            debugLabel: 'library search',
          ),
        ),
      )
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.leaveMode,
            isActive: () => _hasFocus && _selecting,
            run: _endSelection,
            debugLabel: 'library selection',
          ),
        ),
      )
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.returnToFirstRegion,
            // Recommended: Back from a lower row or a later card goes to the first card of the first row.
            isActive: () =>
                _hasFocus &&
                _tab == LibraryTabType.recommended &&
                _focusIn(NgLibraryKeys.region(LibraryTabType.recommended)) &&
                _focus?.focusedKey != NgLibraryKeys.rowItem(0, 0),
            run: () {
              _band.currentState?.scrollToRow(0);
              _focus?.focus(NgLibraryKeys.rowItem(0, 0));
            },
            debugLabel: 'library recommended to first card',
          ),
        ),
      )
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.leaveMode,
            isActive: () =>
                _hasFocus &&
                _foldersMode &&
                (_folderKey.currentState?.canGoUp ?? false) &&
                _focusIn(NgLibraryKeys.body),
            run: () {
              _folderKey.currentState?.up();
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _focus?.focus(NgLibraryKeys.cell(LibraryTabType.browse, 0)),
              );
            },
            debugLabel: 'library folder up',
          ),
        ),
      )
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.returnToFirstRegion,
            isActive: () => _hasFocus && (_focusIn(NgLibraryKeys.body) || _focusIn(NgLibraryKeys.alpha)),
            run: _focusCurrentTab,
            debugLabel: 'library grid to tabs',
          ),
        ),
      )
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.focusRail,
            isActive: () => _hasFocus && (_focusIn(NgLibraryKeys.tabs) || _focusIn(NgLibraryKeys.pills)),
            run: () => MainScreenFocusScope.focusSidebarOf(context),
            debugLabel: 'library tabs to rail',
          ),
        ),
      );
  }

  // ---- Shell ----

  /// The page's first focus: the current tab.
  void focusFirst() {
    if (_tab != LibraryTabType.recommended) return _focusCurrentTab();
    // Recommended opens on a poster (R8 L1): the first card of the first row, once the rows have loaded.
    if (_hubs?.isNotEmpty ?? false) {
      _focusFirstCard();
    } else {
      _wantFirstCard = true;
      _focusCurrentTab();
    }
  }

  bool _wantFirstCard = false;

  void _focusFirstCard() {
    _wantFirstCard = false;
    final epoch = _subjectEpoch;
    // The band builds its cards a frame after the rows arrive: try again once if the card is not there yet.
    void go(int tries) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || epoch != _subjectEpoch || _tab != LibraryTabType.recommended) return;
        _focus?.focus(NgLibraryKeys.rowItem(0, 0));
        if (tries > 0 && _focus?.focusedKey != NgLibraryKeys.rowItem(0, 0)) go(tries - 1);
      });
      WidgetsBinding.instance.scheduleFrame();
    }

    go(40);
  }

  void _focusCurrentTab() {
    _pendingJump = null;
    _focus?.focus(NgLibraryKeys.tab(_tab));
  }

  // ---- Tabs ----

  final NgTabSettle _tabSettle = NgTabSettle();

  /// A tab that keeps focus for [ngTabSettle] shows its page (loaded lazily then); passing over it shows nothing.
  void _focusedTab(LibraryTabType tab) {
    if (tab == _tab) return;
    _tabSettle.focused(
      stillFocused: () => mounted && _focus?.focusedKey == NgLibraryKeys.tab(tab),
      select: () => unawaited(_chooseTab(tab)),
    );
  }

  Future<void> _chooseTab(LibraryTabType tab) async {
    _entryRevision++;
    _tabSettle.cancel();
    if (tab == _tab) return;
    setState(() => _tab = tab);
    unawaited(_saveTab(tab));
    await _loadTab(tab);
  }

  Future<void> _saveTab(LibraryTabType tab) async {
    final key = subject.primary.globalKey;
    try {
      final storage = await StorageService.getInstance();
      if (!mounted || subject.primary.globalKey != key || tab != _tab) return;
      await storage.saveLibraryTab(key, tab.name);
    } catch (_) {
      // Tab memory is a convenience.
    }
  }

  Future<void> _loadTab(LibraryTabType tab, {bool force = false}) async {
    if (_loading.contains(tab)) return;
    final epoch = _subjectEpoch;
    bool current() => mounted && epoch == _subjectEpoch;
    if (tab == LibraryTabType.browse) {
      _ensureModelStarted();
      if (force) await _model.reload();
      return;
    }
    final loaded = switch (tab) {
      LibraryTabType.recommended => _hubs != null,
      LibraryTabType.browse => true,
      LibraryTabType.collections => _collections != null,
      LibraryTabType.playlists => _playlists != null,
      LibraryTabType.genres => _genres != null,
    };
    if (loaded && !force) {
      // Stale-while-revalidate: if cached data is >45s old, refresh quietly in the background without showing a spinner.
      if (_useTabCache && NgLibraryTabCache.isStale(_subjectCacheKey)) {
        unawaited(_refreshTabSilently(tab));
      }
      return;
    }
    setState(() {
      _loading.add(tab);
      _failed.remove(tab);
    });
    final cacheKey = _subjectCacheKey;
    final session = NgLibraryTabCache.session;
    try {
      switch (tab) {
        case LibraryTabType.recommended:
          final hubs = await widget.data.hubs(subject.primary);
          if (!current()) return;
          _rawHubs = hubs;
          _hubs = ngPrepareHubs(hubs, libraryKey: subject.primary.globalKey);
          // The cache keeps the server's hubs: Recommended re-prepares them when the layout settings change.
          if (_useTabCache) NgLibraryTabCache.putHubs(cacheKey, hubs, session: session);
        case LibraryTabType.collections:
          final missing = <String>{};
          final members = subject.members;
          final lists = await Future.wait(
            members.map((library) async {
              try {
                return await widget.data.collections(library).timeout(const Duration(seconds: 30));
              } catch (error) {
                missing.add(library.globalKey);
                return const <MediaItem>[];
              }
            }),
          );
          if (!current()) return;
          _missingCollections
            ..clear()
            ..addAll(missing);
          if (missing.length == members.length) throw StateError('Collections unavailable');
          final seen = <Record>{};
          final titles = <String>{};
          _ambiguousTitles.clear();
          _collectionLabels.clear();
          final groups = <TitleGroup>[];
          for (var i = 0; i < lists.length; i++) {
            final lib = members[i];
            for (final item in lists[i]) {
              final server = item.serverId ?? lib.serverId;
              if (!seen.add((item.backend, server, item.id))) continue;
              final title = item.displayTitle.toLowerCase();
              if (!titles.add(title)) _ambiguousTitles.add(title);
              _collectionLabels[item.globalKey] = item.libraryTitle ?? lib.title;
              groups.add(
                TitleGroup.single(
                  item.serverId != null
                      ? item
                      : item.copyWith(
                          serverId: server,
                          libraryTitle: item.libraryTitle ?? lib.title,
                          libraryId: item.libraryId ?? lib.id,
                        ),
                ),
              );
            }
          }
          _collections = groups;
        case LibraryTabType.playlists:
          final playlists = await widget.data.playlists(subject.primary);
          if (current()) {
            _playlists = playlists;
            if (_useTabCache) NgLibraryTabCache.putPlaylists(cacheKey, playlists, session: session);
          }
        case LibraryTabType.genres:
          final genres = await widget.data.genres(subject.primary);
          if (current()) {
            _genres = genres;
            if (_useTabCache) NgLibraryTabCache.putGenres(cacheKey, genres, session: session);
          }
        case LibraryTabType.browse:
          break;
      }
    } catch (error) {
      if (!current()) return;
      appLogger.w('NG library: ${tab.name} failed', error: error);
      _failed.add(tab);
    } finally {
      if (current()) setState(() => _loading.remove(tab));
      if (current() &&
          _wantFirstCard &&
          _tab == tab &&
          tab == LibraryTabType.recommended &&
          (_hubs?.isNotEmpty ?? false)) {
        if (!_focusIn(NgLibraryKeys.pills) && !_focusIn(NgLibraryKeys.body)) {
          _focusFirstCard();
        } else {
          _wantFirstCard = false;
        }
      }
    }
  }

  Future<void> _refreshTabSilently(LibraryTabType tab) async {
    final cacheKey = _subjectCacheKey;
    final session = NgLibraryTabCache.session;
    try {
      if (tab == LibraryTabType.recommended) {
        final raw = await widget.data.hubs(subject.primary);
        NgLibraryTabCache.putHubs(cacheKey, raw, session: session);
        if (mounted && session == NgLibraryTabCache.session && _subjectCacheKey == cacheKey) {
          setState(() {
            _rawHubs = raw;
            _hubs = ngPrepareHubs(raw, libraryKey: subject.primary.globalKey);
          });
        }
      }
    } catch (_) {
      // Keep showing cached content if background refresh fails.
    }
  }

  String _tabLabel(LibraryTabType tab) => switch (tab) {
    LibraryTabType.recommended => t.libraries.tabs.recommended,
    LibraryTabType.browse => t.libraries.tabs.browse,
    LibraryTabType.collections => t.libraries.tabs.collections,
    LibraryTabType.genres => t.libraries.tabs.genres,
    LibraryTabType.playlists => t.libraries.tabs.playlists,
  };

  bool _onTabKey(int index, NgCardKey key) {
    switch (key) {
      case NgCardKey.left:
        if (index == 0) {
          MainScreenFocusScope.focusSidebarOf(context);
        } else {
          _focus?.focus(NgLibraryKeys.tab(_tabs[index - 1]));
        }
        return true;
      case NgCardKey.right:
        if (index + 1 < _tabs.length) {
          _focus?.focus(NgLibraryKeys.tab(_tabs[index + 1]));
        } else {
          _tabSettle.cancel();
          _focus?.focus(_pillKeys.first);
        }
        return true;
      case NgCardKey.down:
        _focusBody();
        return true;
      case NgCardKey.up:
        return true;
      case NgCardKey.select:
        unawaited(_chooseTab(_tabs[index]));
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        return false;
    }
  }

  // ---- Pills ----

  /// Recommended (S4): no Search / Sort & filter / More pills, just a round glass "..." button beside the clock
  /// that opens one panel with all three.
  bool get _compactHeader => _tab == LibraryTabType.recommended && !_selecting;

  List<NgFocusKey> get _pillKeys => _selecting
      ? [NgLibraryKeys.markWatched, NgLibraryKeys.markUnwatched, NgLibraryKeys.done]
      : _compactHeader
      ? [NgLibraryKeys.more]
      : [NgLibraryKeys.search, NgLibraryKeys.sort, NgLibraryKeys.more];

  bool _onPillKey(int index, NgCardKey key) {
    final keys = _pillKeys;
    switch (key) {
      case NgCardKey.left:
        if (index == 0) {
          _focus?.focus(NgLibraryKeys.tab(_tabs.last));
        } else {
          _focus?.focus(keys[index - 1]);
        }
        return true;
      case NgCardKey.right:
        if (index + 1 < keys.length) _focus?.focus(keys[index + 1]);
        return true;
      case NgCardKey.down:
        _focusBody();
        return true;
      case NgCardKey.up:
        return true;
      case NgCardKey.select:
        _runPill(keys[index]);
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        return false;
    }
  }

  void _runPill(NgFocusKey key) {
    if (key == NgLibraryKeys.search) {
      _openSearch();
    } else if (key == NgLibraryKeys.sort) {
      _openSortAndFilter();
    } else if (key == NgLibraryKeys.more) {
      _openMore();
    } else if (key == NgLibraryKeys.markWatched) {
      unawaited(_markSelection(true));
    } else if (key == NgLibraryKeys.markUnwatched) {
      unawaited(_markSelection(false));
    } else if (key == NgLibraryKeys.done) {
      _endSelection();
    }
  }

  // ---- Body focus ----

  bool get _hasError =>
      _tab == LibraryTabType.browse ? _model.error != null && _model.count == 0 : _failed.contains(_tab);
  Iterable<String> get _missing => switch (_tab) {
    LibraryTabType.browse => _model.unavailable.map((lib) => lib.title),
    LibraryTabType.collections =>
      subject.members.where((l) => _missingCollections.contains(l.globalKey)).map((l) => l.title),
    _ => const [],
  };

  Future<void> _retryTab() async {
    final epoch = _subjectEpoch;
    final tab = _tab;
    if (tab == LibraryTabType.browse && _model.unavailable.isNotEmpty) {
      await _model.retryUnavailable();
    } else {
      await _loadTab(tab, force: true);
    }
    if (!mounted || epoch != _subjectEpoch || _tab != tab) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && epoch == _subjectEpoch && _tab == tab && !_hasError) _focusBody();
    });
  }

  void _focusBody() {
    final focus = _focus;
    if (focus == null) return;
    if (_hasError) {
      focus.focus(NgLibraryKeys.region(_tab).child('retry'));
      return;
    }
    switch (_tab) {
      case LibraryTabType.browse:
        if (_foldersMode) {
          focus.focus(NgLibraryKeys.cell(LibraryTabType.browse, 0));
          return;
        }
        if (_model.count == 0) return;
        _focusCell(_gridIndex.clamp(0, _model.count - 1));
      case LibraryTabType.recommended:
        // First visit (the hero has not followed focus yet): the first card of the first row, not a row remembered
        // from another library. Coming back from the rows (the hero is frozen on the last card): the same card.
        if (_follow.item == null && (_hubs?.isNotEmpty ?? false)) {
          _band.currentState?.scrollToRow(0);
          if (focus.focus(NgLibraryKeys.rowItem(0, 0))) return;
        }
        focus.focusRegion(NgLibraryKeys.region(LibraryTabType.recommended));
      case LibraryTabType.collections:
      case LibraryTabType.playlists:
      case LibraryTabType.genres:
        focus.focusRegion(NgLibraryKeys.region(_tab));
    }
  }

  /// Focuses grid cell [index], scrolling its row into view (the focused row sits second from the top, so the
  /// row above stays in sight).
  void _focusCell(int index, {bool animate = true}) {
    final columns = _cols;
    final row = index ~/ columns;
    _scrollGridTo(row, animate: animate);
    _model.ensureRange(index - columns * 2, index + columns * 3);
    final key = NgLibraryKeys.cell(LibraryTabType.browse, index);
    if (_focus?.focus(key) ?? false) return;
    // Built next frame (a far jump): try again then, a few times.
    var tries = 0;
    void retry(Duration _) {
      if (!mounted || tries++ > 6) return;
      if (!(_focus?.focus(key) ?? false)) WidgetsBinding.instance.addPostFrameCallback(retry);
    }

    WidgetsBinding.instance.addPostFrameCallback(retry);
  }

  void _scrollGridTo(int row, {required bool animate}) {
    if (!_grid.hasClients) return;
    final tokens = NgTokens.of(context);
    final target = ((row - 1).clamp(0, 1 << 30) * NgTitleGrid.rowPitch(tokens, _scale, list: _listMode)).toDouble();
    final max = _grid.position.maxScrollExtent;
    final clamped = target > max ? max : target;
    if ((_grid.offset - clamped).abs() < 1) return;
    if (animate) {
      unawaited(_grid.animateTo(clamped, duration: tokens.rowScroll, curve: Curves.easeOutCubic));
    } else {
      _grid.jumpTo(clamped);
    }
  }

  // ---- Grid keys ----

  /// The control above a grid column. The pills are right-aligned, so they are counted from the last column: More
  /// over the last, Sort & filter the one before, Search the two before that, the tabs everything left of them
  /// (columns 1-4, 5-6, 7, 8 on the 8-column canvas).
  NgFocusKey _controlAbove(int column) {
    if (_listMode || _foldersMode) return NgLibraryKeys.tab(_tab);
    final fromRight = _cols - 1 - column;
    if (_selecting) {
      if (fromRight >= 4) return NgLibraryKeys.tab(_tab);
      final keys = _pillKeys;
      return keys[(fromRight >= 2 ? 0 : 2 - fromRight).clamp(0, keys.length - 1)];
    }
    if (fromRight >= 4) return NgLibraryKeys.tab(_tab);
    if (fromRight >= 2) return NgLibraryKeys.search;
    if (fromRight == 1) return NgLibraryKeys.sort;
    return NgLibraryKeys.more;
  }

  bool _onGridKey(int index, NgCardKey key) {
    final columns = _cols;
    final count = _model.count;
    final column = index % columns;
    final title = _model.titleAt(index);
    switch (key) {
      case NgCardKey.left:
        if (column == 0) {
          MainScreenFocusScope.focusSidebarOf(context);
        } else {
          _focusCell(index - 1);
        }
        return true;
      case NgCardKey.right:
        if (column == columns - 1 || index == count - 1) {
          _focusAlpha(index);
        } else {
          _focusCell(index + 1);
        }
        return true;
      case NgCardKey.up:
        if (index < columns) {
          _focus?.focus(_controlAbove(column));
        } else {
          _focusCell(index - columns);
        }
        return true;
      case NgCardKey.down:
        final next = index + columns;
        if (next < count) {
          _focusCell(next);
        } else if ((count - 1) ~/ columns > index ~/ columns) {
          _focusCell(count - 1);
        }
        return true;
      case NgCardKey.select:
        if (title == null) return true;
        if (_selecting) {
          setState(() => _selected.contains(title.key) ? _selected.remove(title.key) : _selected.add(title.key));
        } else {
          widget.actions.open(context, title.watchItem(shared: widget.shareWatched));
        }
        return true;
      case NgCardKey.play:
        if (title != null && !_selecting) widget.actions.play(context, title.watchItem(shared: widget.shareWatched));
        return true;
      case NgCardKey.menu:
        if (_selecting) return true;
        final focusContext = FocusManager.instance.primaryFocus?.context;
        if (focusContext != null) widget.actions.showMenu(focusContext);
        return true;
    }
  }

  void _onGridFocused(int index) {
    _pendingJump = null;
    _gridIndex = index;
    _gridTitleKey = _model.titleAt(index)?.key;
    setState(() {});
  }

  // ---- A-Z ----

  void _focusAlpha(int fromIndex) {
    final letters = _model.letters;
    if (letters.isEmpty) return;
    final current = _model.letterAt(fromIndex);
    final letter = current != null && letters.contains(current) ? current : letters.first;
    _focus?.focus(NgLibraryKeys.letter(letter));
  }

  bool _onAlphaKey(int index, NgCardKey key) {
    _pendingJump = null;
    final letters = _model.letters;
    switch (key) {
      case NgCardKey.up:
        if (index > 0) _focus?.focus(NgLibraryKeys.letter(letters[index - 1]));
        return true;
      case NgCardKey.down:
        if (index + 1 < letters.length) _focus?.focus(NgLibraryKeys.letter(letters[index + 1]));
        return true;
      case NgCardKey.left:
        if (_model.count > 0) _focusCell(_gridIndex.clamp(0, _model.count - 1));
        return true;
      case NgCardKey.right:
        return true;
      case NgCardKey.select:
        // A tap can select a letter before the strip has keyboard focus.
        _focus?.focus(NgLibraryKeys.letter(letters[index]));
        unawaited(_pickLetter(letters[index]));
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        return false;
    }
  }

  Future<void> _pickLetter(String letter) async {
    final model = _model;
    final target = await model.pickLetter(letter);
    if (!mounted || model != _model || _tab != LibraryTabType.browse) return;
    if (target == null) {
      // Letter filter (Jellyfin, Emby): the grid reloaded from the top; focus stays on the strip.
      _gridIndex = 0;
      _gridTitleKey = null;
      if (_grid.hasClients) _grid.jumpTo(0);
      return;
    }
    if (target < 0 || target >= model.count) return;
    _gridTitleKey = null;
    _pendingJump = (letter: letter, index: target);
    _model.ensureRange(target - _cols, target + _cols * 2);
    _scrollGridTo(target ~/ _cols, animate: false);
    _scheduleLetterFocus();
    setState(() {});
  }

  // A placeholder cannot receive focus. Retry when the model publishes the page, even on slow servers.
  void _scheduleLetterFocus() {
    final jump = _pendingJump;
    if (jump == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingJump != jump) return;
      if (_tab != LibraryTabType.browse ||
          !_grid.hasClients ||
          jump.index >= _model.count ||
          _focus?.focusedKey != NgLibraryKeys.letter(jump.letter)) {
        _pendingJump = null;
        return;
      }
      // Recheck the extent after layout. The previous frame may still have had a shorter grid.
      final before = _grid.offset;
      _scrollGridTo(jump.index ~/ _cols, animate: false);
      if (_grid.offset != before) {
        _scheduleLetterFocus();
        return;
      }
      if (_focus?.focus(NgLibraryKeys.cell(LibraryTabType.browse, jump.index)) ?? false) {
        _pendingJump = null;
      }
    });
  }

  // ---- Recommended ----

  /// The keys the band leaves to the page: select, play, menu, Left on a row's first card, Up on the first row.
  bool _onBandKey(int row, int item, NgCardKey key) {
    final hubs = _hubs ?? const [];
    final items = hubs[row].items;
    switch (key) {
      case NgCardKey.left:
        MainScreenFocusScope.focusSidebarOf(context);
        return true;
      case NgCardKey.up:
        // On Recommended, Up from the right half of the first row jumps straight to the "..." button in the top-right.
        if (row == 0 && item >= 3 && _compactHeader) {
          _tabSettle.cancel();
          _focus?.focus(NgLibraryKeys.more);
        } else {
          // The hero freezes on the last item (never blank); Down returns to the same card.
          _focusCurrentTab();
        }
        return true;
      case NgCardKey.select:
        final picked = _enriched(items[item]).watchItem(shared: widget.shareWatched);
        final hub = hubs[row];
        final prefs = SettingsService.instanceOrNull;
        final viewing = _isContinue(hub);
        if (viewing || hub.heroStyle) {
          final play = viewing
              ? (prefs?.read(SettingsService.continueWatchingAction) ?? ContinueWatchingAction.play) ==
                    ContinueWatchingAction.play
              : prefs?.read(SettingsService.heroCardTapAction) == HeroCardTapAction.play;
          if (play) {
            widget.actions.play(context, picked);
          } else {
            widget.actions.open(context, picked, details: true);
          }
        } else {
          widget.actions.open(
            context,
            ngOpensShowForEpisode(picked, continueRow: false) ? ngShowOfEpisode(picked) : picked,
          );
        }
        return true;
      case NgCardKey.play:
        widget.actions.play(context, items[item]);
        return true;
      case NgCardKey.menu:
        final focusContext = FocusManager.instance.primaryFocus?.context;
        if (focusContext != null) widget.actions.showMenu(focusContext);
        return true;
      case NgCardKey.right:
      case NgCardKey.down:
        return true;
    }
  }

  /// A Recommended card's title with every copy, when the merged index knows it.
  TitleGroup _enriched(MediaItem item) {
    if (!subject.isMerged) return TitleGroup.single(item, role: subject.roleOf(subject.primary));
    final at = _model.indexOfItem(item);
    final title = at >= 0 ? _model.titleAt(at) : null;
    return title ?? TitleGroup.single(item);
  }

  // ---- Tiles (collections, playlists, genres) ----

  ScrollController _tileScrollFor(LibraryTabType tab) => _tileScroll.putIfAbsent(tab, ScrollController.new);

  /// The row pitch of the tile lists (tile height and the gap under it), set by the last [_tileList] build.
  double _tilePitch = 120;

  /// Tile columns of Genres, Collections and Playlists: the tiles span the page's width.
  static const int tileColumns = 4;

  bool _onTileKey(LibraryTabType tab, int index, int count, int columns, NgCardKey key, VoidCallback open) {
    final column = index % columns;
    NgFocusKey cell(int i) => NgLibraryKeys.cell(tab, i);
    void go(int i) {
      final controller = _tileScrollFor(tab);
      final pitch = _tilePitch;
      if (controller.hasClients) {
        final row = i ~/ columns;
        final target = ((row - 1).clamp(0, 1 << 30) * pitch).clamp(0.0, controller.position.maxScrollExtent);
        unawaited(controller.animateTo(target, duration: NgTokens.of(context).rowScroll, curve: Curves.easeOutCubic));
      }
      _focus?.focus(cell(i));
    }

    switch (key) {
      case NgCardKey.left:
        column == 0 ? MainScreenFocusScope.focusSidebarOf(context) : go(index - 1);
        return true;
      case NgCardKey.right:
        if (column < columns - 1 && index + 1 < count) go(index + 1);
        return true;
      case NgCardKey.up:
        index < columns ? _focusCurrentTab() : go(index - columns);
        return true;
      case NgCardKey.down:
        if (index + columns < count) {
          go(index + columns);
        } else if ((count - 1) ~/ columns > index ~/ columns) {
          go(count - 1);
        }
        return true;
      case NgCardKey.select:
        open();
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        if (tab != LibraryTabType.collections && tab != LibraryTabType.playlists) return false;
        final target = _focus?.nodeFor(cell(index))?.context;
        if (target == null) return false;
        if (key == NgCardKey.play) {
          final menu = target.findAncestorStateOfType<MediaContextMenuState>();
          if (menu != null) unawaited(menu.playList(target));
        } else {
          widget.actions.showMenu(target);
        }
        return true;
    }
  }

  Future<void> _openGenre(LibraryGenre genre) async {
    _ensureModelStarted();
    await _model.applyGenre(genre.filterValue);
    if (!mounted) return;
    setState(() {
      _entryRevision++;
      _tab = LibraryTabType.browse;
      _gridIndex = 0;
      _gridTitleKey = null;
    });
    if (_grid.hasClients) _grid.jumpTo(0);
    // The first result takes the focus (the retries wait for the grid to build); with no result the tab does.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_model.count > 0) {
        _focusCell(0, animate: false);
      } else {
        _focusCurrentTab();
      }
    });
  }

  // ---- Search ----

  final GlobalKey<NgLibrarySearchPanelState> _searchKey = GlobalKey();
  NgFocusKey? _searchReturn;

  void _openSearch() {
    _ensureModelStarted();
    _searchReturn = _focus?.focusedKey ?? NgLibraryKeys.search;
    setState(() => _searchOpen = true);
  }

  void _closeSearch() {
    setState(() => _searchOpen = false);
    final back = _searchReturn ?? NgLibraryKeys.search;
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus?.focus(back));
  }

  // ---- Sort & filter ----

  void _openSortAndFilter() {
    _ensureModelStarted();
    final frame = context.findAncestorStateOfType<NgShellFrameState>();
    final items = <NgMenuItem>[
      NgMenuItem(
        id: 'sort',
        label: t.libraries.sort,
        icon: Symbols.sort_rounded,
        trailing: _sortLabel == null ? null : _MenuValue(_sortLabel!),
        onSelect: _openSortSheet,
      ),
      NgMenuItem(
        id: 'filters',
        label: _model.activeFilterCount == 0
            ? t.libraries.filters
            : t.libraries.filtersWithCount(count: _model.activeFilterCount),
        icon: Symbols.filter_alt_rounded,
        onSelect: openFiltersSheet,
      ),
      NgMenuItem(id: 'view', label: t.ng.b11.library.view, icon: Symbols.grid_view_rounded, onSelect: _openViewSheet),
    ];
    if (frame == null) {
      _openSortSheet();
      return;
    }
    frame.openMenu(items, right: true, returnTo: NgLibraryKeys.sort);
  }

  /// A View choice changed: the grid redraws at the new size or style, a typed grouping reloads the titles.
  void _viewChanged(NgLibraryViewOptions options) {
    if (!mounted) return;
    setState(() => _view = options);
    unawaited(_model.applyGrouping(options.grouping));
    _resetGridPosition();
  }

  Future<void> _openViewSheet() async {
    final subject = widget.subject;
    final options = await (widget.viewOptions ?? (c, s) => AppLibraryViewOptions.of(c, s.primary))(context, subject);
    if (options == null || !mounted) return;
    await showNgLibraryViewPanel(
      context,
      options: options,
      allowFolders: widget.data is NgFolderData,
      onChanged: () => _viewChanged(options),
    );
    if (mounted) _focus?.focus(NgLibraryKeys.sort);
  }

  String? get _sortLabel => _model.sort?.title;

  /// "Title A to Z" / "Title Z to A" for a title sort (the default); other sorts by their name.
  String? get _sortPhrase {
    final sort = _model.sort;
    final key = sort?.key ?? '';
    if (sort == null || key.isEmpty || key.startsWith('titleSort') || key.toLowerCase().contains('name')) {
      final field = sort?.title ?? t.ng.sortFieldTitle;
      return _model.descending ? t.ng.sortZToA(field: field) : t.ng.sortAToZ(field: field);
    }
    // A direction word for the other sorts too: down arrow for descending, up for ascending.
    return '${sort.title} ${_model.descending ? '\u2193' : '\u2191'}';
  }

  void _openSortSheet() {
    SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
    MediaSort? pendingSort = _model.sort;
    var pendingDescending = _model.descending;
    var cleared = false;
    showNgSortPanel(
      context,
      options: _model.sortOptions,
      selected: _model.sort,
      descending: _model.descending,
      onChanged: (sort, descending) {
        pendingSort = sort;
        pendingDescending = descending;
        cleared = false;
      },
      onClear: () {
        pendingSort = null;
        pendingDescending = false;
        cleared = true;
      },
    ).then((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_model.applySort(cleared ? null : pendingSort, descending: pendingDescending));
        _resetGridPosition();
        _focus?.focus(NgLibraryKeys.sort);
      });
    });
  }

  @visibleForTesting
  void openFiltersSheet() {
    final model = _model;
    SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
    final serverId = subject.primary.serverId;
    if (serverId == null) return;
    var pending = _model.filters;
    final defs = _model.filterDefinitions;
    showNgFiltersPanel(
      context,
      filters: defs.filters,
      selected: _model.filters,
      serverId: serverId,
      libraryKey: subject.primary.globalKey,
      loadFilterValues: (filter) async {
        final client = context.tryGetPlexClientForServer(ServerId(serverId));
        if (client == null) return const [];
        return client.getFilterValues(filter.key);
      },
      cachedValues: defs.cachedValues.isEmpty ? null : defs.cachedValues,
      onFiltersChanged: (filters) => pending = filters,
    ).then((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(model, _model) || listEquals<LibraryFilter>(pending, _model.filters)) return;
        unawaited(_model.applyFilters(pending));
        _resetGridPosition();
        _focus?.focus(NgLibraryKeys.sort);
      });
    });
  }

  void _resetGridPosition() {
    _gridIndex = 0;
    _gridTitleKey = null;
    if (_grid.hasClients) _grid.jumpTo(0);
  }

  // ---- More ----

  void _openMore() {
    final frame = context.findAncestorStateOfType<NgShellFrameState>();
    if (frame == null) return;
    final primary = subject.primary;
    final items = <NgMenuItem>[
      // Recommended shows the round "..." button beside the clock instead of the three pills (S4): its panel
      // leads with the two pills' actions, then everything More holds on the other tabs.
      if (_compactHeader) ...[
        NgMenuItem(id: 'search', label: t.common.search, icon: Symbols.search_rounded, onSelect: _openSearch),
        NgMenuItem(
          id: 'sort-filter',
          label: t.ng.sortAndFilter,
          icon: Symbols.tune_rounded,
          onSelect: _openSortAndFilter,
        ),
      ],
      if (_tab == LibraryTabType.browse && _model.count > 0)
        NgMenuItem(id: 'select', label: t.ng.select, icon: Symbols.check_box_rounded, onSelect: _startSelection),
      ...?widget.libraryMenu?.call(),
      if (primary.kind == MediaKind.movie)
        NgMenuItem(
          id: 'random',
          label: t.libraries.playRandomMovie,
          icon: Symbols.casino_rounded,
          onSelect: () => unawaited(widget.actions.playRandom(context, primary)),
        ),
      if (widget.actions.canShuffle(primary))
        NgMenuItem(
          id: 'shuffle',
          label: t.common.shuffle,
          icon: Symbols.shuffle_rounded,
          onSelect: () => unawaited(widget.actions.shuffle(context, primary)),
        ),
      NgMenuItem(
        id: 'find-next',
        label: t.discover.findNext.open,
        icon: Symbols.auto_awesome_rounded,
        onSelect: () => widget.actions.findNext(context, primary.globalKey),
      ),
      NgMenuItem(
        id: 'remember-tab',
        label: t.ng.s3c.detail.rememberLast,
        icon: Symbols.tab_rounded,
        checked: _rememberTab,
        onSelect: () => unawaited(_toggleTabMemory()),
      ),
      NgMenuItem(
        id: 'refresh',
        label: _missing.isEmpty ? t.common.refresh : '${t.common.retry} · ${_missing.join(", ")}',
        icon: Symbols.refresh_rounded,
        onSelect: () => unawaited(_missing.isEmpty ? refresh() : _retryTab()),
      ),
      if (widget.onOpenClassic != null)
        NgMenuItem(
          id: 'classic',
          label: t.ng.classicView,
          icon: Symbols.view_list_rounded,
          onSelect: widget.onOpenClassic!,
        ),
      NgMenuItem(
        id: 'manage',
        label: t.libraries.manageLibraries,
        icon: Symbols.edit_rounded,
        onSelect: () => widget.actions.manageLibraries(context),
      ),
      NgMenuItem(
        id: 'files',
        label: t.fileSources.title,
        icon: Symbols.folder_open_rounded,
        onSelect: () => widget.actions.filesAndFolders(context),
      ),
      NgMenuItem(
        id: 'karaoke',
        label: karaokeText(context, 'title'),
        icon: Symbols.mic_rounded,
        onSelect: () => widget.actions.karaoke(context),
      ),
    ];
    frame.openMenu(items, right: true, returnTo: NgLibraryKeys.more);
  }

  /// Reloads the current tab (More > Refresh, the shell's refresh).
  Future<void> refresh() async {
    _rawHubs = null;
    if (_useTabCache) NgLibraryTabCache.invalidate(_subjectCacheKey);
    _hubs = null;
    _collections = null;
    _playlists = null;
    _genres = null;
    _subjectEpoch++;
    _loading.clear();
    _failed.clear();
    _missingCollections.clear();
    final started = _modelStarted;
    if (_tab == LibraryTabType.browse) _ensureModelStarted();
    // Everything on the page is fetched again, so what the model holds from here on is this session's.
    _modelSession = NgLibraryTabCache.session;
    await Future.wait([if (started) _model.reload(), if (_tab != LibraryTabType.browse) _loadTab(_tab, force: true)]);
  }

  // ---- Selection ----

  void _startSelection() {
    setState(() {
      _selecting = true;
      _selected.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_model.count > 0) _focusCell(_gridIndex.clamp(0, _model.count - 1));
    });
  }

  void _endSelection() {
    setState(() {
      _selecting = false;
      _selected.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_model.count > 0) _focusCell(_gridIndex.clamp(0, _model.count - 1));
    });
  }

  Future<void> _markSelection(bool watched) async {
    final items = <MediaItem>[];
    for (var i = 0; i < _model.count; i++) {
      final title = _model.titleAt(i);
      if (title != null && _selected.contains(title.key)) {
        // Every copy: one card is one film (shared watched state), else the card's own copy.
        items.addAll(widget.shareWatched ? title.items : [title.display]);
      }
    }
    if (items.isEmpty) return;
    final changed = await widget.actions.markWatched(context, items, watched: watched);
    if (!mounted || !changed) return;
    _endSelection();
    unawaited(_model.reload());
  }

  // ---- Build ----

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final left = tokens.contentLeft - tokens.railRestWidth;
    final recommended = _tab == LibraryTabType.recommended;
    return Focus(
      focusNode: _pageFocus,
      child: NgFocusRegion(
        regionKey: NgLibraryKeys.root,
        initial: NgLibraryKeys.tab(_tab),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(top: _tab == LibraryTabType.recommended ? 0 : 82, child: _body(tokens, left)),
            // The head leaves room for the clock at the right (S2 library boards).
            // Always in the list (a conditional child would shift the tabs' element positions and lose their focus).
            Positioned(
              left: left,
              top: 54, // S5: the count sits directly under the tab bar
              right: tokens.contentRightInset + 96,
              child: recommended ? const SizedBox.shrink() : _head(tokens),
            ),
            // Recommended: the tab pills lead the page at the top, the pills sit left of the clock (R7 R4).
            // One header for every tab (R9 P5): the tab pills lead at y 30 (text at 30 dp or more, P4), the pills sit
            // left of the clock; grid tabs add their title line under them.
            // R11 G3: one shared top shade behind the header over the Recommended hero art (always in the list).
            recommended
                ? const Positioned(left: 0, right: 0, top: 0, child: NgTopShade())
                : const Positioned(top: 0, left: 0, child: SizedBox.shrink()),
            Positioned(left: left - NgGlassTabBar.segmentPadding, top: 17, child: _tabBar(tokens)),
            // Always in the list (a conditional child would shift the tabs' element positions and lose their focus).
            Positioned(right: tokens.contentRightInset + _clockGap, top: 14, child: _pills(tokens)),
            Positioned(top: 0, right: 0, child: recommended ? const NgClockTone() : const SizedBox.shrink()),
            Positioned(
              top: 22,
              right: tokens.contentRightInset,
              child: SystemClock(
                now: NgLibraryScreen.debugNow ?? DateTime.now,
                style: tokens
                    .text(13, 18, const Color(0xFFE2E8F0), weight: FontWeight.w600)
                    .copyWith(
                      shadows: const [Shadow(color: Color(0xBF000000), blurRadius: 8, offset: Offset(0, 1))],
                    ),
              ),
            ),
            if (_tab == LibraryTabType.browse && !_foldersMode && _model.letters.isNotEmpty && !_selecting)
              Positioned(
                left: MediaQuery.sizeOf(context).width - 64 - tokens.railRestWidth - 7,
                top: 86,
                child: NgAlphaStrip(
                  letters: _model.letters,
                  current: _model.letterFilter ?? _model.letterAt(_gridIndex),
                  keyFor: NgLibraryKeys.letter,
                  onKey: _onAlphaKey,
                ),
              ),
            if (_searchOpen)
              Positioned.fill(
                child: NgLibrarySearchPanel(
                  key: _searchKey,
                  definitions: _model.filterDefinitions,
                  subject: subject,
                  data: widget.data,
                  actions: widget.actions,
                  shareWatched: widget.shareWatched,
                  onClose: _closeSearch,
                  onSearchEverywhere: widget.onSearchEverywhere,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The title count without filters, remembered from when none were on (else the libraries' own item counts).
  int? _fullCount;

  Widget _head(NgTokens tokens) {
    final filtered = _model.activeFilterCount > 0 || _model.letterFilter != null;
    // A merged group loads in pieces (and a sort change reloads it): the running count is only a partial title
    // count until every copy is in. Remember the finished, unfiltered count and show it meanwhile, so any sort
    // names the same number of titles as Browse (Audience Rating showed 1,200 of 1,681 mid-load).
    if (!filtered && _model.count > 0 && _model.isComplete) _fullCount = _model.count;
    final count = !filtered && _model.unavailable.isEmpty && !_model.isComplete && _fullCount != null
        ? _fullCount!
        : _model.count;
    final libraryTotal = subject.members.fold<int>(0, (sum, library) => sum + (library.itemCount ?? 0));
    // The title count remembered with no filter first (merged copies count once). A merged group whose unfiltered
    // count was never seen names no total: its libraries' item totals count a film once per copy (2,044 for 1,697).
    final full =
        _fullCount ?? (_model.isMerged ? null : _model.unfilteredCount ?? (libraryTotal > 0 ? libraryTotal : null));
    // S2 board: "1,678 titles"; with a filter on, "673 of 1,705" (12-10).
    final number = NumberFormat.decimalPattern(Localizations.maybeLocaleOf(context)?.toLanguageTag());
    final countText = filtered && full != null && full != count
        ? t.ng.countOf(count: number.format(count), total: number.format(full))
        : t.ng.titlesCount(count: number.format(count));
    // The sort, as the board words it ("Title A to Z"), wherever the page has one (not Recommended).
    // S4 puts the sort inside the Sort & filter pill instead.
    final String? sort = _tab == LibraryTabType.browse ? _sortPhrase : null;
    // K2: the Collections and Playlists tabs count what they show, not the library's titles.
    final tabCount = switch (_tab) {
      LibraryTabType.collections => _collections?.length,
      LibraryTabType.playlists => _playlists?.length,
      _ => null,
    };
    final shownCount = tabCount ?? count;
    final shownText = switch (_tab) {
      LibraryTabType.collections when tabCount != null => t.ng.collectionCount(n: tabCount),
      LibraryTabType.playlists when tabCount != null => t.ng.playlistCount(n: tabCount),
      _ => countText,
    };
    // A merged group seen for the first time counts up as each of its libraries comes in ("800 titles", then
    // "1,700 titles"): no number is shown until the whole count is known.
    final counting = tabCount == null && !filtered && _model.isMerged && !_model.isComplete && _fullCount == null;
    // An empty result keeps its count ("0 titles") so the head line is never a bare " . Title A to Z".
    final showCount = !counting && (shownCount > 0 || (_tab == LibraryTabType.browse && !_model.isLoading));
    return Text.rich(
      TextSpan(
        children: [
          if (showCount)
            // 12 dp between the title and the count (R3): two spaces plus letter spacing.
            TextSpan(
              children: [TextSpan(text: shownText)],
              style: tokens.text(11, 18, const Color(0xFF7C8696), weight: FontWeight.w500),
            ),
          if (_missing.isNotEmpty)
            TextSpan(
              text: '  ·  ${t.ng.loadFailed} · ${_missing.join(", ")} · ${t.common.retry} (…) ',
              style: tokens.text(11, 18, tokens.textPrimary),
            ),
          if (sort != null)
            TextSpan(
              text: showCount || _missing.isNotEmpty ? '  ·  $sort' : sort,
              style: tokens.text(11, 18, const Color(0xFF7C8696), weight: FontWeight.w500),
            ),
          if (_selecting)
            TextSpan(
              text: '  ·  ${t.ng.selectedCount(count: _selected.length)}',
              style: tokens.text(11, 18, tokens.accent, weight: FontWeight.w600),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// The glass segmented tab bar with its sliding pill (S4).
  Widget _tabBar(NgTokens tokens) => NgFocusRegion(
    regionKey: NgLibraryKeys.tabs,
    initial: NgLibraryKeys.tab(_tab),
    child: NgGlassTabBar(
      labels: [for (final tab in _tabs) _tabLabel(tab)],
      chosen: _tabs.indexOf(_tab),
      itemBuilder: (context, i, width) => NgFocusableBuilder(
        focusKey: NgLibraryKeys.tab(_tabs[i]),
        onKey: (key) => _onTabKey(i, key),
        onFocused: () => _focusedTab(_tabs[i]),
        builder: (context, focused) =>
            NgSegmentLabel(label: _tabLabel(_tabs[i]), width: width, focused: focused, chosen: _tabs[i] == _tab),
      ),
    ),
  );

  static double _textWidth(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// Whether the tab row (from x 98) and the right-aligned pills (ending 48 from the page's right edge) would come
  /// closer than 46 dp with full labels.
  bool _pillsWouldOverlap(NgTokens tokens, List<String> labels, List<IconData?> icons) {
    final tabs =
        NgGlassTabBar.widthsFor([for (final tab in _tabs) _tabLabel(tab)], tokens).fold<double>(0, (a, b) => a + b) +
        NgGlassTabBar.inset * 2;
    var pills = 0.0;
    for (var i = 0; i < labels.length; i++) {
      pills += _textWidth(labels[i], tokens.buttonLabel(tokens.textPrimary, focused: true)) + 32;
      if (icons[i] != null) pills += 23;
      if (i > 0) pills += 18;
    }
    final pageWidth = MediaQuery.sizeOf(context).width - tokens.railRestWidth;
    final tabsRight = tokens.contentLeft - tokens.railRestWidth - 6 + tabs;
    final pillsLeft = pageWidth - tokens.contentRightInset - pills - 100;
    return tabsRight + 46 > pillsLeft;
  }

  /// Clock width (about 62 dp) plus 22 px (13.75 dp) between the clock and the buttons.
  static const double _clockGap = 76;

  Widget _pills(NgTokens tokens) {
    final keys = _pillKeys;
    if (_compactHeader) {
      return NgFocusRegion(
        regionKey: NgLibraryKeys.pills,
        child: NgFocusableBuilder(
          focusKey: NgLibraryKeys.more,
          onKey: (key) => _onPillKey(0, key),
          builder: (context, focused) => NgRoundGlassButton(
            key: const ValueKey('ng-library-more-round'),
            icon: Symbols.more_horiz_rounded,
            focused: focused,
          ),
        ),
      );
    }
    final labels = _selecting
        ? [t.mediaMenu.markAsWatched, t.mediaMenu.markAsUnwatched, t.ng.done]
        : [
            t.common.search,
            _model.activeFilterCount > 0 ? '${t.ng.sortAndFilter} · ${_model.activeFilterCount}' : t.ng.sortAndFilter,
            t.ng.more,
          ];
    var icons = <IconData?>[_selecting ? null : Symbols.search_rounded, null, null];
    // The tab row and the pills never overlap: when they would not keep 46 apart, Search and Sort & filter become
    // icon-only pills (12-10).
    final shown = [...labels];
    if (!_selecting && _pillsWouldOverlap(tokens, labels, icons)) {
      shown[0] = '';
      shown[1] = _model.activeFilterCount > 0 ? '${_model.activeFilterCount}' : '';
      icons = [Symbols.search_rounded, Symbols.tune_rounded, null];
    }
    return NgFocusRegion(
      regionKey: NgLibraryKeys.pills,
      child: Row(
        children: [
          for (var i = 0; i < keys.length; i++) ...[
            if (i > 0) const SizedBox(width: 18),
            NgFocusableBuilder(
              focusKey: keys[i],
              onKey: (key) => _onPillKey(i, key),
              // A right-aligned row: a focused pill grows from its right edge (S3).
              builder: (context, focused) => NgPillButton(
                label: shown[i],
                focused: focused,
                icon: icons[i],
                growFrom: Alignment.centerRight,
                solid: true,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _body(NgTokens tokens, double left) {
    final region = NgLibraryKeys.region(_tab);
    final child = switch (_tab) {
      LibraryTabType.browse => _browse(tokens, left),
      LibraryTabType.recommended => _recommended(tokens, left),
      LibraryTabType.collections => _collectionsBody(tokens, left),
      LibraryTabType.playlists => _playlistsBody(tokens, left),
      LibraryTabType.genres => _genresBody(tokens, left),
    };
    final focusRegion = NgFocusRegion(key: ValueKey('ng-library-body-${_tab.name}'), regionKey: region, child: child);
    // Recommended is the hero band: it fills the page, art under the rail (no clip).
    return _tab == LibraryTabType.recommended ? focusRegion : ClipRect(clipper: const _BodyClip(), child: focusRegion);
  }

  Widget _failure(double left) => Padding(
    padding: EdgeInsets.only(left: left, top: 24),
    child: Align(
      alignment: Alignment.topLeft,
      child: NgStateBlock(
        icon: 'refresh',
        title: t.ng.loadFailed,
        body: _missing.isEmpty ? subject.title : _missing.join(', '),
        actions: [
          NgPill(
            label: t.common.retry,
            icon: 'refresh',
            autofocus: true,
            focusKey: NgLibraryKeys.region(_tab).child('retry'),
            onPressed: () => unawaited(_retryTab()),
          ),
        ],
      ),
    ),
  );

  Widget _message(NgTokens tokens, double left, String text) => Padding(
    padding: EdgeInsets.only(left: left, top: 24),
    child: Text(text, style: tokens.body),
  );

  /// An empty tab says so in the middle of the page (the tile tabs: Collections, Playlists, Genres).
  Widget _centeredState(double left, {required String icon, required String title, String? body}) => Padding(
    padding: EdgeInsets.only(left: left, bottom: 90),
    child: Center(
      child: NgStateBlock(icon: icon, title: title, body: body),
    ),
  );

  /// The NG empty state of the Browse grid; with filters on it carries a focused "Clear filters" action.
  Widget _emptyBrowse(double left) {
    final filtered = _model.filters.isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(left: left, top: 24),
      child: Align(
        alignment: Alignment.topLeft,
        child: NgStateBlock(
          icon: filtered ? 'filter' : 'grid',
          title: t.ng.b11.library.noItemsTitle,
          body: filtered ? t.ng.b11.library.noMatchBody : t.ng.b11.library.emptyBody,
          actions: [
            if (filtered)
              NgPill(
                key: const ValueKey('ng-library-clear-filters'),
                focusKey: NgLibraryKeys.clearFilters,
                label: t.ng.b11.library.clearFilters,
                icon: 'x',
                autofocus: true,
                onPressed: () {
                  unawaited(_model.applyFilters(const []));
                  _resetGridPosition();
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Group by > Folders: the library's folders as NG rows, opening in place.
  Widget _folderBody(double left) => Padding(
    padding: EdgeInsets.only(left: left),
    child: NgFolderBrowser(
      key: _folderKey,
      data: widget.data as NgFolderData,
      library: subject.primary,
      actions: widget.actions,
      keyFor: (index) => NgLibraryKeys.cell(LibraryTabType.browse, index),
      onUp: () => _focus?.focus(NgLibraryKeys.tab(_tab)),
      onLeft: () => MainScreenFocusScope.focusSidebarOf(context),
      scroll: _grid,
    ),
  );

  Widget _browse(NgTokens tokens, double left) {
    if (_foldersMode) return _folderBody(left);
    if (_model.isLoading && _model.count == 0) return _NgGridPlaceholder(left: left);
    if (_model.error != null && _model.count == 0) return _failure(left);
    if (_model.count == 0) return _emptyBrowse(left);
    return Padding(
      padding: EdgeInsets.only(left: left),
      child: NgTitleGrid(
        key: const ValueKey('ng-library-grid'),
        decorate: (context, item, card) => widget.actions.decorate(context, item, card),
        scale: _scale,
        list: _listMode,
        failedAt: _model.pageFailed,
        onRetry: (index) => unawaited(_model.retryPage(index)),
        count: _model.count,
        titleAt: _model.titleAt,
        keyFor: (index) => NgLibraryKeys.cell(LibraryTabType.browse, index),
        onKey: _onGridKey,
        onFocused: _onGridFocused,
        controller: _grid,
        topPadding: 16,
        shareWatched: widget.shareWatched,
        artworkFor: widget.actions.artworkFor,
        isSelected: _selecting
            ? (index) {
                final title = _model.titleAt(index);
                return title != null && _selected.contains(title.key);
              }
            : null,
      ),
    );
  }

  Widget _recommended(NgTokens tokens, double left) {
    final hubs = _hubs;
    if (hubs == null) {
      return _failed.contains(LibraryTabType.recommended) ? _failure(left) : _NgGridPlaceholder(left: left);
    }
    if (hubs.isEmpty) return _message(tokens, left, t.hubDetail.noItemsFound);
    final rows = [
      for (final (index, hub) in hubs.indexed)
        // Continue watching: the same 16:9 cards as Home, with the progress bar and the "S2 E13 · 9 min left" caption.
        NgBandRow(
          id: '${hub.serverId}:${hub.id}:$index',
          title: ngHubTitle(hub.title),
          autoSlide:
              hub.heroStyle &&
              hub.heroAutoSlide &&
              (SettingsService.instanceOrNull?.read(SettingsService.showHeroSection) ?? true),
          onViewAll: hub.more
              ? () {
                  final lib = subject.primary;
                  NgHomeViewAll.open(
                    context,
                    hub.copyWith(serverId: hub.serverId ?? lib.serverId, libraryId: hub.libraryId ?? lib.id),
                    null,
                    refresh: () => unawaited(_loadTab(LibraryTabType.recommended, force: true)),
                  );
                }
              : null,
          shape:
              _isContinue(hub) &&
                  (SettingsService.instanceOrNull?.read(SettingsService.episodePosterMode) ??
                          EpisodePosterMode.episodeThumbnail) ==
                      EpisodePosterMode.episodeThumbnail
              ? HomeCardShape.landscape
              : HomeCardShape.poster,
          items: hub.items,
        ),
    ];
    // The hero shows the first card (Continue watching, when the library has it) until the viewer moves, then follows
    // focus (the same band as Home). Isolated in ListenableBuilder so moving between cards never rebuilds the rows.
    final start = rows.expand((row) => row.items).firstOrNull;
    if (_follow.item == null && start != null && !_follow.isReady(start)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _follow.prime(start);
      });
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ListenableBuilder(
          listenable: _follow,
          builder: (context, _) {
            final heroItem = _follow.item ?? (start == null ? null : _follow.enrich(start));
            return NgSpotlightBackdrop(
              key: ValueKey(SettingsService.instanceOrNull?.read(SettingsService.hideSpoilers)),
              item: heroItem,
              left: -tokens.railRestWidth,
              height: NgSpotlightBackdrop.boxHeight,
              neighbors: _follow.neighbors,
              sync: _heroSync,
              art: heroItem == null ? null : widget.actions.artworkFor(heroItem),
            );
          },
        ),
        Positioned.fill(
          child: NgBandRows(
            key: _band,
            rows: rows,
            left: left,
            rowsTop: NgSpotlightLayout.height,
            rowKey: NgLibraryKeys.row,
            itemKey: NgLibraryKeys.rowItem,
            onNavigate: _follow.markNavigated,
            onKey: _onBandKey,
            onItemFocused: (r, i) => _follow.follow(rows[r].items[i], rows[r].items, i),
            cardBuilder: (context, row, r, i, card) {
              final title = _enriched(row.items[i]);
              final item = title.cardItem(shared: widget.shareWatched);
              return widget.actions.decorate(
                context,
                item,
                continueWatching: hubs[r].isContinueWatchingHub,
                onChanged: () => unawaited(_loadTab(LibraryTabType.recommended, force: true)),
                NgHomeCard(
                  item: item,
                  shape: row.shape,
                  size: card.size,
                  format: title.format,
                  progress: widget.shareWatched ? title.progress : null,
                  focusKey: card.focusKey,
                  artwork: widget.actions.artworkFor(item),
                  fullCard: SettingsService.instanceOrNull?.read(SettingsService.tvFullCardLayout) ?? false,
                  captionOnFocus: false,
                  onFocused: card.onFocused,
                  onKey: card.onKey,
                ),
              );
            },
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: NgSpotlightLayout.height,
          child: ListenableBuilder(
            listenable: _follow,
            builder: (context, _) {
              final followed = _follow.item;
              final heroItem = followed ?? (start == null ? null : _follow.enrich(start));
              final heroReady = followed != null || start == null || _follow.isReady(start);
              if (heroItem == null || !heroReady) return const SizedBox.shrink();
              return Padding(
                padding: EdgeInsets.only(left: left),
                child: NgSpotlight(
                  picks: [heroItem],
                  index: 0,
                  kicker: (_) => '',
                  onKey: (_) => false,
                  onStep: (_) {},
                  showActions: false,
                  logoMaxHeight: 65,
                  // K6/G5: the synopsis is top-anchored (y 182 + the shift), so the box height never moved it. The shift
                  // decides: 16 dp clear of the first row's title (y 300); an episode hero adds a title line (20 dp).
                  bandShift: ngLibraryHeroShift(heroItem),
                  sync: _heroSync,
                  libraryMeta: true,
                ),
              );
            },
          ),
        ),
        NgBandBottomFade(left: -tokens.railRestWidth),
      ],
    );
  }

  Widget _collectionsBody(NgTokens tokens, double left) {
    final collections = _collections;
    if (collections == null) {
      return _failed.contains(LibraryTabType.collections) ? _failure(left) : _NgGridPlaceholder(left: left);
    }
    if (collections.isEmpty) {
      return _centeredState(left, icon: 'layers', title: t.hubDetail.noItemsFound);
    }
    return _tileList(tokens, left, LibraryTabType.collections, collections.length, (index, size) {
      final item = collections[index].display;
      return _ArtTileBody(
        title: _ambiguousTitles.contains(item.displayTitle.toLowerCase())
            ? '${item.displayTitle} · ${_collectionLabels[item.globalKey] ?? item.libraryTitle ?? item.id} · ${item.id}'
            : item.displayTitle,
        subtitle: item.leafCount == null ? null : t.playlists.itemCount(count: item.leafCount!),
        art: (item.artPath ?? '').isNotEmpty
            ? _tileArt(item.artPath, item.serverId, size)
            : _tileArt(item.thumbPath, item.serverId, size, type: ImageType.poster),
        seed: item.globalKey,
      );
    }, (index) => widget.actions.open(context, collections[index].display));
  }

  /// The art of a tile on the server it came from; null with no path (the tile is then a tinted one).
  Widget? _tileArt(String? path, String? serverId, Size size, {ImageType type = ImageType.art}) {
    if (path == null || path.isEmpty) return null;
    return OptimizedMediaImage(
      client: context.watchArtworkClient(serverIdOrNull(serverId)),
      imagePath: path,
      width: size.width,
      height: size.height,
      fit: BoxFit.cover,
      imageType: type,
      placeholder: (context, url) => const SizedBox.shrink(),
      errorWidget: (context, url, error) => const SizedBox.shrink(),
    );
  }

  Widget _playlistsBody(NgTokens tokens, double left) {
    final playlists = _playlists;
    if (playlists == null) {
      return _failed.contains(LibraryTabType.playlists) ? _failure(left) : _NgGridPlaceholder(left: left);
    }
    if (playlists.isEmpty) {
      // K3: the NG empty state (st board), in the middle of the page.
      return _centeredState(left, icon: 'list', title: t.ng.noPlaylistsTitle, body: t.ng.noPlaylistsBody);
    }
    return _tileList(
      tokens,
      left,
      LibraryTabType.playlists,
      playlists.length,
      (index, size) => _ArtTileBody(
        title: playlists[index].title,
        subtitle: playlists[index].leafCount == null ? null : t.playlists.itemCount(count: playlists[index].leafCount!),
        art: _tileArt(
          playlists[index].displayImagePath,
          playlists[index].serverId ?? subject.primary.serverId,
          size,
          type: ImageType.square,
        ),
        seed: playlists[index].title,
      ),
      (index) => widget.actions.open(context, playlists[index]),
    );
  }

  Widget _genresBody(NgTokens tokens, double left) {
    final genres = _genres;
    if (genres == null) {
      return _failed.contains(LibraryTabType.genres) ? _failure(left) : _NgGridPlaceholder(left: left);
    }
    if (genres.isEmpty) return _centeredState(left, icon: 'grid', title: t.hubDetail.noItemsFound);
    return _tileList(
      tokens,
      left,
      LibraryTabType.genres,
      genres.length,
      (index, size) => _ArtTileBody(
        title: genres[index].title,
        art: _tileArt(genres[index].artPath, subject.primary.serverId, size),
        seed: genres[index].title,
        accent: genres[index].accentRgb,
      ),
      (index) => unawaited(_openGenre(genres[index])),
    );
  }

  /// Wide art tiles across the whole page, [tileColumns] to a row (collections, playlists, genres): 16:9 each, so
  /// the page has no empty half.
  Widget _listTile(
    LibraryTabType tab,
    int index,
    int count,
    int columns,
    Size size,
    void Function(int) open,
    Widget Function(int, Size) body,
  ) {
    final tile = NgLabelTile(
      focusKey: NgLibraryKeys.cell(tab, index),
      size: size,
      onKey: (key) => _onTileKey(tab, index, count, columns, key, () => open(index)),
      child: body(index, size),
    );
    final item = switch (tab) {
      LibraryTabType.collections => _collections![index].display,
      LibraryTabType.playlists => _playlists![index],
      _ => null,
    };
    if (item == null) return tile;
    void refresh() => unawaited(_loadTab(tab, force: true));
    return MediaContextMenu(
      item: item,
      onListRefresh: refresh,
      onRefresh: (_) => refresh(),
      presenter: (context, title, choices) => showNgMorePanel(
        context,
        info: const NgMoreInfo(subtitle: ''),
        title: title ?? (item is MediaPlaylist ? item.title : (item as MediaItem).displayTitle),
        choices: choices,
      ),
      child: tile,
    );
  }

  Widget _tileList(
    NgTokens tokens,
    double left,
    LibraryTabType tab,
    int count,
    Widget Function(int index, Size size) body,
    void Function(int index) open,
  ) {
    const columns = tileColumns;
    final pageWidth = MediaQuery.sizeOf(context).width - tokens.railRestWidth;
    final room = pageWidth - left - NgObsidian.leadInset - tokens.contentRightInset;
    final width = ((room - (columns - 1) * tokens.cardGap) / columns).floorToDouble();
    final size = Size(width, (width * 9 / 16).roundToDouble());
    _tilePitch = size.height + 16;
    final rows = (count / columns).ceil();
    return ListView.builder(
      controller: _tileScrollFor(tab),
      physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
      clipBehavior: Clip.none,
      padding: EdgeInsets.only(left: left + NgObsidian.leadInset, top: 18, bottom: 200),
      itemExtent: size.height + 16,
      itemCount: rows,
      itemBuilder: (context, row) => Row(
        children: [
          for (var column = 0; column < columns; column++) ...[
            if (column > 0) SizedBox(width: tokens.cardGap),
            if (row * columns + column < count)
              _listTile(tab, row * columns + column, count, columns, size, open, body),
          ],
        ],
      ),
    );
  }
}

/// Clips the page body under the head while leaving room above for a focused first row's ring and lift.
class _BodyClip extends CustomClipper<Rect> {
  const _BodyClip();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-64, 4, size.width + 40, size.height + 40);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}

/// The current value at the right of a popup row: the row end that reads the row's state, so on the white focus row
/// it draws in ink (it was a fixed light grey that vanished there).
class _MenuValue extends StatelessWidget {
  const _MenuValue(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => NgRowEnd.value(text, chevron: false);
}

/// The inside of a wide tile (Genres, Collections, Playlists): the art filling it under a soft bottom shade with the
/// name and count on it, or, with no art, a tint (the server's, else one from the name) with the name centred.
class _ArtTileBody extends StatelessWidget {
  const _ArtTileBody({required this.title, required this.seed, this.subtitle, this.art, this.accent});

  final String title;
  final String? subtitle;
  final Widget? art;
  final String seed;

  /// The server's tint as 0xRRGGBB.
  final int? accent;

  Color _tint() {
    if (accent != null) return Color(0xFF000000 | accent!);
    final hue = (seed.hashCode.abs() % 360).toDouble();
    return HSLColor.fromAHSL(1, hue, .42, .26).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final tint = _tint();
    final hasArt = art != null;
    return ClipRRect(
      key: ValueKey('ng-art-tile-$seed'),
      borderRadius: BorderRadius.circular(tokens.collectionRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tint, Color.alphaBlend(const Color(0xB3000000), tint)],
              ),
            ),
          ),
          ?art,
          // The shade under the name: it keeps the text legible over any art.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [const Color(0x00000000), Color(hasArt ? 0xCC000000 : 0x33000000)],
                stops: const [.35, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Align(
              alignment: hasArt ? Alignment.bottomLeft : Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: hasArt ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: hasArt ? TextAlign.start : TextAlign.center,
                    style: tokens.text(15, 20, const Color(0xFFFFFFFF), weight: FontWeight.w700),
                  ),
                  if (subtitle != null)
                    Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: tokens.meta),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quiet static poster stand-ins while the first titles load; never a shimmer.
class _NgGridPlaceholder extends StatelessWidget {
  const _NgGridPlaceholder({required this.left});

  final double left;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final size = tokens.gridPosterSize;
    return Padding(
      padding: EdgeInsets.only(left: left, top: 16),
      child: Row(
        children: [
          for (var i = 0; i < NgTitleGrid.columnsFor(context); i++) ...[
            if (i > 0) SizedBox(width: tokens.cardGap),
            Container(
              width: size.width,
              height: size.height,
              decoration: BoxDecoration(
                color: tokens.placeholder,
                borderRadius: BorderRadius.circular(tokens.posterRadius),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A server hub title in the app's sentence case with the redundant kind dropped (R3: "Trending Movies This Week"
/// reads "Trending this week" inside the Movies library; "Recently Added Movies" reads "Recently added").
@visibleForTesting
String ngHubTitle(String title) {
  var out = title
      .replaceAll(RegExp(r'\s+in\s+(Movies|TV Shows|Shows)\b', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+(Movies|TV Shows|Shows)\b'), '')
      .trim();
  if (out.isEmpty) return title;
  // "Top by richard linklater": a person or title after "by" is a name, so it is title-cased, never lowered.
  final by = RegExp(r'^(.*?\bby\s+)(.+)$', caseSensitive: false).firstMatch(out);
  String name = '';
  if (by != null) {
    out = by.group(1)!.trimRight();
    name = by.group(2)!.split(RegExp(r'\s+')).map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
  }
  if (RegExp(r'^(Trending|Recently|Recent|Just|Top|Popular|New|Continue|Start)\b').hasMatch(out)) {
    final words = out.split(RegExp(r'\s+'));
    out = [
      words.first,
      for (final w in words.skip(1)) RegExp(r'^[A-Z][a-z]+$').hasMatch(w) ? w.toLowerCase() : w,
    ].join(' ');
  }
  return name.isEmpty ? out : '$out $name';
}

// ignore: unused-code
/// Drops the posters a hub row repeats from any row above it (R3: the earlier row wins; 12-10: "Trending" and
/// "Recently released" shared most of their posters), keeping a row whole while fewer than [minItems] would be
/// left; empty hubs go.
@visibleForTesting
List<MediaHub> ngDedupeConsecutiveHubs(List<MediaHub> hubs, {int minItems = 4}) {
  final result = <MediaHub>[];
  final above = <String>{};
  for (final hub in hubs) {
    if (hub.items.isEmpty) continue;
    final rest = [
      for (final item in hub.items)
        if (!above.contains(item.globalKey)) item,
    ];
    final kept = rest.length >= minItems ? hub.copyWith(items: rest) : hub;
    result.add(kept);
    above.addAll([for (final item in kept.items) item.globalKey]);
  }
  return result;
}

/// The Recommended order (R7 R4, LIB-REC-HERO-SPEC): Continue watching, then recently added, then the rest (the
/// "for you" and genre rows), then trending and popular, then collections. Stable inside each group.
@visibleForTesting
List<MediaHub> ngOrderHubs(List<MediaHub> hubs) {
  int rank(MediaHub hub) {
    final id = '${hub.identifier ?? ''} ${hub.title}'.toLowerCase();
    if (_isContinue(hub)) return 0;
    if (id.contains('recentlyadded') || id.contains('recently added') || id.contains('just added')) return 1;
    if (id.contains('released') || id.contains('recentlyreleased')) return 2;
    if (id.contains('collection')) return 5;
    if (id.contains('trending') || id.contains('popular') || id.contains('toprated') || id.contains('top rated')) {
      return 4;
    }
    return 3;
  }

  final indexed = [for (var i = 0; i < hubs.length; i++) (i, hubs[i])];
  indexed.sort((a, b) {
    final r = rank(a.$2).compareTo(rank(b.$2));
    return r != 0 ? r : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

bool _isContinue(MediaHub hub) {
  if (hub.usesContinueWatchingAction) return true;
  return const {'continue watching', 'on deck', 'next up'}.contains(hub.title.trim().toLowerCase());
}

/// One item per show in a hub of episodes (newest first): a row of one show's poster four times reads as a bug.
@visibleForTesting
MediaHub ngGroupHubByShow(MediaHub hub) {
  final seen = <String>{};
  final items = [
    for (final item in hub.items)
      if (seen.add(item.seriesGlobalKey ?? item.globalKey)) item,
  ];
  return items.length == hub.items.length ? hub : hub.copyWith(items: items);
}

/// Keep a server's short shelves intact. Only the actual viewing hub
/// contributes viewing history. A saved managed order takes precedence.
@visibleForTesting
List<MediaHub> ngPrepareHubs(List<MediaHub> hubs, {String? libraryKey}) {
  final prefs = SettingsService.instanceOrNull;
  final hidden =
      libraryKey != null && (prefs?.read(SettingsService.libraryContinueWatchingHidden).contains(libraryKey) ?? false);
  final visible = [
    for (final hub in hubs)
      if (hub.items.isNotEmpty &&
          !(hidden && (hub.isContinueWatchingHub || hub.title.toLowerCase() == 'continue watching')))
        hub,
  ];
  final filtered = prefs?.read(SettingsService.hideWatchedInHubs) == true ? withoutWatchedItems(visible) : visible;
  final ordered = ngOrderHubs([
    for (final hub in filtered)
      if (hub.items.isNotEmpty) _isContinue(hub) ? hub : ngGroupHubByShow(hub),
  ]);
  final saved = prefs?.read(SettingsService.libraryManagedRowOrder)[libraryKey];
  final rows = orderManagedHubs(ordered, saved);
  final overrides = prefs?.read(SettingsService.managedHubHeroOverrides);
  if (overrides == null || libraryKey == null) return rows;
  final cw = overrides[libraryContinueWatchingHeroOverrideKey(libraryKey)];
  return [
    for (final hub in rows)
      if (hub.isContinueWatchingHub)
        hub.copyWith(heroStyle: cw?.heroStyle, heroAutoSlide: cw?.heroAutoSlide)
      else
        withResolvedHeroOverride(hub, overrides),
  ];
}

/// How far the library hero's text drops so its two-line synopsis ends 16 dp above the first row's title: 62, or 42
/// when an episode's own title takes a line above the meta (the S2 band shift is 54, which left 24 dp for a film and 4 for an episode).
@visibleForTesting
double ngLibraryHeroShift(MediaItem item) => item.kind == MediaKind.episode && (item.title ?? '').isNotEmpty ? 24 : 44;

class NgCachedLibraryTabs {
  NgCachedLibraryTabs({required this.updatedAt});

  DateTime updatedAt;

  /// When the server last sent [hubs]; null for rows read back from disk.
  DateTime? hubsAt;
  List<MediaHub>? hubs;
  List<TitleGroup>? collections;
  List<MediaPlaylist>? playlists;
  List<LibraryGenre>? genres;
}

/// Bounded in-memory LRU cache + disk snapshot persistence for NG library tabs
/// (Recommended hubs, Collections, Playlists, Genres) and up to 3 active
/// [NgBrowseModel] instances so switching between Movies <-> TV Shows and
/// cold-starting a library renders immediately with zero spinner.
abstract final class NgLibraryTabCache {
  static const int _maxEntries = 8;
  static const int _maxBrowseModels = 3;
  static const int _maxDiskEntries = 64;
  static const int _diskVersion = 2; // Version 2 stores the server's hubs; Recommended prepares them on read.
  static const Duration _ttl = Duration(minutes: 3);
  static const Duration _staleAfter = Duration(seconds: 45);
  static const Duration _diskMaxAge = Duration(hours: 24);
  static const Duration _temporaryFileMaxAge = Duration(hours: 1);
  static int _tempCounter = 0;

  static final Map<String, NgCachedLibraryTabs> _entries = {};
  static final Map<String, ({NgBrowseModel model, DateTime parkedAt})> _browseModels = {};

  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  /// The profile the cache belongs to. Library keys are the same for every profile of a server, and what a profile
  /// may see is not, so memory is dropped on a switch and each profile has its own folder on disk.
  static String _profile = '';

  /// Moves on with every switch or [clear]. A fetch that started in an earlier session must not store its answer.
  static int _session = 0;
  static int get session => _session;

  static void useProfile(String? profileId) {
    final next = profileId ?? '';
    if (next == _profile) return;
    _profile = next;
    clear();
    unawaited(_pruneDiskCache());
  }

  static String keyOf(NgLibrarySubject subject) =>
      '${subject.primary.globalKey}|${subject.members.map((m) => m.globalKey).join(',')}';

  static NgCachedLibraryTabs? get(String key) {
    final e = _entries.remove(key);
    if (e == null) return null;
    if (now().difference(e.updatedAt) > _ttl) return null;
    _entries[key] = e;
    return e;
  }

  static bool isStale(String key) {
    // Only the hubs' own age counts: loading Genres or Playlists does not make old rows fresh.
    final at = _entries[key]?.hubsAt;
    return at == null || now().difference(at) > _staleAfter;
  }

  static NgCachedLibraryTabs _touch(String key) {
    final existing = _entries.remove(key);
    final entry = existing ?? NgCachedLibraryTabs(updatedAt: now());
    entry.updatedAt = now();
    _entries[key] = entry;
    while (_entries.length > _maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    return entry;
  }

  static void putHubs(String key, List<MediaHub> hubs, {required int session}) {
    if (session != _session) return;
    _touch(key)
      ..hubs = hubs
      ..hubsAt = now();
    unawaited(_writeDiskHubs(key, hubs));
  }

  static void putCollections(String key, List<TitleGroup> collections) => _touch(key).collections = collections;
  static void putPlaylists(String key, List<MediaPlaylist> playlists, {required int session}) {
    if (session == _session) _touch(key).playlists = playlists;
  }

  static void putGenres(String key, List<LibraryGenre> genres, {required int session}) {
    if (session == _session) _touch(key).genres = genres;
  }

  /// The model parked for [key], unless it has been away longer than [_ttl]: nothing refreshes a parked model, so an
  /// old one would hide titles added since.
  static NgBrowseModel? takeBrowseModel(String key) {
    final parked = _browseModels.remove(key);
    if (parked == null) return null;
    if (parked.model.hasCurrentGrouping && now().difference(parked.parkedAt) <= _ttl) return parked.model;
    parked.model.dispose();
    return null;
  }

  static void putBrowseModel(String key, NgBrowseModel model, {required int session}) {
    if (session != _session) {
      model.dispose();
      return;
    }
    final previous = _browseModels.remove(key);
    if (previous != null && !identical(previous.model, model)) previous.model.dispose();
    _browseModels[key] = (model: model, parkedAt: now());
    while (_browseModels.length > _maxBrowseModels) {
      final oldestKey = _browseModels.keys.first;
      _browseModels.remove(oldestKey)?.model.dispose();
    }
  }

  static void invalidate(String key) {
    _entries.remove(key);
    _browseModels.remove(key)?.model.dispose();
    unawaited(_deleteDiskHubs(key));
  }

  /// Drops what is in memory. The profile's rows on disk stay: they are what a cold start shows until the server
  /// answers, and the re-bind every launch ends with calls this.
  static void clear() {
    _session++;
    _entries.clear();
    for (final parked in _browseModels.values) {
      parked.model.dispose();
    }
    _browseModels.clear();
  }

  static Future<File> _diskFile(String key) async {
    // Read before the first await: the file belongs to the profile that asked, whoever is active when it lands.
    final folder = _safe(_profile);
    final root = await getApplicationSupportDirectory();
    return File(p.join(root.path, 'ng_library', folder, '${_safe(key)}.json'));
  }

  static String _safe(String value) {
    return sha256.convert(utf8.encode(value)).toString();
  }

  static Future<List<MediaHub>?> readDiskHubs(String key) async {
    try {
      final file = await _diskFile(key);
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map || decoded['version'] != _diskVersion) {
        unawaited(_deleteDiskHubs(key));
        return null;
      }
      final savedAt = DateTime.tryParse(decoded['savedAt'] as String? ?? '');
      if (savedAt == null || now().difference(savedAt) > _diskMaxAge) {
        unawaited(_deleteDiskHubs(key));
        return null;
      }
      final rawHubs = decoded['hubs'];
      if (rawHubs is! List) return null;
      final hubs = <MediaHub>[];
      for (final rawHub in rawHubs) {
        if (rawHub is! Map) continue;
        final rawItems = rawHub['items'];
        if (rawItems is! List) continue;
        final items = <MediaItem>[
          for (final rawItem in rawItems)
            if (rawItem is Map) MediaItem.fromJson(Map<String, dynamic>.from(rawItem)),
        ];
        hubs.add(
          MediaHub(
            id: rawHub['id'] as String? ?? '',
            identifier: rawHub['identifier'] as String?,
            title: rawHub['title'] as String? ?? '',
            type: rawHub['type'] as String? ?? 'mixed',
            items: items,
            size: (rawHub['size'] as num?)?.toInt() ?? items.length,
            more: rawHub['more'] as bool? ?? false,
            libraryId: rawHub['libraryId'] as String?,
            serverId: rawHub['serverId'] as String?,
            serverName: rawHub['serverName'] as String?,
          ),
        );
      }
      return hubs.isEmpty ? null : hubs;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeDiskHubs(String key, List<MediaHub> hubs) async {
    File? temp;
    try {
      final target = await _diskFile(key);
      await target.parent.create(recursive: true);
      final payload = jsonEncode({
        'version': _diskVersion,
        'savedAt': now().toIso8601String(),
        'hubs': [
          for (final h in hubs)
            {
              'id': h.id,
              if (h.identifier != null) 'identifier': h.identifier,
              'title': h.title,
              'type': h.type,
              'size': h.size,
              'more': h.more,
              if (h.libraryId != null) 'libraryId': h.libraryId,
              if (h.serverId != null) 'serverId': h.serverId,
              if (h.serverName != null) 'serverName': h.serverName,
              'items': [for (final item in h.items) item.copyWith(raw: null).toJson()],
            },
        ],
      });
      temp = File('${target.path}.${_tempCounter++}.tmp');
      await temp.writeAsString(payload, flush: true);
      await temp.rename(target.path);
      await _pruneDiskCache();
    } catch (_) {
      try {
        if (temp != null && await temp.exists()) await temp.delete();
      } catch (_) {}
    }
  }

  static Future<void> _deleteDiskHubs(String key) async {
    try {
      final file = await _diskFile(key);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  /// Removes expired snapshots and keeps the active profile's disk cache
  /// bounded. These files are app-owned snapshots, never server library data.
  static Future<void> _pruneDiskCache() async {
    try {
      final folder = _safe(_profile);
      final root = await getApplicationSupportDirectory();
      final directory = Directory(p.join(root.path, 'ng_library', folder));
      if (!await directory.exists()) return;
      final current = now();
      final snapshots = <({File file, DateTime modified})>[];
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        final temporary = name.endsWith('.tmp');
        if (!temporary && !name.endsWith('.json')) continue;
        try {
          final modified = (await entity.stat()).modified;
          final age = current.difference(modified);
          if ((temporary && age > _temporaryFileMaxAge) || (!temporary && age > _diskMaxAge)) {
            await entity.delete();
          } else if (!temporary) {
            snapshots.add((file: entity, modified: modified));
          }
        } on FileSystemException {
          // Another cache operation may have removed this stale entry already.
        }
      }
      snapshots.sort((a, b) => b.modified.compareTo(a.modified));
      for (final snapshot in snapshots.skip(_maxDiskEntries)) {
        try {
          await snapshot.file.delete();
        } on FileSystemException {
          // Concurrent invalidation is harmless.
        }
      }
    } catch (_) {
      // A cache cleanup failure must not prevent library browsing.
    }
  }

  /// Quietly pre-warms Recommended hubs for the top visible video libraries
  /// (e.g. Movies & TV Shows) after Home finishes initial paint so the first
  /// switch to a library opens immediately.
  /// One library's Recommended hubs as its page shows them: from the cache while fresh (unless [force]), else
  /// fetched and cached under the key the page itself uses (Home reads the TV libraries' Continue watching here).
  static Future<List<MediaHub>> hubsForLibrary(AppLibraryData data, MediaLibrary library, {bool force = false}) async {
    final subject = NgLibrarySubject.single(library);
    final key = keyOf(subject);
    final cached = force ? null : get(key)?.hubs;
    if (cached != null) return ngPrepareHubs(cached);
    final session = _session;
    final hubs = await data.hubs(library);
    // The server's hubs go in, never the filtered rows: the library page prepares them with its own settings.
    putHubs(key, hubs, session: session);
    return ngPrepareHubs(hubs);
  }

  static Future<void> prewarmSubjects(AppLibraryData data, List<NgLibrarySubject> subjects) async {
    await _pruneDiskCache();
    final session = _session;
    for (final s in subjects.take(2)) {
      if (session != _session) return;
      final key = keyOf(s);
      if (get(key)?.hubs != null) continue;
      // Hydrate memory from disk first so an immediate switch gets instant paint while network refreshes.
      final diskHubs = await readDiskHubs(key);
      if (session != _session) return;
      // No hubsAt: rows from disk are stale from the start, so a page that shows them refreshes them.
      if (diskHubs != null && get(key)?.hubs == null) _touch(key).hubs = diskHubs;
      try {
        putHubs(key, await data.hubs(s.primary), session: session);
      } catch (_) {
        // Best-effort background warmup.
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }
}
