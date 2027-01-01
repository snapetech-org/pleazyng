import '../../../services/settings_service.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../focus/back_press.dart' show SystemBackHandler;
import '../../../focus/dpad_navigator.dart';
import '../../../focus/transport_keys.dart';
import '../../../services/scrub_preview_source.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_capsule.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_pressable.dart';
import '../theme/ng_obsidian.dart';
import '../theme/ng_tokens.dart';
import 'ng_player_scrim.dart';
import '../../core/player/ng_player_model.dart';
import '../../../i18n/strings.g.dart';

/// Every user-facing string of the player overlay, in English. To be moved to i18n.
abstract final class NgPlayerStrings {
  static String get play => t.ng.s3c.player.osd.play;
  static String get pause => t.ng.s3c.player.osd.pause;
  static String get back10 => t.ng.s3c.player.osd.back10;
  static String get forward30 => t.ng.s3c.player.osd.forward30;
  static String get audioAndSubtitles => t.ng.s3c.player.osd.audioAndSubtitles;
  static String get chapters => t.ng.s3c.player.osd.chapters;
  static String get episodes => t.ng.s3c.player.osd.episodes;
  static String get more => t.ng.s3c.player.osd.more;
  static String get previous => t.ng.s3c.player.osd.previous;
  static String get next => t.ng.s3c.player.osd.next;
  static String get stop => t.ng.s3c.player.osd.stop;
  static String get timeline => t.ng.s3c.player.osd.timeline;
  static String get skipIntro => t.ng.s3c.player.osd.skipIntro;
  static String get skipRecap => t.ng.s3c.player.osd.skipRecap;
  static String get skipCredits => t.ng.s3c.player.osd.skipCredits;
  static String get skipAd => t.ng.s3c.player.osd.skipAd;
  static String get paused => t.ng.s3c.player.osd.paused;
  static String get playing => t.ng.s3c.player.osd.playing;
  static String get am => t.ng.s3c.player.osd.am;
  static String get pm => t.ng.s3c.player.osd.pm;

  /// "Version · 4K".
  static String version(String label) => t.ng.s3c.player.osd.version(label: label);

  /// "7 · The Tree of Souls".
  static String chapter(int number, String title) => ngChapterLabel(number, title);

  static String skip(NgSkipKind kind) => switch (kind) {
    NgSkipKind.intro => skipIntro,
    NgSkipKind.recap => skipRecap,
    NgSkipKind.credits => skipCredits,
    NgSkipKind.commercial => skipAd,
  };

  /// "+30 s" / "−10 s".
  static String seekStep(int seconds) => seconds < 0 ? '−${-seconds} s' : '+$seconds s';

  /// The time left, with a minus sign: "−1:29:20".
  static String remaining(String time) => t.ng.s3c.player.osd.remaining(time: time);

  /// "8:58 PM".
  static String clock(int hour12, String minutes, {required bool afternoon}) =>
      '$hour12:$minutes ${afternoon ? pm : am}';

  /// "Ends 10:27 PM".
  static String ends(String time) => t.ng.s3c.player.osd.ends(time: time);

  /// The seek hint: "Back returns to 1:12:40".
  static String backReturnsTo(String time) => t.ng.s3c.player.osd.backReturnsTo(time: time);
}

