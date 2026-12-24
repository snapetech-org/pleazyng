import 'dart:async';

import 'package:flutter/widgets.dart';

import '../navigation/ui_hooks.dart';
import 'tv/kit/ng_transient.dart';
import '../services/bundled_fonts.dart';
import '../utils/app_logger.dart';
import '../utils/platform_detector.dart';
import 'tv/debug/ng_legacy_detector.dart';
import 'tv/detail/ng_detail_route.dart';
import 'tv/detail/ng_list_page.dart';
import 'tv/livetv/ng_program_sheet.dart';
import 'tv/music/ng_music_hooks.dart';
import 'tv/onboarding/ng_onb_hooks.dart';
import 'tv/player/ng_play_next_prompt.dart';
import 'tv/player/ng_player_dialogs.dart';
import 'tv/player/ng_player_adapter.dart';
import 'tv/onboarding/ng_onb_routes.dart';
import 'tv/settings/ng_settings.dart';
import 'tv/shell/ng_tv_shell.dart';
import 'tv/theme/ng_canvas.dart';

/// Compile-time switch for our own debugging: `--dart-define=NG_TV_UI=false` disables TV layout and route hooks.
/// Never a setting, and never off in a build handed to anyone.
const bool ngTvUiEnabled = bool.fromEnvironment('NG_TV_UI', defaultValue: true);

/// The builders the new TV UI puts into [UiHooks]. A null builder leaves that seam on the existing screen.
@immutable
class NgHookSet {
  const NgHookSet({
    this.tvShell,
    this.detailRoute,
    this.personRoute,
    this.collectionRoute,
    this.playlistRoute,
    this.playerControls,
    this.playNextPrompt,
    this.stillWatchingPrompt,
    this.missingEpisodeDialog,
    this.prePlayTracks,
    this.programSheet,
    this.settingsScreen,
    this.palette,
    this.tvAuthFrame,
    this.tvAuthChoices,
    this.plexPinWait,
    this.pinEntry,
    this.tvScreens,
    this.tvSettings,
    this.musicScreens,
  });

  /// Nothing installed: every seam keeps the existing screen.
  static const NgHookSet none = NgHookSet();

  final TvShellBuilder? tvShell;
  final DetailRouteBuilder? detailRoute;
  final PersonRouteBuilder? personRoute;
  final CollectionRouteBuilder? collectionRoute;
  final PlaylistRouteBuilder? playlistRoute;
  final PlayerControlsBuilder? playerControls;
  final PlayNextPromptBuilder? playNextPrompt;
  final StillWatchingPromptBuilder? stillWatchingPrompt;
  final MissingEpisodeDialogBuilder? missingEpisodeDialog;
  final PrePlayTracksBuilder? prePlayTracks;

  /// The Live TV programme sheet.
  final ProgramSheetPresenter? programSheet;
  final SettingsScreenBuilder? settingsScreen;

  /// The palette every screen paints with while the new UI runs, so the existing screens it hosts match it.
  final PaletteOverride? palette;

  /// The TV sign-in page, its choices and the Plex link wait.
  final TvAuthFrameBuilder? tvAuthFrame;
  final TvAuthChoicesBuilder? tvAuthChoices;
  final PlexPinWaitBuilder? plexPinWait;

  /// The profile and parental PIN prompt.
  final PinEntryBuilder? pinEntry;

  /// Whole-screen replacements (servers, profiles, access gate).
  final TvScreenHooks? tvScreens;

  /// Settings widgets as S3 rows inside the settings pane.
  final TvSettingsHooks? tvSettings;

  /// The Music home, album and artist pages.
  final MusicScreenHooks? musicScreens;

  bool get isEmpty =>
      tvShell == null &&
      detailRoute == null &&
      personRoute == null &&
      collectionRoute == null &&
      playlistRoute == null &&
      playerControls == null &&
      playNextPrompt == null &&
      stillWatchingPrompt == null &&
      missingEpisodeDialog == null &&
      prePlayTracks == null &&
      programSheet == null &&
      settingsScreen == null &&
      palette == null &&
      tvAuthFrame == null &&
      tvAuthChoices == null &&
      plexPinWait == null &&
      pinEntry == null &&
      tvScreens == null &&
      tvSettings == null &&
      musicScreens == null;
}

