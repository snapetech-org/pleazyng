import '../../../services/settings_service.dart';
import '../../../widgets/watched_indicator.dart';
import '../detail/ng_detail_parts.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../widgets/app_icon.dart';

import '../../../focus/dpad_navigator.dart';
import '../../../i18n/strings.g.dart';
import '../../../media/ids.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../utils/media_navigation_helper.dart' show MediaDetailLinkTarget;
import '../../../utils/media_image_helper.dart';
import '../../../utils/provider_extensions.dart';
import '../../../widgets/optimized_media_image.dart';
import '../../core/home/home_row.dart';
import '../../core/media/ng_format.dart';
import '../../core/prefs/ng_prefs.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_target.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';
import '../widgets/ng_edge_gate.dart';
import '../parts/ng_fit_lines.dart';
import '../widgets/ng_text_fit.dart';
import 'ng_captions.dart';
import 'ng_detail_links.dart';

/// Directional and action keys a card hands back to its row.
enum NgCardKey { left, right, up, down, select, play, menu }

/// Overrides where a poster's resting quality shows (tests, and a setting later); defaults to
/// [NgTokens.posterQualityMode].
class NgPosterQualityScope extends InheritedWidget {
  const NgPosterQualityScope({super.key, required this.mode, required super.child});

  final NgPosterQualityMode mode;

  static NgPosterQualityMode of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NgPosterQualityScope>()?.mode ??
      (NgPrefs.qualityBadges ? NgTokens.of(context).posterQualityMode : NgPosterQualityMode.off);

  @override
  bool updateShouldNotify(NgPosterQualityScope oldWidget) => mode != oldWidget.mode;
}

/// One card of a row or grid (S2 card captions): a poster, a landscape card or a collection tile.
///
/// Poster: the resting quality ("4K · 3D", silent for 1080p) as a line under the art or a badge on it; focused,
/// line 1 names the quality including 1080p and line 2 is "Title · year" (title clamped at a word, year always
/// kept, at most 200 wide; right-aligned to the poster in a grid's last two columns). Landscape: title and line
/// two always, 6 lower when focused. Collection: name and count inside the tile.
class NgHomeCard extends StatefulWidget {
  const NgHomeCard({
    super.key,
    required this.item,
    required this.shape,
    required this.focusKey,
    required this.onKey,
    this.onFocused,
    this.artwork,
    this.size,
    this.format,
    this.progress,
    this.alignCaptionEnd = false,
    this.captionOnFocus = true,
    this.captionAlways = false,
    this.fullCard = false,
  });

  final MediaItem item;
  final HomeCardShape shape;
  final NgFocusKey focusKey;

  /// Returns whether the row consumed the key.
  final bool Function(NgCardKey key) onKey;
  final VoidCallback? onFocused;

  /// Replaces the network artwork (tests).
  final Widget? artwork;

  /// Replaces the shape's token size (grid posters are 90 x 135).
  final Size? size;

  /// The formats to caption, when the card stands for several copies (a merged title); else the item's own.
  final NgTitleFormat? format;

  /// The watched fraction to draw, when it comes from another copy; else the item's own.
  final double? progress;

  /// Whether a focused poster shows its title line. Home and Recommended turn it off: the hero is the caption.
  final bool captionOnFocus;

  /// S5 Browse grid: every poster carries its title and year, not only the focused one.
  final bool captionAlways;
  final bool fullCard;

  /// The captions under a grid poster (Nick 12-12, usability a58: too small at 10 ft): the title and the year,
  /// 15% above the rows' captions.
  static const double gridTitleSize = 13;
  static const double gridTitleLine = 17;
  static const double gridYearSize = 11;
  static const double gridYearLine = 15;

  /// Right-align the focused title line to the card (a grid's last two columns).
  final bool alignCaptionEnd;

  /// Most a focused poster's title line may take.
  static const double captionMaxWidth = 200;

