import '../../../utils/platform_detector.dart';
import 'package:provider/provider.dart';
import '../../../screens/sources/source_detail_screen.dart';
import '../../../screens/iptv/iptv_vod_screen.dart';
import '../../../providers/hidden_libraries_provider.dart';
import '../../../providers/catalog_sources_provider.dart';
import '../../../providers/discover_provider.dart';
import '../../../providers/libraries_provider.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../sources/source_controller.dart';
import 'ng_search_history.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../../widgets/app_icon.dart';

import '../../../i18n/strings.g.dart';
import '../../../widgets/system_clock.dart';
import '../../../media/catalog_item_ref.dart';
import '../../../media/media_hub.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../media/media_person.dart';
import '../../../mixins/refreshable.dart';
import '../../../navigation/main_screen_scope.dart';
import '../../../utils/media_navigation_helper.dart';
import '../../../widgets/catalog_context_menu.dart';
import '../../core/home/home_row.dart';
import '../../core/home/home_row_builders.dart';
import '../../core/library/ng_library_data.dart';
import '../../core/search/global_search.dart';
import '../../core/titles/title_group.dart';
import '../home/ng_captions.dart';
import '../focus/ng_back_ladder.dart';
import '../focus/ng_focus_controller.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../home/ng_home_cards.dart';
import '../library/ng_library_actions.dart';
import '../library/ng_library_grid.dart';
import '../library/ng_library_screen.dart' show NgLibraryTabCache;
import '../theme/ng_obsidian.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_frost.dart';
import '../kit/ng_tab_settle.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_person_card.dart';
import 'ng_search_keyboard.dart';
import '../kit/ng_look_ahead.dart';

/// Focus keys of the global search.
abstract final class NgGlobalSearchKeys {
  static final NgFocusKey root = NgFocusKey('global-search');
  static final NgSearchKeyboardKeys keyboard = NgSearchKeyboardKeys(root.child('keyboard'));

  static final NgFocusKey tabs = root.child('tabs');
  static final NgFocusKey retry = tabs.child('retry');

  /// The tab of one kind; null is "All".
  static NgFocusKey tab(NgSearchKind? kind) => tabs.child(kind?.name ?? 'all');

  static final NgFocusKey results = root.child('results');
  static NgFocusKey result(NgSearchKind kind, int index) => results.child('${kind.name}-$index');
  static final NgFocusKey request = results.child('request');

  /// A card of the row shown before anything is typed.
  static NgFocusKey start(int index) => results.child('start-$index');
}

/// The global search (S2 search-global.png): the same left panel as the scoped search ("Search everything", the
/// typed text, Voice, the a-z 1-0 keyboard, Space / Delete / Clear, recent searches) and, on the right, tabs with
/// counts ("All 5", "Movies 3", "TV Shows 1", "Collections 1") over the results. "All" shows one row per kind
/// (posters; collections as wide tiles), the first row ending with "Not here? Request a title" when requests are
/// available; a kind's tab shows a poster grid ending with the same tile.
///
/// It is a whole tab, not an overlay. Right from the keyboard reaches the first result, Up from the first row the
/// tabs. Back: results or tabs to the keyboard, the keyboard to the rail.
class NgGlobalSearchScreen extends StatefulWidget {
  const NgGlobalSearchScreen({
    super.key,
    required this.source,
    this.actions = const AppLibraryActions(),
    this.shareWatched = true,
    this.canRequest = false,
    this.onRequest,
    this.onOpenPerson,
    this.onCatalogMenu,
    this.artworkForPerson,
    this.newestMovies,
    this.showClock = true,
    this.debounce = const Duration(milliseconds: 500),
  });

  final NgSearchSource source;
  final NgLibraryActions actions;
  final bool shareWatched;

  /// Whether a request service (Seerr / Overseerr) is connected; the request tile shows only then.
  final bool canRequest;

  /// "Request a title" with the typed text.
  final ValueChanged<String>? onRequest;

  /// Opens a person's page; by default Keith's filmography screen.
  final void Function(BuildContext context, MediaPerson person)? onOpenPerson;

  /// The menu of a title that is not in the library yet (Request, Notify me, trailer, links); by default Keith's
  /// catalog menu.
  final void Function(BuildContext context, MediaItem item)? onCatalogMenu;

  /// Replaces a person's network photo (tests).
  final Widget? Function(MediaPerson person)? artworkForPerson;

  /// The newest movies for the page before anything is typed, asked once when Home's hubs list none; by default
  /// the movie libraries' own Recently added rows.
  final Future<List<MediaItem>> Function()? newestMovies;

  /// Whether the clock shows at the top right (tests turn it off so goldens do not move with the time).
  final bool showClock;
  final Duration debounce;

  @override
  State<NgGlobalSearchScreen> createState() => NgGlobalSearchScreenState();
}

