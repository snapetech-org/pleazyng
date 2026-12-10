import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/lending/overdrive_account.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

const _library = {'id': 'library-one', 'name': 'Library One', 'integration': true, 'brand': 'libby'};
const _relay = 'https://relay.example';
const _key = 'overdrive-account-v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SourceDatabase database;
  late SourceRepository repository;
  setUp(() {
    database = SourceDatabase(NativeDatabase.memory());
    repository = SourceRepository(
      database,
      protect: (value) async => base64Encode(utf8.encode(value)),
      reveal: (value) async => utf8.decode(base64Decode(value)),
    );
  });
  tearDown(() => database.close());

  Map<String, dynamic> grant({String access = 'patron-token', String refresh = 'refresh-token'}) => {
    'library': _library,
    'accessToken': access,
    'refreshToken': refresh,
    'expiresIn': 3600,
  };
  Map<String, dynamic> start({String origin = _relay}) {
    final callback = '$origin/auth/overdrive/callback?state=${'b' * 64}';
    return {
      'session': 'a' * 64,
      'library': _library,
      'expiresIn': 600,
      'url': Uri.https('oauth-patron.overdrive.com', '/device/initiate', {
        'client_id': 'partner-client',
        'website_id': '100300',
        'redirect_url': callback,
        'abandon_url': '$callback&error=access_denied',
        'error_url': '$callback&error=failed',
      }).toString(),
    };
  }

  OverDriveAccount account(
    http.Client client, {
    String profile = 'alice',
    String relay = _relay,
    bool Function()? valid,
  }) {
    final value = OverDriveAccount(
      repository: repository,
      profile: profile,
      relay: relay,
      valid: valid ?? () => true,
      transport: SourceTransport(client: client),
    );
    addTearDown(value.close);
    return value;
  }

  Future<void> saved({DateTime? expiry}) => repository.savePrivatePreference('alice', _key, {
    'relay': _relay,
    'library': _library,
    'accessToken': 'old-access',
    'refreshToken': 'old-refresh',
    'expires': (expiry ?? DateTime.now().subtract(const Duration(hours: 1))).toUtc().toIso8601String(),
  });

  test('hosted sign-in stores scoped credentials and keeps browser and app secrets separate', () async {
    final a = account(
      MockClient((request) async {
        expect(request.url.host, 'relay.example');
        expect(request.url.query, isEmpty);
        expect(request.followRedirects, isFalse);
        if (request.url.path.endsWith('/start')) return http.Response(jsonEncode(start()), 200);
        expect(request.headers['authorization'], 'Bearer ${'a' * 64}');
        return http.Response(jsonEncode(grant()), 200);
      }),
    );
    final pending = await a.begin(OverDriveLibrary.fromJson(_library));
    expect(pending.url.toString(), isNot(contains('a' * 64)));
    await a.finish(pending);
    expect(await a.token(false), 'patron-token');
    final recovered = account(MockClient((_) async => throw StateError('valid cache needs no network')));
    await recovered.restore();
    expect(await recovered.token(false), 'patron-token');
    final anotherProfile = account(MockClient((_) async => http.Response('', 503)), profile: 'bob');
    await anotherProfile.restore();
    expect(anotherProfile.signedIn, isFalse);
    final anotherRelay = account(MockClient((_) async => http.Response('', 503)), relay: 'https://another.example');
    await anotherRelay.restore();
    expect(anotherRelay.signedIn, isFalse);
    await recovered.signOut();
    expect(await repository.privatePreference('alice', _key), isEmpty);
  });

  test('a callback outside the explicitly configured relay is rejected before opening it', () async {
    final a = account(
      MockClient((_) async => http.Response(jsonEncode(start(origin: 'https://foreign.example')), 200)),
    );
    await expectLater(a.begin(OverDriveLibrary.fromJson(_library)), throwsA(isA<SourceException>()));
    expect(a.signedIn, isFalse);
  });

  test('invalid cached library metadata permits a fresh sign-in without deleting the vault record', () async {
    await saved();
    final stored = await repository.privatePreference('alice', _key);
    stored['library'] = {'id': 'broken'};
    await repository.savePrivatePreference('alice', _key, stored);
    final a = account(
      MockClient((request) async {
        if (request.url.path.endsWith('/start')) return http.Response(jsonEncode(start()), 200);
        return http.Response(jsonEncode(grant()), 200);
      }),
    );
    await a.restore();
    expect(a.signedIn, isFalse);
    expect((await repository.privatePreference('alice', _key))['refreshToken'], 'old-refresh');
    await a.finish(await a.begin(OverDriveLibrary.fromJson(_library)));
    expect(a.signedIn, isTrue);
    expect((await repository.privatePreference('alice', _key))['library'], _library);
  });

  test('parallel expired-token requests share one refresh and persist its rotation', () async {
    await saved();
    final response = Completer<http.Response>(), started = Completer<void>();
    var calls = 0;
    final a = account(
      MockClient((request) async {
        calls++;
        expect(jsonDecode(request.body), {'library': 'library-one', 'refreshToken': 'old-refresh'});
        if (!started.isCompleted) started.complete();
        return response.future;
      }),
    );
    await a.restore();
    final first = a.token(false);
    await started.future;
    final second = a.token(false);
    response.complete(http.Response(jsonEncode(grant(access: 'rotated', refresh: 'replacement')), 200));
    expect(await first, 'rotated');
    expect(await second, 'rotated');
    expect(calls, 1);
    expect((await repository.privatePreference('alice', _key))['refreshToken'], 'replacement');
  });

  test('a provider outage preserves the session but verified revocation removes it', () async {
    await saved();
    var status = 503;
    final a = account(MockClient((_) async => http.Response('', status)));
    await a.restore();
    await expectLater(a.token(false), throwsA(isA<SourceException>()));
    expect(a.signedIn, isTrue);
    expect((await repository.privatePreference('alice', _key))['refreshToken'], 'old-refresh');
    status = 401;
    await expectLater(a.token(false), throwsA(isA<SourceException>()));
    expect(a.signedIn, isFalse);
    expect(await repository.privatePreference('alice', _key), isEmpty);
  });

  test('profile teardown blocks a late authorization result from persisting', () async {
    var active = true;
    final response = Completer<http.Response>(), started = Completer<void>();
    final a = account(
      MockClient((request) async {
        if (request.url.path.endsWith('/start')) return http.Response(jsonEncode(start()), 200);
        started.complete();
        return response.future;
      }),
      valid: () => active,
    );
    final pending = await a.begin(OverDriveLibrary.fromJson(_library));
    final finishing = a.finish(pending);
    final rejected = expectLater(
      finishing,
      throwsA(isA<SourceException>().having((e) => e.reason, 'reason', SourceFailure.cancelled)),
    );
    await started.future;
    active = false;
    response.complete(http.Response(jsonEncode(grant()), 200));
    await rejected;
    expect(await repository.privatePreference('alice', _key), isEmpty);
  });

  test('sign-out fences a refresh already in flight', () async {
    await saved();
    final response = Completer<http.Response>(), started = Completer<void>();
    final a = account(
      MockClient((_) async {
        started.complete();
        return response.future;
      }),
    );
    await a.restore();
    final token = a.token(false);
    final rejected = expectLater(
      token,
      throwsA(isA<SourceException>().having((e) => e.reason, 'reason', SourceFailure.cancelled)),
    );
    await started.future;
    await a.signOut();
    response.complete(http.Response(jsonEncode(grant()), 200));
    await rejected;
    expect(await repository.privatePreference('alice', _key), isEmpty);
    expect(a.signedIn, isFalse);
  });

  for (final cancel in [false, true]) {
    test(
      '${cancel ? 'cancelled sign-in' : 'profile teardown'} cannot persist credentials through a delayed vault',
      () async {
        final protecting = Completer<void>(), release = Completer<void>();
        repository = SourceRepository(
          database,
          protect: (value) async {
            protecting.complete();
            await release.future;
            return base64Encode(utf8.encode(value));
          },
          reveal: (value) async => utf8.decode(base64Decode(value)),
        );
        final a = account(
          MockClient((request) async {
            if (request.url.path.endsWith('/start')) return http.Response(jsonEncode(start()), 200);
            if (request.url.path.endsWith('/cancel')) return http.Response('', 204);
            return http.Response(jsonEncode(grant()), 200);
          }),
        );
        final pending = await a.begin(OverDriveLibrary.fromJson(_library));
        final finishing = a.finish(pending);
        final rejected = expectLater(
          finishing,
          throwsA(isA<SourceException>().having((e) => e.reason, 'reason', SourceFailure.cancelled)),
        );
        await protecting.future;
        Future<void>? cancellation;
        if (cancel) {
          cancellation = a.cancel(pending);
        } else {
          a.close();
        }
        release.complete();
        await cancellation;
        await rejected;
        expect(a.signedIn, isFalse);
        expect(await repository.privatePreference('alice', _key), isEmpty);
      },
    );
  }

  test('cancelled and superseded authorizations cannot be accepted or cancel a newer session', () async {
    var results = 0;
    final a = account(
      MockClient((request) async {
        if (request.url.path.endsWith('/start')) return http.Response(jsonEncode(start()), 200);
        if (request.url.path.endsWith('/cancel')) return http.Response('', 204);
        results++;
        return http.Response(jsonEncode(grant()), 200);
      }),
    );
    final cancelled = await a.begin(OverDriveLibrary.fromJson(_library));
    await a.cancel(cancelled);
    await expectLater(a.finish(cancelled), throwsA(isA<SourceException>()));
    final superseded = await a.begin(OverDriveLibrary.fromJson(_library));
    final current = await a.begin(OverDriveLibrary.fromJson(_library));
    await expectLater(a.finish(superseded), throwsA(isA<SourceException>()));
    await a.cancel(superseded);
    await a.finish(current);
    await a.cancel(cancelled);
    await a.cancel(current);
    expect(results, 1);
    expect(await a.token(false), 'patron-token');
    expect((await repository.privatePreference('alice', _key))['accessToken'], 'patron-token');
  });

  test('a replacement sign-in waits for cancelled credential removal', () async {
    final protecting = Completer<void>(), release = Completer<void>();
    var writes = 0, starts = 0, results = 0;
    repository = SourceRepository(
      database,
      protect: (value) async {
        if (++writes == 1) {
          protecting.complete();
          await release.future;
        }
        return base64Encode(utf8.encode(value));
      },
      reveal: (value) async => utf8.decode(base64Decode(value)),
    );
    final a = account(
      MockClient((request) async {
        if (request.url.path.endsWith('/start')) {
          starts++;
          return http.Response(jsonEncode(start()), 200);
        }
        if (request.url.path.endsWith('/cancel')) return http.Response('', 204);
        return http.Response(jsonEncode(grant(access: 'patron-${++results}')), 200);
      }),
    );
    final first = await a.begin(OverDriveLibrary.fromJson(_library));
    final finishing = a.finish(first);
    final rejected = expectLater(finishing, throwsA(isA<SourceException>()));
    await protecting.future;
    final cancellation = a.cancel(first);
    final replacement = a.begin(OverDriveLibrary.fromJson(_library));
    await Future<void>.delayed(Duration.zero);
    expect(starts, 1);
    release.complete();
    await cancellation;
    await rejected;
    await a.finish(await replacement);
    expect(await a.token(false), 'patron-2');
    expect((await repository.privatePreference('alice', _key))['accessToken'], 'patron-2');
  });
}
