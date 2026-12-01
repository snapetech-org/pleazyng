import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/sources/adapters/opds_source.dart';
import 'package:plezy/sources/publication_shelf.dart';
import 'package:plezy/sources/scanned_publication.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

void main() {
  test('borrowing an issue opens a bounded authenticated loan through its manifest', () async {
    const acquisition = 'http://opds-spec.org/acquisition';
    const source = FileSource(
      profileId: 'active',
      id: 'opds',
      name: 'Library',
      kind: FileSourceKind.opds,
      endpoint: 'https://catalog.example/issues',
    );
    final expiry = DateTime.now().toUtc().add(const Duration(days: 3));
    final magazine = {
      'metadata': {
        'identifier': 'fixture-issue-2026',
        'title': 'November',
        '@type': 'https://schema.org/PublicationIssue',
        'belongsTo': {'series': 'Fixture Weekly'},
      },
      'links': [
        {
          'rel': '$acquisition/borrow',
          'href': '/borrow',
          'type': 'application/opds-publication+json',
          'properties': {
            'availability': {'state': 'available'},
            'indirectAcquisition': [
              {'type': 'application/pdf'},
            ],
          },
        },
      ],
    };
    final loan = {
      'links': [
        {'rel': 'self', 'href': '/loans/issue-2026'},
        {
          'rel': acquisition,
          'href': '/loan.pdf',
          'type': 'application/pdf',
          'properties': {
            'availability': {'state': 'available', 'until': expiry.toIso8601String()},
          },
        },
      ],
    };
    final requests = <String>[];
    final adapter = OpdsSourceAdapter(
      source,
      SourceTransport(
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer patron');
          requests.add(request.url.path);
          final document = switch (request.url.path) {
            '/issues' => {
              'publications': [magazine],
            },
            '/borrow' || '/loans/issue-2026' => loan,
            _ => throw StateError('unexpected acquisition'),
          };
          return http.Response(jsonEncode(document), 200);
        }),
      ),
      () async => const {'token': 'patron'},
    );
    addTearDown(adapter.close);
    final issue = (await adapter.browse()).entries.single;
    expect(PublicationShelf.magazines.includes(issue), isTrue);
    expect(issue.files, isEmpty);
    expect(requests, ['/issues']);

    final borrowed = await adapter.borrowPeriodical(issue);
    final file = borrowed.ebooks.single;
    expect(file.loanUntil, expiry.millisecondsSinceEpoch);
    expect(file.loanExpired, isFalse);
    final restored = PublicationFile.fromJson(file.toJson());
    expect(restored.progressFingerprint, file.progressFingerprint);
    final resolved = await adapter.resolve(restored);
    expect(resolved.uri.path, '/loan.pdf');
    expect(requests, ['/issues', '/issues', '/borrow', '/loans/issue-2026']);
    final expired = PublicationFile.fromJson({...restored.toJson(), 'loanUntil': 1});
    await expectLater(adapter.resolve(expired), throwsA(isA<SourceException>()));
    expect(requests.where((path) => path == '/borrow'), hasLength(1));
  });

  test('Readium loan exports the signed license and rejects expired use', () async {
    const mime = PublicationFile.readiumLicenseMime;
    const source = FileSource(
      profileId: 'active',
      id: 'opds',
      name: 'Library',
      kind: FileSourceKind.opds,
      endpoint: 'https://catalog.example/issues',
    );
    const license = '{"id":"issue","provider":"https://catalog.example","signature":{},"encryption":{}}';
    final expires = DateTime.now().toUtc().add(const Duration(days: 1));
    final adapter = OpdsSourceAdapter(
      source,
      SourceTransport(
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer patron');
          if (request.url.path == '/issue.lcpl') {
            expect(request.headers['accept'], mime);
            return http.Response(license, 200);
          }
          return http.Response(
            jsonEncode({
              'links': [
                {
                  'rel': 'http://opds-spec.org/acquisition',
                  'href': '/issue.lcpl',
                  'type': mime,
                  'properties': {
                    'availability': {'state': 'available', 'until': expires.toIso8601String()},
                  },
                },
              ],
            }),
            200,
          );
        }),
      ),
      () async => const {'token': 'patron'},
    );
    addTearDown(adapter.close);
    final file = PublicationFile(
      id: jsonEncode({'loanManifest': 'https://catalog.example/loans/issue', 'entry': 'issue', 'type': mime}),
      name: 'Issue.lcpl',
      mimeType: mime,
      loanUntil: expires.millisecondsSinceEpoch,
    );
    expect(file.isReadiumLoanLicense, isTrue);
    expect(file.isReadable, isFalse);
    expect(utf8.decode(await adapter.periodicalLicense(file)), license);
    final expired = PublicationFile.fromJson({...file.toJson(), 'loanUntil': 1});
    await expectLater(adapter.periodicalLicense(expired), throwsA(isA<SourceException>()));
  });

  test('printed contents parsing keeps article order and ignores ordinary text', () {
    final leads = scannedArticleLeads('''
Notes from the editor ....... 5
This sentence was printed in 2026.
The city at night · · · 17
Notes from the editor ....... 5
Travel section ....... 0
''');
    expect(leads, [(title: 'Notes from the editor', page: 5), (title: 'The city at night', page: 17)]);
  });
}
