import 'dart:async' show unawaited;

import '../../../utils/platform_detector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../i18n/strings.g.dart';
import '../../../navigation/navigation_tabs.dart';

import '../../../widgets/app_icon.dart';
import '../../../focus/dpad_navigator.dart';
import '../focus/ng_focus_key.dart';
import '../focus/ng_focus_scope.dart';
import '../focus/ng_focus_target.dart';
import '../kit/ng_capsule.dart';
import '../onboarding/ng_onb_page.dart' show ngAppName;
import '../theme/ng_obsidian.dart';
import '../theme/ng_perf.dart';
import '../theme/ng_accent.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_glass.dart';
import '../widgets/ng_surfaces.dart';
import 'ng_rail_entries.dart';

/// Focus keys of the rail.
abstract final class NgRailKeys {
  static final NgFocusKey region = NgFocusKey('rail');

  static NgFocusKey entry(String id) => region.child(id);
}

/// The TV rail (TV-SPEC §3): a slim icon strip at rest that nothing can focus, opened to a labelled list laid
/// over the content when the shell focuses it. Up and Down move along it, Right and Select hand back to the
/// shell; Back is the shell's.
class NgRail extends StatelessWidget {
  const NgRail({
    super.key,
    required this.entries,
    required this.currentId,
    required this.open,
    required this.onChoose,
    required this.onClose,
    this.profileLeading,
    this.onTogglePinned,
    this.onMenu,
  });

  final List<NgRailEntry> entries;
  final String? currentId;
  final bool open;
  final ValueChanged<NgRailEntry> onChoose;

  /// Right: back to the content.
  final VoidCallback onClose;

  /// Replaces the profile entry's icon (the avatar).
  final Widget? profileLeading;
  final VoidCallback? onTogglePinned;

  /// The context-menu button on an entry (a library's choices).
  final ValueChanged<NgRailEntry>? onMenu;

  List<NgRailEntry> get _focusOrder => [
    ...entries.where((e) => e.focusable && !e.bottom),
    ...entries.where((e) => e.focusable && e.bottom),
  ];

  bool _move(BuildContext context, NgRailEntry from, int delta) {
    final order = _focusOrder;
    final index = order.indexWhere((e) => e.id == from.id);
    final next = index + delta;
    if (index < 0 || next < 0 || next >= order.length) return true;
    NgFocusScope.of(context).focus(NgRailKeys.entry(order[next].id));
    return true;
  }

