import 'games/games_screen.dart';
import 'requests/requests_screen.dart';

import 'dart:async';

import '../media/media_kind.dart';
import '../media/media_library.dart';
import '../navigation/main_screen_scope.dart';
import '../navigation/page_refresh_shortcut.dart';
import '../navigation/shell_duties.dart';

import 'dart:io' show Platform;

export '../navigation/main_screen_scope.dart'
    show MainScreenFocusScope, MainScreenScopeAspect, SideNavigationBleedBuilder;
export '../navigation/shell_duties.dart'
    show
        ContentRefreshResumeGate,
        ProfileSelectionResumeGate,
        runInitialProfilePrompt,
        shouldShowProfileSelectionOnResume;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyRepeatEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../i18n/strings.g.dart';
import '../utils/app_logger.dart';
import '../widgets/auth_error_banner.dart';
import '../widgets/app_icon.dart';
import '../widgets/focusable_list_tile.dart';
import '../utils/iphone_duo.dart';
import '../widgets/fold_browser.dart';
import '../widgets/vertical_bar_shell.dart';
import '../utils/platform_detector.dart';
import '../utils/apple_store_profile.dart';
import '../utils/snackbar_helper.dart';
import '../mixins/mounted_set_state_mixin.dart';
import '../mixins/refreshable.dart';
import '../widgets/overlay_sheet.dart';
import '../mixins/tab_visibility_aware.dart';
import '../navigation/navigation_tabs.dart';
import '../navigation/profile_navigation_scope.dart';
import '../navigation/settings_shortcut.dart';
import '../profiles/active_profile_binder.dart';
import '../profiles/active_profile_provider.dart';
import '../profiles/profile.dart';
import '../profiles/profile_activation.dart';
import '../profiles/plex_home_service.dart';
import '../providers/catalog_sources_provider.dart';
import '../sources/source_controller.dart';
import '../providers/account_preferences_controller.dart';
import '../providers/multi_server_provider.dart';
import '../providers/hidden_libraries_provider.dart';
import '../providers/libraries_provider.dart';
import '../providers/seerr_account_provider.dart';
import '../widgets/settings_builder.dart';
import '../widgets/tv_virtual_keyboard.dart';
import '../services/new_episode_notification_service.dart';
import '../services/settings_service.dart';
import '../services/music/music_endpoint_mode.dart';
import '../providers/offline_mode_provider.dart';
import '../services/fullscreen_state_manager.dart';
import '../utils/desktop_window_padding.dart';
import '../widgets/music/mini_player.dart';
import '../widgets/navigation_label_fit.dart';
import '../widgets/optimized_media_image.dart';
import '../utils/media_image_helper.dart';
import '../widgets/mobile_navigation_rail.dart';
import '../widgets/side_navigation_rail.dart';
import '../focus/covered_route_focus_boundary.dart';
import '../focus/dpad_navigator.dart';
import '../focus/back_press.dart';
import 'discover_screen.dart';
import 'explore_screen.dart';
import 'libraries/library_quick_picker_sheet.dart';
import 'libraries/libraries_screen.dart';
import 'livetv/live_tv_screen.dart';
import 'search_screen.dart';
import 'downloads/downloads_screen.dart';
import 'settings/settings_screen.dart';
import 'settings/services_settings_screen.dart';

/// Provides access to the main screen's focus control.
// MainScreenFocusScope and SideNavigationBleedBuilder live in
// navigation/main_screen_scope.dart (re-exported above) so widgets like the
// browse rail can import the scope without an import cycle through this file.

/// Desktop embedders report every hardware key as a keyboard key, so a remote
/// (HDMI-CEC, IR receiver) Escape cannot be told apart from a keyboard Escape.
/// TV mode is the signal that the machine is remote-driven: there Escape stays
/// Back and keeps the press-back-again exit (#2490).
@visibleForTesting
bool shouldHandleDesktopRootEscape({
  required bool isDesktop,
  required bool isTV,
  required bool isPhysicalKeyboardEvent,
  required LogicalKeyboardKey logicalKey,
  required bool isCurrentRoute,
  required bool isHomeTab,
}) {
  return isDesktop &&
      !isTV &&
      isPhysicalKeyboardEvent &&
      logicalKey == LogicalKeyboardKey.escape &&
      isCurrentRoute &&
      isHomeTab;
}

@visibleForTesting
({double left, double width}) mainScreenSideNavigationContentLayout({
  required double viewportWidth,
  required double currentSideNavigationWidth,
  required double reservedSideNavigationWidth,
}) {
  return (
    left: currentSideNavigationWidth,
    width: (viewportWidth - reservedSideNavigationWidth).clamp(0.0, double.infinity).toDouble(),
  );
}

@visibleForTesting
bool shouldRetryActiveProfileBindAfterReconnect({
  required bool hasActiveProfile,
  required bool hasVisibleConnectedServers,
  required bool hasManagerOnlineServers,
  required bool hasKnownOfflineServers,
}) {
  return hasActiveProfile && !hasVisibleConnectedServers && (hasManagerOnlineServers || !hasKnownOfflineServers);
}

@visibleForTesting
bool shouldRenderMainScreenOffline({
  required bool providerOffline,
  required bool startupOfflineUntilConnected,
  required bool hasVisibleConnectedServers,
}) {
  return providerOffline || (startupOfflineUntilConnected && !hasVisibleConnectedServers);
}

@visibleForTesting
List<NavigationTab> mainScreenBottomNavigationTabs({
  required List<NavigationTab> visibleTabs,
  required bool isMobile,
  required bool isOffline,
  required NavigationTabId currentTab,
}) {
  if (!isMobile) return visibleTabs;
  return visibleTabs.where((tab) {
    if (tab.id != NavigationTabId.settings) return true;
    return isOffline || currentTab == NavigationTabId.settings;
  }).toList();
}

@visibleForTesting
List<NavigationTab> mainScreenPrimaryMobileBottomNavigationTabs({
  required List<NavigationTab> visibleTabs,
  required int maxDestinations,
}) {
  if (visibleTabs.length <= maxDestinations) return visibleTabs;

  final primaryCount = (maxDestinations - 1).clamp(1, visibleTabs.length).toInt();
  const preferredIds = [
    NavigationTabId.discover,
    NavigationTabId.libraries,
    NavigationTabId.search,
    NavigationTabId.downloads,
  ];
  final primaryIds = <NavigationTabId>{};
  for (final id in preferredIds) {
    if (primaryIds.length >= primaryCount) break;
    if (visibleTabs.any((tab) => tab.id == id)) primaryIds.add(id);
  }
  for (final tab in visibleTabs) {
    if (primaryIds.length >= primaryCount) break;
    primaryIds.add(tab.id);
  }

  return visibleTabs.where((tab) => primaryIds.contains(tab.id)).toList();
}

@visibleForTesting
bool shouldPassTvBackToSystem({
  required bool supportsSystemBackPassthrough,
  required bool isShowingProfileSelection,
  required bool isOverlaySheetOpen,
  required bool isRouteCurrent,
  required bool isSidebarFocused,
  required bool hasVisibleTabs,
  required bool isCurrentTabRoot,
}) {
  return supportsSystemBackPassthrough &&
      isSidebarFocused &&
      !isShowingProfileSelection &&
      !isOverlaySheetOpen &&
      isRouteCurrent &&
      hasVisibleTabs &&
      isCurrentTabRoot;
}

@visibleForTesting
enum ProfileInvalidationAction { none, invalidateNow }

@visibleForTesting
ProfileInvalidationAction profileInvalidationAction({
  required String? previousProfileId,
  required String? currentProfileId,
  required bool wasBindingPreviously,
  required bool isBindingNow,
}) {
  // An active-id change remounts the whole session subtree
  // ([ProfileSessionScreen] keys on the id), recreating this screen and
  // every session-scoped provider — nothing to invalidate from here. The
  // app-global pieces (ApiCache volatile rows) are cleared at that remount
  // seam, where the unmount can't outrun the work.
  if (currentProfileId != previousProfileId) {
    return ProfileInvalidationAction.none;
  }
  if (wasBindingPreviously && !isBindingNow) {
    return ProfileInvalidationAction.invalidateNow;
  }
  return ProfileInvalidationAction.none;
}

class MainScreen extends StatefulWidget {
  final bool isOfflineMode;

  /// When `true`, the previous screen (typically [SetupScreen]) already
  /// resolved the launch profile prompt — skip the postFrame prompt that
  /// would otherwise re-fire it.
  final bool initialPromptHandled;
  final bool initialSourceLibrary;
  final NavigationTabId? initialTab;

