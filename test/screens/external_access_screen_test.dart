import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/profiles/active_profile_provider.dart';
import 'package:plezy/screens/external_access_screen.dart';
import 'package:plezy/services/external_access_directory.dart';
import 'package:plezy/theme/mono_theme.dart';

import '../test_helpers/prefs.dart';

class _Profile extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String get activeId => 'qa-profile';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Profile profile;

  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));
  setUp(() {
    resetSharedPreferencesForTest();
    profile = _Profile();
  });
  tearDown(() => profile.dispose());

  testWidgets('canceling a destination plan label leaves the links page usable', (tester) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<ActiveProfileProvider>.value(
          value: profile,
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark),
            home: const ExternalAccessScreen(
              title: 'Pride and Prejudice',
              creator: 'Jane Austen',
              categories: [ExternalAccessCategory.books],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AbeBooks'), findsOneWidget);
    await tester.tap(find.byTooltip(t.services.setPlanLabel).first);
    await tester.pumpAndSettle();
    expect(find.text(t.services.planLabel), findsOneWidget);

    await tester.tap(find.text(t.common.cancel));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip(t.games.favorite).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('saving a destination plan label updates its row and reopens it', (tester) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<ActiveProfileProvider>.value(
          value: profile,
          child: MaterialApp(
            theme: monoTheme(MonoPalette.dark),
            home: const ExternalAccessScreen(
              title: 'Pride and Prejudice',
              creator: 'Jane Austen',
              categories: [ExternalAccessCategory.books],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(t.services.setPlanLabel).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Premium');
    await tester.tap(find.text(t.common.save));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plan: Premium'), findsOneWidget);

    await tester.tap(find.byTooltip(t.services.setPlanLabel).first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField).last).controller?.text, 'Premium');
    await tester.tap(find.text(t.common.cancel));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