/// Retain the theme selected by the profile, including custom packages.
const NgHookSet ngShippedHooks = NgHookSet(
  tvShell: buildNgTvShell,
  detailRoute: buildNgDetailRoute,
  personRoute: buildNgPersonRoute,
  collectionRoute: buildNgCollectionRoute,
  playlistRoute: buildNgPlaylistRoute,
  tvAuthFrame: buildS3TvAuthFrame,
  tvAuthChoices: buildS3TvAuthChoices,
  plexPinWait: buildS3PlexPinWait,
  pinEntry: buildS3PinEntry,
  tvScreens: ngTvScreens,
  playerControls: ngPlayerControlsBuilder,
  playNextPrompt: ngPlayNextPromptBuilder,
  stillWatchingPrompt: ngStillWatchingPromptBuilder,
  missingEpisodeDialog: ngMissingEpisodeDialogBuilder,
  prePlayTracks: ngPrePlayTracksBuilder,
  programSheet: ngProgramSheetPresenter,
  settingsScreen: buildNgSettings,
  tvSettings: ngTvSettings,
  musicScreens: ngMusicScreens,
);

/// Whether the new TV UI runs on this device: TV home layout, and not compiled out.
bool get ngTvUiActive => ngTvUiEnabled && PlatformDetector.usesTvHomeLayout();

/// Install the TV canvas and any explicitly supplied palette before the first frame.
bool ngInstallLook({NgHookSet hooks = ngShippedHooks}) {
  if (!ngTvUiActive) return false;
  UiHooks.palette = hooks.palette;
  UiHooks.appWrapper = ngAppWrapper;
  return true;
}

/// Every route of the TV app lays out on the 1200 x 675 [NgCanvas]; with the `NG_LEGACY_TAGS` build flag, routes
/// not built from lib/ng are tagged too.
Widget ngAppWrapper(BuildContext context, Widget child) => NgCanvasScale(
  child: NgToastHost(
    key: ngRootToastKey,
    raisedOverControls: true,
    child: ngLegacyTags ? NgLegacyRouteTags(child: child) : child,
  ),
);

/// Touch and desktop shells share the typeface and keep native navigation.
Future<void> _registerFont(Duration fontWait) async {
  try {
    await BundledFonts.registerUiFont().timeout(fontWait, onTimeout: () {});
  } catch (error, stackTrace) {
    appLogger.w('UI font could not be registered', error: error, stackTrace: stackTrace);
  }
}

/// Desktop shares the browsing shell while keeping the window, player and sign-in at native scale.
Future<bool> ngBootstrap({NgHookSet hooks = ngShippedHooks, Duration fontWait = const Duration(seconds: 1)}) async {
  if (!ngTvUiActive) {
    unawaited(_registerFont(fontWait));
    final shell = hooks.tvShell;
    if (ngTvUiEnabled && PlatformDetector.isDesktopOS() && !PlatformDetector.isAutomotiveMedia() && shell != null) {
      UiHooks.tvShell = (context, request) {
        final page = shell(context, request);
        return page == null ? null : NgCanvasScale(desktop: true, child: page);
      };
      UiHooks.detailRoute = hooks.detailRoute;
      UiHooks.collectionRoute = hooks.collectionRoute;
      UiHooks.playlistRoute = hooks.playlistRoute;
      UiHooks.personRoute = hooks.personRoute;
      return true;
    }
    return false;
  }
  if (hooks.isEmpty) return false;
  installNgHooks(hooks);
  UiHooks.appWrapper = ngAppWrapper;
  if (ngLegacyTags) installNgLegacyDetector();
  await _registerFont(fontWait);
  return true;
}

/// With the `NG_LEGACY_TAGS` build flag: tags every route, dialog and sheet that is not built from lib/ng.
void installNgLegacyDetector() {
  if (!UiHooks.navigatorObservers.contains(ngLegacyObserver)) UiHooks.navigatorObservers.add(ngLegacyObserver);
}

/// Puts [hooks] into [UiHooks], replacing whatever was there. Tests use this directly.
void installNgHooks(NgHookSet hooks) {
  UiHooks.tvShell = hooks.tvShell;
  UiHooks.detailRoute = hooks.detailRoute;
  UiHooks.personRoute = hooks.personRoute;
  UiHooks.collectionRoute = hooks.collectionRoute;
  UiHooks.playlistRoute = hooks.playlistRoute;
  UiHooks.playerControls = hooks.playerControls;
  UiHooks.playNextPrompt = hooks.playNextPrompt;
  UiHooks.stillWatchingPrompt = hooks.stillWatchingPrompt;
  UiHooks.missingEpisodeDialog = hooks.missingEpisodeDialog;
  UiHooks.prePlayTracks = hooks.prePlayTracks;
  UiHooks.programSheet = hooks.programSheet;
  UiHooks.settingsScreen = hooks.settingsScreen;
  UiHooks.palette = hooks.palette;
  UiHooks.tvAuthFrame = hooks.tvAuthFrame;
  UiHooks.tvAuthChoices = hooks.tvAuthChoices;
  UiHooks.plexPinWait = hooks.plexPinWait;
  UiHooks.pinEntry = hooks.pinEntry;
  UiHooks.tvScreens = hooks.tvScreens;
  UiHooks.tvSettings = hooks.tvSettings;
  UiHooks.musicScreens = hooks.musicScreens;
}
