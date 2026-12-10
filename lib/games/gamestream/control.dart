// GameStream HTTP/TLS control and PIN challenge as used by Moonlight. Only
// the challenge runs over HTTP. App enumeration and launch require the pin.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'package:xml/xml.dart';

import '../game_models.dart';
import 'identity.dart';

final class GameStreamTrust {
  GameStreamTrust(this.identity, this.server);
  factory GameStreamTrust.decode(String text) {
    final data = jsonDecode(text) as Map<String, dynamic>;
    final id = data['id'] as String;
    if (!RegExp(r'^[a-f0-9]{16}$').hasMatch(id)) throw const FormatException('Invalid GameStream identity');
    return GameStreamTrust(
      GameStreamIdentity(id, data['cert'] as String, data['key'] as String),
      GameStreamCertificate(data['server'] as String),
    );
  }

  final GameStreamIdentity identity;
  final GameStreamCertificate server;

  String encode() => jsonEncode({
    'id': identity.id,
    'cert': identity.certificate,
    'key': identity.privateKeyPem,
    'server': server.pem,
  });
}

final class GameStreamControl {
  GameStreamControl(this.host, this.identity, {this._pinned});
  final GameHost host;
  final GameStreamIdentity identity;
  GameStreamCertificate? _pinned;
  HttpClient? _active;
  bool _closed = false;

  void close() {
    _closed = true;
    _active?.close(force: true);
  }

  Future<XmlElement> _request(String path, Map<String, String> arguments, {int? tls, int seconds = 8}) async {
    if (_closed) throw StateError('Closed GameStream operation');
    final pin = _pinned;
    final SecurityContext? context;
    if (tls == null) {
      context = null;
    } else {
      if (pin == null) throw StateError('Missing GameStream host identity');
      context = SecurityContext(withTrustedRoots: false)
        ..useCertificateChainBytes(utf8.encode(identity.certificate))
        ..usePrivateKeyBytes(utf8.encode(identity.privateKeyPem));
    }
    final client = _active = HttpClient(context: context)
      ..connectionTimeout = const Duration(seconds: 5)
      ..autoUncompress = false;
    client.findProxy = (_) => 'DIRECT';
    if (pin != null && tls != null) {
      client.badCertificateCallback = (cert, _, _) => gameStreamEqual(cert.der, pin.der);
    }
    final url = Uri(
      scheme: tls == null ? 'http' : 'https',
      host: host.address,
      port: tls ?? host.port,
      path: '/$path',
      queryParameters: {'uniqueid': identity.id, 'uuid': gameStreamHex(gameStreamRandom(16)), ...arguments},
    );
    try {
      return await (() async {
        final request = await client.getUrl(url);
        request.followRedirects = false;
        final response = await request.close();
        if (response.statusCode != 200 ||
            (tls != null && (response.certificate == null || !gameStreamEqual(response.certificate!.der, pin!.der)))) {
          throw const FormatException('GameStream host declined the request');
        }
        final buffer = BytesBuilder(copy: false);
        await for (final bytes in response) {
          if (bytes.length + buffer.length > 1024 * 1024) throw const FormatException('GameStream response too large');
          buffer.add(bytes);
        }
        final text = utf8.decode(buffer.takeBytes());
        if (text.contains('<!DOCTYPE') || text.contains('<!ENTITY')) {
          throw const FormatException('Invalid GameStream XML');
        }
        final root = XmlDocument.parse(text).rootElement;
        if (root.name.local != 'root' || root.getAttribute('status_code') != '200') {
          throw const FormatException('GameStream host declined the request');
        }
        return root;
      })().timeout(Duration(seconds: seconds));
    } finally {
      client.close(force: true);
      if (identical(_active, client)) _active = null;
    }
  }

  String _field(XmlElement root, String key) => root.getElement(key)?.innerText ?? '';

  int _port(XmlElement info) {
    final port = int.tryParse(_field(info, 'HttpsPort')) ?? host.port - 5;
    if (port < 1 || port > 65535) throw const FormatException('Invalid GameStream TLS port');
    return port;
  }

