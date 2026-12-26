import '../../../screens/sources/source_navigation.dart';
import '../../../discovery/discovery_store.dart';
import '../../../games/game_library_controller.dart';
import '../../../games/romm/romm_controller.dart';
import '../../../services/remote_streams/remote_streaming_provider.dart';
import 'ng_configured_destinations.dart';
import '../../../screens/settings/services_settings_screen.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import '../../../navigation/page_refresh_shortcut.dart';
import '../../../navigation/settings_shortcut.dart';

import '../../../widgets/app_icon.dart';
import '../../../services/watch_actions.dart';
import '../../core/library/ng_copy_watch_sync.dart';
import '../../core/library/ng_browse_model.dart';
import '../../core/library/ng_library_data.dart';
import '../../core/library/ng_library_prefs.dart';
import '../../core/prefs/ng_prefs.dart';
import '../../core/titles/library_roles.dart';
import '../debug/ng_legacy_detector.dart';
import '../debug/ng_preview.dart';
import '../library/ng_library_host.dart';
import '../library/ng_library_screen.dart';
import '../../../focus/back_press.dart';
import '../../../focus/covered_route_focus_boundary.dart';
import '../../../i18n/strings.g.dart';
import '../../../media/media_kind.dart';
import '../../../media/media_library.dart';
import '../../../mixins/refreshable.dart';
import '../../../mixins/tab_visibility_aware.dart';
import '../../../navigation/navigation_tabs.dart';
import '../../../navigation/profile_navigation_scope.dart';
import '../../../navigation/shell_duties.dart';
import '../../../navigation/ui_hooks.dart';
import '../../../profiles/active_profile_binder.dart';
import '../../../profiles/active_profile_provider.dart';
import '../../../profiles/plex_home_service.dart';
import '../../../profiles/profile.dart';
import '../../../profiles/profile_activation.dart';
import '../../../providers/account_preferences_controller.dart';
import '../../../providers/catalog_sources_provider.dart';
import '../../../providers/hidden_libraries_provider.dart';
import '../../../providers/libraries_provider.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../providers/offline_mode_provider.dart';
import '../../../providers/seerr_account_provider.dart';
import '../../../providers/trackers_provider.dart';
import '../../../screens/companion_remote/mobile_remote_screen.dart';
import '../../../screens/profile/profile_switch_screen.dart';
import '../../../screens/profile/profile_teardown.dart';
import '../../../screens/requests/requests_screen.dart';
import '../../../screens/settings/settings_screen.dart';
import '../../../services/music/music_endpoint_mode.dart';
import '../../../services/music/music_playback_service.dart';
import '../../../services/new_episode_notification_service.dart';
import '../../../services/settings_service.dart';
import '../../../sources/publication_shelf.dart';
import '../../../sources/source_controller.dart';
import '../../../utils/apple_store_profile.dart';
import '../../../utils/content_utils.dart';
import '../../../utils/dialogs.dart';
import '../../../utils/media_image_helper.dart';
import '../../../utils/music_navigation.dart';
import '../../../utils/platform_detector.dart';
import '../../../utils/snackbar_helper.dart';
import '../../../watch_together/watch_together.dart';
import '../../../widgets/auth_error_banner.dart';
import '../../../widgets/companion_remote/remote_session_dialog.dart';
import '../../../widgets/fold_browser.dart';
import '../../../widgets/optimized_media_image.dart';
import '../../../widgets/overlay_sheet.dart';
import '../../../widgets/server_activities_button.dart';
import '../../../widgets/tv_virtual_keyboard.dart';
import '../../core/memory/ng_memory_store.dart';
import '../discovery/ng_find_next_screen.dart';
import '../explore/ng_explore_screen.dart';
import '../games/ng_games_host.dart';
import '../downloads/ng_downloads_screen.dart';
import '../music/ng_music_home.dart';
import '../livetv/ng_livetv_screen.dart';
import '../focus/ng_focus_scope.dart';
import '../home/ng_home_screen.dart';
import '../detail/ng_detail_actions.dart' show AppDetailActions;
import '../search/ng_global_search.dart';
import '../search/ng_search_source.dart';
import '../search/ng_search_request.dart';
import '../widgets/ng_surfaces.dart';
import '../kit/ng_glyph.dart';
import '../kit/ng_identity.dart';
import '../kit/ng_transient.dart';
import 'ng_menu_panel.dart';
import 'ng_rail_entries.dart';
import 'ng_shell_rules.dart';
import 'ng_shell_frame.dart';
import 'ng_shell_pages.dart';

/// The [UiHooks.tvShell] builder: the new TV shell in place of MainScreen.
Widget? buildNgTvShell(BuildContext context, TvShellRequest request) => NgTvShell(
  isOfflineMode: request.isOfflineMode,
  initialPromptHandled: request.initialPromptHandled,
  initialSourceLibrary: request.initialSourceLibrary,
  initialTab: request.initialTab,
);

/// The TV profile shell (ARCHITECTURE 8, R1). It does MainScreen's work for a TV, through the same
/// [ShellDutiesMixin]: tab availability (Live TV, Explore, Requests, Games, file sources), the offline switch
/// and Reconnect, the active profile changing, deep links, Watch together, the phone remote, the content
/// screensaver, Back passthrough and the press-twice exit. What it draws is the NG rail and Home; every other
/// page is Keith's screen, hosted in a [MainScreenFocusScope] so Left at its edge and Back reach the rail.
///
/// Desktop shares this shell with native window handling and keyboard shortcuts.
class NgTvShell extends StatefulWidget {
  const NgTvShell({
    super.key,
    this.isOfflineMode = false,
    this.initialPromptHandled = false,
    this.initialSourceLibrary = false,
    this.initialTab,
  });

  final bool isOfflineMode;
  final bool initialPromptHandled;
  final bool initialSourceLibrary;
  final NavigationTabId? initialTab;

  @override
  State<NgTvShell> createState() => NgTvShellState();
}