  KeyEventResult _onKey(BuildContext context, NgRailEntry entry, KeyEvent event) {
    if (event is KeyUpEvent) {
      return SelectKeyUpSuppressor.consumeIfSuppressed(event) ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) return _handled(_move(context, entry, -1));
    if (key == LogicalKeyboardKey.arrowDown) return _handled(_move(context, entry, 1));
    if (key == LogicalKeyboardKey.arrowLeft) return KeyEventResult.handled;
    if (key == LogicalKeyboardKey.arrowRight) {
      onClose();
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent && key.isContextMenuKey && onMenu != null) {
      onMenu!(entry);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent && key.isSelectKey) {
      SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
      onChoose(entry);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  static KeyEventResult _handled(bool value) => value ? KeyEventResult.handled : KeyEventResult.ignored;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final top = entries.where((e) => !e.bottom).toList();
    final bottom = entries.where((e) => e.bottom).toList();
    final inset = open ? tokens.railSheetInset : 0.0;
    final left = open ? tokens.railSheetLeft : 0.0;
    // At rest no fill, no strip, no hairline: icons sit on the page. Open, a floating rounded sheet (S1 5.1).
    // S2 rail icons are line glyphs (fill 0, light weight), not the app's default solid bold set.
    return RepaintBoundary(
      child: AppIconStyle(
        fill: 0,
        weight: 400,
        child: AnimatedContainer(
          duration: tokens.railToggle,
          curve: Curves.easeOut,
          width: (open ? tokens.railOpenWidth : tokens.railRestWidth) + left,
          padding: EdgeInsets.fromLTRB(left, inset, 0, inset),
          child: AnimatedContainer(
            duration: tokens.railToggle,
            curve: NgObsidian.spring,
            clipBehavior: open ? Clip.antiAlias : Clip.hardEdge,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(open ? tokens.railSheetRadius : 0),
              // The glass edge (S4): a 1 dp hairline on the right at rest (6% white), a full 13% edge when open.
              border: Border.all(color: open ? const Color(0x21FFFFFF) : const Color(0x00FFFFFF)),
              boxShadow: open
                  ? [
                      BoxShadow(
                        color: const Color(0xE0000000),
                        blurRadius: NgPerf.blur(90),
                        offset: const Offset(30, 0),
                      ),
                    ]
                  : null,
            ),
            // The rail is one of the three live-glass surfaces (rail, tab bar, modals): blur 20 and saturate 140%
            // behind an obsidian gradient (88% to 44% at rest; open, a denser sheet so the page never shows through).
            // Live blur only while the sheet is open; at rest (fill 90% to 48%) a plain gradient, no backdrop pass.
            child: NgGlassBackdrop(
              live: open,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: open ? null : const Border(right: BorderSide(color: Color(0x12FFFFFF))),
                  gradient: LinearGradient(
                    colors: NgGlassBackdrop.flat
                        ? [_sheetSurface(tokens), _sheetSurface(tokens)]
                        : open
                        ? identical(tokens, NgTokens.tv)
                              ? [const Color(0xF50B0D11), const Color(0xE60A0C10)]
                              : [tokens.panelSurface, tokens.panelSurface]
                        : [tokens.base.withValues(alpha: 0.90), tokens.base.withValues(alpha: 0.48)],
                  ),
                ),
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: tokens.railOpenWidth,
                  maxWidth: tokens.railOpenWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // S3: the colour mark 24 at (52,27) at rest; open, mark 22 and "Pleazyng" 16/700 at (52,27).
                      SizedBox(height: open ? 13 : 27),
                      Padding(
                        padding: EdgeInsets.only(left: open ? 16 : 52),
                        child: Row(
                          children: [
                            if (onTogglePinned != null)
                              Material(
                                color: Colors.transparent,
                                child: SizedBox.square(
                                  dimension: open ? 22 : tokens.railMarkSize,
                                  child: IconButton(
                                    padding: EdgeInsets.zero,
                                    iconSize: 20,
                                    color: tokens.textPrimary,
                                    tooltip: open
                                        ? MaterialLocalizations.of(context).closeButtonTooltip
                                        : MaterialLocalizations.of(context).openAppDrawerTooltip,
                                    onPressed: onTogglePinned,
                                    icon: Icon(open ? Symbols.menu_open_rounded : Symbols.menu_rounded),
                                  ),
                                ),
                              )
                            else
                              Image.asset(
                                'assets/pleazyng.webp',
                                width: open ? 22 : tokens.railMarkSize,
                                height: open ? 22 : tokens.railMarkSize,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                                excludeFromSemantics: true,
                              ),
                            const SizedBox(width: 9),
                            // Flexible: at rest the mark sits 52 in, so the hidden word would run past the 208 box.
                            Flexible(
                              child: AnimatedOpacity(
                                opacity: open ? 1 : 0,
                                duration: tokens.railLabelFade,
                                child: Text(
                                  ngAppName,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.clip,
                                  style: tokens.text(16, 20, tokens.textPrimary, weight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: open ? 12 : 9.5),
                      Expanded(
                        child: _RailRoom(
                          child: SingleChildScrollView(
                            physics: PlatformDetector.isDesktopOS() ? null : const NeverScrollableScrollPhysics(),
                            clipBehavior: Clip.hardEdge,
                            child: Column(
                              children: [
                                for (var i = 0; i < top.length; i++) ...[
                                  // The open sheet groups its rows (12-10 review): 8 more after Home, and after the library
                                  // block, as on S2 rail-open.
                                  if (open && i > 0 && top[i - 1].action == NgRailAction.profile)
                                    const SizedBox(height: 6),
                                  if (open && i > 0 && _groupBreak(top[i - 1], top[i])) const SizedBox(height: 8),
                                  _entry(context, top[i], tokens),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      // The pinned group stands clear of a list long enough to scroll under it.
                      if (open && bottom.isNotEmpty) const SizedBox(height: 6),
                      for (final e in bottom) _entry(context, e, tokens),
                      SizedBox(height: open ? 8 : 26.5),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The panel surface, opaque and lifted a little above the page (12-10 review).
  static Color _sheetSurface(NgTokens tokens) =>
      Color.alphaBlend(const Color(0x0AFFFFFF), tokens.panelSurface.withValues(alpha: 1));

  static bool _isLibrary(NgRailEntry e) =>
      e.action == NgRailAction.library || e.action == NgRailAction.music || e.action == NgRailAction.hiddenLibraries;

  /// A gap between [a] and [b]: right after Home, and where the library block ends.
  static bool _groupBreak(NgRailEntry a, NgRailEntry b) =>
      a.tab == NavigationTabId.discover || (_isLibrary(a) && !_isLibrary(b)) || b.action == NgRailAction.more;

  Widget _entry(BuildContext context, NgRailEntry entry, NgTokens tokens) {
    if (!entry.focusable) {
      // Group headings only in the open sheet; at rest the icons keep their even 34 pitch.
      return AnimatedOpacity(
        opacity: open ? 1 : 0,
        duration: tokens.railLabelFade,
        child: Container(
          height: open ? 22 : 0,
          clipBehavior: Clip.hardEdge,
          decoration: const BoxDecoration(),
          alignment: Alignment.bottomLeft,
          padding: const EdgeInsets.only(left: 22, bottom: 3),
          child: Text(
            entry.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.text(12, 15, tokens.textTertiary, weight: FontWeight.w500),
          ),
        ),
      );
    }
    return _NgRailItem(
      key: ValueKey(entry.id),
      entry: entry,
      current: entry.id == currentId,
      open: open,
      leading: entry.action == NgRailAction.profile ? profileLeading : null,
      onKey: (event) => _onKey(context, entry, event),
      onTap: () => onChoose(entry),
    );
  }
}

class _NgRailItem extends StatefulWidget {
  const _NgRailItem({
    super.key,
    required this.entry,
    required this.current,
    required this.open,
    required this.onKey,
    required this.onTap,
    this.leading,
  });

  final NgRailEntry entry;
  final bool current;
  final bool open;
  final KeyEventResult Function(KeyEvent event) onKey;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  State<_NgRailItem> createState() => _NgRailItemState();
}

/// Hands the entries the rail's scroll room. It changes while the sheet's padding animates (the rail opening or
/// closing), after an entry has already scrolled into view for the old room.
class _RailRoom extends StatefulWidget {
  const _RailRoom({required this.child});

  final Widget child;

  static void dependOn(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_RailRoomScope>();

  @override
  State<_RailRoom> createState() => _RailRoomState();
}

class _RailRoomState extends State<_RailRoom> {
  final ValueNotifier<double> _room = ValueNotifier(0);

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    onNotification: (n) {
      _room.value = n.metrics.maxScrollExtent;
      return false;
    },
    child: _RailRoomScope(notifier: _room, child: widget.child),
  );
}

class _RailRoomScope extends InheritedNotifier<ValueNotifier<double>> {
  const _RailRoomScope({required super.notifier, required super.child});
}

class _NgRailItemState extends State<_NgRailItem> {
  bool _focused = false;

  /// The room changed: the focused entry (at rest, the current page's) is scrolled clear of the edge again.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _RailRoom.dependOn(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !(widget.open ? _focused : widget.current)) return;
      unawaited(Scrollable.ensureVisible(context, alignment: 0.5));
    });
  }

  /// At rest the strip shows the current page's icon: after another page was chosen, and after the sheet (which
  /// scrolls with focus) closed.
  @override
  void didUpdateWidget(_NgRailItem old) {
    super.didUpdateWidget(old);
    if (widget.open || !widget.current || (old.current && !old.open)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.open || !widget.current) return;
      unawaited(Scrollable.ensureVisible(context, alignment: 0.5));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final restCurrent = widget.current && !widget.open;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _row(context, tokens, restCurrent),
        // The active route's luminous pill (S4): 4 x 24, platinum with the art's accent glow, 8 left of the icon circle.
        // Hidden while its own row holds focus: the white focused pill already says where you are (G8).
        if (widget.current && !_focused)
          Positioned(
            left: widget.open ? 1 : 40,
            top: 0,
            bottom: 0,
            child: const Center(child: _ActivePill()),
          ),
      ],
    );
  }

  Widget _row(BuildContext context, NgTokens tokens, bool restCurrent) {
    return Padding(
      // At rest the 32 icon circles sit at x 48 to 80 on a 33 pitch (S3); open, rows 30 tall on a 32 pitch.
      padding: EdgeInsets.symmetric(horizontal: widget.open ? 8 : 48, vertical: widget.open ? 1 : 0.5),
      child: NgFocusTarget(
        focusKey: NgRailKeys.entry(widget.entry.id),
        canRequestFocus: widget.open,
        onKeyEvent: (node, event) => widget.onKey(event),
        onFocusChange: (focused) {
          setState(() => _focused = focused);
          if (focused) Scrollable.ensureVisible(context, alignment: 0.5, duration: tokens.focusMove);
        },
        child: GestureDetector(
          onTap: widget.onTap,
          child: widget.open
              ? NgListRow(
                  focused: _focused,
                  current: widget.current,
                  label: widget.entry.label,
                  icon: widget.entry.icon,
                  leading: widget.leading,
                  height: tokens.railRowHeight,
                  scaleOnFocus: false,
                  // S2 rail-open: "Switch profile" right of the owner's name, 12 t3.
                  trailing: widget.entry.action == NgRailAction.profile
                      ? // Whole or not at all: a cut "Switch profil" reads as a bug (R3).
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final style = tokens.text(
                              12,
                              16,
                              _focused ? NgCapsule.ink.withValues(alpha: .7) : tokens.textTertiary,
                              weight: FontWeight.w500,
                            );
                            final painter = TextPainter(
                              text: TextSpan(text: t.ng.switchProfile, style: style),
                              textDirection: TextDirection.ltr,
                              maxLines: 1,
                            )..layout();
                            // R10: shrinks up to 20% to fit beside the name rather than disappearing.
                            final fits = painter.width * 0.8 <= constraints.maxWidth;
                            painter.dispose();
                            return fits
                                ? FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(t.ng.switchProfile, maxLines: 1, softWrap: false, style: style),
                                  )
                                : const SizedBox.shrink();
                          },
                        )
                      : null,
                )
              : Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: restCurrent ? tokens.currentFill : null),
                    child:
                        widget.leading ??
                        AppIcon(
                          widget.entry.icon,
                          size: tokens.railIconSize,
                          color: restCurrent ? tokens.textPrimary : tokens.textPrimary.withValues(alpha: 0.72),
                          shadows: const [Shadow(color: Color(0x8C000000), blurRadius: 3, offset: Offset(0, 1))],
                        ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// The active route's pill: 4 x 24, platinum, glowing in the focused art's accent.
class _ActivePill extends StatelessWidget {
  const _ActivePill();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Color>(
    valueListenable: NgAccent.color,
    builder: (context, accent, _) => Container(
      key: const ValueKey('ng-rail-active-pill'),
      width: 3,
      height: 20,
      decoration: BoxDecoration(
        color: NgObsidian.platinum,
        borderRadius: BorderRadius.circular(2),
        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.85), blurRadius: 8)],
      ),
    ),
  );
}
