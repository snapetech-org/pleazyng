import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../../media/media_item_types.dart';
import '../../../media/media_rating.dart';
import '../../../services/settings_service.dart';
import '../../../utils/rating_utils.dart' show ratingSourceLabel;
import '../../../utils/media_image_helper.dart';
import '../../../widgets/media_rating_badge.dart' show mediaRatingLabel;
import '../../../widgets/app_icon.dart';
import '../../core/detail/ng_detail_controller.dart';
import '../../core/detail/ng_versions.dart';
import '../../core/media/ng_duration.dart';
import '../../core/media/ng_format.dart';
import '../focus/ng_focus_key.dart';
import '../../core/home/home_row.dart';
import '../home/ng_captions.dart';
import '../home/ng_home_cards.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_kit_theme.dart';
import '../parts/ng_art.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_surfaces.dart';

/// The dot between facts: 5 dp either side at .6 (S2 `.dot`).
class NgDot extends StatelessWidget {
  const NgDot({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 5),
    child: Opacity(opacity: .6, child: Text('·')),
  );
}

/// A line of facts joined by dots, 13/18 500 t2 tabular; [trailing] widgets (tags) follow 10 dp after.
class NgFactsLine extends StatelessWidget {
  const NgFactsLine(this.facts, {super.key, this.trailing = const [], this.strong = const {}, this.badges = const {}});

  /// Facts drawn as hairline micro-badges (the age rating), like the format tags after the line.
  final Set<int> badges;

  final List<String> facts;

  /// Facts drawn t1 700 (the copy in "Last played: 4K").
  final Set<int> strong;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final style = NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500, tabular: true);
    return DefaultTextStyle(
      style: style,
      maxLines: 1,
      softWrap: false,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < facts.length; i++) ...[
            if (i > 0 && !badges.contains(i) && !badges.contains(i - 1))
              const NgDot()
            else if (i > 0)
              const SizedBox(width: 8),
            if (badges.contains(i))
              NgFormatTag(label: facts[i])
            else
              Text(
                facts[i],
                style: strong.contains(i)
                    ? style.copyWith(color: tokens.textPrimary, fontWeight: FontWeight.w700)
                    : null,
              ),
          ],
          for (final (i, w) in trailing.indexed) ...[SizedBox(width: i == 0 ? 10 : 5), w],
        ],
      ),
    );
  }
}

/// "2h 42m", "1h", "35 min" (the shared [ngRuntime]).
String ngDuration(int? ms) => ngRuntime(ms);

/// The audience score in percent, when the server has one.
int? ngAudiencePercent(MediaItem item) {
  for (final r in item.ratings ?? const []) {
    if (r.source == 'rottenTomatoesAudience' || r.source == 'audience') return (r.value * 10).round();
  }
  return null;
}

/// Line 1 and line 2 of a play tile for [option] (S2 movie-*): "Resume 4K" / "HDR10 · Atmos 7.1", "Play 3D" /
/// "Needs 3D TV · Extended", "Play 4K" + Remux tag / "Disc quality · Atmos 7.1". [single]: the title has one way
/// to play ("Play" / "1080p · Dolby Digital 5.1").
({String title, String subtitle, String? tag}) ngTileLabels(
  NgVersionOption option, {
  required bool single,
  required bool resume,
  required bool sharedResolution,
}) {
  final s = t.ng.s3c.detail;
  // A version button is named by its resolution, 1080p included; the single-copy title just says Play.
  final res = single ? option.quietResolutionWord : option.resolutionWord;
  final audio = option.version == null ? null : ngAudioWords(option.version!);
  final range = ngRangeWord(option.format, option.version);
  if (option.stereo3d) {
    return (title: s.play3d, subtitle: [s.needs3dTv, ?option.edition].join(NgCaptions.separator), tag: null);
  }
  final String title;
  if (single || res == null) {
    title = resume ? s.resume : s.play;
  } else {
    // Two copies at one resolution tell apart by range ("Play 4K HDR10" / "Play 4K Dolby Vision").
    final shown = sharedResolution && range != null && range.toUpperCase() != 'SDR' ? '$res $range' : res;
    title = resume ? s.resumeRes(res: shown) : s.playRes(res: shown);
  }
  String? tag;
  String? sourceWord;
  if (sharedResolution && option.source != null) {
    tag = switch (option.source!) {
      NgSourceKind.remux => 'Remux',
      NgSourceKind.web => 'WEB',
      NgSourceKind.disc => 'Blu-ray',
    };
    sourceWord = option.source == NgSourceKind.web ? s.streaming : s.discQuality;
  }
  // Plain SDR says nothing (the Shield pass: "SDR · Atmos 5.1" reads as noise); HDR names stay.
  final quietRange = range?.toUpperCase() == 'SDR' ? null : range;
  final parts = <String>[
    if (single && res != null) res else if (sourceWord != null) sourceWord else ?quietRange,
    ?audio,
  ];
  return (title: title, subtitle: parts.join(NgCaptions.separator), tag: tag);
}