class NgTvShellState extends State<NgTvShell>
    with RouteAware, WidgetsBindingObserver, WindowListener, ShellDutiesMixin<NgTvShell> {
  final GlobalKey<NgShellFrameState> _frame = GlobalKey();
  final GlobalKey<NgToastHostState> _toasts = GlobalKey();
  final GlobalKey<FoldBrowserState> _foldBrowser = GlobalKey();
  final GlobalKey<ServerActivitiesButtonState> _serverActivities = GlobalKey();
  final Map<NavigationTabId, GlobalKey> _screenKeys = {for (final id in NavigationTabId.values) id: GlobalKey()};
  final NgRouteMemory _focusMemory = NgRouteMemory();

  /// Copies as one title and shared watched state (the Libraries choices); provided to the pages below.
  late final NgLibraryPrefs _libraryPrefs = NgLibraryPrefs(settings: SettingsService.instanceOrNull)
    ..addListener(_onLibraryPrefs);

  /// Marking or finishing one copy of a film marks its other copies (when watched state is shared).
  late final NgCopyWatchSync _copyWatchSync;

  /// The merged groups of the visible libraries, as the rail shows them.
  List<NgLibraryGroup> _libraryGroups = const [];

  late final _appSearch = NgAppSearchSource.of(context);
  NavigationTabId _currentTab = NavigationTabId.discover;
  String? _selectedLibraryGlobalKey;
  final Set<NavigationTabId> _mountedTabs = {};
  bool _isOffline = false;
  bool _offlineUntilConnected = false;
  NavigationTabId? _lastOnlineTabId;
  NavigationTabId? _pendingStartupTab;
  bool _autoSwitchedToDownloads = false;

  /// Music shown as a rail destination (rail visible), not a page pushed over the shell. [_musicShown] is the page being
  /// on screen; [_musicMounted] keeps it alive (offstage) once opened.
  bool _musicShown = false;
  bool _musicMounted = false;
  final GlobalKey<NgMusicHomeScreenState> _musicKey = GlobalKey();
  bool _isReconnecting = false;
  bool _railOpen = false;
  bool _showHiddenLibraries = false;
  final _collapsedServers = <String>{};
  Listenable? _railPreferences;
  void _rebuildRail() {
    if (mounted) setState(() {});
  }

  bool _isOverlaySheetOpen = false;
  bool _routeIsCurrent = true;

  OfflineModeProvider? _offlineModeProvider;
  SourceController? _navigationSources;
  StreamSubscription<void>? _destinationChanges;
  Record? _destinationScope;
  int _destinationRead = 0;
  Set<String> _storedDestinations = const {};

  void _bindDestinations(SourceController? sources) {
    final profile = sources?.blocked == false ? sources?.profileId : null;
    final scope = (sources, profile, sources?.generation);
    if (scope == _destinationScope) return;
    _destinationScope = scope;
    unawaited(_destinationChanges?.cancel());
    _storedDestinations = const {};
    if (sources == null || profile == null) return;
    unawaited(_bindDestinationRepository(sources, profile, sources.generation, scope));
  }

  Future<void> _bindDestinationRepository(
    SourceController sources,
    String profile,
    int generation,
    Record scope,
  ) async {
    final repository = await readySourceRepository(sources, profileId: profile, generation: generation);
    if (!mounted || scope != _destinationScope || repository == null) return;
    Future<void> refresh() async {
      final read = ++_destinationRead;
      final ids = await configuredPreferenceDestinations(repository, profile);
      if (mounted && scope == _destinationScope && read == _destinationRead && !setEquals(ids, _storedDestinations)) {
        setState(() => _storedDestinations = ids);
      }
    }

    _destinationChanges = repository
        .preferenceChanges({
          GameLibraryController.preferenceKey,
          RommController.preferenceKey,
          DiscoveryStore.preferenceKey,
        })
        .listen((_) => unawaited(refresh()));
    unawaited(refresh());
  }

  bool _hasFileSources = false;
  MultiServerProvider? _multiServerProvider;
  CatalogSourcesProvider? _catalogSourcesProvider;
  SeerrAccountProvider? _requestsAccount;
  bool _hasRequests = false;
  ValueListenable<bool>? _showExploreTabListenable;
  ValueListenable<bool>? _gamesTabListenable;
  ValueListenable<bool>? _profileShowExploreTabListenable;
  String? _boundExploreProfileId;
  RouteObserver<PageRoute<dynamic>>? _profileRouteObserver;
  bool _lastHasLiveTv = false;
  bool _lastHasExplore = false;
  bool _checkingExplorePin = false;
  String? _explorePinApprovedProfileId;

  PlexHomeService? _plexHomeService;
  ActiveProfileProvider? _activeProfileForListener;
  String? _lastSeenProfileId;
  bool _wasBindingPrev = false;
  bool _hadProfiles = false;

  static const _contentTabs = [NavigationTabId.discover, NavigationTabId.libraries, NavigationTabId.search];

  // ---- Lifecycle ----

  @override
  void initState() {
    super.initState();
    if (PlatformDetector.isDesktopOS()) {
      windowManager.addListener(this);
      unawaited(windowManager.setPreventClose(true));
    }
    _isOffline = widget.isOfflineMode;
    _offlineUntilConnected = widget.isOfflineMode;
    NgSearchRequest.pending.addListener(_onSearchRequest);
    UiHooks.openMusicDestination = _showMusicDestination;
    _copyWatchSync = NgCopyWatchSync(
      enabled: () => _libraryPrefs.mergeCopies && _libraryPrefs.shareWatched,
      mark: (item, watched, operation) async {
        if (!mounted) return WatchMarkOutcome.skipped;
        return WatchActions.setWatched(context, item, watched: watched, copyWatchSyncOperation: operation);
      },
    );
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(handleScreensaverHardwareKey);
    if (ngPreview.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openNgPreview(context);
      });
    }

    try {
      _lastHasLiveTv = context.read<MultiServerProvider>().hasLiveTv;
    } catch (_) {
      _lastHasLiveTv = false;
    }
    try {
      _lastHasExplore = context.read<CatalogSourcesProvider>().hasAnySource && _showExploreTabSetting;
    } catch (_) {
      _lastHasExplore = false;
    }
    final railSettings = SettingsService.instanceOrNull;
    if (railSettings != null) {
      _railPreferences = Listenable.merge([
        railSettings.listenable(SettingsService.alwaysKeepSidebarOpen),
        railSettings.listenable(SettingsService.librariesSectionExpanded),
        railSettings.listenable(SettingsService.groupLibrariesByServer),
        railSettings.listenable(SettingsService.hideEmptyLibraries),
        railSettings.listenable(NgPrefs.railMoreExpandedPref),
      ])..addListener(_rebuildRail);
    }
    _showExploreTabListenable = SettingsService.instanceOrNull?.listenable(SettingsService.showExploreTab);
    _showExploreTabListenable?.addListener(_handleCatalogSourcesChanged);
    _currentTab = _defaultTabForMode(_isOffline);
    _lastOnlineTabId = _isOffline ? null : NavigationTabId.discover;
    _autoSwitchedToDownloads = _isOffline && _currentTab == NavigationTabId.downloads;
    final preferredStartup = SettingsService.instanceOrNull?.read(SettingsService.startupSection);
    _pendingStartupTab = (!_isOffline && preferredStartup != null && preferredStartup != _currentTab)
        ? preferredStartup
        : null;
    if (widget.initialSourceLibrary) {
      _currentTab = NavigationTabId.libraries;
      _pendingStartupTab = null;
      _selectedLibraryGlobalKey = 'source:files';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selectLibrary('source:files');
      });
    } else if (widget.initialTab case final initialTab?) {
      // An explicit setup destination wins over the saved startup preference.
      // Live TV can become available only after the source has been added.
      _currentTab = _normalizeTabForMode(initialTab, _isOffline);
      _pendingStartupTab = _currentTab == initialTab ? null : initialTab;
    }
    _mountedTabs.add(_currentTab);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(seconds: 2), () {
        if (!mounted || _isOffline) return;
        _prewarmTopLibraries();
      });
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) warmUpTvVirtualKeyboardText(context);
      });
    });

    if (!_isOffline) setupWatchTogetherCallback();
    // Before the first page builds: it paints from this profile's rows on disk.
    NgLibraryTabCache.useProfile(context.read<ActiveProfileProvider?>()?.activeId);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final activeProfile = context.read<ActiveProfileProvider>();
      _activeProfileForListener = activeProfile;
      _lastSeenProfileId = activeProfile.activeId;
      _hadProfiles = activeProfile.profiles.isNotEmpty;
      activeProfile.addListener(_onActiveProfileChanged);
      _bindProfileExploreTabPreference(activeProfile.activeId);
      NewEpisodeNotificationService.instance.bind(
        profileId: activeProfile.activeId,
        servers: context.read<MultiServerProvider>(),
      );
      _plexHomeService = context.read<PlexHomeService>();
      if (!_isOffline) unawaited(_plexHomeService!.start());
      final manager = context.read<MultiServerProvider>().serverManager;
      context.read<ActiveProfileBinder>().start();
      runStartupOnFirstOnlineServer(manager);

      if (!_isOffline) {
        await context.read<AccountPreferencesController>().ensureActiveLoaded();
        if (!mounted) return;
        await promptForInitialProfileSelection();
        if (!mounted) return;
      }

      if (companionRemoteSetup && (!_isOffline || MusicEndpointMode.enabled)) {
        unawaited(autoStartCompanionRemoteServer());
      }
      attachDeepLinks();

      if (!_railOpen && !isShowingProfileSelection) {
        final frame = _frame.currentState;
        if (frame != null) CoveredRouteFocusBoundary.requestInitialFocus(context, frame.contentScope);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_railOpen) _focusCurrentPage();
        });
      }
      updateTvBackPassthrough();
      unawaited(checkForUpdatesOnStartup());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final sources = context.read<SourceController?>();
    if (!identical(sources, _navigationSources)) {
      _navigationSources?.removeListener(_handleFileSourcesChanged);
      _navigationSources = sources;
      sources?.addListener(_handleFileSourcesChanged);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleFileSourcesChanged();
      });
    }

    final provider = context.read<OfflineModeProvider?>();
    if (provider != null && provider != _offlineModeProvider) {
      _offlineModeProvider?.removeListener(_handleOfflineStatusChanged);
      _offlineModeProvider = provider;
      provider.addListener(_handleOfflineStatusChanged);
      if (!widget.isOfflineMode && !_isOffline && provider.isOffline) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _handleOfflineStatusChanged();
        });
      }
    }

    final multiServer = context.read<MultiServerProvider>();
    if (multiServer != _multiServerProvider) {
      _multiServerProvider?.removeListener(_handleLiveTvChanged);
      _multiServerProvider = multiServer;
      multiServer.addListener(_handleLiveTvChanged);
    }

    bindScreensaverSettings();

    final requestsAccount = context.read<SeerrAccountProvider?>();
    if (!identical(requestsAccount, _requestsAccount)) {
      _requestsAccount?.removeListener(_handleRequestsChanged);
      _requestsAccount = requestsAccount;
      requestsAccount?.addListener(_handleRequestsChanged);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleRequestsChanged();
      });
    }

    final catalogSources = context.read<CatalogSourcesProvider>();
    if (catalogSources != _catalogSourcesProvider) {
      _catalogSourcesProvider?.removeListener(_handleCatalogSourcesChanged);
      _catalogSourcesProvider = catalogSources;
      catalogSources.addListener(_handleCatalogSourcesChanged);
    }

    ensureCompanionRemoteSetup();

    final scopedRouteObserver = ProfileNavigationScope.of(context).routeObserver;
    if (scopedRouteObserver != _profileRouteObserver) {
      _profileRouteObserver?.unsubscribe(this);
      _profileRouteObserver = scopedRouteObserver;
      final route = ModalRoute.of(context);
      if (route is PageRoute<dynamic>) scopedRouteObserver.subscribe(this, route);
    }
  }

  @override
  void onWindowClose() => requestDesktopExit();

  @override
  void dispose() {
    if (PlatformDetector.isDesktopOS()) {
      windowManager.removeListener(this);
      unawaited(windowManager.setPreventClose(false));
    }
    if (identical(UiHooks.openMusicDestination, _showMusicDestination)) UiHooks.openMusicDestination = null;
    NgSearchRequest.pending.removeListener(_onSearchRequest);
    _libraryPrefs
      ..removeListener(_onLibraryPrefs)
      ..dispose();
    _copyWatchSync.reset();
    _copyWatchSync.dispose();
    unawaited(_destinationChanges?.cancel());
    releaseWatchTogetherCallback();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(handleScreensaverHardwareKey);
    _profileRouteObserver?.unsubscribe(this);
    _navigationSources?.removeListener(_handleFileSourcesChanged);
    _offlineModeProvider?.removeListener(_handleOfflineStatusChanged);
    _multiServerProvider?.removeListener(_handleLiveTvChanged);
    _catalogSourcesProvider?.removeListener(_handleCatalogSourcesChanged);
    _requestsAccount?.removeListener(_handleRequestsChanged);
    _railPreferences?.removeListener(_rebuildRail);
    _showExploreTabListenable?.removeListener(_handleCatalogSourcesChanged);
    _gamesTabListenable?.removeListener(_handleTabAvailabilityChanged);
    _profileShowExploreTabListenable?.removeListener(_handleCatalogSourcesChanged);
    _activeProfileForListener?.removeListener(_onActiveProfileChanged);
    NewEpisodeNotificationService.instance.unbind();
    disposeShellDuties();
    setTvBackPassthrough(false);
    releaseCompanionRemote();
    detachDeepLinks();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => handleShellLifecycleState(state);

  // ---- Profile ----

  void _onActiveProfileChanged() {
    final activeProfile = _activeProfileForListener;
    if (activeProfile == null) return;
    final id = activeProfile.activeId;
    dismissContentScreensaver();
    final servers = _multiServerProvider;
    if (servers != null) NewEpisodeNotificationService.instance.bind(profileId: id, servers: servers);
    _bindProfileExploreTabPreference(id);
    final isBindingNow = activeProfile.isBinding;
    final invalidate = ngShouldInvalidateAfterRebind(
      previousProfileId: _lastSeenProfileId,
      currentProfileId: id,
      wasBindingPreviously: _wasBindingPrev,
      isBindingNow: isBindingNow,
    );
    if (id != _lastSeenProfileId || invalidate) {
      _selectionRevision++;
      AppDetailActions.forgetPickedTracks();
      _copyWatchSync.reset();
    }
    _lastSeenProfileId = id;
    _wasBindingPrev = isBindingNow;
    NgLibraryTabCache.useProfile(id);

    if (id != _explorePinApprovedProfileId) {
      _explorePinApprovedProfileId = null;
      if ((_currentTab == NavigationTabId.explore || _currentTab == NavigationTabId.requests) && mounted) {
        _selectTab(NavigationTabId.discover);
      }
    }

    final hasProfilesNow = activeProfile.profiles.isNotEmpty;
    if (!_hadProfiles && hasProfilesNow && id == null && !isShowingProfileSelection) {
      unawaited(promptForInitialProfileSelection());
    }
    _hadProfiles = hasProfilesNow;

    if (invalidate) {
      NgLibraryTabCache.clear();
      unawaited(invalidateSessionData());
    }
  }

  void _prewarmTopLibraries() {
    final all = context.read<LibrariesProvider>().libraries;
    final hidden = context.read<HiddenLibrariesProvider>().hiddenLibraryKeys;
    final visible = visibleMediaLibraries(
      all,
      hiddenKeys: hidden,
      hideEmpty: SettingsService.instanceOrNull?.read(SettingsService.hideEmptyLibraries) ?? false,
    );
    final groups = _libraryPrefs.groupsFor(visible);
    final subjects = <NgLibrarySubject>[];
    final seen = <String>{};
    for (final g in groups) {
      if (NgLibraryHost.opensInNg(g.primary) && seen.add(g.primary.globalKey)) {
        subjects.add(NgLibrarySubject.merged(g));
      }
    }
    for (final lib in visible) {
      if (NgLibraryHost.opensInNg(lib) && seen.add(lib.globalKey)) {
        subjects.add(NgLibrarySubject.single(lib));
      }
    }
    if (subjects.isEmpty) return;
    final data = AppLibraryData(context.read<MultiServerProvider>());
    unawaited(NgLibraryTabCache.prewarmSubjects(data, subjects));
  }

  void _bindProfileExploreTabPreference(String? profileId) {
    if (_boundExploreProfileId == profileId) return;
    _profileShowExploreTabListenable?.removeListener(_handleCatalogSourcesChanged);
    _boundExploreProfileId = profileId;
    final settings = SettingsService.instanceOrNull;
    _profileShowExploreTabListenable = profileId == null || settings == null
        ? null
        : settings.listenable(SettingsService.showExploreTabForProfile(profileId));
    _profileShowExploreTabListenable?.addListener(_handleCatalogSourcesChanged);
    _gamesTabListenable?.removeListener(_handleTabAvailabilityChanged);
    _gamesTabListenable = profileId == null || settings == null
        ? null
        : settings.listenable(SettingsService.showGamesTabForProfile(profileId));
    _gamesTabListenable?.addListener(_handleTabAvailabilityChanged);
    _handleTabAvailabilityChanged();
    _handleCatalogSourcesChanged();
  }

  // ---- Tab availability ----

  bool get _showExploreTabSetting {
    final settings = SettingsService.instanceOrNull;
    if (settings == null || !settings.read(SettingsService.showExploreTab)) return false;
    final profileId = _activeProfileForListener?.activeId;
    return profileId == null || settings.read(SettingsService.showExploreTabForProfile(profileId));
  }

  bool get _hasGames {
    if (appleStoreRestricted) return false;
    final id = _activeProfileForListener?.activeId ?? context.read<ActiveProfileProvider?>()?.activeId;
    return id != null &&
        PlatformDetector.supportsGameLibrary() &&
        (SettingsService.instanceOrNull?.read(SettingsService.showGamesTabForProfile(id)) ?? false);
  }

  List<NavigationTab> _visibleTabs(bool offline) => NavigationTab.getVisibleTabs(
    isOffline: offline,
    hasLiveTv: _lastHasLiveTv,
    hasExplore: _lastHasExplore,
    hasGames: _hasGames,
    hasFileSources: _hasFileSources,
    hasRequests: _hasRequests,
  );

  NavigationTabId _normalizeTabForMode(NavigationTabId tab, bool offline) {
    if (_visibleTabs(offline).any((t) => t.id == tab)) return tab;
    return _defaultTabForMode(offline);
  }

  NavigationTabId _defaultTabForMode(bool offline) => NavigationTab.resolveDefaultTab(
    isOffline: offline,
    hasLiveTv: _lastHasLiveTv,
    hasExplore: _lastHasExplore,
    hasGames: _hasGames,
    hasFileSources: _hasFileSources,
    hasRequests: _hasRequests,
    preferredStartup: SettingsService.instanceOrNull?.read(SettingsService.startupSection),
  );

  bool get _contentHasFocus => _frame.currentState?.contentScope.hasFocus ?? false;

  void _handleTabAvailabilityChanged() {
    if (!mounted) return;
    final previousTab = _currentTab;
    final nextTab = _normalizeTabForMode(previousTab, _isOffline);
    final restoreContentFocus = previousTab != nextTab && _contentHasFocus;
    setState(() {
      _currentTab = nextTab;
      _mountedTabs.add(nextTab);
    });
    updateTvBackPassthrough();
    if (restoreContentFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _currentTab != nextTab) return;
        _onScreen<FocusableTab>(nextTab, (screen) => screen.focusActiveTabIfReady());
      });
    }
    // Any source or profile preference can make an explicit setup tab available.
    _applyPendingStartupTab();
  }

  void _handleRequestsChanged() {
    if (!mounted) return;
    final available = (_requestsAccount?.isConnected ?? false) && _showExploreTabSetting;
    if (_hasRequests == available) return;
    _hasRequests = available;
    _handleTabAvailabilityChanged();
  }

  void _handleFileSourcesChanged() {
    if (!mounted) return;
    final sources = _navigationSources;
    final available = sources != null && !sources.blocked;
    if (_hasFileSources == available) return;
    _hasFileSources = available;
    _handleTabAvailabilityChanged();
  }

  void _handleLiveTvChanged() {
    final hasLiveTv = _multiServerProvider?.hasLiveTv ?? false;
    if (hasLiveTv == _lastHasLiveTv) {
      // Server state changes also change the rail (server groups, Server activity).
      if (mounted) setState(() {});
      return;
    }
    _lastHasLiveTv = hasLiveTv;
    _handleTabAvailabilityChanged();
  }

  void _applyPendingStartupTab() {
    final pending = _pendingStartupTab;
    if (pending != null && _visibleTabs(_isOffline).any((t) => t.id == pending)) _selectTab(pending);
  }

  void _handleCatalogSourcesChanged() {
    _handleRequestsChanged();
    final hasExplore = (_catalogSourcesProvider?.hasAnySource ?? false) && _showExploreTabSetting;
    if (hasExplore == _lastHasExplore) return;
    _lastHasExplore = hasExplore;
    _handleTabAvailabilityChanged();
  }

  // ---- Offline ----

  void _triggerReconnect() {
    if (_isReconnecting) return;
    setState(() => _isReconnecting = true);
    final multiServerProvider = context.read<MultiServerProvider>();
    final serverManager = multiServerProvider.serverManager;
    final activeProfile = context.read<ActiveProfileProvider>();
    final binder = context.read<ActiveProfileBinder>();
    unawaited(() async {
      try {
        binder.start();
        await serverManager.checkServerHealth();
        await serverManager.reconnectOfflineServers(forceRediscovery: true);
        if (!mounted) return;
        if (ngShouldRebindAfterReconnect(
          hasActiveProfile: activeProfile.active != null,
          hasVisibleConnectedServers: multiServerProvider.hasConnectedServers,
          hasManagerOnlineServers: serverManager.onlineServerIds.isNotEmpty,
          hasKnownOfflineServers: serverManager.offlineServerIds.isNotEmpty,
        )) {
          await binder.rebindActive();
        }
        if (!mounted) return;
        if (multiServerProvider.hasConnectedServers) {
          _offlineUntilConnected = false;
          _handleOfflineStatusChanged();
        } else {
          showMainSnackBar(t.errors.connectionFailed);
        }
      } finally {
        if (mounted) setState(() => _isReconnecting = false);
      }
    }());
  }

  void _handleOfflineStatusChanged() {
    final hasVisibleConnectedServers = context.read<MultiServerProvider>().hasConnectedServers;
    if (hasVisibleConnectedServers) _offlineUntilConnected = false;
    final newOffline = ngShouldRenderOffline(
      providerOffline: _offlineModeProvider?.isOffline ?? false,
      startupOfflineUntilConnected: _offlineUntilConnected,
      hasVisibleConnectedServers: hasVisibleConnectedServers,
    );
    if (newOffline == _isOffline) return;

    final previousTab = _currentTab;
    final wasOffline = _isOffline;
    final restoreContentFocus = _contentHasFocus;
    setState(() {
      _isReconnecting = false;
      _isOffline = newOffline;
      if (newOffline) _musicShown = false;
      _selectedLibraryGlobalKey = _isOffline ? null : _selectedLibraryGlobalKey;
      if (_isOffline) {
        if (!wasOffline) _lastOnlineTabId = previousTab;
        final normalizedTab = _normalizeTabForMode(_currentTab, _isOffline);
        _currentTab = normalizedTab;
        _autoSwitchedToDownloads =
            previousTab != NavigationTabId.downloads && normalizedTab == NavigationTabId.downloads;
      } else {
        if (_autoSwitchedToDownloads) {
          _currentTab = _normalizeTabForMode(_lastOnlineTabId ?? NavigationTabId.discover, _isOffline);
        } else {
          _currentTab = _normalizeTabForMode(_currentTab, _isOffline);
        }
        _autoSwitchedToDownloads = false;
      }
      _mountedTabs.add(_currentTab);
    });
    final currentTab = _currentTab;
    if (previousTab != currentTab && restoreContentFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _currentTab != currentTab) return;
        _onScreen<FocusableTab>(currentTab, (screen) => screen.focusActiveTabIfReady());
      });
    }
    updateTvBackPassthrough();

    if (!_isOffline) {
      final plexHome = _plexHomeService ??= context.read<PlexHomeService>();
      unawaited(plexHome.start());
      unawaited(() async {
        final mp = context.read<MultiServerProvider>();
        final binder = context.read<ActiveProfileBinder>();
        binder.start();
        if (!mp.hasConnectedServers && context.read<ActiveProfileProvider>().active != null) {
          await binder.rebindActive();
          if (!mounted) return;
        }
        await context.read<AccountPreferencesController>().ensureActiveLoaded();
        if (!mounted) return;
        await primeOnlineServices(mp.serverManager);
      }());
    }
    scheduleScreensaver();
  }

  // ---- Selection ----

  void _onScreen<T>(NavigationTabId tab, void Function(T state) fn) {
    if (_screenKeys[tab]?.currentState case final T state) fn(state);
  }

  void _focusCurrentPage() {
    if (_musicShown) {
      _musicKey.currentState?.focusActiveTabIfReady();
      return;
    }
    _onScreen<FocusableTab>(_currentTab, (screen) => screen.focusActiveTabIfReady());
  }

  /// Music as a rail destination: the rail stays, the page fills the content. False when Music cannot show (offline).
  bool _showMusicDestination() {
    if (!mounted || _isOffline) return false;
    _foldBrowser.currentState?.clearDetail();
    setState(() {
      _musicShown = true;
      _musicMounted = true;
    });
    updateTvBackPassthrough();
    _frame.currentState?.closeRail();
    return true;
  }

  int _selectionRevision = 0;

  void _selectTab(NavigationTabId tab, {bool focusSearchInput = true, String? requestQuery}) {
    final revision = ++_selectionRevision;
    if (tab != _currentTab) _foldBrowser.currentState?.clearDetail();
    if (!_visibleTabs(_isOffline).any((t) => t.id == tab)) return;

    final activeProfile = context.read<ActiveProfileProvider>().active;
    if ((tab == NavigationTabId.explore || tab == NavigationTabId.requests) &&
        _currentTab != tab &&
        activeProfile is LocalProfile &&
        activeProfile.isPinProtected &&
        _explorePinApprovedProfileId != activeProfile.id) {
      if (!_checkingExplorePin) {
        unawaited(
          _unlockExploreAndSelect(
            activeProfile.id,
            focusSearchInput,
            tab: tab,
            requestQuery: requestQuery,
            revision: revision,
          ),
        );
      }
      return;
    }

    final previousTab = _currentTab;
    final wasMounted = _mountedTabs.contains(tab);
    setState(() {
      _musicShown = false;
      _currentTab = tab;
      _mountedTabs.add(tab);
      _pendingStartupTab = null;
      if (!_isOffline) {
        _lastOnlineTabId = tab;
      } else if (previousTab != tab) {
        _autoSwitchedToDownloads = false;
      }
      if (tab != NavigationTabId.explore && tab != NavigationTabId.requests) _explorePinApprovedProfileId = null;
    });
    updateTvBackPassthrough();

    if (previousTab != tab) _onScreen<TabVisibilityAware>(previousTab, (screen) => screen.onTabHidden());

    void notifySelectedScreen() {
      if (requestQuery != null &&
          tab == NavigationTabId.requests &&
          revision == _selectionRevision &&
          context.read<ActiveProfileProvider>().activeId == activeProfile?.id) {
        _onScreen<RequestsScreenState>(tab, (screen) => screen.searchForRequest(requestQuery));
      }
      if (previousTab != tab) {
        _onScreen<TabVisibilityAware>(tab, (screen) => screen.onTabShown());
        if (!_railOpen && (tab != NavigationTabId.search || focusSearchInput)) {
          _onScreen<FocusableTab>(tab, (screen) => screen.focusActiveTabIfReady());
        }
      }
      if (!_isOffline && tab == NavigationTabId.discover) _onHomeBecameVisible();
    }

    if (wasMounted) {
      notifySelectedScreen();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _currentTab != tab) return;
        notifySelectedScreen();
      });
    }

    if (tab == NavigationTabId.search && focusSearchInput) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _onScreen<SearchInputFocusable>(NavigationTabId.search, (screen) => screen.focusSearchInput());
      });
    }
  }

  Future<void> _unlockExploreAndSelect(
    String profileId,
    bool focusSearchInput, {
    required NavigationTabId tab,
    required int revision,
    String? requestQuery,
  }) async {
    _checkingExplorePin = true;
    final allowed = await requestActiveProfileActionPin(context);
    if (!mounted) return;
    _checkingExplorePin = false;
    if (!allowed || revision != _selectionRevision || context.read<ActiveProfileProvider>().activeId != profileId) {
      return;
    }
    if (requestQuery != null &&
        (_screenKeys[NavigationTabId.search]?.currentState as NgGlobalSearchScreenState?)?.text.trim() !=
            requestQuery) {
      return;
    }
    _explorePinApprovedProfileId = profileId;
    _selectTab(tab, focusSearchInput: focusSearchInput, requestQuery: requestQuery);
  }

  bool _isMusicLibrary(String key) => context.read<LibrariesProvider>().libraries.any(
    (library) => library.globalKey == key && library.kind == MediaKind.artist,
  );

  void _selectLibrary(String libraryGlobalKey) {
    if (!_visibleTabs(_isOffline).any((tab) => tab.id == NavigationTabId.libraries)) return;
    setState(() => _selectedLibraryGlobalKey = libraryGlobalKey);
    _selectTab(NavigationTabId.libraries);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onScreen<LibraryLoadable>(NavigationTabId.libraries, (screen) => screen.loadLibraryByKey(libraryGlobalKey));
      if (!_railOpen) _onScreen<FocusableTab>(NavigationTabId.libraries, (screen) => screen.focusActiveTabIfReady());
    });
  }

  void _onLibraryPrefs() {
    if (mounted) setState(() {});
  }

  /// A page over the shell asked for a search (NgSearchRequest): run it once the shell is back on top.
  void _onSearchRequest() {
    final query = NgSearchRequest.pending.value;
    if (query == null) return;
    NgSearchRequest.pending.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchEverywhere(query);
    });
  }

  /// "Search everything" from a library's search: the search page with the typed text.
  void _searchEverywhere(String query) {
    _selectTab(NavigationTabId.search, focusSearchInput: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onScreen<NgGlobalSearchScreenState>(NavigationTabId.search, (screen) => screen.searchFor(query));
      _onScreen<FocusableTab>(NavigationTabId.search, (screen) => screen.focusActiveTabIfReady());
    });
  }

  /// Menu on a rail library entry (the context-menu button): a merged group's single libraries, or the group of
  /// a single copy library, and the Libraries choices.
  List<NgMenuItem>? _railLibraryMenu(NgRailEntry entry) {
    final key = entry.libraryKey;
    if (entry.action != NgRailAction.library || key == null) return null;
    void open(String libraryKey) {
      _frame.currentState?.closeRail(restore: false);
      _selectLibrary(libraryKey);
    }

    final group = _libraryGroups.where((g) => g.key == key).firstOrNull ?? groupContaining(_libraryGroups, key);
    return [
      if (group != null && group.key == key) ...[
        NgMenuItem(
          id: 'all:${group.key}',
          label: t.ng.allCopies(title: group.title),
          icon: Symbols.layers_rounded,
          onSelect: () => open(group.key),
        ),
        for (final member in group.members)
          NgMenuItem(
            id: 'only:${member.globalKey}',
            label: t.ng.onlyLibrary(title: member.title),
            icon: Symbols.video_library_rounded,
            onSelect: () => open(member.globalKey),
          ),
      ] else if (group != null)
        NgMenuItem(
          id: 'all:${group.key}',
          label: t.ng.allCopies(title: group.title),
          icon: Symbols.layers_rounded,
          onSelect: () => open(group.key),
        ),
      ...ngLibraryPrefsItems(_libraryPrefs),
    ];
  }

  void _handleLibrariesScreenSelected(String libraryGlobalKey) {
    if (_selectedLibraryGlobalKey == libraryGlobalKey) return;
    setState(() => _selectedLibraryGlobalKey = libraryGlobalKey);
  }

  void _openSettings() {
    _selectTab(NavigationTabId.settings);
    _frame.currentState?.closeRail(restore: false);
  }

  void _onHomeBecameVisible() => _onScreen<Refreshable>(NavigationTabId.discover, (screen) => screen.refresh());

  // ---- Rail ----

  void _onRailChoose(NgRailEntry entry) {
    switch (entry.action) {
      case NgRailAction.tab:
        _selectTab(entry.tab!);
      case NgRailAction.library:
        // A music library opens the S5 Music page on Albums (Keith's own library screen stays one OK away from
        // there, "Open the library"); every other library opens as before.
        if (_isMusicLibrary(entry.libraryKey!) && _showMusicDestination()) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _musicKey.currentState?.showTab(NgMusicTab.albums));
        } else {
          _selectLibrary(entry.libraryKey!);
        }
      case NgRailAction.music:
        _showMusicDestination();
      case NgRailAction.findNext:
        unawaited(Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => const NgFindNextScreen())));
      case NgRailAction.nowPlaying:
        unawaited(openNowPlaying(context));
      case NgRailAction.reconnect:
        _triggerReconnect();
      case NgRailAction.hiddenLibraries:
        setState(() => _showHiddenLibraries = !_showHiddenLibraries);
      case NgRailAction.profile:
        break;
      case NgRailAction.connectors:
        unawaited(
          Navigator.of(
            context,
          ).push<void>(MaterialPageRoute(builder: (_) => const ServicesSettingsScreen(connectorsOnly: true))),
        );
      case NgRailAction.savedPicks:
        unawaited(
          Navigator.of(
            context,
          ).push<void>(MaterialPageRoute(builder: (_) => const NgFindNextScreen(openSavedPicksOnStart: true))),
        );
      case NgRailAction.more:
        final settings = SettingsService.instance;
        unawaited(settings.write(NgPrefs.railMoreExpandedPref, !NgPrefs.railMoreExpanded));
      case NgRailAction.librariesHeader:
        final settings = SettingsService.instance;
        unawaited(
          settings.write(
            SettingsService.librariesSectionExpanded,
            !settings.read(SettingsService.librariesSectionExpanded),
          ),
        );
      case NgRailAction.serverHeader:
        final id = entry.id.substring('server:'.length);
        setState(() {
          if (!_collapsedServers.add(id)) _collapsedServers.remove(id);
        });
    }
  }

  void _onRailOpenChanged(bool open) {
    final changed = _railOpen != open;
    _railOpen = open;
    updateTvBackPassthrough();
    // The strip at rest never lists what More holds, the open list does: the entries change with the rail.
    if (changed && mounted && NgPrefs.railMoreExpanded) setState(() {});
  }

  /// The More row lists its entries while the viewer has it open and the list is on screen. The icon strip at rest
  /// stays short either way; a page behind More then lights the More icon.
  bool get _railMoreShown {
    if (!NgPrefs.railMoreExpanded) return false;
    return _railOpen || (SettingsService.instanceOrNull?.read(SettingsService.alwaysKeepSidebarOpen) ?? false);
  }

  List<NgRailEntry> _railEntries(BuildContext context) {
    final libraries = context.watch<LibrariesProvider>().libraries;
    final hidden = context.watch<HiddenLibrariesProvider>().hiddenLibraryKeys;
    final settings = SettingsService.instanceOrNull;
    final visible = visibleMediaLibraries(
      libraries,
      hiddenKeys: hidden,
      hideEmpty: settings?.read(SettingsService.hideEmptyLibraries) ?? false,
    );
    final hiddenLibraries = [
      for (final lib in libraries)
        if (hidden.contains(lib.globalKey)) lib,
    ];
    // Only whether a track is loaded matters here: select, so playback ticks never rebuild the shell.
    final hasTrack = context.select<MusicPlaybackService?, bool>((m) => m?.currentTrack != null);
    _libraryGroups = _libraryPrefs.groupsFor(visible);
    NgCopyRegistry.instance.configure(
      _libraryGroups,
      merge: _libraryPrefs.mergeCopies,
      excluded: _libraryPrefs.excluded,
    );
    final sources = context.watch<SourceController?>();
    _bindDestinations(sources);
    final shelves = visiblePublicationShelves(sources);
    final remoteConfigured = context.select<RemoteStreamingProvider?, bool>(
      (remote) =>
          !appleStoreRestricted &&
          remote != null &&
          remote.profileId == sources?.profileId &&
          (remote.accounts.isNotEmpty || remote.addons.isNotEmpty),
    );
    final hasServer = context.select<MultiServerProvider, bool>((servers) => servers.expectedServerIds.isNotEmpty);
    final hasSeerr = context.select<SeerrAccountProvider?, bool>((provider) => provider?.isConnected == true);
    final hasTracker = context.select<TrackersProvider?, bool>(
      (tracker) =>
          tracker != null &&
          (tracker.isMalConnected ||
              tracker.isAnilistConnected ||
              tracker.isSimklConnected ||
              tracker.isTraktConnected ||
              tracker.isMdblistConnected),
    );
    final files = sources != null && !sources.blocked && sources.sources.isNotEmpty;
    NgRailEntry shelfEntry(PublicationShelf shelf) => NgRailEntry(
      id: 'source:${shelf.name}',
      action: NgRailAction.library,
      label: shelfLabel(shelf),
      icon: shelfIcon(shelf),
      libraryKey: 'source:${shelf.name}',
    );

    return buildNgRailEntries(
      librariesLabel: t.navigation.libraries,
      expanded: settings?.read(SettingsService.librariesSectionExpanded) ?? true,
      collapsedServers: _collapsedServers,
      connectorsLabel: t.connectorBrowser.title,
      savedPicksLabel: t.discover.findNext.saved,
      moreLabel: t.ng.more,
      showMore: _railMoreShown,
      configuredIds: {
        ..._storedDestinations,
        if (sources != null && !sources.blocked) ...configuredSourceDestinations(sources.sources, sources.shelves),
        if (files ||
            hasServer ||
            hasSeerr ||
            hasTracker ||
            remoteConfigured ||
            _storedDestinations.contains('tab:games'))
          'connectors',
      },
      sources: [
        if (sources?.blocked != true) ...[
          NgRailEntry(
            id: 'source:files',
            action: NgRailAction.library,
            label: t.fileSources.title,
            libraryKey: 'source:files',
            icon: Symbols.folder_open_rounded,
          ),
          for (final shelf in shelves.difference(readingPublicationShelves)) shelfEntry(shelf),
        ],
      ],
      publicationEntries: [
        for (final shelf in shelves.intersection(readingPublicationShelves)) shelfEntry(shelf),
        if (sources?.blocked == false)
          NgRailEntry(
            id: podcastSourceKey,
            action: NgRailAction.library,
            label: t.podcasts.title,
            icon: Symbols.podcasts_rounded,
            libraryKey: podcastSourceKey,
          ),
      ],
      groups: _libraryGroups,
      visibleTabs: _visibleTabs(_isOffline),
      libraries: visible,
      hiddenLibraries: hiddenLibraries,
      showHiddenLibraries: _showHiddenLibraries,
      hiddenLibrariesLabel: (count) => t.libraries.hiddenLibrariesCount(count: count),
      hiddenLibrariesIcon: Symbols.visibility_off_rounded,
      groupByServer: settings?.read(SettingsService.groupLibrariesByServer) ?? false,
      isOffline: _isOffline,
      hasNowPlaying: !_isOffline && hasTrack,
      words: NgRailVocabulary(
        // S2 board: Movies is a film strip.
        libraryIcon: (lib) => lib.kind.id == ContentTypes.movie
            ? Symbols.theaters_rounded
            : ContentTypeHelper.getLibraryIcon(lib.kind.id),
        libraryType: (lib) => switch (lib.kind) {
          MediaKind.movie => t.downloads.movies,
          MediaKind.show => t.downloads.tvShows,
          MediaKind.artist => t.downloads.music,
          _ => lib.kind.name,
        },
        music: t.musicTools.home,
        musicIcon: Symbols.library_music_rounded,
        findNext: t.discover.findNext.open,
        findNextIcon: Symbols.style_rounded,
        nowPlaying: t.music.nowPlaying,
        nowPlayingIcon: Symbols.graphic_eq_rounded,
        reconnect: t.common.reconnect,
        reconnectIcon: Symbols.refresh_rounded,
        profileLabel: context.select<ActiveProfileProvider, String?>((p) => p.active?.displayName) ?? t.ng.profile,
        profileIcon: Symbols.account_circle_rounded,
      ),
    );
  }

  // ---- Profile menu ----

  List<NgMenuItem> _profileMenu() {
    final activeProvider = context.read<ActiveProfileProvider>();
    final active = activeProvider.active;
    final profiles = activeProvider.profiles;
    final hasPlex = context.read<MultiServerProvider>().hasOnlinePlexServers;
    // S3 side panel (dlg-05 pattern) in four groups: Switch to, Libraries, On this TV, Account.
    return [
      // Every profile, the active one marked; the panel opens on it (12-10: never on a PIN profile at the top).
      for (final p in profiles)
        NgMenuItem(
          id: 'profile:${p.id}',
          group: t.ng.switchTo,
          label: p.displayName,
          current: p.id == active?.id,
          leading: NgAvatar(name: p.displayName, size: 22),
          // The lock says PIN beside it (R3); the current profile carries the apricot check.
          trailing: p.isPinProtected
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t.ng.s3.srv.pin,
                      style: const TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 6),
                    const AppIcon(Symbols.lock_rounded, size: 14, fill: 1),
                  ],
                )
              : p.id == active?.id
              ? const AppIcon(Symbols.check_rounded, size: 16)
              : null,
          onSelect: p.id == active?.id ? () {} : () => unawaited(switchProfileFromUi(context, p)),
        ),
      NgMenuItem(
        id: 'manage-profiles',
        group: t.ng.switchTo,
        label: t.ng.s3.onb.manageProfiles,
        icon: Symbols.group_rounded,
        // A drawn chevron: it opens another screen (a typed arrow character came out as mojibake).
        trailing: const NgGlyph('chev', size: 14),
        onSelect: () => unawaited(
          Navigator.of(
            context,
            rootNavigator: true,
          ).push(MaterialPageRoute(builder: (_) => const ProfileSwitchScreen())),
        ),
      ),
      if (!_isOffline) ...[
        NgMenuItem(
          id: 'refresh',
          group: t.ng.libraries,
          label: t.ng.refreshLibraries,
          icon: Symbols.refresh_rounded,
          onSelect: () => _onScreen<ManualRefreshable>(NavigationTabId.discover, (s) => s.manualRefresh()),
        ),
        // The Libraries choices live here until Settings has its library page (R6).
        ...ngLibraryPrefsItems(_libraryPrefs, group: t.ng.libraries),
        NgMenuItem(
          id: 'watch-together',
          group: t.ng.onThisTv,
          label: t.ng.watchTogether,
          icon: Symbols.group_rounded,
          onSelect: () =>
              unawaited(Navigator.push(context, MaterialPageRoute(builder: (_) => const WatchTogetherScreen()))),
        ),
        NgMenuItem(
          id: 'phone-remote',
          group: t.ng.onThisTv,
          label: t.ng.phoneRemote,
          icon: Symbols.phone_android_rounded,
          onSelect: _openPhoneRemote,
        ),
        if (hasPlex)
          NgMenuItem(
            id: 'server-activity',
            group: t.ng.onThisTv,
            label: t.ng.serverActivity,
            icon: Symbols.monitor_heart_rounded,
            onSelect: () => _serverActivities.currentState?.togglePanel(),
          ),
      ],
      NgMenuItem(
        id: 'settings',
        group: t.ng.account,
        label: t.common.settings,
        icon: Symbols.settings_rounded,
        onSelect: _openSettings,
      ),
      NgMenuItem(
        id: 'logout',
        group: t.ng.account,
        label: t.common.logout,
        icon: Symbols.logout_rounded,
        onSelect: _logout,
      ),
    ];
  }

  void _openPhoneRemote() {
    if (PlatformDetector.shouldActAsRemoteHost(context)) {
      unawaited(RemoteSessionDialog.show(context));
    } else {
      unawaited(Navigator.push(context, MaterialPageRoute(builder: (_) => const MobileRemoteScreen())));
    }
  }

  Future<void> _logout() async {
    final confirm = await showConfirmDialog(
      context,
      title: t.common.logout,
      message: t.messages.logoutConfirm,
      confirmText: t.common.logout,
      isDestructive: true,
    );
    if (confirm && mounted) await logoutAllProfiles(context);
  }

  // ---- ShellNavigator ----

  @override
  void fullRefreshContentTabs() {
    for (final tab in _contentTabs) {
      _onScreen<FullRefreshable>(tab, (screen) => screen.fullRefresh());
    }
  }

  @override
  void primeContentTabs() {
    for (final tab in _contentTabs) {
      _onScreen<FullRefreshable>(tab, (screen) => screen.primeRefresh());
    }
  }

  @override
  void refreshContentTabs() {
    for (final tab in _contentTabs) {
      _onScreen<Refreshable>(tab, (screen) => screen.refresh());
    }
  }

  @override
  List<NavigationTab> get shellVisibleTabs => _visibleTabs(_isOffline);

  @override
  NavigationTabId get shellCurrentTab => _currentTab;

  @override
  void selectShellTab(NavigationTabId tab, {bool focusSearchInput = true}) =>
      _selectTab(tab, focusSearchInput: focusSearchInput);

  @override
  void focusShellHomeItem() {
    final frame = _frame.currentState;
    if (frame != null && !frame.isRailOpen) frame.openRail();
  }

  @override
  void submitShellSearchQuery(String query) =>
      _onScreen<SearchInputFocusable>(NavigationTabId.search, (screen) => screen.submitSearchQuery(query));

  @override
  bool get shellIsOffline => _isOffline;

  @override
  bool get shellRouteIsCurrent => _routeIsCurrent;

  @override
  bool get shellOverlaySheetOpen => _isOverlaySheetOpen;

  @override
  bool get shellShouldPassBackToSystem {
    final tabs = _visibleTabs(_isOffline);
    return ngShouldPassBackToSystem(
      supportsSystemBackPassthrough: PlatformDetector.isAppleTV() || PlatformDetector.isWebOSBuild(),
      isShowingProfileSelection: isShowingProfileSelection,
      isOverlaySheetOpen: _isOverlaySheetOpen,
      isRouteCurrent: isCurrentRouteChain(context),
      isRailOpen: _railOpen,
      hasVisibleTabs: tabs.isNotEmpty,
      isCurrentTabRoot: tabs.isNotEmpty && _currentTab == tabs.first.id,
    );
  }

  @override
  bool get shellStartedOffline => widget.isOfflineMode;

  @override
  bool get shellInitialPromptHandled => widget.initialPromptHandled;

  // ---- Route awareness ----

  @override
  void didPush() {
    _routeIsCurrent = true;
    NewEpisodeNotificationService.instance.setForeground(true);
    if (_currentTab == NavigationTabId.discover) _onHomeBecameVisible();
  }

  @override
  void didPushNext() {
    _routeIsCurrent = false;
    NewEpisodeNotificationService.instance.setForeground(false);
    cancelScreensaverIdleTimer();
    dismissContentScreensaver();
    setTvBackPassthrough(false);
    if (_currentTab == NavigationTabId.discover) {
      _onScreen<TabVisibilityAware>(NavigationTabId.discover, (screen) => screen.onTabHidden());
    }
  }

  @override
  void didPopNext() {
    _routeIsCurrent = true;
    NewEpisodeNotificationService.instance.setForeground(
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    scheduleScreensaver();
    updateTvBackPassthrough();
    if (_currentTab == NavigationTabId.discover) {
      _onScreen<TabVisibilityAware>(NavigationTabId.discover, (screen) => screen.onTabShown());
      _onHomeBecameVisible();
    }
  }

  void _handleOverlaySheetOpenChanged(bool open) {
    if (_isOverlaySheetOpen == open) return;
    _isOverlaySheetOpen = open;
    if (open) {
      dismissContentScreensaver();
      cancelScreensaverIdleTimer();
    } else {
      scheduleScreensaver();
    }
    updateTvBackPassthrough();
  }

  void _goHome() {
    final tabs = _visibleTabs(_isOffline);
    if (tabs.isEmpty) return;
    _selectTab(tabs.first.id);
    resetBackToExit();
  }

  // ---- Build ----

  Widget _buildPage(NavigationTabId tab) {
    if (!_mountedTabs.contains(tab)) return const SizedBox.shrink();
    final key = _screenKeys[tab];
    return switch (tab) {
      NavigationTabId.discover => NgHomeScreen(key: key),
      NavigationTabId.explore => NgExploreScreen(key: key, onSearch: () => _selectTab(NavigationTabId.search)),
      NavigationTabId.libraries => NgLibraryHost(
        key: key,
        onLibraryOrderChanged: () => context.read<LibrariesProvider>().refresh(),
        onLibrarySelected: _handleLibrariesScreenSelected,
        onSearchEverywhere: _searchEverywhere,
        selectLibrary: _selectLibrary,
      ),
      NavigationTabId.liveTv => NgLiveTvScreen(key: key),
      NavigationTabId.search => NgGlobalSearchScreen(
        key: key,
        source: _appSearch,
        shareWatched: _libraryPrefs.shareWatched,
        canRequest: _hasRequests,
        onRequest: (query) => _selectTab(NavigationTabId.requests, requestQuery: query),
      ),
      NavigationTabId.downloads => NgDownloadsScreen(key: key),
      NavigationTabId.settings =>
        UiHooks.buildSettingsScreen(context, key: key) ??
            NgLegacy(
              name: 'SettingsScreen',
              child: SettingsScreen(key: key),
            ),
      NavigationTabId.games => appleStoreRestricted ? const SizedBox.shrink() : NgGamesHost(gamesKey: key),
      NavigationTabId.requests =>
        UiHooks.tvScreens?.requests != null
            ? RequestsScreen(key: key)
            : NgLegacy(
                name: 'RequestsScreen',
                child: RequestsScreen(key: key),
              ),
    };
  }

  Widget _buildPages() {
    return NgShellPages(
      pages: _buildTabPages(),
      music: _musicMounted ? NgMusicHomeScreen(key: _musicKey, embedded: true) : null,
      musicShown: _musicShown,
    );
  }

  Widget _buildTabPages() {
    final tabs = _visibleTabs(_isOffline);
    final index = tabs.indexWhere((t) => t.id == _currentTab).clamp(0, tabs.isEmpty ? 0 : tabs.length - 1);
    return FoldBrowser(
      key: _foldBrowser,
      child: Column(
        children: [
          const AuthErrorBanner(),
          Expanded(
            child: tabs.isEmpty
                ? const SizedBox.shrink()
                : IndexedStack(
                    index: index,
                    clipBehavior: Clip.none,
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        TickerMode(enabled: i == index, child: _buildPage(tabs[i].id)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// "Press Back again to exit" as the NG toast (kit 7), not Keith's full-width snackbar.
  @override
  void showBackToExitPrompt(String message, Duration window) {
    final host = _toasts.currentState;
    if (host == null) return super.showBackToExitPrompt(message, window);
    host.show(NgToast(message, holdFor: window));
  }

  @override
  Widget build(BuildContext context) {
    final entries = _railEntries(context);
    final tabs = _visibleTabs(_isOffline);
    final homeTab = tabs.isEmpty ? null : tabs.first.id;
    final homeEntryId = homeTab == null ? null : currentNgRailEntryId(entries, tab: homeTab);
    final activeProvider = context.watch<ActiveProfileProvider>();
    final active = activeProvider.active;
    final hasPlex = context.select<MultiServerProvider, bool>((p) => p.hasOnlinePlexServers);
    return NgSurface(
      name: 'shell',
      child: ChangeNotifierProvider<NgLibraryPrefs>.value(
        value: _libraryPrefs,
        child: CoveredRouteFocusBoundary(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent || event is KeyRepeatEvent) recordScreensaverActivity();
              if (PlatformDetector.isDesktopOS()) {
                if (isSettingsShortcut(event)) {
                  _openSettings();
                  return KeyEventResult.handled;
                }
                final keys = HardwareKeyboard.instance;
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.keyF &&
                    (keys.isControlPressed || keys.isMetaPressed) &&
                    tabs.any((tab) => tab.id == NavigationTabId.search)) {
                  _selectTab(NavigationTabId.search);
                  return KeyEventResult.handled;
                }
                return dispatchPageRefreshShortcut(event, _screenKeys[_currentTab]?.currentState);
              }
              return KeyEventResult.ignored;
            },
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => recordScreensaverActivity(),
              onPointerMove: (_) => recordScreensaverActivity(),
              child: NgToastHost(
                key: _toasts,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    OverlaySheetHost(
                      onOpenChanged: _handleOverlaySheetOpenChanged,
                      canPop: false,
                      onBack: () => _frame.currentState?.handleBack(),
                      child: NgFocusScope(
                        memory: _focusMemory,
                        child: NgShellFrame(
                          key: _frame,
                          onTogglePinned: PlatformDetector.isDesktopOS()
                              ? () {
                                  final settings = SettingsService.instance;
                                  const pref = SettingsService.alwaysKeepSidebarOpen;
                                  unawaited(settings.write(pref, !settings.read(pref)));
                                }
                              : null,
                          pinned: SettingsService.instanceOrNull?.read(SettingsService.alwaysKeepSidebarOpen) ?? false,
                          entries: entries,
                          currentEntryId: _musicShown
                              ? 'music'
                              : currentNgRailEntryId(
                                  entries,
                                  tab: _currentTab,
                                  libraryKey: _selectedLibraryGlobalKey,
                                  groupKeyOf: (key) => groupContaining(_libraryGroups, key)?.key,
                                ),
                          libraryMenu: _railLibraryMenu,
                          homeEntryId: homeEntryId,
                          content: _buildPages(),
                          onChoose: _onRailChoose,
                          onGoHome: _goHome,
                          onBackAtHome: handleBackAtHomeRoot,
                          onContentNeedsFocus: _focusCurrentPage,
                          onRailOpenChanged: _onRailOpenChanged,
                          onBeforeBack: () => _foldBrowser.currentState?.handleBack() ?? false,
                          profileMenu: _profileMenu,
                          profileMenuTitle: t.ng.profile,
                          profileLeading: active == null ? null : NgProfileDisc(name: active.displayName),
                          selectLibrary: _selectLibrary,
                          openSettings: _openSettings,
                          overlay: hasPlex
                              ? Positioned(
                                  top: 12,
                                  right: 40,
                                  // The activity panel opens below its own button; this one is never seen or focused,
                                  // the profile menu's Server activity row opens it.
                                  child: ExcludeFocus(
                                    child: IgnorePointer(
                                      child: Opacity(opacity: 0, child: ServerActivitiesButton(key: _serverActivities)),
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                    if (showContentScreensaver) _buildContentScreensaver(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// MainScreen's content screensaver, unchanged.
  Widget _buildContentScreensaver() {
    final entry = currentScreensaverMedia;
    if (entry == null) return const SizedBox.shrink();
    final itemTitle = entry.item.kind == MediaKind.episode && entry.item.grandparentTitle != null
        ? '${entry.item.grandparentTitle} Â· ${entry.item.title ?? ''}'
        : entry.item.title ?? entry.item.displayTitle;
    final theme = Theme.of(context);
    return Positioned.fill(
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent || event is KeyRepeatEvent) {
            dismissContentScreensaver();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: dismissContentScreensaver,
          child: Semantics(
            button: true,
            label: t.settings.contentScreensaverDismissHint,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 900),
                  child: OptimizedMediaImage(
                    key: ValueKey('${entry.item.globalKey}:${entry.imagePath}'),
                    client: entry.client,
                    imagePath: entry.imagePath,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.cover,
                    imageType: ImageType.art,
                    fallbackIcon: Symbols.movie_rounded,
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0x11000000), Color(0xCC000000)],
                      stops: [0, 0.45, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 40,
                  right: 40,
                  bottom: 32,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        itemTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          shadows: const [Shadow(color: Colors.black87, blurRadius: 18)],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${entry.libraryTitle} Â· ${entry.item.serverName ?? entry.client.serverName ?? t.common.unknown}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white70,
                          shadows: const [Shadow(color: Colors.black87, blurRadius: 12)],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        t.settings.contentScreensaverDismissHint,
                        style: theme.textTheme.labelLarge?.copyWith(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
