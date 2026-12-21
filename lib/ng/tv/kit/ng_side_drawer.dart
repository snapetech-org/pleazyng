import 'package:flutter/material.dart';

import '../../../widgets/overlay_sheet.dart';
import '../theme/ng_classic_theme.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_glass.dart';
import 'ng_kit_theme.dart';
import 'ng_overlays.dart';

/// Presents any secondary TV tool or editor screen as a translucent S5
/// Obsidian Cinema right-side glass drawer over the dimmed page, hosting its
/// own [OverlaySheetHost] so nested sheets and dialogs push cleanly inside.
Future<T?>? ngSideDrawer<T>(BuildContext context, WidgetBuilder builder, {double width = 600}) {
  final theme = ngClassicTheme(context);
  return showNgOverlay<T>(
    context,
    name: 'ng-side-drawer',
    dim: NgKit.sheetDim,
    motion: NgOverlayMotion.fromRight,
    // Feature screens in drawers need the profile-scoped providers mounted
    // above the profile navigator. The root navigator sits outside that scope.
    useRootNavigator: false,
    builder: (overlayContext) {
      final tokens = NgTokens.of(overlayContext);
      return Align(
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: width,
          height: double.infinity,
          child: NgGlassBackdrop(
            blur: 18,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tokens.panelSurface.withValues(alpha: 0.94),
                border: Border(left: BorderSide(color: tokens.hairline, width: 1)),
              ),
              child: Theme(
                data: theme.copyWith(
                  scaffoldBackgroundColor: Colors.transparent,
                  canvasColor: Colors.transparent,
                  appBarTheme: theme.appBarTheme.copyWith(
                    backgroundColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                    elevation: 0,
                  ),
                  dialogTheme: theme.dialogTheme.copyWith(backgroundColor: Colors.transparent, elevation: 0),
                ),
                child: OverlaySheetHost(
                  onBack: () => Navigator.of(overlayContext).maybePop(),
                  child: SafeArea(left: false, child: Builder(builder: builder)),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
