import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../focus/back_press.dart';
import '../../../focus/dpad_navigator.dart';
import '../../../widgets/overlay_sheet.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_overlays.dart';
import '../kit/ng_pressable.dart';
import '../kit/ng_rows.dart';
import '../theme/ng_tokens.dart';
import '../../core/player/ng_player_model.dart';
import '../../../i18n/strings.g.dart';

/// Every user-facing string of the player panels, in English (to be moved to i18n).
class NgPanelStrings {
  const NgPanelStrings._();

  // Audio & subtitles sheet.
  static String get tracksTitle => t.ng.s3c.player.panels.tracksTitle;
  static String tracksSubtitle(String title, String? version) => version == null || version.isEmpty
      ? '$title · changes apply right away'
      : '$title · $version copy · changes apply right away';
  static String get audio => t.ng.s3c.player.panels.audio;
  static String get subtitles => t.ng.s3c.player.panels.subtitles;
  static String get subtitlesOff => t.ng.s3c.player.panels.subtitlesOff;
  static String get fineTune => t.ng.s3c.player.panels.fineTune;
  static String get subtitleTiming => t.ng.s3c.player.panels.subtitleTiming;
  static String get secondSubtitle => t.ng.s3c.player.panels.secondSubtitle;
  static String get sizeAndStyle => t.ng.s3c.player.panels.sizeAndStyle;
  static String get audioTiming => t.ng.s3c.player.panels.audioTiming;
  static String get findSubtitlesOnline => t.ng.s3c.player.panels.findSubtitlesOnline;
  static String get moreSubtitleOptions => t.ng.s3c.player.panels.moreSubtitleOptions;
  static String get keyBack => t.ng.s3c.player.panels.keyBack;
  static String get closes => t.ng.s3c.player.panels.closes;

  // Up Next card.
  static String playIn(int seconds) => t.ng.s3c.player.panels.playIn(seconds: seconds);
  static String get watchCredits => t.ng.s3c.player.panels.watchCredits;
  static String length(Duration d) {
    final minutes = d.inMinutes;
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  // Chapter and queue strip.
  static String get chapters => t.ng.s3c.player.panels.chapters;
  static String get upNext => t.ng.s3c.player.panels.upNext;
  static String chapterName(int number, String title) => ngChapterLabel(number, title);
  static String get keyOk => t.ng.s3c.player.panels.keyOk;
  static String get jumpsThere => t.ng.s3c.player.panels.jumpsThere;
  static String get playsIt => t.ng.s3c.player.panels.playsIt;
  static String get keyDown => t.ng.s3c.player.panels.keyDown;
  static String get backToControls => t.ng.s3c.player.panels.backToControls;

  /// "1:12:40" ([hours]) or "12:40".
  static String clock(Duration d, {required bool hours}) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return hours || h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  }

  static String remaining(Duration d, {required bool hours}) => '\u2212${clock(d, hours: hours)}';
}

bool _isLeft(LogicalKeyboardKey key) => key == LogicalKeyboardKey.arrowLeft;
bool _isRight(LogicalKeyboardKey key) => key == LogicalKeyboardKey.arrowRight;

// ---------------------------------------------------------------------------------------------------------------
// 1. Audio & subtitles sheet (S2 player-tracks)
// ---------------------------------------------------------------------------------------------------------------

/// Opens the Audio & subtitles sheet over the playing film: it slides in from the right over a light dim, the
/// film stays visible on the left. Changes apply at once; the sheet stays open until Back.
Future<void> showNgTracksSheet(
  BuildContext context, {
  required ValueListenable<NgPlayerState> state,
  required NgPlayerCommands commands,
}) => showNgOverlay<void>(
  context,
  name: 'ng-player-tracks',
  dim: NgKit.sheetDim,
  motion: NgOverlayMotion.fromRight,
  builder: (_) => NgTracksSheet(state: state, commands: commands),
);

/// The Audio & subtitles sheet: a two-column side panel (S3-KIT §2.9, 500 wide, x 424 to 924, y 14 to the
/// canvas bottom less 14), opaque over video. Audio and Subtitles lists side by side, one press apart; under
/// them the fine-tune chips.
class NgTracksSheet extends StatefulWidget {
  const NgTracksSheet({super.key, required this.state, required this.commands});

  final ValueListenable<NgPlayerState> state;
  final NgPlayerCommands commands;

  static const double width = 500;

  @override
  State<NgTracksSheet> createState() => _NgTracksSheetState();
}

class _NgTracksSheetState extends State<NgTracksSheet> {
  // Nodes live as long as the sheet (track lists are short and rarely change while it is open).
  final Map<String, FocusNode> _audioNodes = {};
  final Map<String?, FocusNode> _subNodes = {};

  late final bool _startInSubs;
  late final String? _startAudioId;
  late final String? _startSubId;

