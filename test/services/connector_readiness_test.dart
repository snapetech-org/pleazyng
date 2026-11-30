import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/services/external_access_directory.dart';
import 'package:plezy/services/plezy_server.dart';
import 'package:plezy/services/watchmode_availability_client.dart';

ExternalAccessDestination destination(String id) => ExternalAccessDirectory.all.singleWhere((row) => row.id == id);

void main() {
  test('regional links and card counts use the same provider filter', () {
    List<String> ids(ExternalAccessCategory category, String region) =>
        ExternalAccessDirectory.forCategory(category, region: region).map((row) => row.id).toList();

    expect(ids(ExternalAccessCategory.video, 'CA'), contains('sportsnet-plus'));
    expect(ids(ExternalAccessCategory.video, 'CA'), isNot(contains('peacock')));
    expect(ids(ExternalAccessCategory.video, 'GB'), contains('channel-4'));
    expect(ids(ExternalAccessCategory.video, 'AU'), contains('stan'));
    expect(ids(ExternalAccessCategory.rentals, 'US'), contains('fandango-at-home'));
    expect(ids(ExternalAccessCategory.rentals, 'CA'), isNot(contains('fandango-at-home')));
    expect(ExternalAccessDirectory.profileRegion('gb', locale: 'CA'), 'GB');
    expect(ExternalAccessDirectory.profileRegion(null, locale: 'AU'), 'AU');
  });

  test('storefront directory opens browse pages without a title and uses verified search routes', () {
    expect(destination('cineplex-store').searchUri('The Matrix').toString(), 'https://www.cosmogo.com/');
    expect(destination('fubo').searchUri('The Matrix').path, '/welcome');
    expect(destination('renta-comics').searchUri('').path, '/');
    expect(destination('booktopia').searchUri('').query, isEmpty);
    expect(destination('booktopia').searchUri('').path, '/');
    expect(destination('downpour').searchUri('The Hobbit').path, '/search');
    expect(
      destination('ebooks-comics').searchUri('The Hobbit', region: 'CA').toString(),
      'https://www.ebooks.com/en-ca/search/?q=The+Hobbit',
    );
    expect(destination('ebooks-comics').searchUri('', region: 'CA').path, '/en-ca/');
    expect(destination('deezer').searchUri('AC/DC + mix').pathSegments, ['search', 'AC/DC + mix']);
    expect(destination('steam-store').searchUri('', gamePlatformIds: {'steam': '730'}).path, '/app/730/');
  });

  test('watchmode has a quiet fallback when the relay is absent, invalid or disabled', () async {
    final requests = <Uri>[];
    String? relay;
    final client = WatchmodeAvailabilityClient(
      relayUrl: () => relay,
      httpClient: MockClient((request) async {
        requests.add(request.url);
        return http.Response('', 503);
      }),
    );
    addTearDown(client.dispose);
    Future<WatchmodeAvailabilityResult?> lookup() => client.lookup(tmdbType: 'movie', tmdbId: 42, region: 'ca');

    expect(client.isConfigured, isFalse);
    expect(await lookup(), isNull);
    relay = 'https://plezy.app';
    expect(await lookup(), isNull);
    expect(requests, isEmpty);
    relay = 'https://relay.example/pleazyng/';
    expect(client.isConfigured, isTrue);
    expect(await lookup(), isNull);
    expect(
      requests.single.toString(),
      'https://relay.example/pleazyng/commerce/watchmode-availability?tmdbType=movie&tmdbId=42&region=CA',
    );
  });

  test('relay health checks the selected endpoint without redirects', () async {
    final client = MockClient((request) async {
      expect(request.url.toString(), 'https://relay.example/service/health');
      expect(request.method, 'GET');
      expect(request.followRedirects, isFalse);
      expect(request.headers, isEmpty);
      return http.Response('ok', 200);
    });
    addTearDown(client.close);
    expect(await verifyUserRelayHealth('https://relay.example/service/', client: client), isTrue);
    expect(await verifyUserRelayHealth('https://plezy.app', client: client), isFalse);
  });
}