/// A round cast photo with the name and role under it (S2 cast row, 12-12: bigger and tighter): photo 64, text column 88 wide, name 12/15
/// 600 t2 on one line, role 12/15 500 t3 on one line (each ellipsized). Focused: the card ring around the photo, 1.06, the
/// name t1.
class NgPersonTile extends StatefulWidget {
  const NgPersonTile({
    super.key,
    required this.person,
    required this.serverId,
    required this.onPressed,
    this.peek = false,
    this.focusNode,
  });

  final NgPerson person;
  final String? serverId;
  final VoidCallback? onPressed;

  /// The last, cut-off person: a dimmed photo and no text (still focusable; focus scrolls it in).
  final bool peek;
  final FocusNode? focusNode;

  static const double photo = 64;
  static const double pitch = 94;
  static const double textWidth = 88;

  /// The size of a name, and the smallest a long one is drawn at (the role's size) before it is cut.
  static const double nameSize = 11.25;
  static const double minNameSize = 10;

  @override
  State<NgPersonTile> createState() => _NgPersonTileState();
}

class _NgPersonTileState extends State<NgPersonTile> {
  bool _focused = false;

  /// The size at which [name] fits the card's width, down to [NgPersonTile.minNameSize].
  static double _nameSize(String name, TextStyle style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: name, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      textScaler: scaler,
    )..layout();
    final width = painter.width;
    painter.dispose();
    if (width <= NgPersonTile.textWidth) return NgPersonTile.nameSize;
    // Half a dp of room, so rounding never cuts a name that fits.
    final fit = NgPersonTile.nameSize * (NgPersonTile.textWidth - .5) / width;
    return fit.clamp(NgPersonTile.minNameSize, NgPersonTile.nameSize);
  }

  static Widget _line(String text, TextStyle style) =>
      Text(text, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: style);

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final p = widget.person;
    final hasPhoto = (p.thumbPath ?? '').isNotEmpty;
    final photo = NgCardFrame(
      size: const Size.square(NgPersonTile.photo),
      radius: NgPersonTile.photo / 2,
      focused: _focused,
      dimmed: widget.peek,
      child: NgPersonAvatar(
        name: p.name,
        path: hasPhoto ? p.thumbPath : null,
        serverId: widget.serverId,
        size: NgPersonTile.photo,
      ),
    );
    final role = p.isDirector ? t.ng.s3c.detail.director : p.role;
    final textStyle = NgKit.text(
      NgPersonTile.nameSize,
      15,
      _focused ? tokens.textPrimary : tokens.textSecondary,
      weight: FontWeight.w600,
    );
    final size = _nameSize(p.name, textStyle, MediaQuery.textScalerOf(context));
    final roleStyle = NgKit.text(NgPersonTile.minNameSize, 15, tokens.textTertiary, weight: FontWeight.w500);
    return Focus(
      focusNode: widget.focusNode,
      canRequestFocus: widget.onPressed != null,
      onFocusChange: (f) => setState(() => _focused = f),
      onKeyEvent: (node, event) => ngHandleCardKey(event, (key) {
        if (key == NgCardKey.select) {
          widget.onPressed?.call();
          return true;
        }
        return false;
      }),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: SizedBox(
          width: NgPersonTile.textWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              photo,
              if (!widget.peek) ...[
                const SizedBox(height: 5),
                // Name and role are one line each, so every card in the row is the same height. They are cut inside a
                // word where the line ends: at the word before, "Dan Castellaneta" was only "Dan…".
                _line(p.name, textStyle.copyWith(fontSize: size, height: 15 / size)),
                if (role != null && role.isNotEmpty) _line(role, roleStyle),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The round person photo used on every detail page (cast rows, the person header): the initials on a tint sit
/// underneath, and the photo draws over them, so a person with no photo, or whose photo does not load, shows
/// initials rather than an empty circle.
class NgPersonAvatar extends StatelessWidget {
  const NgPersonAvatar({super.key, required this.name, required this.path, required this.serverId, required this.size});

  final String name;
  final String? path;
  final String? serverId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: const Color(0x1FF5F7FA),
            child: Center(
              child: Text(
                ngInitials(name),
                style: NgKit.text(size * .31, size * .38, tokens.textSecondary, weight: FontWeight.w600),
              ),
            ),
          ),
          if ((path ?? '').isNotEmpty)
            NgArt(
              path: path,
              serverId: serverId,
              width: size,
              height: size,
              type: ImageType.avatar,
              placeholder: false,
            ),
        ],
      ),
    );
  }
}

