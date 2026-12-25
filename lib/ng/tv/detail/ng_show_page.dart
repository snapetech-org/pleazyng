import 'ng_title_shortcuts.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../core/detail/ng_detail_controller.dart';
import '../../core/detail/ng_extras.dart';
import '../../core/media/ng_format.dart';
import '../home/ng_captions.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../onboarding/ng_onb_page.dart';
import '../theme/ng_tokens.dart';
import 'ng_detail_actions.dart';
import 'ng_detail_backdrop.dart';
import 'ng_detail_parts.dart';
import 'ng_detail_title.dart';
import 'ng_first_focus.dart';
import 'ng_synopsis.dart';
import '../kit/ng_row_hold.dart';
import 'ng_detail_scrim.dart';
import 'ng_more_panel.dart';
import 'ng_movie_page.dart';
import 'ng_season_page.dart';
import 'ng_season_picker.dart';
import 'ng_tracks_line.dart';
import '../widgets/ng_surfaces.dart' show NgFormatTag;

/// Board positions of the show page (S2 show, 960 x 540 dp) from the left and top.
abstract final class NgShowLayout {
  static const double synopsisWidth = 500;
  static const double tileTop = 182;
  static const double tabsLeft = NgMovieLayout.left - 6;
  static const double tabsTop = 272;
  static const double factsTop = 302;
  static const double episodesTop = 312;

  /// The main row's capsules are 64 px (40 dp) at 1920.
  static const double mainRow = NgMovieLayout.mainRow;

  /// The rows under the strip sit 36 px (22 dp) under its text; an episode in focus first makes room for its title
  /// (two lines) and the two-line plot that open under the card.
  static const double belowStrip = 12;

  /// The gap between the Play row and the pills row under it.
  static const double rowGap = 6;
  static const double stripRest = 8 + 33 + 4 + 32;
  static const double stripFocused = stripRest;
  static const double descriptionTop = 458;

  /// The synopsis takes up to three lines; the buttons sit this far under it (Nick 12-12: 14 dp more than the 4 the
  /// board had, so the row does not crowd the text).
  static const int synopsisLines = 3;
  static const double synopsisToTiles = 18;

  /// The season divider in the episode strip: a hairline and the season's name.
  static const double dividerWidth = 84;
  static const double descriptionWidth = 600;

  /// The cast row sits on the bottom edge (its photos end 16 above it); the S2 board's 540 high canvas has no
  /// room for it, the 675 high TV canvas does.
  static const double castFromBottom = 107;
  static const double castTitleFromBottom = 135;
  static const double castMinHeight = 640;

  /// While another row follows the cast row, the cast row could sit this much higher so the next row's title peeks
  /// in at the bottom edge. R4: no half-clipped title; the next row is simply below the edge and the page scrolls to
  /// it, so the description keeps 20+ dp clear of the Cast & crew title.
  static const double nextRowPeek = 0;
}

/// The NG show page (S2 show): the backdrop as on a movie (with the show's lower tone), logo, facts with the best
/// quality tags, a two-line synopsis; one Play tile for the next episode with Trailer, Watchlist and More; season
/// tabs with their episode counts; the season's episodes as 176 x 99 cards (the next one first at the content
/// edge, the one before it peeking at .55); the focused (or next) episode's description under the row.
class NgShowPage extends StatefulWidget {
  const NgShowPage({super.key, required this.controller, required this.actions, this.extras});

  final NgDetailController controller;
  final NgDetailActions actions;

  /// The title's bonus extras (a row under Cast, and See all extras in the More panel), when it has any.
  final NgExtras? extras;

  @override
  State<NgShowPage> createState() => _NgShowPageState();
}

class _NgShowPageState extends State<NgShowPage> {
  final FocusNode _playNode = FocusNode(debugLabel: 'ng-show-play');
  final Map<String, FocusNode> _tabNodes = {};
  final FocusNode _seasonPillNode = FocusNode(debugLabel: 'ng-show-season-pill');
  final FocusNode _synopsisNode = FocusNode(debugLabel: 'ng-show-synopsis');

  /// How far the synopsis (up to three lines, and the room under it) pushes the rows below it down from the S2 board.
  double _dy = 0;
  late final NgDetailScrimController _scrim = NgDetailScrimController(primary: () => _playNode);
  ScrollController? _episodes;
  final _episodeEntry = FocusNode(debugLabel: 'ng-episode-entry');
  FocusNode? _lastEpisodeFocus;
  final ScrollController _castScroll = ScrollController();
  String? _episodesFor;

