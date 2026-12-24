import '../discovery/ng_filter_sheet.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../navigation/ui_hooks.dart';
import '../../../profiles/active_profile_provider.dart';
import '../../../profiles/profile.dart';
import '../../../utils/media_image_helper.dart';
import '../../../focus/back_press.dart';
import '../../../focus/dpad_navigator.dart';
import '../../../media/media_item.dart';
import '../../../services/settings_service.dart';
import '../../core/detail/ng_detail_prefs.dart';
import '../../core/detail/ng_play_rule.dart';
import '../../core/detail/ng_versions.dart';
import '../../core/titles/library_roles.dart';
import '../../core/titles/title_group.dart';
import '../kit/ng_dialogs.dart';
import '../kit/ng_progress.dart';
import '../kit/ng_states.dart';
import '../kit/ng_buttons.dart';
import '../theme/ng_tokens.dart';
import '../kit/ng_kit_theme.dart';
import 'ng_onb_forms.dart';
import 'ng_onb_page.dart';
import 'ng_onb_screens.dart';
import 'ng_profiles.dart';
import 'ng_srv.dart';
import '../discovery/ng_discovery_pages.dart';
import '../profile/ng_profile_detail.dart';
import '../detail/ng_container_picker.dart';
import '../detail/ng_rating_sheet.dart';
import '../detail/ng_where_to_watch.dart';
import '../player/ng_stream_page.dart';
import '../player/ng_subtitle_search.dart';
import '../player/ng_track_dialogs.dart';
import '../extras/ng_extras_pages.dart';
import '../kit/ng_transient.dart';
import '../library/ng_add_source_page.dart';
import '../library/ng_connectors_page.dart';
import '../library/ng_podcasts_page.dart';
import '../library/ng_sources_page.dart';
import '../settings/pages/ng_checklist_sheet.dart';
import '../settings/pages/ng_set_library_filter.dart';
import '../settings/pages/ng_set_mpv.dart';
import '../settings/pages/ng_set_seerr_connect.dart';
import '../settings/pages/ng_set_subtitle_style.dart';
import '../settings/pages/ng_set_tracker_account.dart';
import '../requests/ng_requests.dart';
import '../kit/ng_app_menu.dart';
import '../kit/ng_side_drawer.dart';
import '../detail/ng_catalog_detail_page.dart';
import '../library/ng_manage_libraries_panel.dart';
import '../library/ng_photo_album_page.dart';
import '../watch_together/ng_watch_together_page.dart';
import '../livetv/ng_iptv_vod_detail_page.dart';
import '../livetv/ng_record_options.dart';

/// The S3 pages behind Keith's server, profile and start-up screens on TV (see [TvScreenHooks]).
const TvScreenHooks ngTvScreens = TvScreenHooks(
  profilePicker: _profilePicker,
  profileSwitching: _profileSwitching,
  addConnection: _addConnection,
  addPlexAccount: _addPlexAccount,
  addDirectPlex: _addDirectPlex,
  addMediaBrowser: _addMediaBrowser,
  addLocalProfile: _addLocalProfile,
  borrowConnection: _borrowConnection,
  listPage: _listPage,
  accessGate: _accessGate,
  starting: _starting,
  requests: _requests,
  requestDetail: _requestDetail,
  confirm: ngConfirm,
  formDialog: ngFormDialog,
  dialogShell: ngDialogShell,
  discoveryList: _discoveryList,
  pickContinueCopy: ngPickContinueCopy,
  voteStage: _voteStage,
  profileDetail: _profileDetail,
  textInput: ngTextInput,
  choice: ngChoice,
  containerPicker: ngContainerPicker,
  externalAccess: ngExternalAccess,
  ratingSheet: ngRatingSheet,
  filterSheet: ngFilterSheet,
  appMenu: ngAppMenu,
  presentResult: ngPresentResult,
  recordOptions: ngRecordOptions,
  presentSheet: ngPresentSheet,
  streamPicker: ngStreamPicker,
  subtitleSearch: ngSubtitleSearch,
  subtitleStyle: ngSubtitleStyleSheet,
  valueStep: ngValueStep,
  subtitleAttach: ngSubtitleAttach,
  audioAttach: ngAudioAttach,
  channelEntry: ngChannelEntryPill,
  toast: _ngToastHook,
  stateMessage: _ngStateMessage,
  loading: _ngLoading,
  infoSheet: ngInfoSheet,
  optionRow: ngOptionRow,
  optionSlider: ngOptionSlider,
  timingCard: ngTimingCard,
  trackerAccount: ngTrackerAccount,
  mpvConfig: ngMpvConfig,
  extrasPage: ngExtrasPage,
  extrasSettings: ngExtrasSettings,
  extrasTranscript: ngExtrasTranscript,
  trackerLibraryFilter: ngTrackerLibraryFilter,
  seerrConnect: ngSeerrConnect,
  sourcesPage: ngSourcesPage,
  sourcePoster: ngSourcePoster,
  podcasts: ngPodcastsPage,
  addSource: ngAddSourcePage,
  sourceForm: ngSourceForm,
  checklist: ngChecklist,
  manageLibraries: ngManageLibraries,
  catalogDetail: ngCatalogDetail,
  connectors: ngConnectorsPage,
  photoAlbum: ngPhotoAlbum,
  watchTogether: ngWatchTogether,
  sideDrawer: ngSideDrawer,
  iptvVodDetail: ngIptvVodDetail,
);

