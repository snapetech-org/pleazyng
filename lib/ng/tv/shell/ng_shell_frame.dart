import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../utils/platform_detector.dart';

import '../../../navigation/main_screen_scope.dart';
import '../../../utils/desktop_window_padding.dart';
import '../focus/ng_back_ladder.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_scope.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_ambient.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_menu_panel.dart';
import 'ng_rail.dart';
import 'ng_rail_entries.dart';

/// The behaviour of the TV shell without its data: the rail at rest and open, the content area that Keith's
/// screens and the new Home are hosted in, the profile panel, and the Back ladder (TV-SPEC 3, 14, 18).
///
/// Focus: the rail and the content sit in separate focus scopes, so the content keeps its focused card while
/// the rail is open and Right (or choosing the current page) puts focus straight back on it. Hosted screens
/// reach the rail the way they reach MainScreen's sidebar, through [MainScreenFocusScope.focusSidebar].
///
/// Back closes an open panel first. From the rail it returns to Home and collapses the rail. From content it
/// closes any folded detail, then returns to Home. Back at Home calls [onBackAtHome] for exit confirmation.
class NgShellFrame extends StatefulWidget {
  const NgShellFrame({
    super.key,
    required this.entries,
    required this.currentEntryId,
    required this.homeEntryId,
    required this.content,
    required this.onChoose,
    required this.onGoHome,
    required this.onBackAtHome,
    required this.onContentNeedsFocus,
    this.profileMenu,
    this.onTogglePinned,
    this.profileMenuTitle,
    this.profileLeading,
    this.onRailOpenChanged,
    this.onBeforeBack,
    this.selectLibrary,
    this.libraryMenu,
    this.openSettings,
    this.openDownloads,
    this.reconnect,
    this.overlay,
    this.pinned = false,
  });

  final List<NgRailEntry> entries;
  final String? currentEntryId;

  /// The rail entry of the home page; null when there is no home page (offline).
  final String? homeEntryId;

  /// The page area (an IndexedStack of the pages).
  final Widget content;
  final bool pinned;
  final VoidCallback? onTogglePinned;

  /// Runs a rail entry (select the page, push a screen, reconnect). The frame then closes the rail as fits.
  final ValueChanged<NgRailEntry> onChoose;

  /// Back from the rail on another page: show the home page.
  final VoidCallback onGoHome;

  /// Back on the home page with the rail open: arm or confirm exit.
  final VoidCallback onBackAtHome;

  /// Focus the current page's first item (a page that has no remembered focus).
  final VoidCallback onContentNeedsFocus;

  /// The profile menu's rows, built when the panel opens.
  final List<NgMenuItem> Function()? profileMenu;

  /// The profile side panel's title (the active profile's name).
  final String? profileMenuTitle;
  final Widget? profileLeading;
  final ValueChanged<bool>? onRailOpenChanged;

  /// Consulted before the ladder (a fold detail page closing); returns whether it handled Back.
  final bool Function()? onBeforeBack;
  final void Function(String libraryGlobalKey)? selectLibrary;

  /// Rows for the menu on a rail entry (the context-menu button), or null for none.
  final List<NgMenuItem>? Function(NgRailEntry entry)? libraryMenu;
  final VoidCallback? openSettings;
  final VoidCallback? openDownloads;
  final VoidCallback? reconnect;

  /// Painted above everything (the hidden server activity anchor).
  final Widget? overlay;

  @override
  State<NgShellFrame> createState() => NgShellFrameState();
}

class NgShellFrameState extends State<NgShellFrame> {
  final FocusScopeNode _railScope = FocusScopeNode(debugLabel: 'NG rail');
  final FocusScopeNode _contentScope = FocusScopeNode(debugLabel: 'NG content');
  final FocusScopeNode _panelScope = FocusScopeNode(debugLabel: 'NG panel');
  late final NgBackLadder _ladder = NgBackLadder(onExit: _exitBack, onExitArmed: _exitBack);
  final List<VoidCallback> _removeSteps = [];
  bool _railOpen = false;
  bool _railHadFocus = false;
  List<NgMenuItem>? _panelItems;

  /// Where an open content menu (More, a library's copies) sits and where focus goes back when it closes.
  bool _panelRight = false;
  NgFocusKey? _panelReturn;
  Widget? _panelHeader;

  /// The side panel's title (the profile menu); null for the small menus.
  String? _panelTitle;

  /// The profile panel was opened from the open rail, which it closed: closing the panel opens the rail again.
  bool _panelFromRail = false;

  bool get _onHome => widget.homeEntryId != null && widget.currentEntryId == widget.homeEntryId;