  @override
  void initState() {
    super.initState();
    final s = widget.state.value;
    _startInSubs = s.audio.isEmpty;
    _startAudioId = s.audio.isEmpty ? null : (s.audio.where((t) => t.selected).firstOrNull ?? s.audio.first).id;
    _startSubId = s.subtitles.where((t) => t.selected).firstOrNull?.id;
    FocusManager.instance.addListener(_ensureFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureFocus());
  }

  bool _ensuring = false;

  bool _isTopOverlay() {
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (OverlaySheetController.maybeOf(context)?.isOpen == true) return false;
    return true;
  }

  /// A row's autofocus only works when nothing in the scope holds focus; on the device Keith's screen node still
  /// does while this panel opens. So the sheet takes focus onto the checked row itself, now and whenever focus is
  /// anywhere but on one of its rows (Back is then still handled by the panel's own node).
  void _ensureFocus() {
    if (!mounted || _ensuring || !_isTopOverlay()) return;
    final panel = Focus.maybeOf(context);
    final primary = FocusManager.instance.primaryFocus;
    if (panel == null) return;
    // No focus at all counts as outside too: a row that was rebuilt under the remote (a pick changes the checked
    // row) leaves nothing focused, and Back would then reach Keith's screen and leave the player.
    if (primary != null && primary != panel && primary.ancestors.contains(panel)) return;
    _ensuring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensuring = false;
      if (!mounted || !_isTopOverlay()) return;
      final now = FocusManager.instance.primaryFocus;
      if (now != null && now != panel && now.ancestors.contains(panel)) return;
      final s = widget.state.value;
      _focusFirst(
        _startInSubs
            ? [_sub(_startSubId), _sub(null), for (final t in s.subtitles) _sub(t.id)]
            : [_audio(_startAudioId!), for (final t in s.audio) _audio(t.id)],
      );
    });
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_ensureFocus);
    for (final n in _audioNodes.values) {
      n.dispose();
    }
    for (final n in _subNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  FocusNode _audio(String id) => _audioNodes.putIfAbsent(id, () => FocusNode(debugLabel: 'ng-tracks-audio-$id'));

  /// A null [id] is the Off row.
  FocusNode _sub(String? id) =>
      _subNodes.putIfAbsent(id, () => FocusNode(debugLabel: id == null ? 'ng-tracks-sub-off' : 'ng-tracks-sub-$id'));

  /// Focuses the first candidate that is on screen (rows scrolled far away are not built).
  void _focusFirst(Iterable<FocusNode?> candidates) {
    for (final n in candidates) {
      if (n != null && n.context != null && n.canRequestFocus) {
        n.requestFocus();
        return;
      }
    }
  }

  void _goToSubtitles() {
    final s = widget.state.value;
    final selected = s.subtitles.where((t) => t.selected).firstOrNull;
    _focusFirst([_sub(selected?.id), _sub(null), for (final t in s.subtitles) _sub(t.id)]);
  }

  void _goToAudio() {
    final s = widget.state.value;
    if (s.audio.isEmpty) return;
    final selected = s.audio.where((t) => t.selected).firstOrNull;
    _focusFirst([if (selected != null) _audio(selected.id), for (final t in s.audio) _audio(t.id)]);
  }

  /// Left/Right inside a list: across to the other list, or nothing at the outer edge (no wrap).
  KeyEventResult _columnKey(KeyEvent event, {required bool audioColumn}) {
    final key = event.logicalKey;
    if (!_isLeft(key) && !_isRight(key)) return KeyEventResult.ignored;
    final across = audioColumn ? _isRight(key) : _isLeft(key);
    if (across && event is KeyDownEvent) {
      if (audioColumn) {
        _goToSubtitles();
      } else {
        _goToAudio();
      }
    }
    return KeyEventResult.handled;
  }

  Widget _trackRow({
    required Key key,
    required String label,
    required String? detail,
    required bool selected,
    required FocusNode node,
    required bool autofocus,
    required bool audioColumn,
    required VoidCallback onPressed,
  }) {
    final tokens = NgTokens.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The label (the language) is never cut: the detail gets what is left of the row and is the one to shorten.
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: NgKit.text(14, 20, tokens.textPrimary, weight: FontWeight.w600),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final labelWidth = painter.width;
        painter.dispose();
        final detailMax = (constraints.maxWidth - labelWidth - 64).clamp(0.0, 120.0);
        return _trackRowBody(
          key: key,
          label: label,
          detail: detailMax < 28 ? null : detail,
          detailMax: detailMax,
          selected: selected,
          node: node,
          autofocus: autofocus,
          audioColumn: audioColumn,
          onPressed: onPressed,
          tokens: tokens,
        );
      },
    );
  }

  Widget _trackRowBody({
    required Key key,
    required String label,
    required String? detail,
    required double detailMax,
    required bool selected,
    required FocusNode node,
    required bool autofocus,
    required bool audioColumn,
    required VoidCallback onPressed,
    required NgTokens tokens,
  }) {
    return NgRow(
      key: key,
      label: label,
      small: true,
      current: selected,
      currentFill: false,
      focusNode: node,
      autofocus: autofocus,
      // The check leads the row (as on the board) because the right end carries the track's detail.
      leading: SizedBox.square(dimension: 16, child: selected ? Center(child: NgRowEnd.check()) : null),
      end: detail == null || detail.isEmpty
          ? null
          : ConstrainedBox(
              constraints: BoxConstraints(maxWidth: detailMax),
              child: NgRowEnd.value(detail, chevron: false),
            ),
      onPressed: onPressed,
    );
  }

  Widget _audioList(NgPlayerState s) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (_, event) => _columnKey(event, audioColumn: true),
    child: NgSheetList(
      fadeColor: NgKit.playerSurface,
      children: [
        for (final t in s.audio)
          _trackRow(
            key: ValueKey('ng-tracks-audio-${t.id}'),
            label: t.label,
            detail: t.detail,
            selected: t.selected,
            node: _audio(t.id),
            autofocus: !_startInSubs && t.id == _startAudioId,
            audioColumn: true,
            onPressed: () => widget.commands.selectAudio(t.id),
          ),
      ],
    ),
  );

  Widget _subtitleList(NgPlayerState s) {
    final anySelected = s.subtitles.any((t) => t.selected);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) => _columnKey(event, audioColumn: false),
      child: NgSheetList(
        fadeColor: NgKit.playerSurface,
        children: [
          _trackRow(
            key: const ValueKey('ng-tracks-sub-off'),
            label: NgPanelStrings.subtitlesOff,
            detail: null,
            selected: !anySelected,
            node: _sub(null),
            autofocus: _startInSubs && _startSubId == null,
            audioColumn: false,
            onPressed: () => widget.commands.selectSubtitle(null),
          ),
          for (final t in s.subtitles)
            _trackRow(
              key: ValueKey('ng-tracks-sub-${t.id}'),
              label: t.label,
              detail: t.detail,
              selected: t.selected,
              node: _sub(t.id),
              autofocus: _startInSubs && t.id == _startSubId,
              audioColumn: false,
              onPressed: () => widget.commands.selectSubtitle(t.id),
            ),
        ],
      ),
    );
  }

  /// A fine-tune row (icon, label, current value, chevron); the command gets the row's own context.
  Widget _tuneRow(String label, String icon, String? value, void Function(BuildContext context) open) => Builder(
    builder: (rowContext) => NgRow(
      label: label,
      icon: icon,
      small: true,
      end: value == null ? NgRowEnd.chevron() : NgRowEnd.value(value),
      onPressed: () => open(rowContext),
    ),
  );

  Widget _body(BuildContext context, NgPlayerState s) {
    final tokens = NgTokens.of(context);
    final commands = widget.commands;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Title 20/26 at 24 in, 16 down; the line under it says what is playing.
        Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 0), child: NgPanelTitle(NgPanelStrings.tracksTitle)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            NgPanelStrings.tracksSubtitle(s.title, s.versionLabel),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500),
          ),
        ),
        const SizedBox(height: 16),
        // Group labels at y 76 of the sheet, over the columns (12 in, 228 wide, 20 apart).
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Padding(padding: const EdgeInsets.only(left: 12), child: NgGroupLabel(NgPanelStrings.audio)),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Padding(padding: const EdgeInsets.only(left: 12), child: NgGroupLabel(NgPanelStrings.subtitles)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        // Rows from y 97 of the sheet at a 34 pitch.
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _audioList(s)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 9.5),
                  child: SizedBox(width: 1, child: ColoredBox(color: Color(0x10FFFFFF))),
                ),
                Expanded(child: _subtitleList(s)),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 10, 24, 10),
          child: SizedBox(height: 1, child: ColoredBox(color: Color(0x14FFFFFF))),
        ),
        Padding(padding: const EdgeInsets.only(left: 24), child: NgGroupLabel(NgPanelStrings.fineTune)),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            children: [
              _tuneRow(NgPanelStrings.subtitleTiming, 'clock', s.fineTune.subtitleTiming, commands.openSubtitleTiming),
              _tuneRow(NgPanelStrings.sizeAndStyle, 'text', s.fineTune.subtitleStyle, commands.openSubtitleStyle),
              _tuneRow(NgPanelStrings.audioTiming, 'audio', s.fineTune.audioTiming, commands.openAudioTiming),
              if (s.fineTune.secondSubtitle != null)
                _tuneRow(NgPanelStrings.secondSubtitle, 'sub', s.fineTune.secondSubtitle, commands.openSecondSubtitle),
              _tuneRow(NgPanelStrings.findSubtitlesOnline, 'search', null, commands.findSubtitles),
              // The rare tools (files, shared subtitles, external audio, replay, AI, attach to server).
              _tuneRow(NgPanelStrings.moreSubtitleOptions, 'more', null, commands.openSubtitleOptions),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        right: 0,
        top: 0,
        bottom: 0,
        width: NgTracksSheet.width,
        child: NgSurfaceBox(
          sheet: true,
          over: NgSurfaceOver.video,
          child: ValueListenableBuilder<NgPlayerState>(
            valueListenable: widget.state,
            builder: (context, s, _) => _body(context, s),
          ),
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------------------------------------------
// 2. Up Next card (S2 player-upnext)
// ---------------------------------------------------------------------------------------------------------------

/// The Up Next card: the next episode's still, heading, title and length, "Play in N s" (focused, with the
/// countdown as a thin bar) and "Watch credits". OK on Play plays the next one; Watch credits and Back dismiss.
/// The caller rebuilds it with a new [NgUpNext] each second and places it with [positioned].
class NgUpNextCard extends StatelessWidget {
  const NgUpNextCard({
    super.key,
    required this.upNext,
    required this.onPlay,
    required this.onDismiss,
    this.playFocusNode,
    this.dismissFocusNode,
    this.backDismisses = true,
    this.playLabel,
    this.image,
  });

  /// A card driven by the player's commands (the preview and tests).
  NgUpNextCard.commands({
    Key? key,
    required NgUpNext upNext,
    required NgPlayerCommands commands,
    Widget Function(BuildContext context, String path)? image,
  }) : this(key: key, upNext: upNext, onPlay: commands.playNext, onDismiss: commands.dismissUpNext, image: image);

  final NgUpNext upNext;

  /// OK on the Play pill, and OK on "Watch credits".
  final VoidCallback onPlay;
  final VoidCallback onDismiss;

  /// Keith's prompt owns these nodes (its countdown and focus rules stay in charge).
  final FocusNode? playFocusNode;
  final FocusNode? dismissFocusNode;

  /// Back closes the card. The app's own prompt leaves Back to the player screen (Back leaves, as before).
  final bool backDismisses;

  /// The Play pill's words when there is no countdown ("Play next"); null shows "Play in N s".
  final String? playLabel;

  /// Builds the still for a server image path.
  final Widget Function(BuildContext context, String path)? image;

  /// The board: x 444 to 920, y 368 to 499 on 960 x 540.
  static const double width = 476;
  static const double height = 131;
  static const double marginRight = 40;
  static const double marginBottom = 41;

  /// Anchors [card] to the right and bottom of [canvas] with the board's margins, for the caller's Stack.
  static Widget positioned(BuildContext context, Size canvas, Widget card) => Positioned(
    left: canvas.width - marginRight - width,
    top: canvas.height - marginBottom - height,
    width: width,
    height: height,
    child: card,
  );

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final stillPath = upNext.stillPath;
    final still = stillPath == null ? null : image?.call(context, stillPath);
    final total = upNext.totalSeconds;
    final fraction = total <= 0 ? 0.0 : (upNext.secondsLeft / total).clamp(0.0, 1.0).toDouble();
    final length = upNext.length;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final card = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      child: NgBox(
        width: width,
        height: height,
        padding: const EdgeInsets.all(16),
        decoration: ShapeDecoration(
          color: NgKit.playerSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: NgKit.surfaceLine),
          ),
          shadows: NgKit.surfaceShadow,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 176,
                height: 99,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: tokens.placeholder),
                    ?still,
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    upNext.heading,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500),
                  ),
                  Text(
                    upNext.title,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: NgKit.text(16, 20, tokens.textPrimary, weight: FontWeight.w700),
                  ),
                  if (length != null)
                    Text(
                      [
                        NgPanelStrings.length(length),
                        if (upNext.quality case final q? when q.isNotEmpty) q,
                      ].join(' · '),
                      maxLines: 1,
                      softWrap: false,
                      style: NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500, tabular: true),
                    ),
                  const Spacer(),
                  // Scales down instead of overflowing if a long count does not fit beside the still.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: NgPillRow(
                      inset: 0,
                      gap: 14,
                      blockVertical: true,
                      children: [
                        _CountdownPill(
                          label: playLabel ?? NgPanelStrings.playIn(upNext.secondsLeft < 0 ? 0 : upNext.secondsLeft),
                          fraction: playLabel != null ? 0 : fraction,
                          focusNode: playFocusNode,
                          onPressed: onPlay,
                        ),
                        NgPill(label: NgPanelStrings.watchCredits, focusNode: dismissFocusNode, onPressed: onDismiss),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // Fades in over 160 ms (TV-SPEC §15); at once when motion is frozen or reduced.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: NgKit.debugFreezeMotion || reduce ? Duration.zero : const Duration(milliseconds: 160),
      builder: (context, value, child) => Opacity(opacity: value, child: child),
      // Back dismisses the card by key (acting on the release) and as the system's own Back; never the player.
      child: backDismisses ? BackKeyOwner(onBack: onDismiss, child: card) : card,
    );
  }
}

