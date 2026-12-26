import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../i18n/strings.g.dart';
import '../../../navigation/main_screen_scope.dart';
import '../../../navigation/tv_screen_hooks.dart';
import '../../core/media/ng_duration.dart';
import '../debug/ng_legacy_detector.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_capsule.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_look_ahead.dart';
import '../kit/ng_overlays.dart' show NgKeepVisible;
import '../kit/ng_pressable.dart';
import '../kit/ng_progress.dart';
import '../kit/ng_rows.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_sources_page.dart';

/// The Podcasts page: square covers in shelves (continue listening, new episodes, the subscriptions), a grid for
/// the subscriptions alone, and full-width rows with whole titles for a show or a filtered list. OK plays an
/// episode or opens a show; hold OK for what else can be done with it.
Widget? ngPodcastsPage(BuildContext context, TvPodcasts page) => _NgPodcasts(page: page);

const double _side = 48;
const double _cover = 132;
const double _gap = 16;

class _NgPodcasts extends StatefulWidget {
  const _NgPodcasts({required this.page});

  final TvPodcasts page;

  @override
  State<_NgPodcasts> createState() => _NgPodcastsState();
}

class _NgPodcastsState extends State<_NgPodcasts> {
  final FocusNode _page = FocusNode(debugLabel: 'podcasts', canRequestFocus: false, skipTraversal: true);
  final FocusNode _head = FocusNode(debugLabel: 'podcasts: header', canRequestFocus: false, skipTraversal: true);

  /// One node per card, by its id: the highlight stays on an episode when the shelves around it change.
  final Map<String, FocusNode> _nodes = {};

  /// The viewer pressed a key: focus is theirs from here on.
  bool _moved = false;

  /// The card focus was sent to when the page opened.
  String? _landed;

  /// Where focus goes once this page is in front again, when its card left meanwhile.
  String? _pending;

  TvPodcasts get p => widget.page;

  FocusNode _node(String id) => _nodes.putIfAbsent(id, () => FocusNode(debugLabel: 'podcasts: $id'));

  static const String _searchId = '#search';
  static String _moreId(TvPodcastShelf shelf) => 'more:${shelf.id}';
  static String _actionId(TvSourcesAction action) => 'action:${action.glyph}:${action.label}';

  static List<String> _shelfIds(TvPodcastShelf shelf) => [
    for (final card in shelf.cards) card.id,
    if (shelf.onMore != null) _moreId(shelf),
  ];

