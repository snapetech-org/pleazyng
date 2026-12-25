import '../../../utils/platform_detector.dart';
import '../../../services/settings_service.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../../widgets/app_icon.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../core/home/home_row.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_region.dart';
import '../focus/ng_focus_scope.dart';
import '../library/ng_library_grid.dart' show NgLabelTile;
import '../theme/ng_obsidian.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_home_cards.dart';

/// The hero that follows focus (Nick 12-10): the item of the focused card, after a short pause so quick scrolling
/// does not flicker it. It starts following only once the viewer moves ([markNavigated]); until then the page keeps
/// its own pick. Shared by Home and the library Recommended pages.
class NgHeroFollow extends ChangeNotifier {
  MediaItem? _item;
  MediaItem? _pending;
  Timer? _timer;
  DateTime? _lastFollowAt;
  List<MediaItem> _neighbors = const [];
  bool _navigated = false;

  /// Fetches the full item when a list card came without its clear logo or its synopsis (hub lists often do), so the
  /// hero can show what the detail page shows: the logo, the meta line and the synopsis arrive together. Null: the
  /// card's own item is used as it is.
  Future<MediaItem?> Function(MediaItem item)? resolveLogo;
  final Map<String, MediaItem> _full = {};
  final Set<String> _primed = {};
  final Set<String> _inFlight = {};

  /// The followed item; null while the page shows its own pick.
  MediaItem? get item => _item;

  /// The cards either side of focus, whose art is fetched ahead.
  List<MediaItem> get neighbors => _neighbors;

  void markNavigated() => _navigated = true;

  /// A card that has what the hero shows: its clear logo and its synopsis.
  static bool isComplete(MediaItem item) =>
      (item.clearLogoPath ?? '').isNotEmpty && (item.summary ?? '').trim().isNotEmpty;

  /// Whether [item] can be drawn as a whole hero: it is complete, or its full item has been looked up (or given up
  /// on). A hero is never drawn with the logo and nothing else.
  bool isReady(MediaItem item) =>
      resolveLogo == null || isComplete(item) || _full.containsKey(item.globalKey) || _primed.contains(item.globalKey);

  /// [item] with what its full item adds (logo, meta, synopsis) once that is known.
  MediaItem enrich(MediaItem item) => _withLogo(item);

  /// Looks up the full item of a page's own pick (the first card, before any following) and tells listeners when it
  /// is in, or after [logoWait] at the latest.
  void prime(MediaItem item) {
    if (isReady(item) || !_inFlight.add(item.globalKey)) return;
    unawaited(() async {
      await _fetchFull(item).timeout(logoWait, onTimeout: () {});
      _inFlight.remove(item.globalKey);
      _primed.add(item.globalKey);
      notifyListeners();
    }());
  }

