import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../database/app_database.dart' show SyncRuleItem;
import '../../../providers/offline_watch_recovery.dart';
import '../../../utils/offline_watch_labels.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/transcode_quality_preset.dart';
import '../../../providers/download_provider.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../services/offline_watch_sync_service.dart';
import '../../../services/sync_rule_executor.dart';
import '../../../utils/content_utils.dart';
import '../../../utils/download_utils.dart';
import '../../../utils/error_message_utils.dart';
import '../../../utils/quality_preset_labels.dart';
import '../../../utils/snackbar_helper.dart';
import '../../../widgets/system_clock.dart';
import '../kit/ng_buttons.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_headers.dart';
import '../kit/ng_kit_theme.dart';
import '../kit/ng_overlays.dart';
import '../kit/ng_rows.dart';
import '../kit/ng_states.dart';
import '../theme/ng_tokens.dart';

/// One rule of the Auto-downloads page.
@immutable
class NgAutoRule {
  const NgAutoRule({
    required this.key,
    required this.title,
    required this.caption,
    required this.enabled,
    this.isList = false,
    this.isStation = false,
  });

  final String key;
  final String title;

  /// "Keeps the next 3 unwatched · 4K".
  final String caption;
  final bool enabled;
  final bool isList;
  final bool isStation;
}

/// What the Auto-downloads page reads and runs (`dl-03`). The app version wraps the download provider and Keith's
/// rule editors; tests use a fake.
abstract class NgAutoSource implements Listenable {
  List<NgAutoRule> get rules;

  /// One line per watch change made offline that the server has not taken yet.
  List<String> get unsent;
  bool get watchBusy;
  bool get watchLoadFailed;

  bool get running;

  Future<void> changeRule(BuildContext context, NgAutoRule rule);

  Future<void> changeQuality(BuildContext context, NgAutoRule rule);

  Future<void> setEnabled(NgAutoRule rule, bool on);

  Future<void> remove(BuildContext context, NgAutoRule rule);

  Future<void> runAll(BuildContext context);

  Future<void> sendNow();
}

class AppNgAutoSource extends ChangeNotifier implements NgAutoSource {
  AppNgAutoSource({required this.downloads, required this.servers, this.sync}) {
    downloads.addListener(_onChanged);
    _rebuild();
    _recovery?.addListener(notifyListeners);
  }

  final DownloadProvider downloads;
  final MultiServerProvider servers;
  final OfflineWatchSyncService? sync;

  List<NgAutoRule> _rules = const [];
  late final OfflineWatchRecovery? _recovery = sync == null ? null : OfflineWatchRecovery(sync!);
  bool _disposed = false;

  @override
  List<NgAutoRule> get rules => _rules;

  @override
  bool get watchBusy => _recovery?.busy ?? false;

  @override
  bool get watchLoadFailed => _recovery?.loadFailed ?? false;

  @override
  List<String> get unsent => [
    for (final row in _recovery?.rows ?? const [])
      '${downloads.getMetadata(row.globalKey)?.displayTitle ?? row.ratingKey} · ${offlineWatchLabel(row)}',
  ];

  @override
  bool get running => downloads.isReconciling;

  void _onChanged() {
    _rebuild();
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _recovery?.dispose();
    downloads.removeListener(_onChanged);
    super.dispose();
  }

  SyncRuleItem? _rule(NgAutoRule r) => downloads.getSyncRule(r.key);

  String _title(SyncRuleItem rule) {
    if (rule.targetType == ContentTypes.musicStation) return t.musicTools.stations;
    final meta = downloads.metadata[rule.globalKey] ?? downloads.metadata['${rule.serverId}:${rule.ratingKey}'];
    return meta?.title ?? rule.ratingKey;
  }

