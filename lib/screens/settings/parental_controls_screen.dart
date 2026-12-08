import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../models/parental_rating.dart';
import '../../profiles/profile.dart';
import '../../services/parental_controls_service.dart';
import '../../services/settings_mutation_service.dart';
import '../../services/settings_service.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import '../profile/pin_entry_dialog.dart';
import 'settings_utils.dart';

String parentalRatingLimitLabel(ParentalRatingLimit limit) => switch (limit) {
  ParentalRatingLimit.allAges => t.parentalControls.ratingAllAges,
  ParentalRatingLimit.age7 => t.parentalControls.rating7,
  ParentalRatingLimit.age13 => t.parentalControls.rating13,
  ParentalRatingLimit.age16 => t.parentalControls.rating16,
  ParentalRatingLimit.age18 => t.parentalControls.rating18,
};

class ParentalControlsScreen extends StatelessWidget {
  const ParentalControlsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsBuilder(
      prefs: [
        SettingsService.parentalControlsEnabled,
        SettingsService.parentalControlsMaxRating,
        SettingsService.parentalControlsBlockUnrated,
      ],
      builder: (context) {
        final settings = SettingsService.instance;
        final enabled = settings.read(SettingsService.parentalControlsEnabled);
        final limit = settings.read(SettingsService.parentalControlsMaxRating);
        final blockUnrated = settings.read(SettingsService.parentalControlsBlockUnrated);
        return SettingsPage(
          title: Text(t.parentalControls.title),
          children: [
            SettingsGroup(
              children: [
                FocusableSwitchListTile(
                  secondary: const AppIcon(Symbols.family_restroom_rounded, fill: 1),
                  title: Text(t.parentalControls.title),
                  subtitle: SettingsHelpHint(text: t.parentalControls.description),
                  value: enabled,
                  onChanged: (value) => enabled ? _disable(context) : _enable(context),
                ),
              ],
            ),
            if (enabled) ...[
              SettingsGroup(
                title: t.parentalControls.contentLimitTitle,
                children: [
                  FocusableListTile(
                    leading: const AppIcon(Symbols.bolt_rounded, fill: 1),
                    title: Text(t.parentalControls.contentLimitTitle),
                    subtitle: SettingsHelpHint(
                      text: '${parentalRatingLimitLabel(limit)}\n${t.parentalControls.contentLimitDescription}',
                    ),
                    trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                    onTap: () => _selectRatingLimit(context, limit),
                  ),
                  FocusableSwitchListTile(
                    secondary: const AppIcon(Symbols.help_rounded, fill: 1),
                    title: Text(t.parentalControls.blockUnratedTitle),
                    subtitle: SettingsHelpHint(text: t.parentalControls.blockUnratedDescription),
                    value: blockUnrated,
                    onChanged: (value) => _setBlockUnrated(context, value),
                  ),
                ],
              ),
              SettingsGroup(
                title: t.parentalControls.pinTitle,
                children: [
                  FocusableListTile(
                    leading: const AppIcon(Symbols.password_rounded, fill: 1),
                    title: Text(t.parentalControls.changePinTitle),
                    subtitle: SettingsHelpHint(text: t.parentalControls.changePinDescription),
                    trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                    onTap: () => _changePin(context),
                  ),
                  FocusableListTile(
                    leading: const AppIcon(Symbols.lock_rounded, fill: 1),
                    title: Text(t.parentalControls.lockNowTitle),
                    subtitle: SettingsHelpHint(text: t.parentalControls.lockNowDescription),
                    trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                    onTap: () => _lockNow(context),
                  ),
                ],
              ),
              SettingsGroup(
                title: t.parentalControls.whatIsRestrictedTitle,
                children: [
                  _InfoTile(
                    icon: Symbols.movie_rounded,
                    title: t.parentalControls.restrictsRatings(limit: parentalRatingLimitLabel(limit)),
                  ),
                  if (blockUnrated) _InfoTile(icon: Symbols.help_rounded, title: t.parentalControls.restrictsUnrated),
                  _InfoTile(icon: Symbols.live_tv_rounded, title: t.parentalControls.restrictsChannels),
                  _InfoTile(icon: Symbols.timer_rounded, title: t.parentalControls.unlockWindow),
                ],
              ),
            ] else
              SettingsGroup(
                children: [
                  _InfoTile(
                    icon: Symbols.family_restroom_rounded,
                    title: t.parentalControls.disabledTitle,
                    subtitle: t.parentalControls.disabledDescription,
                  ),
                ],
              ),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Future<void> _enable(BuildContext context) async {
    final pin = await captureAndConfirmPin(
      context,
      onMismatch: (ctx) => showErrorSnackBar(ctx, t.profiles.pinsDontMatch),
    );
    if (pin == null || !context.mounted) return;
    final hash = await computePinHash(pin);
    if (!context.mounted) return;
    await const SettingsMutationService().write(context, SettingsService.parentalControlsPinHash, hash);
    if (!context.mounted) return;
    await const SettingsMutationService().write(context, SettingsService.parentalControlsEnabled, true);
    ParentalControlsService.lockNow();
    if (context.mounted) showSuccessSnackBar(context, t.parentalControls.enabledMessage);
  }

  Future<void> _disable(BuildContext context) async {
    if (!await ParentalControlsService.requestPin(context) || !context.mounted) return;
    await const SettingsMutationService().write(context, SettingsService.parentalControlsEnabled, false);
    if (!context.mounted) return;
    await const SettingsMutationService().write(context, SettingsService.parentalControlsPinHash, null);
    ParentalControlsService.lockNow();
    if (context.mounted) showSuccessSnackBar(context, t.parentalControls.disabledMessage);
  }

  Future<void> _selectRatingLimit(BuildContext context, ParentalRatingLimit current) async {
    if (!await ParentalControlsService.requestPin(context) || !context.mounted) return;
    final picked = await showSelectionDialog<ParentalRatingLimit>(
      context: context,
      title: t.parentalControls.contentLimitTitle,
      description: t.parentalControls.contentLimitDescription,
      currentValue: current,
      options: [
        for (final limit in ParentalRatingLimit.values)
          DialogOption(value: limit, title: parentalRatingLimitLabel(limit)),
      ],
    );
    if (picked == null || !context.mounted) return;
    await const SettingsMutationService().write(context, SettingsService.parentalControlsMaxRating, picked.value);
    ParentalControlsService.lockNow();
    if (context.mounted) showSuccessSnackBar(context, t.parentalControls.ratingChangedMessage);
  }

  Future<void> _setBlockUnrated(BuildContext context, bool value) async {
    if (!await ParentalControlsService.requestPin(context) || !context.mounted) return;
    await const SettingsMutationService().write(context, SettingsService.parentalControlsBlockUnrated, value);
    ParentalControlsService.lockNow();
    if (context.mounted) showSuccessSnackBar(context, t.parentalControls.ratingChangedMessage);
  }

  Future<void> _changePin(BuildContext context) async {
    if (!await ParentalControlsService.requestPin(context) || !context.mounted) return;
    final pin = await captureAndConfirmPin(
      context,
      onMismatch: (ctx) => showErrorSnackBar(ctx, t.profiles.pinsDontMatch),
    );
    if (pin == null || !context.mounted) return;
    final hash = await computePinHash(pin);
    if (!context.mounted) return;
    await const SettingsMutationService().write(context, SettingsService.parentalControlsPinHash, hash);
    ParentalControlsService.lockNow();
    if (context.mounted) showSuccessSnackBar(context, t.parentalControls.pinChangedMessage);
  }

  void _lockNow(BuildContext context) {
    ParentalControlsService.lockNow();
    showSuccessSnackBar(context, t.parentalControls.lockedMessage);
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  const _InfoTile({required this.icon, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: AppIcon(icon, fill: 1),
      title: Text(title),
      subtitle: subtitle == null ? null : SettingsHelpHint(text: subtitle!),
    );
  }
}