Widget? ngTrackerLibraryFilter(BuildContext context, TvLibraryFilter filter) => NgSetLibraryFilter(filter: filter);

Widget? ngSeerrConnect(BuildContext context, TvSeerrConnect connect) => NgSetSeerrConnect(connect: connect);

Widget? ngMpvConfig(BuildContext context, TvMpvConfig config) => NgSetMpv(config: config);

Widget? ngTrackerAccount(BuildContext context, TvTrackerAccount account) => NgSetTrackerAccount(account: account);

ImageProvider? _avatar(String? url) => url == null || url.isEmpty
    ? null
    : MediaImageHelper.serverArtworkProvider(imageUrl: url, memWidth: 192, memHeight: 192);

NgProfileEntry _entry(Profile p, String? Function(String id) avatarUrlFor) =>
    NgProfileEntry(id: p.id, name: p.displayName, locked: p.isPinProtected, image: _avatar(avatarUrlFor(p.id)));

Widget _profilePicker(BuildContext context, TvProfilePickerRequest r) => _NgProfilePickerRoute(request: r);

/// Remembers which profile was picked, so the switching page can name it while the screen switches.
class _NgProfilePickerRoute extends StatefulWidget {
  const _NgProfilePickerRoute({required this.request});

  final TvProfilePickerRequest request;

  @override
  State<_NgProfilePickerRoute> createState() => _NgProfilePickerRouteState();
}

class _NgProfilePickerRouteState extends State<_NgProfilePickerRoute> {
  Profile? _picked;

  Profile? _byId(String id) => widget.request.profiles.where((p) => p.id == id).firstOrNull;

  void _pick(NgProfileEntry e) {
    final r = widget.request;
    final p = _byId(e.id);
    if (p == null || r.switching) return;
    if (p.id == r.activeId && !r.requireSelection) {
      unawaited(Navigator.of(context).maybePop());
      return;
    }
    setState(() => _picked = p);
    r.onPick(p);
  }

