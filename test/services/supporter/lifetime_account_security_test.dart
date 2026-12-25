import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:plezy/billing_environment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/services/supporter/lifetime_account_client.dart';

void main() {
  test('account initialization reads the cache for the active billing environment', () async {
    final keys = <String>[];
    final account = LifetimeAccountClient(
      store: 'play',
      client: MockClient((_) async => http.Response('', 503)),
      read: (key) async {
        keys.add(key);
        return null;
      },
      write: (_, _) async {},
    );
    addTearDown(account.dispose);

    await expectLater(account.refresh(), throwsA(isA<LifetimeAccountFailure>()));

    expect(keys, [
      LifetimeAccountClient.cacheKeyForTesting(
        sandbox: billingSandbox,
        nativeCredentialStore: Platform.isWindows || const bool.fromEnvironment('TVOS_BUILD'),
      ),
    ]);
  });

  test('sandbox account cache remains separate on native credential platforms', () {
    expect(
      LifetimeAccountClient.cacheKeyForTesting(sandbox: true, nativeCredentialStore: true),
      'pleazyng-lifetime-account-sandbox-v1',
    );
    expect(
      LifetimeAccountClient.cacheKeyForTesting(sandbox: true, nativeCredentialStore: false),
      'pleazyng-lifetime-account-sandbox-v1',
    );
    expect(
      LifetimeAccountClient.cacheKeyForTesting(sandbox: false, nativeCredentialStore: true),
      'pleazyng-lifetime-account-v1',
    );
    expect(
      LifetimeAccountClient.cacheKeyForTesting(sandbox: false, nativeCredentialStore: false),
      'pleazyng.lifetime.account.v1',
    );
  });

  test('offline grant expires at 30 days across restart and renews only on verification', () async {
    final fixture = await _AccountFixture.create();
    final first = fixture.client();
    await fixture.signIn(first);
    final issued = fixture.now;
    fixture.now = issued.subtract(const Duration(hours: 1));
    expect(first.owned, isFalse);
    fixture.now = issued.add(const Duration(days: 30));
    expect(first.owned, isFalse);
    first.dispose();
    fixture.status['capabilities'] = 503;
    final restored = fixture.client();
    addTearDown(restored.dispose);
    await expectLater(restored.refresh(), throwsA(_unavailable));
    expect(restored.owned, isFalse);
    expect(restored.signedIn, isTrue);
    fixture.status.clear();
    await restored.refresh(force: true);
    expect(restored.owned, isTrue);
  });

  test('signed access tolerates a short outage and ends on verified refund', () async {
    final fixture = await _AccountFixture.create();
    final first = fixture.client();
    await fixture.signIn(first);
    expect(first.owned, isTrue);
    expect(jsonDecode(fixture.cache!)['ownedUntil'], isNull);
    fixture.now = fixture.now.add(const Duration(days: 29));
    fixture.status['capabilities'] = 503;
    first.dispose();

    final restored = fixture.client();
    addTearDown(restored.dispose);
    await expectLater(restored.refresh(), throwsA(_unavailable));
    expect(restored.owned, isTrue);
    expect(restored.signedIn, isTrue);
    fixture.status.clear();
    fixture.available = false;
    await restored.refresh(force: true);
    expect(restored.owned, isTrue, reason: 'disabling a provider is not a verified refund');
    fixture.available = true;
    fixture.status['state'] = 503;
    await expectLater(restored.refresh(force: true), throwsA(_unavailable));
    expect(restored.owned, isTrue);
    fixture.status.clear();
    fixture.owned = false;
    await restored.refresh(force: true);
    expect(restored.owned, isFalse);
    expect(restored.accessConfirmed, isTrue);
    fixture.status['capabilities'] = 503;
    final refunded = fixture.client();
    addTearDown(refunded.dispose);
    await expectLater(refunded.refresh(), throwsA(_unavailable));
    expect(refunded.owned, isFalse);
  });

  test('refuses unsigned downgrade and invalid signatures without discarding prior verified access', () async {
    final fixture = await _AccountFixture.create();
    final account = fixture.client();
    addTearDown(account.dispose);
    await fixture.signIn(account);
    final previous = fixture.cache;
    fixture.signed = false;
    fixture.owned = false;
    await expectLater(account.refresh(force: true), throwsA(_unavailable));
    expect(account.owned, isTrue);
    expect(fixture.cache, previous);
    fixture.signed = true;
    fixture.badSignature = true;
    await expectLater(account.refresh(force: true), throwsA(_unavailable));
    expect(account.owned, isTrue);
    expect(fixture.cache, previous);
  });

  test('a signed grant must match the authenticated account, storefront, installation and response', () async {
    final fixture = await _AccountFixture.create();
    final account = fixture.client();
    addTearDown(account.dispose);
    fixture.status['state'] = 503;
    await fixture.signIn(account);
    expect(account.owned, isFalse);
    expect(account.accessConfirmed, isFalse);
    fixture.status.clear();
    for (final override in [
      {'accountId': 'ca99f42a-95f2-4725-b0f1-19f37a7a0ed0'},
      {'store': 'apple'},
      {'device': List.filled(64, '0').join()},
      {'audience': 'another.product'},
      {'version': 2},
      {'owned': false},
    ]) {
      fixture.payloadOverride = override;
      await expectLater(account.refresh(force: true), throwsA(_unavailable));
      expect(account.owned, isFalse);
    }
    fixture.payloadOverride = {};
    await account.refresh(force: true);
    expect(account.owned, isTrue);
  });

  test('cache tampering and key substitution cannot fall back to a forged unsigned expiry', () async {
    final fixture = await _AccountFixture.create();
    final first = fixture.client();
    await fixture.signIn(first);
    final verified = fixture.cache!;
    first.dispose();
    fixture.status['capabilities'] = 503;
    final foreignPair = await Ed25519().newKeyPair();
    final foreignKey = _encode((await foreignPair.extractPublicKey()).bytes);
    final changes = <void Function(Map<String, dynamic>)>[
      (cache) {
        final grant = cache['offlineGrant'] as Map<String, dynamic>;
        final payload =
            jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(grant['payload'] as String))))
                as Map<String, dynamic>;
        payload['issuedAt'] = (payload['issuedAt'] as int) + 1;
        grant['payload'] = _encode(utf8.encode(jsonEncode(payload)));
      },
      (cache) => cache['device'] = List.filled(64, 'f').join(),
      (cache) => cache['accountId'] = 'ca99f42a-95f2-4725-b0f1-19f37a7a0ed0',
      (cache) => cache['offlinePublicKey'] = foreignKey,
      (cache) => (cache['offlineGrant'] as Map<String, dynamic>)['publicKey'] = foreignKey,
      (cache) => (cache['offlineGrant'] as Map<String, dynamic>)['signature'] = _encode(List.filled(64, 0)),
    ];
    for (final change in changes) {
      final cache = jsonDecode(verified) as Map<String, dynamic>;
      cache['ownedUntil'] = DateTime.utc(2100).toIso8601String();
      change(cache);
      fixture.cache = jsonEncode(cache);
      final restored = fixture.client();
      await expectLater(restored.refresh(), throwsA(_unavailable));
      expect(restored.owned, isFalse);
      restored.dispose();
    }
    fixture.cache = verified;
    final wrongStore = fixture.client(store: 'apple');
    addTearDown(wrongStore.dispose);
    await expectLater(wrongStore.refresh(), throwsA(_unavailable));
    expect(wrongStore.owned, isFalse);
  });

  test(
    'password rotation preserves paid access during provider outage and revokes local access only on success',
    () async {
      final fixture = await _AccountFixture.create();
      final account = fixture.client();
      addTearDown(account.dispose);
      await fixture.signIn(account);
      final before = jsonDecode(fixture.cache!) as Map<String, dynamic>;
      await expectLater(
        account.changePassword('incorrect long passphrase', 'changed long passphrase'),
        throwsA(_invalid),
      );
      expect(account.owned, isTrue);
      expect(account.signedIn, isTrue);
      fixture.status['state'] = 503;
      final code = await account.changePassword(fixture.password, 'changed long passphrase');
      final after = jsonDecode(fixture.cache!) as Map<String, dynamic>;
      expect(code, fixture.recoveryCode);
      expect(after['token'], isNot(before['token']));
      expect(after['device'], before['device']);
      expect(after['offlineGrant'], before['offlineGrant']);
      expect(account.owned, isTrue);
      await account.revokeSessions(fixture.password, all: false);
      expect(account.owned, isTrue);
      fixture.status['revoke-sessions'] = 503;
      await expectLater(account.revokeSessions(fixture.password, all: true), throwsA(_unavailable));
      expect(account.signedIn, isTrue);
      fixture.status.remove('revoke-sessions');
      await account.revokeSessions(fixture.password, all: true);
      expect(account.signedIn, isFalse);
      expect(account.owned, isFalse);
      expect(fixture.cache, 'null');
    },
  );

  test('recovery returns the replacement code even when entitlement verification is temporarily down', () async {
    final fixture = await _AccountFixture.create();
    final account = fixture.client();
    addTearDown(account.dispose);
    fixture.status['state'] = 503;
    await account.refresh();
    final createdCode = await account.signIn('alice', fixture.password, create: true);
    expect(createdCode, fixture.recoveryCode);
    expect(account.signedIn, isTrue);
    expect(account.owned, isFalse);
    await account.signOut();
    final replacement = await account.recover(' Alice ', createdCode!, 'replacement long passphrase');
    expect(replacement, fixture.recoveryCode);
    expect(replacement, isNot(createdCode));
    expect(account.signedIn, isTrue);
    expect(jsonDecode(fixture.cache!).containsKey('recoveryCode'), isFalse);
    await expectLater(account.recover('alice', createdCode, 'another long passphrase'), throwsA(_invalid));
    expect(account.signedIn, isTrue, reason: 'an unauthenticated reset failure cannot revoke a valid session');
  });

  test(
    'an authenticated revoked-session reply clears cached access, while another account never inherits it',
    () async {
      final fixture = await _AccountFixture.create();
      final account = fixture.client();
      addTearDown(account.dispose);
      await fixture.signIn(account);
      fixture.status['recovery-code'] = 401;
      await expectLater(account.replaceRecoveryCode(fixture.password), throwsA(_signedOut));
      expect(account.signedIn, isFalse);
      expect(account.owned, isFalse);
      expect(fixture.cache, 'null');
      fixture.status.clear();
      await fixture.signIn(account);
      fixture.accountId = 'ca99f42a-95f2-4725-b0f1-19f37a7a0ed0';
      fixture.handle = 'another.account';
      fixture.status['state'] = 503;
      await account.signIn(fixture.handle, fixture.password, create: false);
      expect(account.signedIn, isTrue);
      expect(account.owned, isFalse);
      expect(jsonDecode(fixture.cache!).containsKey('offlineGrant'), isFalse);
    },
  );

  test('confirmed refund removes in-memory access even if secure storage cannot be updated', () async {
    final fixture = await _AccountFixture.create();
    final account = fixture.client();
    addTearDown(account.dispose);
    await fixture.signIn(account);
    fixture.failWrite = true;
    fixture.owned = false;
    await expectLater(account.refresh(force: true), throwsException);
    expect(account.owned, isFalse);
  });
}

