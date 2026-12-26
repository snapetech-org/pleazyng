import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../focus/dpad_navigator.dart';
import '../theme/ng_tokens.dart';
import 'ng_buttons.dart';
import 'ng_glyph.dart';
import 'ng_kit_theme.dart';

/// What a toast says with its glyph: done (sage tick), neutral, error (coral alert, 6 s), progress (apricot).
enum NgToastKind { done, neutral, error, progress }

/// The toast drawn (S3-KIT §2.12): 40 tall, radius 20, the opaque chip, 14/600, an optional 16 glyph, one line.
/// With an [action] it is a snackbar: a small pill ("Undo"), 8 clear on its right.
class NgToastView extends StatelessWidget {
  const NgToastView({
    super.key,
    required this.text,
    this.icon,
    this.kind = NgToastKind.neutral,
    this.action,
    this.actionFocused = false,
  });

  final String text;
  final String? icon;
  final NgToastKind kind;
  final String? action;
  final bool actionFocused;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final glyphColor = switch (kind) {
      NgToastKind.done => NgKit.done,
      NgToastKind.error => NgKit.error,
      NgToastKind.progress => tokens.accent,
      NgToastKind.neutral => tokens.textSecondary,
    };
    final wraps = text.length > 70;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 960),
      child: NgBox(
        // One line is the board's 40 dp chip; a long message (an error with detail) wraps to up to 3 lines.
        height: wraps ? null : 40,
        constraints: wraps ? const BoxConstraints(minHeight: 40) : null,
        padding: EdgeInsets.only(left: 14, right: action != null ? 6 : 16, top: wraps ? 11 : 0, bottom: wraps ? 11 : 0),
        decoration: ShapeDecoration(
          color: NgKit.opaqueChip,
          shape: const StadiumBorder(side: BorderSide(color: NgKit.opaqueChipLine)),
          shadows: NgKit.toastShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[NgGlyph(icon!, size: 16, color: glyphColor), const SizedBox(width: 9)],
            Flexible(
              child: Text(
                text,
                maxLines: wraps ? 3 : 1,
                softWrap: wraps,
                overflow: TextOverflow.ellipsis,
                style: NgKit.text(14, 18, tokens.textPrimary, weight: FontWeight.w600),
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 15),
              NgPillView(label: action!, height: 28, state: actionFocused ? NgPartState.focus : NgPartState.rest),
            ],
          ],
        ),
      ),
    );
  }
}

/// The banner drawn (S3-KIT §2.12): in the page, 44 tall, radius 12, the opaque chip, 14 padding on the left and
/// 10 on the pill side; a 16 glyph ([iconColor]: amber warning, t2 offline), one sentence (13/18 body with the
/// [strong] words in t1 700) and one small pill.
class NgBannerView extends StatelessWidget {
  const NgBannerView({
    super.key,
    required this.text,
    this.strong,
    this.icon = 'alert',
    this.iconColor = NgKit.warning,
    this.action,
    this.actionState = NgPartState.rest,
    this.width,
  });

  /// The rest of the sentence after [strong].
  final String text;
  final String? strong;
  final String icon;
  final Color iconColor;
  final String? action;
  final NgPartState actionState;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgBox(
      width: width,
      height: 44,
      padding: const EdgeInsets.only(left: 14, right: 10),
      decoration: ShapeDecoration(
        color: NgKit.opaqueChip,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: NgKit.opaqueChipLine),
        ),
      ),
      child: Row(
        children: [
          NgGlyph(icon, size: 16, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (strong != null)
                    TextSpan(
                      text: strong,
                      style: NgKit.text(13, 18, tokens.textPrimary, weight: FontWeight.w700),
                    ),
                  if (strong != null && text.isNotEmpty) const TextSpan(text: ' '),
                  TextSpan(text: text),
                ],
              ),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: NgKit.text(13, 18, tokens.textBody, weight: FontWeight.w500),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: 10),
            NgPillView(label: action!, height: 28, state: actionState),
          ],
        ],
      ),
    );
  }
}

