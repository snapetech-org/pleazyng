import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../../focus/back_press.dart';
import '../../../i18n/strings.g.dart';
import '../../../media/catalog_item_ref.dart';
import '../../../media/library_filter_result.dart';
import '../../../media/library_query.dart';
import '../../../media/media_hub.dart';
import '../../../media/media_item.dart';
import '../../../screens/hub_detail_screen.dart' show HubFilterSource;
import '../../../focus/dpad_navigator.dart' show SelectKeyUpSuppressor;
import '../../../utils/app_logger.dart';
import '../../../widgets/media_context_menu.dart';
import '../../../widgets/overlay_sheet.dart';
import '../../core/memory/ng_memory_store.dart';
import '../../core/titles/title_group.dart';
import '../focus/ng_focus_controller.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../detail/ng_movie_page.dart' show NgMovieLayout;
import '../home/ng_home_cards.dart' show NgCardKey;
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_states.dart';
import '../library/ng_filters_panel.dart';
import '../library/ng_library_grid.dart';
import '../onboarding/ng_onb_page.dart' show NgClock;
import '../theme/ng_tokens.dart';

/// One page of a hub that pages from its media server. [items] extend the grid (or, with [replace], stand for the
/// whole hub: Plex hubs whose pages cannot be continued); [total] counts the hub's titles and [hasMore] says whether
/// the pager has another page to give.
class NgHubPage {
  const NgHubPage({required this.items, required this.total, this.replace = false, this.hasMore = false});
  final List<MediaItem> items;
  final int total;
  final bool replace;
  final bool hasMore;
}

/// Keith's paging for a server hub (`hub.more`): [first] is the first page, [next] the one after [loaded] titles
/// (his `fetchMoreHubItemsPage`; for a [NgHubPage.replace] hub the whole list). [next] keeps its own count of how far
/// it has read. With [onDemand] the grid asks for the
/// next page as focus nears the end (the offset-paged `.recent` hubs); otherwise it keeps loading the rest.
class NgHubPager {
  const NgHubPager({required this.first, required this.next, this.onDemand = false});
  final Future<NgHubPage> Function() first;
  final Future<NgHubPage> Function() next;
  final bool onDemand;
}

/// What a card's menu can ask of the grid: swap in a refetched title (after mark watched) or load the list again
/// (after a title was removed from Continue Watching), as Keith's hub screen does.
class NgHubGridControls {
  const NgHubGridControls({required this.refresh, required this.reload});
  final void Function(MediaItem source) refresh;
  final VoidCallback reload;
}

abstract final class NgHubGridKeys {
  static final NgFocusKey root = NgFocusKey('hub-grid');
  static NgFocusKey cell(int index) => root.child('cell:$index');
}

/// The "View all" page of an Explore row (5.12): the hub's title and count, Keith's [HubFilterSource] filters and a
/// sort as chips, and the hub's titles as the library's poster grid. The data is Keith's: the hub's own items first,
/// then everything his loader returns (`loadAllForHub`, or the filter source's `loadItems` for the chosen filters).
/// The filters editor is the NG [showNgFiltersPanel] over his filter logic, so every filter, value list and Plex watchlist filter is kept.
/// The grid shows the titles a screenful at a time and grows as focus reaches the end. OK opens the title (the
/// caller's [onOpen], Keith's navigation), Hold OK opens its menu ([onMenu]), Back pops to the tile.
class NgHubGrid extends StatefulWidget {
  const NgHubGrid({
    super.key,
    required this.hub,
    required this.onOpen,
    this.loadItems,
    this.filterSource,
    this.totalResults,
    this.onMenu,
    this.artworkFor,
    this.pager,
    this.decorate,
    this.refetch,
    this.openMenuOnHold = false,
  });

  final MediaHub hub;
  final Future<List<MediaItem>> Function()? loadItems;
  final HubFilterSource? filterSource;
  final int? totalResults;
  final Future<void> Function(BuildContext context, MediaItem item) onOpen;
  final Future<void> Function(BuildContext context, MediaItem item)? onMenu;
  final Widget? Function(MediaItem item)? artworkFor;

  /// A server hub's own paging (Keith's calls); the grid grows as pages arrive.
  final NgHubPager? pager;

  /// Wraps a card (Continue Watching: Keith's context menu with remove and mark watched on Hold OK).
  final Widget Function(BuildContext context, MediaItem item, Widget card, NgHubGridControls controls)? decorate;