/// The Play pill of the Up Next card: the kit pill with a 2 dp bar inside it that runs out with the countdown.
class _CountdownPill extends StatelessWidget {
  const _CountdownPill({required this.label, required this.fraction, required this.onPressed, this.focusNode});

  final String label;
  final FocusNode? focusNode;

  /// The part of the countdown that is left, 0 to 1.
  final double fraction;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => NgPressable(
    autofocus: focusNode == null,
    focusNode: focusNode,
    onPressed: onPressed,
    semanticLabel: label,
    builder: (context, state) {
      final tokens = NgTokens.of(context);
      final grown = state.focused && !state.pressed && !state.disabled;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          NgPillView(label: label, icon: 'play', state: state),
          // The bar follows the pill's own focus scale (same scale, edge, time and curve).
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedScale(
                scale: grown ? tokens.focus.buttonScale : 1,
                alignment: Alignment.centerLeft,
                duration: tokens.focusMove,
                curve: NgKit.ease,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 5),
                    child: NgBar(fraction: fraction, height: 2),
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

// ---------------------------------------------------------------------------------------------------------------
// 3. Chapter and queue strip (S3 ply-02)
// ---------------------------------------------------------------------------------------------------------------

/// The chapter and queue strip that replaces the controls' button row: tabs Chapters / Up next, a row of
/// landscape cards with name and time, the timeline with a gap at every chapter start, and the hints line.
/// It fills its parent and anchors everything to the bottom (board y on 540: tabs 268, cards 306, timeline 452,
/// times 464, hints 493). The scrims, logo and clock stay the controls' own.
class NgChapterStrip extends StatefulWidget {
  const NgChapterStrip({super.key, required this.state, required this.commands, required this.onClose, this.image});

  final ValueListenable<NgPlayerState> state;
  final NgPlayerCommands commands;

  /// Down or Back, and after OK on a card: back to the controls.
  final VoidCallback onClose;

  /// Builds a chapter still or queue thumb for a server image path.
  final Widget Function(BuildContext context, String path)? image;

  static const double cardWidth = 144;
  static const double cardHeight = 81;
  static const double pitch = 156;
  static const double left = 48;

  @override
  State<NgChapterStrip> createState() => _NgChapterStripState();
}

class _NgChapterStripState extends State<NgChapterStrip> {
  static const int _chaptersTab = 0;
  static const int _queueTab = 1;

  /// The focused card keeps the third slot (x 360, as on the board) until the row runs out.
  static const int _anchorSlot = 2;

  int _tab = _chaptersTab;
  final List<int> _index = [0, 0];
  final List<FocusNode> _tabNodes = [
    FocusNode(debugLabel: 'ng-strip-tab-chapters'),
    FocusNode(debugLabel: 'ng-strip-tab-upnext'),
  ];
  final List<Map<int, FocusNode>> _cardNodes = [{}, {}];
  final List<ScrollController?> _scrolls = [null, null];
  bool _cardFocused = false;
  double _width = 960;

  @override
  void initState() {
    super.initState();
    final s = widget.state.value;
    final playing = s.chapterAt(s.position);
    final at = playing == null ? -1 : s.chapters.indexOf(playing);
    _index[_chaptersTab] = at < 0 ? 0 : at;
    _tab = s.chapters.isEmpty && s.queue.isNotEmpty ? _queueTab : _chaptersTab;
    FocusManager.instance.addListener(_ensureFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeFocus());
  }

  bool _ensuring = false;

  bool get _focusInside => _tabNodes.any((n) => n.hasFocus) || _cardNodes.any((m) => m.values.any((n) => n.hasFocus));

  /// A card's autofocus only works when nothing in the scope holds focus; on the device Keith's screen node still
  /// does while the strip opens, so Back went past the strip and left the player. The strip takes focus onto the
  /// playing chapter (or its tab when the row is empty) itself, now and whenever nothing inside it has focus.
  void _ensureFocus() {
    if (!mounted || _ensuring || _focusInside) return;
    _ensuring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensuring = false;
      _takeFocus();
    });
  }

  void _takeFocus() {
    if (!mounted || _focusInside) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (OverlaySheetController.maybeOf(context)?.isOpen == true) return;
    final tab = _shownTab;
    final count = _count(widget.state.value, tab);
    final node = count == 0 ? _tabNodes[tab] : _card(tab, _index[tab].clamp(0, count - 1));
    if (node.context != null) node.requestFocus();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_ensureFocus);
    for (final n in _tabNodes) {
      n.dispose();
    }
    for (final map in _cardNodes) {
      for (final n in map.values) {
        n.dispose();
      }
    }
    for (final c in _scrolls) {
      c?.dispose();
    }
    super.dispose();
  }

