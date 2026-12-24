import 'ng_title_shortcuts.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ng_first_focus.dart';
import '../../../i18n/strings.g.dart';
import '../../core/detail/ng_detail_controller.dart';
import '../../core/detail/ng_extras.dart';
import '../../core/detail/ng_detail_prefs.dart';
import '../../core/detail/ng_play_rule.dart';
import '../../core/detail/ng_versions.dart';
import '../home/ng_captions.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../onboarding/ng_onb_page.dart';
import '../parts/ng_fit_lines.dart';
import '../theme/ng_tokens.dart';
import 'ng_compare_sheet.dart';
import 'ng_detail_actions.dart';
import 'ng_detail_backdrop.dart';
import 'ng_detail_parts.dart';
import 'ng_detail_title.dart';
import 'ng_synopsis.dart';
import '../kit/ng_row_hold.dart';
import 'ng_tracks_line.dart';
import '../widgets/ng_surfaces.dart' show NgFormatTag;
import 'ng_detail_scrim.dart';
import 'ng_more_panel.dart';
import 'ng_version_pick.dart';

/// Board positions of the movie page (S2 movie-*, 960 x 540 dp), measured from the left and top. Right and bottom
/// edges come from the canvas (any size; 1200 x 675 on TV).
abstract final class NgMovieLayout {
  static const double left = 92;

  /// Find Next keeps its own, narrower margin.
  static const double hubLeft = 48;

  /// Play tiles and pills rest on the text edge; focus growth goes outward from it.
  static const double controlLeft = left;
  static const double logoTop = 32;
  static const double logoBottom = 104;
  static const Size logoBox = Size(490, 80);

  /// A text title (no logo) wraps in the logo's width, up to two lines.
  static const double titleWidth = 520;
  static const double metaTop = 116;
  static const double synopsisTop = 142;
  static const double synopsisWidth = 500;
  static const int synopsisLines = 3;

  /// The last-played line sits 12 under the synopsis and 8 above the tiles (its label); without it the tiles sit
  /// 24 under the synopsis. [tilesTop] is the board's place (three synopsis lines and the line).
  static const double lastLineGap = 12;
  static const double lastLineHeight = 18;
  static const double lastLineToTiles = 8;
  static const double synopsisToTiles = 26;
  static const double tilesTop = 190;
  static const double tileGap = 12;
  static const double pillsTop = 234;

  /// S4 capsule heights (64 and 54 at 1920 = 40 and 34 dp): the main row, and the second row of a multi-version movie.
  static const double mainRow = 34;
  static const double subRow = 34;
  static const double castTitleTop = 290;
  static const double castTop = 316;
  static const double relatedTitleTop = 424;
  static const double relatedTop = 450;

  /// The content clears the safe line by this much on the right.
  static const double right = 48;
}

/// The underlay under every Play tile and pill on a detail page: #0B0D11 at .55 (S2 `.ul`).
const Color ngDetailUnderlay = Color(0x8C0B0D11);

/// Action pills on the movie and show pages sit 10 apart (S2 board; the S3 kit rule of 18 is for kit rows).
const double ngDetailPillGap = 10;

/// The NG movie page (S2 movie-single, movie-versions, movie-two4k, movie-four): the backdrop full-bleed at the
/// top right, dissolving into the page; logo, facts and synopsis on the dark left side; one Play tile per copy
/// (best first, 3D last and never chosen by itself); Trailer, Watchlist, Mark watched, Compare versions, More;
/// round cast photos; More like this.
class NgMoviePage extends StatefulWidget {
  const NgMoviePage({super.key, required this.controller, required this.actions, this.extras});

  final NgDetailController controller;
  final NgDetailActions actions;

  /// The title's bonus extras (a row under More like this, and See all extras in the More panel).
  final NgExtras? extras;

  @override
  State<NgMoviePage> createState() => _NgMoviePageState();
}

class _NgMoviePageState extends State<NgMoviePage> {
  final Map<String, FocusNode> _tileNodes = {};
  final ScrollController _castScroll = ScrollController();
  final FocusNode _castNode = FocusNode(debugLabel: 'ng-movie-cast', skipTraversal: true, canRequestFocus: false);

  /// Down from the action rows lands on the first cast tile on screen, wherever the focus was on the row above.
  FocusNode? _firstCast(FocusNode from) {
    FocusNode? first;
    for (final c in _castNode.traversalDescendants) {
      if (!c.canRequestFocus || c.context == null || c.rect.right <= 0) continue;
      if (first == null || c.rect.left < first.rect.left) first = c;
    }
    return first;
  }

