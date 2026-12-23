import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../i18n/strings.g.dart';
import '../../../../providers/download_provider.dart';
import '../../../../screens/settings/household_setup_screen.dart';
import '../../../../screens/settings/issue_report_screen.dart';
import '../../../../screens/settings/logs_screen.dart';
import '../../../../services/parental_controls_service.dart';
import '../../../../services/settings_mutation_service.dart';
import '../../../../services/settings_service.dart';
import '../../../../utils/snackbar_helper.dart';
import '../../kit/ng_dialogs.dart';
import '../ng_settings.dart';
import '../ng_settings_rows.dart';

/// Help and diagnostics (set-31).
class NgSetHelp extends StatelessWidget {
  const NgSetHelp({super.key});

  Future<void> _sendLogs(BuildContext context) async {
    final id = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const LogsScreen(returnUploadedLogId: true)));
    if (!context.mounted || id == null) return;
    showSuccessSnackBar(context, '${t.messages.logsUploaded}: $id');
  }

  Future<void> _resetSettings(BuildContext context) async {
    if (ParentalControlsService.isEnabled && !await ParentalControlsService.requestPin(context)) return;
    if (!context.mounted) return;
    final confirmed = await showNgConfirm(
      context,
      title: t.settings.resetSettings,
      body: t.settings.resetSettingsDescription,
      confirmLabel: t.common.reset,
      keepLabel: t.common.cancel,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final previousRootConfiguration = SettingsMutationService.captureRootConfiguration();
    final previousLocaleConfiguration = SettingsMutationService.captureLocaleConfiguration();
    await context.read<DownloadProvider?>()?.resetDownloadLocation();
    await SettingsService.instance.resetAllSettings();
    if (!context.mounted) return;
    var feedbackShown = false;
    final failures = await const SettingsMutationService().applyStoredEffects(
      context,
      previousRootConfiguration: previousRootConfiguration,
      previousLocaleConfiguration: previousLocaleConfiguration,
      beforeRootRebuild: (failures) {
        if (failures.isEmpty) {
          showGlobalSuccessSnackBar(t.settings.resetSettingsSuccess);
        } else {
          showGlobalErrorSnackBar(failures.first.display);
        }
        feedbackShown = true;
      },
    );
    if (!feedbackShown) {
      if (failures.isEmpty) {
        if (context.mounted) showSuccessSnackBar(context, t.settings.resetSettingsSuccess);
      } else if (context.mounted) {
        showErrorSnackBar(context, failures.first.display);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = t.ng.s3.set.help;
    return NgSettingsPage(
      title: h.title,
      children: [
        NgPageRow(label: h.testConnection, caption: h.testConnectionCaption, page: (_) => const HouseholdSetupScreen()),
        NgPageRow(label: h.activityLog, page: (_) => const LogsScreen()),
        NgPageRow(label: h.reportProblem, page: (_) => const IssueReportScreen()),
        NgPageRow(label: h.sendLog, caption: h.sendLogCaption, onPressed: () => unawaited(_sendLogs(context))),
        NgPageRow(
          label: h.resetPleazyng,
          caption: h.resetCaption,
          destructive: true,
          onPressed: () => unawaited(_resetSettings(context)),
        ),
      ],
    );
  }
}
