import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/sources/publication_archive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // These tests exercise the real loopback servers.

  late Directory temporary;
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('reader-residency-security-');
  });
  tearDown(() async {
    await temporary.delete(recursive: true);
  });

  Future<PublicationArchive> archive(Map<String, String> files) async {
    final zip = Archive();
    for (final entry in files.entries) {
      zip.add(ArchiveFile.bytes(entry.key, utf8.encode(entry.value)));
    }
    final file = await File('${temporary.path}/fixture.epub').writeAsBytes(ZipEncoder().encode(zip));
    return PublicationArchive.open(file, temporary);
  }

  test('image residency module keeps capability, Host, Origin and session revocation checks', () async {
    var valid = true;
    final server = PublicationServer(await archive({'META-INF/container.xml': '<container/>'}), valid: () => valid);
    final client = HttpClient();
    try {
      await server.start();
      final module = server.origin.resolve('image-residency.js');
      Future<int> get(Uri url, {String? host, String? origin}) async {
        final request = await client.getUrl(url);
        if (host != null) request.headers.set(HttpHeaders.hostHeader, host);
        if (origin != null) request.headers.set('origin', origin);
        final response = await request.close();
        await response.drain<void>();
        return response.statusCode;
      }

      expect(await get(module), HttpStatus.ok);
      expect(await get(module.replace(path: '/wrong-session/image-residency.js')), HttpStatus.forbidden);
      expect(await get(module, host: 'attacker.invalid'), HttpStatus.forbidden);
      expect(await get(module, origin: 'http://attacker.invalid'), HttpStatus.forbidden);
      expect(await get(server.origin.resolve('not-a-reader-module.js')), HttpStatus.notFound);
      valid = false;
      expect(await get(module), HttpStatus.forbidden);
    } finally {
      client.close(force: true);
      await server.close();
    }
  });

  test(
    'publisher script and image exfiltration remain blocked after repeated image restoration',
    () async {
      // A different loopback origin records actual requests. No external service
      // is contacted, including if a future CSP regression makes the test fail.
      final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final probeRequests = <String>[];
      probe.listen((request) async {
        probeRequests.add(request.uri.path);
        request.response.headers.contentType = ContentType('image', 'svg+xml');
        request.response.write('<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>');
        await request.response.close();
      });
      final target = 'http://127.0.0.1:${probe.port}';
      final payload =
          '''
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:xlink="http://www.w3.org/1999/xlink">
<head><title>Security fixture</title>
<script>parent.publisherScriptRan=true;parent.publication.close();</script>
<style>#sheet-image{background-image:url($target/stylesheet-image);width:20px;height:20px}</style>
</head><body>
<p>Reader image restore security fixture.</p>
<img id="valid-image" src="safe.svg" width="20" height="20"/>
<img id="event-image" src="safe.svg" width="20" height="20" onload="parent.publisherScriptRan=true" onerror="parent.publisherScriptRan=true"/>
<img id="script-image" src="javascript:parent.publisherScriptRan=true" width="20" height="20"/>
<img id="remote-image" src="$target/html-image" width="20" height="20"/>
<picture><source id="picture-source" srcset="$target/picture-image 1x"/><img id="picture-image" src="safe.svg" width="20" height="20"/></picture>
<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20"><image id="svg-image" href="$target/svg-image" xlink:href="$target/xlink-image" width="20" height="20"/></svg>
<div id="inline-image" style="background-image:url($target/inline-image)!important;mask-image:url($target/mask-image);width:20px;height:20px"/>
<div id="sheet-image"/>
</body></html>''';
      late PublicationServer server;
      Object? bridgeFailure;
      try {
        server = PublicationServer(
          await archive({
            'META-INF/container.xml':
                '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0"><rootfiles><rootfile full-path="EPUB/book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
            'EPUB/book.opf':
                '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">security-fixture</dc:identifier><dc:title>Security fixture</dc:title><dc:language>en</dc:language></metadata><manifest><item id="one" href="one.xhtml" media-type="application/xhtml+xml"/><item id="safe" href="safe.svg" media-type="image/svg+xml"/></manifest><spine><itemref idref="one"/></spine></package>',
            'EPUB/one.xhtml': payload,
            'EPUB/safe.svg':
                '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20"><rect width="20" height="20" fill="blue"/></svg>',
          }),
          valid: () => true,
          onEvent: (events) async {
            if (events.first['type'] != 'engineReady') return;
            try {
              await server.execute('open', {
                'title': 'Security fixture',
                'settings': {'fontSize': 20, 'columns': 1},
              });
            } catch (error) {
              bridgeFailure = error;
            }
          },
        );
        final url = (await server.start()).replace(queryParameters: {'external': '1'});
        try {
          final result = await Process.run('node', [
            'test/sources/fixtures/reader_residency_security.cjs',
            url.toString(),
            target,
          ]);
          expect(result.exitCode, 0, reason: '${result.stderr}; bridge: $bridgeFailure');
          expect(probeRequests, isEmpty, reason: 'Publisher image URLs must never reach another origin.');
          final evidence = jsonDecode(result.stdout as String) as Map<String, dynamic>;
          expect(evidence['restores'], 3);
          expect(evidence['cspBlocks'], greaterThan(0));
        } finally {
          await server.close();
        }
      } finally {
        await probe.close(force: true);
      }
    },
    skip: Platform.environment['PLEZY_CHROME_PATH'] == null,
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