  const MainScreen({
    super.key,
    this.isOfflineMode = false,
    this.initialPromptHandled = false,
    this.initialSourceLibrary = false,
    this.initialTab,
  });

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen>
    with
        RestorationMixin,
        RouteAware,
        WindowListener,
        WidgetsBindingObserver,
        MountedSetStateMixin,
        ShellDutiesMixin<MainScreen> {
  NavigationTabId _currentTab = NavigationTabId.discover;
  String? _selectedLibraryGlobalKey;
  final _savedTab = RestorableStringN(null);
  final _savedLibrary = RestorableStringN(null);
  @override
  String get restorationId => 'browse';
  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_savedTab, 'tab');
    registerForRestoration(_savedLibrary, 'library');
    if (widget.initialSourceLibrary || widget.initialTab != null) return;
    final restored = NavigationTabId.values.where((tab) => tab.name == _savedTab.value).firstOrNull;
    if (restored == null) return;
    // Settings and Explore still go through their normal profile access gates.
    if (restored == NavigationTabId.explore) return;
    _currentTab = _normalizeTabForMode(restored, _isOffline);
    _pendingStartupTab = null;
    _mountedTabs.add(_currentTab);
    _screens = _buildScreens(_isOffline);
    final library = _savedLibrary.value;
    if (library != null && _currentTab == NavigationTabId.libraries) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _currentTab == NavigationTabId.libraries) _selectLibrary(library);
      });
    }
  }

  /// Whether the app is in offline mode (no server connection)
  bool _isOffline = false;

  /// Computed index — searches the same _getVisibleTabs() that _buildScreens iterates,
  /// so _screens[_currentIndex] is always the widget for _currentTab.
  int get _currentIndex {
    final tabs = _getVisibleTabs(_isOffline);
    final idx = tabs.indexWhere((t) => t.id == _currentTab);
    return (idx >= 0 ? idx : 0).clamp(0, _screens.length - 1);
  }

  /// Last selected online tab (restored when coming back online after an offline fallback)
  NavigationTabId? _lastOnlineTabId;

  /// A preferred startup section (Live TV or Explore) that wasn't visible yet
  /// at cold start because servers bind and catalog sources hydrate
  /// asynchronously. Applied once it becomes available (see
  /// [_applyPendingStartupTab]); cleared on any explicit selection.
  NavigationTabId? _pendingStartupTab;

  /// Whether we auto-switched to Downloads because the previous tab was unavailable offline
  bool _autoSwitchedToDownloads = false;

  OfflineModeProvider? _offlineModeProvider;
  SourceController? _navigationSources;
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

  /// Whether a reconnection attempt is in progress
  bool _isReconnecting = false;

  /// Startup routed here explicitly offline. Keep the offline shell until a
  /// visible server actually connects; provider warmup can be optimistic when
  /// failed Plex servers have no live client yet.
  bool _offlineUntilConnected = false;

  late List<Widget> _screens;

  /// Tabs selected at least once in the current MainScreen lifetime. Unvisited
  /// slots stay as zero-size placeholders; selected tabs remain in the
  /// IndexedStack so their scroll, focus, and screen state are retained.
  final Set<NavigationTabId> _mountedTabs = {};

  /// One [GlobalKey] per tab, so a tab's live [State] can be reached from
  /// anywhere in this class via [_onScreen]. Deliberately untyped: every
  /// consumer discards the concrete `State<X>` type and pattern-matches on a
  /// capability mixin (Refreshable, FocusableTab, …) instead.
  final Map<NavigationTabId, GlobalKey> _screenKeys = {for (final id in NavigationTabId.values) id: GlobalKey()};
  final GlobalKey<SideNavigationRailState> _sideNavKey = GlobalKey();

  /// Measures the mobile navigation area (bottom bar or landscape rail) for
  /// the music mini-player.
  final GlobalKey _navBarKey = GlobalKey();
  MiniPlayerInsetController? _miniPlayerInsets;

  // Focus management for sidebar/content switching
  final FocusScopeNode _sidebarFocusScope = FocusScopeNode(debugLabel: 'Sidebar');
  final FocusScopeNode _contentFocusScope = FocusScopeNode(debugLabel: 'Content');
  bool _isSidebarFocused = false;
  // Hover/touch rail expansion is an M3E modal overlay: the rail draws over
  // the content, so this only drives the scrim behind it — never the
  // content offset. Docked expansion (always-open, D-pad focus) displaces
  // content instead and reports no floating panel.
  bool _isSidebarFloatingPanel = false;
  bool _isOverlaySheetOpen = false;
  bool _mainRouteIsCurrent = true;

  /// The binder is now owned by a top-level [Provider] (see main.dart) so
  /// the splash can await its first settle before navigating here. We just
  /// observe its [ActiveProfileProvider.isBinding] state for the once-only
  /// priming below.
  PlexHomeService? _plexHomeService;
  ActiveProfileProvider? _activeProfileForListener;
  String? _lastSeenProfileId;
  // Tracks ActiveProfileProvider.isBinding from the previous notification
  // so we can detect a binding-just-settled transition for the *same*
  // active profile id (e.g. after a borrow/remove rebind). Without this
  // we only invalidate on id change and the libraries sidebar keeps
  // stale entries until the user switches profiles.
  bool _wasBindingPrev = false;
  bool _hadProfiles = false;

  @override
  void initState() {
    super.initState();
    _isOffline = widget.isOfflineMode;
    _offlineUntilConnected = widget.isOfflineMode;

    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(handleScreensaverHardwareKey);
    _contentFocusScope.addListener(_syncSidebarFocusWithContent);
    _sidebarFocusScope.addListener(updateTvBackPassthrough);

    if (PlatformDetector.isDesktopOS()) {
      windowManager.addListener(this);
      windowManager.setPreventClose(true);
    }

    // Synchronize _lastHasLiveTv with provider before building screens
    // so _buildScreens and _hasLiveTv getter agree from the start.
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
    // Re-evaluate Explore tab visibility when the appearance toggle flips
    // mid-session; the catalog-sources listener covers source changes.
    _showExploreTabListenable = SettingsService.instanceOrNull?.listenable(SettingsService.showExploreTab);
    _showExploreTabListenable?.addListener(_handleCatalogSourcesChanged);
    _currentTab = _defaultTabForMode(_isOffline);
    _lastOnlineTabId = _isOffline ? null : NavigationTabId.discover;
    _autoSwitchedToDownloads = _isOffline && _currentTab == NavigationTabId.downloads;
    // If the preferred startup section isn't visible yet (e.g. Live TV before
    // servers finish binding), remember it and switch once it becomes available.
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
      _currentTab = _normalizeTabForMode(initialTab, _isOffline);
      _pendingStartupTab = _currentTab == initialTab ? null : initialTab;
    }
    _mountedTabs.add(_currentTab);
    _screens = _buildScreens(_isOffline);

    // Warm the TV keyboard's text-layout caches off the first real open
    // (measured ~315ms first-open frame on low-end boxes, mostly cold font
    // shaping). Delayed past the startup burst; no-op off TV.
    if (PlatformDetector.isTV()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) warmUpTvVirtualKeyboardText(context);
        });
      });
    }

    // Set up Watch Together callbacks immediately (must be synchronous to catch early messages)
    if (!_isOffline) {
      setupWatchTogetherCallback();
    }

    // Wire profile binder + tracker bootstrap (skip in offline mode)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      final activeProfile = context.read<ActiveProfileProvider>();
      _activeProfileForListener = activeProfile;
      _lastSeenProfileId = activeProfile.activeId;
      // Prime the late-profiles edge alongside _lastSeenProfileId so the
      // "!_hadProfiles && hasProfilesNow" check in _onActiveProfileChanged
      // fires only on a genuine empty -> non-empty transition, not on the
      // first notification of a session that started with profiles.
      _hadProfiles = activeProfile.profiles.isNotEmpty;
      activeProfile.addListener(_onActiveProfileChanged);
      _bindProfileExploreTabPreference(activeProfile.activeId);
      NewEpisodeNotificationService.instance.bind(
        profileId: activeProfile.activeId,
        servers: context.read<MultiServerProvider>(),
      );
      _plexHomeService = context.read<PlexHomeService>();
      // `start()` is the live/network entry point: it installs the connection
      // watch, the refresh timer and an initial `_refreshAll()`. The root app
      // state already hydrated it when it created the service, so an offline launch
      // keeps its cached Plex Home users without reaching the network.
      // `_handleOfflineStatusChanged` starts it if we come online later.
      if (!_isOffline) unawaited(_plexHomeService!.start());
      final manager = context.read<MultiServerProvider>().serverManager;
      // Read the binder so the Provider's `lazy: false` create has fired for
      // sure. `start()` is idempotent; SetupScreen normally started it already,
      // and the offline shell needs it running too so a server that connects
      // later brings the app online.
      final binder = context.read<ActiveProfileBinder>();
      binder.start();
      runStartupOnFirstOnlineServer(manager);

      if (!_isOffline) {
        // The active user's playback preferences; profile identity is managed
        // by ActiveProfileProvider + ActiveProfileBinder.
        await context.read<AccountPreferencesController>().ensureActiveLoaded();
        if (!mounted) return;

        // Ensure first login (or any unset profile state) requires explicit selection.
        await promptForInitialProfileSelection();
        if (!mounted) return;
      }

      // A provisioned Pi can still advertise its paired endpoint while its
      // server is offline. The receiver checks profile and media ownership
      // before accepting any queue; ordinary offline app sessions stay local.
      if (companionRemoteSetup && (!_isOffline || MusicEndpointMode.enabled)) {
        unawaited(autoStartCompanionRemoteServer());
      }

      // Links act once the profile is settled and its preferences are loaded.
      attachDeepLinks();

      // Focus content initially (replaces autofocus which caused focus stealing issues)
      // Skip if profile selection is on top — it manages its own focus. A
      // session remounted under the root picker (another profile chosen)
      // gets this claim when the picker pops instead of losing it (#2817).
      if (!_isSidebarFocused && !isShowingProfileSelection) {
        CoveredRouteFocusBoundary.requestInitialFocus(context, _contentFocusScope);
      }

      updateTvBackPassthrough();

      // Check for updates on startup
      unawaited(checkForUpdatesOnStartup());
    });
  }

  void _onActiveProfileChanged() {
    final activeProfile = _activeProfileForListener;
    if (activeProfile == null) return;
    final id = activeProfile.activeId;
    dismissContentScreensaver();
    final servers = _multiServerProvider;
    if (servers != null) NewEpisodeNotificationService.instance.bind(profileId: id, servers: servers);
    _bindProfileExploreTabPreference(id);
    final isBindingNow = activeProfile.isBinding;
    final action = profileInvalidationAction(
      previousProfileId: _lastSeenProfileId,
      currentProfileId: id,
      wasBindingPreviously: _wasBindingPrev,
      isBindingNow: isBindingNow,
    );
    _lastSeenProfileId = id;
    _wasBindingPrev = isBindingNow;

    if (id != _explorePinApprovedProfileId) {
      _explorePinApprovedProfileId = null;
      if ((_currentTab == NavigationTabId.explore || _currentTab == NavigationTabId.requests) && mounted) {
        _selectTab(NavigationTabId.discover);
      }
    }

    // Re-arm the initial-profile prompt when profiles arrive late (e.g. a
    // slow home-user fetch landing after the empty first snapshot) while
    // nothing is active — otherwise the one-shot post-frame prompt has
    // already passed and the user is stuck in a session with no picker.
    final hasProfilesNow = activeProfile.profiles.isNotEmpty;
    if (!_hadProfiles && hasProfilesNow && id == null && !isShowingProfileSelection) {
      unawaited(promptForInitialProfileSelection());
    }
    _hadProfiles = hasProfilesNow;

    // Same active id, but a rebind cycle for that profile just settled
    // (true → false transition). Fires after borrow / connection-removal
    // flows trigger ActiveProfileBinder.rebindIfActive, so the libraries
    // sidebar reflects the new server set without an app restart.
    if (action == ProfileInvalidationAction.invalidateNow) {
      unawaited(invalidateSessionData());
    }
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

    // Listen for offline/online transitions to refresh navigation & screens.
    // If the provider already observed a failed bind before this listener
    // attached, mirror that missed state after build.
    final provider = context.read<OfflineModeProvider?>();
    if (provider != null && provider != _offlineModeProvider) {
      _offlineModeProvider?.removeListener(_handleOfflineStatusChanged);
      _offlineModeProvider = provider;
      _offlineModeProvider!.addListener(_handleOfflineStatusChanged);
      if (!widget.isOfflineMode && !_isOffline && provider.isOffline) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _handleOfflineStatusChanged();
        });
      }
    }

    // Listen for Live TV / DVR availability changes
    final multiServer = context.read<MultiServerProvider>();
    if (multiServer != _multiServerProvider) {
      _multiServerProvider?.removeListener(_handleLiveTvChanged);
      _multiServerProvider = multiServer;
      _multiServerProvider!.addListener(_handleLiveTvChanged);
    }

    bindScreensaverSettings();

    final requestsAccount = context.read<SeerrAccountProvider?>();
    if (!identical(requestsAccount, _requestsAccount)) {
      _requestsAccount?.removeListener(_handleRequestsChanged);
      _requestsAccount = requestsAccount;
      _requestsAccount?.addListener(_handleRequestsChanged);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleRequestsChanged();
      });
    }

    // Listen for catalog sources (Explore tab) appearing/disappearing when a
    // provider like Trakt is connected or disconnected mid-session.
    final catalogSources = context.read<CatalogSourcesProvider>();
    if (catalogSources != _catalogSourcesProvider) {
      _catalogSourcesProvider?.removeListener(_handleCatalogSourcesChanged);
      _catalogSourcesProvider = catalogSources;
      _catalogSourcesProvider!.addListener(_handleCatalogSourcesChanged);
    }

    // Wire up Companion Remote command routing (host devices only, once)
    ensureCompanionRemoteSetup();

    _miniPlayerInsets = context.read<MiniPlayerInsetController?>();

    final scopedRouteObserver = ProfileNavigationScope.of(context).routeObserver;
    if (scopedRouteObserver != _profileRouteObserver) {
      _profileRouteObserver?.unsubscribe(this);
      _profileRouteObserver = scopedRouteObserver;
      final route = ModalRoute.of(context);
      if (route is PageRoute<dynamic>) {
        scopedRouteObserver.subscribe(this, route);
      }
    }
  }

  @override
  void dispose() {
    _savedTab.dispose();
    _savedLibrary.dispose();
    releaseWatchTogetherCallback();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(handleScreensaverHardwareKey);
    _profileRouteObserver?.unsubscribe(this);
    if (PlatformDetector.isDesktopOS()) {
      windowManager.removeListener(this);
      windowManager.setPreventClose(false);
    }
    _navigationSources?.removeListener(_handleFileSourcesChanged);
    _offlineModeProvider?.removeListener(_handleOfflineStatusChanged);
    _multiServerProvider?.removeListener(_handleLiveTvChanged);
    _catalogSourcesProvider?.removeListener(_handleCatalogSourcesChanged);
    _requestsAccount?.removeListener(_handleRequestsChanged);
    _showExploreTabListenable?.removeListener(_handleCatalogSourcesChanged);
    _gamesTabListenable?.removeListener(_handleTabAvailabilityChanged);
    _profileShowExploreTabListenable?.removeListener(_handleCatalogSourcesChanged);
    _activeProfileForListener?.removeListener(_onActiveProfileChanged);
    NewEpisodeNotificationService.instance.unbind();
    disposeShellDuties();
    _sidebarFocusScope.removeListener(updateTvBackPassthrough);
    _sidebarFocusScope.dispose();
    _contentFocusScope.removeListener(_syncSidebarFocusWithContent);
    _contentFocusScope.dispose();
    setTvBackPassthrough(false);
    releaseCompanionRemote();
    // A replacement MainScreen may already have attached its session.
    detachDeepLinks();

    super.dispose();
  }

  @override
  void onWindowClose() => requestDesktopExit();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => handleShellLifecycleState(state);

  /// The keyboard inset from the view itself: the app's root scaffold resizes for the keyboard and strips the
  /// inset from the MediaQuery below it, so nothing here would rebuild or see it otherwise.
  bool _isKeyboardOpen() => View.of(context).viewInsets.bottom > 0;
  bool _keyboardOpen = false;

  @override
  void didChangeMetrics() {
    if (mounted && _isKeyboardOpen() != _keyboardOpen) setState(() {});
  }

  /// IndexedStack that disables tickers for offscreen children to prevent
  /// animation controllers on non-visible tabs from scheduling frames.
  final _foldBrowser = GlobalKey<FoldBrowserState>();

  Widget _buildTickerAwareStack() {
    return FoldBrowser(
      key: _foldBrowser,
      child: Column(
        children: [
          const AuthErrorBanner(),
          Expanded(
            child: IndexedStack(
              index: _currentIndex,
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < _screens.length; i++) TickerMode(enabled: i == _currentIndex, child: _screens[i]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildScreens(bool offline) {
    return [for (final tab in _getVisibleTabs(offline)) _buildScreenSlot(tab.id)];
  }

  Widget _buildScreenSlot(NavigationTabId tab) {
    if (!_mountedTabs.contains(tab)) return const SizedBox.shrink();

    return switch (tab) {
      NavigationTabId.discover => DiscoverScreen(key: _screenKeys[tab]),
      NavigationTabId.explore => ExploreScreen(key: _screenKeys[tab]),
      NavigationTabId.libraries => LibrariesScreen(
        key: _screenKeys[tab],
        mediaServersOffline: _isOffline,
        onLibraryOrderChanged: _onLibraryOrderChanged,
        onLibrarySelected: _handleLibrariesScreenSelected,
      ),
      NavigationTabId.liveTv => LiveTvScreen(key: _screenKeys[tab]),
      NavigationTabId.search => SearchScreen(key: _screenKeys[tab]),
      NavigationTabId.downloads => DownloadsScreen(key: _screenKeys[tab]),
      NavigationTabId.settings => SettingsScreen(key: _screenKeys[tab]),
      NavigationTabId.games => appleStoreRestricted ? const SizedBox.shrink() : GamesScreen(key: _screenKeys[tab]),
      NavigationTabId.requests => RequestsScreen(key: _screenKeys[tab]),
    };
  }

  /// Normalize tab ID when switching between offline/online modes.
  /// Preserves the current tab if it exists in the new mode, otherwise defaults to first tab.
  NavigationTabId _normalizeTabForMode(NavigationTabId currentTab, bool isOffline) {
    final tabs = _getVisibleTabs(isOffline);
    if (tabs.any((t) => t.id == currentTab)) return currentTab;
    return _defaultTabForMode(isOffline);
  }

  NavigationTabId _defaultTabForMode(bool isOffline) => NavigationTab.resolveDefaultTab(
    isOffline: isOffline,
    hasLiveTv: _hasLiveTv,
    hasExplore: _lastHasExplore,
    hasGames: _hasGames,
    hasFileSources: _hasFileSources,
    hasRequests: _hasRequests,
    preferredStartup: SettingsService.instanceOrNull?.read(SettingsService.startupSection),
  );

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
        // Health check first so stale "online" servers get marked offline before
        // we snapshot the offline list for reconnection.
        await serverManager.checkServerHealth();
        await serverManager.reconnectOfflineServers(forceRediscovery: true);
        if (!mounted) return;
        if (shouldRetryActiveProfileBindAfterReconnect(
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
          // Without this a failed press looks ignored (#2616).
          showMainSnackBar(t.errors.connectionFailed);
        }
      } finally {
        setStateIfMounted(() => _isReconnecting = false);
      }
    }());
  }

  /// Rebuilds navigation after a tab's availability flipped: _currentTab may
  /// need normalizing, and passthrough depends on it being the first tab.
  void _handleTabAvailabilityChanged() {
    final previousTab = _currentTab;
    final nextTab = _normalizeTabForMode(previousTab, _isOffline);
    final restoreContentFocus = previousTab != nextTab && _contentFocusScope.hasFocus;
    setState(() {
      _currentTab = nextTab;
      _mountedTabs.add(nextTab);
      _screens = _buildScreens(_isOffline);
    });
    updateTvBackPassthrough();

    if (restoreContentFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _currentTab != nextTab) return;
        _onScreen<FocusableTab>(nextTab, (screen) => screen.focusActiveTabIfReady());
      });
    }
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
    _applyPendingStartupTab();
  }

  void _handleLiveTvChanged() {
    final hasLiveTv = _multiServerProvider?.hasLiveTv ?? false;
    if (hasLiveTv == _lastHasLiveTv) return;
    _lastHasLiveTv = hasLiveTv;

    _handleTabAvailabilityChanged();
    _applyPendingStartupTab();
  }

  /// A deferred startup section just became available — switch to it via
  /// _selectTab so it gets the usual visibility and focus handling.
  /// _selectTab clears _pendingStartupTab.
  void _applyPendingStartupTab() {
    final pending = _pendingStartupTab;
    if (pending != null && _getVisibleTabs(_isOffline).any((t) => t.id == pending)) {
      _selectTab(pending);
    }
  }

  bool get _showExploreTabSetting {
    final settings = SettingsService.instanceOrNull;
    if (settings == null || !settings.read(SettingsService.showExploreTab)) return false;
    final profileId = _activeProfileForListener?.activeId;
    return profileId == null || settings.read(SettingsService.showExploreTabForProfile(profileId));
  }

  void _handleCatalogSourcesChanged() {
    _handleRequestsChanged();
    final hasExplore = (_catalogSourcesProvider?.hasAnySource ?? false) && _showExploreTabSetting;
    if (hasExplore == _lastHasExplore) return;
    _lastHasExplore = hasExplore;

    _handleTabAvailabilityChanged();
    _applyPendingStartupTab();
  }

  void _handleOfflineStatusChanged() {
    final hasVisibleConnectedServers = context.read<MultiServerProvider>().hasConnectedServers;
    if (hasVisibleConnectedServers) _offlineUntilConnected = false;
    final providerOffline = _offlineModeProvider?.isOffline ?? false;
    final newOffline = shouldRenderMainScreenOffline(
      providerOffline: providerOffline,
      startupOfflineUntilConnected: _offlineUntilConnected,
      hasVisibleConnectedServers: hasVisibleConnectedServers,
    );

    if (newOffline == _isOffline) return;

    final previousTab = _currentTab;
    final wasOffline = _isOffline;
    final restoreContentFocus = _contentFocusScope.hasFocus;
    setState(() {
      _isReconnecting = false;
      _isOffline = newOffline;
      if (_isOffline && _selectedLibraryGlobalKey?.startsWith('source:') != true) {
        _selectedLibraryGlobalKey = _hasFileSources ? 'source:files' : null;
      }

      if (_isOffline) {
        // Remember the online tab so we can restore it when reconnecting.
        if (!wasOffline) {
          _lastOnlineTabId = previousTab;
        }

        final normalizedTab = _normalizeTabForMode(_currentTab, _isOffline);
        _currentTab = normalizedTab;

        // Track if we auto-switched to Downloads because the previous tab was unavailable.
        _autoSwitchedToDownloads =
            previousTab != NavigationTabId.downloads && normalizedTab == NavigationTabId.downloads;
      } else {
        // Coming back online: restore the last online tab if we forced a switch to Downloads.
        if (_autoSwitchedToDownloads) {
          final restoredTab = _lastOnlineTabId ?? NavigationTabId.discover;
          _currentTab = _normalizeTabForMode(restoredTab, _isOffline);
        } else {
          _currentTab = _normalizeTabForMode(_currentTab, _isOffline);
        }
        _autoSwitchedToDownloads = false;
      }
      _mountedTabs.add(_currentTab);
      _screens = _buildScreens(_isOffline);
    });
    final currentTab = _currentTab;
    if (previousTab != currentTab && restoreContentFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _currentTab != currentTab) return;
        _onScreen<FocusableTab>(currentTab, (screen) => screen.focusActiveTabIfReady());
      });
    }
    updateTvBackPassthrough();

    // Refresh sidebar focus after rebuilding navigation. Not when the content
    // held focus: it keeps it (or has it restored above), and pulling it into
    // the rail would leave _isSidebarFocused false with the rail focused.
    if (!restoreContentFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _sideNavKey.currentState?.focusActiveItem();
      });
    }

    // Ensure profile settings are warmed when coming back online
    if (!_isOffline) {
      // A launch that started offline skipped PlexHomeService's live/network
      // side, so pick it up now that we have a network. `start()` is idempotent,
      // so repeated offline/online transitions are free.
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

  void _focusSidebar() {
    // Capture target before requestFocus() auto-focuses a sidebar descendant
    // and overwrites lastFocusedKey (e.g. to the Libraries toggle button).
    final targetKey = _sideNavKey.currentState?.lastFocusedKey;
    setState(() => _isSidebarFocused = true);
    updateTvBackPassthrough();
    _sidebarFocusScope.requestFocus();
    // Focus the active item after the focus scope has focus
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sideNavKey.currentState?.focusActiveItem(targetKey: targetKey);
    });
  }

  void _focusContent({bool restorePreviousFocus = true}) {
    setState(() => _isSidebarFocused = false);
    updateTvBackPassthrough();
    if (restorePreviousFocus) {
      _contentFocusScope.requestFocus();
    }
    // Only programmatically focus if the scope didn't auto-restore a child.
    // This preserves the user's focus position when returning from sidebar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (restorePreviousFocus && _contentFocusScope.focusedChild != null) return;
      _onScreen<FocusableTab>(_currentTab, (screen) => screen.focusActiveTabIfReady());
    });
  }

  /// _isSidebarFocused is hand-toggled; if anything moves real focus into the
  /// content scope without going through _focusContent (e.g. a deferred
  /// focusActiveTabIfReady), collapse the rail to match reality (#1411).
  void _syncSidebarFocusWithContent() {
    if (!mounted || !_isSidebarFocused || !_contentFocusScope.hasFocus) return;
    setState(() => _isSidebarFocused = false);
    updateTvBackPassthrough();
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

  Widget _buildContentScreensaver() {
    final entry = currentScreensaverMedia;
    if (entry == null) return const SizedBox.shrink();
    final itemTitle = entry.item.kind == MediaKind.episode && entry.item.grandparentTitle != null
        ? '${entry.item.grandparentTitle} · ${entry.item.title ?? ''}'
        : entry.item.title ?? entry.item.displayTitle;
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
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          shadows: const [Shadow(color: Colors.black87, blurRadius: 18)],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${entry.libraryTitle} · ${entry.item.serverName ?? entry.client.serverName ?? t.common.unknown}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Colors.white70,
                          shadows: const [Shadow(color: Colors.black87, blurRadius: 12)],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        t.settings.contentScreensaverDismissHint,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Colors.white70),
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

  double _sideNavigationWidth(BuildContext context, {required bool alwaysExpanded}) {
    final isExpanded = alwaysExpanded || _isSidebarFocused;
    return isExpanded
        ? SideNavigationRailState.expandedWidth
        : SideNavigationRailState.collapsedWidthForContext(context);
  }

  bool get _shouldPassTvBackToSystem {
    final tabs = _getVisibleTabs(_isOffline);
    return shouldPassTvBackToSystem(
      supportsSystemBackPassthrough: PlatformDetector.isAppleTV() || PlatformDetector.isWebOSBuild(),
      isShowingProfileSelection: isShowingProfileSelection,
      isOverlaySheetOpen: _isOverlaySheetOpen,
      isRouteCurrent: isCurrentRouteChain(context),
      isSidebarFocused: _isSidebarFocused && _sidebarFocusScope.hasFocus,
      hasVisibleTabs: tabs.isNotEmpty,
      isCurrentTabRoot: tabs.isNotEmpty && _currentTab == tabs.first.id,
    );
  }

  /// Owner gate for the one Back the content region consumes before the route:
  /// moving focus from content to the sidebar.
  final BackPressGate _backGate = BackPressGate();

  /// The route's back policy, reached through the [OverlaySheetHost] PopScope
  /// for both key back (via NavigatorBackHandler) and system back: another tab
  /// goes home, home on Apple TV only logs, elsewhere home arms press-back-twice
  /// to exit.
  void _handleMainBack() {
    if (_foldBrowser.currentState?.handleBack() == true) return;
    final tabs = _getVisibleTabs(_isOffline);
    if (tabs.isEmpty) return;

    final homeTab = tabs.first.id;
    if (_currentTab != homeTab) {
      _selectTab(homeTab);
      // Keep the focus ring in step with the new selection; the sidebar scope
      // already has focus, so no post-frame deferral is needed.
      _sideNavKey.currentState?.focusHomeItem();
      resetBackToExit();
      return;
    }

    handleBackAtHomeRoot();
  }

  /// Content focused → Back moves focus to the sidebar (owner behavior, gated
  /// per press). Sidebar focused → the press is left alone so it bubbles to
  /// NavigatorBackHandler and lands in this route's PopScope ([_handleMainBack]).
  KeyEventResult _handleBackKey(KeyEvent event) {
    if (ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }

    if (!_isSidebarFocused) {
      return _backGate.handle(event, _focusSidebar);
    }

    return KeyEventResult.ignored;
  }

  /// F11 toggles OS fullscreen from anywhere in the main UI. The in-player
  /// hotkey (default `f`) only works while the player is mounted; this is
  /// the escape hatch when fullscreen persists after the player closes.
  KeyEventResult _handleFullscreenShortcut(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.f11) return KeyEventResult.ignored;
    if (!PlatformDetector.isDesktopOS()) return KeyEventResult.ignored;

    unawaited(FullscreenStateManager().toggleFullscreen());
    return KeyEventResult.handled;
  }

  /// Desktop physical-keyboard Escape at root Home is reserved for leaving
  /// window fullscreen; it never arms the press-back-again quit, so an Escape
  /// aimed at fullscreen can't close the app (#1748). In TV mode Escape is the
  /// remote's Back and keeps the double-press exit path, as do gamepad B,
  /// companion-remote back, and system back. On macOS this also keeps player
  /// Escape away from native fullscreen, which is window state shared by
  /// every route.
  KeyEventResult _handleDesktopRootEscape(KeyEvent event) {
    final tabs = _getVisibleTabs(_isOffline);
    final shouldHandle = shouldHandleDesktopRootEscape(
      isDesktop: PlatformDetector.isDesktopOS(),
      isTV: PlatformDetector.isTV(),
      isPhysicalKeyboardEvent: event.isPhysicalKeyboardEvent,
      logicalKey: event.logicalKey,
      isCurrentRoute: ModalRoute.of(context)?.isCurrent == true,
      isHomeTab: tabs.isNotEmpty && _currentTab == tabs.first.id,
    );
    if (!shouldHandle) return KeyEventResult.ignored;

    if (event is KeyUpEvent) {
      unawaited(FullscreenStateManager().exitFullscreenIfActive());
    }
    return event is KeyDownEvent || event is KeyRepeatEvent || event is KeyUpEvent
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  KeyEventResult _handlePageRefreshShortcut(KeyEvent event) {
    return dispatchPageRefreshShortcut(event, _screenKeys[_currentTab]?.currentState);
  }

  /// Handle Cmd+F (macOS) / Ctrl+F (Windows/Linux) to navigate to search.
  KeyEventResult _handleSearchShortcut(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.keyF) return KeyEventResult.ignored;

    final isMetaPressed = HardwareKeyboard.instance.isMetaPressed;
    final isControlPressed = HardwareKeyboard.instance.isControlPressed;

    final isMacShortcut = Platform.isMacOS && isMetaPressed && !isControlPressed;
    final isOtherShortcut = !Platform.isMacOS && isControlPressed && !isMetaPressed;

    if (!isMacShortcut && !isOtherShortcut) return KeyEventResult.ignored;
    if (!_getVisibleTabs(_isOffline).any((tab) => tab.id == NavigationTabId.search)) {
      return KeyEventResult.handled;
    }

    _selectTab(NavigationTabId.search);
    if (_isSidebarFocused) _focusContent();
    // Schedule focus after the frame so the search screen is visible in the IndexedStack
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onScreen<SearchInputFocusable>(NavigationTabId.search, (screen) => screen.focusSearchInput());
    });
    return KeyEventResult.handled;
  }

  /// Handle Cmd+, (macOS) / Ctrl+, (Windows/Linux) to open settings (#1909).
  /// Only sees the chord while this route has focus; [SettingsShortcut] above
  /// the profile navigator covers pushed content routes.
  KeyEventResult _handleSettingsShortcut(KeyEvent event) {
    if (!isSettingsShortcut(event)) return KeyEventResult.ignored;
    _openSettings();
    return KeyEventResult.handled;
  }

  @override
  void didPush() {
    _mainRouteIsCurrent = true;
    NewEpisodeNotificationService.instance.setForeground(true);
    // Called when this route has been pushed (initial navigation)
    if (_currentTab == NavigationTabId.discover) {
      _onDiscoverBecameVisible();
    }
  }

  @override
  void didPushNext() {
    _mainRouteIsCurrent = false;
    NewEpisodeNotificationService.instance.setForeground(false);
    cancelScreensaverIdleTimer();
    dismissContentScreensaver();
    setTvBackPassthrough(false);
    // A pushed detail route covers the bottom bar — drop the mini-player to
    // the true (safe-area) bottom while it's hidden.
    _miniPlayerInsets?.setNavBarSuspended(true);
    // Called when a child route is pushed on top (e.g., video player)
    if (_currentTab == NavigationTabId.discover) {
      _onScreen<TabVisibilityAware>(NavigationTabId.discover, (screen) => screen.onTabHidden());
    }
  }

  @override
  void didPopNext() {
    _mainRouteIsCurrent = true;
    NewEpisodeNotificationService.instance.setForeground(
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    scheduleScreensaver();
    // Called when returning to this route from a child route (e.g., from video player)
    updateTvBackPassthrough();
    _miniPlayerInsets?.setNavBarSuspended(false);
    if (_currentTab == NavigationTabId.discover) {
      _onScreen<TabVisibilityAware>(NavigationTabId.discover, (screen) => screen.onTabShown());
      _onDiscoverBecameVisible();
    }
  }

  void _onDiscoverBecameVisible() {
    appLogger.d('Navigated to home');
    // Refresh content when returning to discover page
    _onScreen<Refreshable>(NavigationTabId.discover, (screen) => screen.refresh());
  }

  void _onLibraryOrderChanged() {
    // Refresh side navigation when library order changes
    _sideNavKey.currentState?.reloadLibraries();
  }

  void _selectTab(NavigationTabId tab, {bool focusSearchInput = true}) {
    if (tab != _currentTab) _foldBrowser.currentState?.clearDetail();
    // Guard: ignore if tab isn't available in current mode
    if (!_getVisibleTabs(_isOffline).any((t) => t.id == tab)) return;

    final activeProfile = context.read<ActiveProfileProvider>().active;
    if ((tab == NavigationTabId.explore || tab == NavigationTabId.requests) &&
        _currentTab != tab &&
        activeProfile is LocalProfile &&
        activeProfile.isPinProtected &&
        _explorePinApprovedProfileId != activeProfile.id) {
      if (!_checkingExplorePin) unawaited(_unlockExploreAndSelect(activeProfile.id, focusSearchInput, tab: tab));
      return;
    }

    final previousTab = _currentTab;
    final wasMounted = _mountedTabs.contains(tab);
    setState(() {
      _currentTab = tab;
      if (!restorePending) _savedTab.value = tab.name;
      if (!wasMounted) {
        _mountedTabs.add(tab);
        _screens = _buildScreens(_isOffline);
      }
      // An explicit selection cancels any deferred startup-section switch.
      _pendingStartupTab = null;
      if (!_isOffline) {
        _lastOnlineTabId = tab;
      } else if (previousTab != tab) {
        // User made an explicit offline selection, so don't auto-restore later.
        _autoSwitchedToDownloads = false;
      }
      if (tab != NavigationTabId.explore && tab != NavigationTabId.requests) _explorePinApprovedProfileId = null;
    });
    updateTvBackPassthrough();

    if (previousTab != tab) {
      // The previous tab is necessarily mounted because it was current.
      _onScreen<TabVisibilityAware>(previousTab, (screen) => screen.onTabHidden());
    }

    void notifySelectedScreen() {
      if (previousTab != tab) {
        _onScreen<TabVisibilityAware>(tab, (screen) => screen.onTabShown());
        // Back-to-home keeps the sidebar focused (chain: content → sidebar →
        // home → exit); stealing focus here left _isSidebarFocused stuck true
        // while real focus sat on a content card (#1411).
        // A companion-remote search (focusSearchInput: false) must NOT focus the
        // search input, since focusing it auto-opens the on-screen keyboard; the
        // query submit focuses results instead.
        if (!_isSidebarFocused && (tab != NavigationTabId.search || focusSearchInput)) {
          _onScreen<FocusableTab>(tab, (screen) => screen.focusActiveTabIfReady());
        }
      }

      // Discover: always refresh content (even on re-selection)
      if (!_isOffline && tab == NavigationTabId.discover) {
        _onDiscoverBecameVisible();
      }
    }

    if (wasMounted) {
      notifySelectedScreen();
    } else {
      // A promoted slot does not have a State until this setState has built.
      // Imperative visibility/focus work must wait rather than silently miss.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _currentTab != tab) return;
        notifySelectedScreen();
      });
    }

    // Focus search input after rebuild so IndexedStack has made it visible.
    // Skipped for a companion-remote search (focusSearchInput: false), whose
    // submit runs the search and focuses results without opening the keyboard.
    if (tab == NavigationTabId.search && focusSearchInput) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _onScreen<SearchInputFocusable>(NavigationTabId.search, (screen) => screen.focusSearchInput());
      });
    }
  }

  Future<void> _unlockExploreAndSelect(
    String profileId,
    bool focusSearchInput, {
    NavigationTabId tab = NavigationTabId.explore,
  }) async {
    _checkingExplorePin = true;
    final allowed = await requestActiveProfileActionPin(context);
    if (!mounted) return;
    _checkingExplorePin = false;
    if (!allowed || context.read<ActiveProfileProvider>().activeId != profileId) return;
    _explorePinApprovedProfileId = profileId;
    _selectTab(tab, focusSearchInput: focusSearchInput);
  }

  /// Handle library selection from side navigation rail
  void _selectLibrary(String libraryGlobalKey) {
    if (!_getVisibleTabs(_isOffline).any((tab) => tab.id == NavigationTabId.libraries)) return;

    _selectedLibraryGlobalKey = libraryGlobalKey;
    if (!restorePending) _savedLibrary.value = libraryGlobalKey;
    _selectTab(NavigationTabId.libraries);
    // A first visit promotes LibrariesScreen in _selectTab. Wait for its State
    // before applying the requested library and focus; neither action may drop.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onScreen<LibraryLoadable>(NavigationTabId.libraries, (screen) => screen.loadLibraryByKey(libraryGlobalKey));
      _onScreen<FocusableTab>(NavigationTabId.libraries, (screen) => screen.focusActiveTabIfReady());
    });
  }

  void _openConnectors() {
    unawaited(
      Navigator.of(
        context,
      ).push<void>(MaterialPageRoute<void>(builder: (_) => const ServicesSettingsScreen(connectorsOnly: true))),
    );
  }

  void _openSettings() {
    if (PlatformDetector.shouldUseSideNavigation(context)) {
      _selectTab(NavigationTabId.settings);
      _focusContent(restorePreviousFocus: false);
      return;
    }

    Navigator.push(context, buildSettingsRoute());
  }

  void _handleLibrariesScreenSelected(String libraryGlobalKey) {
    if (_selectedLibraryGlobalKey == libraryGlobalKey) return;
    setState(() => _selectedLibraryGlobalKey = libraryGlobalKey);
    if (!restorePending) _savedLibrary.value = libraryGlobalKey;
  }

  void _showLibraryQuickPicker(BuildContext context) {
    if (_isOffline) return;

    final controller = OverlaySheetController.of(context);
    final groupByServer = SettingsService.instanceOrNull?.read(SettingsService.groupLibrariesByServer) ?? false;

    controller
        .show<String>(
          showDragHandle: true,
          builder: (sheetContext) {
            return Consumer2<LibrariesProvider, HiddenLibrariesProvider>(
              builder: (context, librariesProvider, hiddenLibrariesProvider, _) {
                if (!hiddenLibrariesProvider.isInitialized) {
                  return LibraryQuickPickerSheet(
                    libraries: const [],
                    selectedLibraryKey: _selectedLibraryGlobalKey,
                    isLoading: true,
                    groupByServer: groupByServer,
                    emptyMessage: t.libraries.noLibrariesFound,
                    onSelected: (libraryGlobalKey) => controller.close(libraryGlobalKey),
                  );
                }

                final allLibraries = librariesProvider.libraries;
                final hiddenKeys = hiddenLibrariesProvider.hiddenLibraryKeys;
                final visibleLibraries = visibleMediaLibraries(
                  allLibraries,
                  hiddenKeys: hiddenKeys,
                  hideEmpty: SettingsService.instanceOrNull?.read(SettingsService.hideEmptyLibraries) ?? false,
                );
                final emptyMessage = allLibraries.isEmpty
                    ? t.libraries.noLibrariesFound
                    : t.libraries.allLibrariesHidden;

                return LibraryQuickPickerSheet(
                  libraries: visibleLibraries,
                  selectedLibraryKey: _selectedLibraryGlobalKey,
                  isLoading: librariesProvider.isLoading,
                  groupByServer: groupByServer,
                  emptyMessage: emptyMessage,
                  onSelected: (libraryGlobalKey) => controller.close(libraryGlobalKey),
                );
              },
            );
          },
        )
        .then((libraryGlobalKey) {
          if (!mounted || libraryGlobalKey == null) return;
          _selectLibrary(libraryGlobalKey);
        });
  }

  /// Whether the Live TV tab is currently visible
  /// Use the synchronized value so screens list and nav bar always agree.
  /// Updated by _handleLiveTvChanged when the provider notifies.
  bool get _hasLiveTv => _lastHasLiveTv;

  bool get _hasGames {
    if (appleStoreRestricted) return false;
    final id = _activeProfileForListener?.activeId ?? context.read<ActiveProfileProvider?>()?.activeId;
    return id != null &&
        PlatformDetector.supportsGameLibrary() &&
        (SettingsService.instanceOrNull?.read(SettingsService.showGamesTabForProfile(id)) ?? false);
  }

  List<NavigationTab> _getVisibleTabs(bool isOffline) {
    return NavigationTab.getVisibleTabs(
      isOffline: isOffline,
      hasLiveTv: _hasLiveTv,
      hasExplore: _lastHasExplore,
      hasGames: _hasGames,
      hasFileSources: _hasFileSources,
      hasRequests: _hasRequests,
    );
  }

  List<NavigationTab> _getBottomNavigationTabs(BuildContext context) {
    return mainScreenBottomNavigationTabs(
      visibleTabs: _getVisibleTabs(_isOffline),
      isMobile: PlatformDetector.isMobile(context),
      isOffline: _isOffline,
      currentTab: _currentTab,
    );
  }

  /// Invoke [fn] on a mounted tab's current [State] when it implements the
  /// capability [T]. Passive broadcasts deliberately tolerate an unvisited
  /// tab; imperative actions select it first and defer until after its build.
  void _onScreen<T>(NavigationTabId tab, void Function(T state) fn) {
    if (_screenKeys[tab]?.currentState case final T state) fn(state);
  }

  /// Full-refresh mounted primary content tabs after profile invalidation.
  /// Unvisited tabs have no stale UI state and initialize against the rebound
  /// providers when they are first selected.
  @override
  void fullRefreshContentTabs() {
    for (final tab in _contentTabs) {
      _onScreen<FullRefreshable>(tab, (screen) => screen.fullRefresh());
    }
  }

  /// Online-entry variant used by [primeOnlineServices]. Only mounted tabs
  /// need priming: an unvisited tab performs its initial load when selected,
  /// and mounting it here would restore the startup work this lazy stack avoids.
  @override
  void primeContentTabs() {
    for (final tab in _contentTabs) {
      _onScreen<FullRefreshable>(tab, (screen) => screen.primeRefresh());
    }
  }

  static const _contentTabs = [NavigationTabId.discover, NavigationTabId.libraries, NavigationTabId.search];

  @override
  void refreshContentTabs() {
    for (final tab in _contentTabs) {
      _onScreen<Refreshable>(tab, (screen) => screen.refresh());
    }
  }

  @override
  List<NavigationTab> get shellVisibleTabs => _getVisibleTabs(_isOffline);

  @override
  NavigationTabId get shellCurrentTab => _currentTab;

  @override
  void selectShellTab(NavigationTabId tab, {bool focusSearchInput = true}) =>
      _selectTab(tab, focusSearchInput: focusSearchInput);

  @override
  void focusShellHomeItem() => _sideNavKey.currentState?.focusHomeItem();

  @override
  void submitShellSearchQuery(String query) =>
      _onScreen<SearchInputFocusable>(NavigationTabId.search, (screen) => screen.submitSearchQuery(query));

  @override
  bool get shellIsOffline => _isOffline;

  @override
  bool get shellRouteIsCurrent => _mainRouteIsCurrent;

  @override
  bool get shellOverlaySheetOpen => _isOverlaySheetOpen;

  @override
  bool get shellShouldPassBackToSystem => _shouldPassTvBackToSystem;

  @override
  bool get shellStartedOffline => widget.isOfflineMode;

  @override
  bool get shellInitialPromptHandled => widget.initialPromptHandled;

  Widget _buildBottomNavigationBar(BuildContext context, {required bool hideLabels}) {
    final visibleTabs = _getBottomNavigationTabs(context);
    if (visibleTabs.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDestinations = constraints.hasBoundedWidth
            ? (constraints.maxWidth / 64).floor().clamp(2, 5).toInt()
            : 5;
        final tabs = mainScreenPrimaryMobileBottomNavigationTabs(
          visibleTabs: visibleTabs,
          maxDestinations: maxDestinations,
        );
        final visibleIds = tabs.map((tab) => tab.id).toSet();
        final overflowTabs = visibleTabs.where((tab) => !visibleIds.contains(tab.id)).toList();
        final moreLabel = t.companionRemote.remote.tabMore;
        final destinations = [
          for (final tab in tabs) tab.toDestination(),
          if (overflowTabs.isNotEmpty)
            DefaultTextStyle.merge(
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              child: NavigationDestination(
                icon: AppIcon(Symbols.more_horiz_rounded, fill: 0, weight: 500),
                selectedIcon: AppIcon(Symbols.more_horiz_rounded, fill: 1, weight: 600),
                label: moreLabel,
                tooltip: moreLabel,
              ),
            ),
        ];
        final selectedTabIndex = tabs.indexWhere((tab) => tab.id == _currentTab);
        final selectedIndex = selectedTabIndex >= 0
            ? selectedTabIndex
            : overflowTabs.isNotEmpty
            ? tabs.length
            : 0;
        final navigationBar = NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) {
            if (index < tabs.length) {
              _selectTab(tabs[index].id);
            } else if (overflowTabs.isNotEmpty) {
              unawaited(_showMoreNavigationTabs(context, overflowTabs));
            }
          },
          labelBehavior: hideLabels
              ? NavigationDestinationLabelBehavior.alwaysHide
              : NavigationDestinationLabelBehavior.alwaysShow,
          destinations: destinations,
        );
        if (!constraints.hasBoundedWidth) return navigationBar;

        final librariesIndex = tabs.indexWhere((tab) => tab.id == NavigationTabId.libraries);
        final itemWidth = constraints.maxWidth / destinations.length;
        final bar = hideLabels
            ? navigationBar
            : NavigationLabelScale(
                labels: [for (final tab in tabs) tab.getLabel(), if (overflowTabs.isNotEmpty) moreLabel],
                labelWidth: itemWidth,
                style: navigationBarLabelStyle(context),
                child: navigationBar,
              );
        if (librariesIndex < 0) return bar;

        final isRtl = Directionality.of(context) == TextDirection.rtl;
        final left = isRtl ? constraints.maxWidth - (itemWidth * (librariesIndex + 1)) : itemWidth * librariesIndex;

        return Stack(
          children: [
            bar,
            Positioned(
              left: left,
              top: 0,
              bottom: 0,
              width: itemWidth,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                excludeFromSemantics: true,
                onLongPress: () {
                  Feedback.forLongPress(context);
                  _showLibraryQuickPicker(context);
                },
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showMoreNavigationTabs(BuildContext context, List<NavigationTab> overflowTabs) async {
    final controller = OverlaySheetController.of(context);
    final moreLabel = t.companionRemote.remote.tabMore;
    final selectedTabIndex = overflowTabs.indexWhere((tab) => tab.id == _currentTab);
    final selectedTab = await controller.show<NavigationTabId>(
      showDragHandle: true,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
            child: Text(moreLabel, style: Theme.of(sheetContext).textTheme.titleLarge),
          ),
          for (var index = 0; index < overflowTabs.length; index++)
            FocusableListTile(
              autofocus: index == (selectedTabIndex >= 0 ? selectedTabIndex : 0),
              dense: false,
              visualDensity: VisualDensity.standard,
              selected: overflowTabs[index].id == _currentTab,
              leading: AppIcon(overflowTabs[index].icon, fill: 1),
              title: Text(overflowTabs[index].getLabel()),
              onTap: () => controller.close(overflowTabs[index].id),
            ),
        ],
      ),
    );
    if (!mounted || selectedTab == null) return;
    _selectTab(selectedTab);
  }

  /// Report the mobile navigation area's rendered extent to the mini-player
  /// inset controller after this frame: the bottom bar's height in portrait,
  /// the leading rail's width in landscape (the bar mixes NavigationBar,
  /// optional offline banner, and label modes — measuring beats re-deriving).
  void _scheduleNavBarMeasure({required bool rail, bool reportsInset = true}) {
    final controller = _miniPlayerInsets;
    if (controller == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!reportsInset) {
        controller.setNavInsets(bottom: 0, start: 0);
        return;
      }
      final box = _navBarKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      controller.setNavInsets(bottom: rail ? 0 : box.size.height, start: rail ? box.size.width : 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final useSideNav = PlatformDetector.shouldUseSideNavigation(context);
    return CoveredRouteFocusBoundary(
      child: Focus(
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent || event is KeyRepeatEvent) recordScreensaverActivity();
          return KeyEventResult.ignored;
        },
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => recordScreensaverActivity(),
          onPointerMove: (_) => recordScreensaverActivity(),
          onPointerHover: (_) => recordScreensaverActivity(),
          onPointerSignal: (_) => recordScreensaverActivity(),
          child: Stack(
            fit: StackFit.expand,
            children: [_buildContent(context, useSideNav), if (showContentScreensaver) _buildContentScreensaver()],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, bool useSideNav) {
    if (useSideNav) {
      return SettingValueBuilder<bool>(
        pref: SettingsService.alwaysKeepSidebarOpen,
        builder: (context, alwaysExpanded, _) {
          final targetContentOffset = _sideNavigationWidth(context, alwaysExpanded: alwaysExpanded);
          final reservedContentOffset = alwaysExpanded
              ? SideNavigationRailState.expandedWidth
              : SideNavigationRailState.collapsedWidthForContext(context);

          return OverlaySheetHost(
            onOpenChanged: _handleOverlaySheetOpenChanged,
            // The route's single back policy: a Back key that neither the
            // content region (→ sidebar, in _handleBackKey) nor a focused child
            // consumed bubbles to NavigatorBackHandler and, like a system back,
            // arrives here. The host closes an open sheet first.
            canPop: false,
            onBack: _handleMainBack,
            child: Focus(
              onKeyEvent: (node, event) {
                final rootEscapeResult = _handleDesktopRootEscape(event);
                if (rootEscapeResult == KeyEventResult.handled) return rootEscapeResult;
                final fullscreenResult = _handleFullscreenShortcut(event);
                if (fullscreenResult == KeyEventResult.handled) return fullscreenResult;
                final refreshResult = _handlePageRefreshShortcut(event);
                if (refreshResult == KeyEventResult.handled) return refreshResult;
                final searchResult = _handleSearchShortcut(event);
                if (searchResult == KeyEventResult.handled) return searchResult;
                final settingsResult = _handleSettingsShortcut(event);
                if (settingsResult == KeyEventResult.handled) return settingsResult;
                return _handleBackKey(event);
              },
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final viewportWidth = constraints.maxWidth;
                  // Layout from the tween END value: deriving it from the
                  // animated value changed MainScreenFocusScope every tick
                  // of the sidebar expansion, rebuilding every dependent
                  // (the whole TV content tree) per frame. The slide is a
                  // paint-only translate on the content below instead.
                  final contentLayout = mainScreenSideNavigationContentLayout(
                    viewportWidth: viewportWidth,
                    currentSideNavigationWidth: targetContentOffset,
                    reservedSideNavigationWidth: reservedContentOffset,
                  );
                  return MainScreenFocusScope(
                    focusSidebar: _focusSidebar,
                    sideNavigationWidth: targetContentOffset,
                    reservedSideNavigationWidth: reservedContentOffset,
                    foregroundLeft: contentLayout.left,
                    foregroundWidth: contentLayout.width,
                    viewportWidth: viewportWidth,
                    selectLibrary: _selectLibrary,
                    openSettings: _openSettings,
                    child: SideNavigationScope(
                      child: Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          Positioned.fill(child: ColoredBox(color: Theme.of(context).scaffoldBackgroundColor)),
                          PositionedDirectional(
                            top: 0,
                            bottom: 0,
                            start: contentLayout.left,
                            width: contentLayout.width,
                            child: TweenAnimationBuilder<double>(
                              duration: SideNavigationRailState.expandDuration,
                              curve: SideNavigationRailState.expandCurve,
                              tween: Tween<double>(end: targetContentOffset),
                              child: FocusScope(
                                node: _contentFocusScope,
                                // No autofocus - we control focus programmatically to prevent
                                // autofocus from stealing focus back after setState() rebuilds
                                child: _buildTickerAwareStack(),
                              ),
                              // Duration/curve must stay in sync with
                              // SideNavigationBleedBuilder and the rail's width
                              // animation so all three track tick for tick.
                              builder: (context, contentLeftPadding, contentChild) {
                                return Transform.translate(
                                  offset: Offset(
                                    (contentLeftPadding - targetContentOffset) *
                                        (Directionality.of(context) == TextDirection.rtl ? -1 : 1),
                                    0,
                                  ),
                                  child: contentChild!,
                                );
                              },
                            ),
                          ),
                          // Scrim behind the modal (hover/touch) rail
                          // overlay; purely visual so content stays
                          // interactive and hover-out still collapses.
                          Positioned.fill(
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                opacity: _isSidebarFloatingPanel ? 1.0 : 0.0,
                                duration: SideNavigationRailState.expandDuration,
                                curve: SideNavigationRailState.expandCurve,
                                child: const ColoredBox(color: Color(0x66000000)),
                              ),
                            ),
                          ),
                          PositionedDirectional(
                            top: 0,
                            bottom: 0,
                            start: 0,
                            child: FocusScope(
                              node: _sidebarFocusScope,
                              child: SideNavigationRail(
                                key: _sideNavKey,
                                selectedTab: _currentTab,
                                selectedLibraryKey: _selectedLibraryGlobalKey,
                                isOfflineMode: _isOffline,
                                isSidebarFocused: _isSidebarFocused,
                                alwaysExpanded: alwaysExpanded,
                                isReconnecting: _isReconnecting,
                                onDestinationSelected: (tab) {
                                  final restorePreviousFocus = tab == _currentTab;
                                  _selectTab(tab);
                                  _focusContent(restorePreviousFocus: restorePreviousFocus);
                                },
                                onLibrarySelected: (key) {
                                  _selectLibrary(key);
                                  _focusContent(restorePreviousFocus: false);
                                },
                                onNavigateToContent: _focusContent,
                                onOpenConnectors: _openConnectors,
                                onFloatingPanelChanged: (floating) {
                                  if (_isSidebarFloatingPanel == floating) return;
                                  setState(() => _isSidebarFloatingPanel = floating);
                                },
                                onReconnect: _triggerReconnect,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      );
    }

    return OverlaySheetHost(
      onOpenChanged: _handleOverlaySheetOpenChanged,
      // The route's single back policy for key and system back alike (go to
      // the home tab, then press-back-twice to exit). The host closes an open
      // sheet first.
      canPop: false,
      onBack: _handleMainBack,
      child: ScaffoldMessenger(
        key: ProfileNavigationScope.of(context).mainScaffoldMessengerKey,
        child: switch (IphoneDuo.verticalBarEdgeOf(context)) {
          final VerticalBarEdge edge => _buildVerticalBarShell(context, edge),
          null when PlatformDetector.shouldUseLandscapeNavigationRail(context) => _buildLandscapeShell(context),
          null => _buildPortraitShell(context),
        },
      ),
    );
  }

  /// iPhone Duo with the system vertical bar: the tabs live in the bar.
  Widget _buildVerticalBarShell(BuildContext context, VerticalBarEdge edge) {
    return Scaffold(
      body: VerticalBarShell(
        edge: edge,
        railBuilder: (context, barWidth) => SettingValueBuilder<bool>(
          pref: SettingsService.showNavBarLabels,
          builder: (context, showNavBarLabels, _) {
            // The mini player already clears the bar through the safe area on
            // that side, so report no extra nav inset.
            _scheduleNavBarMeasure(rail: true, reportsInset: false);
            return MobileNavigationRail(
              key: _navBarKey,
              tabs: _getBottomNavigationTabs(context),
              selectedTab: _currentTab,
              showLabels: showNavBarLabels,
              onDestinationSelected: _selectTab,
              onLibrariesLongPress: () => _showLibraryQuickPicker(context),
              isOffline: _isOffline,
              isReconnecting: _isReconnecting,
              onReconnect: _triggerReconnect,
              minWidth: barWidth,
              // Bottom of the bar, within reach of the thumb.
              groupAlignment: 1,
              backgroundColor: Colors.transparent,
            );
          },
        ),
        child: _buildTickerAwareStack(),
      ),
    );
  }

  /// Mobile landscape: the bottom bar's destinations on a leading rail, the
  /// content beside it. The rail absorbs the leading system inset itself, so
  /// the content must not indent for it a second time.
  Widget _buildLandscapeShell(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (context) {
          final isRtl = Directionality.of(context) == TextDirection.rtl;
          return Row(
            children: [
              SettingValueBuilder<bool>(
                pref: SettingsService.showNavBarLabels,
                builder: (context, showNavBarLabels, _) {
                  _scheduleNavBarMeasure(rail: true);
                  return MobileNavigationRail(
                    key: _navBarKey,
                    tabs: _getBottomNavigationTabs(context),
                    selectedTab: _currentTab,
                    showLabels: showNavBarLabels,
                    onDestinationSelected: _selectTab,
                    onLibrariesLongPress: () => _showLibraryQuickPicker(context),
                    isOffline: _isOffline,
                    isReconnecting: _isReconnecting,
                    onReconnect: _triggerReconnect,
                  );
                },
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeLeft: !isRtl,
                  removeRight: isRtl,
                  child: _buildTickerAwareStack(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPortraitShell(BuildContext context) {
    return Scaffold(
      body: _buildTickerAwareStack(),
      bottomNavigationBar: Column(
        key: _navBarKey,
        mainAxisSize: .min,
        children: [
          // Reconnect bar when offline
          if (_isOffline)
            Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: InkWell(
                onTap: _isReconnecting ? null : _triggerReconnect,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    mainAxisAlignment: .center,
                    children: [
                      if (_isReconnecting)
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        )
                      else
                        AppIcon(Symbols.wifi_rounded, size: 18, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        t.common.reconnect,
                        style: TextStyle(fontSize: 14, fontWeight: .w500, color: Theme.of(context).colorScheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          SettingValueBuilder<bool>(
            pref: SettingsService.showNavBarLabels,
            builder: (context, showNavBarLabels, _) {
              final hideLabels = !showNavBarLabels;
              // Re-measure whenever the bar's composition can change:
              // this builder reruns on label toggles AND on every
              // MainScreen rebuild (offline bar appearing/disappearing).
              _scheduleNavBarMeasure(rail: false);
              // While the on-screen keyboard is up the tabs give their room to the page (a search field keeps
              // its results in view); they return when it closes.
              _keyboardOpen = _isKeyboardOpen();
              if (_keyboardOpen) return const SizedBox.shrink();
              return NavigationBarTheme(
                data: NavigationBarTheme.of(context).copyWith(height: hideLabels ? 56 : null),
                child: _buildBottomNavigationBar(context, hideLabels: hideLabels),
              );
            },
          ),
        ],
      ),
    );
  }
}