/// "1:12:40", or "4:05" under an hour ([hours] forces the hour field so both ends of a long film match).
String ngPlayerTime(Duration d, {bool hours = false}) {
  final total = d.isNegative ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final ss = (total % 60).toString().padLeft(2, '0');
  if (h > 0 || hours) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// "8:58 PM", or "20:58" when the system clock is set to 24 hours ([is24Hour]).
String ngPlayerClock(DateTime time, {bool is24Hour = false}) {
  final minutes = time.minute.toString().padLeft(2, '0');
  if (is24Hour) return '${time.hour.toString().padLeft(2, '0')}:$minutes';
  final hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return NgPlayerStrings.clock(hour12, minutes, afternoon: time.hour >= 12);
}

/// "Ends 10:27 PM" (or "Ends 22:27"): [now] plus what is left.
String ngPlayerEnds(DateTime now, Duration remaining, {bool is24Hour = false, double rate = 1}) {
  final speed = rate.isFinite && rate > 0 ? rate : 1.0;
  final wall = remaining.isNegative
      ? Duration.zero
      : Duration(microseconds: (remaining.inMicroseconds / speed).round());
  return NgPlayerStrings.ends(ngPlayerClock(now.add(wall), is24Hour: is24Hour));
}

/// Where a Previous / Next chapter key lands: the start of the next chapter, or (going back) the start of the
/// chapter playing, or the previous one when less than 3 s into it; the very start of the title when no chapter
/// lies behind. Null when there is nothing to jump to (the last chapter going forward, already at the start).
/// [index] is the chapter's place in [chapters], for its name.
({Duration target, int? index})? ngPlayerChapterStep(
  List<NgPlayerChapter> chapters,
  Duration position, {
  required bool forward,
}) {
  if (chapters.isEmpty) return null;
  if (forward) {
    for (var i = 0; i < chapters.length; i++) {
      if (chapters[i].start > position) return (target: chapters[i].start, index: i);
    }
    return null;
  }
  const restart = Duration(seconds: 3);
  for (var i = chapters.length - 1; i >= 0; i--) {
    if (position > chapters[i].start + restart) return (target: chapters[i].start, index: i);
  }
  if (position > const Duration(milliseconds: 500)) return (target: Duration.zero, index: null);
  return null;
}

/// The seek step for a key held this long: 10 s, 30 s after 1 s, 60 s after 3 s.
Duration ngPlayerSeekStep(Duration held) {
  if (held >= const Duration(seconds: 3)) return const Duration(seconds: 60);
  if (held >= const Duration(seconds: 1)) return const Duration(seconds: 30);
  return const Duration(seconds: 10);
}

/// Board positions of the player overlay (player-osd, player-seek, player-skip, ply-01; 960 x 540 dp, px / 2).
/// Left and top values are board numbers. Everything named "...Up" is a distance from the canvas bottom to the
/// part's top (or centre), everything named "...Right" a distance from the canvas right edge, so the overlay
/// lays out on any canvas (1200 x 675 on TV).
abstract final class NgPlayerLayout {
  /// Logo and facts line (board x 96 px).
  static const double left = 40;

  /// The logo sits bottom-left in a 220 x 40 box whose bottom is y 68 (board logo y 65 to 135 px).
  static const double logoTop = 27;
  static const Size logoBox = Size(220, 40);
  static const double factsTop = 73;

  /// Clock right edge x 920, lines centred on y 29 and y 46.
  static const double clockRight = 40;
  static const double clockTop = 22;

  /// The timeline runs x 56 to (width - 56); pills start and end on the same edges.
  static const double lineInset = 40;
  static const double lineHeight = 4;
  static const double focusedLineHeight = 5;
  static const double knob = 9;
  static const double focusedKnob = 12.5;
  static const double chapterGap = 2;

  /// Chapter name top y 404, line centre y 432.5, times top y 442, button row centre y 482.
  static const double chapterNameUp = 128;
  static const double lineCentreUp = 101;
  static const double timesUp = 90;
  static const double rowCentreUp = 45;
  static const double pillHeight = 34;

  /// S5 transport: quiet rounded rectangles 34 tall (mockup 54 px), 36 wide, the play button 46 wide, 7.5 apart.
  static const double transport = 34;
  static const double transportWidth = 36;
  static const double playSize = 34;
  static const double playWidth = 46;
  static const double transportGap = 7.5;

  /// The soft shadow under text laid straight on the picture (the mockup's 0 2 14 black .82).
  static const List<Shadow> textShadow = [Shadow(color: Color(0xD1000000), blurRadius: 7, offset: Offset(0, 1.5))];

  /// The dark glass under every control that sits on the picture (G1: the 8.5% white rest fill alone vanishes on
  /// bright video): black-blue at .58, the rest fill and its hairline over it.
  static const Color glass = Color(0x940A0C10);

  /// Centre offset from the canvas middle of transport slot [k] (0 = play, -1 = back 10, 1 = forward 30, ...).
  static double slot(int k) => k == 0
      ? 0
      : k.sign * (playWidth / 2 + transportGap + transportWidth / 2 + (k.abs() - 1) * (transportWidth + transportGap));

  /// Seeking: the thumbnail y 260 to 368, its time pill y 380 to 410. The line and its times are the controls' own.
  static const Size thumb = Size(192, 108);
  static const double thumbRadius = 12;
  static const double thumbRing = 2;
  static const double thumbUp = 280;
  static const double seekPillUp = 160;
  static const double seekPillHeight = 30;
  static const double safeSide = 48;

  /// Skip pill: right edge on the safe line, y 384 to 420.
  static const double skipRight = 48;
  static const double skipUp = 156;
  static const double skipLift = 40;

  /// ply-01: top-centre pill 36 tall at y 27; the notice pill 32 tall ending 48 from the right.
  static const double feedbackTop = 27;
  static const double feedbackHeight = 36;
  static const double noticeRight = 48;
  static const double noticeHeight = 32;

  /// With the controls shown the notice drops under the clock block (not on a board).
  static const double noticeTopUnderClock = 62;

  static const double bottomScrim = 290;
  static const double topScrim = 150;

  static const Duration hideAfter = Duration(seconds: 5);

  /// While paused the controls stay longer: nobody is watching the picture, they are deciding.
  static const Duration pausedHideAfter = Duration(seconds: 10);

  /// The skip pill is offered for this long, then fades; any D-pad press brings it back.
  static const Duration skipFadeAfter = Duration(seconds: 6);

  /// The pause scrim (gentle: 40% black) over the paused picture, and the width of the synopsis under the title.
  static const double pauseScrim = .40;
  static const double pauseSummaryWidth = 560;
  static const double pauseSummaryTop = 102;
  static const Duration seekCommitAfter = Duration(milliseconds: 600);
  static const Duration feedbackTime = Duration(milliseconds: 1200);
  static const Duration fade = Duration(milliseconds: 150);

  /// The knob glides this long to the next seek step, a little longer than the remote's repeat while a key is held.
  static const Duration seekGlide = Duration(milliseconds: 120);
  static const Duration pillFade = Duration(milliseconds: 160);
}

enum _Mode { hidden, controls, seeking }

/// The TV player overlay (TV-SPEC §12, S3-SPEC §8.1 ply-01): laid over the video, transparent where nothing
/// shows. Hidden until OK, Play/Pause or Down shows the controls; Left/Right while hidden seek on a bare line
/// with a thumbnail; the skip pill and the feedback pills show in any mode. It reads [state] and calls
/// [commands]; panels are opened through [onOpenChapters], [onOpenTracks] and the commands.
class NgPlayerOsd extends StatefulWidget {
  const NgPlayerOsd({
    super.key,
    required this.state,
    required this.commands,
    this.sheetLayer,
    this.suspendFocusReclaim = false,
    this.sheetReplacesControls = false,
    this.image,
    this.scrubFrameAt,
    this.now = _wallClock,
    this.onDismissSkip,
    this.statistics,
    this.onOpenChapters,
    this.onOpenTracks,
  });

  final ValueListenable<NgPlayerState> state;
  final NgPlayerCommands commands;
  final VoidCallback? onDismissSkip;
  final Widget Function(bool controlsVisible)? statistics;

  /// A panel drawn over the overlay (chapters strip, Audio & subtitles). While it is non-null the overlay takes
  /// no focus; when it goes away focus returns to the pill that opened it.
  final Widget? sheetLayer;

  /// A panel of the host (the tracks panel) is open above the overlay and owns the remote: do not take focus back.
  final bool suspendFocusReclaim;

  /// The sheet draws its own timeline and hints (the chapter strip): the controls under it step aside.
  final bool sheetReplacesControls;

  /// Resolves the clear logo at a server path (max 220 x 40, bottom-left). Null, or no logo: the title in text.
  final Widget Function(BuildContext context, String path)? image;

  /// Optional scrub preview frame provider supporting both Plex [BytesScrubFrame] and Jellyfin/Emby [SheetScrubFrame].
  final ScrubFrame? Function(Duration at)? scrubFrameAt;

  /// The wall clock (tests fix it).
  final DateTime Function() now;
  final VoidCallback? onOpenChapters;
  final VoidCallback? onOpenTracks;

  static DateTime _wallClock() => DateTime.now();

  @override
  State<NgPlayerOsd> createState() => _NgPlayerOsdState();
}

class _NgPlayerOsdState extends State<NgPlayerOsd> with SingleTickerProviderStateMixin {
  final FocusNode _rootNode = FocusNode(debugLabel: 'ng-player-osd');
  final FocusNode _playNode = FocusNode(debugLabel: 'ng-player-play');
  final FocusNode _back10Node = FocusNode(debugLabel: 'ng-player-back10');
  final FocusNode _forward30Node = FocusNode(debugLabel: 'ng-player-forward30');
  final FocusNode _previousNode = FocusNode(debugLabel: 'ng-player-previous');
  final FocusNode _nextNode = FocusNode(debugLabel: 'ng-player-next');
  final FocusNode _stopNode = FocusNode(debugLabel: 'ng-player-stop');
  final FocusNode _tracksNode = FocusNode(debugLabel: 'ng-player-tracks');
  final FocusNode _versionNode = FocusNode(debugLabel: 'ng-player-version');
  final FocusNode _chaptersNode = FocusNode(debugLabel: 'ng-player-chapters');
  final FocusNode _moreNode = FocusNode(debugLabel: 'ng-player-more');
  final FocusNode _timelineNode = FocusNode(debugLabel: 'ng-player-timeline');
  final FocusNode _skipNode = FocusNode(debugLabel: 'ng-player-skip');

  late final AnimationController _fade = AnimationController(vsync: this, duration: NgPlayerLayout.fade);

  _Mode _mode = _Mode.hidden;
  Timer? _hideTimer;
  Timer? _skipTimer;

  /// The skip pill is showing (it fades [NgPlayerLayout.skipFadeAfter] after it appears, and returns on a key).
  bool _skipShown = true;
  Timer? _commitTimer;
  Timer? _feedbackTimer;
  String? _feedback;
  String? _feedbackIcon;

  /// Seeking: where it started, where it points, and whether it started on the focused timeline.
  Duration _seekFrom = Duration.zero;
  Duration _seekTarget = Duration.zero;
  bool _seekFromControls = false;

  /// A seek that started on the controls just ended: the line it shared with them stays solid while they fade back.
  bool _lineHeld = false;

  /// The time stamp of the key-down that started the current hold.
  Duration? _holdStamp;

  /// A Back press with the controls hidden: the player leaves when that press is released (see the KeyUp branch).
  bool _exitArmed = false;

  late NgPlayerState _last;
  FocusNode? _returnNode;

  NgPlayerState get _state => widget.state.value;

  Duration get _fadeTime => NgKit.debugFreezeMotion ? Duration.zero : NgPlayerLayout.fade;

  @override
  void initState() {
    super.initState();
    _last = _state;
    widget.state.addListener(_onState);
    _fade.addStatusListener((status) {
      // The controls leave the tree once they have faded out.
      if (status == AnimationStatus.completed) _lineHeld = false;
      if (status == AnimationStatus.dismissed && mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.sheetLayer == null) _rootNode.requestFocus();
    });
    FocusManager.instance.addListener(_onPrimaryFocus);
    if (_offerVisible(_state)) {
      _startSkipTimer();
      _focusSkipSoon();
    }
  }

  @override
  void didUpdateWidget(NgPlayerOsd old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      old.state.removeListener(_onState);
      widget.state.addListener(_onState);
      _last = _state;
    }
    if (old.sheetLayer != null && widget.sheetLayer == null) {
      // The panel closed: focus comes back to its opener (or Play), or to the bare overlay.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_mode == _Mode.controls) {
          final back = _returnNode;
          _returnNode = null;
          (back != null && back.context != null && back.canRequestFocus ? back : _playNode).requestFocus();
          _restartHide();
        } else {
          _rootNode.requestFocus();
          if (_offerVisible(_state)) _focusSkipSoon();
        }
      });
    }
  }

  /// The last control that held focus while the controls were up, for taking focus back.
  FocusNode? _lastControl;
  bool _reclaiming = false;

  /// Keith's screen keeps its own focus node above the controls and takes the remote back to it after a sheet or
  /// a dialog closes and while the player starts. Arrows left there seek (Left, Right), hide the controls (Up) or
  /// do nothing (Down), and never reach this overlay. Whenever focus rests on a node above the overlay, and no
  /// panel of ours is open, the overlay takes it back: the last control while the controls are up, else the bare
  /// overlay (where Left and Right seek and OK or Down raise the controls).
  void _onPrimaryFocus() {
    if (!mounted) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null) return;
    if (_rootNode.hasFocus) {
      if (_mode == _Mode.controls && primary != _rootNode) _lastControl = primary;
      return;
    }
    if (widget.sheetLayer != null || widget.suspendFocusReclaim || _reclaiming) return;
    if (!_rootNode.ancestors.contains(primary)) return;
    _reclaiming = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reclaiming = false;
      if (!mounted || widget.sheetLayer != null || widget.suspendFocusReclaim || _rootNode.hasFocus) return;
      final now = FocusManager.instance.primaryFocus;
      if (now != null && !_rootNode.ancestors.contains(now)) return;
      final back = _lastControl;
      if (_mode == _Mode.controls) {
        ((back != null && back.context != null && back.canRequestFocus) ? back : _playNode).requestFocus();
      } else {
        _rootNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onPrimaryFocus);
    widget.state.removeListener(_onState);
    _hideTimer?.cancel();
    _skipTimer?.cancel();
    _commitTimer?.cancel();
    _feedbackTimer?.cancel();
    _fade.dispose();
    for (final n in [
      _rootNode,
      _playNode,
      _back10Node,
      _forward30Node,
      _previousNode,
      _nextNode,
      _stopNode,
      _tracksNode,
      _versionNode,
      _chaptersNode,
      _moreNode,
      _timelineNode,
      _skipNode,
    ]) {
      n.dispose();
    }
    super.dispose();
  }

  // State changes ---------------------------------------------------------------------------------------------

  static bool _offerVisible(NgPlayerState s) {
    final offer = s.skip;
    return !s.locked &&
        offer != null &&
        !s.promptOpen &&
        s.position >= offer.shownFrom &&
        s.position <= offer.shownUntil;
  }

  /// Paused with a picture to look at: the pause scrim and the title and synopsis show (not while seeking, behind a
  /// panel, or behind the app's own Play next prompt).
  bool _pausedLook(NgPlayerState s) =>
      !s.playing &&
      !s.buffering &&
      s.position > Duration.zero &&
      !s.promptOpen &&
      _mode != _Mode.seeking &&
      widget.sheetLayer == null;

  /// The pill is on screen for [NgPlayerLayout.skipFadeAfter] from now.
  void _startSkipTimer() {
    _skipShown = true;
    _skipTimer?.cancel();
    _skipTimer = Timer(NgPlayerLayout.skipFadeAfter, _fadeSkip);
  }

  /// [onRelease]: from the remote's Back press, which leaves the player on its release (see the KeyUp handling).
  void _back({bool onRelease = false}) {
    switch (_mode) {
      case _Mode.seeking:
        _endSeek();
      case _Mode.controls:
        _hideControls();
      case _Mode.hidden:
        if (_skipShown && _offerVisible(_state) && !_state.locked) {
          _skipTimer?.cancel();
          _fadeSkip();
          widget.onDismissSkip?.call();
          return;
        }
        if (onRelease) {
          _exitArmed = true;
        } else {
          widget.commands.exit();
        }
    }
  }

  void _fadeSkip() {
    if (!mounted) return;
    // While the controls are up the pill is part of them; it fades once they are gone.
    if (_mode != _Mode.hidden) {
      _startSkipTimer();
      return;
    }
    if (_skipNode.hasFocus) _rootNode.requestFocus();
    setState(() => _skipShown = false);
  }

  /// Any D-pad press brings a faded pill back (focus stays where it is; Up takes it to the pill).
  void _revealSkip() {
    if (!_offerVisible(_state)) return;
    if (!_skipShown) setState(() => _skipShown = true);
    _skipTimer?.cancel();
    _skipTimer = Timer(NgPlayerLayout.skipFadeAfter, _fadeSkip);
  }

  void _onState() {
    if (!mounted) return;
    final next = _state;
    final prev = _last;
    _last = next;
    // No "Playing" / "Paused" popup at the top of the video on playback state changes (distracting on start/resume;
    // the play/pause button and video motion already show state). _flash is reserved for seek steps and chapter jumps.
    // Paused or resumed: the controls wait out the right idle time from now.
    if (prev.playing != next.playing && _mode == _Mode.controls) _restartHide();
    final was = _offerVisible(prev);
    final now = _offerVisible(next);
    if (now && !was) _startSkipTimer();
    if (!now && was) _skipTimer?.cancel();
    if (now && !was && _mode == _Mode.hidden && _rootNode.hasFocus) _focusSkipSoon();
    if (!now && was && _skipNode.hasFocus) {
      (_mode == _Mode.controls ? (_timelineNode.canRequestFocus ? _timelineNode : _playNode) : _rootNode)
          .requestFocus();
    }
    if (next.versionLabel == null && _versionNode.hasFocus) _playNode.requestFocus();
    if ((!next.canPrevious && _previousNode.hasFocus) ||
        (!next.canNext && _nextNode.hasFocus) ||
        (!next.canStop && _stopNode.hasFocus)) {
      _playNode.requestFocus();
    }
    if (_idle(prev) && _idle(next)) return;
    setState(() {});
  }

  /// Nothing of the overlay is on screen: the film plays with the controls down. The position ticks four times a
  /// second, and a rebuild for each drew a frame over the video that looked the same as the one before.
  bool _idle(NgPlayerState s) =>
      _mode == _Mode.hidden &&
      _fade.isDismissed &&
      s.playing &&
      (s.notice ?? '').isEmpty &&
      !_offerVisible(s) &&
      widget.sheetLayer == null;

  /// Focuses the skip pill once it is built, if the overlay is still hidden.
  void _focusSkipSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _mode != _Mode.hidden || widget.sheetLayer != null || !_skipShown) return;
      if (_skipNode.context != null) _skipNode.requestFocus();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _flash(String text, {String? icon}) {
    _feedbackTimer?.cancel();
    _feedback = text;
    _feedbackIcon = icon;
    _feedbackTimer = Timer(NgPlayerLayout.feedbackTime, () {
      if (mounted) setState(() => _feedback = null);
    });
    if (mounted) setState(() {});
  }

  // Modes -----------------------------------------------------------------------------------------------------

  void _restartHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(_state.playing ? NgPlayerLayout.hideAfter : NgPlayerLayout.pausedHideAfter, () {
      if (mounted && _mode == _Mode.controls) _hideControls();
    });
  }

  /// Any key (or press) while the controls show restarts the 5 s.
  void _poke() {
    if (_mode == _Mode.controls) _restartHide();
  }

  void _showControls({FocusNode? focus}) {
    _commitTimer?.cancel();
    setState(() => _mode = _Mode.controls);
    _fade.duration = _fadeTime;
    _fade.forward();
    _restartHide();
    // The wake target is read after the frame: while the controls were hidden their nodes were excluded from focus.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mode == _Mode.controls && widget.sheetLayer == null) (focus ?? _wakeTarget()).requestFocus();
    });
  }

  /// Where focus goes when the controls come back: the control that had it when they went (an auto-hide must not
  /// send the viewer back to Pause, away from Episodes or More), else Pause.
  FocusNode _wakeTarget() {
    final back = _lastControl;
    if (back == null || back == _rootNode || back == _timelineNode || back.context == null || !back.canRequestFocus) {
      return _playNode;
    }
    if (back == _skipNode && !_offerVisible(_state)) return _playNode;
    return back;
  }

  void _hideControls() {
    _hideTimer?.cancel();
    if (_mode != _Mode.controls) return;
    _rootNode.requestFocus();
    _lineHeld = false;
    setState(() => _mode = _Mode.hidden);
    _fade.duration = _fadeTime;
    _fade.reverse();
    if (_offerVisible(_state)) _focusSkipSoon();
  }

  void _seekStep(int direction, KeyEvent event) {
    final state = _state;
    if (state.duration <= Duration.zero || state.locked) return;
    if (_mode != _Mode.seeking) {
      _seekFromControls = _mode == _Mode.controls;
      _seekFrom = state.position;
      _seekTarget = state.position;
      _hideTimer?.cancel();
      // The bare overlay holds focus while seeking so OK and Back mean commit and return.
      _rootNode.requestFocus();
      if (_seekFromControls) {
        _fade.duration = _fadeTime;
        _fade.reverse();
      }
      _mode = _Mode.seeking;
    }
    if (event is KeyDownEvent || _holdStamp == null) _holdStamp = event.timeStamp;
    final step = ngPlayerSeekStep(event.timeStamp - _holdStamp!);
    var target = _seekTarget + step * direction;
    if (target < Duration.zero) target = Duration.zero;
    if (target > state.duration) target = state.duration;
    _seekTarget = target;
    _commitTimer?.cancel();
    _commitTimer = Timer(NgPlayerLayout.seekCommitAfter, _commitSeek);
    _flash(NgPlayerStrings.seekStep(direction * step.inSeconds));
  }

  void _commitSeek() {
    if (!mounted || _mode != _Mode.seeking) return;
    final target = _seekTarget;
    final from = _seekFrom;
    _endSeek();
    if (target != from) widget.commands.seekTo(target);
  }

  /// Leaves seeking for where it started: the controls with the timeline focused, or the bare overlay.
  void _endSeek() {
    _commitTimer?.cancel();
    _holdStamp = null;
    if (_seekFromControls) {
      _lineHeld = true;
      _showControls(focus: _timelineNode);
    } else {
      setState(() => _mode = _Mode.hidden);
      if (_offerVisible(_state)) _focusSkipSoon();
    }
  }

  /// The round back 10 / forward 30 buttons seek at once.
  void _jump(Duration by) {
    _poke();
    final state = _state;
    if (state.locked) return;
    var target = state.position + by;
    if (target < Duration.zero) target = Duration.zero;
    if (state.duration > Duration.zero && target > state.duration) target = state.duration;
    widget.commands.seekTo(target);
    _flash(NgPlayerStrings.seekStep(by.inSeconds));
  }

  void _open(VoidCallback? callback) {
    _poke();
    if (callback == null) return;
    _returnNode = FocusManager.instance.primaryFocus;
    callback();
  }

  /// Focus left the overlay (a panel opened) or came back.
  void _onOsdFocus(bool has) {
    if (!mounted) return;
    if (has) {
      if (_mode == _Mode.controls) _restartHide();
      return;
    }
    _hideTimer?.cancel();
    if (_mode == _Mode.seeking) {
      _commitTimer?.cancel();
      _holdStamp = null;
      if (_seekFromControls) {
        _lineHeld = true;
        _fade.duration = _fadeTime;
        _fade.forward();
      }
      if (mounted) setState(() => _mode = _seekFromControls ? _Mode.controls : _Mode.hidden);
    }
  }

  // Keys ------------------------------------------------------------------------------------------------------

  List<FocusNode> _rowNodes() => [
    _tracksNode,
    if (_state.versionLabel != null) _versionNode,
    if (_state.canPrevious) _previousNode,
    _back10Node,
    _playNode,
    _forward30Node,
    if (_state.canNext) _nextNode,
    if (_state.canStop) _stopNode,
    _chaptersNode,
    _moreNode,
  ];

  /// Keys the focused part did not take (NgPressable takes OK) arrive here.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final left = key == LogicalKeyboardKey.arrowLeft;
    final right = key == LogicalKeyboardKey.arrowRight;
    final up = key == LogicalKeyboardKey.arrowUp;
    final down = key == LogicalKeyboardKey.arrowDown;
    final media =
        key == LogicalKeyboardKey.mediaPlayPause ||
        key == LogicalKeyboardKey.mediaPlay ||
        key == LogicalKeyboardKey.mediaPause;
    final select = key.isSelectKey;
    final back = key.isBackKey;
    // The remote's Fast forward / Rewind / Next / Previous keys step chapters, as Keith's controls did; they are
    // consumed here so Android's own media session never turns them into a fixed 15 s jump.
    final skipKey = classifyPlayerSkipKey(key);
    if (!(left || right || up || down || media || select || back) && skipKey == null) return KeyEventResult.ignored;
    if (skipKey != null) {
      if (event is KeyDownEvent) _onSkipKey(key, forward: skipKey == MediaSeekDirection.forward);
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) {
      if (left || right) _holdStamp = null;
      // Leaving runs on the RELEASE of the Back press that armed it: exiting on KeyDown popped the player while the
      // key was still held, so the KeyUp reached Home, Android turned it into a second (system) Back and Home opened
      // its rail with the focus left on the row.
      if (back && _exitArmed) {
        _exitArmed = false;
        widget.commands.exit();
      }
      return KeyEventResult.handled;
    }
    final first = event is KeyDownEvent;
    if (first && (left || right || up || down || select)) _revealSkip();
    _poke();

    if (back) {
      if (first) _back(onRelease: true);
      return KeyEventResult.handled;
    }

    if (media) {
      if (first) {
        final playing = _state.playing;
        final toggle =
            key == LogicalKeyboardKey.mediaPlayPause ||
            (key == LogicalKeyboardKey.mediaPlay && !playing) ||
            (key == LogicalKeyboardKey.mediaPause && playing);
        if (toggle && !_state.locked) widget.commands.playPause();
        if (_mode == _Mode.hidden) _showControls();
      }
      return KeyEventResult.handled;
    }

    final horizontal = left
        ? -1
        : right
        ? 1
        : 0;
    switch (_mode) {
      case _Mode.seeking:
        if (horizontal != 0) {
          _seekStep(horizontal, event);
        } else if (select && first) {
          _commitSeek();
        }
      case _Mode.hidden:
        if (horizontal != 0) {
          _seekStep(horizontal, event);
        } else if (first && select) {
          if (!_state.locked) widget.commands.playPause();
          _showControls();
        } else if (first && down) {
          _showControls();
        } else if (first && up && _offerVisible(_state)) {
          _focusSkipSoon();
        }
      case _Mode.controls:
        _controlsKey(event, horizontal: horizontal, up: up, down: down);
    }
    return KeyEventResult.handled;
  }

  /// A media skip key (Fast forward, Rewind, Next / Previous Track: all four, as in Keith's player): the next or
  /// previous chapter, or without chapters the configured skip step. Changing episode is the on-screen buttons' job.
  void _onSkipKey(LogicalKeyboardKey key, {required bool forward}) {
    _poke();
    final state = _state;
    if (state.duration <= Duration.zero) return;
    final step = ngPlayerChapterStep(state.chapters, state.position, forward: forward);
    if (state.chapters.isEmpty) {
      _jump(forward ? state.skipStep : -state.skipStep);
      return;
    }
    if (step == null) return;
    widget.commands.seekTo(step.target);
    final index = step.index;
    _flash(
      index == null
          ? NgPlayerStrings.chapter(1, state.chapters.first.title)
          : NgPlayerStrings.chapter(index + 1, state.chapters[index].title),
      icon: forward ? 'next' : 'prev',
    );
  }

  void _controlsKey(KeyEvent event, {required int horizontal, required bool up, required bool down}) {
    final focus = FocusManager.instance.primaryFocus;
    final first = event is KeyDownEvent;
    if (focus == _timelineNode) {
      if (horizontal != 0) {
        _seekStep(horizontal, event);
      } else if (first && down) {
        _playNode.requestFocus();
      } else if (first && up) {
        if (_offerVisible(_state)) {
          _skipNode.requestFocus();
        } else {
          _hideControls();
        }
      }
      return;
    }
    if (!first) return;
    if (focus == _skipNode) {
      if (down) {
        _timelineNode.requestFocus();
      } else if (up) {
        _hideControls();
      }
      return;
    }
    final row = _rowNodes();
    final i = focus == null ? -1 : row.indexOf(focus);
    if (i < 0) {
      _playNode.requestFocus();
      return;
    }
    if (horizontal != 0) {
      // No wrap at the ends of the row.
      final j = i + horizontal;
      if (j >= 0 && j < row.length) row[j].requestFocus();
    } else if (up) {
      _timelineNode.requestFocus();
    }
  }

  // Build -----------------------------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final state = _state;
        final tokens = NgTokens.of(context);
        final controlsMounted = _mode == _Mode.controls || _fade.value > 0;
        final offer = state.skip;
        final notice = state.notice;
        return SystemBackHandler(
          // A sheet, panel or the chapter strip above the player owns this Back: the handler steps aside.
          enabled:
              widget.sheetLayer == null && !widget.suspendFocusReclaim && ModalRoute.of(context)?.isCurrent != false,
          onBack: _back,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                excluding: widget.sheetLayer != null,
                child: Focus(
                  focusNode: _rootNode,
                  skipTraversal: true,
                  onKeyEvent: _onKey,
                  onFocusChange: _onOsdFocus,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Paused: a gentle scrim, the title and a two-line synopsis (the controls add themselves on top).
                      Positioned.fill(key: const ValueKey('pause'), child: _pauseLayer(size, state, tokens)),
                      if (controlsMounted || _mode == _Mode.seeking)
                        Positioned.fill(key: const ValueKey('line'), child: _line(size, state, tokens)),
                      if (_mode == _Mode.seeking)
                        Positioned.fill(key: const ValueKey('seek'), child: _seek(size, state, tokens)),
                      if (controlsMounted)
                        Positioned.fill(key: const ValueKey('controls'), child: _controls(size, state, tokens)),
                      // The skip pill: bottom right, right edge on the safe line; not while seeking.
                      if (offer != null && _offerVisible(state) && _mode != _Mode.seeking)
                        AnimatedPositioned(
                          key: const ValueKey('skip'),
                          duration: _fadeTime,
                          curve: Curves.easeOut,
                          right: NgPlayerLayout.skipRight,
                          // R11: with the controls up the pill rides 40 dp higher, 24 dp clear of the chapter name and
                          // the scrubber (the player-skip board has no controls under it).
                          top:
                              size.height -
                              NgPlayerLayout.skipUp -
                              (_mode == _Mode.controls ? NgPlayerLayout.skipLift : 0),
                          // Faded after a few seconds; out of the focus order until it is back.
                          child: ExcludeFocus(
                            excluding: !_skipShown,
                            child: IgnorePointer(
                              ignoring: !_skipShown,
                              child: AnimatedOpacity(
                                opacity: _skipShown ? 1 : 0,
                                duration: _fadeTime * 2,
                                curve: Curves.easeOut,
                                child: _skipPill(state, offer),
                              ),
                            ),
                          ),
                        ),
                      // ply-01 top right: a warning that stays until it clears.
                      if (widget.statistics case final stats?) stats(controlsMounted),
                      if (notice != null && notice.isNotEmpty)
                        Positioned(
                          key: const ValueKey('notice'),
                          right: NgPlayerLayout.noticeRight,
                          top: _mode == _Mode.controls
                              ? NgPlayerLayout.noticeTopUnderClock
                              : NgPlayerLayout.feedbackTop,
                          child: IgnorePointer(
                            child: NgPlayerPill(
                              text: notice,
                              icon: 'alert',
                              iconColor: NgKit.warning,
                              height: NgPlayerLayout.noticeHeight,
                              maxWidth: math.max(160, size.width * .5),
                            ),
                          ),
                        ),
                      // ply-01 top centre: the last seek step or Paused / Playing, 1.2 s.
                      if (_feedback != null)
                        Positioned(
                          key: const ValueKey('feedback'),
                          left: 0,
                          right: 0,
                          top: NgPlayerLayout.feedbackTop,
                          child: IgnorePointer(
                            child: Center(
                              child: NgPlayerPill(
                                text: _feedback!,
                                icon: _feedbackIcon,
                                height: NgPlayerLayout.feedbackHeight,
                                large: true,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (widget.sheetLayer != null) Positioned.fill(child: widget.sheetLayer!),
            ],
          ),
        );
      },
    );
  }

  /// The logo (or the title in text) bottom-left in its 220 x 40 box, over the facts line.
  List<Widget> _titleBlock(NgPlayerState state, NgTokens tokens, double w, {String prefix = ''}) => [
    Positioned(
      key: ValueKey('${prefix}logo'),
      left: NgPlayerLayout.left,
      top: NgPlayerLayout.logoTop,
      height: NgPlayerLayout.logoBox.height,
      width: math.max(NgPlayerLayout.logoBox.width, w / 2 - NgPlayerLayout.left),
      child: Align(alignment: Alignment.bottomLeft, child: _logo(state, tokens)),
    ),
    if (state.facts.isNotEmpty)
      Positioned(
        key: ValueKey('${prefix}facts'),
        left: NgPlayerLayout.left,
        top: NgPlayerLayout.factsTop,
        right: 200,
        child: Text(
          state.facts,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: NgKit.text(
            11.5,
            16,
            tokens.textSecondary,
            weight: FontWeight.w500,
          ).copyWith(shadows: NgPlayerLayout.textShadow),
        ),
      ),
  ];

  /// Paused: a 40% scrim, and the title block with the synopsis (2 lines) under it. While it shows it owns the
  /// title block, so the controls fading in over it do not draw it twice.
  Widget _pauseLayer(Size size, NgPlayerState state, NgTokens tokens) {
    final paused = _pausedLook(state);
    final summary = state.summary?.trim() ?? '';
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: paused ? 1 : 0,
        duration: _fadeTime * 2,
        curve: Curves.easeOut,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: ColoredBox(color: Color.fromRGBO(0, 0, 0, NgPlayerLayout.pauseScrim))),
            ..._titleBlock(state, tokens, size.width, prefix: 'pause-'),
            if (summary.isNotEmpty)
              Positioned(
                key: const ValueKey('pause-summary'),
                left: NgPlayerLayout.left,
                top: NgPlayerLayout.pauseSummaryTop,
                width: math.min(NgPlayerLayout.pauseSummaryWidth, size.width / 2),
                child: Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: NgKit.text(14, 20, tokens.textBody, weight: FontWeight.w500),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static double _fraction(Duration at, Duration total) =>
      total <= Duration.zero ? 0 : (at.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);

  List<double> _marks(NgPlayerState state) =>
      !(SettingsService.instanceOrNull?.read(SettingsService.showChapterMarkersOnTimeline) ?? true)
      ? const []
      : [for (final c in state.chapters) _fraction(c.start, state.duration)];

  /// The line with its times and the scrim under them. The controls and a seek share this one, so it neither moves
  /// nor changes when one turns into the other.
  Widget _line(Size size, NgPlayerState state, NgTokens tokens) {
    final h = size.height;
    final hours = state.duration.inHours > 0;
    final seeking = _mode == _Mode.seeking;
    final at = seeking ? _seekAt(state) : state.position;
    final timeStyle = NgKit.text(
      13.2,
      18,
      tokens.textPrimary,
      weight: FontWeight.w600,
      tabular: true,
    ).copyWith(shadows: NgPlayerLayout.textShadow);
    return AnimatedBuilder(
      animation: _fade,
      builder: (context, child) => Opacity(opacity: seeking || _lineHeld ? 1 : _fade.value, child: child),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: NgPlayerLayout.bottomScrim,
            child: NgFadeScrim(strength: .88, fromTop: false),
          ),
          // The chapter strip draws its own timeline.
          if (!(widget.sheetLayer != null && widget.sheetReplacesControls)) ...[
            // A stop above the row; Left/Right on it seek.
            Positioned(
              key: const ValueKey('timeline'),
              left: NgPlayerLayout.lineInset,
              right: NgPlayerLayout.lineInset,
              top: h - NgPlayerLayout.lineCentreUp - 10,
              height: 20,
              child: ExcludeFocus(
                excluding: _mode != _Mode.controls,
                child: NgPressable(
                  focusNode: _timelineNode,
                  enabled: state.duration > Duration.zero && !state.locked,
                  onPressed: () {
                    if (!_state.locked) widget.commands.playPause();
                    _poke();
                  },
                  semanticLabel: NgPlayerStrings.timeline,
                  builder: (context, part) {
                    final held = part.ringed || seeking;
                    return _glide(
                      _fraction(at, state.duration),
                      (context, played, _) => CustomPaint(
                        size: Size.infinite,
                        painter: NgTimelinePainter(
                          played: played,
                          origin: seeking ? _fraction(_seekFrom, state.duration) : null,
                          marks: _marks(state),
                          lineHeight: held ? NgPlayerLayout.focusedLineHeight : NgPlayerLayout.lineHeight,
                          knob: held ? NgPlayerLayout.focusedKnob : NgPlayerLayout.knob,
                          ring: held,
                          accent: NgCapsule.focusFill,
                          knobColor: tokens.textPrimary,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            Positioned(
              key: const ValueKey('elapsed'),
              left: NgPlayerLayout.lineInset,
              top: h - NgPlayerLayout.timesUp,
              child: Text(ngPlayerTime(at, hours: hours), style: timeStyle),
            ),
            Positioned(
              key: const ValueKey('remaining'),
              right: NgPlayerLayout.lineInset,
              top: h - NgPlayerLayout.timesUp,
              child: Text(NgPlayerStrings.remaining(ngPlayerTime(state.duration - at, hours: hours)), style: timeStyle),
            ),
          ],
        ],
      ),
    );
  }

  Duration _seekAt(NgPlayerState state) => _seekTarget > state.duration ? state.duration : _seekTarget;

  /// Moves to [fraction] of the line in one short glide while seeking, at once otherwise.
  Widget _glide(double fraction, ValueWidgetBuilder<double> builder, {Widget? child}) => TweenAnimationBuilder<double>(
    tween: Tween(end: fraction),
    duration: _mode == _Mode.seeking && !NgKit.debugFreezeMotion ? NgPlayerLayout.seekGlide : Duration.zero,
    builder: builder,
    child: child,
  );

  /// The controls: top scrim, logo and facts, clock, chapter name, the button row. The line is [_line]'s.
  Widget _controls(Size size, NgPlayerState state, NgTokens tokens) {
    final h = size.height;
    final w = size.width;
    final remaining = state.duration - state.position;
    final chapter = state.chapterAt(state.position);
    final now = widget.now();
    // The system's 12 / 24 hour setting, as every other clock in the app reads it.
    final is24Hour = MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? false;
    final rowTop = h - NgPlayerLayout.rowCentreUp - NgPlayerLayout.pillHeight / 2;
    final timeStyle = NgKit.text(
      13.2,
      18,
      tokens.textPrimary,
      weight: FontWeight.w600,
      tabular: true,
    ).copyWith(shadows: NgPlayerLayout.textShadow);
    return FadeTransition(
      opacity: _fade,
      child: ExcludeFocus(
        excluding: _mode != _Mode.controls,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: NgPlayerLayout.topScrim,
              child: NgFadeScrim(strength: .70, fromTop: true),
            ),
            // Logo bottom-left in 220 x 40, else the title 30/36 (while paused the pause layer draws it).
            if (!_pausedLook(state)) ..._titleBlock(state, tokens, w),
            Positioned(
              key: const ValueKey('clock'),
              right: NgPlayerLayout.clockRight,
              top: NgPlayerLayout.clockTop,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(ngPlayerClock(now, is24Hour: is24Hour), style: timeStyle),
                  if (state.duration > Duration.zero &&
                      (SettingsService.instanceOrNull?.read(SettingsService.showFinishTime) ?? true))
                    Text(
                      ngPlayerEnds(now, remaining, is24Hour: is24Hour, rate: state.rate),
                      style: NgKit.text(
                        12,
                        16,
                        tokens.textSecondary,
                        weight: FontWeight.w500,
                        tabular: true,
                      ).copyWith(shadows: NgPlayerLayout.textShadow),
                    ),
                ],
              ),
            ),
            // The chapter strip draws its own timeline and hints; the controls under it step aside.
            if (!(widget.sheetLayer != null && widget.sheetReplacesControls)) ...[
              if (chapter != null)
                Positioned(
                  key: const ValueKey('chapter'),
                  left: NgPlayerLayout.lineInset,
                  right: NgPlayerLayout.lineInset,
                  top: h - NgPlayerLayout.chapterNameUp,
                  child: Text(
                    NgPlayerStrings.chapter(state.chapters.indexOf(chapter) + 1, chapter.title),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: NgKit.text(
                      11,
                      16,
                      tokens.textPrimary,
                      weight: FontWeight.w600,
                    ).copyWith(shadows: NgPlayerLayout.textShadow),
                  ),
                ),
              // Left pills: they are actions and keep their words.
              Positioned(
                key: const ValueKey('left-pills'),
                left: NgPlayerLayout.lineInset,
                top: rowTop,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NgPill(
                      label: NgPlayerStrings.audioAndSubtitles,
                      detail: ngPlayerTracksSummary(state),
                      detailMaxWidth: 150,
                      icon: 'sub',
                      focusNode: _tracksNode,
                      overArt: true,
                      underlay: NgPlayerLayout.glass,
                      onPressed: () => _open(widget.onOpenTracks),
                    ),
                    if (state.versionLabel != null) ...[
                      const SizedBox(width: 12),
                      Builder(
                        builder: (pillContext) => NgPill(
                          label: NgPlayerStrings.version(state.versionLabel!),
                          icon: 'layers',
                          focusNode: _versionNode,
                          overArt: true,
                          underlay: NgPlayerLayout.glass,
                          onPressed: () => _open(() => widget.commands.openVersions(pillContext)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Right pills end on the line's right end and grow from their right edge.
              Positioned(
                key: const ValueKey('right-pills'),
                right: NgPlayerLayout.lineInset,
                top: rowTop,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NgPill(
                      label: state.isEpisode ? NgPlayerStrings.episodes : NgPlayerStrings.chapters,
                      icon: 'chapters',
                      focusNode: _chaptersNode,
                      overArt: true,
                      underlay: NgPlayerLayout.glass,
                      growFromRight: true,
                      onPressed: () => _open(widget.onOpenChapters),
                    ),
                    const SizedBox(width: 12),
                    Builder(
                      builder: (pillContext) => NgPill(
                        label: NgPlayerStrings.more,
                        icon: 'more',
                        focusNode: _moreNode,
                        overArt: true,
                        underlay: NgPlayerLayout.glass,
                        growFromRight: true,
                        onPressed: () => _open(() => widget.commands.openMore(pillContext)),
                      ),
                    ),
                  ],
                ),
              ),
              // Round transport, centred on the canvas at a 60 pitch.
              Positioned(
                key: const ValueKey('back10'),
                left: w / 2 + NgPlayerLayout.slot(-1) - NgPlayerLayout.transportWidth / 2,
                top: h - NgPlayerLayout.rowCentreUp - NgPlayerLayout.transport / 2,
                child: _StepButton(
                  seconds: 10,
                  forward: false,
                  name: NgPlayerStrings.back10,
                  focusNode: _back10Node,
                  enabled: !state.locked,
                  onPressed: () => _jump(const Duration(seconds: -10)),
                ),
              ),
              Positioned(
                key: const ValueKey('forward30'),
                left: w / 2 + NgPlayerLayout.slot(1) - NgPlayerLayout.transportWidth / 2,
                top: h - NgPlayerLayout.rowCentreUp - NgPlayerLayout.transport / 2,
                child: _StepButton(
                  seconds: 30,
                  forward: true,
                  name: NgPlayerStrings.forward30,
                  focusNode: _forward30Node,
                  enabled: !state.locked,
                  onPressed: () => _jump(const Duration(seconds: 30)),
                ),
              ),
              if (state.canPrevious)
                Positioned(
                  key: const ValueKey('previous'),
                  left: w / 2 + NgPlayerLayout.slot(-2) - NgPlayerLayout.transportWidth / 2,
                  top: h - NgPlayerLayout.rowCentreUp - NgPlayerLayout.transport / 2,
                  child: NgIconButton(
                    icon: 'prev',
                    name: NgPlayerStrings.previous,
                    size: NgPlayerLayout.transport,
                    width: NgPlayerLayout.transportWidth,
                    focusNode: _previousNode,
                    overArt: true,
                    underlay: NgPlayerLayout.glass,
                    onPressed: () {
                      _poke();
                      widget.commands.playPrevious();
                    },
                  ),
                ),
              if (state.canNext)
                Positioned(
                  key: const ValueKey('next'),
                  left: w / 2 + NgPlayerLayout.slot(2) - NgPlayerLayout.transportWidth / 2,
                  top: h - NgPlayerLayout.rowCentreUp - NgPlayerLayout.transport / 2,
                  child: NgIconButton(
                    icon: 'next',
                    name: NgPlayerStrings.next,
                    size: NgPlayerLayout.transport,
                    width: NgPlayerLayout.transportWidth,
                    focusNode: _nextNode,
                    overArt: true,
                    underlay: NgPlayerLayout.glass,
                    onPressed: () {
                      _poke();
                      widget.commands.playNext();
                    },
                  ),
                ),
              if (state.canStop)
                Positioned(
                  key: const ValueKey('stop'),
                  left: w / 2 + NgPlayerLayout.slot(state.canNext ? 3 : 2) - NgPlayerLayout.transportWidth / 2,
                  top: h - NgPlayerLayout.rowCentreUp - NgPlayerLayout.transport / 2,
                  child: NgIconButton(
                    icon: 'stop',
                    name: NgPlayerStrings.stop,
                    size: NgPlayerLayout.transport,
                    width: NgPlayerLayout.transportWidth,
                    focusNode: _stopNode,
                    overArt: true,
                    underlay: NgPlayerLayout.glass,
                    onPressed: widget.commands.stop,
                  ),
                ),
              Positioned(
                key: const ValueKey('play'),
                left: w / 2 - NgPlayerLayout.playWidth / 2,
                top: h - NgPlayerLayout.rowCentreUp - NgPlayerLayout.playSize / 2,
                child: NgIconButton(
                  icon: state.playing ? 'pause' : 'play',
                  name: state.playing ? NgPlayerStrings.pause : NgPlayerStrings.play,
                  size: NgPlayerLayout.playSize,
                  width: NgPlayerLayout.playWidth,
                  focusNode: _playNode,
                  overArt: true,
                  underlay: NgPlayerLayout.glass,
                  enabled: !state.locked,
                  onPressed: () {
                    _poke();
                    widget.commands.playPause();
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _logo(NgPlayerState state, NgTokens tokens) {
    final path = state.logoPath;
    final resolve = widget.image;
    if (path != null && path.isNotEmpty && resolve != null) {
      return ConstrainedBox(constraints: BoxConstraints.loose(NgPlayerLayout.logoBox), child: resolve(context, path));
    }
    return Text(
      state.title,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: NgKit.text(
        24,
        28,
        tokens.textPrimary,
        weight: FontWeight.w700,
      ).copyWith(shadows: NgPlayerLayout.textShadow),
    );
  }

  /// Seeking, over [_line]: the thumbnail above the knob with its time, and the way back.
  Widget _seek(Size size, NgPlayerState state, NgTokens tokens) {
    final h = size.height;
    final w = size.width;
    final hours = state.duration.inHours > 0;
    final target = _seekAt(state);
    final played = _fraction(target, state.duration);
    final lineWidth = w - 2 * NgPlayerLayout.lineInset;
    final maxLeft = math.max(NgPlayerLayout.safeSide, w - NgPlayerLayout.safeSide - NgPlayerLayout.thumb.width);
    double thumbLeft(double played) => (NgPlayerLayout.lineInset + lineWidth * played - NgPlayerLayout.thumb.width / 2)
        .clamp(NgPlayerLayout.safeSide, maxLeft)
        .toDouble();
    final scrubFrame = widget.scrubFrameAt?.call(target);
    final provider = scrubFrame == null ? widget.commands.thumbnailAt(target) : null;
    final hasThumb = scrubFrame != null || provider != null;
    final chapter = state.chapterAt(target);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // 192 x 108, radius 12, a 2 dp warm-white ring; hidden when the server has no scrub preview thumbnail.
        if (hasThumb)
          _glide(
            played,
            (context, played, child) => Positioned(
              key: const ValueKey('thumb'),
              left: thumbLeft(played),
              top: h - NgPlayerLayout.thumbUp,
              width: NgPlayerLayout.thumb.width,
              height: NgPlayerLayout.thumb.height,
              child: child!,
            ),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: NgKit.playerSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(NgPlayerLayout.thumbRadius),
                  side: BorderSide(
                    color: tokens.textPrimary,
                    width: NgPlayerLayout.thumbRing,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                ),
                shadows: NgKit.cardLift,
              ),
              child: _scrubThumb(scrubFrame, provider),
            ),
          ),
        // Its time (and the chapter there) under it.
        _glide(
          played,
          (context, played, child) => Positioned(
            key: const ValueKey('thumb-time'),
            left: thumbLeft(played),
            width: NgPlayerLayout.thumb.width,
            top: h - NgPlayerLayout.seekPillUp,
            height: NgPlayerLayout.seekPillHeight,
            child: child!,
          ),
          child: Center(
            child: NgBox(
              height: NgPlayerLayout.seekPillHeight,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: const ShapeDecoration(
                color: NgKit.playerSurface,
                shape: StadiumBorder(side: BorderSide(color: NgKit.surfaceLine)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ngPlayerTime(target, hours: hours),
                    style: NgKit.text(14, 18, tokens.textPrimary, weight: FontWeight.w700, tabular: true),
                  ),
                  if (chapter != null) ...[
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        chapter.title,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: NgKit.text(14, 18, tokens.textBody, weight: FontWeight.w500),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: h - NgPlayerLayout.timesUp,
          child: Center(
            child: Text(
              NgPlayerStrings.backReturnsTo(ngPlayerTime(_seekFrom, hours: hours)),
              style: NgKit.text(13, 18, tokens.textTertiary, weight: FontWeight.w500, tabular: true),
            ),
          ),
        ),
      ],
    );
  }

  /// Renders a scrub preview frame from either a Jellyfin/Emby [SheetScrubFrame], a Plex [BytesScrubFrame], or an
  /// [ImageProvider] returned by [NgPlayerCommands.thumbnailAt].
  Widget _scrubThumb(ScrubFrame? frame, ImageProvider? fallback) {
    final radius = BorderRadius.circular(NgPlayerLayout.thumbRadius);
    if (frame is SheetScrubFrame) {
      return ClipRRect(
        borderRadius: radius,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tileW = constraints.maxWidth;
            final tileH = constraints.maxHeight;
            final sheetW = tileW * frame.sheetColumns;
            final sheetH = tileH * frame.sheetRows;
            return ClipRect(
              child: OverflowBox(
                maxWidth: sheetW,
                maxHeight: sheetH,
                alignment: Alignment.topLeft,
                child: Transform.translate(
                  offset: Offset(-frame.tileColumn * tileW, -frame.tileRow * tileH),
                  child: Image(
                    image: frame.sheet,
                    width: sheetW,
                    height: sheetH,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            );
          },
        ),
      );
    }
    final provider = frame is BytesScrubFrame ? MemoryImage(frame.bytes) : fallback;
    if (provider == null) return const SizedBox.expand();
    return ClipRRect(
      borderRadius: radius,
      child: Image(
        image: provider,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const SizedBox.expand(),
      ),
    );
  }

  /// The skip pill with a thin bar inside that runs out when the offer ends.
  Widget _skipPill(NgPlayerState state, NgSkipOffer offer) {
    final total = (offer.shownUntil - offer.shownFrom).inMilliseconds;
    final left = total <= 0 ? 0.0 : ((offer.shownUntil - state.position).inMilliseconds / total).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: NgKit.debugFreezeMotion ? Duration.zero : NgPlayerLayout.pillFade,
      builder: (context, value, child) => Opacity(opacity: value, child: child),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          NgPill(
            label: NgPlayerStrings.skip(offer.kind),
            icon: 'skip',
            height: 44,
            labelSize: 15.5,
            focusNode: _skipNode,
            overArt: true,
            underlay: NgPlayerLayout.glass,
            growFromRight: true,
            onPressed: () {
              _poke();
              widget.commands.skip();
            },
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 5,
            child: IgnorePointer(child: NgBar(fraction: left.toDouble(), height: 2.5)),
          ),
        ],
      ),
    );
  }
}

/// What the Audio & subtitles pill says beside its name: the audio and subtitle playing now ("English · Off"), or
/// null when the title has no track rows to name.
String? ngPlayerTracksSummary(NgPlayerState state) {
  final audio = state.audio.where((track) => track.selected).firstOrNull;
  final subtitle = state.subtitles.where((track) => track.selected).firstOrNull;
  if (audio == null && state.subtitles.isEmpty) return null;
  return [audio?.label, subtitle?.label ?? t.ng.s3c.player.panels.subtitlesOff].whereType<String>().join(' · ');
}

/// A player pill (S3-KIT §2.22): opaque #0B0D11, never focusable. [large] is the top-centre pill's 16/700.
/// A rounded text pill over the picture (feedback, notice).
class NgPlayerPill extends StatelessWidget {
  const NgPlayerPill({
    super.key,
    required this.text,
    required this.height,
    this.icon,
    this.iconColor,
    this.large = false,
    this.maxWidth = double.infinity,
  });

  final String text;
  final double height;
  final String? icon;
  final Color? iconColor;
  final bool large;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgBox(
      height: height,
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: EdgeInsets.symmetric(horizontal: large ? 16 : 14),
      decoration: const ShapeDecoration(
        color: NgKit.playerSurface,
        shape: StadiumBorder(side: BorderSide(color: NgKit.surfaceLine)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            NgGlyph(icon!, size: 16, color: iconColor ?? tokens.textPrimary),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: large
                  ? NgKit.text(16, 20, tokens.textPrimary, weight: FontWeight.w700, tabular: true)
                  : NgKit.text(14, 18, tokens.textPrimary, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Back 10 / forward 30: the kit icon button (40 circle, ring and name on focus) with a drawn turn-arrow and
/// the seconds inside it, because the glyph set has no such mark.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.seconds,
    required this.forward,
    required this.name,
    required this.focusNode,
    required this.onPressed,
    this.enabled = true,
  });

  final bool enabled;
  final int seconds;
  final bool forward;
  final String name;
  final FocusNode focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => NgPressable(
    focusNode: focusNode,
    enabled: enabled,
    onPressed: onPressed,
    semanticLabel: name,
    builder: (context, state) {
      final tokens = NgTokens.of(context);
      const size = NgPlayerLayout.transport;
      final lifted = state.focused && !state.pressed;
      final color = state.focused ? NgCapsule.ink : tokens.textPrimary;
      return AnimatedScale(
        scale: lifted ? NgObsidian.focusScale : 1,
        duration: tokens.focusMove,
        curve: NgKit.ease,
        child: SizedBox(
          width: NgPlayerLayout.transportWidth,
          height: size,
          child: NgCapsule(
            height: size,
            focused: state.focused,
            color: Color.alphaBlend(NgCapsule.restFill, NgPlayerLayout.glass),
            child: Center(
              child: CustomPaint(
                size: const Size.square(18),
                painter: _StepGlyphPainter(seconds: seconds, forward: forward, color: color),
              ),
            ),
          ),
        ),
      );
    },
  );
}

// A turn-arrow (clockwise for forward, mirrored for back) with the seconds in its middle.
class _StepGlyphPainter extends CustomPainter {
  _StepGlyphPainter({required this.seconds, required this.forward, required this.color});

  final int seconds;
  final bool forward;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 + 0.5);
    final r = size.width * 0.4;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    canvas.save();
    if (!forward) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    // From 30 degrees above the right side, round the bottom and left, to the top; the head points on.
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 6, math.pi * 5 / 3, false, stroke);
    final tip = Offset(c.dx + 2.6, c.dy - r);
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx - 3, tip.dy - 3)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(tip.dx - 3, tip.dy + 3),
      stroke,
    );
    canvas.restore();
    final text = TextPainter(
      text: TextSpan(
        text: '$seconds',
        style: NgKit.text(7.5, 9, color, weight: FontWeight.w700, tabular: true),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, Offset(c.dx - text.width / 2, c.dy - text.height / 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(_StepGlyphPainter old) => old.seconds != seconds || old.forward != forward || old.color != color;
}

/// The timeline: a rounded line cut by [gap] at every chapter start, apricot up to [played], a warm-white knob
/// (with an apricot ring when [ring]). While seeking, [origin] is where playback still is: a warm-white tick,
/// and the stretch between it and the knob in a lighter tone.
final Paint _knobShadowPaint = Paint()
  ..color = const Color(0x66000000)
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

final Paint _knobRingGapPaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2
  ..color = const Color(0xFF07080B);

class NgTimelinePainter extends CustomPainter {
  NgTimelinePainter({
    required this.played,
    required this.marks,
    required this.lineHeight,
    required this.knob,
    required this.accent,
    required this.knobColor,
    this.ring = false,
    this.origin,
  });

  final double played;
  final double? origin;
  final List<double> marks;
  final double lineHeight;
  final double knob;
  final bool ring;
  final Color accent;
  final Color knobColor;

  static const double gap = NgPlayerLayout.chapterGap;
  static const Color _track = Color(0x4DF5F7FA);

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final top = cy - lineHeight / 2;
    final px = size.width * played;
    final ox = origin == null ? px : size.width * origin!;
    final lo = math.min(px, ox);
    final hi = math.max(px, ox);
    final trackPaint = Paint()..color = _track;
    final playedPaint = Paint()..color = accent;
    // Ahead of the original position: light apricot; behind it: a brighter stretch of track.
    final betweenPaint = Paint()..color = px >= ox ? accent.withValues(alpha: .55) : const Color(0x80F5F7FA);

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, top, size.width, lineHeight), Radius.circular(lineHeight / 2)),
    );
    final cuts = [
      for (final m in marks)
        if (m > 0 && m < 1) m * size.width,
    ]..sort();
    var a = 0.0;
    for (final cut in [...cuts, size.width + gap / 2]) {
      final b = cut - gap / 2;
      if (b > a) {
        canvas.drawRect(Rect.fromLTRB(a, top, b, top + lineHeight), trackPaint);
        final fullEnd = math.min(b, lo);
        if (fullEnd > a) canvas.drawRect(Rect.fromLTRB(a, top, fullEnd, top + lineHeight), playedPaint);
        final from = math.max(a, lo);
        final to = math.min(b, hi);
        if (to > from) canvas.drawRect(Rect.fromLTRB(from, top, to, top + lineHeight), betweenPaint);
      }
      a = cut + gap / 2;
    }
    canvas.restore();

    if (origin != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(ox, cy), width: 2, height: 18),
          const Radius.circular(1),
        ),
        Paint()..color = knobColor,
      );
    }
    final centre = Offset(px, cy);
    canvas.drawCircle(centre.translate(0, 1), knob / 2 + 1, _knobShadowPaint);
    canvas.drawCircle(centre, knob / 2, Paint()..color = knobColor);
    if (ring) {
      // S5: a dark gap, then a thin white ring (no apricot).
      canvas.drawCircle(centre, knob / 2 + 1.2, _knobRingGapPaint);
      canvas.drawCircle(
        centre,
        knob / 2 + 3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(NgTimelinePainter old) =>
      old.played != played ||
      old.origin != origin ||
      old.lineHeight != lineHeight ||
      old.knob != knob ||
      old.ring != ring ||
      old.accent != accent ||
      old.knobColor != knobColor ||
      !listEquals(old.marks, marks);
}