  String _caption(SyncRuleItem rule) {
    final d = t.ng.b6.downloads.auto;
    final quality = rule.downloadQuality == null
        ? null
        : TranscodeQualityPreset.values.asNameMap()[rule.downloadQuality];
    final q = quality == null ? '' : ' · ${qualityPresetLabel(quality)}';
    switch (rule.targetType) {
      case ContentTypes.musicStation:
        return d.station;
      case ContentTypes.collection:
      case ContentTypes.playlist:
        return '${rule.downloadFilter == SyncRuleFilter.all ? d.keepAll : d.keepUnwatched}$q';
      default:
        return '${d.keep(n: rule.episodeCount)}$q';
    }
  }

  void _rebuild() {
    _rules = [
      for (final rule in downloads.syncRules.values)
        if (rule.targetType != ContentTypes.continueWatching)
          NgAutoRule(
            key: rule.globalKey,
            title: _title(rule),
            caption: _caption(rule),
            enabled: rule.enabled,
            isList: rule.isListRule,
            isStation: rule.targetType == ContentTypes.musicStation,
          ),
    ];
  }

  @override
  Future<void> changeRule(BuildContext context, NgAutoRule rule) async {
    final r = _rule(rule);
    if (r == null) return;
    if (r.isListRule) {
      await editSyncRuleFilter(
        context,
        downloadProvider: downloads,
        globalKey: r.globalKey,
        currentFilter: r.downloadFilter,
      );
    } else {
      await editSyncRuleCount(
        context,
        downloadProvider: downloads,
        globalKey: r.globalKey,
        currentCount: r.episodeCount,
        displayTitle: rule.title,
      );
    }
  }

  @override
  Future<void> changeQuality(BuildContext context, NgAutoRule rule) =>
      editSyncRuleQuality(context, downloadProvider: downloads, globalKey: rule.key);

  @override
  Future<void> setEnabled(NgAutoRule rule, bool on) async {
    await downloads.updateSyncRuleOptions(rule.key, enabled: on);
  }

  @override
  Future<void> remove(BuildContext context, NgAutoRule rule) =>
      removeSyncRuleAndSnack(context, downloadProvider: downloads, globalKey: rule.key, displayTitle: rule.title);