  /// The caption slot under a card's art (focused lines included).
  static double captionSlot(HomeCardShape shape) => switch (shape) {
    // With the quality on the poster (badges), only the focused title line sits under it: 6 + the 6% lift + 16
    // (12-10: the old 46 left a dead band under every poster row).
    HomeCardShape.poster => NgTokens.tv.posterQualityMode == NgPosterQualityMode.badgeEach ? 48 : 62,
    HomeCardShape.landscape => 46,
    HomeCardShape.collection => 0,
  };

  /// The clear space under a card's caption slot before the next row title ([NgRowPitch.gapAfter], every shape).
  static double rowGap(HomeCardShape shape) => NgRowPitch.gapAfter;

  /// Height a card takes under its row title, caption included.
  static double blockHeight(HomeCardShape shape, NgTokens tokens, {Size? size}) =>
      (size ?? sizeOf(shape, tokens)).height + captionSlot(shape);

  /// The band's card sizes: the S2 sizes (Nick 12-10: it is a big TV, nothing needs to be giant; the Plex-size
  /// try of R7 R3 was reverted), 12 apart.
  static const double bandGap = 14;

  static Size bandSizeOf(HomeCardShape shape, NgTokens tokens) => sizeOf(shape, tokens);

  /// The caption slot in the band: a band poster shows no caption (the hero is the caption), so it keeps only room
  /// for the focus ring (R7 G3); landscape cards keep their two lines.
  static double bandCaptionSlot(HomeCardShape shape) => switch (shape) {
    HomeCardShape.poster => 12,
    HomeCardShape.landscape => 63,
    HomeCardShape.collection => 0,
  };

  static Size sizeOf(HomeCardShape shape, NgTokens tokens) => switch (shape) {
    HomeCardShape.poster => tokens.posterSize,
    HomeCardShape.landscape => tokens.landscapeSize,
    HomeCardShape.collection => tokens.collectionTileSize,
  };

  @override
  State<NgHomeCard> createState() => _NgHomeCardState();
}

/// The ONE row-pitch rule of every poster/card row (Home, Explore, libraries, search, detail rows; Nick 12-10 H6):
/// title line, a gap that keeps the focus ring (and its scale) clear of the row's own title, the card block with its
/// caption band reserved even unfocused (so nothing jumps when focus moves), then at least [gapAfter] before the
/// next row title.
abstract final class NgRowPitch {
  static const double titleHeight = 26;
  static const double titleGap = 15;
  static const double gapAfter = 17;

  /// The height of a whole row of [shape] cards (art [size], default the shape's own size).
  static double of(HomeCardShape shape, NgTokens tokens, {Size? size}) =>
      titleHeight + titleGap + NgHomeCard.blockHeight(shape, tokens, size: size) + gapAfter;

  /// The poster row's pitch: the same on Home, Explore and every library.
  static double poster(NgTokens tokens) => of(HomeCardShape.poster, tokens);
}

/// Maps a key event to the card key it means, or null.
NgCardKey? ngCardKeyOf(KeyEvent event) {
  final key = event.logicalKey;
  final repeat = event is KeyRepeatEvent;
  if (key == LogicalKeyboardKey.arrowLeft) return NgCardKey.left;
  if (key == LogicalKeyboardKey.arrowRight) return NgCardKey.right;
  if (key == LogicalKeyboardKey.arrowUp) return NgCardKey.up;
  if (key == LogicalKeyboardKey.arrowDown) return NgCardKey.down;
  if (repeat) return null;
  if (key.isSelectKey) return NgCardKey.select;
  if (key == LogicalKeyboardKey.mediaPlay || key == LogicalKeyboardKey.mediaPlayPause) return NgCardKey.play;
  if (key.isContextMenuKey) return NgCardKey.menu;
  return null;
}

