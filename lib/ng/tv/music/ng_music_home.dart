import '../../../utils/platform_detector.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../i18n/strings.g.dart';
import '../../../mixins/refreshable.dart';
import '../../../navigation/main_screen_scope.dart';
import '../onboarding/ng_onb_page.dart';
import '../../core/music/ng_music_library.dart';
import '../../core/music/ng_music_model.dart';
import '../debug/ng_legacy_detector.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_progress.dart';
import '../focus/ng_back_ladder.dart';
import '../kit/ng_states.dart';
import '../theme/ng_tokens.dart';
import 'ng_history_actions.dart';
import 'ng_history_page.dart';
import 'ng_history_source.dart';
import '../../core/music/ng_history_model.dart';
import 'ng_music_home_actions.dart';
import 'ng_music_menu.dart';
import 'ng_music_home_source.dart';
import 'ng_music_library_source.dart';
import 'ng_music_library_tab.dart';
import 'ng_music_parts.dart';

enum NgMusicTab { forYou, albums, artists, playlists, stations, songs }

/// The NG Music home (`mus-01`): For you with its rows of covers, the tabs of the library, Search Music, Speakers
/// and More. The data and the playing stay Keith's (the source and the actions); this draws. Every shelf, tool and
/// screen of Keith's Music home is one step away: the rows are his shelves, and More holds the rest (shared and
/// smart playlists, stations, prompt a mix, driving view, audio, history, sync, arrange shelves, the classic home).
class NgMusicHomeScreen extends StatefulWidget {
  const NgMusicHomeScreen({
    super.key,
    this.source,
    this.actions = const AppNgMusicHomeActions(),
    this.showClock = true,
    this.embedded = false,
    this.initialTab = NgMusicTab.forYou,
    this.library,
    this.libraryActions = const AppNgMusicLibraryActions(),
    this.history,
    this.historyActions,
  });

  final NgMusicHomeSource? source;
  final NgMusicHomeActions actions;
  final bool showClock;

  /// Drawn inside the shell beside the rail (the rail destination) instead of as a page of its own: no opaque
  /// backdrop, content starts at the rail's edge, and Left from the first item opens the rail.
  final bool embedded;
  final NgMusicTab initialTab;

  /// The library paging of the Albums, Artists, Playlists and Songs tabs (tests pass a fake).
  final NgMusicLibrarySource? library;
  final NgMusicLibraryActions libraryActions;

  /// The History page's data and actions (tests and the preview pass fakes; the app builds Keith's).
  final NgHistorySource? history;
  final NgHistoryActions? historyActions;

  @override
  State<NgMusicHomeScreen> createState() => NgMusicHomeScreenState();
}

class NgMusicHomeScreenState extends State<NgMusicHomeScreen> with FocusableTab {
  static const double _tabsTop = 70;
  static const double _contentTop = 124;

  late NgMusicHomeSource _source;
  bool _ownsSource = false;
  late NgMusicTab _tab = widget.initialTab;
  final Map<NgMusicTab, FocusNode> _tabNodes = {
    for (final tab in NgMusicTab.values) tab: FocusNode(debugLabel: 'music-tab-$tab'),
  };
  final FocusNode _searchNode = FocusNode(debugLabel: 'music-search');
  final FocusNode _speakersNode = FocusNode(debugLabel: 'music-speakers');
  final FocusNode _moreNode = FocusNode(debugLabel: 'music-more');
  NgMusicLibrarySource? _lib;
  bool _ownsLib = false;
  final Map<String, FocusNode> _cardNodes = {};
  final Map<String, GlobalKey> _rowKeys = {};
  final ScrollController _page = ScrollController();
  final GlobalKey _viewport = GlobalKey();
  final GlobalKey<NgHistoryPageState> _historyKey = GlobalKey();
  NgHistorySource? _hist;
  NgHistoryActions? _histActions;
  bool _ownsHist = false;
  final List<VoidCallback> _removeSteps = [];
  bool _stepsAdded = false;

  bool get historyOpen => _hist != null;

  /// Shows [tab] (a music library opened from the rail lands on Albums).
  void showTab(NgMusicTab tab) {
    if (mounted && tab != _tab) setState(() => _tab = tab);
  }