  int _count(NgPlayerState s, int tab) => tab == _chaptersTab ? s.chapters.length : s.queue.length;

  /// The tab on screen: Up next only exists while the queue is not empty.
  int get _shownTab => _tab == _queueTab && widget.state.value.queue.isEmpty ? _chaptersTab : _tab;

  FocusNode _card(int tab, int i) => _cardNodes[tab].putIfAbsent(
    i,
    () => FocusNode(debugLabel: tab == _chaptersTab ? 'ng-strip-chapter-${i + 1}' : 'ng-strip-queue-${i + 1}'),
  );

  double _offsetFor(int i, int count) {
    // 48 before the first card, 48 after the last (36 + the last card's 12 gap).
    final max = NgChapterStrip.left + count * NgChapterStrip.pitch + 36 - _width;
    final want = (i - _anchorSlot) * NgChapterStrip.pitch;
    if (max <= 0 || want <= 0) return 0;
    return want > max ? max : want;
  }

  ScrollController _controller(int tab, int count) =>
      _scrolls[tab] ??= ScrollController(initialScrollOffset: _offsetFor(_index[tab], count));

  void _scrollTo(int tab, int i, int count, {required bool animate}) {
    final c = _scrolls[tab];
    if (c == null || !c.hasClients) return;
    final target = _offsetFor(i, count);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!animate || reduce) {
      c.jumpTo(target);
    } else {
      c.animateTo(target, duration: NgTokens.of(context).rowScroll, curve: Curves.easeOutCubic);
    }
  }

  void _selectTab(int tab) {
    if (tab == _tab) return;
    // The list of the tab coming in is not mounted: give it a fresh controller at its own card.
    _scrolls[tab]?.dispose();
    _scrolls[tab] = null;
    setState(() => _tab = tab);
  }

  void _move(int delta, {required bool animate}) {
    final tab = _shownTab;
    final count = _count(widget.state.value, tab);
    final next = _index[tab] + delta;
    if (next < 0 || next >= count) return; // no wrap
    final node = _card(tab, next);
    if (node.context == null) return; // a held key outran the scroll; the next repeat gets there
    setState(() => _index[tab] = next);
    node.requestFocus();
    _scrollTo(tab, next, count, animate: animate);
  }

  void _enterCards(int tab) {
    final count = _count(widget.state.value, tab);
    if (count == 0) return;
    if (_index[tab] >= count) _index[tab] = count - 1;
    if (tab != _shownTab) {
      _selectTab(tab);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _card(tab, _index[tab]).requestFocus();
      });
    } else {
      _card(tab, _index[tab]).requestFocus();
    }
  }

  KeyEventResult _onCardsKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final down = event is KeyDownEvent;
    if (_isLeft(key) || _isRight(key)) {
      if (down || event is KeyRepeatEvent) _move(_isLeft(key) ? -1 : 1, animate: down);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      if (down) _tabNodes[_shownTab].requestFocus();
      return KeyEventResult.handled;
    }
    // Back is owned by the strip's BackKeyOwner (key and system back, one action per press).
    if (key.isBackKey) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowDown) {
      if (down) widget.onClose();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onTabsKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final down = event is KeyDownEvent;
    final tabCount = widget.state.value.queue.isEmpty ? 1 : 2;
    final focused = _tabNodes[_queueTab].hasFocus ? _queueTab : _chaptersTab;
    if (_isLeft(key) || _isRight(key)) {
      if (down) {
        final next = focused + (_isLeft(key) ? -1 : 1);
        if (next >= 0 && next < tabCount) _tabNodes[next].requestFocus();
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (down) {
        if (_count(widget.state.value, focused) == 0) {
          widget.onClose();
        } else {
          _enterCards(focused);
        }
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) return KeyEventResult.handled;
    return KeyEventResult.ignored;
  }

  Widget _art(BuildContext context, String? path, Widget fallback) {
    final built = path == null ? null : widget.image?.call(context, path);
    return built ?? fallback;
  }

  Widget _cardAt(BuildContext context, NgPlayerState s, int tab, int i, {required bool hours}) {
    final tokens = NgTokens.of(context);
    void focused() {
      if (mounted && _index[tab] != i) setState(() => _index[tab] = i);
    }

    final dimmed = _cardFocused && i != _index[tab];
    if (tab == _chaptersTab) {
      final c = s.chapters[i];
      return _StripCard(
        focusNode: _card(tab, i),
        autofocus: i == _index[tab],
        title: NgPanelStrings.chapterName(i + 1, c.title),
        line: NgPanelStrings.clock(c.start, hours: hours),
        dimmed: dimmed,
        onFocused: focused,
        art: _art(
          context,
          c.thumbPath,
          Center(
            child: Text(
              '${i + 1}',
              style: NgKit.text(22, 26, tokens.textTertiary, weight: FontWeight.w700, tabular: true),
            ),
          ),
        ),
        onPressed: () {
          widget.commands.seekTo(c.start);
          widget.onClose();
        },
      );
    }
    final q = s.queue[i];
    return _StripCard(
      focusNode: _card(tab, i),
      autofocus: i == _index[tab],
      title: q.title,
      line: q.subtitle,
      dimmed: dimmed,
      onFocused: focused,
      art: _art(context, q.thumbPath, Center(child: NgGlyph('queue', size: 22, color: tokens.textTertiary))),
      onPressed: () {
        widget.commands.playQueueEntry(q.id);
        widget.onClose();
      },
    );
  }

  @override
  Widget build(BuildContext context) => BackKeyOwner(onBack: widget.onClose, child: _strip(context));

  Widget _strip(BuildContext context) => ValueListenableBuilder<NgPlayerState>(
    valueListenable: widget.state,
    builder: (context, s, _) => LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        final tokens = NgTokens.of(context);
        final tab = _shownTab;
        final count = _count(s, tab);
        if (count > 0 && _index[tab] >= count) _index[tab] = count - 1;
        final hours = s.duration.inHours > 0;
        final total = s.duration.inMilliseconds;
        final fraction = total <= 0 ? 0.0 : (s.position.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
        final left = s.duration - s.position;
        final timeStyle = NgKit.text(13, 18, tokens.textPrimary, weight: FontWeight.w600, tabular: true);
        return Stack(
          children: [
            // Tabs at (42, 268): 32 tall boxes, 12 apart.
            Positioned(
              left: 42,
              bottom: 240,
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onTabsKey,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NgTab(
                      label: NgPanelStrings.chapters,
                      count: '${s.chapters.length}',
                      chosen: tab == _chaptersTab,
                      focusNode: _tabNodes[_chaptersTab],
                      onSelected: () => _selectTab(_chaptersTab),
                    ),
                    if (s.queue.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      NgTab(
                        label: NgPanelStrings.upNext,
                        count: '${s.queue.length}',
                        chosen: tab == _queueTab,
                        focusNode: _tabNodes[_queueTab],
                        onSelected: () => _selectTab(_queueTab),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Cards 144 x 81 at a 156 pitch from (48, 306); 16 of room above for the ring and scale.
            if (count > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 94,
                height: 156,
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onKeyEvent: _onCardsKey,
                  onFocusChange: (focused) {
                    if (mounted && focused != _cardFocused) setState(() => _cardFocused = focused);
                  },
                  child: ListView.builder(
                    key: ValueKey('ng-strip-list-$tab'),
                    controller: _controller(tab, count),
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    clipBehavior: Clip.none,
                    padding: const EdgeInsets.only(left: NgChapterStrip.left, right: 36, top: 16),
                    itemExtent: NgChapterStrip.pitch,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(NgChapterStrip.pitch * 2),
                    itemCount: count,
                    itemBuilder: (context, i) => Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: NgChapterStrip.cardWidth,
                        child: _cardAt(context, s, tab, i, hours: hours),
                      ),
                    ),
                  ),
                ),
              ),
            // Timeline x 56 to 904, y 452 to 458 (knob centred on y 455).
            Positioned(
              left: 56,
              right: 56,
              bottom: 78,
              height: 14,
              child: CustomPaint(
                painter: _StripTimelinePainter(
                  fraction: fraction,
                  marks: [
                    if (total > 0)
                      for (final c in s.chapters) c.start.inMilliseconds / total,
                  ],
                  track: const Color(0x3DF5F7FA),
                  played: tokens.accent,
                  knob: tokens.textPrimary,
                ),
              ),
            ),
            // Times at y 464.
            Positioned(
              left: 56,
              bottom: 58,
              child: Text(NgPanelStrings.clock(s.position, hours: hours), style: timeStyle),
            ),
            Positioned(
              right: 56,
              bottom: 58,
              child: Text(
                NgPanelStrings.remaining(left.isNegative ? Duration.zero : left, hours: hours),
                style: timeStyle,
              ),
            ),
            // Hints at (56, 493).
            Positioned(
              left: 56,
              bottom: 29,
              child: NgKeyHints([
                (NgPanelStrings.keyOk, tab == _chaptersTab ? NgPanelStrings.jumpsThere : NgPanelStrings.playsIt),
                (NgPanelStrings.keyDown, NgPanelStrings.backToControls),
              ]),
            ),
          ],
        );
      },
    ),
  );
}

