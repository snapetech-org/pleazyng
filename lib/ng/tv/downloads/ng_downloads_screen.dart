import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../../models/download_command.dart';
import '../../../mixins/refreshable.dart';
import '../../../navigation/main_screen_scope.dart';
import '../../../providers/download_provider.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../providers/offline_mode_provider.dart';
import '../../../providers/watch_state_store.dart';
import '../../../screens/downloads/downloads_screen.dart' show DownloadsScreen;
import '../../../services/music/music_playback_service.dart';
import '../../../services/background_work_diagnostics_service.dart';
import '../../../utils/download_deletion_confirmation.dart';
import '../../../utils/download_command_feedback.dart';
import '../../../utils/error_message_utils.dart';
import '../../../utils/media_navigation_helper.dart';
import '../../../utils/music_navigation.dart';
import '../../../utils/snackbar_helper.dart';
import '../../../widgets/background_download_warning_banner.dart';
import '../../../widgets/media_context_menu.dart';
import '../../../widgets/system_clock.dart';
import '../../../widgets/watched_indicator.dart';
import '../../core/downloads/ng_downloads_model.dart';
import '../detail/ng_more_panel.dart';
import '../focus/ng_back_ladder.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_rows.dart';
import '../kit/ng_states.dart';
import '../parts/ng_art.dart';
import '../theme/ng_tokens.dart';
import 'ng_auto_downloads.dart';
import 'ng_downloads_source.dart';
import 'ng_orphans.dart';

/// What the Downloads page does besides drawing: open things, play, ask, hand over to Keith's screens. The app
/// version calls the existing navigation and dialogs; tests record the calls.
abstract class NgDownloadsActions {
  const NgDownloadsActions();

  /// A movie or episode: open it the way the downloads grid always did (offline).
  void open(BuildContext context, MediaItem item);

  /// Plays a downloaded album from its first track.
  Future<void> playAlbum(BuildContext context, NgDlAlbum album);

  /// Wraps a row with the item menu (the long-press menu: mark watched, delete, share and the rest).
  Widget decorate(BuildContext context, MediaItem item, Widget child);

  /// Opens the item menu of the row whose focus context is [focusContext].
  void showMenu(BuildContext focusContext);

  /// Asks before deleting (the profile PIN first, then the kit's destructive dialog).
  Future<bool> confirmDelete(BuildContext context, {required String title});

  void openAutoDownloads(BuildContext context);

  /// Keith's whole Downloads screen: grouping, filters and sort, list view and everything else it has.
  void openClassic(BuildContext context);

  Future<void> syncNow(BuildContext context);

  Future<void> reviewOrphans(BuildContext context);

  /// The sleep warning and its "Show me how", or null when the TV has nothing to warn about.
  Widget? sleepWarning(BuildContext context, {required bool hasPending});

  /// Stand-in artwork for tests, or null for the real pictures.
  Widget? artworkFor(String? localArt, MediaItem? item) => null;
}

class AppNgDownloadsActions extends NgDownloadsActions {
  const AppNgDownloadsActions();

  @override
  void open(BuildContext context, MediaItem item) => unawaited(navigateToMediaItem(context, item, isOffline: true));

  @override
  Future<void> playAlbum(BuildContext context, NgDlAlbum album) async {
    final provider = context.read<DownloadProvider>();
    final tracks = provider.getDownloadedTracksForAlbum(album.key);
    if (tracks.isEmpty) return;
    await playTracks(
      context,
      tracks: tracks,
      startTrack: tracks.first,
      playContext: MusicPlayContext(title: album.title, kind: MusicPlayContextKind.album),
      offline: true,
    );
  }

  @override
  Widget decorate(BuildContext context, MediaItem item, Widget child) => MediaContextMenu(
    item: item,
    isOffline: true,
    presenter: (context, _, choices) => showNgMorePanel(
      context,
      title: item.displayTitle,
      info: NgMoreInfo(subtitle: item.displaySubtitle ?? ''),
      choices: choices,
    ),
    child: child,
  );

  @override
  void showMenu(BuildContext focusContext) =>
      focusContext.findAncestorStateOfType<MediaContextMenuState>()?.showContextMenu(focusContext);