/// The shared key handler of NG cards and tiles: arrows repeat, select suppresses its key-up, others once.
/// Hold OK on a card (the remote's long press) opens its menu, as his cards do: OK acts when it is released, a hold
/// of this long acts as the Menu key and swallows the release.
const Duration ngCardHold = Duration(milliseconds: 500);
Timer? _holdTimer;
bool _holdFired = false;

KeyEventResult ngHandleCardKey(KeyEvent event, bool Function(NgCardKey key) onKey) {
  final isSelect = event.logicalKey.isSelectKey;
  if (isSelect && event is KeyDownEvent) {
    _holdFired = false;
    _holdTimer?.cancel();
    _holdTimer = Timer(ngCardHold, () {
      _holdFired = true;
      onKey(NgCardKey.menu);
    });
    return KeyEventResult.handled;
  }
  if (isSelect && event is KeyRepeatEvent) return KeyEventResult.handled;
  if (isSelect && event is KeyUpEvent) {
    final pending = _holdTimer?.isActive ?? false;
    _holdTimer?.cancel();
    _holdTimer = null;
    if (_holdFired) {
      _holdFired = false;
      return KeyEventResult.handled;
    }
    if (!pending) return KeyEventResult.ignored;
    return onKey(NgCardKey.select) ? KeyEventResult.handled : KeyEventResult.ignored;
  }
  if (event is KeyUpEvent) {
    return SelectKeyUpSuppressor.consumeIfSuppressed(event) ? KeyEventResult.handled : KeyEventResult.ignored;
  }
  final mapped = ngCardKeyOf(event);
  if (mapped == null) return KeyEventResult.ignored;
  return onKey(mapped) ? KeyEventResult.handled : KeyEventResult.ignored;
}