  /// Hold OK opens the menu of the [decorate] wrapper under the focused card instead of calling [onMenu].
  final bool openMenuOnHold;

  /// Fetches a title again (Keith's `fetchItem`) for the card menu's refresh.
  final Future<MediaItem?> Function(MediaItem source)? refetch;

  /// Whether the NG grid can serve [hub]: it has everything, a loader, a filter source or a [pager].
  static bool canServe(
    MediaHub hub, {
    Future<List<MediaItem>> Function()? loadItems,
    HubFilterSource? filterSource,
    NgHubPager? pager,
  }) => !hub.more || loadItems != null || filterSource != null || pager != null;

  @override
  State<NgHubGrid> createState() => _NgHubGridState();
}

class _SortChoice {
  const _SortChoice(this.key, this.label, {this.descending = false});
  final String key;
  final String label;
  final bool descending;
}

class _NgHubGridState extends State<NgHubGrid> {
  static const int _pageRows = 4;

  final ScrollController _scroll = ScrollController();
  final FocusNode _firstChip = FocusNode(debugLabel: 'hub-grid-first-chip');
  final FocusNode _page = FocusNode(debugLabel: 'hub-grid-page');

  List<MediaItem> _items = const [];
  List<MediaItem> _view = const [];
  List<LibraryFilter> _filters = const [];
  LibraryFilterResult _filterOptions = LibraryFilterResult.empty;
  _SortChoice? _sort;
  bool _loading = false;
  bool _loaded = false;
  Object? _error;
  String? _emptyHint;
  int _shown = 0;
  int _generation = 0;
  int _total = 0;
  bool _more = false;
  bool _fetching = false;
  bool _moreFailed = false;

  /// This page is pushed on the root navigator, a sibling of the shell and so outside the shell's focus scope: it
  /// owns a scope of its own (as the Find your next page does) unless a test or caller put it under one.
  final NgRouteMemory _memory = NgRouteMemory();
  NgFocusController? _owned;

  NgFocusController? get _focus => _owned ?? NgFocusScope.maybeOf(context);

  @override
  void initState() {
    super.initState();
    final source = widget.filterSource;
    _items = widget.hub.items;
    _filters = source?.initialFilters ?? const [];
    if (widget.hub.more && (source?.canLoadInitially ?? true)) {
      unawaited(_load());
    } else if (source != null && !source.canLoadInitially) {
      _items = const [];
      _emptyHint = source.initialHint;
    }
    if (source != null) unawaited(_loadFilterOptions(source));
    _rebuildView(reset: true);
    _wantFirst();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (NgFocusScope.maybeOf(context) == null) _owned ??= NgFocusController(memory: _memory);
  }