// ignore: unused-code
/// A focusable banner: its pill takes focus when it is the target (Up from the content); it never takes focus by
/// itself when it appears.
class NgBanner extends StatelessWidget {
  const NgBanner({
    super.key,
    required this.text,
    required this.onAction,
    required this.action,
    this.strong,
    this.icon = 'alert',
    this.iconColor = NgKit.warning,
    this.focusNode,
    this.width,
  });

  final String text;
  final String? strong;
  final String action;
  final VoidCallback onAction;
  final String icon;
  final Color iconColor;
  final FocusNode? focusNode;
  final double? width;

  @override
  Widget build(BuildContext context) => _FocusState(
    focusNode: focusNode,
    onPressed: onAction,
    builder: (state) => NgBannerView(
      text: text,
      strong: strong,
      icon: icon,
      iconColor: iconColor,
      action: action,
      actionState: state,
      width: width,
    ),
  );
}

class _FocusState extends StatefulWidget {
  const _FocusState({required this.builder, required this.onPressed, this.focusNode});

  final Widget Function(NgPartState state) builder;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  State<_FocusState> createState() => _FocusStateState();
}

class _FocusStateState extends State<_FocusState> {
  bool _focused = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: widget.focusNode,
    onFocusChange: (f) => setState(() => _focused = f),
    onKeyEvent: (node, event) {
      if (!event.logicalKey.isSelectKey) return KeyEventResult.ignored;
      if (event is KeyDownEvent) setState(() => _down = true);
      if (event is KeyUpEvent && _down) {
        setState(() => _down = false);
        widget.onPressed();
      }
      return KeyEventResult.handled;
    },
    child: GestureDetector(
      onTap: widget.onPressed,
      child: widget.builder(NgPartState(focused: _focused, pressed: _focused && _down)),
    ),
  );
}

/// One toast or snackbar to show.
@immutable
class NgToast {
  const NgToast(this.text, {this.icon, this.kind = NgToastKind.neutral, this.action, this.onAction, this.holdFor});

  final String text;
  final String? icon;
  final NgToastKind kind;

  /// Makes it a snackbar (one reversible action).
  final String? action;
  final VoidCallback? onAction;

  /// Overrides the default time on screen (4 s, 6 s for errors and snackbars).
  final Duration? holdFor;

  Duration get duration =>
      holdFor ??
      (action != null || kind == NgToastKind.error ? const Duration(seconds: 6) : const Duration(seconds: 4));
}

/// Pages with controls along the bottom edge (the video player, Now playing) mix this in: while one is on screen,
/// a host with [NgToastHost.raisedOverControls] shows its toast above them. Every other page gets the toast at the
/// bottom, where the design puts it.
mixin NgRaisesToasts<T extends StatefulWidget> on State<T> {
  bool _counted = false;
  static int _activeCount = 0;
  static final ValueNotifier<int> _onScreen = ValueNotifier(0);

  /// Whether a page with bottom controls is on screen.
  static bool get active => _activeCount > 0;

  static void _publishCountAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_onScreen.value != _activeCount) _onScreen.value = _activeCount;
    });
  }

  void _setCounted(bool counted) {
    if (_counted == counted) return;
    _counted = counted;
    _activeCount += counted ? 1 : -1;
    _publishCountAfterFrame();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Navigator and the TV shell disable tickers for retained, offstage pages.
    _setCounted(TickerMode.valuesOf(context).enabled);
  }

  @override
  void dispose() {
    _setCounted(false);
    super.dispose();
  }
}

/// Hosts toasts and snackbars over [child] (bottom centre, bottom edge at y 501, or y 420 when [raised]). A new
/// toast replaces the old one. A snackbar takes focus on its action, ignores OK for 400 ms, and any arrow, Back
/// or its 6 s returns focus to where it was. Find it with [NgToastHost.of].
class NgToastHost extends StatefulWidget {
  const NgToastHost({super.key, required this.child, this.raised = false, this.raisedOverControls = false});

  final Widget child;