  bool get isRailOpen => _railOpen;
  bool get isPanelOpen => _panelItems != null;
  FocusScopeNode get contentScope => _contentScope;
  NgBackLadder get ladder => _ladder;

  @override
  void initState() {
    super.initState();
    _railScope.addListener(_onRailFocus);
    // Within a rung the most recently added active step wins: the panel (added after the rail) closes first.
    _removeSteps
      ..add(
        _ladder.add(
          NgBackStep(rung: NgBackRung.closeOverlay, isActive: () => _railOpen, run: _goHome, debugLabel: 'rail'),
        ),
      )
      ..add(
        _ladder.add(
          NgBackStep(rung: NgBackRung.closeOverlay, isActive: () => isPanelOpen, run: closePanel, debugLabel: 'panel'),
        ),
      )
      ..add(
        _ladder.add(
          NgBackStep(
            rung: NgBackRung.popRoute,
            isActive: () => widget.onBeforeBack?.call() ?? false,
            run: () {},
            debugLabel: 'fold detail',
          ),
        ),
      )
      ..add(
        _ladder.add(
          NgBackStep(
            rung: NgBackRung.goHome,
            isActive: () => widget.homeEntryId != null && !_onHome,
            run: _goHome,
            debugLabel: 'home',
          ),
        ),
      );
  }

  @override
  void dispose() {
    for (final remove in _removeSteps) {
      remove();
    }
    _railScope.removeListener(_onRailFocus);
    _railScope.dispose();
    _contentScope.dispose();
    _panelScope.dispose();
    super.dispose();
  }

  /// Back from outside the key path (system back reaching the route).
  void handleBack() => _ladder.handleBack();

  void _exitBack() => widget.onBackAtHome();

  void _onRailFocus() {
    if (_railScope.hasFocus) {
      _railHadFocus = true;
      return;
    }
    // Something moved focus out of the open rail (a tap, a page claiming focus): close it to match.
    if (_railOpen && _railHadFocus && !_panelScope.hasFocus && !isPanelOpen) _setRailOpen(false);
  }

  void _setRailOpen(bool open) {
    if (_railOpen == open) return;
    setState(() {
      _railOpen = open;
      if (!open) _railHadFocus = false;
    });
    widget.onRailOpenChanged?.call(open);
  }