  /// The page opens on its first title (once there is one), like the library, and again after every load, sort or
  /// filter change.
  void _wantFirst() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _shown > 0) _focusCell(0);
    });
  }

  @override
  void dispose() {
    _generation++;
    _owned?.dispose();
    _scroll.dispose();
    _firstChip.dispose();
    _page.dispose();
    super.dispose();
  }

  // ---- Data (Keith's rules, as in HubDetailScreen._loadMoreItems) ----

  Future<void> _load() async {
    final pager = widget.pager;
    if (pager != null && widget.filterSource == null && widget.loadItems == null) return _loadPaged(pager);
    final source = widget.filterSource;
    final loader = source == null ? widget.loadItems : () => source.loadItems(_filters);
    if (loader == null) {
      setState(() => _loaded = true);
      return;
    }
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await loader();
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = items;
        _loading = false;
        _loaded = true;
        _rebuildView(reset: true);
      });
      _wantFirst();
    } catch (error, stackTrace) {
      appLogger.w('NG hub grid: loading ${widget.hub.title} failed', error: error, stackTrace: stackTrace);
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadPaged(NgHubPager pager) async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await pager.first();
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page.items;
        _total = page.total;
        _more = page.hasMore;
        _loading = false;
        _loaded = true;
        _rebuildView(reset: true);
      });
      _wantFirst();
      if (!pager.onDemand) unawaited(_fetchMore(generation));
    } catch (error, stackTrace) {
      appLogger.w('NG hub grid: loading ${widget.hub.title} failed', error: error, stackTrace: stackTrace);
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  bool get _hasMore => widget.pager != null && _more;

  /// The next page(s) with Keith's calls: all the rest at once unless the pager is on demand (then one page).
  Future<void> _fetchMore(int generation) async {
    final pager = widget.pager;
    if (pager == null || _fetching || !_hasMore) return;
    _fetching = true;
    try {
      do {
        final page = await pager.next();
        if (!mounted || generation != _generation) return;
        setState(() {
          _moreFailed = false;
          _items = page.replace ? page.items : [..._items, ...page.items];
          _more = page.hasMore;
          if (!_more) _total = _items.length;
          _rebuildView();
        });
      } while (!pager.onDemand && _hasMore && mounted && generation == _generation);
    } catch (error, stackTrace) {
      appLogger.w('NG hub grid: more of ${widget.hub.title} failed', error: error, stackTrace: stackTrace);
      if (mounted && generation == _generation) _moreFailed = true;
    } finally {
      _fetching = false;
    }
  }

  Future<void> _loadFilterOptions(HubFilterSource source) async {
    try {
      final options = await source.loadFilters();
      if (!mounted) return;
      setState(() => _filterOptions = options);
    } catch (error, stackTrace) {
      appLogger.w('NG hub grid: filter list failed', error: error, stackTrace: stackTrace);
    }
  }

  void _rebuildView({bool reset = false}) {
    final sort = _sort;
    final list = List<MediaItem>.of(_items);
    if (sort != null) {
      final compare = _comparatorFor(sort.key);
      if (compare != null) list.sort((a, b) => sort.descending ? compare(b, a) : compare(a, b));
    }
    _view = list;
    if (reset) {
      _shown = 0;
    }
    _shown = _shown == 0 ? _initialCount() : _shown.clamp(0, _view.length);
  }

  int _initialCount() => 80.clamp(0, _view.length);

  static Comparator<MediaItem>? _comparatorFor(String key) {
    Comparator<MediaItem> by(Comparable<Object> Function(MediaItem item) value) =>
        (a, b) => value(a).compareTo(value(b));
    return switch (key) {
      'titleSort' => by((item) => (item.titleSort ?? item.title ?? '').toLowerCase()),
      'addedAt' => by((item) => item.addedAt ?? 0),
      'year' => by((item) => item.year ?? 0),
      'rating' => by((item) => item.rating ?? 0),
      _ => null,
    };
  }

  bool get _isCatalogHub => _items.firstOrNull?.isCatalogItem ?? widget.hub.items.firstOrNull?.isCatalogItem ?? false;

  List<_SortChoice> get _sortChoices => [
    _SortChoice('titleSort', t.hubDetail.title),
    _SortChoice('year', t.hubDetail.releaseYear, descending: true),
    if (!_isCatalogHub) _SortChoice('addedAt', t.hubDetail.dateAdded, descending: true),
    _SortChoice('rating', t.hubDetail.rating, descending: true),
  ];

  late final NgHubGridControls _controls = NgHubGridControls(
    refresh: (source) => unawaited(_refreshItem(source)),
    reload: () {
      if (widget.pager != null || widget.loadItems != null) unawaited(_load());
    },
  );

  Future<void> _refreshItem(MediaItem source) async {
    final refetch = widget.refetch;
    if (refetch == null) return;
    try {
      final updated = await refetch(source);
      if (updated == null || !mounted) return;
      setState(() {
        _items = [for (final item in _items) item.globalKey == source.globalKey ? updated : item];
        _rebuildView();
      });
    } catch (error) {
      appLogger.d('NG hub grid: refresh skipped for ${source.globalKey}', error: error);
    }
  }

  // ---- Chips ----

  Future<void> _pickSort() async {
    final choices = _sortChoices;
    final picked = await showNgChoiceDialog<String>(
      context,
      title: t.libraries.sort,
      current: _sort?.key,
      options: [for (final c in choices) (c.key, c.label)],
    );
    if (!mounted || picked == null || picked == _sort?.key) return;
    setState(() {
      _sort = choices.firstWhere((c) => c.key == picked);
      _rebuildView(reset: true);
    });
    _scrollToRow(0, animate: false);
    _wantFirst();
  }

  void _openFilters() {
    final source = widget.filterSource;
    if (source == null) return;
    SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
    var pending = _filters;
    showNgFiltersPanel(
      context,
      filters: _filterOptions.filters,
      cachedValues: _filterOptions.cachedValues,
      selected: _filters,
      serverId: 'catalog',
      libraryKey: widget.hub.id,
      loadFilterValues: source.loadFilterValues,
      onFiltersChanged: (filters) => pending = filters,
    ).then((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || listEquals<LibraryFilter>(pending, _filters)) return;
        _applyFilters(pending);
      });
    });
  }

  void _applyFilters(List<LibraryFilter> filters) {
    setState(() {
      _filters = filters;
      _items = const [];
      _emptyHint = null;
      _loaded = false;
      _rebuildView(reset: true);
    });
    _scrollToRow(0, animate: false);
    unawaited(_load());
  }

  void _removeFilter(LibraryFilter filter) => _applyFilters([
    for (final f in _filters)
      if (f != filter) f,
  ]);

  String _filterLabel(LibraryFilter filter) {
    final title = _filterOptions.filters.where((f) => f.filter == filter.field).firstOrNull?.title;
    final values = filter.values.join(', ');
    return '${title ?? filter.field}: $values';
  }

  // ---- Grid ----

  void _scrollToRow(int row, {bool animate = true}) {
    if (!_scroll.hasClients) return;
    final tokens = NgTokens.of(context);
    final target = ((row - 1).clamp(0, 1 << 30) * tokens.gridRowPitch).toDouble();
    final clamped = target > _scroll.position.maxScrollExtent ? _scroll.position.maxScrollExtent : target;
    if ((_scroll.offset - clamped).abs() < 1) return;
    if (animate) {
      unawaited(_scroll.animateTo(clamped, duration: tokens.rowScroll, curve: Curves.easeOutCubic));
    } else {
      _scroll.jumpTo(clamped);
    }
  }

  /// The grid has no A-Z strip, so it takes every column that fits before the page's right margin.
  int _columns() => NgTitleGrid.columnsFor(context, rightInset: NgTokens.of(context).contentRightInset);

  void _focusCell(int index) {
    final columns = _columns();
    _scrollToRow(index ~/ columns);
    final focus = _focus;
    if (focus == null) return;
    final key = NgHubGridKeys.cell(index);
    if (focus.focus(key)) return;
    var tries = 0;
    void retry(Duration _) {
      if (!mounted || tries++ > 6) return;
      if (!focus.focus(key)) WidgetsBinding.instance.addPostFrameCallback(retry);
    }

    WidgetsBinding.instance.addPostFrameCallback(retry);
  }

  /// Focus near the end of what is shown: show another few rows (the data is already loaded; this keeps the grid
  /// light, and is the paging step of the page).
  void _onCellFocused(int index) {
    final columns = _columns();
    if (_shown < _view.length && index >= _shown - columns * 2) {
      setState(() => _shown = (_shown + columns * _pageRows).clamp(0, _view.length));
    }
    final pager = widget.pager;
    if (pager != null && _hasMore && (pager.onDemand || _moreFailed) && index >= _view.length - columns * 2) {
      unawaited(_fetchMore(_generation));
    }
  }

  bool _onGridKey(int index, NgCardKey key) {
    final columns = _columns();
    switch (key) {
      case NgCardKey.left:
        if (index % columns > 0) _focusCell(index - 1);
        return true;
      case NgCardKey.right:
        // The end of a grid row holds: Right never wraps to the first cell of the next row.
        if (index % columns < columns - 1 && index + 1 < _shown) _focusCell(index + 1);
        return true;
      case NgCardKey.up:
        if (index - columns >= 0) {
          _focusCell(index - columns);
        } else {
          _firstChip.requestFocus();
        }
        return true;
      case NgCardKey.down:
        if (index + columns < _shown) {
          _focusCell(index + columns);
        } else if (index + columns >= _shown && (index ~/ columns) < ((_shown - 1) ~/ columns)) {
          _focusCell(_shown - 1);
        }
        return true;
      case NgCardKey.select:
      case NgCardKey.play:
        if (index < _view.length) unawaited(widget.onOpen(context, _view[index]));
        return true;
      case NgCardKey.menu:
        if (widget.openMenuOnHold) {
          final focusContext = FocusManager.instance.primaryFocus?.context;
          focusContext?.findAncestorStateOfType<MediaContextMenuState>()?.showContextMenu(focusContext);
          return true;
        }
        final onMenu = widget.onMenu;
        if (onMenu == null || index >= _view.length) return false;
        unawaited(onMenu(context, _view[index]));
        return true;
    }
  }

  KeyEventResult _onChipKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.arrowDown && _shown > 0) {
      _focusCell(0);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // Back pops on its release, for a press this page saw begin, so the release never reaches the page below.
  final _backGate = BackPressGate();

  KeyEventResult _onPageKey(FocusNode node, KeyEvent event) =>
      _backGate.handle(event, () => unawaited(Navigator.of(context).maybePop()));

  // ---- Build ----

  Widget _chips(NgTokens tokens) {
    final hasFilters = widget.filterSource != null;
    final count = _filters.length;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onChipKey,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (hasFilters) ...[
              NgChip(
                key: const ValueKey('ng-hub-grid-filters'),
                label: count == 0 ? t.libraries.filters : t.libraries.filtersWithCount(count: count),
                icon: 'filter',
                focusNode: _firstChip,
                enabled: _filterOptions.filters.isNotEmpty,
                onPressed: _openFilters,
              ),
              const SizedBox(width: 8),
            ],
            NgChip(
              key: const ValueKey('ng-hub-grid-sort'),
              label: _sort == null ? t.libraries.sort : '${t.libraries.sort} · ${_sort!.label}',
              focusNode: hasFilters ? null : _firstChip,
              onPressed: () => unawaited(_pickSort()),
            ),
            for (var i = 0; i < _filters.length; i++) ...[
              const SizedBox(width: 8),
              NgChip(
                key: ValueKey('ng-hub-grid-filter-$i'),
                label: _filterLabel(_filters[i]),
                chosen: true,
                removable: true,
                onPressed: () => _removeFilter(_filters[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _message(String text) => Align(
    alignment: Alignment.topLeft,
    child: Padding(
      padding: const EdgeInsets.only(top: 24),
      child: NgStateBlock(icon: 'compass', title: text, body: ''),
    ),
  );

  Widget _body(NgTokens tokens) {
    if (_error != null && _view.isEmpty) return _message(t.ng.loadFailed);
    if (_view.isEmpty && (_loading || (widget.hub.more && !_loaded && _emptyHint == null))) {
      return const SizedBox.shrink();
    }
    if (_view.isEmpty) {
      return _message(_emptyHint ?? (_filters.isEmpty ? t.hubDetail.noItemsFound : t.libraries.noItemsMatchFilters));
    }
    return NgTitleGrid(
      key: const ValueKey('ng-hub-grid'),
      count: _shown,
      titleAt: (index) => index < _view.length ? TitleGroup.single(_view[index]) : null,
      columns: _columns(),
      fillRightInset: tokens.contentRightInset,
      keyFor: NgHubGridKeys.cell,
      onKey: _onGridKey,
      onFocused: _onCellFocused,
      controller: _scroll,
      topPadding: 12,
      shareWatched: false,
      artworkFor: widget.artworkFor,
      decorate: widget.decorate == null
          ? null
          : (context, item, card) => widget.decorate!(context, item, card, _controls),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final number = NumberFormat.decimalPattern(Localizations.maybeLocaleOf(context)?.toLanguageTag());
    final total = widget.pager != null && _total > _view.length
        ? _total
        : _loaded || _filters.isNotEmpty
        ? _view.length
        : (widget.totalResults ?? _view.length);
    final page = OverlaySheetHost(
      child: Focus(
        focusNode: _page,
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onPageKey,
        child: Scaffold(
          backgroundColor: tokens.base,
          body: NgFocusRegion(
            regionKey: NgHubGridKeys.root,
            child: Stack(
              children: [
                Positioned(
                  left: tokens.contentLeft,
                  top: 40,
                  right: tokens.contentRightInset + 78,
                  child: NgPageTitle(widget.hub.title, count: t.ng.titlesCount(count: number.format(total))),
                ),
                const Positioned(right: NgMovieLayout.right, top: 27, child: NgClock()),
                Positioned(left: tokens.contentLeft, top: 88, right: tokens.contentRightInset, child: _chips(tokens)),
                Positioned(
                  left: 0,
                  top: 126,
                  right: 0,
                  bottom: 0,
                  child: ClipRect(
                    child: Padding(
                      padding: EdgeInsets.only(left: tokens.contentLeft),
                      child: _body(tokens),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final owned = _owned;
    return owned == null ? page : NgFocusScope(memory: _memory, controller: owned, child: page);
  }
}