  Future<void> _menu(NgProfileEntry e) async {
    final r = widget.request;
    final p = _byId(e.id);
    if (p == null) return;
    final action = await showNgChoiceDialog<void Function(Profile)>(
      context,
      title: p.displayName,
      options: [
        (r.onManage, t.profiles.manage),
        (r.onShowLink, t.deepLinks.showProfileLink),
        if (p.isLocal) (r.onDelete, t.profiles.delete),
        if (p.isPlexHome && p.parentConnectionId != null) (r.onSignOut, t.profiles.signOut),
      ],
    );
    if (action != null && mounted) action(p);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final picked = _picked;
    if (r.switching && picked != null) {
      final from = r.activeId == null ? null : _byId(r.activeId!);
      return NgSwitchingProfile(profile: _entry(picked, r.avatarUrlFor), fromName: from?.displayName);
    }
    if (r.loading) return const NgOnbPage(name: 'srv-profiles-loading', children: [_Loading()]);
    final actions = !r.requireSelection && !r.switching;
    return NgProfilePicker(
      profiles: [for (final p in r.profiles) _entry(p, r.avatarUrlFor)],
      initialId: r.activeId,
      onPick: _pick,
      onAdd: r.switching ? null : r.onAdd,
      onMenu: actions ? (e) => unawaited(_menu(e)) : null,
      loadingId: r.switching ? picked?.id : null,
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Positioned(
    left: 48,
    top: 162,
    child: NgBusyLine(text: t.common.loading, style: NgKit.text(14, 20, NgTokens.of(context).textSecondary)),
  );
}

Widget _profileSwitching(BuildContext context, TvProfileSwitchingRequest r) {
  final provider = Provider.of<ActiveProfileProvider?>(context, listen: false);
  final profile = r.profile ?? provider?.active;
  if (profile == null) return const NgOnbPage(name: 'srv-switching', clock: false, children: [_Loading()]);
  return NgSwitchingProfile(
    profile: NgProfileEntry(
      id: profile.id,
      name: profile.displayName,
      image: _avatar(r.avatarUrl ?? provider?.avatarUrlFor(profile.id)),
    ),
  );
}

Widget _addConnection(BuildContext context, TvAddConnectionRequest r) {
  VoidCallback? of(TvConnectionKind kind) => r.options.where((o) => o.kind == kind).firstOrNull?.open;
  return NgAddConnection(
    profileName: r.profileName ?? '',
    onPlex: of(TvConnectionKind.plexAccount),
    onPlexAddress: of(TvConnectionKind.plexAddress),
    onJellyfin: of(TvConnectionKind.jellyfin),
    onEmby: of(TvConnectionKind.emby),
    onLiveTv: of(TvConnectionKind.liveTv),
    onBorrow: of(TvConnectionKind.borrow),
  );
}

Widget _addPlexAccount(BuildContext context, TvAddPlexAccountRequest r) {
  if (r.busy) return NgFindingServers(onCancel: () => unawaited(Navigator.of(context).maybePop()));
  return r.flow(idle: (context, _) => const _LeaveOnBuild());
}

/// Back on the code page stops the code; here that means leaving the screen (other ways are on the page below).
class _LeaveOnBuild extends StatefulWidget {
  const _LeaveOnBuild();

  @override
  State<_LeaveOnBuild> createState() => _LeaveOnBuildState();
}

class _LeaveOnBuildState extends State<_LeaveOnBuild> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(Navigator.of(context).maybePop());
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

Widget _addDirectPlex(BuildContext context, TvAddDirectPlexRequest r) => NgPlexByAddress(
  found: [for (final f in r.found) NgFoundServer(name: f.name, caption: f.caption, onConnect: f.onUse)],
  searching: r.searching,
  addressController: r.address,
  tokenController: r.token,
  busy: r.busy,
  error: r.error,
  onConnect: (_, _) async {
    r.onConnect();
    return null;
  },
  // This is called from a PopScope callback. maybePop would consult the same
  // canPop:false scope and call this callback again; pop is the explicit
  // continuation after that scope has handled Back.
  onBack: () => Navigator.of(context).pop(),
);

Widget _addMediaBrowser(BuildContext context, TvAddMediaBrowserRequest r) {
  final title = t.addServer.addMediaBrowserTitle(product: r.product);
  final code = r.quickConnectCode;
  if (code != null) {
    return NgQuickConnect(
      title: title,
      serverLine: r.serverLine ?? '',
      code: code,
      error: r.error,
      onPasswordInstead: r.onCancelQuickConnect ?? () {},
      onNewCode: r.onQuickConnect ?? () {},
    );
  }
  final error = r.error;
  return NgMediaBrowserForm(
    title: title,
    controllers: [r.address, r.username, r.password],
    busy: r.busy,
    error: error == null ? null : (field: r.serverLine == null ? 0 : 1, message: error),
    onQuickConnect: r.onQuickConnect,
    onConnect: (_, _, _) async {
      r.onSignIn();
      return null;
    },
    // NgMediaBrowserForm already intercepted Back to close its keyboard. Once
    // it delegates here, explicitly pop the route instead of rechecking its
    // canPop:false PopScope.
    onBack: () => Navigator.of(context).pop(),
  );
}

Widget _addLocalProfile(BuildContext context, TvAddLocalProfileRequest r) => NgNewProfile(
  connections: const [],
  nameController: r.name,
  choosesLook: false,
  busy: r.busy,
  pinValue: r.hasPin ? t.ng.s3.srv.pinOn : t.ng.s3.srv.pinOff,
  onPin: r.busy ? null : r.onSetPin,
  onCreate: (_) => r.onCreate(),
  onCancel: r.onCancel,
);

Widget _borrowConnection(BuildContext context, TvBorrowConnectionRequest r) {
  // This branch is shown inside a PopScope with canPop:false. Complete the
  // intercepted Back directly or the guard calls back() recursively.
  void back() => Navigator.of(context).pop();
  final s = t.ng.s3.srv;
  if (r.loading || r.failed || r.candidates.isEmpty) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : back(),
      child: NgOnbPage(
        name: 'srv-borrow',
        title: s.borrowTitle,
        sub: s.borrowLine(name: r.profileName),
        children: [
          if (r.loading)
            const _Loading()
          else
            Positioned(
              left: 48,
              top: 162,
              child: r.failed
                  ? NgStateBlock(
                      icon: 'alert',
                      kind: NgStateKind.error,
                      title: t.profiles.borrowLoadFailed,
                      actions: [NgPill(label: t.common.retry, autofocus: true, onPressed: r.onRetry)],
                    )
                  : NgStateBlock(
                      icon: 'link',
                      title: t.profiles.borrowEmpty,
                      body: t.profiles.borrowEmptySubtitle,
                      actions: [NgPill(label: t.ng.s3.kit.back, autofocus: true, onPressed: back)],
                    ),
            ),
        ],
      ),
    );
  }
  final byId = {for (var i = 0; i < r.candidates.length; i++) '$i': r.candidates[i]};
  return NgBorrowConnection(
    profileName: r.profileName,
    singleChoice: true,
    busy: r.busy,
    connections: [
      for (final e in byId.entries)
        NgConnectionEntry(
          id: e.key,
          name: e.value.label,
          caption: s.fromProfile(name: e.value.ownerName),
          ownerName: e.value.ownerName,
          ownerId: e.value.ownerId,
        ),
    ],
    onSave: (ids) {
      if (ids.isNotEmpty) byId[ids.first]?.onBorrow();
    },
    onCancel: back,
  );
}

