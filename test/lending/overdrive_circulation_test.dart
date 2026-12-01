import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/lending/overdrive_circulation.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

void main() {
  test('OverDrive circulation keeps the patron token on its API origin', () async {
    const id = '49aeab0c-f726-441a-b17e-5595780e3f77';
    const base = '/v1/patrons/me/checkouts';
    const host = 'patron.api.overdrive.com';
    final requests = <String>[];
    var redirect = 'https://library.overdrive.com/fulfillment/$id?code=provider-code';
    final client = OverDriveCirculation(
      'patron-access',
      transport: SourceTransport(
        client: MockClient((request) async {
          expect(request.url.host, host);
          expect(request.headers['authorization'], 'Bearer patron-access');
          expect(request.followRedirects, isFalse);
          requests.add('${request.method} ${request.url.path}');
          return switch (request.method) {
            'POST' => () {
              expect(jsonDecode(request.body), {
                'fields': [
                  {'name': 'id', 'value': id},
                ],
              });
              return http.Response('', 201);
            }(),
            'DELETE' => http.Response('', 204),
            _ when request.url.path.endsWith('/downloadRedirect') => http.Response(
              '',
              302,
              headers: {'location': redirect},
            ),
            _ => http.Response(
              jsonEncode({
                'checkouts': [
                  {
                    'reserveId': id,
                    'expires': DateTime.now().toUtc().add(const Duration(days: 7)).toIso8601String(),
                    'links': {
                      'downloadRedirect': {'href': 'https://$host$base/$id/formats/downloadRedirect'},
                    },
                    'actions': {
                      'earlyReturn': {'method': 'delete'},
                    },
                  },
                ],
              }),
              200,
            ),
          };
        }),
      ),
    );
    addTearDown(client.close);
    await client.borrow(id);
    final loan = (await client.checkouts()).single;
    expect((await client.fulfill(loan)).host, 'library.overdrive.com');
    redirect = 'https://not-overdrive.example/fulfillment/$id?code=unexpected';
    await expectLater(client.fulfill(loan), throwsA(isA<SourceException>()));
    await client.returnLoan(loan);
    expect(requests, [
      'POST $base',
      'GET $base',
      'GET $base/$id/formats/downloadRedirect',
      'GET $base/$id/formats/downloadRedirect',
      'DELETE $base/$id',
    ]);
  });
}