final _unavailable = isA<LifetimeAccountFailure>().having(
  (error) => error.reason,
  'reason',
  LifetimeAccountError.unavailable,
);
final _invalid = isA<LifetimeAccountFailure>().having((error) => error.reason, 'reason', LifetimeAccountError.invalid);
final _signedOut = isA<LifetimeAccountFailure>().having(
  (error) => error.reason,
  'reason',
  LifetimeAccountError.signedOut,
);

String _encode(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

class _AccountFixture {
  _AccountFixture(this.key);

  static Future<_AccountFixture> create() async => _AccountFixture(await Ed25519().newKeyPair());

  final SimpleKeyPair key;
  DateTime now = DateTime.utc(2026, 12, 1);
  String? cache;
  bool failWrite = false;
  bool owned = true;
  bool available = true;
  bool signed = true;
  bool badSignature = false;
  final status = <String, int>{};
  Map<String, Object> payloadOverride = {};
  String accountId = '5a5ed9bb-84fb-4f2a-a321-4b657bf7d02e';
  String handle = 'alice';
  String password = 'original long passphrase';
  int tokenVersion = 1;

  String get token => tokenVersion.toRadixString(16).padLeft(64, '0');
  String get recoveryCode => 'plr1-${(tokenVersion + 100).toRadixString(16).padLeft(64, '0')}';

  LifetimeAccountClient client({String store = 'play'}) => LifetimeAccountClient(
    store: store,
    client: MockClient(_respond),
    read: (_) async => cache,
    write: (_, value) async {
      if (failWrite) throw Exception('test credential store locked');
      cache = value;
    },
    now: () => now,
  );

  Future<void> signIn(LifetimeAccountClient account) async {
    await account.refresh(force: true);
    await account.signIn(handle, password, create: false);
  }

  Map<String, dynamic> _session({bool recovery = false}) => {
    'handle': handle,
    'accountId': accountId,
    'token': token,
    if (recovery) 'recoveryCode': recoveryCode,
  };

  Future<http.Response> _respond(http.Request request) async {
    expect(request.url.host, 'billing.pleazyng.app');
    expect(request.followRedirects, isFalse);
    final operation = request.url.pathSegments.last;
    if (status[operation] case final code?) return http.Response('', code);
    final body = request.method == 'POST'
        ? jsonDecode(request.body) as Map<String, dynamic>
        : const <String, dynamic>{};
    switch (operation) {
      case 'capabilities':
        return http.Response(
          jsonEncode({'available': available, 'import': true, 'accountSecurity': true, 'durableOffline': true}),
          200,
        );
      case 'register':
      case 'login':
        return http.Response(jsonEncode(_session(recovery: operation == 'register')), 200);
      case 'state':
        expect(request.headers['authorization'], 'Bearer $token');
        final response = <String, dynamic>{'owned': owned};
        if (signed) {
          expect(request.url.queryParameters['offline'], '1');
          final payload = utf8.encode(
            jsonEncode({
              'version': 1,
              'audience': 'pleazyng.account.v1',
              'accountId': accountId,
              'store': request.url.queryParameters['store'],
              'device': request.url.queryParameters['device'],
              'issuedAt': now.millisecondsSinceEpoch ~/ 1000,
              'owned': owned,
              ...payloadOverride,
            }),
          );
          final signature = await Ed25519().sign(payload, keyPair: key);
          response['grant'] = {
            'algorithm': 'Ed25519',
            'payload': _encode(payload),
            'signature': _encode(badSignature ? List.filled(64, 0) : signature.bytes),
            'publicKey': _encode((await key.extractPublicKey()).bytes),
          };
        }
        return http.Response(jsonEncode(response), 200);
      case 'recovery-code':
        if (body['password'] != password) return http.Response('', 400);
        return http.Response(jsonEncode({'recoveryCode': recoveryCode}), 200);
      case 'password':
        if (body['currentPassword'] != password) return http.Response('', 400);
        password = body['password'] as String;
        tokenVersion++;
        return http.Response(jsonEncode(_session(recovery: true)), 200);
      case 'recover':
        if (body['recoveryCode'] != recoveryCode) return http.Response('', 401);
        password = body['password'] as String;
        tokenVersion++;
        return http.Response(jsonEncode(_session(recovery: true)), 200);
      case 'revoke-sessions':
        if (body['password'] != password) return http.Response('', 400);
        return http.Response('', 204);
      case 'logout':
        return http.Response('', 204);
      default:
        fail('Unexpected lifetime request: $operation');
    }
  }
}