  @override
  Future<bool> confirmDelete(BuildContext context, {required String title}) async {
    if (!await requestDownloadDeletionPin(context) || !context.mounted) return false;
    return showNgConfirm(
      context,
      title: t.downloads.deleteDownload,
      body: t.downloads.deleteConfirm(title: title),
      confirmLabel: t.ng.b6.downloads.deleteConfirm,
      keepLabel: t.ng.b6.downloads.deleteKeep,
      destructive: true,
      confirmIcon: 'trash',
    );
  }

  @override
  void openAutoDownloads(BuildContext context) =>
      unawaited(Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => const NgAutoDownloadsPage())));

  @override
  void openClassic(BuildContext context) => unawaited(
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: DownloadsScreen()))),
  );

  @override
  Future<void> syncNow(BuildContext context) async {
    final provider = context.read<DownloadProvider>();
    final manager = context.read<MultiServerProvider>().serverManager;
    try {
      final summary = await provider.reconcileNow(manager);
      if (!context.mounted || summary == null) return;
      if (summary.changed) {
        showSuccessSnackBar(
          context,
          t.downloads.syncComplete(queued: summary.queuedCount, removed: summary.deletedCount),
        );
      } else {
        showAppSnackBar(context, t.downloads.downloadsUpToDate);
      }
    } on Object catch (error) {
      if (context.mounted) showErrorSnackBar(context, t.messages.errorLoading(error: localizedErrorReason(error)));
    }
  }

  @override
  Future<void> reviewOrphans(BuildContext context) =>
      ngReviewOrphanDownloads(context, context.read<DownloadProvider>());

  @override
  Widget? sleepWarning(BuildContext context, {required bool hasPending}) =>
      hasPending && BackgroundWorkDiagnosticsService.instance.isSupported ? const NgSleepWarning() : null;
}

/// The "this TV pauses downloads when it sleeps" banner of `dl-01`, drawn only while the diagnostics service says
/// downloads are blocked or degraded.
class NgSleepWarning extends StatelessWidget {
  const NgSleepWarning({super.key, this.service});

  final BackgroundWorkDiagnosticsService? service;

  @override
  Widget build(BuildContext context) {
    final svc = service ?? BackgroundWorkDiagnosticsService.instance;
    return ListenableBuilder(
      listenable: svc,
      builder: (context, _) {
        final status = svc.status;
        if (status.isHealthy) return const SizedBox.shrink();
        return NgSleepBanner(
          text: status.isBlocked
              ? t.downloads.backgroundWarning.bannerBlocked
              : t.downloads.backgroundWarning.bannerDegraded,
          action: t.downloads.backgroundWarning.bannerAction,
          onAction: () => unawaited(showBackgroundDownloadWarningDialog(context, service: svc)),
        );
      },
    );
  }
}

/// The banner itself: an alert, one sentence and one pill, on a bordered rounded bar.
class NgSleepBanner extends StatelessWidget {
  const NgSleepBanner({super.key, required this.text, required this.action, this.onAction});

  final String text;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    return NgBox(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: ShapeDecoration(
        color: tokens.restFill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: NgKit.surfaceLine),
        ),
      ),
      child: Row(
        children: [
          const NgGlyph('alert', size: 16, color: NgKit.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: NgKit.text(13, 18, tokens.textBody, weight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 10),
          NgPill(label: action, small: true, onPressed: onAction),
        ],
      ),
    );
  }
}

enum NgDlTab { queue, movies, shows, music }

/// The NG Downloads page (`dl-01`, `dl-02`): the Queue, Movies, TV Shows and Music of this TV on one page, with
/// Auto-downloads and More at the top right. Everything Keith's screen did stays reachable: row actions are OK
/// and Hold OK, and More leads to retry, sync now, orphan review, Find your next, the sync rules and the classic
/// downloads view.
class NgDownloadsScreen extends StatefulWidget {
  const NgDownloadsScreen({
    super.key,
    this.source,
    this.actions = const AppNgDownloadsActions(),
    this.showClock = true,
    this.initialTab = NgDlTab.queue,
  });