  /// Opens the rail with focus on the current page's entry.
  void openRail() {
    _setRailOpen(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_railOpen) return;
      // Read once the open list is built: it can hold entries the strip at rest leaves out (the More group), and
      // the page in front may be one of them.
      final target = widget.currentEntryId ?? _firstFocusableId();
      final controller = NgFocusScope.maybeOf(context);
      if (target == null || controller == null || !controller.focus(NgRailKeys.entry(target))) {
        _railScope.requestFocus();
      }
    });
  }

  String? _firstFocusableId() {
    for (final entry in widget.entries) {
      if (entry.focusable) return entry.id;
    }
    return null;
  }

  /// Closes the rail. With [restore] the page's focused item takes focus back; otherwise the page focuses
  /// its first item ([NgShellFrame.onContentNeedsFocus]).
  void closeRail({bool restore = true}) {
    _setRailOpen(false);
    if (restore) _contentScope.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _railOpen) return;
      if (restore && _contentScope.hasFocus && _contentScope.focusedChild != null) return;
      widget.onContentNeedsFocus();
    });
  }

  /// Left with nothing to its left opens the rail, on the pages that do not do it themselves (the sources and book
  /// shelves, Games). Pages that handle Left never get here.
  KeyEventResult _onContentKey(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.arrowLeft || event is KeyUpEvent) return KeyEventResult.ignored;
    if (_railOpen || isPanelOpen) return KeyEventResult.ignored;
    final focused = FocusManager.instance.primaryFocus;
    final at = focused?.context;
    // Left moves the caret in a text field.
    if (focused == null || at == null || at.findAncestorStateOfType<EditableTextState>() != null) {
      return KeyEventResult.ignored;
    }
    if (focused is! FocusScopeNode && focused.focusInDirection(TraversalDirection.left)) return KeyEventResult.handled;
    // A held Left stops at the edge.
    if (event is KeyDownEvent) openRail();
    return KeyEventResult.handled;
  }

  /// Return Home and put focus back in the content.
  void _goHome() {
    if (widget.homeEntryId != null) widget.onGoHome();
    closeRail(restore: false);
  }

  void _choose(NgRailEntry entry) {
    switch (entry.action) {
      case NgRailAction.serverHeader:
      case NgRailAction.librariesHeader:
        widget.onChoose(entry);
        return;
      case NgRailAction.profile:
        _openPanel();
        return;
      case NgRailAction.reconnect:
      case NgRailAction.hiddenLibraries:
      case NgRailAction.more:
        widget.onChoose(entry);
        return;
      case NgRailAction.tab:
      case NgRailAction.library:
        final same = entry.id == widget.currentEntryId && entry.id != widget.homeEntryId;
        widget.onChoose(entry);
        closeRail(restore: same);
        return;
      case NgRailAction.music:
      case NgRailAction.findNext:
      case NgRailAction.savedPicks:
      case NgRailAction.connectors:
      case NgRailAction.nowPlaying:
        closeRail();
        widget.onChoose(entry);
        return;
    }
  }

  void _onRailMenu(NgRailEntry entry) {
    final items = widget.libraryMenu?.call(entry);
    if (items == null || items.isEmpty) return;
    openMenu(items, returnTo: NgRailKeys.entry(entry.id));
  }

  /// The profile menu: the S3 side panel at the right edge. The rail sheet closes while it is open.
  void _openPanel() {
    final build = widget.profileMenu;
    if (build == null) return;
    _panelFromRail = _railOpen;
    _setRailOpen(false);
    setState(() {
      _panelItems = build();
      _panelRight = true;
      _panelReturn = null;
      _panelHeader = null;
      _panelTitle = widget.profileMenuTitle ?? '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _panelItems == null) return;
      NgFocusScope.maybeOf(context)?.focusRegion(NgMenuPanelKeys.region);
    });
  }

  /// Opens a menu panel from the page or the rail: [items] as rows, at the right edge ([right]) or beside the rail
  /// sheet. Back or Left closes it and focus goes back to [returnTo] (else the rail's profile entry).
  void openMenu(List<NgMenuItem> items, {bool right = false, NgFocusKey? returnTo, Widget? header}) {
    setState(() {
      _panelItems = items;
      _panelRight = right;
      _panelReturn = returnTo;
      _panelHeader = header;
      _panelTitle = null;
      _panelFromRail = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _panelItems == null) return;
      NgFocusScope.maybeOf(context)?.focusRegion(NgMenuPanelKeys.region);
    });
  }

  /// Closes the panel: back to where it was opened from (the profile entry for the profile menu).
  void closePanel() {
    if (_panelItems == null) return;
    final returnTo = _panelReturn;
    final reopenRail = returnTo == null && _panelFromRail;
    setState(() {
      _panelItems = null;
      _panelReturn = null;
      _panelHeader = null;
      _panelTitle = null;
      _panelFromRail = false;
    });
    if (reopenRail) _setRailOpen(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = NgFocusScope.maybeOf(context);
      if (returnTo != null) {
        controller?.focus(returnTo);
      } else if (_railOpen) {
        controller?.focus(NgRailKeys.entry('profile'));
      } else {
        _contentScope.requestFocus();
      }
    });
  }

  Widget _menuPanel(List<NgMenuItem> items) => NgMenuPanel(
    header: _panelHeader,
    title: _panelTitle,
    items: [for (final item in items) item.copyWith(onSelect: () => _runPanelItem(item))],
    onClose: closePanel,
  );

  void _runPanelItem(NgMenuItem item) {
    // A checkbox row toggles in place; the panel stays open on the same row.
    final checked = item.checked;
    if (checked != null) {
      item.onSelect();
      setState(() {
        _panelItems = [
          for (final i in _panelItems ?? const <NgMenuItem>[]) i.id == item.id ? i.copyWith(checked: !checked) : i,
        ];
      });
      return;
    }
    final returnTo = _panelReturn;
    setState(() {
      _panelItems = null;
      _panelReturn = null;
      _panelHeader = null;
      _panelTitle = null;
      _panelFromRail = false;
    });
    if (returnTo == null || _railOpen) closeRail(restore: returnTo == null);
    item.onSelect();
    if (returnTo == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _panelItems != null) return;
      final primary = FocusManager.instance.primaryFocus;
      final lost = primary == null || primary is FocusScopeNode || _panelScope.hasFocus;
      if (lost) NgFocusScope.maybeOf(context)?.focus(returnTo);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final panelItems = _panelItems;
    return NgBackLadderScope(
      ladder: _ladder,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = constraints.maxWidth;
          final contentLeft = widget.pinned ? tokens.railSheetLeft + tokens.railOpenWidth : tokens.railRestWidth;
          // TV layouts use the same virtual canvas as their art and grid metrics.
          // Scale that canvas into the remaining width so the pinned sheet never
          // covers a card or clips the last column. Keep its focus tree stable.
          final naturalWidth = viewport - tokens.railRestWidth;
          final scale = widget.pinned && viewport > contentLeft ? (viewport - contentLeft) / naturalWidth : 1.0;
          final height = constraints.maxHeight / scale;
          return MainScreenFocusScope(
            focusSidebar: openRail,
            sideNavigationWidth: contentLeft,
            reservedSideNavigationWidth: contentLeft,
            foregroundLeft: contentLeft,
            foregroundWidth: (viewport - contentLeft).clamp(0.0, double.infinity),
            viewportWidth: viewport,
            selectLibrary: widget.selectLibrary,
            openSettings: widget.openSettings,
            openDownloads: widget.openDownloads,
            reconnect: widget.reconnect,
            child: SideNavigationScope(
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  // One warm vignette under everything, the rail included: no strip behind the rail (S2).
                  const Positioned.fill(child: NgWarmVignette()),
                  // The adaptive ambient bloom in the focused art's colour, behind the page (S4).
                  const Positioned.fill(child: NgAmbientBloom()),
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: contentLeft,
                    right: 0,
                    child: FocusScope(
                      node: _contentScope,
                      onKeyEvent: _onContentKey,
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: SizedBox(
                          width: naturalWidth,
                          height: height,
                          child: MediaQuery(
                            data: MediaQuery.of(context).copyWith(size: Size(viewport, height)),
                            child: widget.content,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // The rail's gutter is opaque page colour: whatever the page draws past its left edge (a row's focus
                  // glow room, a card scrolled out) never shows beside the rail.
                  Positioned(
                    key: const ValueKey('ng-rail-gutter'),
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: contentLeft,
                    child: IgnorePointer(child: ColoredBox(color: tokens.base)),
                  ),
                  const Positioned(left: 0, right: 0, bottom: 0, child: NgBottomFade()),
                  // The open rail, or the profile side panel, dims the whole page evenly (S2: .58); one flat dim, no
                  // gradient (12-10).
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _railOpen || (panelItems != null && _panelTitle != null) ? 1 : 0,
                        duration: tokens.dim,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(color: tokens.railDim),
                            // S2 rail-open: a 72 dp fade to the right of the sheet (x 244 to 316), smooth ease.
                            Positioned(
                              left: tokens.railSheetLeft + tokens.railOpenWidth,
                              top: 0,
                              bottom: 0,
                              width: 72,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      for (var i = 0; i <= 16; i++)
                                        tokens.base.withValues(alpha: .34 * (1 - Curves.easeOut.transform(i / 16))),
                                    ],
                                    stops: [for (var i = 0; i <= 16; i++) i / 16],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 0,
                    child: FocusScope(
                      node: _railScope,
                      child: RepaintBoundary(
                        child: NgRail(
                          entries: widget.entries,
                          currentId: widget.currentEntryId,
                          open: _railOpen || widget.pinned,
                          onChoose: _choose,
                          onTogglePinned: widget.onTogglePinned == null
                              ? null
                              : () {
                                  final toggle = widget.pinned || !_railOpen;
                                  if (_railOpen) closeRail();
                                  if (toggle) widget.onTogglePinned!();
                                },
                          onClose: () => closeRail(),
                          onMenu: widget.libraryMenu == null ? null : _onRailMenu,
                          profileLeading: widget.profileLeading,
                        ),
                      ),
                    ),
                  ),
                  if (panelItems != null && _panelTitle != null && PlatformDetector.isDesktopOS())
                    Positioned.fill(
                      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: closePanel),
                    ),
                  if (panelItems != null && _panelTitle != null)
                    // The side panel places itself on the screen (the kit sheet frame: 36 from the right, 14 from top and bottom).
                    Positioned.fill(
                      child: FocusScope(node: _panelScope, child: _menuPanel(panelItems)),
                    )
                  else if (panelItems != null)
                    Positioned(
                      left: _panelRight ? null : tokens.railSheetLeft + tokens.railOpenWidth + 10,
                      right: _panelRight ? tokens.floatingRightInset : null,
                      // Both edges are set so a long menu (many profiles) scrolls inside the screen
                      // instead of running off the top.
                      top: tokens.railSheetInset,
                      bottom: tokens.railSheetInset,
                      child: Align(
                        alignment: _panelRight ? Alignment.topRight : Alignment.bottomLeft,
                        child: FocusScope(node: _panelScope, child: _menuPanel(panelItems)),
                      ),
                    ),
                  ?widget.overlay,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