class _NgHomeCardState extends State<NgHomeCard> {
  bool _hovered = false;
  bool _hasFocus = false;
  bool get _focused => _hovered || _hasFocus;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final size = widget.size ?? NgHomeCard.sizeOf(widget.shape, tokens);
    final dimmed = NgDimRow.of(context);
    return NgFocusTarget(
      focusKey: widget.focusKey,
      onKeyEvent: (node, event) => ngHandleCardKey(event, widget.onKey),
      onFocusChange: (focused) {
        setState(() => _hasFocus = focused);
        if (focused) widget.onFocused?.call();
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onSecondaryTap: () => widget.onKey(NgCardKey.menu),
          onTap: () => widget.onKey(NgCardKey.select),
          onLongPress: () => widget.onKey(NgCardKey.menu),
          child: SizedBox(
            width: size.width,
            height: size.height + NgHomeCard.captionSlot(widget.shape),
            child: NgEdgeGate(
              child: Builder(
                builder: (context) => switch (widget.shape) {
                  HomeCardShape.poster => _poster(context, tokens, size, dimmed),
                  HomeCardShape.landscape => _landscape(context, tokens, size, dimmed),
                  HomeCardShape.collection => _collection(context, tokens, size, dimmed),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  NgTitleFormat get _format => widget.format ?? NgTitleFormat.of(widget.item);

  Widget _art(Size size) {
    final item = widget.item;
    final fallback = NgCardArt(item: item, shape: widget.shape, size: size);
    final image = ngHideSpoiler(item) ? fallback : widget.artwork ?? fallback;
    if (!widget.fullCard) return image;
    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 20, 8, 9),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xF0000000)],
              ),
            ),
            child: NgDetailLink(
              item: item,
              target: MediaDetailLinkTarget.title,
              child: Text(
                item.displayTitle,
                style: NgTokens.of(context).captionTitle(Colors.white),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _indicator() => Positioned(
    top: 0,
    left: 0,
    width: 31,
    height: 31,
    child: IgnorePointer(
      child: WatchedIndicator(item: widget.item, showProgress: false, size: WatchedIndicatorSize.compact),
    ),
  );

  Widget _poster(BuildContext context, NgTokens tokens, Size size, bool dimmed) {
    final mode = NgPosterQualityScope.of(context);
    final format = _format;
    final resting = NgCaptions.quality(format);
    final badges = switch (mode) {
      NgPosterQualityMode.badgeEach => NgCaptions.badges(format),
      NgPosterQualityMode.badgeBest => NgCaptions.badges(format, bestOnly: true),
      _ => const <String>[],
    };
    // (b): the chips already say everything, so a focused poster carries the title line only.
    final focusedQualityLine = mode != NgPosterQualityMode.badgeEach;
    // A poster whose box crosses the right safe line or the bottom edge shows no chip and no caption.
    final edge = NgEdgeCrossing.of(context) && !_focused;
    final progress = widget.progress ?? NgCaptions.progress(widget.item);
    final growth = size.height * (tokens.focus.cardScale - 1);
    final year = NgCaptions.year(widget.item);
    // In a grid the second line carries both details. Drawing the quality
    // separately would cover the title when badges are turned off.
    final details = [
      if (year != null && year.isNotEmpty) year,
      if (resting.isNotEmpty && (mode == NgPosterQualityMode.line || (_focused && focusedQualityLine))) resting,
    ].join(' · ');
    final focusedTop = size.height + tokens.captionGap + (_focused ? growth : 0);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        NgCardFrame(
          size: size,
          radius: tokens.posterRadius,
          focused: _focused,
          dimmed: dimmed,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _art(size),
              if (SettingsService.instanceOrNull != null) _indicator(),
              if (progress != null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: NgProgressBar(fraction: progress, focused: _focused),
                ),
              if (badges.isNotEmpty && !edge)
                // Top-right, 6 in (S4): a frosted quality badge inside the poster, clear of the ring.
                Positioned(right: 6, top: 6, child: NgQualityBadges(labels: badges)),
            ],
          ),
        ),
        if (!widget.fullCard &&
            !widget.captionAlways &&
            !_focused &&
            !edge &&
            mode == NgPosterQualityMode.line &&
            resting.isNotEmpty)
          Positioned(
            left: 0,
            top: size.height + tokens.captionGap,
            width: size.width,
            child: NgFitText(resting, style: tokens.qualityLine(tokens.textSecondary)),
          ),
        if (!widget.fullCard && widget.captionOnFocus && (_focused || (widget.captionAlways && !edge))) ...[
          if (focusedQualityLine && _focused && !widget.captionAlways)
            Positioned(
              left: 0,
              top: focusedTop,
              width: size.width,
              child: NgFitText(NgCaptions.quality(format), style: tokens.qualityLine(tokens.textSecondary)),
            ),
          if (widget.captionAlways)
            // S5 Browse: title on one line, the year under it, for every poster.
            Positioned(
              left: 0,
              top: focusedTop,
              width: size.width,
              child: Column(
                key: const ValueKey('ng-card-title-line'),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  NgDetailLink(
                    item: widget.item,
                    target: MediaDetailLinkTarget.title,
                    child: NgSlideText(
                      widget.item.displayTitle,
                      active: _focused,
                      style: tokens
                          .captionTitle(_focused ? tokens.textPrimary : tokens.textBody)
                          .copyWith(
                            fontSize: NgHomeCard.gridTitleSize,
                            height: NgHomeCard.gridTitleLine / NgHomeCard.gridTitleSize,
                          ),
                    ),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.text(
                        NgHomeCard.gridYearSize,
                        NgHomeCard.gridYearLine,
                        tokens.textQuaternary,
                        weight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            )
          else
            Positioned(
              left: widget.alignCaptionEnd ? null : 0,
              right: widget.alignCaptionEnd ? 0 : null,
              top: focusedTop + (focusedQualityLine && _focused ? 16 : 0),
              child: NgDetailLink(
                item: widget.item,
                target: MediaDetailLinkTarget.title,
                child: NgTitleYearText(
                  key: const ValueKey('ng-card-title-line'),
                  title: widget.item.displayTitle,
                  year: year,
                  titleStyle: tokens.captionTitle(_focused ? tokens.textPrimary : tokens.textBody),
                  yearStyle: tokens.text(9.5, 14, tokens.textQuaternary, weight: FontWeight.w500),
                  maxWidth: NgHomeCard.captionMaxWidth,
                  alignEnd: widget.alignCaptionEnd,
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _landscape(BuildContext context, NgTokens tokens, Size size, bool dimmed) {
    final progress = widget.progress ?? NgCaptions.progress(widget.item);
    // Caption baselines are locked (R7 G4): the focus ring never pushes the text, focused or not.
    const shift = 6.0;
    final edge = NgEdgeCrossing.of(context) && !_focused;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        NgCardFrame(
          size: size,
          radius: tokens.landscapeRadius,
          focused: _focused,
          dimmed: dimmed,
          landscape: true,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _art(size),
              if (SettingsService.instanceOrNull != null) _indicator(),
              // An internal bottom scrim, so the progress bar and the play badge read on a bright frame (S4).
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xD6050608), Color(0x29050608), Color(0x00050608)],
                      stops: [0, 0.44, 0.72],
                    ),
                  ),
                ),
              ),
              if (_focused) const Positioned(right: 8, bottom: 12, child: NgPlayBadge()),
              if (progress != null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: NgProgressBar(fraction: progress, focused: _focused),
                ),
            ],
          ),
        ),
        if (!edge && !widget.fullCard) ...[
          Positioned(
            left: 0,
            top: size.height + 8 + shift,
            width: size.width,
            // Two lines, then the size steps down; the meta line sits right under whatever the title takes.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NgDetailLink(
                  item: widget.item,
                  target: MediaDetailLinkTarget.title,
                  child: NgStepTitle(
                    NgCaptions.landscapeTitle(widget.item),
                    // Brightens on focus (S4): #B8C0CC at rest, white focused.
                    style: tokens.captionTitle(_focused ? tokens.textPrimary : tokens.textBody),
                    maxLines: 1,
                    minScale: 1,
                  ),
                ),
                const SizedBox(height: 1),
                if (widget.item.kind == MediaKind.episode)
                  NgEpisodeDetailLine(
                    item: widget.item,
                    meta: NgCaptions.landscapeMeta(widget.item),
                    style: tokens.caption.copyWith(color: _focused ? tokens.textTertiary : tokens.textQuaternary),
                  )
                else
                  NgFitText(
                    NgCaptions.landscapeMeta(widget.item),
                    style: tokens.caption.copyWith(color: _focused ? tokens.textTertiary : tokens.textQuaternary),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _collection(BuildContext context, NgTokens tokens, Size size, bool dimmed) {
    final count = widget.item.childCount ?? widget.item.leafCount;
    return NgCardFrame(
      size: size,
      radius: tokens.collectionRadius,
      focused: _focused,
      dimmed: dimmed,
      landscape: true,
      child: NgCollectionTileBody(
        item: widget.item,
        size: size,
        artwork: widget.artwork,
        subtitle: count == null ? null : t.ng.titleCount(n: count),
      ),
    );
  }
}

/// The frosted play badge on a focused landscape card: a 24 dp circle, white 12% with a 20% white edge (no live blur
/// on cards, so the frost is a translucent fill), and a solid play triangle.
class NgPlayBadge extends StatelessWidget {
  const NgPlayBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('ng-play-badge'),
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0x38FFFFFF),
      border: Border.all(color: const Color(0x47FFFFFF)),
      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2))],
    ),
    child: const AppIcon(Symbols.play_arrow_rounded, size: 15, color: Color(0xFFFFFFFF), fill: 1),
  );
}

