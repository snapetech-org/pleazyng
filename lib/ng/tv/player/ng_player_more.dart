import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../focus/back_press.dart';
import '../../../focus/dpad_navigator.dart';
import '../../../i18n/strings.g.dart';
import '../../../services/sleep_timer_service.dart';
import '../../../utils/formatters.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_overlays.dart';
import '../kit/ng_rows.dart';
import '../kit/ng_kit_theme.dart';

/// Everything the player More sheet shows, read off the player by the adapter (Keith's state, Keith's callbacks).
/// A null value or callback hides its row. The rare options (HDR, shaders, motion, equalizer, performance overlay,
/// file info, Watch Together room and the rest) stay in Keith's full options sheet behind [openAdvanced].
class NgMoreConfig {
  const NgMoreConfig({
    required this.title,
    required this.autoPlayNext,
    required this.onAutoPlayNext,
    this.showAutoPlayNext = true,
    required this.sleepTimer,
    required this.openAdvanced,
    this.startOnAdvanced = false,
    this.startOn,
    this.speed,
    this.onSpeed,
    this.zoom,
    this.onZoom,
    this.ambient,
    this.onAmbient,
    this.subtitleTiming,
    this.openSubtitleTiming,
    this.audioTiming,
    this.openAudioTiming,
  });

  final String title;

  /// Playing speed (1.0 normal); both null hides the row (live TV, no control).
  final double? speed;
  final Future<void> Function(double rate)? onSpeed;

  /// Picture zoom (1.0 none); both null hides the row.
  final double? zoom;
  final ValueChanged<double>? onZoom;

  final ValueListenable<bool> autoPlayNext;
  final ValueChanged<bool> onAutoPlayNext;

  /// False hides the switch: a film with nothing queued after it has no next episode.
  final bool showAutoPlayNext;
  final SleepTimerService sleepTimer;

  /// Ambient lighting; null hides the row.
  final bool? ambient;
  final VoidCallback? onAmbient;

  final String? subtitleTiming;
  final void Function(BuildContext context)? openSubtitleTiming;
  final String? audioTiming;
  final void Function(BuildContext context)? openAudioTiming;

  /// Keith's full options sheet (everything the rows here do not cover), over this one.
  final void Function(BuildContext context) openAdvanced;

  /// The sheet comes back from his options: the focus starts on that row, not on the first.
  final bool startOnAdvanced;

  /// The sheet comes back from the timing bar that row opened: the focus starts on that row.
  final NgMoreRow? startOn;

  static const List<double> speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5, 3.0, 3.5, 4.0, 5.0, 6.0, 7.0];
  static const List<double> zooms = [0.5, 0.75, 0.9, 1.0, 1.1, 1.2, 1.3, 1.4, 1.5, 1.75, 2.0];
  static const List<int> sleepMinutes = [5, 10, 15, 30, 45, 60, 90, 120];
}

/// Opens the More sheet over the playing film (the dlg-05 side panel: slides in from the right over a light dim).
Future<void> showNgMoreSheet(BuildContext context, {required NgMoreConfig config}) => showNgOverlay<void>(
  context,
  name: 'ng-player-more',
  dim: NgKit.sheetDim,
  motion: NgOverlayMotion.fromRight,
  builder: (_) => NgMoreSheet(config: config),
);

/// A row of the menu that opens a sheet of its own, closing this one.
enum NgMoreRow { subtitleTiming, audioTiming }

enum _MorePage { menu, speed, zoom, sleep }

/// The player More sheet: playback, picture and sync rows in NG style, Advanced for the rest. Speed, Zoom and
/// Sleep timer open a pick list in the same sheet (Back returns to the menu).
class NgMoreSheet extends StatefulWidget {
  const NgMoreSheet({super.key, required this.config});

  final NgMoreConfig config;

  static const double width = 340;

  @override
  State<NgMoreSheet> createState() => _NgMoreSheetState();
}

class _NgMoreSheetState extends State<NgMoreSheet> {
  _MorePage _page = _MorePage.menu;

  /// The list the menu was reached from; Back and a pick land the focus on that list's row.
  _MorePage? _from;
  late double? _speed = widget.config.speed;
  late double? _zoom = widget.config.zoom;
  late bool? _ambient = widget.config.ambient;

  NgMoreConfig get _c => widget.config;

  void _go(_MorePage page) {
    if (page == _MorePage.menu) return _toMenu();
    setState(() => _page = page);
  }

  final FocusNode _speedNode = FocusNode(debugLabel: 'ng-more-speed');
  final FocusNode _sleepNode = FocusNode(debugLabel: 'ng-more-sleep');
  final FocusNode _zoomNode = FocusNode(debugLabel: 'ng-more-zoom');
  final FocusNode _subNode = FocusNode(debugLabel: 'ng-more-sub-timing');
  final FocusNode _audioNode = FocusNode(debugLabel: 'ng-more-audio-timing');

