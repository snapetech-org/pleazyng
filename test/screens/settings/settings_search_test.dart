import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/settings/settings_search_catalog.dart';
import 'package:plezy/screens/settings/settings_search_screen.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/widgets/setting_tile.dart';
import 'package:plezy/widgets/settings_page.dart';
import 'package:plezy/widgets/settings_search.dart';
import 'package:plezy/widgets/settings_section.dart';

import '../../test_helpers/prefs.dart';

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  Widget page() => SettingsPage(
    title: const Text('Preferences'),
    searchable: true,
    advancedChildren: [
      SettingsGroup(
        title: 'Diagnostics',
        children: [
          SettingSwitchTile(
            pref: SettingsService.enableDebugLogging,
            icon: Icons.bug_report,
            title: 'Decoder logs',
            subtitle: 'Troubleshoot video playback',
          ),
        ],
      ),
    ],
    children: [
      SettingsGroup(
        title: 'Common controls',
        children: [
          SettingSwitchTile(pref: SettingsService.hideSpoilers, icon: Icons.visibility, title: 'Hide spoilers'),
        ],
      ),
    ],
  );

  Widget app(Widget home) => MaterialApp(theme: monoTheme(MonoPalette.dark), home: home);

  test('global catalog finds controls across playback, downloads, languages and gaming sources', () {
    Set<SettingsDestination> destinations(String query) =>
        settingsSearchCatalog().where((entry) => entry.matches(query)).map((entry) => entry.destination).toSet();
    expect(destinations('buffer'), contains(SettingsDestination.playback));
    expect(destinations('download'), contains(SettingsDestination.app));
    expect(destinations('language'), contains(SettingsDestination.general));
    for (final provider in ['Steam', 'Sunshine', 'Moonlight', 'RomM']) {
      expect(destinations(provider), contains(SettingsDestination.connectors));
    }
    expect(destinations('no-such-setting-xyz'), isEmpty);
  });

  testWidgets('advanced controls are disclosed without changing preferences', (tester) async {
    await tester.pumpWidget(app(page()));
    await tester.pumpAndSettle();
    expect(find.text('Decoder logs'), findsNothing);
    await tester.tap(find.text(t.settings.advanced));
    await tester.pumpAndSettle();
    expect(find.text('Decoder logs'), findsOneWidget);
    final before = SettingsService.instance.read(SettingsService.enableDebugLogging);
    await tester.tap(find.text('Decoder logs'));
    await tester.pumpAndSettle();
    expect(SettingsService.instance.read(SettingsService.enableDebugLogging), !before);
    await tester.tap(find.text(t.settings.advanced));
    await tester.pumpAndSettle();
    expect(find.text('Decoder logs'), findsNothing);
    expect(SettingsService.instance.read(SettingsService.enableDebugLogging), !before);
  });

  testWidgets('a global search opens matching advanced controls with their real preference binding', (tester) async {
    await tester.pumpWidget(app(SettingsSearchRequest(query: 'decoder', child: page())));
    await tester.pumpAndSettle();
    expect(find.text('Common controls'), findsNothing);
    expect(find.text('Decoder logs'), findsOneWidget);
    final before = SettingsService.instance.read(SettingsService.enableDebugLogging);
    await tester.tap(find.text('Decoder logs'));
    await tester.pumpAndSettle();
    expect(SettingsService.instance.read(SettingsService.enableDebugLogging), !before);
    await tester.enterText(find.byType(TextField), 'no-such-setting-xyz');
    await tester.pumpAndSettle();
    expect(find.text(t.messages.noResultsFound), findsOneWidget);
    await tester.tap(find.byTooltip(t.common.clear));
    await tester.pumpAndSettle();
    expect(find.text('Common controls'), findsOneWidget);
  });

  testWidgets('search results return the selected destination and query for actual navigation', (tester) async {
    SettingsSearchSelection? selection;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => selection = await Navigator.of(
                context,
              ).push<SettingsSearchSelection>(MaterialPageRoute(builder: (_) => const SettingsSearchScreen())),
              child: const Text('Open search'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Steam');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(SettingsDestination.connectors)));
    await tester.pumpAndSettle();
    expect(selection?.entry.destination, SettingsDestination.connectors);
    expect(selection?.query, 'Steam');
  });

  testWidgets('a retained settings page applies updated search requests', (tester) async {
    var query = 'General';
    await tester.pumpWidget(
      app(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                TextButton(onPressed: () => setState(() => query = ''), child: const Text('Clear search request')),
                Expanded(
                  child: SettingsSearchRequest(query: query, child: page()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Common controls'), findsNothing);
    await tester.tap(find.text('Clear search request'));
    await tester.pumpAndSettle();
    expect(find.text('Common controls'), findsOneWidget);
    expect(find.text(t.messages.noResultsFound), findsNothing);
  });

  testWidgets('an exact destination title opens the full settings page', (tester) async {
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final selection = await Navigator.of(context).push<SettingsSearchSelection>(
                  MaterialPageRoute(builder: (_) => const SettingsSearchScreen(initialQuery: 'General')),
                );
                if (!context.mounted || selection == null) return;
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => SettingsSearchRequest(query: selection.query, child: page()),
                  ),
                );
              },
              child: const Text('Open search'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open search'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(SettingsDestination.general)));
    await tester.pumpAndSettle();
    expect(find.text('Common controls'), findsOneWidget);
    expect(find.text(t.messages.noResultsFound), findsNothing);
  });
}
