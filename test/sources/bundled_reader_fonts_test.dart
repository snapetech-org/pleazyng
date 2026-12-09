import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plezy/services/bundled_fonts.dart';
import 'package:plezy/sources/comic_document.dart';
import 'package:plezy/sources/publication_archive.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

import '../test_helpers/io_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // Exercise the reader's real loopback font route.
  late Directory temporary;
  late PathProviderPlatform previousProvider;
  late HttpClient client;
  late SourceTransport transport;
  late PublicationServer server;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('reader-packed-fonts-');
    previousProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = FakePathProvider(temporary);
    BundledFonts.resetForTesting();
    client = HttpClient();
    transport = SourceTransport();
    final pages = ComicPageSource(
      document: const ComicDocument([ComicPage('fixture.jpg')]),
      transport: transport,
      resolve: (_) async => ContentLease(Uri.parse('https://example.invalid/unused')),
    );
    server = PublicationServer(await PublicationArchive.stream(pages, temporary), valid: () => true);
    await server.start();
  });

  tearDown(() async {
    client.close(force: true);
    await server.close();
    transport.close();
    BundledFonts.resetForTesting();
    PathProviderPlatform.instance = previousProvider;
    await temporary.delete(recursive: true);
  });

  test('reader GET and HEAD still serve original TTF bytes and metadata', () async {
    const routes = ['reader-ui.ttf', 'reader-hangul.ttf'];
    for (var i = 0; i < routes.length; i++) {
      final font = BundledFonts.assets[i];
      final response = await (await client.getUrl(server.origin.resolve(routes[i]))).close();
      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers.contentType?.mimeType, 'font/ttf');
      expect(response.contentLength, font.length);
      final bytes = await response.fold(BytesBuilder(copy: false), (buffer, chunk) => buffer..add(chunk));
      expect(sha256.convert(bytes.takeBytes()).toString(), font.sha256Digest);
      final head = await (await client.headUrl(server.origin.resolve(routes[i]))).close();
      expect(head.statusCode, HttpStatus.ok);
      expect(head.headers.contentType?.mimeType, 'font/ttf');
      expect(head.contentLength, font.length);
      expect(await head.fold<int>(0, (length, chunk) => length + chunk.length), 0);
    }
  });
}
