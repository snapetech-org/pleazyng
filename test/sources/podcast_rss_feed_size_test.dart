import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/sources/adapters/podcast_rss_source.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_transport.dart';

void main() {
  PodcastRssSourceAdapter adapterFor(String body) => PodcastRssSourceAdapter(
    const FileSource(
      id: 'show',
      profileId: 'profile',
      kind: FileSourceKind.podcastRss,
      name: 'Large catalog',
      endpoint: 'https://feed.example',
    ),
    SourceTransport(
      client: MockClient((request) async {
        expect(request.url.toString(), 'https://feed.example/rss');
        return http.Response(body, 200);
      }),
    ),
    () async => {'feedUrl': 'https://feed.example/rss'},
    protect: (value) async => 'fixture:$value',
    reveal: (value) async => value.startsWith('fixture:') ? value.substring(8) : null,
  );

  test('indexes a valid podcast feed larger than the previous 6 MiB limit', () async {
    final description = List.filled(6 * 1024 * 1024 + 1024, 'x').join();
    final body =
        '<rss><channel><title>Large catalog</title><description>$description</description>'
        '<item><guid>episode-1</guid><title>Episode 1</title>'
        '<enclosure url="https://cdn.example/episode-1.mp3" type="audio/mpeg" length="100"/>'
        '</item></channel></rss>';
    final adapter = adapterFor(body);
    addTearDown(adapter.close);

    final page = await adapter.browse(parent: 'podcast:episodes');

    expect(page.entries.single.title, 'Episode 1');
  });

  test('keeps podcast feed parsing bounded at 24 MiB', () async {
    final body = List.filled(24 * 1024 * 1024 + 1, 'x').join();
    final adapter = adapterFor(body);
    addTearDown(adapter.close);

    await expectLater(adapter.browse(parent: 'podcast:episodes'), throwsA(isA<SourceDocumentLimit>()));
  });
}
