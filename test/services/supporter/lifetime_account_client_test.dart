import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/services/supporter/lifetime_account_client.dart';

void main() {
  test('native tips require the store capability and fail closed when it is withdrawn', () async {
    var response = http.Response('{"available":false,"nativeTips":true}', 200);
    final account = LifetimeAccountClient(
      store: 'play',
      read: (_) async => null,
      write: (_, _) async {},
      client: MockClient((request) async {
        expect(request.url.pathSegments.last, 'capabilities');
        expect(request.url.queryParameters['store'], 'play');
        return response;
      }),
    );
    addTearDown(account.dispose);

    expect(account.nativeTips, isFalse);
    await account.refresh();
    expect(account.nativeTips, isTrue);

    response = http.Response('{}', 404);
    await expectLater(account.refresh(force: true), throwsA(isA<LifetimeAccountFailure>()));
    expect(account.nativeTips, isFalse);
  });

  test('gift pairing uses only the authenticated store and never caches the code', () async {
    final token = List.filled(64, 'a').join();
    final suffix = List.filled(32, 'b').join();
    String? saved;
    var store = 'play';
    final client = LifetimeAccountClient(
      store: 'play',
      read: (_) async => saved,
      write: (_, value) async {
        saved = value;
      },
      client: MockClient((request) async {
        switch (request.url.pathSegments.last) {
          case 'capabilities':
            return http.Response('{"available":true,"giftPairing":true}', 200);
          case 'login':
            return http.Response(
              jsonEncode({'handle': 'alice', 'accountId': '5a5ed9bb-84fb-4f2a-a321-4b657bf7d02e', 'token': token}),
              200,
            );
          case 'state':
            return http.Response('{"owned":false}', 200);
          case 'gift-pair':
            expect(request.headers['authorization'], 'Bearer $token');
            expect(request.method, 'POST');
            return http.Response(jsonEncode({'pair': '$store.$suffix'}), 200);
          default:
            return http.Response('', 404);
        }
      }),
    );
    addTearDown(client.dispose);
    await client.refresh();
    await client.signIn('alice', 'a test only passphrase', create: false);
    expect(await client.giftPair(), 'play.$suffix');
    expect(saved, isNot(contains(suffix)));
    store = 'apple';
    await expectLater(client.giftPair(), throwsA(isA<LifetimeAccountFailure>()));
  });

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
    expect(cached, 'null');
  });

  test('reserves the recipient before purchase and distinguishes pending, fulfilled and revoked', () async {
    const id = '5a5ed9bb-84fb-4f2a-a321-4b657bf7d02e';
    const orderId = 'fa5ed9bb-84fb-4f2a-a321-4b657bf7d02e';
    final token = List.filled(64, 'a').join();
    final buyer = List.filled(64, 'b').join();
    final replies = [
      http.Response('{"pending":true}', 200),
      http.Response('', 204),
      http.Response('{"revoked":true}', 200),
    ];
    final account = LifetimeAccountClient(
      store: 'play',
      client: MockClient((request) async {
        expect(request.url.queryParameters['store'], 'play');
        switch (request.url.pathSegments.last) {
          case 'capabilities':
            return http.Response('{"available":true,"nativeGift":true,"recoverNativeGift":true}', 200);
          case 'login':
            return http.Response(jsonEncode({'handle': 'alice', 'accountId': id, 'token': token}), 200);
          case 'state':
            return http.Response('{"owned":false}', 200);
          case 'gift-order':
            expect(request.headers['authorization'], 'Bearer $token');
            expect(jsonDecode(request.body), {'email': 'parent@example.net', 'confirm': 'parent@example.net'});
            return http.Response(jsonEncode({'order': orderId, 'buyer': buyer}), 200);
          case 'gift-purchase':
            expect(request.headers['authorization'], 'Bearer $token');
            expect(jsonDecode(request.body), {'receipt': 'store-token'});
            return replies.removeAt(0);
          default:
            fail('Unexpected request');
        }
      }),
      read: (_) async => null,
      write: (_, _) async {},
    );
    addTearDown(account.dispose);
    await account.refresh();
    expect(account.nativeGift, isTrue);
    expect(account.recoverNativeGift, isTrue);
    await account.signIn('alice', 'a long passphrase', create: false);
    expect(await account.reserveGift(id, 'parent@example.net', 'parent@example.net'), (
      order: orderId,
      buyer: buyer,
      checkout: null,
    ));
    expect(await account.fulfillGift(id, 'store-token'), LifetimeGiftResult.pending);
    expect(await account.fulfillGift(id, 'store-token'), LifetimeGiftResult.fulfilled);
    expect(await account.fulfillGift(id, 'store-token'), LifetimeGiftResult.revoked);
    expect(account.owned, isFalse);
  });
}
