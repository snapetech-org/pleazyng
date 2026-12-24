import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'rasterized_gradient.dart';

/// Top-edge fade behind a toolbar that floats over content, keeping its
/// glyphs legible against artwork without a solid chrome bar.
///
/// The fade is pure black on dark schemes — a tinted surface reads as haze
/// over backdrop artwork — and the scheme surface otherwise. [child] is laid
/// out below the status bar and inside the side insets (a landscape notch, or
/// iPhone Duo's portrait sensor column) with the standard chrome insets; the
/// fade itself stays full-bleed.
class ToolbarScrim extends StatelessWidget {
  const ToolbarScrim({super.key, required this.child, this.solid});

  final Widget child;

  /// True once the page under the toolbar has scrolled: the fade becomes a filled bar with a soft lower edge, so
  /// rows passing under the toolbar's title and buttons cannot be read through them. Null keeps the fade.
  final ValueListenable<bool>? solid;

  @override
  Widget build(BuildContext context) {
    final safePadding = MediaQuery.paddingOf(context);
    final colorScheme = Theme.of(context).colorScheme;
    final overlayColor = colorScheme.brightness == Brightness.dark ? Colors.black : colorScheme.surface;
    final solid = this.solid;
    if (solid == null) return _bar(overlayColor, safePadding, filled: false);
    return ValueListenableBuilder<bool>(
      valueListenable: solid,
      builder: (context, filled, _) =>
          _bar(filled ? Theme.of(context).scaffoldBackgroundColor : overlayColor, safePadding, filled: filled),
    );
  }

  Widget _bar(Color overlayColor, EdgeInsets safePadding, {required bool filled}) {
    return RasterizedGradient(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          overlayColor.withValues(alpha: filled ? 1 : 0.7),
          overlayColor.withValues(alpha: filled ? 1 : 0.5),
          overlayColor.withValues(alpha: filled ? 1 : 0.3),
          overlayColor.withValues(alpha: 0),
        ],
        stops: filled ? const [0.0, 0.5, 0.84, 1.0] : const [0.0, 0.3, 0.6, 1.0],
      ),
      child: Padding(
        padding: EdgeInsets.only(
          top: safePadding.top + 8,
          left: safePadding.left + 16,
          right: safePadding.right + 16,
          bottom: 16,
        ),
        child: child,
      ),
    );
  }
}