  void _openHistory() {
    if (_hist != null) return;
    final given = widget.history;
    if (given != null) {
      _hist = given;
      _histActions = widget.historyActions ?? const AppNgHistoryActions();
    } else {
      final app = AppNgHistorySource(context);
      _ownsHist = true;
      _hist = app;
      _histActions = app.actions;
      unawaited(app.reload());
    }
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _historyKey.currentState?.focusFirst());
  }

  void closeHistory() {
    final hist = _hist;
    if (hist == null) return;
    _hist = null;
    final owned = _ownsHist && hist is ChangeNotifier;
    _ownsHist = false;
    if (mounted) setState(() {});
    if (owned) WidgetsBinding.instance.addPostFrameCallback((_) => (hist as ChangeNotifier).dispose());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _moreNode.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stepsAdded) return;
    _stepsAdded = true;
    final ladder = NgBackLadderScope.maybeOf(context);
    if (ladder == null) return;
    _removeSteps.add(
      ladder.add(
        NgBackStep(
          rung: NgBackRung.leaveMode,
          isActive: () => _hist != null,
          run: closeHistory,
          debugLabel: 'music history back to home',
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.source != null) {
      _source = widget.source!;
    } else {
      _ownsSource = true;
      _source = AppNgMusicHomeSource.of(context);
      unawaited(_source.reload());
    }
    _source.addListener(_changed);
  }

  @override
  void dispose() {
    for (final remove in _removeSteps) {
      remove();
    }
    if (_ownsHist && _hist is ChangeNotifier) (_hist! as ChangeNotifier).dispose();
    _source.removeListener(_changed);
    if (_ownsLib && _lib is ChangeNotifier) (_lib! as ChangeNotifier).dispose();
    if (_ownsSource && _source is ChangeNotifier) (_source as ChangeNotifier).dispose();
    for (final n in [..._tabNodes.values, ..._cardNodes.values, _searchNode, _speakersNode, _moreNode]) {
      n.dispose();
    }
    _page.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  NgMusicHomeSnapshot get _snap => _source.snapshot;

  FocusNode _nodeFor(String rowId, NgMusicCard card) =>
      _cardNodes.putIfAbsent('$rowId/${card.key}', () => FocusNode(debugLabel: 'music-card $rowId/${card.key}'));

  // ---- Commands ----

  Future<void> _open(BuildContext context, NgMusicCard card) async {
    final open = card.onOpen;
    if (open != null) await open(context);
  }

  Future<void> _tool(NgMusicTool tool) async {
    if (tool == NgMusicTool.history) {
      _openHistory();
      return;
    }
    await widget.actions.openTool(context, tool);
    if (!mounted) return;
    // Stations and shelves may have changed while the other screen was open.
    if (tool == NgMusicTool.newStation || tool == NgMusicTool.reconcile) unawaited(_source.reload());
  }

  Future<void> _more() async {
    final m = t.ng.b11.music;
    final snap = _snap;
    final pick = await showNgGroupedMenu<String>(
      context,
      title: m.moreTitle,
      groups: [
        (
          m.menuMake,
          [
            ('smart', m.menuSmart),
            ('prompt', t.musicTools.prompt),
            if (snap.canGuestDj) ('dj', t.musicTools.guestDj),
            ('station', t.musicTools.stations),
          ],
        ),
        (
          m.menuBrowse,
          [
            ('history', t.musicTools.recent),
            ('shared', t.musicTools.sharedPlaylists),
            ('period', m.chartPeriod),
            ('by', m.chartBy),
            ('arrange', m.arrange),
          ],
        ),
        (m.menuListening, [('driving', t.musicExperience.driving), ('audio', t.settings.audio)]),
        (
          m.menuLibrary,
          [
            ('sync', m.sync),
            ('refresh', t.common.refresh),
            ('library', m.openLibrary),
            if (snap.canReadNfc) ('nfc', t.musicTools.nfcRead),
            ('classic', m.classic),
          ],
        ),
      ],
    );
    if (!mounted || pick == null) {
      if (mounted) _moreNode.requestFocus();
      return;
    }
    switch (pick) {
      case 'arrange':
        await _arrange();
      case 'period':
        await _pickPeriod();
      case 'by':
        await _pickBy();
      case 'shared':
        await _tool(NgMusicTool.sharedPlaylists);
      case 'smart':
        await _tool(NgMusicTool.smartPlaylists);
      case 'station':
        await _tool(NgMusicTool.newStation);
      case 'prompt':
        await _tool(NgMusicTool.prompt);
      case 'driving':
        await _tool(NgMusicTool.driving);
      case 'audio':
        await _tool(NgMusicTool.audio);
      case 'history':
        await _tool(NgMusicTool.history);
      case 'sync':
        await _tool(NgMusicTool.reconcile);
      case 'dj':
        await _pickDj();
      case 'nfc':
        await _tool(NgMusicTool.nfc);
      case 'refresh':
        await _source.reload();
      case 'library':
        await _tool(NgMusicTool.library);
      case 'classic':
        await _tool(NgMusicTool.classic);
    }
    if (mounted) _moreNode.requestFocus();
  }

  Future<void> _arrange() async {
    final m = t.ng.b11.music;
    String? last;
    while (true) {
      if (!mounted) return;
      final shelves = _snap.shelves;
      final id = await showNgChoiceDialog<String>(
        context,
        title: m.arrange,
        current: last,
        options: [for (final s in shelves) (s.id, s.hidden ? '${s.title} (${m.shelfHidden})' : s.title)],
      );
      if (!mounted || id == null) return;
      last = id;
      final shelf = shelves.firstWhere((s) => s.id == id);
      final action = await showNgChoiceDialog<String>(
        context,
        title: shelf.title,
        options: [
          ('toggle', shelf.hidden ? m.shelfShow : m.shelfHide),
          if (shelves.first.id != id) ('up', m.shelfUp),
          if (shelves.last.id != id) ('down', m.shelfDown),
        ],
      );
      if (action == null) continue;
      switch (action) {
        case 'toggle':
          await _source.toggleShelf(id);
        case 'up':
          await _source.moveShelf(id, -1);
        case 'down':
          await _source.moveShelf(id, 1);
      }
    }
  }

  Future<void> _pickPeriod() async {
    final m = t.ng.b11.music;
    final days = await showNgChoiceDialog<int>(
      context,
      title: m.chartPeriod,
      current: _snap.chartDays,
      options: [(7, m.period7), (30, m.period30), (365, m.period365), (0, m.periodAll)],
    );
    if (mounted && days != null) await _source.setChart(days: days);
  }

  Future<void> _pickBy() async {
    final m = t.ng.b11.music;
    final by = await showNgChoiceDialog<NgMusicChartBy>(
      context,
      title: m.chartBy,
      current: _snap.chartBy,
      options: [
        (NgMusicChartBy.tracks, m.byTracks),
        (NgMusicChartBy.albums, m.byAlbums),
        (NgMusicChartBy.artists, m.byArtists),
      ],
    );
    if (mounted && by != null) await _source.setChart(by: by);
  }

  Future<void> _pickDj() async {
    final choices = widget.actions.djChoices(context);
    if (choices.isEmpty) return;
    final pick = await showNgChoiceDialog<String>(
      context,
      title: t.musicTools.guestDj,
      current: widget.actions.djCurrent(context),
      options: choices,
    );
    if (mounted && pick != null) await widget.actions.selectDj(context, pick);
  }

  // ---- Page ----

  /// Keeps the row that holds focus inside the page: whole row visible, the title included.
  void _revealRow(String rowId) {
    if (!_page.hasClients) return;
    final rowBox = _rowKeys[rowId]?.currentContext?.findRenderObject();
    final viewBox = _viewport.currentContext?.findRenderObject();
    if (rowBox is! RenderBox || viewBox is! RenderBox || !rowBox.attached) return;
    final top = rowBox.localToGlobal(Offset.zero, ancestor: viewBox).dy;
    final height = rowBox.size.height;
    var target = _page.offset;
    if (top < 0) {
      target += top;
    } else if (top + height > viewBox.size.height) {
      target += top + height - viewBox.size.height;
    }
    target = target.clamp(0.0, _page.position.maxScrollExtent);
    if ((target - _page.offset).abs() < .5) return;
    if (NgKit.debugFreezeMotion) {
      _page.jumpTo(target);
    } else {
      unawaited(_page.animateTo(target, duration: const Duration(milliseconds: 240), curve: NgKit.ease));
    }
  }

  Widget _rows(List<NgMusicRow> rows, {bool autofocusFirst = true}) {
    return SingleChildScrollView(
      key: _viewport,
      controller: _page,
      clipBehavior: Clip.hardEdge,
      padding: const EdgeInsets.only(top: 4, bottom: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, row) in rows.indexed)
            Padding(
              padding: EdgeInsets.only(bottom: NgMusicLayout.rowGap),
              child: NgMusicRowView(
                key: _rowKeys.putIfAbsent(row.id, () => GlobalKey()),
                row: row,
                actions: _cardActions,
                firstAutofocus: autofocusFirst && i == 0,
                nodeFor: (card) => _nodeFor(row.id, card),
                onPressed: (context, card) => unawaited(_open(context, card)),
                onFocused: () => _revealRow(row.id),
              ),
            ),
        ],
      ),
    );
  }

  late final NgMusicCardActions _cardActions = _CardActions(this);

  NgLibraryView? _viewOf(NgMusicTab tab) => switch (tab) {
    NgMusicTab.albums => NgLibraryView.albums,
    NgMusicTab.artists => NgLibraryView.artists,
    NgMusicTab.playlists => NgLibraryView.playlists,
    NgMusicTab.songs => NgLibraryView.songs,
    _ => null,
  };

  Widget _libraryTab() {
    final view = _viewOf(_tab)!;
    var lib = _lib;
    if (lib == null) {
      lib = widget.library ?? AppNgMusicLibrarySource(context, view: view);
      _ownsLib = widget.library == null;
      _lib = lib;
      unawaited(widget.library == null ? lib.reload() : lib.setView(view));
    } else if (lib.view != view) {
      unawaited(lib.setView(view));
    }
    return NgMusicLibraryTab(
      key: const ValueKey('music-library-tab'),
      source: lib,
      actions: widget.libraryActions,
      onOpenLibrary: () => unawaited(_tool(NgMusicTool.library)),
    );
  }

  Widget _forYou() {
    final m = t.ng.b11.music;
    final snap = _snap;
    final rows = [
      for (final r in snap.rows)
        if (r.cards.isNotEmpty) r,
    ];
    if (rows.isEmpty) {
      if (snap.loading) {
        return NgMusicLoading(key: const ValueKey('music-loading'), onRetry: () => unawaited(_source.reload()));
      }
      if (snap.failed) {
        return Padding(
          padding: const EdgeInsets.only(top: 36),
          child: NgStateBlock(
            icon: 'alert',
            kind: NgStateKind.error,
            title: m.failed,
            actions: [NgPill(label: t.common.retry, autofocus: true, onPressed: () => unawaited(_source.reload()))],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(top: 36),
        // Nothing played yet says nothing about the library: the albums are one press away.
        child: NgStateBlock(
          icon: 'music',
          title: m.emptyTitle,
          body: m.emptyBody,
          actions: [
            NgPill(
              key: const ValueKey('music-empty-albums'),
              label: m.tabAlbums,
              onPressed: () {
                setState(() => _tab = NgMusicTab.albums);
                _tabNodes[NgMusicTab.albums]!.requestFocus();
              },
            ),
          ],
        ),
      );
    }
    return _rows(rows);
  }

  Widget _stations() {
    final m = t.ng.b11.music;
    final newCard = NgMusicCard(
      key: '~new',
      title: m.newStation,
      kind: NgMusicCardKind.station,
      onOpen: (context) => widget.actions.openTool(context, NgMusicTool.newStation),
    );
    final rows = [
      for (final r in _snap.stations)
        if (r.cards.isNotEmpty) r,
    ];
    final first = rows.isEmpty
        ? NgMusicRow(id: 'stations', title: t.musicTools.stations, cards: [newCard])
        : NgMusicRow(
            id: rows.first.id,
            title: rows.first.title,
            caption: rows.first.caption,
            cards: [newCard, ...rows.first.cards],
          );
    return _rows([first, ...rows.skip(1)]);
  }

  Widget _content() => switch (_tab) {
    NgMusicTab.forYou => _forYou(),
    NgMusicTab.stations => _stations(),
    _ => _libraryTab(),
  };

  String _tabLabel(NgMusicTab tab) {
    final m = t.ng.b11.music;
    return switch (tab) {
      NgMusicTab.forYou => m.tabForYou,
      NgMusicTab.albums => m.tabAlbums,
      NgMusicTab.artists => m.tabArtists,
      NgMusicTab.playlists => m.tabPlaylists,
      NgMusicTab.stations => m.tabStations,
      NgMusicTab.songs => m.tabSongs,
    };
  }

  @override
  void focusActiveTabIfReady() => _tabNodes[_tab]!.requestFocus();

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    final moved = FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.left) ?? false;
    if (!moved) MainScreenFocusScope.focusSidebarOf(context);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final m = t.ng.b11.music;
    final left = widget.embedded ? tokens.contentLeft - tokens.railRestWidth : tokens.contentLeft;
    return NgSurface(
      name: 'music-home',
      child: PopScope(
        canPop: _hist == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) closeHistory();
        },
        child: Material(
          type: widget.embedded ? MaterialType.transparency : MaterialType.canvas,
          color: widget.embedded ? null : tokens.base,
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: widget.embedded ? _onKey : null,
            child: FocusTraversalGroup(
              policy: ReadingOrderTraversalPolicy(),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: ExcludeFocus(
                      excluding: _hist != null,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: left,
                            top: 20,
                            right: tokens.contentRightInset + (widget.showClock ? 78.0 : 0.0),
                            child: NgPageTitle(t.musicTools.home, count: _snap.headline),
                          ),
                          if (widget.showClock)
                            Positioned(top: 27, right: tokens.contentRightInset, child: const NgClock()),
                          Positioned(
                            left: left,
                            top: _tabsTop,
                            right: tokens.contentRightInset,
                            child: Row(
                              children: [
                                for (final tab in NgMusicTab.values) ...[
                                  NgTab(
                                    label: _tabLabel(tab),
                                    chosen: tab == _tab,
                                    focusNode: _tabNodes[tab],
                                    onSelected: () => setState(() => _tab = tab),
                                  ),
                                  const SizedBox(width: 18),
                                ],
                                const Spacer(),
                                NgPill(
                                  label: m.search,
                                  icon: 'search',
                                  height: NgKit.topActionHeight,
                                  focusNode: _searchNode,
                                  onPressed: () => unawaited(_tool(NgMusicTool.search)),
                                ),
                                const SizedBox(width: 10),
                                NgPill(
                                  label: m.speakers,
                                  icon: 'cast',
                                  height: NgKit.topActionHeight,
                                  focusNode: _speakersNode,
                                  onPressed: () => unawaited(_tool(NgMusicTool.speakers)),
                                ),
                                const SizedBox(width: 10),
                                NgPill(
                                  label: m.more,
                                  icon: 'more',
                                  height: NgKit.topActionHeight,
                                  focusNode: _moreNode,
                                  onPressed: () => unawaited(_more()),
                                ),
                              ],
                            ),
                          ),
                          Positioned(left: left, right: 0, top: _contentTop, bottom: 40, child: _content()),
                        ],
                      ),
                    ),
                  ),
                  if (_hist != null)
                    Positioned.fill(
                      child: Material(
                        type: MaterialType.canvas,
                        color: tokens.base,
                        child: NgHistoryPage(
                          key: _historyKey,
                          source: _hist!,
                          actions: _histActions!,
                          embedded: widget.embedded,
                          showClock: widget.showClock,
                          onClose: closeHistory,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Card menus and covers of the home, through the actions: a card's own menu first (a pin: open or unpin), else
/// Keith's item menu for the item it stands for.
class _CardActions extends NgMusicCardActions {
  const _CardActions(this.state);

  final NgMusicHomeScreenState state;

  NgMusicHomeActions get _a => state.widget.actions;

  @override
  Widget decorate(BuildContext context, NgMusicCard card, Widget child) =>
      card.item == null || card.onMenu != null ? child : _a.decorate(context, card, child);

  @override
  bool hasMenu(NgMusicCard card) => card.onMenu != null || (card.item != null && _a.hasItemMenu(card));

  @override
  void showMenu(BuildContext focusContext, NgMusicCard card) {
    final own = card.onMenu;
    if (own != null) {
      unawaited(own(focusContext));
    } else {
      _a.showMenu(focusContext, card);
    }
  }

  @override
  Widget? artworkFor(NgMusicCard card) => _a.artworkFor(card);
}

/// The Music home while its shelves load: two rows of cover skeletons (one drifting band each, nothing else
/// animates) under a spinner line. After [slowAfter] with no answer a Retry button appears and takes focus, so the
/// remote is never left on a page it cannot act on.
class NgMusicLoading extends StatefulWidget {
  const NgMusicLoading({super.key, required this.onRetry, this.slowAfter = const Duration(seconds: 8)});

  final VoidCallback onRetry;
  final Duration slowAfter;

  @override
  State<NgMusicLoading> createState() => _NgMusicLoadingState();
}

class _NgMusicLoadingState extends State<NgMusicLoading> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.slowAfter, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = t.ng.b11.music;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              NgBusyLine(text: m.loading, size: 14),
              if (_slow) ...[
                const SizedBox(width: 18),
                NgPill(
                  key: const ValueKey('music-loading-retry'),
                  label: t.common.retry,
                  icon: 'refresh',
                  autofocus: true,
                  height: NgKit.topActionHeight,
                  onPressed: widget.onRetry,
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          for (var row = 0; row < 2; row++) ...[
            const NgSkeleton.text(width: 140),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
              child: SizedBox(
                height: NgMusicLayout.card,
                child: Row(
                  children: [
                    for (var i = 0; i < 12; i++) ...[
                      NgSkeleton(
                        width: NgMusicLayout.card,
                        height: NgMusicLayout.card,
                        radius: NgMusicLayout.radius,
                        frozen: i > 0 || row > 0,
                      ),
                      const SizedBox(width: NgMusicLayout.cardGap),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: NgMusicLayout.captionHeight + 6),
          ],
        ],
      ),
    );
  }
}
