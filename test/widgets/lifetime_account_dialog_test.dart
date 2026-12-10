import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/services/supporter/lifetime_account_client.dart';
import 'package:plezy/services/supporter/supporter_mode.dart';
import 'package:plezy/services/supporter/supporter_service.dart';
import 'package:plezy/widgets/lifetime_account_button.dart';

void main() {
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  testWidgets('registration checks confirmation and shows the recovery code even during a store outage', (
    tester,
  ) async {
    var registrations = 0;
    final code = 'plr1-${List.filled(64, 'b').join()}';
    final account = LifetimeAccountClient(
      store: 'play',
      client: MockClient((request) async {
        switch (request.url.pathSegments.last) {
          case 'capabilities':
            return http.Response('{"available":true,"accountSecurity":true,"durableOffline":true}', 200);
          case 'register':
            registrations++;
            return http.Response(jsonEncode(_session(code: code)), 200);
          case 'state':
            return http.Response('', 503);
          default:
            fail('Unexpected request: ${request.url.path}');
        }
      }),
      read: (_) async => null,
      write: (_, _) async {},
    );
    await account.refresh();
    await _open(tester, account);
    await tester.tap(find.text(t.appAccess.accountCreate));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'alice');
    await tester.enterText(find.byType(TextField).at(1), 'original long passphrase');
    await tester.enterText(find.byType(TextField).at(2), 'different long passphrase');
    await tester.ensureVisible(find.text(t.appAccess.accountCreate));
    await tester.tap(find.text(t.appAccess.accountCreate));
    await tester.pumpAndSettle();
    expect(registrations, 0);
    expect(find.text(t.appAccess.accountPasswordMismatch), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(2), 'original long passphrase');
    await tester.ensureVisible(find.text(t.appAccess.accountCreate));
    await tester.tap(find.text(t.appAccess.accountCreate));
    await tester.pumpAndSettle();
    expect(registrations, 1);
    expect(find.text(t.appAccess.accountRecoverySaveTitle), findsOneWidget);
    expect(find.text(code), findsOneWidget);
    await tester.ensureVisible(find.text(t.appAccess.accountRecoverySaved));
    await tester.tap(find.text(t.appAccess.accountRecoverySaved));
    await tester.pumpAndSettle();
    expect(account.signedIn, isTrue);
    expect(find.text(t.appAccess.accountAccessPending), findsOneWidget);
    expect(find.text(t.appAccess.accountNoUnlock), findsNothing);
  });

  testWidgets('forgotten-passphrase flow uses a recovery code and keeps it out of the session cache', (tester) async {
    final originalCode = 'plr1-${List.filled(64, 'b').join()}';
    final replacementCode = 'plr1-${List.filled(64, 'c').join()}';
    String? cache;
    var recovered = false;
    final account = LifetimeAccountClient(
      store: 'play',
      client: MockClient((request) async {
        switch (request.url.pathSegments.last) {
          case 'capabilities':
            return http.Response('{"available":true,"accountSecurity":true}', 200);
          case 'recover':
            expect(jsonDecode(request.body), {
              'handle': 'alice',
              'recoveryCode': originalCode,
              'password': 'replacement long passphrase',
            });
            recovered = true;
            return http.Response(jsonEncode(_session(code: replacementCode)), 200);
          case 'state':
            return http.Response('{"owned":false}', 200);
          default:
            fail('Unexpected request: ${request.url.path}');
        }
      }),
      read: (_) async => cache,
      write: (_, value) async => cache = value,
    );
    await account.refresh();
    await _open(tester, account);
    await tester.tap(find.text(t.appAccess.accountRecover));
    await tester.pumpAndSettle();
    expect(find.text(t.appAccess.accountRecoveryHelp), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'alice');
    await tester.enterText(find.byType(TextField).at(1), originalCode);
    await tester.enterText(find.byType(TextField).at(2), 'replacement long passphrase');
    await tester.enterText(find.byType(TextField).at(3), 'replacement long passphrase');
    await tester.ensureVisible(find.text(t.appAccess.accountRecoveryTitle));
    await tester.tap(find.text(t.appAccess.accountRecoveryTitle));
    await tester.pumpAndSettle();
    expect(recovered, isTrue);
    expect(find.text(replacementCode), findsOneWidget);
    expect(cache, isNot(contains(originalCode)));
    expect(cache, isNot(contains(replacementCode)));
  });
}

Map<String, String> _session({required String code}) => {
  'handle': 'alice',
  'accountId': '5a5ed9bb-84fb-4f2a-a321-4b657bf7d02e',
  'token': List.filled(64, 'a').join(),
  'recoveryCode': code,
};

Future<void> _open(WidgetTester tester, LifetimeAccountClient account) async {
  final service = SupporterService.forTesting(
    availability: SupporterAvailability.purchasable,
    lifetimeAccount: account,
  );
  addTearDown(service.dispose);
  await tester.pumpWidget(
    TranslationProvider(
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showLifetimeAccountDialog(context, service),
              child: const Text('Open account'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open account'));
  await tester.pumpAndSettle();
}