/// A poster's quality badges (S4): small frosted chips at the poster's top-right (obsidian at .62 with a 20% white
/// hairline, 16 tall, label 12/700 tracked), stacked with a 2 gap, first on top. Part of the card: it scales with the
/// focused poster and recedes with it.
class NgQualityBadges extends StatelessWidget {
  const NgQualityBadges({super.key, required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return Column(
      key: const ValueKey('ng-quality-badges'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(height: 2),
          Container(
            height: 16,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xBD050608),
              borderRadius: BorderRadius.circular(tokens.chipRadius),
              border: Border.all(color: const Color(0x33FFFFFF)),
            ),
            child: Text(
              labels[i],
              style: tokens.text(12, 14, tokens.textPrimary, weight: FontWeight.w700).copyWith(letterSpacing: 0.6),
            ),
          ),
        ],
      ],
    );
  }
}

/// The inside of a collection or "search elsewhere" tile: the item's own art pre-blurred small and darkened,
/// its poster on the left, the name and a count (S2 "Collection and search elsewhere tiles").
class NgCollectionTileBody extends StatelessWidget {
  const NgCollectionTileBody({
    super.key,
    required this.item,
    required this.size,
    this.title,
    this.subtitle,
    this.artwork,
    this.leading,
  });

  final MediaItem? item;
  final Size size;
  final String? title;
  final String? subtitle;
  final Widget? artwork;

