import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/services/supporter/lifetime_account_client.dart';

void main() {
  test('keeps verified access during an outage, then processes a refund and sign-out', () async {
    var now = DateTime.utc(2026, 11, 30);
    var owned = true;
    var offline = false;
    String? cached;
    final token = List.filled(64, 'a').join();
    final httpClient = MockClient((request) async {
      expect(request.url.host, 'billing.pleazyng.app');
      expect(request.followRedirects, isFalse);
      switch (request.url.pathSegments.last) {
        case 'capabilities':
          return http.Response('{"available":true,"import":true}', 200);
        case 'login':
          expect(request.headers['authorization'], isNull);
          return http.Response(
            jsonEncode({'handle': 'alice', 'accountId': '5a5ed9bb-84fb-4f2a-a321-4b657bf7d02e', 'token': token}),
            200,
          );
        case 'state':
          expect(request.headers['authorization'], 'Bearer $token');
          return offline ? http.Response('', 503) : http.Response(jsonEncode({'owned': owned}), 200);
        case 'logout':
          return http.Response('', 204);
        default:
          fail('Unexpected request');
      }
    });
    final account = LifetimeAccountClient(
      store: 'play',
      client: httpClient,
      read: (_) async => cached,
      write: (_, value) async => cached = value,
      now: () => now,
    );
    addTearDown(account.dispose);
    await account.refresh();
    await account.signIn('alice', 'a long passphrase', create: false);
    expect(account.owned, isTrue);
    expect(jsonDecode(cached!)['token'], token);
    offline = true;
    await expectLater(account.refresh(force: true), throwsA(isA<LifetimeAccountFailure>()));
    expect(account.owned, isTrue);
    now = now.add(const Duration(days: 4));
    expect(account.owned, isFalse);
    offline = false;
    owned = false;
    await account.refresh(force: true);
    expect(jsonDecode(cached!)['ownedUntil'], isNull);
    await account.signOut();
    expect(account.signedIn, isFalse);
    expect(cached, isEmpty);
  });
}
