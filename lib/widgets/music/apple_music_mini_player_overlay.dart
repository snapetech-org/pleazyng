import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/music/apple_music_playback_service.dart';
import '../../utils/platform_detector.dart';
import '../overlay_sheet.dart';
import 'apple_music_mini_player.dart';
import 'mini_player.dart';

/// Shares the profile's navigation insets and route suppression with other
/// audio controls, across portrait, landscape, desktop and TV shells.
class AppleMusicMiniPlayerOverlay extends StatefulWidget {
  const AppleMusicMiniPlayerOverlay({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  State<AppleMusicMiniPlayerOverlay> createState() => _AppleMusicMiniPlayerOverlayState();
}

class _AppleMusicMiniPlayerOverlayState extends State<AppleMusicMiniPlayerOverlay> {
  final _card = GlobalKey();
  void _measure(MiniPlayerInsetController? insets, bool visible) {
    if (insets == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _card.currentContext?.findRenderObject() as RenderBox?;
      insets.setAppleMusicOverlayHeight(visible && box?.hasSize == true ? box!.size.height + 24 : 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = AppleMusicPlaybackService.instance;
    final insets = context.watch<MiniPlayerInsetController?>();
    final suppress = context.read<MusicUiRouteObserver?>()?.suppress;
    return ListenableBuilder(
      listenable: Listenable.merge([service, OverlaySheetController.openSheetCount, ?suppress]),
      builder: (context, _) {
        final visible =
            service.current != null && suppress?.value != true && OverlaySheetController.openSheetCount.value == 0;
        _measure(insets, visible);
        if (!visible) return const SizedBox.shrink();
        final padding = MediaQuery.paddingOf(context);
        final isLtr = Directionality.of(context) == TextDirection.ltr;
        final safeStart = isLtr ? padding.left : padding.right;
        final safeEnd = isLtr ? padding.right : padding.left;
        final start = (insets?.startInset ?? 0) > safeStart ? insets!.startInset : safeStart;
        final bottom = (insets?.bottomInset ?? 0) > 0 ? insets!.bottomInset : padding.bottom;
        final card = ClipRRect(
          key: _card,
          borderRadius: BorderRadius.circular(12),
          child: AppleMusicMiniPlayer(onOpen: widget.onOpen),
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            if (PlatformDetector.shouldUseSideNavigation(context) && constraints.maxWidth >= 480) {
              return Stack(
                children: [PositionedDirectional(end: 16 + safeEnd, bottom: 16 + bottom, width: 420, child: card)],
              );
            }
            return Stack(
              children: [PositionedDirectional(start: 12 + start, end: 12 + safeEnd, bottom: 12 + bottom, child: card)],
            );
          },
        );
      },
    );
  }
}