  final FocusNode _synopsisNode = FocusNode(debugLabel: 'ng-movie-synopsis');
  final FocusNode _pageNode = FocusNode(debugLabel: 'ng-movie');
  final FocusNode _playNode = FocusNode(debugLabel: 'ng-movie-play');
  late final NgDetailScrimController _scrim = NgDetailScrimController(
    primary: () {
      final start = _start();
      return start == null ? _playNode : _tileNodes[start.key];
    },
  );
  String? _startKey;
  int? _savedVersion;
  NgPlayRule? _titleRule;

  /// How far the tiles sit under the board's place (synopsis lines, the last-played line), plus how much taller
  /// than 56 they are (their line 2 wraps); everything under them moves down by this.
  double _below = 0;
  double _tilesTop = NgMovieLayout.tilesTop;
  bool _userMoved = false;

  /// The rows under the actions that hold focus; the page moves up while any does. A set, because moving from one
  /// row to the next reports the new row's focus and the old one's loss in either order.
  final Set<String> _lowerRows = {};

  bool get _relatedFocused => _lowerRows.isNotEmpty;

  /// One copy (or none yet): Play and the pills share one row and everything under them moves up by the pills' row.
  /// Owner 12-12: always the two rows, as with several versions (Play above Trailer, Watched, More).
  bool get _merged => false;

  static const double _pillRowLift = NgMovieLayout.pillsTop - NgMovieLayout.tilesTop;

  /// The second row (several copies) sits 10 under the tiles row.
  double get _pillsTop => _tilesTop + NgMovieLayout.mainRow + ngDetailPillGap;

  void _lowerFocus(String row, bool focused) =>
      mounted ? setState(() => focused ? _lowerRows.add(row) : _lowerRows.remove(row)) : null;

  NgDetailController get _c => widget.controller;

  bool get _hasExtras => widget.extras?.previews.isNotEmpty ?? false;