  /// The season of the strip card that has focus (the strip runs on into the next season): the season picker shows
  /// it while focus is in the strip; null otherwise.
  int? _stripSeason;

  /// Cast or Extras holds focus: the page moves up so the Extras row shows above the safe line.
  final Set<String> _lowerRows = {};

  bool get _lowerFocused => _lowerRows.isNotEmpty;

  void _lowerFocus(String row, bool focused) =>
      mounted ? setState(() => focused ? _lowerRows.add(row) : _lowerRows.remove(row)) : null;

  NgDetailController get _c => widget.controller;

  bool get _hasExtras => widget.extras?.previews.isNotEmpty ?? false;

  bool get _hasRelated => _c.related.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    widget.extras?.addListener(_changed);
  }

  @override
  void didUpdateWidget(NgShowPage old) {
    super.didUpdateWidget(old);
    if (old.extras == widget.extras) return;
    old.extras?.removeListener(_changed);
    widget.extras?.addListener(_changed);
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    widget.extras?.removeListener(_changed);
    _playNode.dispose();
    _episodeEntry.dispose();
    _seasonPillNode.dispose();
    _synopsisNode.dispose();
    _scrim.dispose();
    for (final n in _tabNodes.values) {
      n.dispose();
    }
    _episodes?.dispose();
    _castScroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  FocusNode _tabNode(String key) => _tabNodes.putIfAbsent(key, () => FocusNode(debugLabel: 'season $key'));

  /// The episode list of the current season scrolls so the next episode (or the first unwatched) is first in view.
  ScrollController _episodeScroll(MediaItem season, List<MediaItem> eps) {
    // One controller per season: the next season's episodes arriving later must not move the strip.
    final key = season.globalKey;
    if (_episodesFor == key && _episodes != null) return _episodes!;
    _episodes?.dispose();
    _episodesFor = key;
    _lastEpisodeFocus = null;
    final start = _startIndex(eps);
    _episodes = ScrollController(initialScrollOffset: start * NgEpisodeCard.pitch);
    return _episodes!;
  }

  int _startIndex(List<MediaItem> eps) {
    final next = _c.nextEpisode;
    var i = next == null ? -1 : eps.indexWhere((e) => e.globalKey == next.globalKey);
    if (i < 0) i = eps.indexWhere((e) => !e.isWatched);
    return math.max(0, i);
  }

  @override
  Widget build(BuildContext context) {
    // The Play tile is the first stop whichever way the page was opened (the synopsis above it is a stop too).
    return NgFirstFocus(primary: () => _playNode, child: _page(context));
  }

  Widget _page(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final tokens = NgTokens.of(context);
        final lines = NgSynopsis.linesOf(
          _c.item.summary ?? '',
          NgKit.text(12.5, 18, tokens.textBody),
          NgShowLayout.synopsisWidth,
          NgShowLayout.synopsisLines,
        );
        _dy =
            (math.max(2, lines) - 2) * 18 +
            (NgShowLayout.synopsisToTiles - (NgShowLayout.tileTop - NgMovieLayout.synopsisTop - 36));
        return widget.actions.decorate(
          context,
          _c.item,
          _scrim.wrap(
            ColoredBox(
              color: tokens.base,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned.fill(
                    child: NgDetailBackdrop(item: _c.item, size: size, tone: NgDetailTone.show),
                  ),
                  Positioned.fill(child: NgDetailScrimLayer(controller: _scrim)),
                  AnimatedPositioned(
                    duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 260),
                    curve: NgKit.ease,
                    left: 0,
                    top: _lowerFocused ? -_lowerShift(size, tokens) : 0,
                    width: size.width,
                    height: size.height + _maxLowerShift(size, tokens) + 40,
                    child: Stack(clipBehavior: Clip.none, children: _content(context, size, tokens)),
                  ),
                  NgDetailTopFade(controller: _scrim),
                  const Positioned(right: NgMovieLayout.right, top: 27, child: NgClock()),
                ],
              ),
            ),
          ),
          onPlayTrailer: _c.trailer == null ? null : () => widget.actions.playTrailer(context, _c.trailer!),
          more: _moreInfo(),
          extras: widget.extras,
          streamItem: _c.nextEpisode,
        );
      },
    );
  }

  bool _castShown(Size size) => _c.people.isNotEmpty && size.height >= NgShowLayout.castMinHeight;

  /// Extras and More like this only where the canvas has the room the cast row has (the 675 dp TV canvas).
  bool _extrasShown(Size size) => _hasExtras && size.height >= NgShowLayout.castMinHeight;

  bool _relatedShown(Size size) => _hasRelated && size.height >= NgShowLayout.castMinHeight;

  /// The rows under the episodes run Cast, Extras, More like this; the first present one sits on the bottom edge.
  /// While another row follows the cast row, the cast row is lifted [NgShowLayout.nextRowPeek] so the next title
  /// shows.
  double _castTitleTop(Size size) {
    final season = _c.season;
    final eps = season == null ? null : _c.episodesOf(season);
    if (eps == null || eps.isEmpty) {
      return size.height -
          NgShowLayout.castTitleFromBottom -
          (_extrasShown(size) || _relatedShown(size) ? NgShowLayout.nextRowPeek : 0);
    }
    // Right under the episode strip (36 px), not on the bottom edge: no dead space, and the room for the plot is
    // only made while an episode holds focus.
    return NgShowLayout.episodesTop +
        _dy +
        NgEpisodeCard.size.height +
        (_episodeFocused ? NgShowLayout.stripFocused : NgShowLayout.stripRest) +
        NgShowLayout.belowStrip;
  }

  bool _episodeFocused = false;

  /// The first row after the cast row: 12 under the cast row (the page moves up to show it), or in the cast row's
  /// place when there is no cast.
  double _afterCastTop(Size size) => _castShown(size)
      // The next row stays below the bottom edge at rest (R4: no half-clipped title), whatever the cast row's place.
      ? math.max(_castTitleTop(size), size.height - NgShowLayout.castTitleFromBottom) +
            (NgShowLayout.castTitleFromBottom - NgShowLayout.castFromBottom) +
            NgPersonTile.photo +
            5 +
            30 +
            8 +
            12
      : size.height - NgShowLayout.castTitleFromBottom;

  double _extrasTitleTop(Size size) => _afterCastTop(size);

  double _relatedTitleTop(Size size, NgTokens tokens) =>
      _extrasShown(size) ? _extrasTitleTop(size) + 22 + NgEpisodeCard.size.height + 54 + 12 : _afterCastTop(size);

  /// How far the page moves up while a row under the episodes has focus: enough for the last row to show above
  /// the safe line.
  double _lowerShift(Size size, NgTokens tokens) {
    var shift = 0.0;
    for (final row in _lowerRows) {
      shift = math.max(shift, _rowShift(row, size, tokens));
    }
    return shift;
  }

  /// Where a lower row's title rests while the row holds focus: the middle of the page (Nick 12-12), the same for
  /// every row down to the last.
  static double restY(Size size) => size.height * 0.44;

  double _rowTitleTop(String row, Size size, NgTokens tokens) => switch (row) {
    'cast' => _castTitleTop(size),
    'extras' => _extrasTitleTop(size),
    _ => _relatedTitleTop(size, tokens),
  };

  double _rowShift(String row, Size size, NgTokens tokens) =>
      math.max(0, _rowTitleTop(row, size, tokens) - restY(size));

  /// The most the page ever moves (the last row's): the room under the content so that row can rest in the middle.
  double _maxLowerShift(Size size, NgTokens tokens) => [
    if (_castShown(size)) _rowShift('cast', size, tokens),
    if (_extrasShown(size)) _rowShift('extras', size, tokens),
    if (_relatedShown(size)) _rowShift('related', size, tokens),
  ].fold(0.0, math.max);

  List<Widget> _content(BuildContext context, Size size, NgTokens tokens) {
    final item = _c.item;
    final season = _c.season;
    final eps = season == null ? null : _c.episodesOf(season);
    return [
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
            _facts(),
            badges: {if ((item.contentRating ?? '').isNotEmpty) _yearRange(item) != null ? 1 : 0},
            trailing: [for (final b in _badges(eps)) NgFormatTag(label: b, accent: b == '4K')],
          ),
        ),
      ),
      Positioned(
        key: const ValueKey('actions'),
        right: NgMovieLayout.right,
        left: NgMovieLayout.controlLeft,
        top: NgShowLayout.tileTop + _dy,
        // Down from any action lands on the chosen season's tab (or the season pill), not on whichever tab happens
        // to lie under the action: a tab in focus becomes the chosen season.
        child: _scrim.markAction(
          'actions',
          Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.arrowDown) {
                return KeyEventResult.ignored;
              }
              final season = _c.season;
              if (season == null || _c.seasons.isEmpty) return KeyEventResult.ignored;
              // From the Play row, Down reaches the pills row under it first (default traversal).
              final at = FocusManager.instance.primaryFocus;
              if (at != null && _playNode.context != null && at.rect.top < _playNode.rect.bottom - 1) {
                return KeyEventResult.ignored;
              }
              final target = NgSeasonSwitcher.picker(_c.seasons) ? _seasonPillNode : _tabNodes[season.globalKey];
              if (target == null || !target.canRequestFocus) return KeyEventResult.ignored;
              target.requestFocus();
              return KeyEventResult.handled;
            },
            child: _actions(context),
          ),
        ),
      ),
      if (_c.seasons.isNotEmpty && !NgSeasonSwitcher.picker(_c.seasons))
        Positioned(
          key: const ValueKey('tabs-line'),
          left: NgMovieLayout.left,
          right: NgMovieLayout.right,
          top: NgShowLayout.tabsTop + _dy + 31,
          height: 1,
          child: const ColoredBox(color: Color(0x14FFFFFF)),
        ),
      if (_c.seasons.isNotEmpty)
        Positioned(
          key: const ValueKey('tabs'),
          left: NgShowLayout.tabsLeft,
          top: NgShowLayout.tabsTop + _dy,
          right: 300,
          child: _scrim.markAction(
            'tabs',
            Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (node, event) {
                if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.arrowDown) {
                  return KeyEventResult.ignored;
                }
                // Near the end the scroll offset clamps, so the closest card can be several episodes early.
                final previous = _lastEpisodeFocus;
                final target = previous != null && previous.context?.mounted == true ? previous : _episodeEntry;
                if (target.context?.mounted != true || !target.canRequestFocus) return KeyEventResult.ignored;
                target.requestFocus();
                return KeyEventResult.handled;
              },
              child: _tabs(tokens, season == null || eps == null || eps.isEmpty ? null : _seasonFacts(eps)),
            ),
          ),
        ),
      if (season != null && eps != null && eps.isNotEmpty) ...[
        Positioned(
          key: const ValueKey('episodes'),
          left: 0,
          top: NgShowLayout.episodesTop + _dy - 12,
          width: size.width,
          height: NgEpisodeCard.size.height + 54 + 24,
          child: _scrim.markAction('episodes', _episodeRow(context, season, eps, size)),
        ),
      ],
      if (_castShown(size)) ...[
        AnimatedPositioned(
          duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 260),
          curve: NgKit.ease,
          key: const ValueKey('cast-title'),
          left: NgMovieLayout.left,
          top: _castTitleTop(size),
          child: NgRowTitle(t.ng.s3c.detail.cast),
        ),
        AnimatedPositioned(
          duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 260),
          curve: NgKit.ease,
          key: const ValueKey('cast'),
          left: 0,
          top: _castTitleTop(size) + (NgShowLayout.castTitleFromBottom - NgShowLayout.castFromBottom),
          width: size.width,
          height: NgPersonTile.photo + 5 + 30 + 8,
          child: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onFocusChange: (f) => _lowerFocus('cast', f),
            child: NgRowHold(
              child: NgCastRow(
                people: _c.people,
                serverId: _c.item.serverId,
                controller: _castScroll,
                canvasWidth: size.width,
                onOpen: (p) => widget.actions.openPerson(context, _c.item, p),
              ),
            ),
          ),
        ),
      ],
      if (_extrasShown(size)) ...[
        AnimatedPositioned(
          duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 260),
          curve: NgKit.ease,
          key: const ValueKey('extras-title'),
          left: NgMovieLayout.left,
          top: _extrasTitleTop(size),
          child: NgRowTitle(t.bonusExtras.title),
        ),
        AnimatedPositioned(
          duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 260),
          curve: NgKit.ease,
          key: const ValueKey('extras'),
          left: 0,
          top: _extrasTitleTop(size) + 22 - 12,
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
      if (_relatedShown(size)) ...[
        AnimatedPositioned(
          duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 260),
          curve: NgKit.ease,
          key: const ValueKey('related-title'),
          left: NgMovieLayout.left,
          top: _relatedTitleTop(size, tokens),
          child: NgRowTitle(t.ng.s3c.detail.moreLikeThis),
        ),
        AnimatedPositioned(
          duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 260),
          curve: NgKit.ease,
          key: const ValueKey('related'),
          left: 0,
          top: _relatedTitleTop(size, tokens) + 38 - 12 /* R12 G8: 8 dp more room for the focus ring under the title */,
          width: size.width,
          height: tokens.posterSize.height + 46 + 24 + 8,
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
                itemCount: _c.related.length,
                separatorBuilder: (_, _) => SizedBox(width: tokens.cardGap),
                itemBuilder: (context, i) => NgRelatedPoster(
                  item: _c.related[i],
                  index: i,
                  onOpen: () => widget.actions.openItem(context, _c.related[i]),
                ),
              ),
            ),
          ),
        ),
      ],
      // Last, so its open panel covers whatever lies under it.
      if ((item.summary ?? '').isNotEmpty)
        Positioned(
          key: const ValueKey('synopsis'),
          left: NgMovieLayout.left,
          top: NgMovieLayout.synopsisTop,
          width: NgShowLayout.synopsisWidth,
          // Part of the action area: focus here keeps the backdrop bright, not dimmed as under the lower rows.
          child: _scrim.markAction(
            'synopsis',
            NgSynopsis(
              text: item.summary!,
              width: NgShowLayout.synopsisWidth,
              maxLines: NgShowLayout.synopsisLines,
              style: NgKit.text(12.5, 18, tokens.textBody),
              focusNode: _synopsisNode,
            ),
          ),
        ),
    ];
  }

  Widget _titleArt(BuildContext context, NgTokens tokens) {
    final item = _c.item;
    final titleStyle = NgKit.text(34, 38, tokens.textPrimary, weight: FontWeight.w700).copyWith(letterSpacing: -0.34);
    final title = Text(
      ngTitleLines(item.displayTitle, titleStyle, NgMovieLayout.titleWidth),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: titleStyle,
    );
    return NgDetailTitle(item: item, ready: _c.loadedFull, text: title, box: NgMovieLayout.logoBox);
  }

  /// The More panel's subtitle ("2020–2023 · Show · 4 seasons") and the entries the pills already offer.
  NgMoreInfo _moreInfo() {
    final s = t.ng.s3c.detail;
    final item = _c.item;
    final seasons = _c.seasons.where((x) => (x.index ?? 1) > 0).length;
    return NgMoreInfo(
      subtitle: [
        ?_yearRange(item),
        s.kindShow,
        if (seasons > 0) seasons == 1 ? s.oneSeason : s.seasons(n: seasons),
      ].join(NgCaptions.separator),
      userRating: item.userRating,
      onPage: {if (_c.trailer != null) 'play_trailer', ...NgTitleShortcuts.onPage},
    );
  }

  List<String> _facts() {
    final item = _c.item;
    final s = t.ng.s3c.detail;
    final seasons = _c.seasons.where((x) => (x.index ?? 1) > 0).length;
    final years = _yearRange(item);
    final pct = ngAudiencePercent(item);
    return [
      ?years,
      if ((item.contentRating ?? '').isNotEmpty) item.contentRating!,
      if (seasons > 0) seasons == 1 ? s.oneSeason : s.seasons(n: seasons),
      ?(item.genres ?? const []).firstOrNull,
      if (pct != null) s.audience(pct: pct),
      ...ngScoreFacts(_c.scores),
    ];
  }

  /// "2020 to 2023" when the newest episode aired in another year, else the first year.
  String? _yearRange(MediaItem show) {
    final from = show.year;
    if (from == null) return null;
    final last = math.max(from, _c.lastAiredYear ?? from);
    return last > from ? t.ng.s3c.detail.yearRange(from: '$from', to: '$last') : '$from';
  }

  /// How many characters of the Play tile's second line fit in its 320 dp (a 13 dp line).
  static const int _playSubtitleChars = 36;

  static String _fitTitle(String title, int room) =>
      title.length <= room ? title : '${title.substring(0, math.max(1, room - 1)).trimRight()}…';

  /// "3 watched · E4 to E6 in 4K": how much of the season is watched, and which episodes are in the best quality
  /// when only some are.
  String _seasonFacts(List<MediaItem> eps) {
    final s = t.ng.s3c.detail;
    final watched = eps.where((e) => e.isWatched).length;
    final facts = <String>[if (watched > 0) s.watchedCount(n: watched)];
    final resolutions = [for (final e in eps) NgTitleFormat.of(e).resolution];
    final best = resolutions.whereType<NgResolution>().fold<NgResolution?>(
      null,
      (b, r) => b == null || r.index < b.index ? r : b,
    );
    if (best != null) {
      final inBest = [
        for (var i = 0; i < eps.length; i++)
          if (resolutions[i] == best) eps[i].index ?? i + 1,
      ];
      if (best != NgResolution.fullHd && inBest.isNotEmpty && inBest.length < eps.length) {
        final res = ngResolutionWord(best);
        facts.add(
          inBest.length == 1
              ? s.episodeIn(e: inBest.first, res: res)
              : s.episodesIn(from: inBest.first, to: inBest.last, res: res),
        );
      }
    }
    return facts.join(NgCaptions.separator);
  }

  /// The best picture and sound among the loaded episodes ("4K", "Dolby Vision", "Atmos").
  List<String> _badges(List<MediaItem>? eps) {
    NgCopyFormat? best;
    for (final e in eps ?? const <MediaItem>[]) {
      for (final v in e.mediaVersions ?? const []) {
        final f = NgCopyFormat.of(v, libraryTitle: e.libraryTitle);
        if (best == null || (f.resolution?.index ?? 99) < (best.resolution?.index ?? 99)) best = f;
      }
    }
    final b = best;
    if (b == null || b.resolution == null) return const [];
    return [
      ?ngQuietResolutionWord(b.resolution!),
      if (b.dynamicRange == NgDynamicRange.dolbyVision)
        'Dolby Vision'
      else if (b.dynamicRange == NgDynamicRange.hdr)
        'HDR10',
      if (b.atmos) 'Atmos' else if (b.dtsX) 'DTS:X',
    ];
  }

  Widget _actions(BuildContext context) {
    final s = t.ng.s3c.detail;
    final next = _c.nextEpisode;
    final String title;
    final String subtitle;
    if (next == null) {
      title = s.play;
      subtitle = '';
    } else {
      final resume = (next.viewOffsetMs ?? 0) > 0 && !next.isWatched;
      final sn = next.parentIndex ?? 1;
      final en = next.index ?? 1;
      // With progress the primary picks up where the viewer left off: Resume for an episode in progress, Next for
      // the one after the last watched; Play only for a show not started.
      final started =
          resume ||
          (_c.item.viewedLeafCount ?? 0) > 0 ||
          _c.seasons.any((x) => (x.viewedLeafCount ?? 0) > 0) ||
          (_c.season == null ? false : (_c.episodesOf(_c.season!) ?? const []).any((e) => e.isWatched));
      title = resume
          ? s.resumeEpisode(s: sn, e: en)
          : started
          ? s.nextEpisode(s: sn, e: en)
          : s.playEpisode(s: sn, e: en);
      final f = NgTitleFormat.of(next);
      // A long episode name is cut, never the quality that follows it.
      // 1080p stays silent (Nick: only 4K, HD below 1080p, SD and 3D are named).
      final quality = f.resolution == null || f.resolution == NgResolution.fullHd
          ? ''
          : ngResolutionWord(f.resolution!);
      final left = resume ? NgCaptions.remainingMs(next) : null;
      final leftText = left == null ? '' : t.ng.timeLeft(time: ngDuration(left));
      final room =
          _playSubtitleChars -
          (quality.isEmpty ? 0 : NgCaptions.separator.length + quality.length) -
          (leftText.isEmpty ? 0 : NgCaptions.separator.length + leftText.length);
      subtitle = [
        leftText,
        _fitTitle(next.title ?? '', math.max(8, room)),
        quality,
      ].where((x) => x.isNotEmpty).join(NgCaptions.separator);
    }
    final progress = next == null ? null : NgCaptions.progress(next);
    // As wide as "Play S2 E4" and the episode name need, up to 320 (no sound format to protect here).
    final width = ngPlayTileSizes([(title: title, subtitle: subtitle, tag: null)], maxWidth: 320).widths.first;
    // Two rows always (owner 12-12, as with several versions on a movie): the Play tile (and Start over) above
    // the quiet pills.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NgRowHold(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              NgPlayTile(
                title: title,
                subtitle: subtitle,
                width: width,
                height: NgShowLayout.mainRow,
                primary: true,
                roomy: true,
                resume: progress,
                focusNode: _playNode,
                autofocus: true,
                underlay: ngDetailUnderlay,
                onPressed: next == null ? null : () => widget.actions.playEpisode(context, next),
              ),
              if (next != null && (next.viewOffsetMs ?? 0) > 0 && !next.isWatched) ...[
                const SizedBox(width: 12),
                NgPill(
                  label: s.startOver,
                  icon: 'restart',
                  underlay: ngDetailUnderlay,
                  height: NgShowLayout.mainRow,
                  onPressed: () => widget.actions.playFromStart(context, next),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: NgShowLayout.rowGap),
        NgRowHold(
          child: NgTitleActionStrip(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_c.trailer != null) ...[
                  NgPill(
                    label: s.trailer,
                    icon: 'trailer',
                    underlay: ngDetailUnderlay,
                    height: NgShowLayout.mainRow,
                    onPressed: () => widget.actions.playTrailer(context, _c.trailer!),
                  ),
                  const SizedBox(width: ngDetailPillGap),
                ],
                if (next != null) ...[
                  NgAudioSubsPill(
                    item: next,
                    actions: widget.actions,
                    underlay: ngDetailUnderlay,
                    height: NgShowLayout.mainRow,
                  ),
                  const SizedBox(width: ngDetailPillGap),
                ],
                NgTitleShortcuts(item: _c.item, height: NgShowLayout.mainRow),
                Builder(
                  builder: (pillContext) => NgPill(
                    label: s.more,
                    icon: 'more',
                    underlay: ngDetailUnderlay,
                    height: NgShowLayout.mainRow,
                    onPressed: () => widget.actions.showMenu(pillContext),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The season tabs (or the Season pill when there are many); the season facts follow them on the same line, over
  /// the flat part of the page.
  Widget _tabs(NgTokens tokens, String? facts) {
    return NgRowHold(
      child: NgSeasonSwitcher(
        seasons: _c.seasons,
        selected: _c.seasonIndex,
        labelIndex: _stripSeason,
        tabNode: (season) => _tabNode(season.globalKey),
        pillNode: _seasonPillNode,
        onSelected: _c.selectSeason,
        onOpen: () => unawaited(widget.actions.openSeason(context, _c)),
        trailing: [
          if (facts != null && facts.isNotEmpty) ...[
            const SizedBox(width: 28),
            Text(
              facts,
              key: const ValueKey('facts'),
              maxLines: 1,
              softWrap: false,
              style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w500, tabular: true),
            ),
          ],
        ],
      ),
    );
  }

  /// What the strip lists: the chosen season's episodes, then (once they are in) a divider named for the next season
  /// and its episodes, so the strip runs on past the end of the season.
  List<_Slot> _slots(MediaItem season, List<MediaItem> eps) {
    final out = <_Slot>[for (final e in eps) _Slot.episode(e, season)];
    final following = _c.nextSeason;
    final more = following == null ? null : _c.episodesOf(following);
    if (following != null && more != null && more.isNotEmpty) {
      final i = _c.seasons.indexOf(following);
      out.add(_Slot.divider(following, ngSeasonLabel(following, i < 0 ? 0 : i)));
      out.addAll([for (final e in more) _Slot.episode(e, following)]);
    }
    return out;
  }

  /// How many slots start left of the page's edge with the strip scrolled to [offset] (they show dimmed).
  static int _passedSlots(List<_Slot> slots, double offset) {
    var x = 0.0;
    for (var i = 0; i < slots.length; i++) {
      if (x >= offset - 1) return i;
      x += slots[i].label == null ? NgEpisodeCard.pitch : NgShowLayout.dividerWidth;
    }
    return slots.length;
  }

  Widget _episodeRow(BuildContext context, MediaItem season, List<MediaItem> eps, Size size) {
    final scroll = _episodeScroll(season, eps);
    final slots = _slots(season, eps);
    final entry = _startIndex(eps);
    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onFocusChange: (f) {
        if (!mounted) return;
        // Leaving the strip: the season selector shows the chosen season again.
        if (f != _episodeFocused || (!f && _stripSeason != null)) {
          setState(() {
            _episodeFocused = f;
            if (!f) _stripSeason = null;
          });
        }
      },
      onKeyEvent: (node, event) {
        // Up from the row goes to the chosen season's tab, wherever the focused card is.
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.arrowUp) {
          final tab = NgSeasonSwitcher.picker(_c.seasons) ? _seasonPillNode : _tabNodes[season.globalKey];
          if (tab != null) {
            tab.requestFocus();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: NgRowHold(
        clipLeft: NgMovieLayout.left - 3,
        child: _StripEdge(
          scroll: scroll,
          passedAt: (offset) => _passedSlots(slots, offset),
          builder: (context, passed) {
            return ListView.builder(
              // A new season is a new strip: it opens at its own first unwatched episode, not at the old offset.
              key: ValueKey('ng-strip-${season.globalKey}'),
              controller: scroll,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.only(left: NgMovieLayout.left, right: NgMovieLayout.right, top: 12),
              itemExtentBuilder: (i, _) => slots[i].label == null ? NgEpisodeCard.pitch : NgShowLayout.dividerWidth,
              itemCount: slots.length,
              itemBuilder: (context, i) {
                final slot = slots[i];
                if (slot.label != null) {
                  return Align(
                    alignment: Alignment.topLeft,
                    child: _SeasonDivider(key: ValueKey('ng-divider-${slot.season.globalKey}'), label: slot.label!),
                  );
                }
                final e = slot.episode!;
                final owner = slot.season;
                return Align(
                  alignment: Alignment.topLeft,
                  child: Opacity(
                    opacity: i < passed ? .55 : 1,
                    child: widget.actions.decorate(
                      context,
                      e,
                      Builder(
                        builder: (cardContext) => Focus(
                          canRequestFocus: false,
                          skipTraversal: true,
                          // The season selector follows the card that has focus (the strip runs on into the next
                          // season).
                          onFocusChange: (f) {
                            if (!f || !mounted) return;
                            final at = _c.seasons.indexWhere((s) => s.globalKey == owner.globalKey);
                            if (at >= 0 && at != _stripSeason) setState(() => _stripSeason = at);
                          },
                          child: NgEpisodeCard(
                            key: ValueKey('ng-episode-${e.globalKey}'),
                            focusNode: i == entry ? _episodeEntry : null,
                            onFocused: () => _lastEpisodeFocus = FocusManager.instance.primaryFocus,
                            episode: e,
                            peek: i < passed,
                            // OK plays it (resuming when it is partly watched); hold OK or MENU opens the menu,
                            // whose Episode details entry opens the episode's page.
                            onPressed: () => widget.actions.playEpisode(context, e),
                            onMenu: () => widget.actions.showMenu(cardContext),
                          ),
                        ),
                      ),
                      more: NgMoreInfo(
                        subtitle: [
                          _c.item.displayTitle,
                          NgSeasonStrings.shortEpisode(e.parentIndex ?? owner.index ?? 1, e.index ?? i + 1),
                        ].join(NgCaptions.separator),
                        userRating: e.userRating,
                        onEpisodeDetails: () => unawaited(widget.actions.openEpisode(context, e)),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Rebuilds the episode strip when a card passes the page's left edge, not for every frame of a scroll.
class _StripEdge extends StatefulWidget {
  const _StripEdge({required this.scroll, required this.passedAt, required this.builder});

  final ScrollController scroll;
  final int Function(double offset) passedAt;
  final Widget Function(BuildContext context, int passed) builder;

  @override
  State<_StripEdge> createState() => _StripEdgeState();
}

class _StripEdgeState extends State<_StripEdge> {
  int _passed = 0;

  int get _now => widget.passedAt(widget.scroll.hasClients ? widget.scroll.offset : widget.scroll.initialScrollOffset);

  void _onScroll() {
    if (_now != _passed) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(_StripEdge old) {
    super.didUpdateWidget(old);
    if (old.scroll == widget.scroll) return;
    old.scroll.removeListener(_onScroll);
    widget.scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _passed = _now);
}

/// One place in the episode strip: an episode, or the divider that names the season that follows.
class _Slot {
  const _Slot.episode(MediaItem this.episode, this.season) : label = null;
  const _Slot.divider(this.season, String this.label) : episode = null;

  final MediaItem? episode;
  final MediaItem season;
  final String? label;
}

/// A hairline with the next season's name, between the last episode of one season and the first of the next.
class _SeasonDivider extends StatelessWidget {
  const _SeasonDivider({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return SizedBox(
      width: NgShowLayout.dividerWidth,
      height: NgEpisodeCard.size.height,
      child: Stack(
        children: [
          const Positioned(left: 10, top: 0, bottom: 0, width: 1, child: ColoredBox(color: Color(0x2EFFFFFF))),
          Positioned(
            left: 20,
            top: 0,
            width: NgShowLayout.dividerWidth - 24,
            child: Text(
              label,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