/// A landscape card of the strip with its two caption lines. Focused: the 4 dp ring with the dark keyline,
/// scale 1.04 and the card lift; the other cards of the row dim while one is focused (S3-KIT §2.20).
class _StripCard extends StatelessWidget {
  const _StripCard({
    required this.focusNode,
    required this.autofocus,
    required this.title,
    required this.art,
    required this.dimmed,
    required this.onPressed,
    required this.onFocused,
    this.line,
  });

  final FocusNode focusNode;
  final bool autofocus;
  final String title;
  final String? line;
  final Widget art;
  final bool dimmed;
  final VoidCallback onPressed;
  final VoidCallback onFocused;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final radius = BorderRadius.circular(tokens.landscapeRadius);
    return NgPressable(
      focusNode: focusNode,
      autofocus: autofocus,
      onPressed: onPressed,
      onFocusChange: (focused) {
        if (focused) onFocused();
      },
      semanticLabel: line == null ? title : '$title, $line',
      builder: (context, state) {
        final hot = state.ringed;
        final grown = state.focused && !state.pressed && !reduce;
        final dim = dimmed && !hot;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedScale(
              scale: grown ? tokens.focus.landscapeCardScale : 1,
              duration: tokens.focusMove,
              curve: NgKit.ease,
              child: SizedBox(
                width: NgChapterStrip.cardWidth,
                height: NgChapterStrip.cardHeight,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: tokens.placeholder,
                    shape: RoundedRectangleBorder(
                      borderRadius: radius,
                      side: hot
                          ? BorderSide(
                              color: tokens.focus.ring,
                              width: tokens.focus.cardRingWidth,
                              strokeAlign: BorderSide.strokeAlignOutside,
                            )
                          : BorderSide.none,
                    ),
                    shadows: hot && !state.pressed ? NgKit.cardLift : const [],
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        art,
                        if (dim)
                          ColoredBox(
                            color: const Color(0xFF000000).withValues(alpha: 1 - tokens.focus.rowMateBrightness),
                          ),
                        if (hot && tokens.focus.cardKeylineWidth > 0)
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              shape: RoundedRectangleBorder(
                                borderRadius: radius,
                                side: BorderSide(color: tokens.focus.cardKeyline, width: tokens.focus.cardKeylineWidth),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // The focused card's caption sits 5 lower, clear of the ring (as on the board).
            Transform.translate(
              offset: Offset(0, hot ? 5 : 0),
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: NgKit.text(
                        13,
                        16,
                        dim ? tokens.textSecondary : tokens.textPrimary,
                        weight: hot ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                    if (line != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        line!,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: NgKit.text(
                          12,
                          16,
                          dim ? tokens.textTertiary : tokens.textSecondary,
                          weight: FontWeight.w500,
                          tabular: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The strip's timeline: a 6 dp rounded line cut by a 2 dp gap at every chapter start, the played part in
/// apricot, and a 14 dp knob.
class _StripTimelinePainter extends CustomPainter {
  _StripTimelinePainter({
    required this.fraction,
    required this.marks,
    required this.track,
    required this.played,
    required this.knob,
  });

  final double fraction;

  /// Chapter starts as fractions of the length.
  final List<double> marks;
  final Color track;
  final Color played;
  final Color knob;

  static const double _line = 6;
  static const double _gap = 2;
  static const double _knob = 14;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final cy = size.height / 2;
    final top = cy - _line / 2;
    final bottom = cy + _line / 2;
    const radius = Radius.circular(_line / 2);
    final inner = [
      for (final m in marks)
        if (m > 0 && m < 1) m,
    ]..sort();
    final cuts = <double>[0, ...inner, 1];
    final px = fraction.clamp(0.0, 1.0) * w;
    final trackPaint = Paint()..color = track;
    final playedPaint = Paint()..color = played;
    for (var i = 0; i < cuts.length - 1; i++) {
      final a = cuts[i] * w + (i == 0 ? 0 : _gap / 2);
      final b = cuts[i + 1] * w - (i + 1 == cuts.length - 1 ? 0 : _gap / 2);
      if (b <= a) continue;
      canvas.drawRRect(RRect.fromLTRBR(a, top, b, bottom, radius), trackPaint);
      if (px > a) {
        canvas.drawRRect(RRect.fromLTRBR(a, top, px < b ? px : b, bottom, radius), playedPaint);
      }
    }
    canvas.drawCircle(
      Offset(px, cy + 1),
      _knob / 2,
      Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(Offset(px, cy), _knob / 2, Paint()..color = knob);
  }

  @override
  bool shouldRepaint(_StripTimelinePainter old) =>
      old.fraction != fraction ||
      old.track != track ||
      old.played != played ||
      old.knob != knob ||
      !listEquals(old.marks, marks);
}