  String _version(XmlElement info) {
    final version = _field(info, 'appversion');
    if (!RegExp(r'^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}\.\-?[0-9]{1,8}$').hasMatch(version)) {
      throw const FormatException('Invalid GameStream host version');
    }
    return version;
  }

  void _verifyId(XmlElement info) {
    if (_field(info, 'uniqueid').toLowerCase() != host.id.toLowerCase()) {
      throw const FormatException('GameStream host identity changed');
    }
  }

  Future<XmlElement> _stage(Map<String, String> data, {int? tls, int seconds = 8}) async {
    final response = await _request(
      'pair',
      {'devicename': 'Pleazyng', 'updateState': '1', ...data},
      tls: tls,
      seconds: seconds,
    );
    if (_field(response, 'paired') != '1') throw const FormatException('GameStream pairing declined');
    return response;
  }

  Future<GameStreamTrust> pair(String pin) async {
    if (!RegExp(r'^[0-9]{4}$').hasMatch(pin)) throw const FormatException('Invalid GameStream PIN');
    final info = await _request('serverinfo', {});
    _verifyId(info);
    final major = int.parse(_version(info).split('.').first);
    final port = _port(info);
    final Digest hash = major >= 7 ? SHA256Digest() : SHA1Digest();
    final salt = gameStreamRandom(16);
    final key = hash.process(Uint8List.fromList([...salt, ...ascii.encode(pin)])).sublist(0, 16);
    final response = await _stage({
      'phrase': 'getservercert',
      'salt': gameStreamHex(salt),
      'clientcert': gameStreamHex(utf8.encode(identity.certificate)),
    }, seconds: 70);
    final server = GameStreamCertificate(utf8.decode(gameStreamUnhex(_field(response, 'plaincert'), max: 8192)));
    final challenge = gameStreamRandom(16);
    Uint8List crypt(Uint8List input, bool encrypt) {
      if (input.length % 16 != 0) throw const FormatException('Invalid GameStream challenge block');
      final cipher = AESEngine()..init(encrypt, KeyParameter(key));
      final output = Uint8List(input.length);
      for (var offset = 0; offset < input.length; offset += 16) {
        cipher.processBlock(input, offset, output, offset);
      }
      return output;
    }

    bool verifiedServer = false;
    try {
      final step = await _stage({'clientchallenge': gameStreamHex(crypt(challenge, true))});
      final proof = crypt(gameStreamUnhex(_field(step, 'challengeresponse'), max: 48), false);
      final size = hash.digestSize;
      if (proof.length != 48) throw const FormatException('Invalid GameStream challenge');
      final serverChallenge = proof.sublist(size, size + 16);
      final secret = gameStreamRandom(16);
      final cert = GameStreamCertificate(identity.certificate);
      final answer = hash.process(Uint8List.fromList([...serverChallenge, ...cert.signature, ...secret]));
      final padded = Uint8List(32)..setRange(0, answer.length, answer);
      final step2 = await _stage({'serverchallengeresp': gameStreamHex(crypt(padded, true))});
      final evidence = gameStreamUnhex(_field(step2, 'pairingsecret'), max: 528);
      if (evidence.length != 16 + (server.publicKey.modulus!.bitLength + 7) ~/ 8) {
        throw const FormatException('Invalid GameStream host proof');
      }
      final serverSecret = evidence.sublist(0, 16);
      final expected = hash.process(Uint8List.fromList([...challenge, ...server.signature, ...serverSecret]));
      if (!gameStreamEqual(expected, proof.sublist(0, size)) || !server.verifies(serverSecret, evidence.sublist(16))) {
        throw const FormatException('GameStream host proof rejected');
      }
      verifiedServer = true;
      await _stage({
        'clientpairingsecret': gameStreamHex([...secret, ...identity.sign(secret)]),
      });
      _pinned = server;
      await _stage({'phrase': 'pairchallenge'}, tls: port);
      _verifyId(await _request('serverinfo', {}, tls: port));
      return GameStreamTrust(identity, server);
    } catch (_) {
      if (verifiedServer && !_closed) {
        try {
          await _request('unpair', {}, seconds: 3);
        } catch (_) {}
      }
      rethrow;
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  Future<(XmlElement, int)> _authenticatedInfo() async {
    if (_pinned == null) throw StateError('GameStream pairing required');
    final candidate = await _request('serverinfo', {});
    final port = _port(candidate);
    final info = await _request('serverinfo', {}, tls: port);
    _verifyId(info);
    if (_field(info, 'PairStatus') != '1') throw StateError('GameStream pairing required');
    return (info, port);
  }

  Future<List<StreamGame>> games() async {
    final (_, port) = await _authenticatedInfo();
    final result = await _request('applist', {}, tls: port);
    return [
      for (final app in result.findElements('App').take(2000))
        if (int.tryParse(_field(app, 'ID')) case final id? when id > 0 && id <= 2147483647)
          if (_field(app, 'AppTitle') case final name when name.isNotEmpty && name.length <= 256)
            StreamGame(hostKey: host.key, id: '$id', name: name, hdr: _field(app, 'IsHdrSupported') == '1'),
    ];
  }

  Future<Map<String, Object>> launch(
    String app, {
    required int width,
    required int height,
    required int fps,
    required bool playHostAudio,
    int audioChannels = 2,
    int controllerCount = 1,
    bool hdr10 = false,
  }) async {
    final channelMask = switch (audioChannels) {
      2 => 0x3,
      4 => 0x33,
      6 => 0x3f,
      8 => 0x63f,
      _ => throw const FormatException('Invalid GameStream speaker layout'),
    };
    if (controllerCount < 1 || controllerCount > 4) throw const FormatException('Invalid GameStream controller count');
    final (info, port) = await _authenticatedInfo();
    final serverCodecs = int.tryParse(_field(info, 'ServerCodecModeSupport')) ?? 1;
    final useHdr = hdr10 && (serverCodecs & 0x200) != 0;
    final controllerMask = (1 << controllerCount) - 1;
    final current = _field(info, 'currentgame');
    if (current != app && current.isNotEmpty && current != '0' && _field(info, 'state').endsWith('_SERVER_BUSY')) {
      throw StateError('Host has another running game');
    }
    final key = gameStreamRandom(16);
    final iv = gameStreamRandom(4);
    final keyId = ByteData.sublistView(iv).getInt32(0);
    final result = await _request(
      current == app ? 'resume' : 'launch',
      {
        'appid': app,
        'mode': '${width}x${height}x$fps',
        'additionalStates': '1',
        'sops': '0',
        'rikey': gameStreamHex(key),
        'rikeyid': '$keyId',
        'localAudioPlayMode': playHostAudio ? '1' : '0',
        'surroundAudioInfo': '${channelMask << 16 | audioChannels}',
        'remoteControllersBitmap': '$controllerMask',
        'gcmap': '$controllerMask',
        if (useHdr) ...{
          'hdrMode': '1',
          'clientHdrCapVersion': '0',
          'clientHdrCapSupportedFlagsInUint32': '0',
          'clientHdrCapMetaDataId': 'NV_STATIC_METADATA_TYPE_1',
          'clientHdrCapDisplayData': '0x0x0x0x0x0x0x0x0x0x0',
        },
        'gcpersist': '1',
        'corever': '1',
      },
      tls: port,
      seconds: 20,
    );
    final session = _field(result, 'sessionUrl0');
    final rtsp = Uri.tryParse(session);
    if (rtsp == null ||
        !{'rtsp', 'rtspenc'}.contains(rtsp.scheme) ||
        rtsp.port < 1 ||
        rtsp.port > 65535 ||
        session.length > 1024) {
      throw const FormatException('Invalid GameStream session');
    }
    return {
      'appVersion': _version(info),
      'gfeVersion': _field(info, 'GfeVersion'),
      'serverCodecs': serverCodecs,
      'rtsp': session,
      'key': key,
      'iv': iv,
      'width': width,
      'height': height,
      'fps': fps,
    };
  }
}
