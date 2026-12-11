import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/connection/plex_account_setup.dart';
import 'package:plezy/exceptions/media_server_exceptions.dart';
import 'package:plezy/services/plex_auth_service.dart';
import 'package:plezy/utils/media_server_http_client.dart';

void main() {
  group('PlexAuthService', () {
    test('fetchServers retries resources through plex.tv after clients host transport failure', () async {
      final hosts = <String>[];
      final client = MediaServerHttpClient(
        client: MockClient((request) async {
          hosts.add(request.url.host);
          if (request.url.host == 'clients.plex.tv') {
            throw http.ClientException('DNS failed', request.url);
          }
          return http.Response(jsonEncode([_serverJson()]), 200, headers: {'content-type': 'application/json'});
        }),
      );
      addTearDown(client.close);
      final auth = PlexAuthService.forTesting(http: client);

      final servers = await auth.fetchServers('token');

      expect(hosts, ['clients.plex.tv', 'plex.tv']);
      expect(servers.single.clientIdentifier, 'srv-1');
    });

    test('fetchServers does not retry canonical host for HTTP auth failures', () async {
      final hosts = <String>[];
      final client = MediaServerHttpClient(
        client: MockClient((request) async {
          hosts.add(request.url.host);
          return http.Response('{"errors":[]}', 401, headers: {'content-type': 'application/json'});
        }),
      );
      addTearDown(client.close);
      final auth = PlexAuthService.forTesting(http: client);

      await expectLater(
        auth.fetchServers('bad-token'),
        throwsA(isA<MediaServerHttpException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
      expect(hosts, ['clients.plex.tv']);
    });

    test('pollPinUntilClaimed retries a transient transport failure while sign-in completes', () async {
      var pollCount = 0;
      final client = MediaServerHttpClient(
        client: MockClient((request) async {
          pollCount++;
          if (pollCount == 1) {
            throw http.ClientException('The Internet connection appears to be offline.', request.url);
          }
          return http.Response(
            jsonEncode({'authToken': 'claimed-token'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.close);
      final auth = PlexAuthService.forTesting(http: client);

      final token = await auth.pollPinUntilClaimed(
        1,
        timeout: const Duration(seconds: 1),
        initialBackoff: Duration.zero,
        maxBackoff: Duration.zero,
      );

      expect(token, 'claimed-token');
      expect(pollCount, 2);
    });

    test('switchToUser tolerates drifted field shapes on the 201 body (#1488)', () async {
      final client = MediaServerHttpClient(
        client: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.host, 'clients.plex.tv');
          expect(request.url.path, '/api/v2/home/users/uuid-1/switch');
          return http.Response(
            jsonEncode({
              'id': 312174832,
              'uuid': 'uuid-1',
              'title': 'hi_phi',
              'authToken': 'minted-user-token',
              'profile': {
                'defaultAudioLanguages': 'en,sv',
                'defaultSubtitleLanguages': 'en,sv',
                'mediaPostsVisibility': true,
              },
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.close);
      final auth = PlexAuthService.forTesting(http: client);

      final token = await auth.switchToUser('uuid-1', 'account-token');

      expect(token, 'minted-user-token');
    });

    test('fetchServers tolerates scalar drift in server and connection fields', () async {
      final server = _serverJson()
        ..['owned'] = '1'
        ..['product'] = 42
        ..['lastSeenAt'] = 123;
      final connection = (server['connections'] as List).single as Map<String, dynamic>
        ..['port'] = '32400'
        ..['local'] = '1'
        ..['relay'] = 0
        ..['IPv6'] = 'false';
      final client = MediaServerHttpClient(
        client: MockClient(
          (_) async => http.Response(jsonEncode([server]), 200, headers: {'content-type': 'application/json'}),
        ),
      );
      addTearDown(client.close);

      final servers = await PlexAuthService.forTesting(http: client).fetchServers('token');

      expect(servers.single.owned, isTrue);
      expect(servers.single.product, '42');
      expect(servers.single.lastSeenAt, isNull);
      expect(connection['port'], '32400');
      expect(servers.single.connections.first.port, 32400);
      expect(servers.single.connections.first.local, isTrue);
      expect(servers.single.connections.first.relay, isFalse);
      expect(servers.single.connections.first.ipv6, isFalse);
    });

    test('fresh sign-in discovers a server alongside malformed and multi-role resources', () async {
      final client = _resourcesClient([
        null,
        42,
        {'provides': 'client'},
        _serverJson()..['provides'] = 'client, server',
      ]);
      addTearDown(client.close);
      final auth = PlexAuthService.forTesting(http: client);
      final registration = await buildPlexAccountConnection(
        'new-account-token',
        clientIdentifier: auth.clientIdentifier,
        fetchUserInfo: auth.getUserInfo,
        fetchServers: auth.fetchServers,
      );

      expect(registration.connection.id, 'plex.account-id');
      expect(registration.connection.servers.single.clientIdentifier, 'srv-1');
    });

    test('fresh sign-in recovers HTTPS from an advertised Plex Direct hostname', () async {
      final server = _serverJson();
      final connection = (server['connections'] as List).single as Map<String, dynamic>;
      connection['protocol'] = 'http';
      connection['uri'] = 'http://192-168-1-3.machine.plex.direct:32400';
      final client = _resourcesClient([server]);
      addTearDown(client.close);

      final servers = await PlexAuthService.forTesting(http: client).fetchServers('new-account-token');

      expect(servers.single.prioritizedEndpointUrls(), ['https://192-168-1-3.machine.plex.direct:32400']);
    });

    test('HTTP-only local server can enter Direct Plex onboarding without passing any Plex tokens', () async {
      final server = _serverJson()
        ..['connections'] = [
          for (final entry in [
            (address: '192.168.1.3', uri: 'http://192.168.1.3:32400', local: true, relay: false),
            (address: '192.168.1.4', uri: 'http://192.168.1.4:32400', local: true, relay: true),
            (address: '192.168.1.4', uri: 'http://example.test:32400', local: true, relay: false),
            (address: '203.0.113.1', uri: 'http://203.0.113.1:32400', local: true, relay: false),
          ])
            {
              'protocol': 'http',
              'address': entry.address,
              'port': 32400,
              'uri': entry.uri,
              'local': entry.local,
              'relay': entry.relay,
            },
        ];
      final client = _resourcesClient([server]);
      addTearDown(client.close);

      await expectLater(
        PlexAuthService.forTesting(http: client).fetchServers('new-account-token'),
        throwsA(
          isA<ServerParsingException>().having(
            (error) {
              return error.localServers.map((server) => (server.id, server.address));
            },
            'offered Direct Plex endpoints',
            [('srv-1', 'http://192.168.1.3:32400')],
          ),
        ),
      );
    });
  });
}

MediaServerHttpClient _resourcesClient(List<Object?> resources) => MediaServerHttpClient(
  client: MockClient((request) async {
    expect(request.headers['X-Plex-Token'], 'new-account-token');
    if (request.url.toString() == 'https://plex.tv/api/v2/user') {
      return http.Response('{"uuid":"account-id"}', 200, headers: {'content-type': 'application/json'});
    }
    expect(request.url.host, 'clients.plex.tv');
    expect(request.url.path, '/api/v2/resources');
    expect(request.url.queryParameters, {'includeHttps': '1', 'includeRelay': '1', 'includeIPv6': '1'});
    return http.Response(jsonEncode(resources), 200, headers: {'content-type': 'application/json'});
  }),
);

Map<String, dynamic> _serverJson() => {
  'name': 'Home Server',
  'clientIdentifier': 'srv-1',
  'accessToken': 'server-token',
  'owned': true,
  'provides': 'server',
  'connections': [
    {
      'protocol': 'https',
      'address': '192.168.1.3',
      'port': 32400,
      'uri': 'https://192-168-1-3.machine.plex.direct:32400',
      'local': true,
      'relay': false,
      'IPv6': false,
    },
  ],
};
