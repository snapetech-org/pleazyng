import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/lending/overdrive_circulation.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

const _id = '49aeab0c-f726-441a-b17e-5595780e3f77';
const _otherId = 'e2ff1d9a-477c-4221-8f89-a6b454031cda';
const _patron = 'patron.api.overdrive.com';
const _catalog = 'api.overdrive.com';

http.Response _json(Object value, [int status = 200]) => http.Response(jsonEncode(value), status);

Map<String, Object> _title(String id, String title) => {
  'id': id,
  'title': title,
  'primaryCreator': {'name': 'Test Author'},
  'images': {
    'cover150Wide': {'href': 'https://images.od-cdn.com/cover.jpg'},
  },
  'formats': [
    {
      'id': 'ebook-overdrive',
      'name': 'OverDrive Read',
      'samples': [
        {'url': 'https://samples.overdrive.com/sample'},
      ],
    },
  ],
};

Map<String, Object> _loan({String id = _id, bool expired = false}) => {
  'reserveId': id,
  'expires': DateTime.now().toUtc().add(Duration(days: expired ? -1 : 7)).toIso8601String(),
  'links': {
    'downloadRedirect': {'href': 'https://$_patron/v1/patrons/me/checkouts/$id/formats/downloadRedirect'},
    'metadata': {'href': 'https://$_catalog/v1/collections/library/products/$id/metadata'},
  },
  'actions': {
    'earlyReturn': {'method': 'delete'},
  },
};

Matcher _failure(SourceFailure reason) => isA<SourceException>().having((error) => error.reason, 'reason', reason);

