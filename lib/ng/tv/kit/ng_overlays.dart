import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../focus/back_press.dart';
import '../debug/ng_legacy_detector.dart';
import '../../../i18n/strings.g.dart';
import '../theme/ng_obsidian.dart';
import '../theme/ng_perf.dart';
import '../widgets/ng_glass.dart';
import '../theme/ng_tokens.dart';
import 'ng_buttons.dart';
import 'ng_glyph.dart';
import 'ng_headers.dart';
import 'ng_kit_theme.dart';

/// What a floating surface sits over, which decides its fill (S3-KIT §2.9): the plain page (opaque #0E1014), art
/// (thick glass .94, one per screen) or video (opaque #0B0D11).
enum NgSurfaceOver { page, art, video }

Color ngSurfaceColor(NgSurfaceOver over) => switch (over) {
  NgSurfaceOver.page => NgKit.dialogSurface,
  NgSurfaceOver.art => NgKit.glassSurface,
  NgSurfaceOver.video => NgKit.playerSurface,
};

/// The floating surface itself: radius 20, a 1 dp line at .10 and the surface shadow.
class NgSurfaceBox extends StatelessWidget {
  const NgSurfaceBox({
    super.key,
    required this.child,
    this.over = NgSurfaceOver.page,
    this.width,
    this.height,
    this.padding = EdgeInsets.zero,
    this.color,
    this.liquid = false,
    this.sheet = false,
  });

  /// The S5 side sheet finish: flush with the right edge, 10 dp left corners, a left hairline, no all-round rim.
  /// Place it with right 0, top 0, bottom 0.
  final bool sheet;

  /// Liquid Glass finish: fill rgba(14,17,24,.88), blur 24, radius 26, 1 dp white-14% border with a 28% top edge.
  final bool liquid;

  final Widget child;
  final NgSurfaceOver over;
  final double? width;
  final double? height;
  final EdgeInsets padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (sheet) return NgSheetSurface(width: width, height: height, child: child);
    final radius = BorderRadius.all(Radius.circular(liquid ? 14 : 12));
    if (liquid) {
      final glass = NgBox(
        width: width,
        height: height,
        padding: padding,
        decoration: ShapeDecoration(
          color: NgTokens.of(
            context,
          ).surfaceFor(NgGlassBackdrop.flat ? const Color(0xFF0E1118) : const Color(0xE00E1118)),
          shape: RoundedRectangleBorder(borderRadius: radius),
          shadows: NgKit.surfaceShadow,
        ),
        child: child,
      );
      return CustomPaint(
        foregroundPainter: NgGlassEdgePainter(
          radius: radius,
          highlight: NgObsidian.glassInnerHighlightModal,
          border: 0.14,
          topRim: 0.28,
        ),
        child: NgGlassBackdrop(borderRadius: radius, blur: 24, child: glass),
      );
    }
    final box = NgBox(
      width: width,
      height: height,
      padding: padding,
      decoration: ShapeDecoration(
        color: color ?? NgTokens.of(context).surfaceFor(ngSurfaceColor(over)),
        // A lift of white 6% at the top fading out, over the obsidian fill (S4 glass fill, no live blur needed
        // under an opaque surface).
        shape: RoundedRectangleBorder(borderRadius: radius),
        shadows: NgKit.surfaceShadow,
      ),
      child: child,
    );
    // Modals are one of the three glass surfaces: the specular 1 dp edge with a brighter top rim and the inner top
    // highlight; over art the surface is translucent, so it also blurs what is behind it.
    final edged = CustomPaint(
      foregroundPainter: NgGlassEdgePainter(radius: radius, highlight: NgObsidian.glassInnerHighlightModal),
      child: box,
    );
    return over == NgSurfaceOver.art ? NgGlassBackdrop(borderRadius: radius, child: edged) : edged;
  }
}

/// The S5 right-hand sheet surface: fill rgba(15,18,24,.95), 10 dp left corners, a 1 px left line and a soft shadow
/// to the left. No blur (the Shield).
class NgSheetSurface extends StatelessWidget {
  const NgSheetSurface({super.key, required this.child, this.width, this.height});