  void _extrasChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(NgMoviePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.extras == widget.extras) return;
    oldWidget.extras?.removeListener(_extrasChanged);
    widget.extras?.addListener(_extrasChanged);
  }

  /// Where the extras title sits: under More like this when there is one, else in its place.
  double _extrasTitleTop(NgTokens tokens) => _c.related.isEmpty
      ? NgMovieLayout.relatedTitleTop + _below
      : NgMovieLayout.relatedTop + _below + tokens.posterSize.height + 46 + 22;

  @override
  void initState() {
    super.initState();
    widget.extras?.addListener(_extrasChanged);
    _c.addListener(_onController);
    _startKey = _start()?.key;
    unawaited(
      widget.actions.savedVersion(_c.item).then((index) {
        if (!mounted || index == null) return;
        _savedVersion = index;
        _onController();
      }),
    );
    unawaited(
      widget.actions.playRule(_c.item).then((rule) {
        if (!mounted || rule == null) return;
        _titleRule = rule;
        _onController();
      }),
    );
  }

  /// The tile Play starts on, honouring the viewer's remembered version of this copy.
  NgVersionOption? _start() {
    final saved = _savedVersion;
    final last = saved == null
        ? null
        : _c.options.where((o) => o.copy.globalKey == _c.item.globalKey && o.mediaIndex == saved).firstOrNull;
    return ngStartOptionFor(_c.options, rule: _titleRule ?? NgDetailPrefs.playRule(), lastKey: last?.key);
  }

  @override
  void dispose() {
    widget.extras?.removeListener(_extrasChanged);
    _c.removeListener(_onController);
    for (final n in _tileNodes.values) {
      n.dispose();
    }
    _castScroll.dispose();
    _castNode.dispose();
    _synopsisNode.dispose();
    _pageNode.dispose();
    _playNode.dispose();
    _scrim.dispose();
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    setState(() {});
    // Copies that arrive after the first frame can change which tile Play should start on; follow it until the
    // user has moved.
    final start = _start()?.key;
    if (start != _startKey) {
      _startKey = start;
      if (!_userMoved && start != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_userMoved) _tileNodes[start]?.requestFocus();
        });
      }
    }
  }

  FocusNode _nodeFor(String key) => _tileNodes.putIfAbsent(key, () => FocusNode(debugLabel: 'tile $key'));

  @override
  Widget build(BuildContext context) {
    return NgFirstFocus(
      // Whichever way the page was opened (a card menu, a rail, a pop), Play's tile takes focus at once.
      primary: () {
        final start = _start();
        return start == null ? _playNode : _tileNodes[start.key];
      },
      child: Focus(
        focusNode: _pageNode,
        skipTraversal: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) _userMoved = true;
          return KeyEventResult.ignored;
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return widget.actions.decorate(
              context,
              _c.item,
              _page(context, size),
              onPlayTrailer: _c.trailer == null ? null : () => widget.actions.playTrailer(context, _c.trailer!),
              more: _moreInfo(),
              extras: widget.extras,
            );
          },
        ),
      ),
    );
  }

  /// How far the page moves up while More like this has focus: enough to show the posters and their captions
  /// above the safe line.
  /// Where a lower row's title rests while the row holds focus: the middle of the page, where the eyes are (Nick
  /// 12-12), the same for every row down to the last.
  static double restY(Size size) => size.height * 0.44;

  double _rowTitleTop(String row, NgTokens tokens) => switch (row) {
    'cast' => NgMovieLayout.castTitleTop + _below,
    'related' => NgMovieLayout.relatedTitleTop + _below,
    _ => _extrasTitleTop(tokens),
  };

  double _rowShift(String row, Size size, NgTokens tokens) => math.max(0, _rowTitleTop(row, tokens) - restY(size));

  /// How far the page moves up for the row that holds focus now.
  double _relatedShift(Size size, NgTokens tokens) =>
      _lowerRows.fold(0.0, (m, r) => math.max(m, _rowShift(r, size, tokens)));

  /// The most the page ever moves (the last row's): the room under the content so that row can rest in the middle.
  double _maxShift(Size size, NgTokens tokens) => [
    if (_c.people.isNotEmpty) _rowShift('cast', size, tokens),
    if (_c.related.isNotEmpty) _rowShift('related', size, tokens),
    if (_hasExtras) _rowShift('extras', size, tokens),
  ].fold(0.0, math.max);

  Widget _page(BuildContext context, Size size) {
    final tokens = NgTokens.of(context);
    final shift = _relatedFocused ? _relatedShift(size, tokens) : 0.0;
    return _scrim.wrap(
      ColoredBox(
        color: tokens.base,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: NgDetailBackdrop(item: _c.item, size: size),
            ),
            Positioned.fill(child: NgDetailScrimLayer(controller: _scrim)),
            AnimatedPositioned(
              duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 260),
              curve: NgKit.ease,
              left: 0,
              top: -shift,
              width: size.width,
              height: size.height + _maxShift(size, tokens) + 40,
              child: Stack(clipBehavior: Clip.none, children: _content(context, size, tokens)),
            ),
            NgDetailTopFade(controller: _scrim),
            const Positioned(right: NgMovieLayout.right, top: 27, child: NgClock()),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, Size size, NgTokens tokens) {
    final item = _c.item;
    final options = _c.options;
    final start = _start();
    // The text column flows: synopsis (up to four lines), the last-played line, then the tiles.
    final synopsisStyle = NgKit.text(12.5, 18, tokens.textBody);
    final summary = item.summary ?? '';
    var textBottom = NgMovieLayout.metaTop + 18;
    if (summary.isNotEmpty) {
      final fitted = ngFitLines(summary, synopsisStyle, NgMovieLayout.synopsisWidth, NgMovieLayout.synopsisLines);
      final painter = TextPainter(
        text: TextSpan(text: fitted, style: synopsisStyle),
        textDirection: TextDirection.ltr,
        maxLines: NgMovieLayout.synopsisLines,
      )..layout(maxWidth: NgMovieLayout.synopsisWidth);
      textBottom = NgMovieLayout.synopsisTop + painter.computeLineMetrics().length * 18;
      painter.dispose();
    }
    final last = _lastLine(options, start);
    final lastTop = textBottom + NgMovieLayout.lastLineGap;
    _tilesTop = last != null
        ? lastTop + NgMovieLayout.lastLineHeight + NgMovieLayout.lastLineToTiles
        : textBottom + NgMovieLayout.synopsisToTiles;
    return [
      // Logo bottom-left in 360 x 72, else the title 46/48 ending at y 104.
      Positioned(
        key: const ValueKey('title'),
        left: NgMovieLayout.left,
        top: 0,
        height: NgMovieLayout.logoBottom,
        width: math.min(NgMovieLayout.titleWidth, size.width - 2 * NgMovieLayout.left),
        child: Align(alignment: Alignment.bottomLeft, child: _titleArt(context, tokens)),
      ),
      Positioned(
        key: const ValueKey('meta'),
        left: NgMovieLayout.left,
        top: NgMovieLayout.metaTop,
        right: NgMovieLayout.right,
        child: Align(
          alignment: Alignment.centerLeft,
          child: NgFactsLine(
            _facts(context),
            badges: {if ((_c.item.contentRating ?? '').isNotEmpty) _c.item.year != null ? 1 : 0},
            trailing: _badges(start),
          ),
        ),
      ),
      if (last != null) Positioned(key: const ValueKey('last'), left: NgMovieLayout.left, top: lastTop, child: last),
      Positioned(
        key: const ValueKey('tiles'),
        right: NgMovieLayout.right,
        left: NgMovieLayout.controlLeft,
        top: _tilesTop,
        child: _merged
            // One copy: the primary pill and the glass pills share a row (S4 movie-detail).
            ? _scrim.markAction(
                'tiles',
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _tiles(context, size, options, start),
                    const SizedBox(width: ngDetailPillGap),
                    Flexible(child: _scrim.markAction('pills', _pills(context, NgMovieLayout.mainRow))),
                  ],
                ),
                clampSides: true,
                down: _firstCast,
              )
            : _scrim.markAction(
                'tiles',
                _tiles(context, size, options, start),
                clampSides: true,
                down: (from) {
                  final pills = _scrim.actionNode('pills');
                  return pills == null
                      ? null
                      : NgDetailScrimController.nearestHorizontally(from, pills.traversalDescendants);
                },
              ),
      ),
      if (!_merged)
        Positioned(
          key: const ValueKey('pills'),
          right: NgMovieLayout.right,
          left: NgMovieLayout.controlLeft,
          top: _pillsTop,
          child: _scrim.markAction('pills', _pills(context, NgMovieLayout.subRow), clampSides: true, down: _firstCast),
        ),
      ..._castAndRelated(context, size, tokens),
      // Last, so its open panel covers whatever lies under it.
      if (summary.isNotEmpty)
        Positioned(
          key: const ValueKey('synopsis'),
          left: NgMovieLayout.left,
          top: NgMovieLayout.synopsisTop,
          width: NgMovieLayout.synopsisWidth,
          // Part of the action area: focus here keeps the backdrop bright, not dimmed as under the lower rows.
          child: _scrim.markAction(
            'synopsis',
            NgSynopsis(
              text: summary,
              width: NgMovieLayout.synopsisWidth,
              maxLines: NgMovieLayout.synopsisLines,
              style: synopsisStyle,
              focusNode: _synopsisNode,
            ),
          ),
        ),
    ];
  }

  Widget _titleArt(BuildContext context, NgTokens tokens) {
    final item = _c.item;
    final titleStyle = NgKit.text(34, 38, tokens.textPrimary, weight: FontWeight.w700).copyWith(
      letterSpacing: -0.34,
      shadows: const [Shadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 2))],
    );
    final title = Text(
      ngTitleLines(item.displayTitle, titleStyle, NgMovieLayout.titleWidth),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: titleStyle,
    );
    return NgDetailTitle(item: item, ready: _c.loadedFull, text: title, box: NgMovieLayout.logoBox);
  }

  List<String> _facts(BuildContext context) {
    final item = _c.item;
    final s = t.ng.s3c.detail;
    final duration = ngDuration(item.durationMs);
    final pct = ngAudiencePercent(item);
    final genre = (item.genres ?? const []).firstOrNull;
    final left = (item.durationMs ?? 0) - (_c.group.resumeCopy?.item.viewOffsetMs ?? item.viewOffsetMs ?? 0);
    String? ends;
    if (left > 0) {
      final now = NgClock.debugNow?.call() ?? DateTime.now();
      final at = TimeOfDay.fromDateTime(now.add(Duration(milliseconds: left)));
      ends = s.ends(
        time: MaterialLocalizations.of(
          context,
        ).formatTimeOfDay(at, alwaysUse24HourFormat: MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? false),
      );
    }
    return [
      if (item.year != null) '${item.year}',
      if ((item.contentRating ?? '').isNotEmpty) item.contentRating!,
      if (duration.isNotEmpty) duration,
      ?genre,
      if (pct != null) s.audience(pct: pct),
      ...ngScoreFacts(_c.scores),
      ?ends,
    ];
  }

  /// "Last played: 4K · 1h 29m left" (plus a source tag when two copies share a resolution), or "4 copies, best
  /// first"; nothing for a title with one copy.
  Widget? _lastLine(List<NgVersionOption> options, NgVersionOption? start) {
    if (options.length < 2) return null;
    final s = t.ng.s3c.detail;
    final played = start != null && start.progress != null ? start : null;
    final shared = played != null && _sharesResolution(options, played);
    final count = options.length >= 3 && (played == null || _anyShared(options))
        ? s.copiesBestFirst(n: options.length)
        : null;
    if (played == null) return count == null ? null : NgFactsLine([count]);
    final remaining = (played.copy.durationMs ?? 0) - (played.copy.viewOffsetMs ?? 0);
    final tag = shared ? _sourceTag(played.source) : null;
    final word = played.stereo3d ? '3D' : played.quietResolutionWord ?? '';
    return Builder(
      builder: (context) {
        final tokens = NgTokens.of(context);
        final style = NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500, tabular: true);
        return DefaultTextStyle(
          style: style,
          maxLines: 1,
          softWrap: false,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${s.lastPlayed} '),
              if (word.isNotEmpty)
                Text(
                  word,
                  style: style.copyWith(color: tokens.textPrimary, fontWeight: FontWeight.w700),
                ),
              if (tag != null) ...[const SizedBox(width: 5), NgTag(tag), const SizedBox(width: 2)],
              // The dot only separates two things: nothing before the first one (no resolution known).
              if (remaining > 0) ...[
                if (word.isNotEmpty || tag != null) const NgDot(),
                Text(s.timeLeft(time: ngDuration(remaining))),
              ],
              if (count != null) ...[if (word.isNotEmpty || tag != null || remaining > 0) const NgDot(), Text(count)],
            ],
          ),
        );
      },
    );
  }

  static bool _sharesResolution(List<NgVersionOption> options, NgVersionOption o) =>
      !o.stereo3d && options.where((x) => !x.stereo3d && x.resolutionWord == o.resolutionWord).length > 1;

  static bool _anyShared(List<NgVersionOption> options) => options.any((o) => _sharesResolution(options, o));

  static String? _sourceTag(NgSourceKind? kind) => switch (kind) {
    NgSourceKind.remux => 'Remux',
    NgSourceKind.web => 'WEB',
    NgSourceKind.disc => 'Blu-ray',
    null => null,
  };

  Widget _tiles(BuildContext context, Size size, List<NgVersionOption> options, NgVersionOption? start) {
    if (options.isEmpty) {
      _below = _pillsTop + NgMovieLayout.subRow + 22 - NgMovieLayout.castTitleTop;
      // Nothing playable is known yet (or this copy has no media): one plain Play on the item itself.
      return NgPlayTile(
        title: t.ng.s3c.detail.play,
        subtitle: '',
        focusNode: _playNode,
        autofocus: true,
        underlay: ngDetailUnderlay,
        roomy: true,
        primary: true,
        height: NgMovieLayout.mainRow,
        focusScale: ngTileFocusScale(184, NgTokens.of(context).focus.buttonScale, gap: NgMovieLayout.tileGap),
        onPressed: () => widget.actions.playEpisode(context, _c.item),
      );
    }
    final single = options.length == 1;
    final room = size.width - NgMovieLayout.controlLeft - NgMovieLayout.right;
    final labels = [
      for (final o in options)
        () {
          final l = ngTileLabels(
            o,
            single: single,
            resume: o.progress != null,
            sharedResolution: _sharesResolution(options, o),
          );
          // A single resumable copy reads "Resume / 38m left" (S4); its format is in the badges.
          final left = (o.copy.durationMs ?? 0) - (o.copy.viewOffsetMs ?? 0);
          return single && o.progress != null && left > 0
              ? (title: l.title, subtitle: t.ng.s3c.detail.timeLeft(time: ngDuration(left)), tag: l.tag)
              : l;
        }(),
    ];
    final more = (
      title: t.ng.s3c.detail.moreCopies(n: options.length),
      subtitle: t.ng.s3c.detail.moreCopiesSub,
      tag: null,
    );
    // As many tiles as fit at their own widths; when not all do, the last slot becomes "+N more".
    final all = ngPlayTileSizes(labels);
    var count = options.length;
    double used(int n, {bool withMore = false}) {
      var w = 0.0;
      for (var i = 0; i < n; i++) {
        w += all.widths[i] + (i > 0 ? NgMovieLayout.tileGap : 0);
      }
      return withMore ? w + (n > 0 ? NgMovieLayout.tileGap : 0) + 184 : w;
    }

    final overflow = used(count) > room;
    if (overflow) {
      count = options.length - 1;
      while (count > 1 && used(count, withMore: true) > room) {
        count--;
      }
    }
    final shown = options.take(count).toList();
    final sizes = ngPlayTileSizes([...labels.take(count), if (overflow) more]);
    _below = _merged
        ? _tilesTop - NgMovieLayout.tilesTop + (NgMovieLayout.mainRow - NgMovieLayout.subRow) - _pillRowLift
        : _pillsTop + NgMovieLayout.subRow + 22 - NgMovieLayout.castTitleTop;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, o) in shown.indexed) ...[
          if (i > 0) const SizedBox(width: NgMovieLayout.tileGap),
          _tile(context, o, labels: labels[i], autofocus: o.key == start?.key, width: sizes.widths[i]),
        ],
        if (overflow) ...[
          const SizedBox(width: NgMovieLayout.tileGap),
          NgPlayTile(
            title: t.ng.s3c.detail.moreCopies(n: options.length - shown.length),
            subtitle: t.ng.s3c.detail.moreCopiesSub,
            underlay: ngDetailUnderlay,
            roomy: true,
            focusScale: ngTileFocusScale(
              sizes.widths.last,
              NgTokens.of(context).focus.buttonScale,
              gap: NgMovieLayout.tileGap,
            ),
            width: sizes.widths.last,
            height: NgMovieLayout.mainRow,
            onPressed: () => _openCompare(context),
          ),
        ],
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    NgVersionOption o, {
    required ({String title, String subtitle, String? tag}) labels,
    required bool autofocus,
    required double width,
  }) {
    return NgPlayTile(
      key: ValueKey('ng-tile-${o.key}'),
      title: labels.title,
      subtitle: labels.subtitle,
      tag: labels.tag,
      stereo3d: o.stereo3d,
      resume: o.progress,
      focusNode: _nodeFor(o.key),
      autofocus: autofocus,
      underlay: ngDetailUnderlay,
      roomy: true,
      focusScale: ngTileFocusScale(width, NgTokens.of(context).focus.buttonScale, gap: NgMovieLayout.tileGap),
      width: width,
      height: NgMovieLayout.mainRow,
      primary: o.key == (_start()?.key),
      onPressed: () => widget.actions.play(context, o),
    );
  }

  /// The picture and sound badges after the facts: resolution, range and audio of the copy Play starts.
  List<Widget> _badges(NgVersionOption? o) {
    if (o == null) return const [];
    final audio = o.version == null ? null : ngAudioWords(o.version!);
    final range = ngRangeWord(o.format, o.version);
    final quietRange = range?.toUpperCase() == 'SDR' ? null : range;
    final words = [o.stereo3d ? '3D' : o.quietResolutionWord, quietRange, audio];
    return [
      for (final w in words)
        if (w != null && w.isNotEmpty) NgFormatTag(label: w, accent: w == '4K'),
    ];
  }

  Widget _pills(BuildContext context, double height) {
    final s = t.ng.s3c.detail;
    final watched = _c.watched;
    final tokens = NgTokens.of(context);
    final resuming = _start();
    final pills = <Widget>[
      if (_c.trailer != null)
        NgPill(
          label: s.trailer,
          icon: 'trailer',
          underlay: ngDetailUnderlay,
          height: height,
          onPressed: () => widget.actions.playTrailer(context, _c.trailer!),
        ),
      NgPill(
        label: watched ? s.watched : s.markWatched,
        icon: watched ? 'check' : 'eye',
        iconColor: watched ? tokens.watched : null,
        chosen: watched,
        underlay: ngDetailUnderlay,
        height: height,
        onPressed: () => _toggleWatched(context, !watched),
      ),
      if (_c.options.length >= 2)
        NgPill(
          label: s.compare,
          icon: 'layers',
          underlay: ngDetailUnderlay,
          height: height,
          onPressed: () => _openCompare(context),
        ),
      if (resuming != null)
        NgAudioSubsPill(
          item: resuming.copy,
          actions: widget.actions,
          mediaIndex: resuming.mediaIndex,
          underlay: ngDetailUnderlay,
          height: height,
        ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          NgTitleShortcuts(item: _c.item, height: height),
          Builder(
            builder: (pillContext) => NgPill(
              label: s.more,
              icon: 'more',
              underlay: ngDetailUnderlay,
              height: height,
              onPressed: () => widget.actions.showMenu(pillContext),
            ),
          ),
        ],
      ),
    ];
    return NgTitleActionStrip(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, p) in pills.indexed) ...[if (i > 0) const SizedBox(width: ngDetailPillGap), p],
        ],
      ),
    );
  }

  /// The compare sheet's "When I press Play" row: this title's rule across all its copies (best available, always a
  /// resolution or edition, or the last choice). It shows when the copies differ in what a rule could name.
  NgWhenPlay? _whenPlay(BuildContext context) {
    final s = t.ng.s3c.detail;
    final choices = ngPlayRuleChoices(_c.options);
    final own = [
      for (final o in _c.options)
        if (o.copy.globalKey == _c.item.globalKey && !o.stereo3d) o,
    ];
    if (choices.length < 2 && own.length < 2) return null;
    String head(NgVersionOption o) => [?o.resolutionWord, ?o.edition].join(' ');
    String label(NgVersionOption o) {
      final l = ngTileLabels(o, single: false, resume: false, sharedResolution: true);
      return [
        if (head(o).isNotEmpty) [head(o), ?l.tag].join(' '),
        if (l.subtitle.isNotEmpty) l.subtitle,
      ].join(NgCaptions.separator);
    }

    String valueOf(NgPlayRule rule) {
      switch (rule.kind) {
        case NgPlayRuleKind.best:
          return s.bestAvailable;
        case NgPlayRuleKind.always:
          final o = ngOptionForRule(_c.options, rule);
          return o == null ? s.bestAvailable : s.always(title: head(o));
        case NgPlayRuleKind.last:
          final saved = own.where((o) => o.mediaIndex == _savedVersion).firstOrNull;
          return saved == null ? s.rememberLast : s.lastChoice(title: label(saved));
      }
    }

    NgPlayRule current() => _titleRule ?? NgDetailPrefs.playRule();
    return NgWhenPlay(
      value: valueOf(current()),
      onPressed: (sheetContext) async {
        final picked = await showNgChoiceDialog<String>(
          sheetContext,
          title: s.whenPlay,
          current: current().encoded,
          options: [
            (NgPlayRule.best.encoded, s.bestAvailable),
            for (final o in choices) (NgPlayRule.always(ngPlayRuleToken(o)!).encoded, s.always(title: head(o))),
            (NgPlayRule.last.encoded, s.rememberLast),
          ],
        );
        if (picked == null || !mounted) return null;
        final rule = NgPlayRule.decode(picked);
        await widget.actions.setPlayRule(_c.item, rule);
        if (!mounted) return null;
        setState(() => _titleRule = rule);
        return valueOf(rule);
      },
    );
  }

  /// The More panel's subtitle ("2009 · Movie · 3 copies · 1h 29m left") and the entries the pills already offer.
  NgMoreInfo _moreInfo() {
    final s = t.ng.s3c.detail;
    final item = _c.item;
    final copies = _c.group.copies.length;
    final start = _start();
    final remaining = start?.progress == null ? 0 : (start!.copy.durationMs ?? 0) - (start.copy.viewOffsetMs ?? 0);
    return NgMoreInfo(
      subtitle: [
        if (item.year != null) '${item.year}',
        s.kindMovie,
        if (copies > 1) s.copies(n: copies),
        if (remaining > 0) s.timeLeft(time: ngDuration(remaining)),
      ].join(NgCaptions.separator),
      copies: copies,
      versionPicks: ngVersionPicks(_c.options, _start()),
      userRating: item.userRating,
      onPage: {if (_c.trailer != null) 'play_trailer', 'watch', 'unwatch', ...NgTitleShortcuts.onPage},
    );
  }

  Future<void> _toggleWatched(BuildContext context, bool watched) async {
    final copies = [for (final c in _c.group.copies) c.item];
    _c.applyWatched(watched);
    await widget.actions.setWatched(context, copies, watched);
  }

  void _openCompare(BuildContext context) {
    final start = _start();
    unawaited(
      showNgCompareSheet(
        context,
        item: _c.item,
        options: _c.options,
        focusKey: start?.key,
        onPlay: (o) => widget.actions.play(context, o),
        whenPlay: _whenPlay(context),
      ),
    );
  }

  List<Widget> _castAndRelated(BuildContext context, Size size, NgTokens tokens) {
    final s = t.ng.s3c.detail;
    final people = _c.people;
    final related = _c.related;
    return [
      if (people.isNotEmpty) ...[
        Positioned(
          key: const ValueKey('cast-title'),
          left: NgMovieLayout.left,
          top: NgMovieLayout.castTitleTop + _below,
          child: NgRowTitle(s.cast),
        ),
        Positioned(
          key: const ValueKey('cast'),
          left: 0,
          top: NgMovieLayout.castTop + _below,
          width: size.width,
          height: NgPersonTile.photo + 5 + 60 + 8,
          child: Focus(
            focusNode: _castNode,
            skipTraversal: true,
            canRequestFocus: false,
            onFocusChange: (f) => _lowerFocus('cast', f),
            child: NgRowHold(
              child: NgCastRow(
                people: people,
                serverId: _c.item.serverId,
                controller: _castScroll,
                canvasWidth: size.width,
                onOpen: (p) => widget.actions.openPerson(context, _c.item, p),
              ),
            ),
          ),
        ),
      ],
      if (related.isNotEmpty) ...[
        Positioned(
          key: const ValueKey('related-title'),
          left: NgMovieLayout.left,
          top: NgMovieLayout.relatedTitleTop + _below,
          child: NgRowTitle(s.moreLikeThis),
        ),
        Positioned(
          key: const ValueKey('related'),
          left: 0,
          top: NgMovieLayout.relatedTop + _below - 12,
          width: size.width,
          height: tokens.posterSize.height + 46 + 24,
          child: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onFocusChange: (f) => _lowerFocus('related', f),
            child: NgRowHold(
              clipLeft: NgMovieLayout.left - 3,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.only(left: NgMovieLayout.left, right: NgMovieLayout.right, top: 12),
                itemCount: related.length,
                separatorBuilder: (_, _) => SizedBox(width: tokens.cardGap),
                itemBuilder: (context, i) => NgRelatedPoster(
                  item: related[i],
                  index: i,
                  onOpen: () => widget.actions.openItem(context, related[i]),
                ),
              ),
            ),
          ),
        ),
      ],
      if (_hasExtras) ...[
        Positioned(
          key: const ValueKey('extras-title'),
          left: NgMovieLayout.left,
          top: _extrasTitleTop(tokens),
          child: NgRowTitle(t.bonusExtras.title),
        ),
        Positioned(
          key: const ValueKey('extras'),
          left: 0,
          top: _extrasTitleTop(tokens) + 22 - 12,
          width: size.width,
          height: NgEpisodeCard.size.height + 60,
          child: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onFocusChange: (f) => _lowerFocus('extras', f),
            child: NgRowHold(
              clipLeft: NgMovieLayout.left - 3,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.only(left: NgMovieLayout.left, right: NgMovieLayout.right, top: 12),
                itemExtent: NgEpisodeCard.pitch,
                itemCount: widget.extras!.previews.length,
                itemBuilder: (context, i) {
                  final e = widget.extras!.previews[i];
                  return Align(
                    alignment: Alignment.topLeft,
                    child: NgEpisodeCard(
                      key: ValueKey('ng-extra-${e.id}'),
                      episode: e,
                      peek: false,
                      onPressed: () => widget.extras!.play(context, e),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    ];
  }
}

/// The cast row: round photos on a 108 pitch from x 48. A person whose text column would pass the safe line on
/// the right still shows photo and name as one tile; the whole row fades out at the right edge.
class NgCastRow extends StatefulWidget {
  const NgCastRow({
    super.key,
    required this.people,
    required this.serverId,
    required this.controller,
    required this.canvasWidth,
    required this.onOpen,
  });

  final List<NgPerson> people;
  final String? serverId;
  final ScrollController controller;
  final double canvasWidth;
  final ValueChanged<NgPerson> onOpen;

  @override
  State<NgCastRow> createState() => _NgCastRowState();
}

class _NgCastRowState extends State<NgCastRow> {
  @override
  Widget build(BuildContext context) {
    final base = NgTokens.of(context).base;
    // The right edge fades out from 90% to 100% of the width, so a clipped last avatar never reads as nameless: a
    // page-coloured gradient strip over the row (the cast row sits on the full page tone), no ShaderMask layer and
    // no rebuild per scroll tick.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ListView.builder(
          controller: widget.controller,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: const EdgeInsets.only(left: NgMovieLayout.left, right: NgMovieLayout.right),
          itemExtent: NgPersonTile.pitch,
          itemCount: widget.people.length,
          itemBuilder: (context, i) {
            final p = widget.people[i];
            return Align(
              alignment: Alignment.topLeft,
              child: NgPersonTile(
                key: ValueKey('ng-person-$i'),
                person: p,
                serverId: widget.serverId,
                onPressed: p.id == null ? null : () => widget.onOpen(p),
              ),
            );
          },
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: widget.canvasWidth * 0.1,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(colors: [base.withValues(alpha: 0), base])),
            ),
          ),
        ),
      ],
    );
  }
}
