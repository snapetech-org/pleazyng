import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../screens/libraries/libraries_screen.dart';
import '../../../screens/music/music_driving_screen.dart';
import '../../../screens/music/music_history_screen.dart';
import '../../../screens/music/music_home_screen.dart' show MusicHomeScreen;
import '../../../screens/music/music_reconciliation_screen.dart';
import '../../../screens/music/music_shared_playlists_screen.dart';
import '../../../screens/music/music_smart_playlist_screen.dart';
import '../../../screens/search_screen.dart';
import '../../../services/deep_links/deep_link_service.dart';
import '../../../services/music/music_experience.dart';
import '../../../services/music/music_guest_dj.dart';
import '../../../services/music/music_nfc_writer.dart';
import '../../../widgets/media_context_menu.dart';
import '../../core/music/ng_music_model.dart';
import '../debug/ng_legacy_detector.dart';
import '../detail/ng_more_panel.dart';
import '../kit/ng_side_drawer.dart';
import '../theme/ng_classic_theme.dart';
import 'ng_prompt_page.dart';
import 'ng_sound_page.dart';
import 'ng_speakers_panel.dart';
import 'ng_station_page.dart';
import 'ng_music_parts.dart';
import 'ng_music_toast.dart';

/// The tools and screens of Keith's Music home that the NG page reaches by name.
enum NgMusicTool {
  search,
  speakers,
  sharedPlaylists,
  smartPlaylists,
  newStation,
  prompt,
  driving,
  audio,
  history,
  reconcile,
  nfc,
  library,
  classic,
}

/// What the Music home does besides drawing: opens Keith's tools and screens, shows the item menu, runs the Guest DJ
/// choice. The app version calls the existing navigation; tests record the calls.
abstract class NgMusicHomeActions extends NgMusicCardActions {
  const NgMusicHomeActions();

  Future<void> openTool(BuildContext context, NgMusicTool tool);

  /// Open the selected media library when Music offers its dedicated library action.
  /// Fakes may keep recording the generic tool action; the app supplies the key so
  /// the library screen does not restore an unrelated persisted video library.
  Future<void> openLibrary(BuildContext context, String? libraryGlobalKey) => openTool(context, NgMusicTool.library);

  /// Whether Hold OK on a card with an item opens the item menu (false for items the menu cannot act on).
  bool hasItemMenu(NgMusicCard card) => card.item != null;

  /// The Guest DJ modes as (id, label), the current one's id, and the pick.
  List<(String, String)> djChoices(BuildContext context) => const [];

  String? djCurrent(BuildContext context) => null;

  Future<void> selectDj(BuildContext context, String id) async {}
}

class AppNgMusicHomeActions extends NgMusicHomeActions {
  const AppNgMusicHomeActions();

  static Future<void> _push(BuildContext context, Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Future<void> openTool(BuildContext context, NgMusicTool tool) async {
    switch (tool) {
      case NgMusicTool.search:
        await _push(
          context,
          ngClassicThemed(
            context,
            const NgLegacy(
              name: 'SearchScreen',
              child: Scaffold(body: SearchScreen()),
            ),
          ),
        );
      case NgMusicTool.speakers:
        await showNgSpeakers(context);
      case NgMusicTool.sharedPlaylists:
        await ngSideDrawer<void>(context, (_) => const MusicSharedPlaylistsScreen());
      case NgMusicTool.smartPlaylists:
        await ngSideDrawer<void>(context, (_) => const MusicSmartPlaylistScreen());
      case NgMusicTool.newStation:
        await showNgStation(context);
      case NgMusicTool.prompt:
        await showNgPrompt(context);
      case NgMusicTool.driving:
        await openMusicDriving(context);
      case NgMusicTool.audio:
        await showNgSound(context);
      case NgMusicTool.history:
        await _push(context, const MusicHistoryScreen());
      case NgMusicTool.reconcile:
        await _push(context, const MusicReconciliationScreen());
      case NgMusicTool.nfc:
        await _readNfc(context);
      case NgMusicTool.library:
        await openLibrary(context, null);
      case NgMusicTool.classic:
        await _push(context, const MusicHomeScreen());
    }
  }

  @override
  Future<void> openLibrary(BuildContext context, String? libraryGlobalKey) => _push(
    context,
    NgLegacy(
      name: 'LibrariesScreen',
      child: Scaffold(body: LibrariesScreen(initialLibraryGlobalKey: libraryGlobalKey)),
    ),
  );

  Future<void> _readNfc(BuildContext context) async {
    const nfc = MusicNfcWriter();
    try {
      final link = await nfc.read(prompt: t.musicTools.nfcRead);
      if (link != null) DeepLinkService.instance.receive(link.toString());
    } catch (_) {
      showNgMusicToast(context, t.musicExperience.error);
    }
  }

  @override
  Widget decorate(BuildContext context, NgMusicCard card, Widget child) {
    final item = card.item;
    if (item == null) return child;
    return MediaContextMenu(
      item: item,
      presenter: (context, _, choices) => showNgMorePanel(
        context,
        title: item.displayTitle,
        info: NgMoreInfo(subtitle: card.subtitle ?? ''),
        choices: choices,
      ),
      child: child,
    );
  }

  @override
  void showMenu(BuildContext focusContext, NgMusicCard card) =>
      focusContext.findAncestorStateOfType<MediaContextMenuState>()?.showContextMenu(focusContext);

  static String djLabel(MusicDjMode mode) => mode == MusicDjMode.off
      ? t.common.off
      : mode == MusicDjMode.friendganger
      ? 'DJ Friendgänger'
      : 'DJ ${mode.name[0].toUpperCase()}${mode.name.substring(1)}';

  @override
  List<(String, String)> djChoices(BuildContext context) => [
    for (final mode in MusicDjMode.values) (mode.name, djLabel(mode)),
  ];

  @override
  String? djCurrent(BuildContext context) => context.read<MusicExperience>().dj.mode.name;

  @override
  Future<void> selectDj(BuildContext context, String id) async {
    final mode = MusicDjMode.values.where((m) => m.name == id).firstOrNull;
    if (mode != null) await context.read<MusicExperience>().dj.select(mode);
  }
}