  final NgDownloadsSource? source;
  final NgDownloadsActions actions;
  final bool showClock;
  final NgDlTab initialTab;

  @override
  State<NgDownloadsScreen> createState() => NgDownloadsScreenState();
}

class NgDownloadsScreenState extends State<NgDownloadsScreen> with FocusableTab {
  static const double _tabsTop = 70;
  static const double _listTop = 116;

  late NgDownloadsSource _source;
  bool _ownsSource = false;
  late NgDlTab _tab = widget.initialTab;
  final Set<String> _open = {};
  bool _seededOpen = false;
  final Map<NgDlTab, FocusNode> _tabNodes = {for (final t in NgDlTab.values) t: FocusNode(debugLabel: 'dl-tab-$t')};
  final FocusNode _autoNode = FocusNode(debugLabel: 'dl-auto');
  final FocusNode _moreNode = FocusNode(debugLabel: 'dl-more');
  final FocusScopeNode _listScope = FocusScopeNode(debugLabel: 'dl-list');
  final List<VoidCallback> _removeSteps = [];
  bool _stepsAdded = false;

  @override
  void initState() {
    super.initState();
    if (widget.source != null) {
      _source = widget.source!;
    } else {
      _ownsSource = true;
      _source = AppNgDownloadsSource(
        downloads: context.read<DownloadProvider>(),
        servers: context.read<MultiServerProvider>(),
        offline: context.read<OfflineModeProvider?>(),
      );
    }
    _source.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stepsAdded) return;
    _stepsAdded = true;
    final ladder = NgBackLadderScope.maybeOf(context);
    if (ladder == null) return;
    _removeSteps
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.returnToFirstRegion,
            isActive: () => _listScope.hasFocus,
            run: () => _tabNodes[_tab]!.requestFocus(),
            debugLabel: 'downloads list to tabs',
          ),
        ),
      )
      ..add(
        ladder.add(
          NgBackStep(
            rung: NgBackRung.focusRail,
            isActive: () => _tabNodes.values.any((n) => n.hasFocus) || _autoNode.hasFocus || _moreNode.hasFocus,
            run: () => MainScreenFocusScope.focusSidebarOf(context),
            debugLabel: 'downloads header to rail',
          ),
        ),
      );
  }

  @override
  void dispose() {
    for (final remove in _removeSteps) {
      remove();
    }
    _source.removeListener(_changed);
    if (_ownsSource && _source is ChangeNotifier) (_source as ChangeNotifier).dispose();
    for (final n in _tabNodes.values) {
      n.dispose();
    }
    _autoNode.dispose();
    _moreNode.dispose();
    _listScope.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void focusActiveTabIfReady() {
    // Entering the page puts focus on its first control (the active tab). When the tab is not attached yet (the page
    // was just mounted) ask again after the frame instead of leaving focus in the rail.
    if (_tabNodes[_tab]!.context != null) {
      _tabNodes[_tab]!.requestFocus();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tabNodes[_tab]!.requestFocus();
    });
  }

  NgDownloadsSnapshot get _snap => _source.snapshot;

  // ---- Keys ----

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    final moved = FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.left) ?? false;
    if (!moved) MainScreenFocusScope.focusSidebarOf(context);
    return KeyEventResult.handled;
  }

  // ---- Commands ----

  Future<void> _transfer(DownloadCommand command, List<String> keys) async {
    final result = await _source.transfer(command, keys);
    if (mounted) showDownloadCommandFeedback(context, result);
  }

  Future<void> _queueMenu(NgDlQueueRow row) async {
    final generation = _snap.transferGeneration;
    final d = t.ng.b6.downloads;
    final options = <(String, String)>[
      if (row.state == NgDlState.downloading || row.state == NgDlState.queued) ('pause', d.menuPause),
      if (row.state == NgDlState.paused) ('resume', d.menuResume),
      if (row.state == NgDlState.failed) ('retry', d.menuRetry),
      if (row.state == NgDlState.failed) ('remove', d.menuRemove) else ('cancel', d.menuCancel),
      if (row.item != null) ('details', d.menuDetails),
    ];
    final pick = await showNgChoiceDialog<String>(context, title: row.title, options: options);
    if (!mounted || pick == null || generation != _snap.transferGeneration) return;
    switch (pick) {
      case 'pause':
        await _transfer(DownloadCommand.pause, [row.key]);
      case 'resume':
        await _transfer(DownloadCommand.resume, [row.key]);
      case 'retry':
        await _transfer(DownloadCommand.retry, [row.key]);
      case 'cancel':
        final sure = await showNgConfirm(
          context,
          title: d.cancelTitle,
          body: d.cancelBody(title: row.title),
          confirmLabel: d.cancelConfirm,
          keepLabel: d.cancelKeep,
          destructive: true,
        );
        if (sure && mounted && generation == _snap.transferGeneration) await _source.cancel(row.key);
      case 'remove':
        if (await widget.actions.confirmDelete(context, title: row.title) &&
            mounted &&
            generation == _snap.transferGeneration) {
          await _source.delete(row.key);
        }
      case 'details':
        if (row.item != null) widget.actions.open(context, row.item!);
    }
  }

  void _queueSelect(NgDlQueueRow row) {
    final command = switch (row.state) {
      NgDlState.downloading || NgDlState.queued => DownloadCommand.pause,
      NgDlState.paused => DownloadCommand.resume,
      NgDlState.failed => DownloadCommand.retry,
    };
    unawaited(_transfer(command, [row.key]));
  }

  Future<void> _more() async {
    final snap = _snap;
    final active = [
      for (final row in snap.queue)
        if (row.state == NgDlState.downloading || row.state == NgDlState.queued) row.key,
    ];
    final paused = [
      for (final row in snap.queue)
        if (row.state == NgDlState.paused) row.key,
    ];
    final d = t.ng.b6.downloads;
    final options = <(String, String)>[
      if (active.isNotEmpty) ('pause', t.downloads.pauseAll),
      if (paused.isNotEmpty) ('resume', t.downloads.resumeAll),
      if (snap.failedKeys.isNotEmpty) ('retry', t.downloads.retryFailed),
      if (snap.canSyncNow) ('sync', t.downloads.syncNow),
      if (snap.canReviewOrphans) ('orphans', t.downloads.reviewOrphanFiles),
      ('rules', t.downloads.activeSyncRules),
      ('classic', d.classicView),
    ];
    final pick = await showNgChoiceSheet<String>(context, title: d.more, options: options);
    if (!mounted || pick == null || snap.transferGeneration != _snap.transferGeneration) return;
    switch (pick) {
      case 'pause':
        await _transfer(DownloadCommand.pause, active);
      case 'resume':
        await _transfer(DownloadCommand.resume, paused);
      case 'retry':
        await _transfer(DownloadCommand.retry, snap.failedKeys);
      case 'sync':
        await widget.actions.syncNow(context);
      case 'orphans':
        await widget.actions.reviewOrphans(context);
      case 'rules':
        widget.actions.openAutoDownloads(context);
      case 'classic':
        widget.actions.openClassic(context);
    }
    if (mounted) _moreNode.requestFocus();
  }

  // ---- Pieces ----

  Widget _thumb(String? localArt, MediaItem? item, {double size = 40}) {
    final tokens = NgTokens.of(context);
    final fake = widget.actions.artworkFor(localArt, item);
    Widget art;
    if (fake != null) {
      art = fake;
    } else if (localArt != null && File(localArt).existsSync()) {
      art = Image.file(File(localArt), fit: BoxFit.cover, width: size, height: size);
    } else {
      art = NgArt(path: item?.thumbPath, serverId: item?.serverId, width: size, height: size);
    }
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: tokens.restFill, borderRadius: BorderRadius.circular(5)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: WatchedArtwork(item: item, child: art),
        ),
      ),
    );
  }

  Widget _queueEnd(NgDlQueueRow row) {
    final d = t.ng.b6.downloads;
    final tokens = NgTokens.of(context);
    final style = NgKit.text(13, 20, tokens.textSecondary, weight: FontWeight.w600, tabular: true);
    switch (row.state) {
      case NgDlState.downloading:
      case NgDlState.paused:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 140, child: NgBar(fraction: row.fraction)),
            const SizedBox(width: 14),
            SizedBox(
              width: 132,
              child: Text(
                row.state == NgDlState.paused
                    ? d.pausedAt(percent: row.percent ?? 0)
                    : row.minutesLeft == null
                    ? d.percent(percent: row.percent ?? 0)
                    : d.percentLeft(percent: row.percent ?? 0, min: row.minutesLeft!),
                textAlign: TextAlign.right,
                maxLines: 1,
                style: style,
              ),
            ),
          ],
        );
      case NgDlState.queued:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 140, child: NgBar(fraction: 0)),
            const SizedBox(width: 14),
            SizedBox(
              width: 132,
              child: Text(row.next ? d.next : d.waiting, textAlign: TextAlign.right, maxLines: 1, style: style),
            ),
          ],
        );
      case NgDlState.failed:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const NgGlyph('alert', size: 14, color: NgKit.error),
            const SizedBox(width: 6),
            Text(d.failedRow, maxLines: 1, style: NgKit.text(13, 20, NgKit.error, weight: FontWeight.w600)),
          ],
        );
    }
  }

  Widget _queueRow(NgDlQueueRow row, {bool first = false}) => NgRow(
    label: row.title,
    caption: row.meta.isEmpty ? null : row.meta,
    leading: _thumb(row.localArt, row.item),
    end: NgRowEnd.custom(_queueEnd(row)),
    onPressed: () => _queueSelect(row),
    onMenu: () => unawaited(_queueMenu(row)),
    height: 54,
  );

  Widget _leafRow(NgDlLeaf leaf, {double indent = 0, bool withArt = true}) {
    final tokens = NgTokens.of(context);
    final media = leaf.item;
    final item = media == null || !leaf.watched || media.isWatched ? media : media.withWatchedFlag(true);
    Widget end(bool watched) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!withArt && watched) ...[NgGlyph('check', size: 16, color: tokens.watched), const SizedBox(width: 6)],
        Text(
          [if (!withArt && leaf.meta.isNotEmpty) leaf.meta, if (watched) t.ng.b6.downloads.watched].join(' · '),
          style: NgKit.text(13, 20, tokens.textSecondary, weight: FontWeight.w600, tabular: true),
        ),
      ],
    );
    Widget row = Builder(
      builder: (rowContext) => NgRow(
        label: leaf.title,
        caption: withArt && leaf.meta.isNotEmpty ? leaf.meta : null,
        leading: withArt ? _thumb(leaf.localArt, item) : null,
        end: NgRowEnd.custom(
          item == null ? end(false) : WatchedStatus(item: rowContext.withFreshWatchState(item), builder: end),
        ),
        onPressed: leaf.item == null ? null : () => widget.actions.open(rowContext, leaf.item!),
        onMenu: leaf.item == null ? null : () => widget.actions.showMenu(rowContext),
        height: withArt ? 54 : 40,
      ),
    );
    if (leaf.item != null) row = widget.actions.decorate(context, leaf.item!, row);
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: row,
    );
  }

  Widget _groupRow(String key, String title, String end, {required double indent, MediaItem? item}) {
    final tokens = NgTokens.of(context);
    final open = _open.contains(key);
    Widget row = Builder(
      builder: (rowContext) => NgRow(
        label: title,
        leading: Transform.rotate(
          angle: open ? math.pi / 2 : 0,
          child: NgGlyph('chev', size: 14, color: tokens.textTertiary),
        ),
        end: NgRowEnd.custom(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item != null) WatchedCheck(item: item),
              Text(end, style: NgKit.text(13, 20, tokens.textSecondary, weight: FontWeight.w600, tabular: true)),
            ],
          ),
        ),
        onPressed: () => setState(() => open ? _open.remove(key) : _open.add(key)),
        onMenu: item == null ? null : () => widget.actions.showMenu(rowContext),
        height: 40,
      ),
    );
    if (item != null) row = widget.actions.decorate(context, item, row);
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: row,
    );
  }

  List<Widget> _showRows(NgDownloadsSnapshot snap) {
    final out = <Widget>[];
    for (final show in snap.shows) {
      final summary = '${t.explore.episodeCount(n: show.episodeCount)} · ${ngDlSize(show.bytes)}';
      out.add(_groupRow(show.key, show.title, summary, indent: 0, item: show.item));
      if (!_open.contains(show.key)) continue;
      for (final season in show.seasons) {
        final seasonSummary = '${t.explore.episodeCount(n: season.leaves.length)} · ${ngDlSize(season.bytes)}';
        out.add(_groupRow(season.key, season.title, seasonSummary, indent: 22));
        if (!_open.contains(season.key)) continue;
        for (final leaf in season.leaves) {
          out.add(_leafRow(leaf, indent: 44, withArt: false));
        }
      }
    }
    return out;
  }

  Widget _albumRow(NgDlAlbum album, {required BuildContext rowContext}) {
    final caption = [
      if (album.artist != null) album.artist!,
      t.music.trackCount(n: album.trackCount),
      if (album.bytes > 0) ngDlSize(album.bytes),
    ].join(' · ');
    return NgRow(
      label: album.title,
      caption: caption,
      leading: _thumb(album.localArt, album.item),
      onPressed: () => unawaited(widget.actions.playAlbum(rowContext, album)),
      onMenu: album.item == null ? null : () => widget.actions.showMenu(rowContext),
      height: 54,
    );
  }

  Widget _empty(String title, String body) => Padding(
    padding: const EdgeInsets.only(top: 40),
    child: NgStateBlock(icon: 'download', title: title, body: body),
  );

  Widget _content(NgDownloadsSnapshot snap) {
    const gap = SizedBox(height: 8);
    final tokens = NgTokens.of(context);
    final children = <Widget>[];
    switch (_tab) {
      case NgDlTab.queue:
        if (snap.queue.isEmpty) {
          children.add(_empty(t.ng.b6.downloads.emptyQueue, t.ng.b6.downloads.emptyQueueBody));
        } else {
          for (var i = 0; i < snap.queue.length; i++) {
            if (i > 0) children.add(gap);
            children.add(_queueRow(snap.queue[i], first: i == 0));
          }
        }
        final warn = widget.actions.sleepWarning(context, hasPending: snap.hasPending);
        if (warn != null) {
          children.addAll([
            const SizedBox(height: 22),
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: warn),
            ),
          ]);
        }
      case NgDlTab.movies:
        if (snap.movies.isEmpty) {
          children.add(_empty(t.downloads.noDownloads, t.downloads.noDownloadsDescription));
        } else {
          for (var i = 0; i < snap.movies.length; i++) {
            if (i > 0) children.add(gap);
            children.add(_leafRow(snap.movies[i]));
          }
        }
      case NgDlTab.shows:
        if (snap.shows.isEmpty) {
          children.add(_empty(t.downloads.noDownloads, t.downloads.noDownloadsDescription));
        } else {
          final rows = _showRows(snap);
          for (var i = 0; i < rows.length; i++) {
            if (i > 0) children.add(const SizedBox(height: 2));
            children.add(rows[i]);
          }
        }
      case NgDlTab.music:
        if (snap.albums.isEmpty) {
          children.add(_empty(t.downloads.noDownloads, t.downloads.noDownloadsDescription));
        } else {
          for (var i = 0; i < snap.albums.length; i++) {
            if (i > 0) children.add(gap);
            final album = snap.albums[i];
            Widget row = Builder(builder: (rowContext) => _albumRow(album, rowContext: rowContext));
            if (album.item != null) row = widget.actions.decorate(context, album.item!, row);
            children.add(row);
          }
        }
    }
    return FocusScope(
      node: _listScope,
      child: ListView(
        padding: const EdgeInsets.only(left: 0, right: 0, top: 6, bottom: 8),
        clipBehavior: Clip.none,
        children: [
          ...children,
          // Room so the last row can scroll clear of the hint line.
          SizedBox(height: tokens.cardGap),
        ],
      ),
    );
  }

  String _summary(NgDownloadsSnapshot snap) {
    final d = t.ng.b6.downloads;
    return [
      d.usedOnTv(size: ngDlSize(snap.usedBytes)),
      if (snap.freeBytes != null) d.freeSpace(size: ngDlSize(snap.freeBytes!)),
    ].join(' · ');
  }

  String _tabLabel(NgDlTab tab) {
    final d = t.ng.b6.downloads;
    return switch (tab) {
      NgDlTab.queue => d.tabQueue,
      NgDlTab.movies => d.tabMovies,
      NgDlTab.shows => d.tabShows,
      NgDlTab.music => d.tabMusic,
    };
  }

  String? _tabCount(NgDlTab tab, NgDownloadsSnapshot snap) {
    final n = switch (tab) {
      NgDlTab.queue => snap.queue.length,
      NgDlTab.movies => snap.movies.length,
      NgDlTab.shows => snap.shows.length,
      NgDlTab.music => snap.trackCount,
    };
    return n == 0 ? null : '$n';
  }

  bool _tabEmpty(NgDownloadsSnapshot snap) => switch (_tab) {
    NgDlTab.queue => snap.queue.isEmpty,
    NgDlTab.movies => snap.movies.isEmpty,
    NgDlTab.shows => snap.shows.isEmpty,
    NgDlTab.music => snap.albums.isEmpty,
  };

  List<NgHint> _hints() {
    final d = t.ng.b6.downloads;
    return switch (_tab) {
      NgDlTab.queue => [('OK', d.hintOkQueue), (t.ng.b6.downloads.holdOk, d.hintHoldQueue)],
      NgDlTab.movies => [('OK', d.hintOkMovies), (d.holdOk, d.hintHoldMovies)],
      NgDlTab.shows => [('OK', d.hintOkTree), (d.holdOk, d.hintHoldTree)],
      NgDlTab.music => [('OK', d.hintOkMusic), (d.holdOk, d.hintHoldMusic)],
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final snap = _snap;
    final d = t.ng.b6.downloads;
    final left = tokens.contentLeft - tokens.railRestWidth;
    if (!_seededOpen && snap.shows.isNotEmpty) {
      _seededOpen = true;
      _open.add(snap.shows.first.key);
      if (snap.shows.first.seasons.isNotEmpty) _open.add(snap.shows.first.seasons.first.key);
    }
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: left,
              top: 20,
              right: tokens.contentRightInset + (widget.showClock ? 78.0 : 0.0),
              child: NgPageTitle(d.title, count: _summary(snap)),
            ),
            if (widget.showClock)
              Positioned(
                top: 27,
                right: tokens.contentRightInset,
                child: SystemClock(
                  style: tokens
                      .text(13, 18, const Color(0xFFE2E8F0), weight: FontWeight.w600)
                      .copyWith(
                        shadows: const [Shadow(color: Color(0xBF000000), blurRadius: 8, offset: Offset(0, 1))],
                      ),
                ),
              ),
            Positioned(
              left: left,
              top: _tabsTop,
              right: tokens.contentRightInset,
              child: Row(
                children: [
                  for (final tab in NgDlTab.values) ...[
                    NgTab(
                      label: _tabLabel(tab),
                      chosen: tab == _tab,
                      count: _tabCount(tab, snap),
                      focusNode: _tabNodes[tab],
                      onSelected: () => setState(() => _tab = tab),
                    ),
                    const SizedBox(width: 18),
                  ],
                  const Spacer(),
                  NgPill(
                    label: d.autoDownloads,
                    icon: 'refresh',
                    focusNode: _autoNode,
                    onPressed: () => widget.actions.openAutoDownloads(context),
                  ),
                  const SizedBox(width: 10),
                  NgPill(label: d.more, focusNode: _moreNode, onPressed: () => unawaited(_more())),
                ],
              ),
            ),
            Positioned(left: left, right: tokens.contentRightInset, top: _listTop, bottom: 56, child: _content(snap)),
            // R12: no key hints over an empty list (nothing to press OK or hold on).
            if (!_tabEmpty(snap))
              Positioned(
                left: left,
                bottom: 24,
                child: IgnorePointer(child: NgKeyHints(_hints())),
              ),
          ],
        ),
      ),
    );
  }
}