  @override
  Future<void> runAll(BuildContext context) async {
    try {
      final summary = await downloads.reconcileNow(servers.serverManager);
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
  Future<void> sendNow() async {
    if (watchLoadFailed) {
      await _recovery?.refresh();
    } else {
      await _recovery?.send();
    }
  }
}

/// Auto-downloads (`dl-03`): the rules that keep things downloaded by themselves, "Run all now", and the watch
/// changes made offline that are still waiting for the server. It is the old "Sync rules" screen in NG dress with
/// the same editors behind OK and Hold OK.
class NgAutoDownloadsPage extends StatefulWidget {
  const NgAutoDownloadsPage({super.key, this.source, this.showClock = true});

  final NgAutoSource? source;
  final bool showClock;

  @override
  State<NgAutoDownloadsPage> createState() => _NgAutoDownloadsPageState();
}

class _NgAutoDownloadsPageState extends State<NgAutoDownloadsPage> {
  late NgAutoSource _source;
  bool _owns = false;
  bool _sending = false;

  Future<void> _sendNow() async {
    if (_sending || _source.watchBusy) return;
    setState(() => _sending = true);
    try {
      await _source.sendNow();
    } on Object {
      if (mounted) showErrorSnackBar(context, t.errors.connectionFailed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.source != null) {
      _source = widget.source!;
    } else {
      _owns = true;
      _source = AppNgAutoSource(
        downloads: context.read<DownloadProvider>(),
        servers: context.read<MultiServerProvider>(),
        sync: context.read<OfflineWatchSyncService?>(),
      );
    }
    _source.addListener(_changed);
  }

  @override
  void dispose() {
    _source.removeListener(_changed);
    if (_owns && _source is ChangeNotifier) (_source as ChangeNotifier).dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _menu(NgAutoRule rule) async {
    final d = t.ng.b6.downloads.auto;
    final options = <(String, String)>[
      if (!rule.isStation) ('edit', d.ruleEdit),
      ('quality', d.ruleQuality),
      (rule.enabled ? 'off' : 'on', rule.enabled ? d.ruleOff : d.ruleOn),
      ('remove', d.ruleRemove),
    ];
    final pick = await showNgChoiceDialog<String>(context, title: rule.title, options: options);
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'edit':
        await _source.changeRule(context, rule);
      case 'quality':
        await _source.changeQuality(context, rule);
      case 'on':
        await _source.setEnabled(rule, true);
      case 'off':
        await _source.setEnabled(rule, false);
      case 'remove':
        await _source.remove(context, rule);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NgTokens.of(context);
    final d = t.ng.b6.downloads.auto;
    final rules = _source.rules;
    final unsent = _source.unsent;
    final sending = _sending || _source.watchBusy;
    final failed = _source.watchLoadFailed;
    const left = 48.0;
    final right = tokens.contentRightInset;
    return Material(
      color: tokens.base,
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (widget.showClock)
              Positioned(
                top: 27,
                right: right,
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
              top: 18,
              child: NgPill(
                label: t.common.back,
                icon: 'back',
                small: true,
                autofocus: rules.isEmpty,
                onPressed: () => unawaited(Navigator.of(context).maybePop()),
              ),
            ),
            Positioned(
              left: left,
              top: 66,
              right: right + 300,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.title, style: tokens.pageTitle),
                  const SizedBox(height: 4),
                  Text(d.intro, maxLines: 2, style: tokens.text(14, 20, tokens.textSecondary, weight: FontWeight.w500)),
                ],
              ),
            ),
            Positioned(
              left: left,
              top: 140,
              bottom: 56,
              width: 560,
              child: rules.isEmpty
                  ? NgStateBlock(icon: 'download', title: d.empty, body: d.emptyBody)
                  : ListView(
                      clipBehavior: Clip.none,
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      children: [
                        for (var i = 0; i < rules.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          NgRow(
                            label: rules[i].title,
                            caption: rules[i].caption,
                            autofocus: i == 0,
                            height: 54,
                            end: NgRowEnd.custom(
                              Text(
                                rules[i].enabled ? d.on : d.off,
                                style: NgKit.text(13, 20, tokens.textSecondary, weight: FontWeight.w600),
                              ),
                            ),
                            onPressed: () => unawaited(_source.changeRule(context, rules[i])),
                            onMenu: () => unawaited(_menu(rules[i])),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: NgPill(
                            label: d.runAll,
                            icon: 'refresh',
                            busy: _source.running,
                            onPressed: () => unawaited(_source.runAll(context)),
                          ),
                        ),
                      ],
                    ),
            ),
            if (failed || unsent.isNotEmpty)
              Positioned(
                right: right,
                top: 140,
                width: 290,
                child: NgSurfaceBox(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const NgGlyph('alert', size: 16, color: NgKit.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              failed ? t.errors.reasonUnexpected : d.unsentTitle(n: unsent.length),
                              style: NgKit.text(15, 20, NgKit.warning, weight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (!failed)
                        Text(d.unsentBody, style: NgKit.text(13, 18, tokens.textSecondary, weight: FontWeight.w500)),
                      const SizedBox(height: 10),
                      for (final line in unsent.take(4))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            line,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NgKit.text(13, 18, tokens.textBody, weight: FontWeight.w600),
                          ),
                        ),
                      const SizedBox(height: 10),
                      NgPill(
                        label: failed ? t.common.retry : d.sendNow,
                        icon: failed ? 'refresh' : 'send',
                        busy: sending,
                        enabled: !sending,
                        onPressed: _sendNow,
                      ),
                    ],
                  ),
                ),
              ),
            Positioned(
              left: left,
              bottom: 24,
              child: IgnorePointer(child: NgKeyHints([('OK', d.hintOk), (t.ng.b6.downloads.holdOk, d.hintHold)])),
            ),
          ],
        ),
      ),
    );
  }
}
