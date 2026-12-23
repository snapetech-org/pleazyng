import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/games/romm_open_link_dialog.dart';

void main() {
  testWidgets('keeps the link controller alive through dialog route teardown', (tester) async {
    String? submitted;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  showDialog<String>(
                    context: context,
                    builder: (_) => const RommOpenLinkDialog(),
                  ).then((value) => submitted = value);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'not-a-game-link');
    await tester.tap(find.widgetWithText(FilledButton, 'Open game link'));
    await tester.pumpAndSettle();

    expect(submitted, 'not-a-game-link');
    expect(tester.takeException(), isNull);
  });
}