  final Widget child;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('ng-sheet-surface'),
    decoration: BoxDecoration(
      color: NgTokens.of(context).surfaceFor(const Color(0xF20F1218)),
      borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
      boxShadow: [
        BoxShadow(
          color: const Color(0xC7000000),
          blurRadius: NgPerf.blur(52),
          offset: const Offset(-20, 0),
          spreadRadius: -8,
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            child,
            const Positioned(left: 0, top: 0, bottom: 0, width: 1, child: ColoredBox(color: Color(0x17FFFFFF))),
          ],
        ),
      ),
    ),
  );
}

/// A dialog card (S3-KIT §2.10): [width] 420 (566 for input with the keyboard), radius 20, padding 22/24/24,
/// opaque #0E1014. Title 20/26 700 (with an optional [icon] 22 before it, coral for errors); [body] 14/20 in the
/// body colour, 8 below; [content] after it; [actions] 20 below, 3 in, [ngPillGap] apart.
class NgDialogCard extends StatelessWidget {
  const NgDialogCard({
    super.key,
    required this.title,
    this.body,
    this.content,
    this.actions = const [],
    this.icon,
    this.iconColor,
    this.width = 420,
    this.padding = const EdgeInsets.fromLTRB(24, 22, 24, 24),
  });

  final String title;
  final String? body;
  final Widget? content;
  final List<Widget> actions;
  final String? icon;
  final Color? iconColor;
  final double width;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final titleText = Text(title, style: NgKit.text(20, 26, tokens.textPrimary, weight: FontWeight.w700));
    return NgSurfaceBox(
      width: width,
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null)
            Row(
              children: [
                NgGlyph(icon!, size: 22, color: iconColor ?? NgKit.error),
                const SizedBox(width: 10),
                Expanded(child: titleText),
              ],
            )
          else
            titleText,
          if (body != null) ...[
            const SizedBox(height: 8),
            Text(body!, maxLines: 6, overflow: TextOverflow.ellipsis, style: NgKit.text(14, 20, tokens.textBody)),
          ],
          ?content,
          if (actions.isNotEmpty) ...[const SizedBox(height: 20), NgPillRow(blockVertical: true, children: actions)],
        ],
      ),
    );
  }
}

/// Pushes [builder] as a kit overlay route on the root navigator: [dim] over the page (dialogs .58, sheets .38),
/// focus trapped inside, returned to the opener on close; Back pops with null. Every NG dialog, sheet and panel
/// goes through here, so this is the one seam that swaps upstream dialogs for the kit.
Future<T?> showNgOverlay<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  Color dim = NgKit.dialogDim,
  String name = 'ng-overlay',
  NgOverlayMotion motion = NgOverlayMotion.fade,
  bool useRootNavigator = true,
  bool barrierDismissible = true,
}) {
  return Navigator.of(
    context,
    rootNavigator: useRootNavigator,
  ).push<T>(NgOverlayRoute<T>(builder: builder, dim: dim, name: name, motion: motion, dismissible: barrierDismissible));
}

/// How an overlay comes in: dialogs fade (150 ms); side panels and pickers slide 24 dp from the right (250 ms);
/// bottom sheets rise 24 dp.
enum NgOverlayMotion { fade, fromRight, fromBottom }

/// The route under every kit overlay.
class NgOverlayRoute<T> extends PopupRoute<T> {
  NgOverlayRoute({
    required this.builder,
    required this.dim,
    required String name,
    this.motion = NgOverlayMotion.fade,
    this.dismissible = true,
  }) : super(settings: RouteSettings(name: name));

  final WidgetBuilder builder;
  final Color dim;
  final NgOverlayMotion motion;
  final bool dismissible;

  @override
  Color? get barrierColor => dim;

  @override
  bool get barrierDismissible => dismissible;

  @override
  String? get barrierLabel => t.ng.s3.kit.dismiss;

  @override
  Duration get transitionDuration =>
      motion == NgOverlayMotion.fade ? const Duration(milliseconds: 150) : const Duration(milliseconds: 250);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    return NgSurface(
      name: settings.name ?? 'ng-overlay',
      child: _NgOverlayBack(
        child: FocusTraversalGroup(child: Builder(builder: builder)),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: NgKit.ease);
    final faded = FadeTransition(opacity: curved, child: child);
    return switch (motion) {
      NgOverlayMotion.fade => faded,
      NgOverlayMotion.fromRight => SlideTransition(
        position: Tween(begin: const Offset(24 / 960, 0), end: Offset.zero).animate(curved),
        child: faded,
      ),
      NgOverlayMotion.fromBottom => SlideTransition(
        position: Tween(begin: const Offset(0, 24 / 540), end: Offset.zero).animate(curved),
        child: faded,
      ),
    };
  }
}