  /// Replaces the poster on the left (an icon for "Search everything").
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final item = this.item;
    final posterHeight = (size.height - 16).clamp(40.0, 200.0);
    final posterSize = Size(posterHeight * 2 / 3, posterHeight);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Flat (R7 G5): the surface tone, a hairline, no blurred art behind.
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.restFill,
            border: Border.all(color: tokens.innerLine),
            borderRadius: BorderRadius.circular(tokens.collectionRadius),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              if (leading != null)
                SizedBox(width: posterSize.width, child: leading)
              else if (item != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox.fromSize(
                    size: posterSize,
                    child: artwork ?? NgCardArt(item: item, shape: HomeCardShape.poster, size: posterSize),
                  ),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NgFitLines(
                      title ?? item?.displayTitle ?? '',
                      maxLines: 2,
                      style: tokens.text(15, 19, tokens.textPrimary, weight: FontWeight.w600),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, maxLines: 1, style: tokens.meta),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class NgCardArt extends StatelessWidget {
  const NgCardArt({super.key, required this.item, required this.shape, required this.size});

  final MediaItem item;
  final HomeCardShape shape;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final client = context.watchArtworkClient(serverIdOrNull(item.serverId));
    final hidden = ngHideSpoiler(item);
    final mode =
        SettingsService.instanceOrNull?.read(SettingsService.episodePosterMode) ?? EpisodePosterMode.seriesPoster;
    if (shape != HomeCardShape.landscape) {
      return OptimizedMediaImage.poster(
        client: client,
        imagePath: hidden
            ? (mode == EpisodePosterMode.seasonPoster ? item.parentThumbPath : null) ??
                  item.grandparentThumbPath ??
                  item.parentThumbPath ??
                  item.grandparentArtPath
            : item.posterThumb(
                mode: mode == EpisodePosterMode.episodeThumbnail ? EpisodePosterMode.seriesPoster : mode,
              ),
        width: size.width,
        height: size.height,
        fadeInDuration: const Duration(milliseconds: 60),
      );
    }
    // Landscape: an episode still, else the title's backdrop.
    final path = hidden
        ? item.grandparentArtPath ?? item.grandparentThumbPath ?? item.parentThumbPath
        : item.thumbPath != null && item.kind == MediaKind.episode
        ? item.thumbPath
        : (item.artPath ?? item.thumbPath);
    return OptimizedMediaImage(
      client: client,
      imagePath: path,
      width: size.width,
      height: size.height,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 60),
      imageType: item.kind == MediaKind.episode ? ImageType.thumb : ImageType.art,
    );
  }
}
