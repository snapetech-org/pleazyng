import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../i18n/strings.g.dart';
import '../../../../navigation/navigation_tabs.dart';
import '../../../../profiles/active_profile_provider.dart';
import '../../../../providers/hidden_libraries_provider.dart';
import '../../../../providers/libraries_provider.dart';
import '../../games/ng_game_settings_row.dart';
import '../../../../screens/settings/cloud_settings_backup_dialog.dart';
import 'ng_set_external_player.dart';
import '../../../../screens/settings/legacy_link_converter_screen.dart';
import '../../../../screens/settings/mpv_config_screen.dart';
import '../../../../screens/settings/settings_utils.dart' show guardSettingsOperation;
import '../../../../services/home_layout_sync_service.dart';
import '../../../../services/settings_export_service.dart';
import '../../../../services/settings_mutation_service.dart';
import '../../../../services/settings_service.dart';
import '../../../../services/update_service.dart';
import '../../../../utils/apple_store_profile.dart';
import '../../../../utils/dialogs.dart';
import '../../../../utils/platform_detector.dart';
import '../../../../utils/snackbar_helper.dart';
import '../../../../utils/update_dialog.dart';
import '../../../../widgets/settings_builder.dart';
import '../../kit/ng_dialogs.dart';
import '../../kit/ng_rows.dart';
import '../ng_settings.dart';
import '../ng_settings_rows.dart';

/// System (set-28).
class NgSetSystem extends StatelessWidget {
  const NgSetSystem({super.key});

  String _externalPlayerValue() {
    final svc = SettingsService.instance;
    if (!svc.read(SettingsService.useExternalPlayer)) return t.ng.s3.set.off;
    final player = svc.read(SettingsService.selectedExternalPlayer);
    return player.id == 'system_default' ? t.externalPlayer.systemDefault : player.name;
  }

  Future<void> _clearImageCache(BuildContext context) async {
    final confirmed = await showNgConfirm(
      context,
      title: t.settings.clearImageCache,
      body: t.settings.clearImageCacheDescription,
      confirmLabel: t.common.clear,
      keepLabel: t.common.cancel,
    );
    if (!confirmed || !context.mounted) return;
    await SettingsService.instance.clearImageCache();
    if (context.mounted) showSuccessSnackBar(context, t.settings.clearImageCacheSuccess);
  }

  @override
  Widget build(BuildContext context) {
    final s = t.ng.s3.set.system;
    final allowGames = !appleStoreRestricted && PlatformDetector.supportsGameLibrary();
    return SettingsBuilder(
      prefs: [
        SettingsService.autoCheckUpdatesOnStartup,
        SettingsService.useExternalPlayer,
        SettingsService.selectedExternalPlayer,
        SettingsService.homeLayoutSyncEnabled,
      ],
      builder: (context) => NgSettingsPage(
        title: s.title,
        children: [
          NgPrefChoice<NavigationTabId>(
            pref: SettingsService.startupSection,
            label: s.opensOn,
            options: [
              for (final id in startupSectionTabs)
                if (id != NavigationTabId.games || allowGames)
                  (id, allNavigationTabs.firstWhere((tab) => tab.id == id).getLabel()),
            ],
          ),
          // A build without the update check has nothing to show here: no dead "Updates" row that reads as a heading.
          if (UpdateService.isUpdateCheckAvailable)
            NgPageRow(
              label: t.settings.updates,
              value: SettingsService.instance.read(SettingsService.autoCheckUpdatesOnStartup)
                  ? t.ng.s3.set.on
                  : t.ng.s3.set.off,
              page: (_) => const _UpdatesPage(),
            ),
          NgPageRow(label: s.backupRestore, page: (_) => const _BackupPage()),
          NgPageRow(label: s.savedArtwork, onPressed: () => unawaited(_clearImageCache(context))),
          NgPageRow(label: s.otherPlayers, value: _externalPlayerValue(), page: (_) => const NgSetExternalPlayer()),
          NgPageRow(label: s.playerOptionsMpv, page: (_) => const MpvConfigScreen()),
          if (allowGames) const NgGameSettingsRow(),
          NgPageRow(label: s.turnOldLink, page: (_) => const LegacyLinkConverterScreen()),
          NgSwitchRow(
            label: s.sameSettingsOtherDevices,
            value: SettingsService.instance.read(SettingsService.homeLayoutSyncEnabled),
            onChanged: (value) => unawaited(HomeLayoutSyncService.instance.setEnabled(value)),
          ),
        ],
      ),
    );
  }
}

class _UpdatesPage extends StatefulWidget {
  const _UpdatesPage();