/// Back (and Escape) pops the top overlay with null when nothing inside handled it.
class _NgOverlayBack extends StatelessWidget {
  const _NgOverlayBack({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      BackKeyOwner(onBack: () => unawaited(Navigator.of(context).maybePop()), child: child);
}

/// Centres a dialog card on the 960 x 540 screen.
class NgCentered extends StatelessWidget {
  const NgCentered({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(child: child);
}

/// The right-hand sheet frame (S3-KIT §2.9): [width] (picker 300, side panel 340, two columns 500), right edge 36
/// from the screen edge, y 14 to 526 (or as tall as the content, min 200, top-aligned at 14 when [fitContent]),
/// radius 20; [title] 20/26 at 24 in and 16 down with an optional [trailing] (a small pill) at the right and
/// [subtitle] under it; the list ([child]) from 12 in; the hint line bottom left.
class NgSheetFrame extends StatelessWidget {
  const NgSheetFrame({
    super.key,
    required this.title,
    required this.child,
    this.width = 340,
    this.over = NgSurfaceOver.page,
    this.subtitle,
    this.trailing,
    this.hints,
    this.fitContent = false,
    this.listTop,
  });

  final String title;
  final Widget child;
  final double width;
  final NgSurfaceOver over;
  final String? subtitle;
  final Widget? trailing;

  /// The hint line; Back closes when null, none when empty.
  final List<NgHint>? hints;
  final bool fitContent;

  /// Where the list starts below the surface top (default 58, or 76 with a [subtitle]).
  final double? listTop;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final top = listTop ?? (subtitle != null ? 76.0 : 58.0);
    // S5: a full-height panel flush with the right edge (10 dp left corners, a 1 px left line), the header over a
    // hairline, the list below. No key hints.
    final surface = NgSheetSurface(
      width: width,
      child: Stack(
        children: [
          Positioned(
            left: 22,
            right: trailing == null ? 22 : 110,
            top: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NgPanelTitle(title, size: 17.5, lineHeight: 22),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: NgKit.text(10.6, 14, tokens.textTertiary, weight: FontWeight.w500),
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) Positioned(right: 12, top: 22, child: trailing!),
          Positioned(
            left: 0,
            right: 0,
            top: top - 6,
            height: 1,
            child: ColoredBox(color: const Color(0x12FFFFFF)),
          ),
          Positioned(left: 14, right: 14, top: top + 4, bottom: 12, child: child),
        ],
      ),
    );
    return Stack(children: [Positioned(right: 0, top: 0, bottom: 0, child: surface)]);
  }
}

/// A scrolling list for a sheet or panel that keeps the focused row in view, fades its clipped bottom edge over
/// 40 dp in [fadeColor] and shows the scroll thumb.
class NgSheetList extends StatefulWidget {
  const NgSheetList({
    super.key,
    required this.children,
    this.fadeColor = NgKit.dialogSurface,
    this.gap = 2,
    this.initialOffset = 0,
  });

  final List<Widget> children;

  /// Where the list starts scrolled to (a long list opening on its chosen row builds that row at once).
  final double initialOffset;
  final Color fadeColor;
  final double gap;

  @override
  State<NgSheetList> createState() => _NgSheetListState();
}

class _NgSheetListState extends State<NgSheetList> {
  late final ScrollController _scroll = ScrollController(initialScrollOffset: widget.initialOffset);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
        listenable: _scroll,
        builder: (context, _) {
          final hasClients = _scroll.hasClients && _scroll.position.hasContentDimensions;
          final max = hasClients ? _scroll.position.maxScrollExtent : 0.0;
          final offset = hasClients ? _scroll.offset : 0.0;
          final viewport = constraints.maxHeight;
          final overflow = max > 0;
          return Stack(
            children: [
              // The first layout's extent arrives after this build: re-read it, so the fade and the thumb show at once.
              NotificationListener<ScrollMetricsNotification>(
                onNotification: (_) {
                  if (mounted) setState(() {});
                  return false;
                },
                child: ListView(
                  controller: _scroll,
                  padding: EdgeInsets.zero,
                  children: [
                    for (var i = 0; i < widget.children.length; i++) ...[
                      if (i > 0) SizedBox(height: widget.gap),
                      NgKeepVisible(child: widget.children[i]),
                    ],
                  ],
                ),
              ),
              if (overflow && offset < max - 1)
                Positioned(
                  left: -12,
                  right: -12,
                  bottom: 0,
                  height: 40,
                  child: NgEdgeFade(color: NgTokens.of(context).surfaceFor(widget.fadeColor)),
                ),
              if (overflow)
                Positioned(
                  right: -8,
                  top: 0,
                  child: NgScrollThumb(
                    height: viewport,
                    start: offset / (max + viewport),
                    fraction: viewport / (max + viewport),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Scrolls its whole child into view when focus lands inside it (a shelf with its title).
class NgKeepVisible extends StatelessWidget {
  const NgKeepVisible({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (focused) {
      if (focused) {
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: const Duration(milliseconds: 150),
        );
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          duration: const Duration(milliseconds: 150),
        );
      }
    },
    child: child,
  );
}

// ignore: unused-code
/// The bottom sheet frame (S3-KIT §2.11): x 36 to 924, bottom at 526, up to 260 tall, radius 20; [title] 16/20
/// at 24 in with an optional [note] (12/500 t2) on the same line; one row of chips or cards ([child]); the hint
/// bottom left.
class NgBottomSheetFrame extends StatelessWidget {
  const NgBottomSheetFrame({
    super.key,
    required this.title,
    required this.child,
    this.note,
    this.height = 126,
    this.over = NgSurfaceOver.video,
    this.hints,
  });

  final String title;
  final String? note;
  final Widget child;
  final double height;
  final NgSurfaceOver over;

  /// The hint line; Back closes when null, none when empty.
  final List<NgHint>? hints;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final hintList = hints ?? ngBackCloses();
    return Stack(
      children: [
        Positioned(
          left: NgKit.surfaceInsetX,
          right: NgKit.surfaceInsetX,
          bottom: NgKit.surfaceInsetY,
          height: height,
          child: NgSurfaceBox(
            over: over,
            child: Stack(
              children: [
                Positioned(
                  left: 24,
                  top: 18,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(title, style: NgKit.text(16, 20, tokens.textPrimary, weight: FontWeight.w700)),
                      if (note != null) ...[
                        const SizedBox(width: 12),
                        Text(note!, style: NgKit.text(12, 16, tokens.textSecondary, weight: FontWeight.w500)),
                      ],
                    ],
                  ),
                ),
                Positioned(left: 27, right: 24, top: 54, child: child),
                if (hintList.isNotEmpty) Positioned(left: 24, bottom: 15, child: NgKeyHints(hintList)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A region narrower than the screen that hosts routes of its own (the settings page right of the rail). A
/// full-screen page opened inside it ([NgFullScreen]) is drawn over the whole screen.
class NgInsetHost extends InheritedWidget {
  const NgInsetHost({super.key, required super.child});

  static bool contains(BuildContext context) => context.getInheritedWidgetOfExactType<NgInsetHost>() != null;

  @override
  bool updateShouldNotify(NgInsetHost oldWidget) => false;
}

/// A page drawn over the whole screen even when it is opened inside an [NgInsetHost]; elsewhere [child] as it is.
/// Focus and Back still follow the page's place on its navigator.
class NgFullScreen extends StatefulWidget {
  const NgFullScreen({super.key, required this.child});

  final Widget child;

  @override
  State<NgFullScreen> createState() => _NgFullScreenState();
}

class _NgFullScreenState extends State<NgFullScreen> {
  final OverlayPortalController _portal = OverlayPortalController();

  @override
  void initState() {
    super.initState();
    _portal.show();
  }

  @override
  Widget build(BuildContext context) {
    if (!NgInsetHost.contains(context)) return widget.child;
    return OverlayPortal(
      controller: _portal,
      overlayLocation: OverlayChildLocation.rootOverlay,
      overlayChildBuilder: (_) => widget.child,
      child: const SizedBox.expand(),
    );
  }
}