  void follow(MediaItem item, List<MediaItem> rowItems, int index) {
    if (!_navigated) return;
    final now = DateTime.now();
    final rapid = _lastFollowAt != null && now.difference(_lastFollowAt!) < const Duration(milliseconds: 180);
    _lastFollowAt = now;
    // Skip neighbor precache churn while rapidly holding/tapping D-pad.
    if (!rapid) {
      _neighbors = [
        for (final i in [index + 1, index - 1, index + 2])
          if (i >= 0 && i < rowItems.length) rowItems[i],
      ];
    }
    // Collections and playlists have no hero of their own: the hero keeps the last title.
    if (item.kind == MediaKind.collection || item.kind == MediaKind.playlist) return;
    if (_pending == item) return;
    _pending = item;
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: rapid ? 450 : 350), () => unawaited(_commit()));
  }

  /// How long the last hero is kept while the new title's full item is looked up (a card without a logo or synopsis:
  /// a title that is not in the library often comes without). Past it the new hero shows with what it has.
  static const Duration logoWait = Duration(milliseconds: 1500);

  /// Shows the pending title. A title whose logo or synopsis is still to be found waits for it (up to [logoWait]) with
  /// the previous hero on screen: no blank hero, no text that snaps into the logo, no logo without its meta.
  Future<void> _commit() async {
    final pending = _pending;
    if (pending == null) return;
    if (resolveLogo != null && !isComplete(pending) && !_full.containsKey(pending.globalKey)) {
      await _fetchFull(pending).timeout(logoWait, onTimeout: () {});
      if (_pending != pending) return;
    }
    _item = _withLogo(pending);
    notifyListeners();
    unawaited(_fetchFull(pending));
  }

  MediaItem _withLogo(MediaItem item) {
    if (isComplete(item)) return item;
    final full = _full[item.globalKey];
    if (full == null) return item;
    return (full.clearLogoPath ?? '').isEmpty && (item.clearLogoPath ?? '').isNotEmpty
        ? full.copyWith(clearLogoPath: item.clearLogoPath)
        : full;
  }

  Future<void> _fetchFull(MediaItem item) async {
    final resolve = resolveLogo;
    if (resolve == null || isComplete(item) || _full.containsKey(item.globalKey)) return;
    MediaItem? full;
    try {
      full = await resolve(item);
    } on Object {
      return;
    }
    if (full == null) return;
    _full[item.globalKey] = full;
    if (_pending == item && _item != null && _item!.globalKey == item.globalKey) {
      _item = _withLogo(item);
      notifyListeners();
    }
  }

  /// Back to the page's own pick.
  void release() {
    _navigated = false;
    _timer?.cancel();
    _pending = null;
    if (_item != null) {
      _item = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// One row of the band.
class NgBandRow {
  const NgBandRow({
    required this.id,
    required this.title,
    required this.shape,
    required this.items,
    this.showCaptions = false,
    this.autoSlide = false,
    this.onViewAll,
  });

  final String id;
  final bool showCaptions;
  final bool autoSlide;
  final String title;
  final HomeCardShape shape;
  final List<MediaItem> items;

  /// Opens the whole hub as a grid; when set, the row ends with a "View all" tile.
  final VoidCallback? onViewAll;
}

/// What a card of the band is given by [NgBandRows].
class NgBandCard {
  const NgBandCard({required this.size, required this.focusKey, required this.onKey, required this.onFocused});

  final Size size;
  final NgFocusKey focusKey;
  final bool Function(NgCardKey key) onKey;
  final VoidCallback onFocused;
}

typedef NgBandCardBuilder =
    Widget Function(BuildContext context, NgBandRow row, int rowIndex, int itemIndex, NgBandCard card);

/// The band scroller (Nick 12-10): rows scroll up through a fixed band under the hero; the focused row rests at
/// [rowsTop] (its title there), what passes above it is cut under the hero, the next row peeks at the bottom, and a
/// row stops scrolling when the rest fits (H3). Cards are the band sizes ([NgHomeCard.bandSizeOf]). The page
/// supplies the cards and what select, play, menu and the page's edges do.
class NgBandRows extends StatefulWidget {
  const NgBandRows({
    super.key,
    required this.rows,
    required this.left,
    required this.rowsTop,
    required this.rowKey,
    required this.itemKey,
    required this.cardBuilder,
    required this.onKey,
    this.onItemFocused,
    this.onNavigate,
    this.header,
    this.footerHeight = 24,
  });

  final List<NgBandRow> rows;

  /// The content's left edge within the page.
  final double left;

  /// The focused row's title y (the hero's bottom).
  final double rowsTop;
  final NgFocusKey Function(int row) rowKey;
  final NgFocusKey Function(int row, int item) itemKey;
  final NgBandCardBuilder cardBuilder;

  /// Keys the band does not move itself: select, play, menu, Left on a row's first card, Up on the first row.
  final bool Function(int row, int item, NgCardKey key) onKey;
  final void Function(int row, int item)? onItemFocused;

  /// Any directional key pressed on a card.
  final VoidCallback? onNavigate;

  /// Shown at the top of the scroller, in place of the first row (placeholders, an empty message).
  final Widget? header;
  final double footerHeight;

  @override
  State<NgBandRows> createState() => NgBandRowsState();
}

class NgBandRowsState extends State<NgBandRows> {
  final ScrollController _page = ScrollController();
  final Map<String, ScrollController> _rowScroll = {};
  Timer? _autoSlide;

  @override
  void initState() {
    super.initState();
    _syncRotation();
  }

  @override
  void didUpdateWidget(NgBandRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRotation();
  }

  void _syncRotation() {
    if (!widget.rows.any((r) => r.autoSlide && r.items.length > 1)) {
      _autoSlide?.cancel();
      _autoSlide = null;
      return;
    }
    _autoSlide ??= Timer.periodic(NgTokens.tv.heroInterval, (_) {
      if (!mounted ||
          !TickerMode.valuesOf(context).enabled ||
          ModalRoute.of(context)?.isCurrent == false ||
          MediaQuery.maybeOf(context)?.disableAnimations == true) {
        return;
      }
      final focused = NgFocusScope.maybeOf(context)?.focusedKey;
      for (final (i, row) in widget.rows.indexed) {
        if (!row.autoSlide || row.items.length < 2 || (focused?.isWithin(widget.rowKey(i)) ?? false)) continue;
        final controller = _rowScroll[row.id];
        if (controller == null || !controller.hasClients || controller.positions.length != 1) continue;
        final position = controller.position;
        if (!position.hasContentDimensions ||
            position.isScrollingNotifier.value ||
            position.maxScrollExtent <= NgObsidian.leadInset) {
          continue;
        }
        final pitch = _sizeOf(row).width + _gap;
        final next = ((position.pixels - NgObsidian.leadInset) / pitch).round() + 1;
        _scrollRowTo(row, position.extentAfter < 1 || next >= row.items.length ? 0 : next);
      }
    });
  }

  @override
  void dispose() {
    _autoSlide?.cancel();
    _page.dispose();
    for (final c in _rowScroll.values) {
      c.dispose();
    }
    super.dispose();
  }

  ScrollController _scrollFor(NgBandRow row) =>
      _rowScroll.putIfAbsent(row.id, () => ScrollController(initialScrollOffset: NgObsidian.leadInset));

  /// Back to the top: the page and, optionally, a row's cards.
  void jumpTop({String? rowId}) {
    if (_page.hasClients) _page.jumpTo(0);
    if (rowId != null) _rowScroll[rowId]?.jumpTo(0);
  }

  void animateTop() {
    if (_page.hasClients) {
      unawaited(_page.animateTo(0, duration: NgTokens.tv.pageScroll, curve: Curves.easeOutCubic));
    }
  }

  /// The cards of a row: its items and, with [NgBandRow.onViewAll], the "View all" tile.
  int _cardCount(NgBandRow row) => row.items.length + (row.onViewAll == null ? 0 : 1);

  /// The focus key of a row's "View all" tile.
  static NgFocusKey viewAllKey(NgFocusKey rowKey) => rowKey.child('view-all');

  bool get _fullCard => SettingsService.instanceOrNull?.read(SettingsService.tvFullCardLayout) ?? false;
  double get _gap {
    final spacing = SettingsService.instanceOrNull?.read(SettingsService.gridSpacing) ?? GridSpacing.normal;
    return NgHomeCard.bandGap + (spacing.gridGap - GridSpacing.normal.gridGap) * 0.65;
  }

  Size _sizeOf(NgBandRow row) {
    final density = SettingsService.instanceOrNull?.read(SettingsService.libraryDensity) ?? LibraryDensity.defaultValue;
    final scale = 1 + (LibraryDensity.factor(density) - 0.5) * 0.4;
    return NgHomeCard.bandSizeOf(row.shape, NgTokens.tv) * scale;
  }

  double _blockHeight(NgBandRow row) =>
      _sizeOf(row).height +
      (_fullCard
          ? 12
          : row.showCaptions
          ? NgHomeCard.captionSlot(row.shape)
          : NgHomeCard.bandCaptionSlot(row.shape));

  double _rowHeight(NgBandRow row) =>
      NgRowPitch.titleHeight + NgRowPitch.titleGap + _blockHeight(row) + NgRowPitch.gapAfter;

  double _offsetOf(int index) {
    var top = 0.0;
    for (var i = 0; i < index && i < widget.rows.length; i++) {
      top += _rowHeight(widget.rows[i]);
    }
    return top;
  }

  void scrollToRow(int index) {
    if (!_page.hasClients) return;
    final target = index == 0 ? 0.0 : _offsetOf(index).clamp(0.0, _page.position.maxScrollExtent);
    unawaited(_page.animateTo(target, duration: NgTokens.tv.pageScroll, curve: Curves.easeOutCubic));
  }

  /// Scrolls to [index] and focuses its row (lands now when built, else when its cards register).
  bool focusRow(int index) {
    if (index < 0 || index >= widget.rows.length) return false;
    scrollToRow(index);
    NgFocusScope.maybeOf(context)?.focusRegion(widget.rowKey(index));
    return true;
  }

  void _scrollRowTo(NgBandRow row, int itemIndex) {
    final controller = _rowScroll[row.id];
    if (controller == null || !controller.hasClients) return;
    final tokens = NgTokens.tv;
    final pitch = _sizeOf(row).width + _gap;
    // The row stops when the rest fits: its last card ends at the right safe edge (R6 H3), never a void after it.
    final left = widget.left + NgObsidian.leadInset;
    final contentEnd = left + _cardCount(row) * pitch - _gap;
    final lastStop = contentEnd - (controller.position.viewportDimension - tokens.contentRightInset);
    // Whole cards only at the left edge (Nick 12-11, HM3): the last stop is rounded up to the next card, never a card
    // cut in half beside the rail; the rest of the row then ends a little short of the right edge.
    final snappedLast = lastStop <= 0 ? 0.0 : (lastStop / pitch).ceil() * pitch;
    final target = (itemIndex * pitch).clamp(0.0, snappedLast.clamp(0.0, controller.position.maxScrollExtent));
    unawaited(controller.animateTo(target, duration: tokens.rowScroll, curve: Curves.easeOutCubic));
  }

  bool _onCardKey(int rowIndex, int itemIndex, NgCardKey key) {
    final rows = widget.rows;
    final row = rows[rowIndex];
    final controller = NgFocusScope.of(context);
    switch (key) {
      case NgCardKey.left:
        widget.onNavigate?.call();
        if (itemIndex > 0) {
          controller.focus(widget.itemKey(rowIndex, itemIndex - 1));
          return true;
        }
      case NgCardKey.right:
        widget.onNavigate?.call();
        if (itemIndex + 1 < row.items.length) {
          controller.focus(widget.itemKey(rowIndex, itemIndex + 1));
        } else if (row.onViewAll != null) {
          controller.focus(viewAllKey(widget.rowKey(rowIndex)));
        }
        return true;
      case NgCardKey.up:
        widget.onNavigate?.call();
        if (rowIndex > 0) {
          focusRow(rowIndex - 1);
          return true;
        }
      case NgCardKey.down:
        widget.onNavigate?.call();
        if (rowIndex + 1 < rows.length) focusRow(rowIndex + 1);
        return true;
      case NgCardKey.select:
      case NgCardKey.play:
      case NgCardKey.menu:
        break;
    }
    return widget.onKey(rowIndex, itemIndex, key);
  }

  /// Keys of the "View all" tile: left to the last card, up and down to the neighbouring rows, OK opens the hub.
  bool _onViewAllKey(int rowIndex, NgCardKey key) {
    final rows = widget.rows;
    final row = rows[rowIndex];
    final controller = NgFocusScope.of(context);
    switch (key) {
      case NgCardKey.left:
        widget.onNavigate?.call();
        if (row.items.isNotEmpty) controller.focus(widget.itemKey(rowIndex, row.items.length - 1));
        return true;
      case NgCardKey.right:
        widget.onNavigate?.call();
        return true;
      case NgCardKey.up:
        widget.onNavigate?.call();
        if (rowIndex > 0) focusRow(rowIndex - 1);
        // Up from the first row is the page's (the spotlight); it only reads the row, never the tile's index.
        return rowIndex > 0 ? true : widget.onKey(rowIndex, row.items.length - 1, key);
      case NgCardKey.down:
        widget.onNavigate?.call();
        if (rowIndex + 1 < rows.length) focusRow(rowIndex + 1);
        return true;
      case NgCardKey.select:
        row.onViewAll?.call();
        return true;
      case NgCardKey.play:
      case NgCardKey.menu:
        return true;
    }
  }

  /// The row's last tile: the arrow and "View all", the size of the row's cards.
  Widget _viewAllTile(NgBandRow row, int rowIndex, Size size) {
    return Align(
      alignment: Alignment.topLeft,
      child: NgLabelTile(
        key: ValueKey('ng-row-view-all-${row.id}'),
        focusKey: viewAllKey(widget.rowKey(rowIndex)),
        size: size,
        onKey: (key) => _onViewAllKey(rowIndex, key),
        onFocused: () => _scrollRowTo(row, row.items.length),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AppIcon(Symbols.arrow_forward_rounded, size: 28),
            const SizedBox(height: 8),
            Text(t.common.viewAll, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final rows = widget.rows;
    // Row tops once per build (prefix sums), not an O(rows) walk per row per scroll frame.
    final tops = <double>[];
    var acc = 0.0;
    for (final r in rows) {
      tops.add(acc);
      acc += _rowHeight(r);
    }
    return LayoutBuilder(
      builder: (context, box) {
        // Room under the last row for it to scroll up to the rest place of every other row (Nick 12-12: "scrolling
        // to the bottom row should still move up to the middle").
        final footer = rows.isEmpty
            ? widget.footerHeight
            : math.max(widget.footerHeight, box.maxHeight - widget.rowsTop - _rowHeight(rows.last));
        return ClipRect(
          clipper: _RowsViewportClip(top: widget.rowsTop - 40),
          child: SingleChildScrollView(
            controller: _page,
            physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
            clipBehavior: Clip.none,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: widget.rowsTop),
                ?widget.header,
                for (var r = 0; r < rows.length; r++) _buildRow(rows[r], r, tokens, tops[r]),
                SizedBox(height: footer),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRow(NgBandRow row, int rowIndex, NgTokens tokens, double top) {
    final size = _sizeOf(row);
    final left = widget.left;
    return _RowAboveFade(
      page: _page,
      top: top,
      child: SizedBox(
        key: ValueKey('ng-row-${row.id}'),
        height: _rowHeight(row),
        child: NgFocusRegion(
          regionKey: widget.rowKey(rowIndex),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(left: left),
                child: SizedBox(
                  height: NgRowPitch.titleHeight,
                  child: Text(row.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: tokens.rowTitle),
                ),
              ),
              const SizedBox(height: NgRowPitch.titleGap),
              SizedBox(
                height: _blockHeight(row),
                child: ClipRect(
                  // Cut at the content's left edge (less the focus ring), so a card scrolled past never shows as a
                  // sliver beside the rail.
                  clipper: _RowClip(left: left - NgGlowRoom.side),
                  child: _RowLeftFade(
                    controller: _scrollFor(row),
                    from: left - 10,
                    child: NgDimRow(
                      child: ListView.separated(
                        controller: _scrollFor(row),
                        scrollDirection: Axis.horizontal,
                        physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
                        clipBehavior: Clip.none,
                        padding: EdgeInsets.only(
                          left: left + NgObsidian.leadInset,
                          right: tokens.contentRightInset + size.width,
                        ),
                        itemCount: _cardCount(row),
                        separatorBuilder: (context, index) => SizedBox(width: _gap),
                        itemBuilder: (context, i) => i >= row.items.length
                            ? _viewAllTile(row, rowIndex, size)
                            : widget.cardBuilder(
                                context,
                                row,
                                rowIndex,
                                i,
                                NgBandCard(
                                  size: size,
                                  focusKey: widget.itemKey(rowIndex, i),
                                  onKey: (key) => _onCardKey(rowIndex, i, key),
                                  onFocused: () {
                                    widget.onItemFocused?.call(rowIndex, i);
                                    _scrollRowTo(row, i);
                                  },
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row that has scrolled up past the focused row fades out over [span] dp of travel, so its title or caption can
/// never show through the hero's text above the band (the viewport clip leaves room above the focused row for its
/// glow, which a passed row's caption would otherwise fill). The focused row and those below stay fully opaque.
class _RowAboveFade extends StatelessWidget {
  const _RowAboveFade({required this.page, required this.top, required this.child});

  final ScrollController page;

  /// The row's offset in the scroller.
  final double top;
  final Widget child;

  static const double span = 60;

  /// The row's opacity when its title sits [titleY] dp from the focused row's title (negative: above it).
  static double opacityAt(double titleY) => (1 + titleY / span).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: page,
      child: child,
      builder: (context, child) {
        final offset = page.hasClients ? page.offset : 0.0;
        return Opacity(opacity: opacityAt(top - offset), child: child);
      },
    );
  }
}

/// R6: a row that has scrolled left fades out over 44 dp at its left edge (the rail edge) instead of cutting a card or
/// a word in half. At rest (offset 0) there is no fade, so the first card is never dimmed. Eased in four stops.
class _RowLeftFade extends StatelessWidget {
  const _RowLeftFade({required this.controller, required this.from, required this.child});

  final ScrollController controller;
  final double from;
  final Widget child;

  static const double width = 44;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      child: child,
      builder: (context, child) {
        final offset = controller.hasClients ? controller.offset : 0.0;
        final k = ((offset - NgObsidian.leadInset) / 24).clamp(0.0, 1.0);
        // A plain gradient strip laid over the row's left edge (canvas colour, no offscreen layer): the strip is always
        // in the tree, transparent at rest, so the row never re-parents and loses its focus (perf audit item 2).
        return Stack(
          clipBehavior: Clip.none,
          children: [
            child!,
            if (k > 0)
              Positioned(
                left: 0,
                width: from + width,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          for (final f in const [0.0, .33, .66, 1.0])
                            NgTokens.of(context).base.withValues(alpha: k * (1 - f * f * (3 - 2 * f))),
                        ],
                        stops: [
                          for (final f in const [0.0, .33, .66, 1.0]) (from + width * f) / (from + width),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The rows' viewport: everything above [top] is cut (it has scrolled up behind the hero); sides stay open for the
/// focus ring and the art under the rail.
class _RowsViewportClip extends CustomClipper<Rect> {
  const _RowsViewportClip({required this.top});

  final double top;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-400, top, size.width + 400, size.height + 100);

  @override
  bool shouldReclip(covariant _RowsViewportClip oldClipper) => oldClipper.top != top;
}

/// The room a focused card's glow (blur up to 80) needs around the row, so no clip along the path cuts it into a box.
abstract final class NgGlowRoom {
  static const double vertical = 100;
  static const double side = 100;
}

/// Clips a row's cards horizontally at the page edge while leaving room for the focus scale and glow.
class _RowClip extends CustomClipper<Rect> {
  const _RowClip({required this.left});

  final double left;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(left, -NgGlowRoom.vertical, size.width + 4, size.height + NgGlowRoom.vertical);

  @override
  bool shouldReclip(covariant _RowClip oldClipper) => oldClipper.left != left;
}

/// The row peeking at the bottom fades out over its last 24 dp, so the cut reads as meant.
class NgBandBottomFade extends StatelessWidget {
  const NgBandBottomFade({super.key, required this.left});

  final double left;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return Positioned(
      left: left,
      right: 0,
      bottom: 0,
      height: 24,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [tokens.base.withValues(alpha: 0), tokens.base],
            ),
          ),
        ),
      ),
    );
  }
}