  /// The cards of the page, shelf by shelf.
  static Map<String, List<String>> _groups(TvPodcasts p) => {
    for (final shelf in p.shelves) shelf.id: _shelfIds(shelf),
    if (p.shows.isNotEmpty) '#shows': [for (final card in p.shows) card.id],
    if (p.episodes.isNotEmpty) '#episodes': [for (final card in p.episodes) card.id],
  };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_sawKey);
    _land(opening: true);
  }

  /// Also sees the keys a card or button takes for itself.
  bool _sawKey(KeyEvent event) {
    if (event is KeyDownEvent) _moved = true;
    return false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) != false) _goToPending();
  }

  @override
  void didUpdateWidget(_NgPodcasts old) {
    super.didUpdateWidget(old);
    _land();
    final currentActions = (_starting ? [...p.actions, ...p.setup] : [...p.actions, ...p.setup.take(1)])
        .map(_actionId)
        .toSet();
    for (final action in [...old.page.actions, ...old.page.setup]) {
      final id = _actionId(action);
      if (currentActions.contains(id) || FocusManager.instance.primaryFocus != _nodes[id]) continue;
      // A setup action can disappear after its route returns. Keep focus on a
      // live control instead of leaving it attached to the removed start tile.
      _pending = _searchId;
      if (ModalRoute.isCurrentOf(context) != false) _goToPending();
      return;
    }
    // The focused card can leave the page (a finished episode leaves Continue listening): go to the one that took
    // its place, or to the first of the page, or to Search on an empty page.
    final groups = _groups(p);
    for (final MapEntry(key: group, value: ids) in _groups(old.page).entries) {
      final i = ids.indexWhere((id) {
        final node = _nodes[id];
        return node != null && node.enclosingScope?.focusedChild == node;
      });
      if (i < 0) continue;
      if (groups.values.any((now) => now.contains(ids[i]))) return;
      final now = groups[group] ?? groups.values.firstOrNull;
      _pending = now == null || now.isEmpty
          ? _searchId
          : groups.containsKey(group)
          ? now[math.min(i, now.length - 1)]
          : now.first;
      if (ModalRoute.isCurrentOf(context) != false) _goToPending();
      return;
    }
  }

  void _goToPending() {
    if (_pending == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final id = _pending;
      _pending = null;
      if (mounted && id != null) _focus(id);
    });
  }

  bool _focus(String id) {
    final node = _nodes[id];
    if (node?.context?.mounted != true) return false;
    node!.requestFocus();
    return true;
  }

  /// The first episodes arrive after the page opened with focus on Search: go to them, unless the viewer moved.
  void _land({bool opening = false}) {
    // With nothing to listen to yet, the first way to start is where the page begins.
    final startActions = [...p.actions, ...p.setup];
    final first =
        _groups(p).values.firstOrNull?.firstOrNull ??
        (_starting && startActions.isNotEmpty ? _actionId(startActions.first) : null);
    if (_moved || first == null || first == _landed) return;
    _landed = first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_moved && (opening || _page.hasFocus)) _focus(first);
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final handled = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => _toShelf(true),
      LogicalKeyboardKey.arrowDown => _toShelf(false),
      LogicalKeyboardKey.arrowLeft => _atRowEnd(-1),
      LogicalKeyboardKey.arrowRight => _atRowEnd(1),
      _ => false,
    };
    // Left from the first of a row opens the menu, as on every page of the shell. A held Left stops at the edge.
    if (handled && event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      MainScreenFocusScope.focusSidebarOf(context);
    }
    return handled ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// Nothing to listen to and nothing set up: the page offers the ways to start instead of a row of small buttons.
  bool get _starting =>
      p.setupHint != null &&
      p.query.isEmpty &&
      !p.loading &&
      !p.showEmpty &&
      p.setup.isNotEmpty &&
      p.shelves.isEmpty &&
      p.shows.isEmpty &&
      p.episodes.isEmpty &&
      p.servers.isEmpty;

  /// Nothing further left (-1) or right (1) in the focused row. The usual search would go to another row then.
  bool _atRowEnd(int direction) {
    final from = FocusManager.instance.primaryFocus;
    if (from == null) return false;
    final rect = from.rect;
    return !_page.traversalDescendants.any((node) {
      final other = node.rect;
      return node != from &&
          other.top < rect.bottom &&
          other.bottom > rect.top &&
          (other.center.dx - rect.center.dx) * direction > 0;
    });
  }

  /// Up and Down go to the next shelf even when it is too short to reach under the focused card; the usual search
  /// would skip it.
  bool _toShelf(bool up) {
    final from = FocusManager.instance.primaryFocus;
    if (from == null || p.shelves.isEmpty) return false;
    var target = p.shelves.indexWhere((shelf) => _shelfIds(shelf).any((id) => _nodes[id] == from));
    if (target >= 0) {
      target += up ? -1 : 1;
    } else {
      // From the buttons; they can take two lines.
      if (up || !_head.hasFocus) return false;
      if (_head.traversalDescendants.any((node) => node.rect.top >= from.rect.bottom - 1)) return false;
      target = 0;
    }
    if (target < 0 || target >= p.shelves.length) return false;
    final x = from.rect.center.dx;
    FocusNode? best;
    for (final id in _shelfIds(p.shelves[target])) {
      final node = _nodes[id];
      if (node?.context?.mounted != true) continue;
      if (best == null || (node!.rect.center.dx - x).abs() < (best.rect.center.dx - x).abs()) best = node;
    }
    best?.requestFocus();
    return best != null;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_sawKey);
    _page.dispose();
    _head.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  VoidCallback? _menu(TvPodcastCard card) => card.menu.isEmpty
      ? null
      : () => unawaited(ngSourcesMenu(context, card.title, [TvSourcesMenuGroup(items: card.menu)]));

  Widget _header(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgKeepVisible(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(_side, 28, _side, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ngSourcesTitle(tokens)),
                ),
                if (p.loading) ...[const SizedBox(width: 14), const NgSpinnerMark(size: 18)],
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final tab in p.tabs)
                  NgPill(label: tab.label, small: true, chosen: tab.selected, onPressed: tab.onTap),
                NgPill(
                  label: p.query.isEmpty ? p.searchLabel : '“${p.query}”',
                  icon: 'search',
                  small: true,
                  focusNode: _node(_searchId),
                  autofocus: true,
                  onPressed: () => unawaited(ngSourcesSearch(context, p.searchLabel, p.query, p.onSearch)),
                ),
                // The page's own actions; of the ways to add podcasts only the first, the rest are in Options.
                if (!_starting)
                  for (final a in [...p.actions, ...p.setup.take(1)])
                    NgPill(
                      label: a.label,
                      icon: a.glyph,
                      small: true,
                      focusNode: _node(_actionId(a)),
                      enabled: a.enabled,
                      onPressed: a.onTap,
                    ),
                NgPill(
                  label: p.optionsLabel,
                  icon: 'more',
                  small: true,
                  onPressed: () => unawaited(ngSourcesMenu(context, p.optionsLabel, p.menu)),
                ),
              ],
            ),
            if (_starting) _start(context, tokens),
            if (p.filters.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (final f in p.filters)
                    NgPill(label: f.label, small: true, chosen: f.selected, onPressed: f.onTap),
                ],
              ),
            ],
            if (p.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: NgStatusLine(icon: 'alert', color: NgKit.error, text: p.error!),
              ),
            if (p.showEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Text(p.emptyText, style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500)),
              ),
          ],
        ),
      ),
    );
  }

  /// The first visit: what Podcasts is for, and one large tile per way to start.
  Widget _start(BuildContext context, NgTokens tokens) => Padding(
    padding: const EdgeInsets.only(top: 26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p.setupHint case final hint?)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Text(hint, style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500)),
          ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) {
            const gap = 12.0;
            final tiles = [...p.actions, ...p.setup];
            final columns = tiles.length.clamp(1, 4);
            final width = ((box.maxWidth - gap * (columns - 1)) / columns).clamp(0.0, 260.0);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final a in tiles)
                  SizedBox(
                    width: width,
                    child: _StartTile(action: a, focusNode: _node(_actionId(a))),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );

  Widget _card(TvPodcastCard card) => NgSourceCard(
    key: ValueKey(card.id),
    focusNode: _node(card.id),
    title: card.title,
    subtitle: card.leftMs == null ? card.subtitle : t.ng.timeLeft(time: ngRuntime(card.leftMs)),
    cover: card.cover ?? const _NoCover(),
    progress: card.progress,
    size: const Size.square(_cover),
    onTap: card.onTap,
    onMenu: _menu(card),
  );

  Widget _shelf(BuildContext context, TvPodcastShelf shelf) => NgKeepVisible(
    key: ValueKey('shelf-${shelf.id}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(_side, 14, _side, 8),
          child: Text(shelf.title, style: ngShelfTitle(NgTokens.of(context))),
        ),
        NgLookAhead(
          leftInset: _side,
          gap: _gap,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(horizontal: _side, vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final card in shelf.cards)
                  Padding(
                    key: ValueKey(card.id),
                    padding: const EdgeInsets.only(right: _gap),
                    child: _card(card),
                  ),
                if (shelf.onMore != null)
                  _MoreCard(label: shelf.moreLabel, onTap: shelf.onMore!, node: _node(_moreId(shelf))),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _row(TvPodcastCard card) {
    final time = card.leftMs != null ? t.ng.timeLeft(time: ngRuntime(card.leftMs)) : ngRuntime(card.durationMs);
    return Padding(
      key: ValueKey(card.id),
      padding: const EdgeInsets.only(bottom: 8),
      child: NgRow(
        focusNode: _node(card.id),
        label: card.title,
        caption: card.subtitle,
        height: 66,
        leading: SizedBox.square(dimension: 50, child: card.cover ?? const _NoCover()),
        end: NgRowEnd.progress(card.leftMs == null ? null : card.progress, time),
        enabled: card.onTap != null,
        onPressed: card.onTap,
        onMenu: _menu(card),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgSurface(
      name: 'podcasts',
      child: ColoredBox(
        color: tokens.base,
        child: Focus(
          focusNode: _page,
          onKeyEvent: _onKey,
          child: NgRowBoost(
            child: NgRowCards(
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Focus(focusNode: _head, child: _header(context)),
                  ),
                  for (final shelf in p.shelves) SliverToBoxAdapter(child: _shelf(context, shelf)),
                  if (p.shows.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(_side, 14, _side, 0),
                      sliver: SliverLayoutBuilder(
                        builder: (context, box) {
                          final width = box.crossAxisExtent;
                          final columns = ((width + _gap) / (_cover + _gap)).floor().clamp(1, 12);
                          return SliverPadding(
                            // Whole columns, as far apart as the cards of a shelf.
                            padding: EdgeInsets.only(right: math.max(0, width - columns * (_cover + _gap) + _gap)),
                            sliver: SliverGrid.builder(
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisExtent: _cover + 54,
                                crossAxisSpacing: _gap,
                                mainAxisSpacing: 8,
                              ),
                              itemCount: p.shows.length,
                              findChildIndexCallback: (key) => _indexOf(p.shows, key),
                              itemBuilder: (context, i) => _card(p.shows[i]),
                            ),
                          );
                        },
                      ),
                    ),
                  if (p.servers.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(_side, 14, _side, 0),
                      sliver: SliverList.list(
                        children: [
                          if (p.serversHint != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                p.serversHint!,
                                style: NgKit.text(14, 20, tokens.textSecondary, weight: FontWeight.w500),
                              ),
                            ),
                          for (final server in p.servers) NgSourceRow(row: server),
                        ],
                      ),
                    ),
                  if (p.episodes.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(_side, 14, _side, 0),
                      sliver: SliverList.builder(
                        itemCount: p.episodes.length,
                        findChildIndexCallback: (key) => _indexOf(p.episodes, key),
                        itemBuilder: (context, i) => _row(p.episodes[i]),
                      ),
                    ),
                  if (p.onLoadMore != null)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(_side, 12, _side, 0),
                      sliver: SliverToBoxAdapter(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: NgPill(label: p.loadMoreLabel, small: true, onPressed: p.onLoadMore),
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 48)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static int? _indexOf(List<TvPodcastCard> cards, Key key) {
    final i = cards.indexWhere((c) => ValueKey(c.id) == key);
    return i < 0 ? null : i;
  }
}

/// One way to start with podcasts: the Add source tile, with the action's own mark.
class _StartTile extends StatelessWidget {
  const _StartTile({required this.action, this.focusNode});

  final TvSourcesAction action;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgPressable(
      focusNode: focusNode,
      enabled: action.enabled,
      onPressed: action.onTap,
      semanticLabel: action.label,
      builder: (context, state) {
        final white = state.focused || state.pressed;
        final ink = white ? NgCapsule.ink : tokens.textPrimary;
        return Container(
          height: 74,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: ShapeDecoration(
            color: white ? NgCapsule.focusFill : const Color(0x0AFFFFFF),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(NgCapsule.restRadius),
              side: white ? BorderSide.none : const BorderSide(color: Color(0x12FFFFFF)),
            ),
            shadows: white ? NgKit.lift : const [],
          ),
          child: Row(
            children: [
              NgGlyph(action.glyph, size: 24, color: ink),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  action.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: NgKit.text(14.5, 19, ink, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NoCover extends StatelessWidget {
  const _NoCover();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: NgTokens.of(context).placeholder,
    child: Center(child: NgGlyph('mic', size: 30, color: NgTokens.of(context).textTertiary)),
  );
}

/// The last card of a shelf that shows only its start.
class _MoreCard extends StatelessWidget {
  const _MoreCard({required this.label, required this.onTap, required this.node});

  final String label;
  final VoidCallback onTap;
  final FocusNode node;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgPressable(
      onPressed: onTap,
      focusNode: node,
      semanticLabel: label,
      builder: (context, state) => NgCardFrame(
        size: const Size.square(_cover),
        radius: tokens.posterRadius,
        focused: state.focused,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: NgKit.text(14, 19, tokens.textPrimary, weight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}
