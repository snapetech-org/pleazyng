import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../focus/back_press.dart' show SystemBackHandler;
import '../../../focus/dpad_navigator.dart';
import '../../../i18n/strings.g.dart';
import '../../core/player/ng_player_model.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_kit_theme.dart';
import '../theme/ng_tokens.dart';
import 'ng_player_osd.dart';
import 'ng_player_scrim.dart';

/// What the Live TV overlay asks of the player beyond [NgPlayerCommands].
abstract interface class NgLiveCommands {
  /// Zaps by [delta] channels (up is +1).
  void zap(int delta);

  /// Opens the channel list.
  void pickChannel();

  /// Rewinds or fast-forwards the held stream by [seconds] (negative rewinds).
  void seekBy(int seconds);
  void jumpToLive();
  void toggleRecording();
}

/// The Live TV overlay (ply-live; built from the player overlay kit, there is no board): hidden until OK, Down,
/// Up or Play/Pause shows the controls. They name the channel and the programme with its time line and progress,
/// and offer Previous / Next channel, Play / Pause, 10 s steps (only when the stream can be held), Audio &
/// subtitles, Channels, Go to live, Record and More. Channel keys and digits are left to the screen (it tunes by
/// number). Back hides the controls, then leaves.
class NgLiveOsd extends StatefulWidget {
  const NgLiveOsd({
    super.key,
    required this.state,
    required this.commands,
    required this.live,
    this.onOpenTracks,
    this.statistics,
    this.scheduledRecordingControl,
    this.now = _wallClock,
    this.suspendFocusReclaim = false,
  });

  final ValueListenable<NgPlayerState> state;
  final NgPlayerCommands commands;
  final NgLiveCommands live;
  final Widget Function(bool controlsVisible)? statistics;
  final Widget Function(Widget?, {FocusNode? focusNode})? scheduledRecordingControl;
  final VoidCallback? onOpenTracks;
  final DateTime Function() now;

  /// A host panel (the tracks panel) owns the remote.
  final bool suspendFocusReclaim;

  static DateTime _wallClock() => DateTime.now();

  static const Duration hideAfter = Duration(seconds: 6);

  @override
  State<NgLiveOsd> createState() => _NgLiveOsdState();
}

class _NgLiveOsdState extends State<NgLiveOsd> {
  final FocusNode _rootNode = FocusNode(debugLabel: 'ng-live-osd');
  final FocusNode _playNode = FocusNode(debugLabel: 'ng-live-play');
  final FocusNode _prevNode = FocusNode(debugLabel: 'ng-live-prev-channel');
  final FocusNode _nextNode = FocusNode(debugLabel: 'ng-live-next-channel');
  final FocusNode _backNode = FocusNode(debugLabel: 'ng-live-back10');
  final FocusNode _forwardNode = FocusNode(debugLabel: 'ng-live-forward10');
  final FocusNode _tracksNode = FocusNode(debugLabel: 'ng-live-tracks');
  final FocusNode _channelsNode = FocusNode(debugLabel: 'ng-live-channels');
  final FocusNode _goLiveNode = FocusNode(debugLabel: 'ng-live-golive');
  final FocusNode _extendNode = FocusNode(debugLabel: 'ng-live-extend');
  final FocusNode _recordNode = FocusNode(debugLabel: 'ng-live-record');
  final FocusNode _moreNode = FocusNode(debugLabel: 'ng-live-more');

  bool _shown = false;

  /// Back with the bar hidden: leave when that press is released.
  bool _exitArmed = false;
  Timer? _hideTimer;
  Timer? _feedbackTimer;
  String? _feedback;
  String? _feedbackIcon;

