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
import '../profile/profile_switch_screen.dart';

/// Standard local profile and binder; owned files need no media-server login.
/// Existing protected profiles always pass through the ordinary PIN picker.
Future<bool> openFileSourcesSession(BuildContext context, {required bool createIfEmpty}) =>
    _openLocalSession(context, createIfEmpty: createIfEmpty, games: false);

/// Games can create the same ordinary local profile as owned files. No media
/// server or account is required to reach computer pairing and library setup.
Future<bool> openGamesSession(BuildContext context, {required bool createIfEmpty}) async {
  if (!PlatformDetector.supportsGameLibrary()) return false;
  return _openLocalSession(context, createIfEmpty: createIfEmpty, games: true);
}

Future<bool> _openLocalSession(BuildContext context, {required bool createIfEmpty, required bool games}) async {
  final active = context.read<ActiveProfileProvider>(),
      registry = context.read<ProfileRegistry>(),
      binder = context.read<ActiveProfileBinder>();
  await active.reloadFromStorage();
  if (!context.mounted) return false;
  if (active.profiles.isEmpty) {
    if (!createIfEmpty) return false;
    final profile = Profile.local(
      id: const Uuid().v4(),
      displayName: games ? t.games.title : t.fileSources.title,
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
          initialSourceLibrary: !games,
          initialTab: games ? NavigationTabId.games : null,
        ),
      ),
    ),
  );
  return true;
}