void main() {
  OverDriveCirculation client(Future<http.Response> Function(http.Request) respond, {bool integration = false}) {
    final value = OverDriveCirculation(
      'patron-access',
      integration: integration,
      transport: SourceTransport(client: MockClient(respond)),
    );
    addTearDown(value.close);
    return value;
  }

  test('catalog uses current patron collection and encodes filters without forwarding credentials elsewhere', () async {
    final requests = <http.Request>[];
    final api = client((request) async {
      requests.add(request);
      expect(request.headers['authorization'], 'Bearer patron-access');
      expect(request.followRedirects, isFalse);
      if (request.url.host == _patron) return _json({'collectionToken': 'advantage/with+reserved?characters'});
      expect(request.url.host, _catalog);
      expect(request.url.pathSegments, ['v1', 'collections', 'advantage/with+reserved?characters', 'products']);
      expect(request.url.queryParameters, {
        'q': 'title & author',
        'offset': '25',
        'limit': '25',
        'sort': 'dateAdded:desc',
        'formats': 'ebook-overdrive',
        'availability': 'true',
      });
      return _json({
        'totalItems': 80,
        'products': [
          _title(_id, 'A library title'),
          {'id': '../../not-a-reserve-id', 'title': 'Invalid'},
          _title(_otherId, 'Another title'),
        ],
      });
    });
    final page = await api.search(
      ' title & author ',
      offset: 25,
      sort: 'dateAdded:desc',
      format: 'ebook-overdrive',
      availableOnly: true,
    );
    expect(requests.map((request) => request.url.host), [_patron, _catalog]);
    expect(page.titles.map((title) => title.title), ['A library title', 'Another title']);
    expect(page.titles.first.author, 'Test Author');
    expect(page.titles.first.cover?.host, 'images.od-cdn.com');
    expect(page.titles.first.sample?.host, 'samples.overdrive.com');
    expect(page.offset, 25);
    expect(page.total, 80);
    expect(page.more, isTrue);
  });

  test(
    'integration catalog stays on integration origins and rejects unsupported query options before sending',
    () async {
      final hosts = <String>[];
      final api = client((request) async {
        hosts.add(request.url.host);
        return request.url.path == '/v1/patrons/me'
            ? _json({'collectionToken': 'integration-library'})
            : _json({'products': [], 'totalItems': 0});
      }, integration: true);
      for (final operation in [
        () => api.search('', offset: -1),
        () => api.search('', sort: 'random'),
        () => api.search('', format: 'unsupported'),
      ]) {
        await expectLater(operation(), throwsA(_failure(SourceFailure.invalidData)));
      }
      expect(hosts, isEmpty);
      final page = await api.search('');
      expect(page.more, isFalse);
      expect(hosts, ['integration-patron.api.overdrive.com', 'integration.api.overdrive.com']);
    },
  );

  test('catalog media from foreign hosts is never offered as a cover or sample', () async {
    final title = _title(_id, 'Safe title');
    title['images'] = {
      'cover150Wide': {'href': 'https://overdrive.com.attacker.example/cover'},
    };
    title['formats'] = [
      {
        'id': 'ebook-overdrive',
        'samples': [
          {'url': 'https://user:secret@samples.overdrive.com/sample'},
        ],
      },
    ];
    final api = client(
      (request) async => request.url.host == _patron
          ? _json({'collectionToken': 'library'})
          : _json({
              'products': [title],
              'totalItems': 1,
            }),
    );
    final result = (await api.search('')).titles.single;
    expect(result.title, 'Safe title');
    expect(result.cover, isNull);
    expect(result.sample, isNull);
  });

  test('a 401 refreshes once and retries the same borrow operation with the replacement token', () async {
    final forced = <bool>[];
    final requests = <http.Request>[];
    final api = OverDriveCirculation.authenticated(
      (force) async {
        forced.add(force);
        return force ? 'replacement-access' : 'expired-access';
      },
      transport: SourceTransport(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('', requests.length == 1 ? 401 : 201);
        }),
      ),
    );
    addTearDown(api.close);
    await api.borrow(_id);
    expect(forced, [false, true]);
    expect(requests.map((request) => request.headers['authorization']), [
      'Bearer expired-access',
      'Bearer replacement-access',
    ]);
    expect(requests.map((request) => request.method), ['POST', 'POST']);
    expect(requests.last.body, requests.first.body);
    expect(jsonDecode(requests.last.body), {
      'fields': [
        {'name': 'id', 'value': _id},
      ],
    });
  });

  test('a second 401 terminates the request instead of looping token refresh', () async {
    final forced = <bool>[];
    var requests = 0;
    final api = OverDriveCirculation.authenticated(
      (force) async {
        forced.add(force);
        return force ? 'replacement' : 'original';
      },
      transport: SourceTransport(
        client: MockClient((_) async {
          requests++;
          return http.Response('', 401);
        }),
      ),
    );
    addTearDown(api.close);
    await expectLater(api.checkouts(), throwsA(_failure(SourceFailure.authentication)));
    expect(requests, 2);
    expect(forced, [false, true]);
  });

  test(
    'holds preserve readiness and position when metadata is unavailable and gate removal by provider action',
    () async {
      final requests = <http.Request>[];
      final api = client((request) async {
        requests.add(request);
        if (request.url.host == _catalog) return http.Response('', 503);
        if (request.method == 'DELETE') return http.Response('', 204);
        return _json({
          'holds': [
            {
              'reserveId': _id,
              'holdListPosition': 1,
              'estimatedWaitDays': 2,
              'actions': {
                'checkout': {'method': 'post'},
                'removeHold': {'method': 'delete'},
              },
              'links': {
                'metadata': {'href': 'https://$_catalog/v1/collections/library/products/$_id/metadata'},
              },
            },
            {'reserveId': _otherId, 'actions': {}},
            {'reserveId': 'invalid-reserve-id'},
          ],
        });
      });
      final holds = await api.holds();
      expect(holds, hasLength(2));
      expect(holds.first.ready, isTrue);
      expect(holds.first.position, 1);
      expect(holds.first.waitDays, 2);
      expect(holds.first.metadata, isNull);
      await api.removeHold(holds.first);
      final sent = requests.length;
      await expectLater(api.removeHold(holds.last), throwsA(_failure(SourceFailure.permission)));
      expect(requests, hasLength(sent));
      expect(requests.last.url.path, '/v1/patrons/me/holds/$_id');
    },
  );

  test('hold metadata cannot send a patron token to a foreign origin or a different title', () async {
    var requests = 0;
    final api = client((request) async {
      requests++;
      expect(request.url.host, _patron);
      return _json({
        'holds': [
          {
            'reserveId': _id,
            'links': {
              'metadata': {'href': 'https://foreign.example/v1/collections/x/products/$_id/metadata'},
            },
          },
          {
            'reserveId': _otherId,
            'links': {
              'metadata': {'href': 'https://$_catalog/v1/collections/x/products/$_id/metadata'},
            },
          },
        ],
      });
    });
    expect((await api.holds()).map((hold) => hold.metadata), [null, null]);
    expect(requests, 1);
  });

  test(
    'hold creation declares no-email consent or an explicit notification address and rejects malformed input',
    () async {
      final bodies = <Object?>[];
      final api = client((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/patrons/me/holds');
        bodies.add(jsonDecode(request.body));
        return http.Response('', 201);
      });
      await api.placeHold(_id);
      await api.placeHold(_id, email: 'reader@example.com');
      expect(bodies, [
        {
          'fields': [
            {'name': 'id', 'value': _id},
            {'name': 'ignoreHoldEmail', 'value': 'true'},
          ],
        },
        {
          'fields': [
            {'name': 'id', 'value': _id},
            {'name': 'emailAddress', 'value': 'reader@example.com'},
          ],
        },
      ]);
      await expectLater(
        api.placeHold(_id, email: 'bad\naddress@example.com'),
        throwsA(_failure(SourceFailure.invalidData)),
      );
      await expectLater(api.placeHold('not-an-id'), throwsA(_failure(SourceFailure.invalidData)));
      expect(bodies, hasLength(2));
    },
  );

  test('loan metadata outage keeps fulfillment available but authentication failure stops the operation', () async {
    var status = 503;
    final api = client(
      (request) async => request.url.host == _patron
          ? _json({
              'checkouts': [_loan()],
            })
          : http.Response('', status),
    );
    final loan = (await api.checkouts(metadata: true)).single;
    expect(loan.metadata, isNull);
    expect(loan.returnable, isTrue);
    expect(loan.fulfillment, isNotNull);
    status = 401;
    await expectLater(api.checkouts(metadata: true), throwsA(_failure(SourceFailure.authentication)));
  });

  test('fulfillment is an explicit validated handoff and expired loans never request a download code', () async {
    final requests = <http.Request>[];
    var redirect = 'https://library.overdrive.com/fulfillment/$_id?code=one-time-code';
    final api = client((request) async {
      requests.add(request);
      expect(request.url.host, _patron);
      expect(request.followRedirects, isFalse);
      if (request.url.path.endsWith('/downloadRedirect')) {
        return http.Response('', 302, headers: {'location': redirect});
      }
      return _json({
        'checkouts': [_loan(), _loan(id: _otherId, expired: true)],
      });
    });
    final loans = await api.checkouts();
    expect((await api.fulfill(loans.first)).queryParameters['code'], 'one-time-code');
    expect(requests, hasLength(2));
    redirect = 'https://library.overdrive.com/fulfillment/$_otherId?code=other-title';
    await expectLater(api.fulfill(loans.first), throwsA(_failure(SourceFailure.permission)));
    final sent = requests.length;
    await expectLater(api.fulfill(loans.last), throwsA(_failure(SourceFailure.permission)));
    expect(requests, hasLength(sent));
  });
}