  NgPlayerState get _state => widget.state.value;
  NgLiveInfo? get _info => _state.live;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onState);
    FocusManager.instance.addListener(_onPrimaryFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.suspendFocusReclaim) _rootNode.requestFocus();
    });
  }

  FocusNode? _lastControl;
  bool _reclaiming = false;

  /// His screen takes the remote back to its own node while the player starts and after a sheet closes; keys
  /// there never reach this overlay. Whenever focus rests above it and no panel is open it takes it back: the
  /// last control while the controls are up, else the bare overlay.
  void _onPrimaryFocus() {
    if (!mounted) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null) return;
    if (_rootNode.hasFocus) {
      if (_shown && primary != _rootNode) _lastControl = primary;
      return;
    }
    if (widget.suspendFocusReclaim || _reclaiming) return;
    if (!_rootNode.ancestors.contains(primary)) return;
    _reclaiming = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reclaiming = false;
      if (!mounted || widget.suspendFocusReclaim || _rootNode.hasFocus) return;
      final now = FocusManager.instance.primaryFocus;
      if (now != null && !_rootNode.ancestors.contains(now)) return;
      final back = _lastControl;
      if (_shown) {
        ((back != null && back.context != null && back.canRequestFocus) ? back : _playNode).requestFocus();
      } else {
        _rootNode.requestFocus();
      }
    });
  }

  @override
  void didUpdateWidget(NgLiveOsd old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      old.state.removeListener(_onState);
      widget.state.addListener(_onState);
    }
    if (old.suspendFocusReclaim && !widget.suspendFocusReclaim) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        (_shown ? _playNode : _rootNode).requestFocus();
      });
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onPrimaryFocus);
    widget.state.removeListener(_onState);
    _hideTimer?.cancel();
    _feedbackTimer?.cancel();
    for (final n in [
      _rootNode,
      _playNode,
      _prevNode,
      _nextNode,
      _backNode,
      _forwardNode,
      _tracksNode,
      _channelsNode,
      _goLiveNode,
      _recordNode,
      _extendNode,
      _moreNode,
    ]) {
      n.dispose();
    }
    super.dispose();
  }

  /// The notice last drawn.
  String? _notice;

  void _onState() {
    if (!mounted) return;
    // With the controls down only the notice shows: no frame over the video for each position tick.
    if (_shown || _state.notice != _notice) setState(() {});
  }

  void _poke() {
    _hideTimer?.cancel();
    if (_shown) _hideTimer = Timer(NgLiveOsd.hideAfter, _hide);
  }

  void _show() {
    setState(() => _shown = true);
    _poke();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _shown && !widget.suspendFocusReclaim) _playNode.requestFocus();
    });
  }

  void _hide() {
    _hideTimer?.cancel();
    if (!mounted || !_shown) return;
    // A sheet (More, Channels) is open above the player: its pill anchors it and it owns the remote, so the
    // controls stay until it closes (the focus returns here and re-arms the timer).
    if (ModalRoute.of(context)?.isCurrent == false) return;
    setState(() => _shown = false);
    if (!widget.suspendFocusReclaim) _rootNode.requestFocus();
  }

  void _flash(String text, {String? icon}) {
    _feedbackTimer?.cancel();
    setState(() {
      _feedback = text;
      _feedbackIcon = icon;
    });
    _feedbackTimer = Timer(NgPlayerLayout.feedbackTime, () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  void _step(int seconds) {
    if (!(_info?.canTimeshift ?? false)) return;
    _poke();
    widget.live.seekBy(seconds);
    _flash(NgPlayerStrings.seekStep(seconds), icon: seconds < 0 ? 'prev' : 'next');
  }

  void _open(VoidCallback? callback) {
    _poke();
    callback?.call();
  }

  List<FocusNode> _row() {
    final info = _info;
    return [
      _tracksNode,
      if (info?.canPick ?? false) _channelsNode,
      if (info?.canZap ?? false) _prevNode,
      if (info?.canTimeshift ?? false) _backNode,
      _playNode,
      if (info?.canTimeshift ?? false) _forwardNode,
      if (info?.canZap ?? false) _nextNode,
      if (info?.canJumpToLive ?? false) _goLiveNode,
      if (info?.canRecord ?? false) _recordNode,
      if (_extendNode.context != null && _extendNode.canRequestFocus) _extendNode,
      _moreNode,
    ];
  }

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
    if (!(left || right || up || down || media || select || back)) return KeyEventResult.ignored;
    if (event is KeyUpEvent) {
      // Leave on the release of the press that armed it, so the KeyUp never reaches the page underneath (where
      // Android would turn it into a second Back).
      if (back && _exitArmed) {
        _exitArmed = false;
        widget.commands.exit();
      }
      return KeyEventResult.handled;
    }
    final first = event is KeyDownEvent;
    _poke();
    if (back) {
      if (first) {
        if (_shown) {
          _hide();
        } else {
          _exitArmed = true;
        }
      }
      return KeyEventResult.handled;
    }
    if (media) {
      if (first) {
        final playing = _state.playing;
        final toggle =
            key == LogicalKeyboardKey.mediaPlayPause ||
            (key == LogicalKeyboardKey.mediaPlay && !playing) ||
            (key == LogicalKeyboardKey.mediaPause && playing);
        if (toggle) widget.commands.playPause();
        if (!_shown) _show();
      }
      return KeyEventResult.handled;
    }
    if (!_shown) {
      if (first && select) {
        widget.commands.playPause();
        _show();
      } else if (first && (down || up)) {
        _show();
      } else if (left || right) {
        _step(left ? -10 : 10);
      }
      return KeyEventResult.handled;
    }
    if (!first) return KeyEventResult.handled;
    if (up) {
      _hide();
      return KeyEventResult.handled;
    }
    // The scheduled control is a Material IconButton, unlike the TV pills
    // beside it. This row handles Select before the app shortcuts see it.
    if (select && _extendNode.hasPrimaryFocus) {
      Actions.maybeInvoke(_extendNode.context!, const ActivateIntent());
      return KeyEventResult.handled;
    }
    final row = _row();
    final focus = FocusManager.instance.primaryFocus;
    final i = focus == null ? -1 : row.indexOf(focus);
    if (i < 0) {
      _playNode.requestFocus();
    } else if (left || right) {
      final j = i + (left ? -1 : 1);
      if (j >= 0 && j < row.length) row[j].requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final state = _state;
    final info = state.live;
    _notice = state.notice;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return SystemBackHandler(
          // A sheet or panel above the player owns this Back: the handler steps aside so the pop reaches it.
          enabled: !widget.suspendFocusReclaim && ModalRoute.of(context)?.isCurrent != false,
          // The remote's Back arrives as the system's own: hide the controls first, then leave.
          onBack: () {
            if (_shown) {
              _hide();
            } else {
              widget.commands.exit();
            }
          },
          child: Focus(
            focusNode: _rootNode,
            skipTraversal: true,
            onKeyEvent: _onKey,
            onFocusChange: (has) {
              // A sheet took the remote: no hiding under it. Focus back: the timer runs again.
              if (has) {
                _poke();
              } else {
                _hideTimer?.cancel();
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_shown && info != null) Positioned.fill(child: _controls(size, state, info, tokens)),
                if (widget.statistics case final stats?) stats(_shown),
                if (state.notice != null && state.notice!.isNotEmpty)
                  Positioned(
                    right: NgPlayerLayout.noticeRight,
                    top: _shown ? NgPlayerLayout.noticeTopUnderClock : NgPlayerLayout.feedbackTop,
                    child: IgnorePointer(
                      child: NgPlayerPill(
                        text: state.notice!,
                        icon: 'alert',
                        iconColor: NgKit.warning,
                        height: NgPlayerLayout.noticeHeight,
                        maxWidth: math.max(160, size.width * .5),
                      ),
                    ),
                  ),
                if (_feedback != null)
                  Positioned(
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
        );
      },
    );
  }

  String _clock(DateTime time) =>
      ngPlayerClock(time, is24Hour: MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? false);

  Widget _controls(Size size, NgPlayerState state, NgLiveInfo info, NgTokens tokens) {
    final h = size.height;
    final w = size.width;
    final now = widget.now();
    final progress = info.progressAt(info.playhead ?? now);
    final rowTop = h - NgPlayerLayout.rowCentreUp - NgPlayerLayout.pillHeight / 2;
    final timeStyle = NgKit.text(13, 18, tokens.textPrimary, weight: FontWeight.w600, tabular: true);
    final title = (info.programTitle ?? '').isNotEmpty ? info.programTitle! : info.channelName;
    final channelLine = (info.channelNumber ?? '').isNotEmpty
        ? t.ng.s3c.player.live.channelLine(number: info.channelNumber!, name: info.channelName)
        : info.channelName;
    final range = info.start != null && info.end != null
        ? t.ng.s3c.player.live.timeRange(start: _clock(info.start!), end: _clock(info.end!))
        : null;
    final facts = [
      if ((info.programTitle ?? '').isNotEmpty) channelLine,
      if ((info.programDetail ?? '').isNotEmpty) info.programDetail!,
      ?range,
      if ((info.programTitle ?? '').isEmpty) t.ng.s3c.player.live.noGuide,
    ].join('  ·  ');
    return ExcludeFocus(
      excluding: widget.suspendFocusReclaim,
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
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: NgPlayerLayout.bottomScrim + 20,
            child: NgFadeScrim(strength: .88, fromTop: false),
          ),
          Positioned(
            key: const ValueKey('live-title'),
            left: NgPlayerLayout.left,
            top: NgPlayerLayout.logoTop,
            height: NgPlayerLayout.logoBox.height,
            width: math.max(NgPlayerLayout.logoBox.width, w / 2 - NgPlayerLayout.left),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                title,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: NgKit.text(30, 36, tokens.textPrimary, weight: FontWeight.w700),
              ),
            ),
          ),
          if (facts.isNotEmpty)
            Positioned(
              key: const ValueKey('live-facts'),
              left: NgPlayerLayout.left,
              top: NgPlayerLayout.factsTop,
              right: 200,
              child: Text(
                facts,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500),
              ),
            ),
          Positioned(
            key: const ValueKey('live-clock'),
            right: NgPlayerLayout.clockRight,
            top: NgPlayerLayout.clockTop,
            child: Text(_clock(now), style: timeStyle),
          ),
          if (progress != null) ...[
            Positioned(
              key: const ValueKey('live-progress'),
              left: NgPlayerLayout.lineInset,
              right: NgPlayerLayout.lineInset,
              top: h - NgPlayerLayout.lineCentreUp - NgPlayerLayout.lineHeight / 2,
              height: NgPlayerLayout.lineHeight,
              child: ExcludeSemantics(
                child: CustomPaint(
                  painter: _ProgressPainter(progress, tokens.accent, tokens.textPrimary.withValues(alpha: .24)),
                ),
              ),
            ),
            Positioned(
              left: NgPlayerLayout.lineInset,
              top: h - NgPlayerLayout.timesUp,
              child: Text(_clock(info.start!), style: timeStyle),
            ),
            Positioned(
              right: NgPlayerLayout.lineInset,
              top: h - NgPlayerLayout.timesUp,
              child: Text(_clock(info.end!), style: timeStyle),
            ),
          ],
          // Share the available width. Three independent overlays used to put
          // Next channel directly over Go to live on a narrow TV canvas.
          Positioned(
            left: NgPlayerLayout.lineInset,
            right: NgPlayerLayout.lineInset,
            top: rowTop,
            height: NgPlayerLayout.pillHeight,
            child: LayoutBuilder(
              builder: (context, bounds) {
                const gap = 12.0;
                return Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    Expanded(
                      child: FittedBox(
                        key: const ValueKey('live-left-pills'),
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            NgPill(
                              label: NgPlayerStrings.audioAndSubtitles,
                              icon: 'sub',
                              focusNode: _tracksNode,
                              overArt: true,
                              onPressed: () => _open(widget.onOpenTracks),
                            ),
                            if (info.canPick) ...[
                              const SizedBox(width: 12),
                              NgPill(
                                label: t.ng.s3c.player.live.channels,
                                icon: 'chapters',
                                focusNode: _channelsNode,
                                overArt: true,
                                onPressed: () => _open(widget.live.pickChannel),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: gap),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: math.max(0, (bounds.maxWidth - 2 * gap) / 3)),
                      child: FittedBox(
                        key: const ValueKey('live-transport'),
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (info.canZap) ...[
                              NgIconButton(
                                key: const ValueKey('live-prev-channel'),
                                icon: 'prev',
                                name: t.ng.s3c.player.live.previousChannel,
                                size: NgPlayerLayout.transport,
                                focusNode: _prevNode,
                                overArt: true,
                                onPressed: () => _open(() => widget.live.zap(-1)),
                              ),
                              const SizedBox(width: 16),
                            ],
                            if (info.canTimeshift) ...[
                              NgPill(
                                key: const ValueKey('live-back10'),
                                label: NgPlayerStrings.seekStep(-10),
                                focusNode: _backNode,
                                overArt: true,
                                onPressed: () => _step(-10),
                              ),
                              const SizedBox(width: 16),
                            ],
                            NgIconButton(
                              key: const ValueKey('live-play'),
                              icon: state.playing ? 'pause' : 'play',
                              name: state.playing ? NgPlayerStrings.pause : NgPlayerStrings.play,
                              size: NgPlayerLayout.playSize,
                              focusNode: _playNode,
                              overArt: true,
                              enabled: !state.locked,
                              onPressed: () {
                                _poke();
                                widget.commands.playPause();
                              },
                            ),
                            if (info.canTimeshift) ...[
                              const SizedBox(width: 16),
                              NgPill(
                                key: const ValueKey('live-forward10'),
                                label: NgPlayerStrings.seekStep(10),
                                focusNode: _forwardNode,
                                overArt: true,
                                onPressed: () => _step(10),
                              ),
                            ],
                            if (info.canZap) ...[
                              const SizedBox(width: 16),
                              NgIconButton(
                                key: const ValueKey('live-next-channel'),
                                icon: 'next',
                                name: t.ng.s3c.player.live.nextChannel,
                                size: NgPlayerLayout.transport,
                                focusNode: _nextNode,
                                overArt: true,
                                onPressed: () => _open(() => widget.live.zap(1)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: gap),
                    Expanded(
                      child: FittedBox(
                        key: const ValueKey('live-right-pills'),
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (info.canJumpToLive) ...[
                              NgPill(
                                label: t.ng.s3c.player.live.goLive,
                                icon: 'play',
                                focusNode: _goLiveNode,
                                overArt: true,
                                growFromRight: true,
                                onPressed: () => _open(widget.live.jumpToLive),
                              ),
                              const SizedBox(width: 12),
                            ],
                            if (info.canRecord) ...[
                              NgPill(
                                label: info.recording
                                    ? t.ng.s3c.player.live.stopRecording
                                    : t.ng.s3c.player.live.record,
                                icon: info.recording ? 'stop' : null,
                                focusNode: _recordNode,
                                overArt: true,
                                growFromRight: true,
                                onPressed: () => _open(widget.live.toggleRecording),
                              ),
                              const SizedBox(width: 12),
                            ],
                            if (widget.scheduledRecordingControl case final control?)
                              control(null, focusNode: _extendNode),
                            Builder(
                              builder: (pillContext) => NgPill(
                                label: NgPlayerStrings.more,
                                icon: 'more',
                                focusNode: _moreNode,
                                overArt: true,
                                growFromRight: true,
                                onPressed: () => _open(() => widget.commands.openMore(pillContext)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter(this.fraction, this.played, this.track);

  final double fraction;
  final Color played;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), Paint()..color = track);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width * fraction, size.height), r),
      Paint()..color = played,
    );
  }

  @override
  bool shouldRepaint(_ProgressPainter old) => old.fraction != fraction || old.played != played || old.track != track;
}