/// "Alex Yazbek" → "AY": the first letters of the first and last word.
String ngInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '';
  final first = words.first.characters.first;
  return words.length == 1 ? first.toUpperCase() : (first + words.last.characters.first).toUpperCase();
}

/// An episode card (S2 show): still 176 x 99 radius 12, "4 · Title" 13/600, then the length and a quality tag.
/// Watched episodes carry a sage tick; one in progress, the bar.
class NgEpisodeCard extends StatefulWidget {
  const NgEpisodeCard({
    super.key,
    required this.episode,
    required this.onPressed,
    this.onFocused,
    this.onMenu,
    this.focusNode,
    this.autofocus = false,
    this.peek = false,
  });

  /// The card before the first in view: the still only, no caption.
  final bool peek;
  final MediaItem episode;
  final VoidCallback onPressed;
  final VoidCallback? onFocused;
  final VoidCallback? onMenu;
  final FocusNode? focusNode;
  final bool autofocus;

  static const Size size = Size(185, 104);
  static const double pitch = 197;

  @override
  State<NgEpisodeCard> createState() => _NgEpisodeCardState();
}

class _NgEpisodeCardState extends State<NgEpisodeCard> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    // Over a node that already holds focus (the page remounted its cards around it) no change event comes: start
    // drawn focused.
    _focused = widget.focusNode?.hasFocus ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final e = widget.episode;
    final dimmed = NgDimRow.of(context);
    final format = NgTitleFormat.of(e);
    final res = format.resolution == null ? null : ngQuietResolutionWord(format.resolution!);
    final progress = NgCaptions.progress(e);
    final name = [if (e.index != null) '${e.index}', e.title ?? ''].join(NgCaptions.separator);
    final minutes = e.durationMs == null ? null : t.ng.s3c.detail.minutes(n: (e.durationMs! / 60000).round());
    final growth = NgEpisodeCard.size.height * (tokens.focus.landscapeCardScale - 1) / 2;
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (f) {
        setState(() => _focused = f);
        if (f) widget.onFocused?.call();
      },
      onKeyEvent: (node, event) => ngHandleCardKey(event, (key) {
        if (key == NgCardKey.select || key == NgCardKey.play) {
          widget.onPressed();
          return true;
        }
        if (key == NgCardKey.menu && widget.onMenu != null) {
          widget.onMenu!();
          return true;
        }
        return false;
      }),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: SizedBox(
          width: NgEpisodeCard.size.width,
          height: NgEpisodeCard.size.height + 54,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              NgCardFrame(
                size: NgEpisodeCard.size,
                radius: tokens.landscapeRadius,
                focused: _focused,
                dimmed: dimmed,
                landscape: true,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ngSpoilerBlur(
                      e,
                      NgArt(
                        path: e.thumbPath ?? e.artPath,
                        serverId: e.serverId,
                        width: NgEpisodeCard.size.width,
                        height: NgEpisodeCard.size.height,
                        type: ImageType.thumb,
                      ),
                    ),
                    if (progress != null)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: NgProgressBar(fraction: progress),
                      ),
                  ],
                ),
              ),
              if (!widget.peek)
                Positioned(
                  left: 0,
                  top: NgEpisodeCard.size.height + 8 + (_focused ? growth : 0),
                  width: NgEpisodeCard.size.width,
                  // S4: the title wraps to two lines and the plot (two lines) opens under the focused card.
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: NgKit.text(
                          13,
                          16,
                          _focused ? tokens.textPrimary : tokens.textSecondary,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (minutes != null)
                            Text(
                              minutes,
                              style: NgKit.text(12, 16, tokens.textTertiary, weight: FontWeight.w500, tabular: true),
                            ),
                          if (res != null) ...[const SizedBox(width: 8), NgTag(res)],
                          if (e.isWatched) ...[
                            const SizedBox(width: 8),
                            AppIcon(Symbols.check_rounded, size: 14, color: tokens.watched),
                          ],
                        ],
                      ),
                      // A fixed slot under the runtime, so the rows below never move; the plot fades in by opacity only.
                      if ((e.summary ?? '').isNotEmpty && !ngHideSpoiler(e))
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: AnimatedOpacity(
                            opacity: _focused ? 1 : 0,
                            duration: NgKit.debugFreezeMotion ? Duration.zero : const Duration(milliseconds: 160),
                            child: Text(
                              e.summary!,
                              key: const ValueKey('ng-episode-plot'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: NgKit.text(11, 15, tokens.textTertiary, weight: FontWeight.w500),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Whether [e]'s still and plot stay hidden: the Hide spoilers setting is on and the episode is not watched.
bool ngHideSpoiler(MediaItem e) =>
    e.shouldHideSpoiler && (SettingsService.instanceOrNull?.read(SettingsService.hideSpoilers) ?? false);

/// [art] blurred past recognition while [ngHideSpoiler] says so.
Widget ngSpoilerBlur(MediaItem e, Widget art) => ngHideSpoiler(e)
    ? RepaintBoundary(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14, tileMode: TileMode.clamp),
          child: art,
        ),
      )
    : art;

/// A related-title poster (S2 "More like this"): the Home poster card on the same pitch.
class NgRelatedPoster extends StatelessWidget {
  const NgRelatedPoster({super.key, required this.item, required this.index, required this.onOpen, this.onMenu});

  final MediaItem item;
  final int index;
  final VoidCallback onOpen;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final size = tokens.posterSize;
    return NgHomeCard(
      item: item,
      shape: HomeCardShape.poster,
      focusKey: NgFocusKey('detail/related/item:${item.globalKey}'),
      captionAlways: true,
      artwork: NgArt.poster(item, width: size.width, height: size.height, radius: 0),
      onKey: (key) {
        if (key == NgCardKey.select) {
          onOpen();
          return true;
        }
        if (key == NgCardKey.menu && onMenu != null) {
          onMenu!();
          return true;
        }
        return false;
      },
    );
  }
}

