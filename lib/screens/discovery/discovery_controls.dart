import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../focus/focusable_button.dart';
import '../../focus/focusable_wrapper.dart';
import '../../focus/input_mode_tracker.dart';
import '../../i18n/strings.g.dart';
import '../../theme/mono_tokens.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/focusable_popup_menu_button.dart';
import '../../widgets/overlay_sheet.dart';

const _touchDevices = {PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.invertedStylus};

enum DiscoveryInput {
  touch,
  controls,
  remote;

  static bool allowsTouch(BuildContext context) =>
      !MediaQuery.accessibleNavigationOf(context) && !PlatformDetector.isTV() && !PlatformDetector.isAutomotive();

  static DiscoveryInput of(BuildContext context) {
    if (MediaQuery.accessibleNavigationOf(context)) return controls;
    if (PlatformDetector.isTVDevice() || PlatformDetector.usesTvHomeLayout()) return remote;
    if (!allowsTouch(context) || InputModeTracker.isKeyboardMode(context)) return controls;

    final pointer = InputModeTracker.pointerKindOf(context);
    final touch = pointer == null ? PlatformDetector.isMobile(context) : _touchDevices.contains(pointer);
    return touch ? DiscoveryInput.touch : controls;
  }
}

enum _Decision {
  skip,
  save;

  String get label => this == save ? t.common.save : t.discover.findNext.notNow;
  String get help => this == save ? t.discover.findNext.saveHelp : t.discover.findNext.notNowHelp;
  IconData get menuIcon => this == save ? Symbols.bookmark_add_rounded : Symbols.skip_next_rounded;

  bool pointsRight(BuildContext context) => (this == save) != (Directionality.of(context) == TextDirection.rtl);

  IconData icon(BuildContext context, {bool gesture = false}) {
    final right = pointsRight(context);
    if (gesture) return right ? Symbols.swipe_right_rounded : Symbols.swipe_left_rounded;
    return right ? Symbols.arrow_forward_rounded : Symbols.arrow_back_rounded;
  }
}

/// Passive, mirrored cues. The card and its options menu supply the actions.
class _DiscoverySwipeCues extends StatelessWidget {
  const _DiscoverySwipeCues({this.progress = 0});

  final double progress;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Row(
        children: [
          for (final decision in _Decision.values)
            Expanded(
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: _cue(context, decision)),
            ),
        ],
      ),
    ),
  );

  Widget _cue(BuildContext context, _Decision decision) {
    final amount = decision == _Decision.save ? progress : -progress;
    final colors = Theme.of(context).colorScheme;
    final color = amount > 0 ? colors.primary : colors.onSurfaceVariant;
    final label = Text(
      decision.label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
    );
    final icon = AppIcon(decision.icon(context, gesture: true), textDirection: TextDirection.ltr, color: color);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: decision == _Decision.skip
              ? [icon, const SizedBox(width: 6), Flexible(child: label)]
              : [Flexible(child: label), const SizedBox(width: 6), icon],
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 64,
          child: LinearProgressIndicator(
            value: amount.clamp(0.0, 1.0),
            minHeight: 3,
            color: colors.primary,
            backgroundColor: colors.outlineVariant,
          ),
        ),
      ],
    );
  }
}

class DiscoverySwipeCard extends StatefulWidget {
  const DiscoverySwipeCard({
    super.key,
    required this.child,
    required this.choiceId,
    required this.input,
    this.autofocus = false,
    this.onSave,
    this.onSkip,
    this.onDetails,
  });

  final Widget child;
  final String choiceId;
  final DiscoveryInput input;
  final bool autofocus;
  final VoidCallback? onSave;
  final VoidCallback? onSkip;
  final VoidCallback? onDetails;

  @override
  State<DiscoverySwipeCard> createState() => _DiscoverySwipeCardState();
}

class _DiscoverySwipeCardState extends State<DiscoverySwipeCard> {
  double _dx = 0;
  String? _dragChoiceId;
  TextDirection? _direction;

  void _resetDrag() {
    _dragChoiceId = null;
    _dx = 0;
  }

  @override
  void didUpdateWidget(DiscoverySwipeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.choiceId != oldWidget.choiceId ||
        (oldWidget.input == DiscoveryInput.touch && widget.input != DiscoveryInput.touch) ||
        (widget.onSave == null && widget.onSkip == null)) {
      _resetDrag();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final direction = Directionality.of(context);
    if (_direction != direction || !DiscoveryInput.allowsTouch(context)) _resetDrag();
    _direction = direction;
  }