class NgGlobalSearchScreenState extends State<NgGlobalSearchScreen>
    with NgSearchHistory, FocusableTab, SearchInputFocusable, Refreshable {
  static const int maxRecents = NgSearchKeyboard.maxRecents;
  static const Size requestTileSize = Size(190, 135);

  /// S3: the results start on screen x 422 (the panel ends on 410).
  static const double _resultsLeft = 422;
  static const double _headerHeight = 28;

  /// Room under a row's posters for the focused caption.
  static const double _captionRoom = 46;

  late final NgGlobalSearch _search = NgGlobalSearch(source: widget.source, debounce: widget.debounce)
    ..addListener(_onSearch);
  final GlobalKey<NgSearchKeyboardState> _keyboardKey = GlobalKey<NgSearchKeyboardState>();
  final FocusNode _pageFocus = FocusNode(debugLabel: 'ng-global-search', canRequestFocus: false, skipTraversal: true);
  final ScrollController _page = ScrollController();
  final ScrollController _grid = ScrollController();
  final Map<NgSearchKind, ScrollController> _rows = {for (final kind in NgSearchKind.values) kind: ScrollController()};
  final List<VoidCallback> _removeSteps = [];
  Record? _scope;
  bool _stepsRegistered = false;

  String _text = '';
  NgFocusKey? _pendingExit;

  /// The chosen tab; null is "All".
  NgSearchKind? _tab;

  /// The newest movies, offered before anything is typed so the page beside the keyboard is not empty.
  static const int maxStartCards = 12;
  List<MediaItem> _started = const [];

  /// The same from the movie libraries' own pages, for a profile whose Home hubs list no new movies.
  List<MediaItem> _startedFromLibraries = const [];
  bool _startAsked = false;
  bool _startRequested = false;
  int _startGeneration = 0;
  String? _movieLibraries;
  final ScrollController _startRow = ScrollController();

  String get text => _text;
  NgGlobalSearch get search => _search;
  NgSearchKind? get tab => _tab;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hidden = context.watch<HiddenLibrariesProvider?>()?.hiddenLibraryKeys.toList()?..sort();
    final scope = (
      context.watch<SourceController?>()?.generation,
      context.watch<CatalogSourcesProvider?>()?.connectedSources.map(identityHashCode).join('|'),
      hidden?.join('|'),
    );
    final movies = context
        .watch<LibrariesProvider?>()
        ?.libraries
        .where((library) => library.kind == MediaKind.movie && !(hidden?.contains(library.globalKey) ?? false))
        .take(2)
        .map((library) => library.globalKey)
        .join('|');
    if (_scope != null && scope != _scope) {
      final query = _text;
      _search.resetScope();
      if (query.isNotEmpty) _search.setQuery(query);
    }
    final changed = scope != _scope || movies != _movieLibraries;
    if (changed) {
      _movieLibraries = movies;
      _startGeneration++;
      _startedFromLibraries = const [];
      _startAsked = false;
    }
    _scope = scope;
    final hubs = context.watch<DiscoverProvider?>()?.hubs;
    final fromHome = hubs == null ? const <MediaItem>[] : buildJustAddedMovies(hubs, max: maxStartCards);
    _started = fromHome.isNotEmpty ? fromHome : _startedFromLibraries;
    if (changed && _startRequested && _started.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _requestStart();
      });
    }
    if (!_stepsRegistered) {
      _stepsRegistered = true;
      _registerBackSteps();
    }
  }

  @override
  void didUpdateWidget(NgGlobalSearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _search.source = widget.source;
  }

  @override
  void dispose() {
    _tabSettle.dispose();
    for (final remove in _removeSteps) {
      remove();
    }
    _search
      ..removeListener(_onSearch)
      ..dispose();
    _page.dispose();
    _grid.dispose();
    _startRow.dispose();
    for (final controller in _rows.values) {
      controller.dispose();
    }
    _pageFocus.dispose();
    super.dispose();
  }

  NgFocusController? get _focus => NgFocusScope.maybeOf(context);

  bool _focusIn(NgFocusKey region) => _focus?.focusedKey?.isWithin(region) ?? false;

  bool get _hasFocus => _pageFocus.hasFocus;

  // Remember the identities behind the rendered slots. A later batch can
  // change both the order and the display copy of a merged title.
  final _slots = <NgFocusKey, (NgSearchKind, int, Set<Object>)>{};
  int _revision = 0;
  Set<Object> _ids(NgSearchKind kind, int i) => switch (kind) {
    NgSearchKind.people => {_search.people[i].globalKey},
    NgSearchKind.files => {(_search.batch.files[i].sourceId, _search.batch.files[i].id)},
    NgSearchKind.vod => {(_search.batch.vod[i].sourceId, _search.batch.vod[i].id)},
    _ => {for (final copy in _search.of(kind)[i].copies) copy.item.globalKey},
  };

  void _onSearch() {
    if (!mounted) return;
    final revision = ++_revision;
    final focused = _focus?.focusedKey;
    final old = _slots[focused];
    final inResults = _focusIn(NgGlobalSearchKeys.results);
    final inTabs = _focusIn(NgGlobalSearchKeys.tabs);
    setState(() {
      final tab = _tab;
      if (tab != null && _search.count(tab) == 0) _tab = null;
    });
    // Right pressed while the first results were still on their way: take it once they land.
    final exit = _pendingExit;
    if (exit != null && _search.total > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _pendingExit != exit) return;
        _pendingExit = null;
        if (_hasFocus && _focus?.focusedKey == exit && _search.total > 0) _focusResultsStart();
      });
    }
    if (!(inResults || inTabs)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision) return;
      final now = _focus?.focusedKey;
      if (now != null && now != focused && !_focusIn(NgGlobalSearchKeys.results)) return;
      if (old != null && _search.count(old.$1) > 0) {
        final (kind, index, ids) = old;
        final count = _search.count(kind);
        var next = index.clamp(0, count - 1);
        for (var i = 0; i < count; i++) {
          if (_ids(kind, i).any(ids.contains)) {
            next = i;
            break;
          }
        }
        if (_tab != null && !kind.rowOnly) {
          _focusGrid(kind, next);
        } else {
          _focusSlot(kind, next);
          _reveal(kind, next);
        }
        return;
      }
      if (focused == NgGlobalSearchKeys.request && _hasRequestTile) return;
      if (inTabs && _search.total > 0) {
        if (focused != null && _focus?.nodeFor(focused) != null) return;
        _focus?.focus(NgGlobalSearchKeys.tab(_tab));
      } else if (!_focusResultsStart()) {
        _focusKeyboard();
      }
    });
  }

  bool get _canRetry => !_search.isSearching && (_search.failed || _search.batch.partial);
  Widget _retry() => NgFocusableBuilder(
    focusKey: NgGlobalSearchKeys.retry,
    onKey: (key) {
      if (key == NgCardKey.select) {
        refresh();
      } else if (key == NgCardKey.right && _search.total > 0) {
        _focus?.focus(NgGlobalSearchKeys.tab(null));
      } else if (key == NgCardKey.down && _hasRequestTile && _search.total == 0) {
        _focus?.focus(NgGlobalSearchKeys.request);
      } else if (key == NgCardKey.left) {
        _focusKeyboard();
      } else if (key == NgCardKey.down) {
        _focusResultsStart();
      }
      return true;
    },
    builder: (context, focused) => NgTab(label: t.common.retry, focused: focused, chosen: false),
  );

  // ---- Back ----

  void _registerBackSteps() {
    final ladder = NgBackLadderScope.maybeOf(context);
    if (ladder == null) return;
    _removeSteps
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.returnToFirstRegion,
            isActive: () => _hasFocus && (_focusIn(NgGlobalSearchKeys.results) || _focusIn(NgGlobalSearchKeys.tabs)),
            run: _focusKeyboard,
            debugLabel: 'global search results to keyboard',
          ),
        ),
      )
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.focusRail,
            isActive: () => _hasFocus && _focusIn(NgGlobalSearchKeys.keyboard.keyboard),
            run: () {
              _remember();
              MainScreenFocusScope.focusSidebarOf(context);
            },
            debugLabel: 'global search keyboard to rail',
          ),
        ),
      );
  }

  // ---- Shell ----

  /// The page's first focus: the keyboard (key 'a' at first, then the key used last).
  void focusFirst() {
    _focusKeyboard();
    _startRequested = true;
    _requestStart();
  }

  void _requestStart() {
    if (widget.newestMovies == null && (_movieLibraries?.isEmpty ?? true)) return;
    if (_started.isEmpty && !_startAsked && !_search.hasQuery) {
      _startAsked = true;
      unawaited(_loadStartFromLibraries());
    }
  }

  @override
  void focusActiveTabIfReady() => focusFirst();

  @override
  void focusSearchInput() => focusFirst();

  @override
  void submitSearchQuery(String query) => searchFor(query);

  @override
  void refresh() {
    if (_search.hasQuery) _search.setQuery(_text, immediate: true);
  }

  /// "Search everything" from a library: fills in [query] and searches at once.
  void searchFor(String query) {
    _tab = null;
    _setText(query, immediate: true);
  }

  void _focusKeyboard() {
    final keyboard = _keyboardKey.currentState;
    if (keyboard != null) {
      keyboard.focusLast();
    } else {
      _focus?.focus(NgGlobalSearchKeys.keyboard.key(0));
    }
  }

  // ---- Text ----

  void _setText(String value, {bool immediate = false}) {
    _pendingExit = null;
    searchTextChanged(value);
    setState(() => _text = value);
    _search.setQuery(value, immediate: immediate);
    for (final controller in [_page, _grid, ..._rows.values]) {
      if (controller.hasClients) controller.jumpTo(0);
    }
  }

  void _type(String character) => _setText(_text + character);

  void _delete() {
    if (_text.isEmpty) return;
    _setText(_text.characters.skipLast(1).toString());
  }

  void _remember() => rememberSearch(_text);

  @override
  void resetSearchProfile() {
    _text = '';
    _search.resetScope();
  }

  void _request() {
    final query = _text.trim();
    _remember();
    if (mounted) setState(() {});
    widget.onRequest?.call(query);
  }

  void _open(TitleGroup title) {
    _remember();
    setState(() {});
    widget.actions.open(context, title.watchItem(shared: widget.shareWatched));
  }

  void _openTile(NgSearchKind kind, int index) {
    final batch = _search.batch;
    final profile = batch.vodProfile;
    if (kind == NgSearchKind.vod && profile == null) return;
    final page = kind == NgSearchKind.files
        ? SourceDetailScreen(entry: batch.files[index])
        : IptvVodDetailsScreen(profileId: profile!, item: batch.vod[index]);
    _remember();
    unawaited(Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page)));
  }

  void _openPerson(MediaPerson person) {
    _remember();
    setState(() {});
    final open = widget.onOpenPerson;
    if (open != null) {
      open(context, person);
      return;
    }
    unawaited(
      navigateToPersonMedia(
        context,
        personId: person.id,
        name: person.name,
        thumbPath: person.thumbPath,
        serverId: person.serverId,
        serverName: person.serverName,
        backend: person.backend,
      ),
    );
  }

  /// Hold OK on a card: the title's menu; for a title that is not in the library yet, the catalog menu (Request,
  /// Notify me, trailer, links).
  void _menuOf(NgSearchKind kind, TitleGroup title) {
    if (!kind.isCatalog) {
      _showMenu();
      return;
    }
    final item = title.display;
    final menu = widget.onCatalogMenu;
    if (menu != null) {
      menu(context, item);
      return;
    }
    final catalog = item.catalogItem;
    if (catalog != null) unawaited(showCatalogItemMenu(context, catalog));
  }

  KeyEventResult _onRawKey(FocusNode node, KeyEvent event) {
    // Any other key (Left, typing) cancels a Right that is waiting for results.
    if ((event is KeyDownEvent || event is KeyRepeatEvent) && event.logicalKey != LogicalKeyboardKey.arrowRight) {
      _pendingExit = null;
    }
    return ngSearchInput(event, onType: _type, onDelete: _delete);
  }

  // ---- What is shown ----

  /// The kinds with results, in board order.
  List<NgSearchKind> get _sections => [
    for (final kind in NgSearchKind.values)
      if (_search.count(kind) > 0) kind,
  ];

  /// "All", then a tab per kind with results.
  List<NgSearchKind?> get _tabsShown => [null, ..._sections];

  bool get _hasRequestTile =>
      widget.canRequest &&
      widget.onRequest != null &&
      _search.hasQuery &&
      !_search.failed &&
      !(_search.isSearching && _search.total == 0);

  /// Whether the request tile ends the row of [kind] on "All" (the first row only).
  bool _requestIn(NgSearchKind kind) {
    final sections = _sections;
    return _hasRequestTile && sections.isNotEmpty && sections.first == kind;
  }

  String _label(NgSearchKind? kind) => switch (kind) {
    null => t.libraries.all,
    NgSearchKind.movies => t.libraries.groupings.movies,
    NgSearchKind.shows => t.libraries.groupings.shows,
    NgSearchKind.collections => t.ng.collections,
    NgSearchKind.people => t.search.people,
    NgSearchKind.requestable => t.explore.notInLibrary,
    NgSearchKind.files => t.fileSources.title,
    NgSearchKind.vod => t.iptv.iptvSearchResults,
    NgSearchKind.catalogs => t.settings.services,
    _ => kind.mediaKind!.label,
  };

  int _count(NgSearchKind? kind) => kind == null ? _search.total : _search.count(kind);

  /// Grid columns from screen x 422 to the right edge minus the safe inset (7 on the 1200 canvas).
  int _gridColumns(NgTokens tokens) {
    final width = MediaQuery.sizeOf(context).width;
    final room = width - tokens.contentRightInset - _resultsLeft - tokens.gridPosterSize.width;
    final columns = (room / NgTitleGrid.columnPitch(tokens)).floor() + 1;
    return columns < 3 ? 3 : columns;
  }

  // ---- Row geometry ("All") ----

  double _cardWidth(NgTokens tokens, NgSearchKind kind) => switch (kind) {
    NgSearchKind.collections || NgSearchKind.files || NgSearchKind.vod => tokens.collectionTileSize.width,
    NgSearchKind.people => NgPersonCard.width,
    _ => tokens.posterSize.width,
  };

  double _rowHeight(NgTokens tokens, NgSearchKind kind, {required bool first}) {
    final card = switch (kind) {
      NgSearchKind.collections || NgSearchKind.files || NgSearchKind.vod => tokens.collectionTileSize.height + 20,
      NgSearchKind.people => NgPersonCard.height + 16,
      _ => tokens.posterSize.height + _captionRoom,
    };
    final request = first && _hasRequestTile ? requestTileSize.height + 20 : 0.0;
    return card > request ? card : request;
  }

  double _sectionHeight(NgTokens tokens, NgSearchKind kind, {required bool first}) =>
      _headerHeight + _rowHeight(tokens, kind, first: first);

  /// Cards in the row of [kind], the request tile included.
  int _slotCount(NgSearchKind kind) => _search.count(kind) + (_requestIn(kind) ? 1 : 0);

  double _slotLeft(NgTokens tokens, NgSearchKind kind, int slot) => slot * (_cardWidth(tokens, kind) + tokens.cardGap);

  double _slotWidth(NgTokens tokens, NgSearchKind kind, int slot) =>
      slot >= _search.count(kind) ? requestTileSize.width : _cardWidth(tokens, kind);

  /// The centre of a slot as it is on screen now (its row's scroll taken off).
  double _slotCentre(NgTokens tokens, NgSearchKind kind, int slot) {
    final controller = _rows[kind]!;
    final scrolled = controller.hasClients ? controller.position.pixels : 0.0;
    return _slotLeft(tokens, kind, slot) + _slotWidth(tokens, kind, slot) / 2 - scrolled;
  }

  void _animate(ScrollController controller, double target, Duration duration) {
    final clamped = target.clamp(0.0, controller.position.maxScrollExtent).toDouble();
    if ((clamped - controller.position.pixels).abs() < 0.5) return;
    unawaited(controller.animateTo(clamped, duration: duration, curve: Curves.easeOutCubic));
  }

  /// Scrolls the page to the focused row and the row to the focused card.
  void _reveal(NgSearchKind kind, int slot) {
    // A tab with a poster grid scrolls the grid; the people tab is one row.
    if (_tab != null && !kind.rowOnly) return;
    final tokens = NgTokens.of(context);
    final sections = _sections;
    final row = sections.indexOf(kind);
    if (row < 0) return;
    if (_page.hasClients && _tab == null) {
      var top = 0.0;
      for (var i = 0; i < row; i++) {
        top += _sectionHeight(tokens, sections[i], first: i == 0);
      }
      final bottom = top + _sectionHeight(tokens, kind, first: row == 0) + 6;
      final position = _page.position;
      var target = position.pixels;
      if (bottom > target + position.viewportDimension) target = bottom - position.viewportDimension;
      if (top < target) target = top;
      _animate(_page, target, tokens.pageScroll);
    }
    final controller = _rows[kind]!;
    if (controller.hasClients) {
      final left = _slotLeft(tokens, kind, slot);
      final right = left + _slotWidth(tokens, kind, slot) + tokens.contentRightInset;
      final position = controller.position;
      var target = position.pixels;
      if (right > target + position.viewportDimension) target = right - position.viewportDimension;
      if (left < target) target = left;
      _animate(controller, target, tokens.rowScroll);
    }
  }

  // ---- Focus moves ----

  /// The first result of the current tab; false when there is nothing to focus.
  bool _focusResultsStart() {
    if (_showsStart) {
      _focus?.focus(NgGlobalSearchKeys.start(0));
      return true;
    }
    final tab = _tab;
    if (tab != null && tab.rowOnly && _search.count(tab) > 0) {
      _focus?.focus(NgGlobalSearchKeys.result(tab, 0));
      return true;
    }
    if (tab != null && _search.of(tab).isNotEmpty) {
      _focusGrid(tab, 0);
      return true;
    }
    final sections = _sections;
    if (sections.isNotEmpty) {
      _focus?.focus(NgGlobalSearchKeys.result(sections.first, 0));
      return true;
    }
    if (_canRetry) {
      _focus?.focus(NgGlobalSearchKeys.retry);
      return true;
    }
    if (_hasRequestTile) {
      _focus?.focus(NgGlobalSearchKeys.request);
      return true;
    }
    return false;
  }

  void _focusSlot(NgSearchKind kind, int slot) {
    final count = _search.count(kind);
    _focus?.focus(
      slot >= count && _requestIn(kind) ? NgGlobalSearchKeys.request : NgGlobalSearchKeys.result(kind, slot),
    );
  }

  /// The card of the row of [kind] closest to screen position [x].
  void _focusRowAt(NgSearchKind kind, double x) {
    final tokens = NgTokens.of(context);
    final slots = _slotCount(kind);
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < slots; i++) {
      final distance = (_slotCentre(tokens, kind, i) - x).abs();
      if (distance < bestDistance) {
        best = i;
        bestDistance = distance;
      }
    }
    _focusSlot(kind, best);
  }

  void _focusGrid(NgSearchKind kind, int index) {
    final tokens = NgTokens.of(context);
    final columns = _gridColumns(tokens);
    if (_grid.hasClients) {
      final row = index ~/ columns;
      final target = ((row - 1).clamp(0, 1 << 30) * tokens.gridRowPitch).toDouble().clamp(
        0.0,
        _grid.position.maxScrollExtent,
      );
      unawaited(_grid.animateTo(target, duration: tokens.rowScroll, curve: Curves.easeOutCubic));
    }
    final count = _search.of(kind).length;
    _focus?.focus(
      _hasRequestTile && index == NgTitleGrid.trailingIndexOf(count, columns)
          ? NgGlobalSearchKeys.request
          : NgGlobalSearchKeys.result(kind, index),
    );
  }

  void _showMenu() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext != null) widget.actions.showMenu(focusContext);
  }

  // ---- Tabs ----

  final NgTabSettle _tabSettle = NgTabSettle();

  /// A tab that keeps focus for [ngTabSettle] shows its results; passing over tabs shows nothing.
  void _focusedTab(NgSearchKind? tab) {
    final target = _focus?.nodeFor(NgGlobalSearchKeys.tab(tab))?.context;
    if (target != null) {
      unawaited(Scrollable.ensureVisible(target, alignment: 0.5, duration: NgTokens.of(context).focusMove));
    }
    if (tab == _tab) return;
    _tabSettle.focused(
      stillFocused: () => mounted && _focus?.focusedKey == NgGlobalSearchKeys.tab(tab),
      select: () => _chooseTab(tab),
    );
  }

  void _chooseTab(NgSearchKind? tab) {
    _tabSettle.cancel();
    if (tab == _tab) return;
    setState(() => _tab = tab);
    if (_grid.hasClients) _grid.jumpTo(0);
  }

  bool _onTabKey(int index, NgCardKey key) {
    final tabs = _tabsShown;
    if (index >= tabs.length) return true;
    switch (key) {
      case NgCardKey.left:
        if (index == 0 && _canRetry) {
          _focus?.focus(NgGlobalSearchKeys.retry);
        } else if (index == 0) {
          _focusKeyboard();
        } else {
          _focus?.focus(NgGlobalSearchKeys.tab(tabs[index - 1]));
        }
        return true;
      case NgCardKey.right:
        if (index + 1 < tabs.length) _focus?.focus(NgGlobalSearchKeys.tab(tabs[index + 1]));
        return true;
      case NgCardKey.down:
        _focusResultsStart();
        return true;
      case NgCardKey.select:
        _chooseTab(tabs[index]);
        return true;
      case NgCardKey.up:
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  // ---- "All": rows ----

  /// A card of a row on "All"; the slot after the last title of the first row is the request tile.
  bool _onRowKey(NgSearchKind kind, int slot, NgCardKey key) {
    final tokens = NgTokens.of(context);
    final titles = _search.of(kind);
    final title = slot < titles.length ? titles[slot] : null;
    final person = kind == NgSearchKind.people && slot < _search.people.length ? _search.people[slot] : null;
    final sections = _sections;
    final row = sections.indexOf(kind);
    if (row < 0 || slot >= _slotCount(kind)) return true;
    switch (key) {
      case NgCardKey.left:
        if (slot == 0) {
          _focusKeyboard();
        } else {
          _focusSlot(kind, slot - 1);
        }
        return true;
      case NgCardKey.right:
        if (slot + 1 < _slotCount(kind)) _focusSlot(kind, slot + 1);
        return true;
      case NgCardKey.up:
        if (_tab != null) {
          _focus?.focus(NgGlobalSearchKeys.tab(_tab));
        } else if (row <= 0) {
          _focus?.focus(NgGlobalSearchKeys.tab(null));
        } else {
          _focusRowAt(sections[row - 1], _slotCentre(tokens, kind, slot));
        }
        return true;
      case NgCardKey.down:
        if (_tab == null && row >= 0 && row < sections.length - 1) {
          _focusRowAt(sections[row + 1], _slotCentre(tokens, kind, slot));
        }
        return true;
      case NgCardKey.select:
        if (kind.isTile && slot < _search.count(kind)) {
          _openTile(kind, slot);
        } else if (person != null) {
          _openPerson(person);
        } else if (title == null) {
          _request();
        } else {
          _open(title);
        }
        return true;
      case NgCardKey.play:
        if (title != null && !kind.isCatalog) {
          widget.actions.play(context, title.watchItem(shared: widget.shareWatched));
        }
        return true;
      case NgCardKey.menu:
        if (title != null) _menuOf(kind, title);
        return true;
    }
  }

  // ---- One kind: grid ----

  bool _onGridKey(NgSearchKind kind, int index, NgCardKey key) {
    final columns = _gridColumns(NgTokens.of(context));
    final titles = _search.of(kind);
    final count = titles.length;
    if (index >= count) return true;
    final column = index % columns;
    final title = index < count ? titles[index] : null;
    final requestIndex = NgTitleGrid.trailingIndexOf(count, columns);
    final lastSlot = _hasRequestTile ? requestIndex : count - 1;
    switch (key) {
      case NgCardKey.left:
        if (column == 0) {
          _focusKeyboard();
        } else {
          _focusGrid(kind, index - 1);
        }
        return true;
      case NgCardKey.right:
        if (index < count - 1) {
          _focusGrid(kind, index + 1);
        } else if (_hasRequestTile && index < requestIndex) {
          _focusGrid(kind, requestIndex);
        }
        return true;
      case NgCardKey.up:
        if (index < columns) {
          _focus?.focus(NgGlobalSearchKeys.tab(kind));
        } else {
          _focusGrid(kind, index - columns);
        }
        return true;
      case NgCardKey.down:
        final next = index + columns;
        if (next < count) {
          _focusGrid(kind, next);
        } else {
          final currentRow = index ~/ columns;
          final lastItemRow = count == 0 ? -1 : (count - 1) ~/ columns;
          if (lastItemRow > currentRow) {
            _focusGrid(kind, count - 1);
          } else if (lastSlot ~/ columns > currentRow) {
            _focusGrid(kind, lastSlot);
          }
        }
        return true;
      case NgCardKey.select:
        if (title != null) _open(title);
        return true;
      case NgCardKey.play:
        if (title != null && !kind.isCatalog) {
          widget.actions.play(context, title.watchItem(shared: widget.shareWatched));
        }
        return true;
      case NgCardKey.menu:
        if (title != null) _menuOf(kind, title);
        return true;
    }
  }

  bool _onGridRequestKey(NgSearchKind kind, NgCardKey key) {
    final columns = _gridColumns(NgTokens.of(context));
    final count = _search.of(kind).length;
    final index = NgTitleGrid.trailingIndexOf(count, columns);
    switch (key) {
      case NgCardKey.left:
        if (index % columns == 0 || count == 0) {
          _focusKeyboard();
        } else {
          _focusGrid(kind, count - 1);
        }
        return true;
      case NgCardKey.up:
        if (index < columns || count == 0) {
          _focus?.focus(NgGlobalSearchKeys.tab(kind));
        } else {
          _focusGrid(kind, (index - columns).clamp(0, count - 1));
        }
        return true;
      case NgCardKey.select:
        _request();
        return true;
      case NgCardKey.right:
      case NgCardKey.down:
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  /// The request tile on its own (no results).
  bool _onLoneRequestKey(NgCardKey key) {
    if (_canRetry && key == NgCardKey.up) {
      _focus?.focus(NgGlobalSearchKeys.retry);
      return true;
    }
    switch (key) {
      case NgCardKey.left:
        _focusKeyboard();
        return true;
      case NgCardKey.select:
        _request();
        return true;
      case NgCardKey.right:
      case NgCardKey.up:
      case NgCardKey.down:
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  // ---- Build ----

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    _slots.clear();
    for (final kind in _sections) {
      for (var i = 0; i < _search.count(kind); i++) {
        _slots[NgGlobalSearchKeys.result(kind, i)] = (kind, i, _ids(kind, i));
      }
    }
    final rail = tokens.railRestWidth;
    return Focus(
      focusNode: _pageFocus,
      onKeyEvent: _onRawKey,
      onFocusChange: (focused) {
        // Leaving the page (rail, another tab, a title's page) remembers the search.
        if (!focused && mounted) {
          _remember();
          setState(() {});
        }
      },
      skipTraversal: true,
      canRequestFocus: false,
      child: NgFocusRegion(
        regionKey: NgGlobalSearchKeys.root,
        initial: NgGlobalSearchKeys.keyboard.key(0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned.fill(child: NgWarmVignette()),
            // S3, as the scoped search: the panel clears the rail (x 92 to 410, 14 from the top and bottom); tabs
            // and results start on x 422.
            Positioned(
              left: tokens.contentLeft - 12 - rail,
              top: 14,
              width: 318,
              bottom: 14,
              child: NgSearchKeyboard(
                key: _keyboardKey,
                keys: NgGlobalSearchKeys.keyboard,
                title: t.ng.searchEverything,
                text: _text,
                recents: recentQueries,
                onType: _type,
                onEdit: _setText,
                onDelete: _delete,
                onClear: () => _setText(''),
                onManageHistory: () => unawaited(manageSearchHistory((q) => _setText(q, immediate: true))),
                onPickRecent: (query) => _setText(query, immediate: true),
                onExitRight: () {
                  // Nothing to land on yet while the search runs: keep the Right and take it when results arrive.
                  if (!_focusResultsStart() && _search.isSearching) _pendingExit = _focus?.focusedKey;
                },
                // Left from the keyboard's left column reaches the rail, like Back from it.
                onExitLeft: () {
                  _remember();
                  MainScreenFocusScope.focusSidebarOf(context);
                },
              ),
            ),
            if (_search.total > 0)
              Positioned(
                left: _resultsLeft - rail,
                right: tokens.contentRightInset + (widget.showClock ? 90 : 0),
                top: 24,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.hardEdge,
                  child: _tabs(tokens),
                ),
              ),
            // "22 results . \"star\"" under the tabs (search-1080).
            if (_search.total > 0 && _search.hasQuery)
              Positioned(
                left: _resultsLeft - rail,
                top: 62,
                right: tokens.contentRightInset,
                child: Text(
                  [
                    if (_search.batch.partial) t.messages.searchPartialResults,
                    t.explore.totalResults(n: _search.total),
                    '\u201c$_text\u201d',
                  ].join(NgCaptions.separator),
                  key: const ValueKey('ng-search-count'),
                  maxLines: 1,
                  style: tokens.text(11, 14, tokens.textTertiary, weight: FontWeight.w500),
                ),
              ),
            if (widget.showClock)
              Positioned(
                top: 27,
                right: tokens.contentRightInset,
                child: SystemClock(
                  style: tokens
                      .text(13, 18, const Color(0xFFE2E8F0), weight: FontWeight.w600)
                      .copyWith(
                        shadows: const [Shadow(color: Color(0xBF000000), blurRadius: 8, offset: Offset(0, 1))],
                      ),
                ),
              ),
            Positioned.fill(left: _resultsLeft - rail, top: 102 - 6, child: _body(tokens)),
          ],
        ),
      ),
    );
  }

  Widget _tabs(NgTokens tokens) {
    final tabs = _tabsShown;
    return NgFocusRegion(
      regionKey: NgGlobalSearchKeys.tabs,
      initial: NgGlobalSearchKeys.tab(_tab),
      child: Row(
        key: const ValueKey('ng-search-tabs'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_canRetry) ...[_retry(), const SizedBox(width: 16)],
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            NgFocusableBuilder(
              key: ValueKey('ng-search-tab-${tabs[i]?.name ?? 'all'}'),
              focusKey: NgGlobalSearchKeys.tab(tabs[i]),
              onKey: (key) => _onTabKey(i, key),
              // Focusing a tab shows it, after a short pause (ngTabSettle).
              onFocused: () => _focusedTab(tabs[i]),
              builder: (context, focused) =>
                  NgTab(label: _label(tabs[i]), count: '${_count(tabs[i])}', focused: focused, chosen: tabs[i] == _tab),
            ),
          ],
        ],
      ),
    );
  }

  Widget _body(NgTokens tokens) {
    final total = _search.total;
    final message = !_search.hasQuery
        ? t.ng.typeToSearch
        : _search.failed
        ? t.ng.loadFailed
        : (total == 0 && !_search.isSearching
              ? (_search.batch.partial ? t.messages.searchPartialResults : t.ng.noResults)
              : null);
    final tab = _tab;
    final Widget child;
    if (_showsStart) {
      child = _start(tokens, t.ng.typeToSearch);
    } else if (total == 0) {
      child = message == null ? _loading(tokens) : _empty(tokens, message);
    } else if (tab == null || tab.rowOnly) {
      child = _allBody(tokens);
    } else {
      child = _gridBody(tokens, tab);
    }
    return NgFocusRegion(regionKey: NgGlobalSearchKeys.results, child: child);
  }

  Future<void> _loadStartFromLibraries() async {
    final generation = _startGeneration;
    List<MediaItem> found;
    try {
      found = await (widget.newestMovies ?? _newestFromLibraries)();
    } catch (_) {
      if (generation == _startGeneration) _startAsked = false;
      return;
    }
    if (!mounted || generation != _startGeneration) return;
    if (found.isEmpty) {
      _startAsked = false;
      return;
    }
    if (found.length > maxStartCards) found = found.sublist(0, maxStartCards);
    setState(() {
      _startedFromLibraries = found;
      if (_started.isEmpty) _started = found;
    });
  }

  /// The newest movies as the movie libraries' pages list them (their Recently added row), from those pages'
  /// cache when warm. At most two libraries, the order the rail lists them.
  Future<List<MediaItem>> _newestFromLibraries() async {
    final servers = context.read<MultiServerProvider?>();
    final libraries = context.read<LibrariesProvider?>()?.libraries;
    if (servers == null || libraries == null) return const [];
    final hidden = context.read<HiddenLibrariesProvider?>()?.hiddenLibraryKeys ?? const <String>{};
    final movies = libraries
        .where((library) => library.kind == MediaKind.movie && !hidden.contains(library.globalKey))
        .take(2)
        .toList();
    final data = AppLibraryData(servers);
    final hubs = <MediaHub>[];
    for (final library in movies) {
      try {
        hubs.addAll(await NgLibraryTabCache.hubsForLibrary(data, library));
      } catch (_) {
        // one library failing leaves the other.
      }
    }
    return buildJustAddedMovies(hubs, max: maxStartCards);
  }

  /// Nothing typed yet, and the newest movies are known.
  bool get _showsStart => !_search.hasQuery && _search.total == 0 && _started.isNotEmpty;

  bool _onStartKey(int index, NgCardKey key) {
    switch (key) {
      case NgCardKey.left:
        if (index == 0) {
          _focusKeyboard();
        } else {
          _focus?.focus(NgGlobalSearchKeys.start(index - 1));
        }
        return true;
      case NgCardKey.right:
        if (index + 1 < _started.length) _focus?.focus(NgGlobalSearchKeys.start(index + 1));
        return true;
      case NgCardKey.up:
      case NgCardKey.down:
        return true;
      case NgCardKey.select:
        widget.actions.open(context, _started[index]);
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        return false;
    }
  }

  void _revealStart(int index) {
    if (!_startRow.hasClients) return;
    final tokens = NgTokens.of(context);
    final left = index * (tokens.posterSize.width + tokens.cardGap);
    final right = left + tokens.posterSize.width + tokens.contentRightInset;
    final position = _startRow.position;
    var target = position.pixels;
    if (right > target + position.viewportDimension) target = right - position.viewportDimension;
    if (left < target) target = left;
    _animate(_startRow, target, tokens.rowScroll);
  }

  /// Before the first letter: the hint, and a row of the newest movies to open straight away.
  Widget _start(NgTokens tokens, String message) => ClipRect(
    clipper: const _NgResultsClip(),
    child: Column(
      key: const ValueKey('ng-search-start'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(message, key: const ValueKey('ng-search-message'), style: tokens.body),
        ),
        const SizedBox(height: 22),
        SizedBox(
          height: _headerHeight,
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(t.ng.justAddedMovies, maxLines: 1, style: tokens.rowTitle),
          ),
        ),
        SizedBox(
          height: tokens.posterSize.height + _captionRoom,
          child: NgDimRow(
            child: NgLookAhead(
              child: SingleChildScrollView(
                controller: _startRow,
                scrollDirection: Axis.horizontal,
                physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
                clipBehavior: Clip.none,
                padding: EdgeInsets.only(left: NgObsidian.leadInset, right: tokens.contentRightInset),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, item) in _started.indexed) ...[
                      if (i > 0) SizedBox(width: tokens.cardGap),
                      widget.actions.decorate(
                        context,
                        item,
                        NgHomeCard(
                          key: ValueKey('ng-search-start-${item.globalKey}'),
                          item: item,
                          shape: HomeCardShape.poster,
                          size: tokens.posterSize,
                          focusKey: NgGlobalSearchKeys.start(i),
                          captionAlways: true,
                          alignCaptionEnd: false,
                          artwork: widget.actions.artworkFor(item),
                          onKey: (key) => _onStartKey(i, key),
                          onFocused: () => _revealStart(i),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  /// st-09-search-none.png, as far as the global search has it: the message and, with requests, the request tile.
  Widget _empty(NgTokens tokens, String message) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        left: 0,
        top: 6,
        child: Text(message, key: const ValueKey('ng-search-message'), style: tokens.body),
      ),
      if (_canRetry) Positioned(left: 0, top: 48, child: _retry()),
      if (_hasRequestTile)
        Positioned(
          left: 0,
          top: _canRetry ? 94 : 40,
          child: _requestTile(tokens, prompt: t.explore.notInLibrary, onKey: _onLoneRequestKey),
        ),
    ],
  );

  /// st-10-search-loading.png: a quiet line and static placeholders (never a shimmer; the glyph does not spin).
  Widget _loading(NgTokens tokens) {
    Widget row(String label) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: _headerHeight,
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(label, style: tokens.rowTitle),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(left: NgObsidian.leadInset),
          child: Row(
            children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) SizedBox(width: tokens.cardGap),
                Container(
                  width: tokens.posterSize.width,
                  height: tokens.posterSize.height,
                  decoration: BoxDecoration(
                    color: tokens.placeholder,
                    borderRadius: BorderRadius.circular(tokens.posterRadius),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: _captionRoom),
      ],
    );
    return SingleChildScrollView(
      key: const ValueKey('ng-search-loading'),
      physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Symbols.progress_activity_rounded, size: 16, color: tokens.accent),
              const SizedBox(width: 8),
              Text(t.ng.searchResultsLoading, style: tokens.meta),
            ],
          ),
          const SizedBox(height: 14),
          row(_label(NgSearchKind.movies)),
          row(_label(NgSearchKind.shows)),
        ],
      ),
    );
  }

  Widget _allBody(NgTokens tokens) {
    // The People tab is the People row alone.
    final sections = _tab == null ? _sections : [_tab!];
    return ClipRect(
      clipper: const _NgResultsClip(),
      child: SingleChildScrollView(
        key: const ValueKey('ng-search-all'),
        controller: _page,
        physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(top: 6, bottom: 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final kind in sections) _section(tokens, kind, first: _requestIn(kind))],
        ),
      ),
    );
  }

  Widget _section(NgTokens tokens, NgSearchKind kind, {required bool first}) {
    final titles = _search.of(kind);
    final people = kind == NgSearchKind.people ? _search.people : const <MediaPerson>[];
    final request = first && _hasRequestTile && (_tab == null || _requestIn(kind));
    final count = _search.count(kind);
    return SizedBox(
      key: ValueKey('ng-search-section-${kind.name}'),
      height: _sectionHeight(tokens, kind, first: first),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _headerHeight,
            child: Align(
              alignment: Alignment.topLeft,
              // The People tab is the row alone: its tab already says what it is.
              child: _tab != null
                  ? const SizedBox.shrink()
                  : Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: _label(kind), style: tokens.rowTitle),
                          TextSpan(
                            text: '  $count',
                            style: tokens.text(13, 18, tokens.textTertiary, weight: FontWeight.w500),
                          ),
                        ],
                      ),
                      maxLines: 1,
                    ),
            ),
          ),
          Expanded(
            child: NgDimRow(
              key: ValueKey('ng-search-row-${kind.name}'),
              child: NgLookAhead(
                child: SingleChildScrollView(
                  controller: _rows[kind],
                  scrollDirection: Axis.horizontal,
                  physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
                  clipBehavior: Clip.none,
                  // The first card clears the rail: its ring and scale never touch the divider (B37 lead inset).
                  padding: EdgeInsets.only(left: NgObsidian.leadInset, right: tokens.contentRightInset),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (kind.isTile)
                        for (var i = 0; i < count; i++) ...[
                          if (i > 0) SizedBox(width: tokens.cardGap),
                          NgLabelTile(
                            focusKey: NgGlobalSearchKeys.result(kind, i),
                            size: tokens.collectionTileSize,
                            onKey: (key) => _onRowKey(kind, i, key),
                            onFocused: () => _reveal(kind, i),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Icon(
                                    kind == NgSearchKind.files ? Symbols.folder_rounded : Symbols.live_tv_rounded,
                                    color: tokens.textPrimary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      kind == NgSearchKind.files
                                          ? _search.batch.files[i].displayTitle
                                          : _search.batch.vod[i].title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      for (var i = 0; i < people.length; i++) ...[
                        if (i > 0) SizedBox(width: tokens.cardGap),
                        NgPersonCard(
                          key: ValueKey('ng-search-person-${people[i].globalKey}'),
                          person: people[i],
                          artwork: widget.artworkForPerson?.call(people[i]),
                          focusKey: NgGlobalSearchKeys.result(kind, i),
                          onKey: (key) => _onRowKey(kind, i, key),
                          onFocused: () => _reveal(kind, i),
                        ),
                      ],
                      for (var i = 0; i < titles.length; i++) ...[
                        if (i > 0) SizedBox(width: tokens.cardGap),
                        _rowCard(tokens, kind, i, titles[i]),
                      ],
                      if (request) ...[
                        SizedBox(width: tokens.cardGap),
                        _requestTile(
                          tokens,
                          prompt: t.ng.searchNotHere,
                          onKey: (key) => _onRowKey(kind, count, key),
                          onFocused: () => _reveal(kind, count),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rowCard(NgTokens tokens, NgSearchKind kind, int index, TitleGroup title) {
    final item = title.watchItem(shared: widget.shareWatched);
    if (kind == NgSearchKind.collections) {
      return widget.actions.decorate(context, item, _collectionTile(tokens, index, title, item));
    }
    final card = NgHomeCard(
      key: ValueKey('ng-search-${kind.name}-${title.key}'),
      item: item,
      shape: HomeCardShape.poster,
      size: tokens.posterSize,
      format: title.format,
      progress: widget.shareWatched ? title.progress : null,
      focusKey: NgGlobalSearchKeys.result(kind, index),
      captionAlways: true,
      alignCaptionEnd: false,
      artwork: widget.actions.artworkFor(item),
      onKey: (key) => _onRowKey(kind, index, key),
      onFocused: () => _reveal(kind, index),
    );
    // A title that is not in the library has no server menu: Hold OK opens the catalog menu instead.
    return kind.isCatalog ? card : widget.actions.decorate(context, item, card);
  }

  /// A collection as a wide label tile (268 x 86): frosted background, poster at the left, title and count.
  Widget _collectionTile(NgTokens tokens, int index, TitleGroup title, MediaItem item) {
    final size = tokens.collectionTileSize;
    final count = item.childCount ?? item.leafCount;
    return NgLabelTile(
      key: ValueKey('ng-search-collections-${title.key}'),
      focusKey: NgGlobalSearchKeys.result(NgSearchKind.collections, index),
      size: size,
      onKey: (key) => _onRowKey(NgSearchKind.collections, index, key),
      onFocused: () => _reveal(NgSearchKind.collections, index),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.collectionRadius),
        child: NgCollectionTileBody(
          item: item,
          size: size,
          artwork: widget.actions.artworkFor(item),
          subtitle: count == null ? null : t.ng.titleCount(n: count),
        ),
      ),
    );
  }

  /// Single-kind tab body: a poster grid ending with the request tile when requests are available.
  Widget _gridBody(NgTokens tokens, NgSearchKind kind) {
    final titles = _search.of(kind);
    return ClipRect(
      clipper: const _NgResultsClip(),
      child: NgTitleGrid(
        key: ValueKey('ng-search-grid-${kind.name}'),
        count: titles.length,
        columns: _gridColumns(tokens),
        titleAt: (index) => titles[index],
        keyFor: (index) => NgGlobalSearchKeys.result(kind, index),
        onKey: (index, key) => _onGridKey(kind, index, key),
        controller: _grid,
        topPadding: 6,
        shareWatched: widget.shareWatched,
        decorate: kind.isCatalog ? null : (context, item, card) => widget.actions.decorate(context, item, card),
        artworkFor: widget.actions.artworkFor,
        trailing: _hasRequestTile
            ? _requestTile(tokens, prompt: t.ng.searchNotHere, onKey: (key) => _onGridRequestKey(kind, key))
            : null,
      ),
    );
  }

  /// The "Not here? / Request a title >" tile (190 x 135) with the first result's frost.
  Widget _requestTile(
    NgTokens tokens, {
    required String prompt,
    required bool Function(NgCardKey key) onKey,
    VoidCallback? onFocused,
  }) {
    final tab = _tab;
    final pool = tab != null && _search.of(tab).isNotEmpty ? _search.of(tab) : _search.all;
    final first = pool.isEmpty ? null : pool.first.display;
    final frostArtwork = first == null ? null : widget.actions.artworkFor(first);
    return NgLabelTile(
      key: const ValueKey('ng-search-request'),
      focusKey: NgGlobalSearchKeys.request,
      size: requestTileSize,
      onKey: onKey,
      onFocused: onFocused,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.collectionRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (frostArtwork != null)
              Opacity(opacity: 0.3, child: frostArtwork)
            else if (first != null)
              NgTileFrost(item: first),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    prompt,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.text(12, 16, tokens.textSecondary, weight: FontWeight.w500),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(child: Text(t.ng.searchRequestTitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 4),
                      const AppIcon(Symbols.chevron_right_rounded, size: 18),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clips scrolled-off rows below the tabs while leaving room for focus rings and card lift.
class _NgResultsClip extends CustomClipper<Rect> {
  const _NgResultsClip();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-10, 0, size.width + 40, size.height + 40);

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}