/// A text title that needs two lines breaks after its colon ("Avatar:" / "The Way of Water"), as on the boards.
String ngTitleLines(String title, TextStyle style, double maxWidth) {
  final colon = title.indexOf(': ');
  if (colon < 0) return title;
  final painter = TextPainter(
    text: TextSpan(text: title, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout(maxWidth: maxWidth);
  final oneLine = !painter.didExceedMaxLines;
  painter.dispose();
  return oneLine ? title : '${title.substring(0, colon + 1)}\n${title.substring(colon + 2)}';
}

/// How a row of play tiles is sized: each tile as wide as its text (104 to [maxWidth]); when a line 2 still does
/// not fit at [maxWidth] it wraps, and every tile in the row is then 72 tall so the row stays even.
({List<double> widths, double height, int subtitleLines}) ngPlayTileSizes(
  List<({String title, String subtitle, String? tag})> tiles, {
  double minWidth = 104,
  double maxWidth = 264,
}) {
  double measure(String text, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  // The S5 capsule's own text: 12.5 / 9.5 (mockup 20 / 15 px). The tile is as wide as that text and its padding.
  final titleStyle = NgKit.text(12.5, 16, const Color(0xFFFFFFFF), weight: FontWeight.w600);
  final subtitleStyle = NgKit.text(9.5, 12, const Color(0xFFFFFFFF), weight: FontWeight.w500);
  final tagStyle = NgKit.text(11, 17, const Color(0xFFFFFFFF), weight: FontWeight.w700);
  // The capsule: left padding 14, glyph 17, gap 8, right padding 18, and 4 to spare for rounding.
  const chrome = 14 + 17 + 8 + 18 + 4;
  var wraps = false;
  final widths = <double>[];
  for (final tile in tiles) {
    final line1 = measure(tile.title, titleStyle) + (tile.tag == null ? 0 : 6 + 10 + measure(tile.tag!, tagStyle));
    final line2 = measure(tile.subtitle, subtitleStyle);
    final wanted = chrome + math.max(line1, line2);
    if (wanted > maxWidth && line2 + chrome > maxWidth) wraps = true;
    widths.add(wanted.clamp(minWidth, maxWidth).ceilToDouble());
  }
  return (widths: widths, height: wraps ? 72.0 : 56.0, subtitleLines: wraps ? 2 : 1);
}

/// The focused scale of a play tile [width] wide in a row with [gap] between tiles: the theme's [scale], capped so
/// the tile grows at most gap - 8 on each side (it scales about its centre) and a neighbour always keeps 8.
double ngTileFocusScale(double width, double scale, {double gap = 12}) => math.min(scale, 1 + 2 * (gap - 8) / width);

/// The tracker scores for the facts line: "IMDb 7.9", "Trakt 86%". The server's own audience and critic scores
/// are left out (the line has its own audience percent); at most [max] are shown.
List<String> ngScoreFacts(List<MediaRatingSource> ratings, {int max = 2}) {
  const own = {'audience', 'critic', 'rottenTomatoesAudience', ''};
  final out = <String>[];
  for (final r in ratings) {
    if (own.contains(r.source)) continue;
    var label = ratingSourceLabel(r.source);
    if (label == null) continue;
    // "Rotten Tomatoes critics 25%" is too long for the facts line.
    if (r.source == 'rottenTomatoes' || r.source == 'rottenTomatoesCritic') label = 'RT';
    out.add('$label ${mediaRatingLabel(r)}');
    if (out.length >= max) break;
  }
  return out;
}
