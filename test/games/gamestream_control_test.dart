import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:plezy/games/game_models.dart';
import 'package:plezy/games/gamestream/control.dart';
import 'package:plezy/games/gamestream/identity.dart';
import 'package:pointycastle/export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PIN proof pins the TLS peer for game discovery, launch and resume', () async {
    final hostIdentity = GameStreamIdentity.generate();
    final otherIdentity = GameStreamIdentity.generate();
    final client = GameStreamIdentity.generate();
    final hostCert = GameStreamCertificate(hostIdentity.certificate);
    final clientCert = GameStreamCertificate(client.certificate);
    const hostId = '3577a44b-5b69-4712-9a54-c29d9153b5f3';
    const pin = '1723';
    final local = InternetAddress.loopbackIPv4;
    final challenge = gameStreamRandom(16), secret = gameStreamRandom(16);
    late Uint8List clientProof;
    late Uint8List aesKey;
    var running = false, finalChallenge = false, acceptedClient = false;
    final requests = <String>[];
    final launches = <Map<String, String>>[];
    var serverCodecs = 1;

    Future<HttpServer> tlsServer(GameStreamIdentity identity) => HttpServer.bindSecure(
      local,
      0,
      SecurityContext()
        ..useCertificateChainBytes(utf8.encode(identity.certificate))
        ..usePrivateKeyBytes(utf8.encode(identity.privateKeyPem)),
    );

    final http = await HttpServer.bind(local, 0);
    final https = await tlsServer(hostIdentity);
    final substitute = await tlsServer(otherIdentity);
    addTearDown(() async {
      await http.close(force: true);
      await https.close(force: true);
      await substitute.close(force: true);
    });

    Uint8List hash(List<int> bytes) => SHA256Digest().process(Uint8List.fromList(bytes));
    Uint8List crypt(Uint8List data, bool encrypt) {
      final engine = AESEngine()..init(encrypt, KeyParameter(aesKey));
      final output = Uint8List(data.length);
      for (var i = 0; i < data.length; i += 16) {
        engine.processBlock(data, i, output, i);
      }
      return output;
    }

    var port = https.port;
    String info() =>
        '<uniqueid>$hostId</uniqueid><HttpsPort>$port</HttpsPort><appversion>7.1.431.-1</appversion>'
        '<PairStatus>${finalChallenge ? 1 : 0}</PairStatus><currentgame>${running ? 123 : 0}</currentgame>'
        '<ServerCodecModeSupport>$serverCodecs</ServerCodecModeSupport>';

    Future<void> answer(HttpRequest req, String contents) async {
      req.response.write('<root status_code="200">$contents</root>');
      await req.response.close();
    }

    http.listen((req) async {
      if (req.uri.path == '/serverinfo') return answer(req, info());
      final query = req.uri.queryParameters;
      if (query['phrase'] == 'getservercert') {
        expect(query['clientcert'], gameStreamHex(utf8.encode(client.certificate)));
        aesKey = hash([...gameStreamUnhex(query['salt']!, max: 16), ...ascii.encode(pin)]).sublist(0, 16);
        return answer(
          req,
          '<paired>1</paired><plaincert>${gameStreamHex(utf8.encode(hostIdentity.certificate))}</plaincert>',
        );
      }
      if (query['clientchallenge'] case final encrypted?) {
        final random = crypt(gameStreamUnhex(encrypted, max: 16), false);
        final proof = hash([...random, ...hostCert.signature, ...secret]);
        return answer(
          req,
          '<paired>1</paired><challengeresponse>${gameStreamHex(crypt(Uint8List.fromList([...proof, ...challenge]), true))}</challengeresponse>',
        );
      }
      if (query['serverchallengeresp'] case final encrypted?) {
        clientProof = crypt(gameStreamUnhex(encrypted, max: 32), false);
        return answer(
          req,
          '<paired>1</paired><pairingsecret>${gameStreamHex([...secret, ...hostIdentity.sign(secret)])}</pairingsecret>',
        );
      }
      if (query['clientpairingsecret'] case final encrypted?) {
        final clientSecret = gameStreamUnhex(encrypted, max: 272);
        final random = clientSecret.sublist(0, 16);
        acceptedClient =
            gameStreamEqual(clientProof, hash([...challenge, ...clientCert.signature, ...random])) &&
            clientCert.verifies(random, clientSecret.sublist(16));
        return answer(req, '<paired>${acceptedClient ? 1 : 0}</paired>');
      }
      await answer(req, '<paired>0</paired>');
    });

    https.listen((req) async {
      requests.add(req.uri.path);
      switch (req.uri.path) {
        case '/pair':
          finalChallenge = acceptedClient && req.uri.queryParameters['phrase'] == 'pairchallenge';
          await answer(req, '<paired>${finalChallenge ? 1 : 0}</paired>');
        case '/serverinfo':
          await answer(req, info());
        case '/applist':
          await answer(req, '<App><AppTitle>Desktop</AppTitle><ID>123</ID></App><App><ID>-1</ID></App>');
        case '/launch':
        case '/resume':
          running = true;
          launches.add(req.uri.queryParameters);
          expect(req.uri.queryParameters['appid'], '123');
          expect(gameStreamUnhex(req.uri.queryParameters['rikey']!, max: 16).length, 16);
          await answer(req, '<sessionUrl0>rtspenc://127.0.0.1:48010</sessionUrl0>');
        default:
          await answer(req, '');
      }
    });
    var substitutedRequests = 0;
    substitute.listen((req) async {
      substitutedRequests++;
      await answer(req, info());
    });

    final host = GameHost(
      id: hostId,
      name: 'Fixture',
      address: local.address,
      port: http.port,
      protocol: GameProtocol.gameStream,
    );
    final pairing = GameStreamControl(host, client);
    final trust = GameStreamTrust.decode((await pairing.pair(pin)).encode());
    pairing.close();
    expect(gameStreamEqual(trust.server.der, hostCert.der), isTrue);
    final control = GameStreamControl(host, trust.identity, pinned: trust.server);
    addTearDown(control.close);
    final app = (await control.games()).single;
    expect(app.name, 'Desktop');
    Future<Map<String, Object>> launch() =>
        control.launch(app.id, width: 1920, height: 1080, fps: 60, playHostAudio: false);
    expect((await launch())['appVersion'], '7.1.431.-1');
    expect((await launch())['rtsp'], 'rtspenc://127.0.0.1:48010');
    expect(launches.first['mode'], '1920x1080x60');
    expect(launches.first['surroundAudioInfo'], '196610');
    expect(launches.first['remoteControllersBitmap'], '1');
    expect(launches.first.containsKey('hdrMode'), isFalse);
    expect(requests, containsAllInOrder(['/pair', '/applist', '/launch', '/resume']));

    serverCodecs = 0x301;
    await control.launch(
      app.id,
      width: 3840,
      height: 2160,
      fps: 120,
      playHostAudio: true,
      audioChannels: 8,
      controllerCount: 4,
      hdr10: true,
    );
    expect(launches.last['mode'], '3840x2160x120');
    expect(launches.last['surroundAudioInfo'], '104792072');
    expect(launches.last['remoteControllersBitmap'], '15');
    expect(launches.last['gcmap'], '15');
    expect(launches.last['hdrMode'], '1');
    expect(launches.last['clientHdrCapMetaDataId'], 'NV_STATIC_METADATA_TYPE_1');
    expect(launches.last['localAudioPlayMode'], '1');

    serverCodecs = 1;
    await control.launch(app.id, width: 1920, height: 1080, fps: 60, playHostAudio: false, hdr10: true);
    expect(
      launches.last.containsKey('hdrMode'),
      isFalse,
      reason: 'a host without Main10 must not receive an HDR request',
    );

    port = substitute.port;
    await expectLater(control.games(), throwsA(isA<HandshakeException>()));
    expect(substitutedRequests, 0);
  }, timeout: const Timeout(Duration(seconds: 15)));
}
