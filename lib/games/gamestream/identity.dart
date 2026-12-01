// GameStream pairing uses a self-signed RSA client identity and SHA-256
// signatures. The PIN challenge follows Moonlight's documented implementation.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/asn1.dart';
import 'package:pointycastle/export.dart';

Uint8List gameStreamRandom(int count) {
  final rng = Random.secure();
  return Uint8List.fromList(List.generate(count, (_) => rng.nextInt(256)));
}

String gameStreamHex(List<int> bytes) => bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

Uint8List gameStreamUnhex(String value, {required int max}) {
  if (value.isEmpty || value.length.isOdd || value.length > max * 2 || !RegExp(r'^[a-fA-F0-9]+$').hasMatch(value)) {
    throw const FormatException('Invalid GameStream message');
  }
  return Uint8List.fromList(
    List.generate(value.length ~/ 2, (i) => int.parse(value.substring(i * 2, i * 2 + 2), radix: 16)),
  );
}

bool gameStreamEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}

ASN1Sequence _sequence(List<ASN1Object> elements) => ASN1Sequence(elements: elements);
ASN1ObjectIdentifier _oid(String value) => ASN1ObjectIdentifier.fromIdentifierString(value);

RSASigner _signature() => RSASigner(SHA256Digest(), '0609608648016503040201');
Uint8List _signed(RSAPrivateKey key, Uint8List message) {
  final signer = _signature()..init(true, PrivateKeyParameter<RSAPrivateKey>(key));
  return signer.generateSignature(message).bytes;
}

Uint8List _fromPem(String label, String pem) {
  final lines = pem.trim().split(RegExp(r'\r?\n'));
  if (lines.length < 3 || lines.first != '-----BEGIN $label-----' || lines.last != '-----END $label-----') {
    throw const FormatException('Invalid GameStream identity');
  }
  return base64Decode(lines.sublist(1, lines.length - 1).join());
}

String _pem(String label, Uint8List bytes) {
  final chunks = RegExp('.{1,64}').allMatches(base64Encode(bytes)).map((match) => match[0]).join('\n');
  return '-----BEGIN $label-----\n$chunks\n-----END $label-----\n';
}

ASN1Sequence _parse(Uint8List encoded) {
  final parser = ASN1Parser(encoded);
  final sequence = parser.nextObject();
  if (sequence is! ASN1Sequence || parser.hasNext()) throw const FormatException('Invalid GameStream certificate');
  return sequence;
}

final class GameStreamCertificate {
  GameStreamCertificate(this.pem) : der = _fromPem('CERTIFICATE', pem) {
    final certificate = _parse(der).elements!;
    if (certificate.length != 3) throw const FormatException('Invalid GameStream certificate');
    final fields = (certificate.first as ASN1Sequence).elements!;
    final keyIndex = fields.first.tag == 0xa0 ? 6 : 5;
    final spki = (fields[keyIndex] as ASN1Sequence).elements!;
    final algorithm = (spki.first as ASN1Sequence).elements!.first as ASN1ObjectIdentifier;
    if (algorithm.objectIdentifierAsString != '1.2.840.113549.1.1.1') {
      throw const FormatException('GameStream requires an RSA certificate');
    }
    final key = _parse(Uint8List.fromList((spki.last as ASN1BitString).stringValues!)).elements!;
    final modulus = (key[0] as ASN1Integer).integer!;
    final exponent = (key[1] as ASN1Integer).integer!;
    if (modulus.bitLength < 2048 || modulus.bitLength > 4096 || exponent < BigInt.from(3) || exponent.bitLength > 32) {
      throw const FormatException('Invalid GameStream certificate key');
    }
    publicKey = RSAPublicKey(modulus, exponent);
    signature = Uint8List.fromList((certificate.last as ASN1BitString).stringValues!);
  }

  final String pem;
  final Uint8List der;
  late final Uint8List signature;
  late final RSAPublicKey publicKey;

  bool verifies(Uint8List message, Uint8List signature) {
    final signer = _signature()..init(false, PublicKeyParameter<RSAPublicKey>(publicKey));
    return signer.verifySignature(message, RSASignature(signature));
  }
}

final class GameStreamIdentity {
  GameStreamIdentity(this.id, this.certificate, this.privateKeyPem);

  static GameStreamIdentity generate() {
    final secureRandom = FortunaRandom()..seed(KeyParameter(gameStreamRandom(32)));
    final e = BigInt.from(65537);
    final keygen = RSAKeyGenerator()..init(ParametersWithRandom(RSAKeyGeneratorParameters(e, 2048, 64), secureRandom));
    final keys = keygen.generateKeyPair();
    final key = keys.privateKey;
    final p = key.p!, q = key.q!, d = key.privateExponent!;
    final rsa = _sequence([
      ASN1Integer(BigInt.zero),
      ASN1Integer(key.modulus),
      ASN1Integer(e),
      ASN1Integer(d),
      ASN1Integer(p),
      ASN1Integer(q),
      ASN1Integer(d % (p - BigInt.one)),
      ASN1Integer(d % (q - BigInt.one)),
      ASN1Integer(q.modInverse(p)),
    ]);
    final now = DateTime.now().toUtc();
    final sha256WithRsa = _sequence([_oid('1.2.840.113549.1.1.11'), ASN1Null()]);
    final name = _sequence([
      ASN1Set(
        elements: [
          _sequence([_oid('2.5.4.3'), ASN1UTF8String(utf8StringValue: 'Pleazyng GameStream')]),
        ],
      ),
    ]);
    final serial = BigInt.parse('01${gameStreamHex(gameStreamRandom(15))}', radix: 16);
    final info = _sequence([
      ASN1Integer(serial),
      sha256WithRsa,
      name,
      _sequence([ASN1UtcTime(now.subtract(const Duration(days: 1))), ASN1UtcTime(now.add(const Duration(days: 3650)))]),
      name,
      _sequence([
        _sequence([_oid('1.2.840.113549.1.1.1'), ASN1Null()]),
        ASN1BitString(stringValues: _sequence([ASN1Integer(key.modulus), ASN1Integer(e)]).encode()),
      ]),
    ]);
    final cert = _sequence([info, sha256WithRsa, ASN1BitString(stringValues: _signed(key, info.encode()))]);
    return GameStreamIdentity(
      gameStreamHex(gameStreamRandom(8)),
      _pem('CERTIFICATE', cert.encode()),
      _pem('RSA PRIVATE KEY', rsa.encode()),
    );
  }

  final String id, certificate, privateKeyPem;

  Uint8List sign(Uint8List message) {
    final fields = _parse(_fromPem('RSA PRIVATE KEY', privateKeyPem)).elements!.cast<ASN1Integer>();
    return _signed(
      RSAPrivateKey(fields[1].integer!, fields[3].integer!, fields[4].integer, fields[5].integer),
      message,
    );
  }
}