Widget _listPage(BuildContext context, TvListPageRequest r) => NgRowListPage(
  name: r.name,
  title: r.title,
  sub: r.sub,
  backHint: t.ng.s3.onb.backGoesBack,
  rows: [
    for (final section in r.sections)
      for (final row in section.rows)
        NgListEntry(
          icon: row.icon,
          label: row.label,
          caption: row.caption,
          value: row.value,
          warn: row.warn,
          onPressed: row.onPressed,
        ),
  ],
);

Widget _accessGate(BuildContext context, TvAccessGateRequest r) {
  if (r.loading) return const NgOnbPage(name: 'onb-access-gate', clock: false, children: [_Loading()]);
  final s = t.ng.s3.onb;
  final note = r.error ?? r.note;
  return NgRowListPage(
    name: 'onb-access-gate',
    title: r.trialEnded ? s.unlockTitle : t.appAccess.title,
    sub: note == null ? r.description : '${r.description}\n$note',
    backHint: s.backLeaves,
    rows: [
      if (r.offerTrial)
        NgListEntry(
          icon: r.trialNeedsRetry ? 'refresh' : 'play',
          label: r.trialNeedsRetry ? t.appAccess.retryPrice : t.appAccess.startTrial,
          enabled: r.onTrial != null,
          onPressed: r.onTrial ?? () {},
        ),
      if (r.onRetryPrice != null)
        NgListEntry(icon: 'refresh', label: t.appAccess.retryPrice, onPressed: r.onRetryPrice)
      else
        NgListEntry(
          icon: 'bolt',
          label: s.unlockForGood,
          caption: s.unlockCaption,
          value: r.price ?? t.appAccess.loadingPrice,
          enabled: r.onBuy != null,
          onPressed: r.onBuy ?? () {},
        ),
      NgListEntry(
        icon: 'refresh',
        label: s.restorePurchase,
        caption: s.restoreCaption,
        enabled: r.onRestore != null,
        onPressed: r.onRestore ?? () {},
      ),
      if (r.onRecoveryCode != null)
        NgListEntry(icon: 'key', label: t.appAccess.lgRecoveryImportTitle, onPressed: r.onRecoveryCode),
    ],
  );
}