  @override
  State<_UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<_UpdatesPage> {
  bool _checking = false;

  Future<void> _checkForUpdates() async {
    if (_checking) return;
    if (UpdateService.useNativeUpdater) {
      await UpdateService.checkForUpdatesNative(inBackground: false);
      return;
    }
    setState(() => _checking = true);
    try {
      final info = await UpdateService.checkForUpdates();
      if (!mounted) return;
      setState(() => _checking = false);
      if (info != null && info['hasUpdate'] == true) {
        await showUpdateAvailableDialog(context, info, title: t.settings.updateAvailable, dismissLabel: t.common.close);
      } else {
        showAppSnackBar(context, t.update.latestVersion);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _checking = false);
      showErrorSnackBar(context, t.update.checkFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return NgSettingsPage(
      title: t.settings.updates,
      children: [
        NgPageRow(
          label: t.settings.checkForUpdates,
          enabled: !_checking,
          onPressed: _checking ? null : () => unawaited(_checkForUpdates()),
        ),
        NgPrefSwitch(pref: SettingsService.autoCheckUpdatesOnStartup, label: t.settings.autoCheckUpdatesOnStartup),
      ],
    );
  }
}

class _BackupPage extends StatelessWidget {
  const _BackupPage();

  void _showFeedback(BuildContext context, List<SettingsEffectFailure> failures, String successMessage) {
    if (failures.isEmpty) {
      if (context.mounted) {
        showSuccessSnackBar(context, successMessage);
      } else {
        showGlobalSuccessSnackBar(successMessage);
      }
    } else if (context.mounted) {
      showErrorSnackBar(context, failures.first.display);
    } else {
      showGlobalErrorSnackBar(failures.first.display);
    }
  }

  Future<void> _exportSettings(BuildContext context) async {
    await guardSettingsOperation<void, SettingsExportException>(
      context,
      operation: 'Settings export',
      body: () async {
        final path = await SettingsExportService.exportToFile();
        if (!context.mounted || path == null) return;
        showSuccessSnackBar(context, t.settings.exportSettingsSuccess);
      },
    );
  }

  Future<void> _importSettings(BuildContext context) async {
    final profile = context.read<ActiveProfileProvider>();
    final ownerId = profile.activeId;
    final generation = profile.identityMutationGeneration;
    bool isCurrent() =>
        context.mounted && profile.activeId == ownerId && profile.identityMutationGeneration == generation;

    final confirmed = await showNgConfirm(
      context,
      title: t.settings.importSettings,
      body: t.settings.importSettingsConfirm,
      confirmLabel: t.settings.importSettings,
      keepLabel: t.common.cancel,
    );
    if (!confirmed || !isCurrent()) return;

    await guardSettingsOperation<void, SettingsExportException>(
      // ignore: use_build_context_synchronously
      context,
      operation: 'Settings import',
      body: () async {
        try {
          final previousRootConfiguration = SettingsMutationService.captureRootConfiguration();
          final previousLocaleConfiguration = SettingsMutationService.captureLocaleConfiguration();
          final result = await SettingsExportService.importFromFile(
            isCurrentSession: (id) => id == ownerId && isCurrent(),
          );
          if (!context.mounted || !isCurrent() || result == null) return;
          if (result.keysImported == 0) {
            showAppSnackBar(context, result.summary);
            return;
          }
          final hiddenLibraries = context.read<HiddenLibrariesProvider>();
          final libraries = context.read<LibrariesProvider>();
          SettingsService.instance.refreshListenables();
          await hiddenLibraries.refresh();
          if (!context.mounted || !isCurrent()) return;
          unawaited(libraries.refresh());
          var feedbackShown = false;
          final failures = await const SettingsMutationService().applyStoredEffects(
            context,
            previousRootConfiguration: previousRootConfiguration,
            previousLocaleConfiguration: previousLocaleConfiguration,
            beforeRootRebuild: (failures) {
              if (failures.isEmpty) {
                showGlobalSuccessSnackBar(result.summary);
              } else {
                showGlobalErrorSnackBar(failures.first.display);
              }
              feedbackShown = true;
            },
          );
          if (!feedbackShown && context.mounted) _showFeedback(context, failures, result.summary);
        } on NoUserSignedInException {
          if (context.mounted) showErrorSnackBar(context, t.settings.importSettingsNoUser);
        } on InvalidExportFileException {
          if (context.mounted) showErrorSnackBar(context, t.settings.importSettingsInvalidFile);
        }
      },
    );
  }

  void _showCloudBackup(BuildContext context) {
    List<Object?>? previousRootConfiguration;
    List<Object?>? previousLocaleConfiguration;
    unawaited(
      showScopedDialog<void>(
        context: context,
        builder: (_) => CloudSettingsBackupDialog(
          beforeRestore: () {
            previousRootConfiguration = SettingsMutationService.captureRootConfiguration();
            previousLocaleConfiguration = SettingsMutationService.captureLocaleConfiguration();
          },
          afterRestore: (result) async {
            if (!context.mounted) return;
            SettingsService.instance.refreshListenables();
            await context.read<HiddenLibrariesProvider>().refresh();
            if (!context.mounted) return;
            unawaited(context.read<LibrariesProvider>().refresh());
            var feedbackShown = false;
            final failures = await const SettingsMutationService().applyStoredEffects(
              context,
              previousRootConfiguration: previousRootConfiguration ?? const [],
              previousLocaleConfiguration: previousLocaleConfiguration ?? const [],
              beforeRootRebuild: (failures) {
                if (failures.isEmpty) {
                  showGlobalSuccessSnackBar(result.summary);
                } else {
                  showGlobalErrorSnackBar(failures.first.display);
                }
                feedbackShown = true;
              },
            );
            if (failures.isNotEmpty && !feedbackShown && context.mounted) {
              _showFeedback(context, failures, result.summary);
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return NgSettingsPage(
      title: t.ng.s3.set.system.backupRestore,
      children: [
        if (!PlatformDetector.isTV() || PlatformDetector.isDesktopOS()) ...[
          NgPageRow(label: t.settings.exportSettings, onPressed: () => unawaited(_exportSettings(context))),
          NgPageRow(label: t.settings.importSettings, onPressed: () => unawaited(_importSettings(context))),
        ],
        NgPageRow(label: t.settings.cloudBackup, chevron: true, onPressed: () => _showCloudBackup(context)),
      ],
    );
  }
}
