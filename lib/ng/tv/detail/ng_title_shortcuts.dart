import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../../models/download_models.dart';
import '../../../profiles/active_profile_provider.dart';
import '../../../providers/catalog_sources_provider.dart';
import '../../../providers/download_provider.dart';
import '../../../providers/offline_mode_provider.dart';
import '../../../utils/app_logger.dart';
import '../../../widgets/media_context_menu.dart';
import '../kit/ng_buttons.dart';
import 'ng_movie_page.dart' show ngDetailPillGap, ngDetailUnderlay;

/// Keep the same eligibility and execution as More. Do not offer any destructive
/// shortcut. A current download opens management instead of deleting the file.
///
/// The page's row stays short (the S5 board has five pills): of More's entries only a running download and Shuffle
/// stand beside it. Download, Watchlist, Add to, Request and the bonus extras are one press away in More.
class NgTitleShortcuts extends StatefulWidget {
  const NgTitleShortcuts({super.key, required this.item, required this.height});
  final MediaItem item;
  final double height;

  /// More's entries that also get a pill on the page.
  static const onPage = {'shuffle_play'};

  @override
  State<NgTitleShortcuts> createState() => _ShortcutsState();
}

class _ShortcutsState extends State<NgTitleShortcuts> {
  List<MediaMenuChoice> _choices = const [];
  Record? _scope;
  int _serial = 0;

  Future<void> _refresh() async {
    final menu = context.findAncestorStateOfType<MediaContextMenuState>();
    final serial = ++_serial;
    if (menu == null) return;
    try {
      final choices = await menu.titleShortcuts();
      if (mounted && serial == _serial) setState(() => _choices = choices);
    } catch (error, stack) {
      appLogger.d('Title shortcuts unavailable', error: error, stackTrace: stack);
    }
  }

  Future<void> _activate(MediaMenuChoice choice) async {
    final menu = context.findAncestorStateOfType<MediaContextMenuState>();
    if (menu == null) return;
    await menu.activateShortcut(choice);
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final downloads = context.watch<DownloadProvider?>();
    final progress = downloads?.getProgress(widget.item.globalKey);
    final scope = (
      widget.item.globalKey,
      context.watch<ActiveProfileProvider?>()?.activeId,
      context.watch<OfflineModeProvider?>()?.isOffline,
      context.watch<CatalogSourcesProvider?>()?.connectedSources.map(identityHashCode).join('|'),
      progress?.status,
      downloads?.hasSyncRule(widget.item.globalKey),
    );
    if (scope != _scope) {
      _scope = scope;
      _choices = const [];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scope == _scope) unawaited(_refresh());
      });
    }
    Widget pill(String label, VoidCallback pressed, {String? icon}) => Padding(
      padding: const EdgeInsets.only(right: ngDetailPillGap),
      child: NgPill(label: label, icon: icon, height: widget.height, underlay: ngDetailUnderlay, onPressed: pressed),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (progress != null)
          pill(
            switch (progress.status) {
              DownloadStatus.queued => t.downloads.downloadQueued,
              DownloadStatus.failed => t.downloads.errorDownloadFailed,
              DownloadStatus.completed => t.navigation.downloads,
              DownloadStatus.paused => '${t.navigation.downloads} · Ⅱ ${progress.progress}%',
              DownloadStatus.cancelled => t.downloads.cancelledDownload,
              _ => '${t.navigation.downloads} · ${progress.progress}%',
            },
            () => context.findAncestorStateOfType<MediaContextMenuState>()?.showContextMenu(context),
            icon: progress.status == DownloadStatus.completed ? 'check' : 'download',
          ),
        for (final choice in _choices)
          if (NgTitleShortcuts.onPage.contains(choice.value)) pill(choice.label, () => unawaited(_activate(choice))),
      ],
    );
  }
}

/// Keep all localized labels and extra service actions reachable on a narrow TV.
class NgTitleActionStrip extends StatelessWidget {
  const NgTitleActionStrip({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      SingleChildScrollView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, child: child);
}
