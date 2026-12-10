import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../i18n/strings.g.dart';
import '../../navigation/profile_session_screen.dart';
import '../../navigation/navigation_tabs.dart';
import '../../profiles/active_profile_binder.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile.dart';
import '../../profiles/profile_registry.dart';
import '../../profiles/profile_selection_policy.dart';
import '../../services/settings_service.dart';
import '../../utils/platform_detector.dart';
import '../../sources/publication_shelf.dart';
import '../iptv/add_iptv_source_screen.dart';
import '../profile/profile_switch_screen.dart';
import 'podcasts_screen.dart';
import 'sources_screen.dart';

enum IndependentStartGoal { files, music, podcasts, liveTv, games }

/// Each goal uses the same profile/PIN authorization and then opens the actual
/// source/setup screen within that profile's navigator.
Future<bool> openIndependentSession(BuildContext context, IndependentStartGoal goal, {required bool createIfEmpty}) {
  if (goal == IndependentStartGoal.games && !PlatformDetector.supportsGameLibrary()) return Future.value(false);
  return _openLocalSession(context, createIfEmpty: createIfEmpty, goal: goal);
}

/// Standard local profile and binder; owned files need no media-server login.
/// Existing protected profiles always pass through the ordinary PIN picker.
Future<bool> openFileSourcesSession(BuildContext context, {required bool createIfEmpty}) =>
    openIndependentSession(context, IndependentStartGoal.files, createIfEmpty: createIfEmpty);

/// Games can create the same ordinary local profile as owned files. No media
/// server or account is required to reach computer pairing and library setup.
Future<bool> openGamesSession(BuildContext context, {required bool createIfEmpty}) async {
  if (!PlatformDetector.supportsGameLibrary()) return false;
  return openIndependentSession(context, IndependentStartGoal.games, createIfEmpty: createIfEmpty);
}

Future<bool> _openLocalSession(
  BuildContext context, {
  required bool createIfEmpty,
  required IndependentStartGoal goal,
}) async {
  final games = goal == IndependentStartGoal.games;
  final active = context.read<ActiveProfileProvider>(),
      registry = context.read<ProfileRegistry>(),
      binder = context.read<ActiveProfileBinder>();
  await active.reloadFromStorage();
  if (!context.mounted) return false;
  if (active.profiles.isEmpty) {
    if (!createIfEmpty) return false;
    final profile = Profile.local(
      id: const Uuid().v4(),
      displayName: switch (goal) {
        IndependentStartGoal.games => t.games.title,
        IndependentStartGoal.music => t.downloads.music,
        IndependentStartGoal.podcasts => t.podcasts.title,
        IndependentStartGoal.liveTv => t.navigation.liveTv,
        IndependentStartGoal.files => t.fileSources.title,
      },
      createdAt: DateTime.now(),
    );
    await registry.upsert(profile);
    await active.reloadFromStorage();
    if (!await active.activate(profile)) return false;
  }
  if (!context.mounted) return false;
  binder.start();
  final pick =
      active.active == null ||
      active.active!.isPinProtected ||
      active.requiresSelectionOnOpen(SettingsService.instance) ||
      createIfEmpty && active.profiles.length > 1;
  if (pick) {
    final selected = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const ProfileSwitchScreen(requireSelection: true)));
    if (selected != true) return false;
  }
  if (!context.mounted || active.active == null || !await active.awaitBindingSettle()) return false;
  if (!context.mounted) return false;
  if (games) {
    final profileId = active.activeId!;
    await SettingsService.instance.write(SettingsService.showGamesTabForProfile(profileId), true);
    if (!context.mounted || active.activeId != profileId) return false;
  }
  unawaited(
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ProfileSessionScreen(
          initialPromptHandled: true,
          initialSourceLibrary: !games && goal != IndependentStartGoal.liveTv,
          initialTab: games
              ? NavigationTabId.games
              : goal == IndependentStartGoal.liveTv
              ? NavigationTabId.liveTv
              : null,
          initialContent: switch (goal) {
            IndependentStartGoal.podcasts => (_) => const PodcastsScreen(),
            IndependentStartGoal.music => (_) => const SourcesScreen(shelf: PublicationShelf.music),
            IndependentStartGoal.liveTv => (_) => const AddIptvSourceScreen(),
            _ => null,
          },
        ),
      ),
    ),
  );
  return true;
}