  KeyEventResult _handleRemoteDirection(FocusNode node, KeyEvent event) {
    if (!node.hasPrimaryFocus) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.arrowLeft && key != LogicalKeyboardKey.arrowRight) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      final save = (key == LogicalKeyboardKey.arrowRight) == _Decision.save.pointsRight(context);
      (save ? widget.onSave : widget.onSkip)?.call();
    }
    // Consume held-key repeats and releases across card changes.
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final input = widget.input;
    final showCues = input == DiscoveryInput.touch;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final logicalDx = rtl ? -_dx : _dx;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    // Keep the touch recognizer registered in pointer mode so a hybrid device's
    // first touch can drag the card while the presentation changes.
    final canDrag = DiscoveryInput.allowsTouch(context) && (widget.onSave != null || widget.onSkip != null);
    return LayoutBuilder(
      builder: (context, constraints) {
        final threshold = (constraints.maxWidth * 0.25).clamp(64.0, 144.0);
        final progress = canDrag ? logicalDx / threshold : 0.0;
        final decision = progress > 0 ? _Decision.save : _Decision.skip;
        final ready = progress.abs() >= 1;
        final showFeedback = canDrag && _dx.abs() > 18;
        final cueHeight = MediaQuery.textScalerOf(context).scale(14) * 2.5 + 16;
        return FocusableWrapper(
          autofocus: widget.autofocus,
          autoScroll: false,
          disableScale: true,
          borderRadius: tokens(context).radiusLg,
          onSelect: widget.onDetails,
          onKeyEvent: input == DiscoveryInput.remote ? _handleRemoteDirection : null,
          child: Semantics(
            container: true,
            onTap: widget.onDetails,
            hint: widget.onDetails == null ? null : t.discover.findNext.details,
            customSemanticsActions: showCues
                ? {
                    if (widget.onSkip case final skip?) CustomSemanticsAction(label: _Decision.skip.label): skip,
                    if (widget.onSave case final save?) CustomSemanticsAction(label: _Decision.save.label): save,
                  }
                : null,
            child: Listener(
              // Flutter reports an accepted drag as ended even when its
              // pointer is cancelled by the system. Clear it before dispatch.
              onPointerCancel: canDrag
                  ? (event) {
                      if (_touchDevices.contains(event.kind)) setState(_resetDrag);
                    }
                  : null,
              child: GestureDetector(
                supportedDevices: _touchDevices,
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                dragStartBehavior: DragStartBehavior.down,
                onHorizontalDragDown: canDrag ? (_) => _dragChoiceId = widget.choiceId : null,
                onHorizontalDragUpdate: canDrag
                    ? (event) {
                        if (_dragChoiceId == widget.choiceId) setState(() => _dx += event.delta.dx);
                      }
                    : null,
                onHorizontalDragCancel: canDrag ? () => setState(_resetDrag) : null,
                onHorizontalDragEnd: canDrag
                    ? (_) {
                        final displacement = rtl ? -_dx : _dx;
                        final action = _dragChoiceId == widget.choiceId && displacement.abs() >= threshold
                            ? (displacement > 0 ? widget.onSave : widget.onSkip)
                            : null;
                        setState(_resetDrag);
                        action?.call();
                      }
                    : null,
                child: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            excludeFromSemantics: true,
                            onTap: widget.onDetails,
                            child: Transform.translate(
                              offset: Offset(reducedMotion || !canDrag ? 0 : _dx.clamp(-180.0, 180.0), 0),
                              transformHitTests: false,
                              child: widget.child,
                            ),
                          ),
                          if (showFeedback)
                            Align(
                              alignment: Alignment.topCenter,
                              child: IgnorePointer(
                                child: ExcludeSemantics(
                                  child: Material(
                                    color: ready
                                        ? Theme.of(context).colorScheme.primaryContainer
                                        : Theme.of(context).colorScheme.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(tokens(context).radiusSm),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      child: Text(
                                        ready
                                            ? '${decision.label}\n${t.discover.findNext.releaseToConfirm}'
                                            : decision.label,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                          color: ready ? Theme.of(context).colorScheme.onPrimaryContainer : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (showCues && constraints.maxHeight >= cueHeight + 20)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 8),
                        child: _DiscoverySwipeCues(progress: progress),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class DiscoveryDecisionButton extends StatelessWidget {
  const DiscoveryDecisionButton({super.key, required this.save, this.onPressed});

  final bool save;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final decision = save ? _Decision.save : _Decision.skip;
    return _DiscoveryButton(
      label: decision.label,
      icon: decision.icon(context),
      onPressed: onPressed,
      help: decision.help,
    );
  }
}

class _DiscoveryButton extends StatelessWidget {
  const _DiscoveryButton({required this.label, required this.icon, this.onPressed, this.primary = false, this.help});

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8, vertical: 8)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(tokens(context).radiusSm)),
      ),
    );
    final compact = MediaQuery.sizeOf(context).height < 440;
    final labelWidget = Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center);
    final child = compact
        ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(icon, size: 20, textDirection: TextDirection.ltr),
              const SizedBox(width: 4),
              Flexible(child: labelWidget),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, textDirection: TextDirection.ltr),
              const SizedBox(height: 2),
              labelWidget,
            ],
          );
    return Tooltip(
      message: help ?? label,
      excludeFromSemantics: true,
      child: FocusableButton(
        onPressed: onPressed,
        autoScroll: false,
        retainFocusWhenDisabled: !primary,
        child: SizedBox(
          width: double.infinity,
          child: primary
              ? FilledButton(onPressed: onPressed, style: style, child: child)
              : OutlinedButton(onPressed: onPressed, style: style, child: child),
        ),
      ),
    );
  }
}