Widget _starting(BuildContext context, TvStartingRequest r) {
  final waiting = r.servers.where((s) => s.connected == null).map((s) => s.name).firstOrNull;
  return NgStarting(serverName: waiting ?? '', status: r.status, onWatchDownloads: r.onWatchDownloads);
}

Widget _requests(BuildContext context, TvRequestsRequest r) => NgRequestsPage(request: r);

Widget _requestDetail(BuildContext context, TvRequestDetailRequest r) => NgRequestDetail(request: r);

Widget _discoveryList(BuildContext context, TvDiscoveryListRequest r) => NgDiscoveryList(request: r);

/// A Keep watching card that stands for several copies: "When I press Play" decides (the copy in progress first,
/// then the title's or the global rule, else the best copy), so Best available just plays and never asks.
Future<MediaItem?> ngPickContinueCopy(BuildContext context, List<MediaItem> copies) async {
  if (copies.length < 2) return copies.firstOrNull;
  var rule = NgDetailPrefs.playRule();
  try {
    final settings = await SettingsService.getInstance();
    final raw = settings.read(ngPlayRulesPref)[ngPlayRuleKey(copies.first)];
    if (raw != null) rule = NgPlayRule.decode(raw);
  } catch (_) {
    // best-effort: the global rule stays in charge.
  }
  final group = TitleGroup([
    for (final c in copies)
      TitleCopy(item: c, role: c.libraryTitle == null ? NgLibraryRole.standard : detectLibraryRole(c.libraryTitle!)),
  ]);
  return ngStartOptionFor(ngVersionOptions(group), rule: rule)?.copy;
}

Widget _voteStage(BuildContext context, TvVoteStageRequest r) => NgVoteStage(request: r);

Widget _profileDetail(BuildContext context, TvProfileDetailRequest r) => NgProfileDetail(request: r);

bool _ngToastHook(String message, TvToastKind kind, Duration duration) => ngToast(
  message,
  kind: switch (kind) {
    TvToastKind.success => NgToastKind.done,
    TvToastKind.error => NgToastKind.error,
    TvToastKind.info => NgToastKind.neutral,
  },
  holdFor: duration,
);

Widget? _ngStateMessage(BuildContext context, TvStateMessage m) => Center(
  child: NgStateBlock(
    icon: m.isError ? 'alert' : 'inbox',
    kind: m.isError ? NgStateKind.error : NgStateKind.empty,
    title: m.message,
    body: m.subtitle,
    width: 520,
    actions: [
      if (m.onAction != null && m.actionLabel != null)
        Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent) return KeyEventResult.ignored;
            final key = event.logicalKey;
            if (key == LogicalKeyboardKey.arrowUp && m.onActionNavigateUp != null) {
              m.onActionNavigateUp!();
              return KeyEventResult.handled;
            }
            if (key == LogicalKeyboardKey.arrowLeft && m.onActionNavigateLeft != null) {
              m.onActionNavigateLeft!();
              return KeyEventResult.handled;
            }
            if (key.isBackKey && m.onActionBack != null) {
              m.onActionBack!();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: SystemBackHandler(
            enabled: m.onActionBack != null,
            onBack: () => m.onActionBack?.call(),
            child: NgPill(
              label: m.actionLabel!,
              icon: m.isError ? 'refresh' : 'plus',
              focusNode: m.actionFocusNode,
              autofocus: m.actionAutofocus,
              onPressed: m.onAction,
            ),
          ),
        ),
    ],
  ),
);

Widget? _ngLoading(BuildContext context, double size) => NgSpinner(size: size);