  /// Back from a pick list (or a pick) lands on the row that opened it. Asked for by node once the menu is built,
  /// not only by autofocus: an autofocus is dropped while the list row that is going away still holds the focus.
  void _toMenu() {
    final from = _page;
    if (from == _MorePage.menu) return;
    setState(() {
      _from = from;
      _page = _MorePage.menu;
    });
    final node = switch (from) {
      _MorePage.speed => _speedNode,
      _MorePage.sleep => _sleepNode,
      _MorePage.zoom => _zoomNode,
      _MorePage.menu => null,
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _page == _MorePage.menu && node != null && node.context != null) node.requestFocus();
    });
  }

  @override
  void initState() {
    super.initState();
    final row = switch (widget.config.startOn) {
      NgMoreRow.subtitleTiming => _subNode,
      NgMoreRow.audioTiming => _audioNode,
      null => null,
    };
    if (row != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && row.context != null) row.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    for (final n in [_speedNode, _sleepNode, _zoomNode, _subNode, _audioNode]) {
      n.dispose();
    }
    super.dispose();
  }

  final BackPressGate _backGate = BackPressGate();

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (!event.logicalKey.isBackKey || _page == _MorePage.menu) return KeyEventResult.ignored;
    return _backGate.handle(event, () => _go(_MorePage.menu));
  }

  /// The system's Back: a pick list returns to the menu, the menu closes the sheet.
  void _systemBack() {
    if (_page == _MorePage.menu) {
      unawaited(Navigator.maybePop(context));
    } else {
      _go(_MorePage.menu);
    }
  }

  String _sleepValue() {
    final timer = _c.sleepTimer;
    if (!timer.isActive) return t.common.off;
    if (timer.isEndOfVideoMode) return t.ng.s3c.player.more.endOfVideo;
    final remaining = timer.remainingTime;
    if (remaining == null) return t.common.off;
    return t.videoSettings.sleepTimerActive(duration: formatDurationWithSeconds(remaining));
  }

  bool _near(double? a, double b) => a != null && (a - b).abs() < 0.01;

  String _percent(double scale) => '${(scale * 100).round()}%';

  // --- Menu ---------------------------------------------------------------------------------------------------

  List<Widget> _menu() {
    final m = t.ng.s3c.player.more;
    return [
      Padding(padding: const EdgeInsets.fromLTRB(12, 0, 0, 4), child: NgGroupLabel(m.groupPlayback)),
      if (_c.onSpeed != null && _speed != null)
        NgRow(
          key: const ValueKey('ng-more-speed'),
          focusNode: _speedNode,
          label: m.speed,
          icon: 'speed',
          small: true,
          autofocus: _from == _MorePage.speed || (_from == null && !_c.startOnAdvanced && _c.startOn == null),
          end: NgRowEnd.value(formatPlaybackRate(_speed!, normalAtOne: true)),
          onPressed: () => _go(_MorePage.speed),
        ),
      ListenableBuilder(
        listenable: _c.sleepTimer,
        builder: (context, _) => NgRow(
          key: const ValueKey('ng-more-sleep'),
          focusNode: _sleepNode,
          label: m.sleepTimer,
          icon: 'moon',
          small: true,
          autofocus:
              _from == _MorePage.sleep ||
              (_from == null && _c.startOn == null && (_c.onSpeed == null || _speed == null)),
          end: NgRowEnd.value(_sleepValue()),
          onPressed: () => _go(_MorePage.sleep),
        ),
      ),
      if (_c.showAutoPlayNext)
        ValueListenableBuilder<bool>(
          valueListenable: _c.autoPlayNext,
          builder: (context, on, _) => NgSwitchRow(
            key: const ValueKey('ng-more-autoplay'),
            label: m.autoPlayNext,
            icon: 'next',
            small: true,
            value: on,
            onChanged: _c.onAutoPlayNext,
          ),
        ),
      if (_c.zoom != null || _c.ambient != null || _c.subtitleTiming != null || _c.audioTiming != null) ...[
        const SizedBox(height: 10),
        Padding(padding: const EdgeInsets.fromLTRB(12, 0, 0, 4), child: NgGroupLabel(m.groupPictureSync)),
      ],
      if (_c.onZoom != null && _zoom != null)
        NgRow(
          key: const ValueKey('ng-more-zoom'),
          focusNode: _zoomNode,
          label: m.zoom,
          icon: 'expand',
          small: true,
          autofocus: _from == _MorePage.zoom,
          end: NgRowEnd.value(_percent(_zoom!)),
          onPressed: () => _go(_MorePage.zoom),
        ),
      if (_c.onAmbient != null && _ambient != null)
        NgSwitchRow(
          key: const ValueKey('ng-more-ambient'),
          label: m.ambient,
          icon: 'palette',
          small: true,
          value: _ambient!,
          onChanged: (_) {
            _c.onAmbient!();
            setState(() => _ambient = !_ambient!);
          },
        ),
      if (_c.openSubtitleTiming != null)
        Builder(
          builder: (rowContext) => NgRow(
            key: const ValueKey('ng-more-sub-timing'),
            focusNode: _subNode,
            label: t.ng.s3c.player.panels.subtitleTiming,
            icon: 'clock',
            small: true,
            end: _c.subtitleTiming == null ? NgRowEnd.chevron() : NgRowEnd.value(_c.subtitleTiming!),
            onPressed: () => _c.openSubtitleTiming!(rowContext),
          ),
        ),
      if (_c.openAudioTiming != null && _c.audioTiming != null)
        Builder(
          builder: (rowContext) => NgRow(
            key: const ValueKey('ng-more-audio-timing'),
            focusNode: _audioNode,
            label: t.ng.s3c.player.panels.audioTiming,
            icon: 'audio',
            small: true,
            end: NgRowEnd.value(_c.audioTiming!),
            onPressed: () => _c.openAudioTiming!(rowContext),
          ),
        ),
      const SizedBox(height: 10),
      Padding(padding: const EdgeInsets.fromLTRB(12, 0, 0, 4), child: NgGroupLabel(m.groupAdvanced)),
      Builder(
        builder: (rowContext) => NgRow(
          key: const ValueKey('ng-more-advanced'),
          label: m.advanced,
          caption: m.advancedCaption,
          icon: 'more',
          small: false,
          autofocus: _c.startOnAdvanced,
          end: NgRowEnd.chevron(),
          onPressed: () => _c.openAdvanced(rowContext),
        ),
      ),
    ];
  }

  // --- Pick lists -----------------------------------------------------------------------------------------------

  List<Widget> _speedList() => [
    for (final speed in NgMoreConfig.speeds)
      NgChoiceRow(
        key: ValueKey('ng-more-speed-$speed'),
        label: formatPlaybackRate(speed, normalAtOne: true),
        small: true,
        chosen: _near(_speed, speed),
        autofocus: _near(_speed, speed),
        onPressed: () {
          unawaited(_c.onSpeed!(speed));
          setState(() => _speed = speed);
          _toMenu();
        },
      ),
  ];

  List<Widget> _zoomList() => [
    NgRow(
      key: const ValueKey('ng-more-zoom-reset'),
      label: t.common.reset,
      icon: 'restart',
      small: true,
      onPressed: () {
        _c.onZoom!(1.0);
        setState(() => _zoom = 1.0);
        _toMenu();
      },
    ),
    for (final scale in NgMoreConfig.zooms)
      NgChoiceRow(
        key: ValueKey('ng-more-zoom-$scale'),
        label: _percent(scale),
        small: true,
        chosen: _near(_zoom, scale),
        autofocus: _near(_zoom, scale),
        onPressed: () {
          _c.onZoom!(scale);
          setState(() => _zoom = scale);
          _toMenu();
        },
      ),
  ];

  List<Widget> _sleepList() {
    final timer = _c.sleepTimer;
    final activeMinutes = timer.isActive && !timer.isEndOfVideoMode ? timer.originalDuration?.inMinutes : null;
    void done() => _toMenu();
    return [
      NgChoiceRow(
        key: const ValueKey('ng-more-sleep-off'),
        label: t.common.off,
        small: true,
        chosen: !timer.isActive,
        autofocus: !timer.isActive,
        onPressed: () {
          timer.cancelTimer();
          done();
        },
      ),
      NgChoiceRow(
        key: const ValueKey('ng-more-sleep-end'),
        label: t.videoControls.sleepTimerEndOfVideo,
        small: true,
        chosen: timer.isEndOfVideoMode,
        autofocus: timer.isEndOfVideoMode,
        onPressed: () {
          timer.armEndOfVideo();
          done();
        },
      ),
      for (final minutes in NgMoreConfig.sleepMinutes)
        NgChoiceRow(
          key: ValueKey('ng-more-sleep-$minutes'),
          label: formatDurationTextual(minutes * 60 * 1000, abbreviated: false),
          small: true,
          chosen: activeMinutes == minutes,
          autofocus: activeMinutes == minutes,
          onPressed: () {
            timer.startTimer(Duration(minutes: minutes));
            done();
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final m = t.ng.s3c.player.more;
    final (title, rows) = switch (_page) {
      _MorePage.menu => (m.title, _menu()),
      _MorePage.speed => (m.speed, _speedList()),
      _MorePage.zoom => (m.zoom, _zoomList()),
      _MorePage.sleep => (m.sleepTimer, _sleepList()),
    };
    return SystemBackHandler(
      onBack: _systemBack,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _key,
        child: NgSheetFrame(
          key: ValueKey('ng-more-$_page'),
          title: title,
          subtitle: _page == _MorePage.menu ? _c.title : null,
          width: NgMoreSheet.width,
          over: NgSurfaceOver.video,
          hints: _page == _MorePage.menu ? null : [(t.ng.s3.kit.keyBack, m.backToMore)],
          child: NgSheetList(fadeColor: NgKit.playerSurface, children: rows),
        ),
      ),
    );
  }
}