/// Lives outside the bounded stage so long descriptions cannot hide actions.
class DiscoveryActionBar extends StatelessWidget {
  const DiscoveryActionBar({
    super.key,
    required this.choiceId,
    required this.input,
    required this.showInlineDecisions,
    required this.primaryLabel,
    required this.primaryIcon,
    this.onSkip,
    this.onSave,
    this.onOpen,
    this.onDetails,
    this.onPreview,
    this.onHide,
    this.showDetails = true,
    this.onUndo,
    this.feedback,
  });

  final String choiceId;
  final DiscoveryInput input;
  final bool showInlineDecisions;
  final String primaryLabel;
  final IconData primaryIcon;
  final VoidCallback? onSkip;
  final VoidCallback? onSave;
  final VoidCallback? onOpen;
  final VoidCallback? onDetails;
  final VoidCallback? onPreview;
  final VoidCallback? onHide;
  final bool showDetails;
  final VoidCallback? onUndo;
  final String? feedback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final touch = input == DiscoveryInput.touch;
    return ColoredBox(
      color: theme.colorScheme.surface.withValues(alpha: 0.92),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 4),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (feedback case final message?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Semantics(
                      container: true,
                      liveRegion: true,
                      child: Text(
                        message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showInlineDecisions) ...[
                      Expanded(child: DiscoveryDecisionButton(save: false, onPressed: onSkip)),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      fit: showInlineDecisions ? FlexFit.tight : FlexFit.loose,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: showInlineDecisions ? double.infinity : 320),
                        child: _DiscoveryButton(
                          label: primaryLabel,
                          icon: primaryIcon,
                          onPressed: onOpen,
                          primary: true,
                        ),
                      ),
                    ),
                    if (showInlineDecisions) ...[
                      const SizedBox(width: 8),
                      Expanded(child: DiscoveryDecisionButton(save: true, onPressed: onSave)),
                    ],
                  ],
                ),
                Row(
                  children: [
                    Expanded(child: _secondary(t.discover.findNext.undo, onUndo)),
                    if (showDetails) Expanded(child: _secondary(t.discover.findNext.details, onDetails)),
                    if (onPreview != null) Expanded(child: _secondary(t.common.preview, onPreview)),
                    FocusablePopupMenuButton<VoidCallback>(
                      key: ValueKey(choiceId),
                      tooltip: t.common.options,
                      icon: const AppIcon(Symbols.more_horiz_rounded),
                      anchorAlignment: AppMenuAnchorAlignment.end,
                      onSelected: (action) => action(),
                      itemBuilder: (_) => [
                        if (touch) ...[
                          if (onSkip case final skip?)
                            AppMenuItem(value: skip, label: _Decision.skip.label, icon: _Decision.skip.menuIcon),
                          if (onSave case final save?)
                            AppMenuItem(value: save, label: _Decision.save.label, icon: _Decision.save.menuIcon),
                        ],
                        if (onHide case final hide?)
                          AppMenuItem(
                            value: hide,
                            label: t.discover.findNext.hideFromDiscovery,
                            icon: Symbols.visibility_off_rounded,
                          ),
                        AppMenuItem(
                          value: () => showDiscoveryHelp(context),
                          label: t.discover.findNext.howItWorks,
                          icon: Symbols.help_outline_rounded,
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _secondary(String label, VoidCallback? action) => FocusableButton(
    onPressed: action,
    autoScroll: false,
    child: TextButton(
      onPressed: action,
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
      child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
    ),
  );
}

Future<void> showDiscoveryHelp(BuildContext context) => OverlaySheetController.showAdaptive<void>(
  context,
  builder: (sheetContext) {
    final input = DiscoveryInput.of(sheetContext);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(t.discover.findNext.howItWorks, style: Theme.of(sheetContext).textTheme.titleLarge),
          const SizedBox(height: 16),
          Text(t.discover.findNext.chooseHint),
          if (input == DiscoveryInput.touch) ...[const SizedBox(height: 16), const _DiscoverySwipeCues()],
          const SizedBox(height: 16),
          Text(_Decision.skip.label, style: Theme.of(sheetContext).textTheme.titleSmall),
          Text(_Decision.skip.help),
          const SizedBox(height: 16),
          Text(_Decision.save.label, style: Theme.of(sheetContext).textTheme.titleSmall),
          Text(_Decision.save.help),
          const SizedBox(height: 16),
          Text(t.discover.findNext.details, style: Theme.of(sheetContext).textTheme.titleSmall),
          Text(t.discover.findNext.openHelp),
          if (input != DiscoveryInput.touch) ...[const SizedBox(height: 16), Text(t.discover.findNext.controlsHelp)],
          if (input == DiscoveryInput.remote) ...[const SizedBox(height: 8), Text(t.discover.findNext.remoteHint)],
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FocusableButton(
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: FilledButton(onPressed: () => Navigator.of(sheetContext).pop(), child: Text(t.common.close)),
            ),
          ),
        ],
      ),
    );
  },
);
