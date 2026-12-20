import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/iptv/iptv_channels_settings_screen.dart';

void main() {
  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));

  testWidgets('requires a nonblank channel group name before saving', (tester) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<String>(
                  context: context,
                  builder: (_) => const IptvLineupGroupNameDialog(initialValue: ''),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    var save = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(save.onPressed, isNull);

    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.pump();
    save = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(save.onPressed, isNull);

    await tester.enterText(find.byType(TextFormField), 'Sports');
    await tester.pump();
    save = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(save.onPressed, isNotNull);

    await tester.tap(find.text(t.common.save));
    await tester.pumpAndSettle();
    expect(result, 'Sports');
  });
}
