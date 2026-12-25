import 'dart:convert';
import 'dart:io';
import 'package:plezy/utils/media_server_http_client.dart';
import 'package:plezy/mpv/player/platform/webos_media_proxy.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/utils/safe_http_redirects.dart';
import 'package:plezy/services/credential_vault.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'test_helpers/prefs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/private_network/network.dart';
import 'package:plezy/utils/happy_eyeballs.dart';
import 'package:plezy/services/sensitive_prefs.dart';

void main() {
  test('remember paused routes only as authenticated ciphertext', () async {
    resetSharedPreferencesForTest();
    CredentialVault.resetKeyForTesting();
    final route = PrivateRoute(Uri.parse('https://media.home'), 'Family', 'private-fixture', enabled: false);
    await PrivateNetworks.save(route);
    final index = SharedPreferencesAsync();
    final stored = await index.getString('private_connections_v1');
    expect(CredentialVault.isProtected(stored), isTrue);
    expect(stored, isNot(contains('private-fixture')));
    PrivateNetworks.routes.clear();
    await PrivateNetworks.restore();
    final recovered = PrivateNetworks.routes['media.home']!;
    expect(recovered.enabled, isFalse);
    expect(recovered.config, 'private-fixture');
    await PrivateNetworks.save(recovered, remove: true);
    expect(await index.getString('private_connections_v1'), isNull);
    await index.setString('private_connections_v1', 'not an encrypted record');
    await PrivateNetworks.restore();
    expect(() => PrivateNetworks.forUri(route.url), throwsA(isA<SocketException>()));
  });
  test('private redirects cannot leave the server', () async {
    final url = Uri.parse('https://media.home');
    PrivateNetworks.routes[url.host] = PrivateRoute(url, 'Home', 'fixture');
    var calls = 0;
    final client = MockClient((req) async {
      calls++;
      return http.Response('', 302, headers: {'location': 'https://other.example/video'});
    });
    await expectLater(sendWithSafeRedirects(client, http.Request('GET', url)), throwsA(isA<UnsafeRedirectException>()));
    expect(calls, 1);
  });
  final peer = Platform.environment['PLEAZYNG_TEST_PEER'];
  if (peer != null) {
    test('private server discovery, playlist and authenticated byte ranges', () async {
      final url = Uri.parse('http://10.44.0.1:8096');
      final route = PrivateRoute(url, 'Fixture', utf8.decode(base64Decode(peer)));
      final client = MediaServerHttpClient(baseUrl: url.toString());
      addTearDown(client.close);
      PrivateNetworks.routes[url.host] = route;
      addTearDown(route.stop);
      await route.probe();
      final info = await client.get('/System/Info/Public');
      expect(info.data['ServerName'], 'Fixture');
      final proxy = await WebOSMediaProxy.bind();
      addTearDown(proxy.close);
      final playlist = proxy.register(url.resolve('/stream.m3u8'), headers: {'X-Test': 'fixture'});
      final player = HttpClient();
      addTearDown(() => player.close(force: true));
      final response = await (await player.getUrl(playlist)).close();
      final text = await utf8.decoder.bind(response).join();
      final segment = Uri.parse(text.split('\n')[2]);
      expect(segment.host, '127.0.0.1');
      final req = await player.getUrl(segment);
      req.headers.set('Range', 'bytes=2-4');
      final body = await req.close();
      expect(body.statusCode, 206);
      expect(await utf8.decoder.bind(body).join(), 'deo');
    });
  }
  tearDown(() {
    PrivateNetworks.routes.clear();
    PrivateNetworks.locked = false;
  });
  test('only credential-free HTTP origins can be assigned', () {
    for (final value in ['file:///x', 'http://user:pass@home', 'https://home/?secret=bad', 'http://home:0', 'home']) {
      expect(() => privateAddress(value), throwsFormatException);
    }
    expect(privateAddress('https://[fd00::1]:8920/jellyfin').port, 8920);
    expect(isSensitivePrefKey('private_connections_v1'), isTrue);
  });
  test('paused private routes never open a direct socket', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final url = Uri.parse('http://127.0.0.1:${server.port}');
    final route = PrivateRoute(url, 'Home', '', provider: 'Tailscale', enabled: false);
    PrivateNetworks.routes[url.host] = route;
    final restored = PrivateRoute.restore(jsonDecode(jsonEncode(route)) as Json);
    expect(restored.provider, 'Tailscale');
    expect(restored.enabled, isFalse);
    for (final u in [url, url.replace(scheme: 'https'), url.replace(port: 80)]) {
      final task = await happyEyeballsConnectionFactory(u, null, null);
      await expectLater(task.socket, throwsA(isA<SocketException>()));
    }
    expect(() => happyEyeballsConnectionFactory(url, 'proxy', 123), throwsA(isA<SocketException>()));
  });
  test('native asset validates before attempting to dial', () async {
    await expectLater(
      engine({'op': 'start', 'config': '[Interface]\nPostUp = invalid', 'host': '10.44.0.1', 'port': '8096'}),
      throwsFormatException,
    );
  });
  test('native route lifecycle and shutdown', () async {
    final a = base64Encode(List.filled(32, 17)), b = base64Encode(List.filled(32, 24));
    final r = PrivateRoute(
      Uri.parse('http://10.44.0.1:8096'),
      'Home',
      '[Interface]\nAddress=10.44.0.2/32\nPrivateKey=$a\n[Peer]\nPublicKey=$b\nEndpoint=127.0.0.1:51820\nAllowedIPs=10.44.0.1/32',
    );
    final data = await r.start();
    expect(data['port'], isPositive);
    expect((await r.start())['port'], data['port']);
    await r.stop();
    expect(r.token, isNull);
  });
}
