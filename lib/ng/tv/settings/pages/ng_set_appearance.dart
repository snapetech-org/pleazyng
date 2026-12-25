import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../i18n/presentation_formats.dart';
import '../../../../i18n/strings.g.dart';
import '../../../../providers/theme_provider.dart';
import '../../../../screens/settings/appearance_settings_screen.dart';
import '../../../../screens/settings/content_screensaver_libraries_screen.dart';
import '../../../../screens/settings/settings_utils.dart';
import 'ng_set_theme.dart';
import '../../../../services/settings_service.dart';
import 'ng_set_screen_fit.dart';
import '../../../../widgets/settings_builder.dart';
import '../../../core/prefs/ng_prefs.dart';
import '../ng_settings.dart';
import '../ng_settings_rows.dart';

const _screensaverDelays = <int>[1, 5, 10, 15, 30, 60];

String _minutes(int minutes) => '${formatDecimal(minutes, maximumDecimals: 0)} ${t.settings.minutesShort}';

String _screensaverValue() {
  final a = t.ng.s3.set.appearance;
  final svc = SettingsService.instance;
  if (!svc.read(SettingsService.contentScreensaverEnabled)) return a.screensaverOff;
  return '${a.screensaverArtworkAfter} ${_minutes(svc.read(SettingsService.contentScreensaverDelayMinutes))}';
}

/// Appearance (set-10).
class NgSetAppearance extends StatelessWidget {
  const NgSetAppearance({super.key});

  @override
  Widget build(BuildContext context) {
    final a = t.ng.s3.set.appearance;
    final theme = context.watch<ThemeProvider>();
    return NgSettingsPage(
      title: a.title,
      children: [
        NgPrefSwitch(pref: NgPrefs.titleLogosPref, label: a.titleLogos),
        NgPrefSwitch(pref: NgPrefs.qualityBadgesPref, label: a.qualityBadges),
        NgPrefSwitch(pref: SettingsService.showUnwatchedCount, label: ngSentenceCase(t.settings.showUnwatchedCount)),
        NgPrefChoice<int>(
          pref: SettingsService.libraryDensity,
          label: a.posterSize,
          options: [
            (1, t.settings.compact),
            (2, a.posterSizeFairlyCompact),
            (3, a.posterSizeBalanced),
            (4, a.posterSizeFairlyComfortable),
            (5, t.settings.comfortable),
          ],
        ),
        NgPrefChoice<int>(
          pref: SettingsService.ngDisplayScale,
          label: t.settings.displayScale,
          options: [
            for (final percent in SettingsService.ngDisplayScaleOptions) (percent, formatPercent(percent / 100)),
          ],
        ),
        NgPageRow(label: a.theme, value: themeModeLabel(theme.themeMode), page: (_) => const NgSetTheme()),
        SettingsBuilder(
          prefs: const [SettingsService.contentScreensaverEnabled, SettingsService.contentScreensaverDelayMinutes],
          builder: (_) =>
              NgPageRow(label: a.screensaver, value: _screensaverValue(), page: (_) => const NgSetScreensaver()),
        ),
        NgPageRow(label: a.fitPicture, onPressed: () => unawaited(showNgScreenFit(context)), chevron: true),
        NgPrefSwitch(pref: NgPrefs.reduceTransparencyPref, label: a.reduceTransparency),
        NgPageRow(label: a.advanced, page: (_) => const AppearanceSettingsScreen()),
      ],
    );
  }
}

/// Appearance › Screensaver: Keith's three content screensaver settings.
class NgSetScreensaver extends StatelessWidget {
  const NgSetScreensaver({super.key});

  @override
  Widget build(BuildContext context) => SettingsBuilder(
    prefs: const [SettingsService.contentScreensaverLibraryKeys],
    builder: (context) {
      final c = t.ng.s3.set.screensaver;
      final s = t.settings;
      final libraries = SettingsService.instance.read(SettingsService.contentScreensaverLibraryKeys);
      return NgSettingsPage(
        title: t.ng.s3.set.appearance.screensaver,
        children: [
          NgPrefSwitch(pref: SettingsService.contentScreensaverEnabled, label: c.showArtwork),
          NgPrefChoice<int>(
            pref: SettingsService.contentScreensaverDelayMinutes,
            label: c.startAfter,
            options: [for (final minutes in _screensaverDelays) (minutes, _minutes(minutes))],
          ),
          NgPageRow(
            label: c.libraries,
            value: libraries.isEmpty
                ? s.contentScreensaverAllLibraries
                : libraries.contains('__none__')
                ? s.contentScreensaverNoLibraries
                : s.contentScreensaverSelectedLibraries(count: formatCount(libraries.length)),
            page: (_) => const ContentScreensaverLibrariesScreen(),
          ),
        ],
      );
    },
  );
}