  /// Above player controls (y 380 to 420).
  final bool raised;

  /// Raised only while a page with bottom controls is on screen ([NgRaisesToasts]); the app-wide host.
  final bool raisedOverControls;

  static NgToastHostState? maybeOf(BuildContext context) => context.findAncestorStateOfType<NgToastHostState>();

  @override
  State<NgToastHost> createState() => NgToastHostState();
}

class NgToastHostState extends State<NgToastHost> {
  NgToast? _current;
  Timer? _timer;
  Timer? _armTimer;
  bool _okArmed = false;
  FocusNode? _returnTo;
  final FocusNode _actionNode = FocusNode(debugLabel: 'ng-snackbar-action');
  bool _actionFocused = false;

  NgToast? get current => _current;

  void show(NgToast toast) {
    _timer?.cancel();
    setState(() {
      _current = toast;
      _okArmed = false;
    });
    _armTimer?.cancel();
    _armTimer = Timer(const Duration(milliseconds: 400), () => _okArmed = true);
    _timer = Timer(toast.duration, dismiss);
    if (toast.action != null) {
      _returnTo = FocusManager.instance.primaryFocus;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _actionNode.requestFocus();
      });
    }
  }

  void dismiss() {
    _timer?.cancel();
    _armTimer?.cancel();
    if (!mounted || _current == null) return;
    final wasSnack = _current!.action != null;
    setState(() => _current = null);
    if (wasSnack && _actionNode.hasFocus) {
      final back = _returnTo;
      _returnTo = null;
      if (back != null && back.context != null && back.canRequestFocus) back.requestFocus();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _armTimer?.cancel();
    _actionNode.dispose();
    super.dispose();
  }

  KeyEventResult _onActionKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key.isSelectKey) {
      if (event is KeyUpEvent) {
        if (_okArmed) {
          final action = _current?.onAction;
          dismiss();
          action?.call();
        }
      }
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent && (key.isDpadDirection || key.isBackKey)) {
      dismiss();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        ValueListenableBuilder<int>(
          valueListenable: NgRaisesToasts._onScreen,
          builder: (context, controlsOnScreen, _) {
            final current = _current;
            if (current == null) return const SizedBox.shrink();
            return Positioned(
              left: 0,
              right: 0,
              bottom: widget.raised || (widget.raisedOverControls && controlsOnScreen > 0) ? 120 : 39,
              child: Center(
                child: current.action == null
                    ? NgToastView(text: current.text, icon: current.icon, kind: current.kind)
                    : Focus(
                        focusNode: _actionNode,
                        onFocusChange: (f) => setState(() => _actionFocused = f),
                        onKeyEvent: _onActionKey,
                        child: NgToastView(
                          text: current.text,
                          icon: current.icon,
                          kind: current.kind,
                          action: current.action,
                          actionFocused: _actionFocused,
                        ),
                      ),
              ),
            );
          },
        ),
      ],
    );
  }
}

// ignore: unused-code
/// Shows [toast] on the nearest [NgToastHost]; returns whether one was found.
bool showNgToast(BuildContext context, NgToast toast) {
  final host = NgToastHost.maybeOf(context);
  host?.show(toast);
  return host != null;
}

/// The app-wide toast host (set up by the TV app wrapper, above the navigator so a toast shows over every page).
final GlobalKey<NgToastHostState> ngRootToastKey = GlobalKey<NgToastHostState>();

/// Shows [text] on the app-wide host: [kind] picks the glyph and the time (errors stay 6 s). False when there is no
/// host yet, so the caller can fall back.
bool ngToast(String text, {NgToastKind kind = NgToastKind.neutral, Duration? holdFor}) {
  final host = ngRootToastKey.currentState;
  if (host == null) return false;
  host.show(
    NgToast(
      text,
      kind: kind,
      icon: switch (kind) {
        NgToastKind.done => 'check',
        NgToastKind.error => 'alert',
        _ => null,
      },
      holdFor: holdFor,
    ),
  );
  return true;
}
