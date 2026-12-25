import 'package:flutter/material.dart';

import '../../../widgets/overlay_sheet.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_overlays.dart';
import '../theme/ng_classic_theme.dart';
import '../theme/ng_tokens.dart';
import '../widgets/ng_glass.dart';

/// Presents a player tool sheet (TrackSheet / VideoSettingsSheet) as a sleek
/// 520 dp translucent S5 Obsidian Cinema right-side drawer over the paused
/// video frame, hosting its own [OverlaySheetHost] so nested sub-sheets
/// (Shaders, Equalizer, AI Subtitles, Load File, etc.) push cleanly inside
/// the drawer without covering the left side of the video.
Future<void> showNgPlayerDrawer(BuildContext hostContext, {required WidgetBuilder builder, double width = 600}) {
  final theme = ngClassicTheme(hostContext);
  return showNgOverlay<void>(
    hostContext,
    name: 'ng-player-drawer',
    dim: NgKit.sheetDim,
    motion: NgOverlayMotion.fromRight,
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
                color: tokens.panelSurface.withValues(alpha: 0.92),
                border: Border(left: BorderSide(color: tokens.hairline, width: 1)),
              ),
              child: Theme(
                data: theme.copyWith(
                  scaffoldBackgroundColor: Colors.transparent,
                  canvasColor: Colors.transparent,
                  dialogTheme: theme.dialogTheme.copyWith(backgroundColor: Colors.transparent, elevation: 0),
                ),
                child: OverlaySheetHost(
                  onBack: () => Navigator.of(overlayContext).maybePop(),
                  // Keith's list tiles paint their focus fill on the nearest Material: without one here it was the
                  // page's, under the panel colour, so no row in his sheets ever showed focus (12-17).
                  child: Material(
                    type: MaterialType.transparency,
                    child: SafeArea(left: false, child: Builder(builder: builder)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
