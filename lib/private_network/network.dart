import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import '../services/credential_vault.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/certificate_trust.dart';
import '../utils/serial_future_queue.dart';

@Native<Pointer<Utf8> Function(Pointer<Utf8>)>(symbol: 'PleazyngNetwork', assetId: 'package:plezy/private_network')
external Pointer<Utf8> _network(Pointer<Utf8> input);
@Native<Void Function(Pointer<Utf8>)>(symbol: 'PleazyngFree', assetId: 'package:plezy/private_network')
external void _free(Pointer<Utf8> result);

typedef Json = Map<String, dynamic>;

Future<Json> engine(Json request) => Isolate.run(() {
  final input = jsonEncode(request).toNativeUtf8();
  try {
    final out = _network(input);
    try {
      final data = jsonDecode(out.toDartString()) as Json;
      if (data['error'] != null) throw FormatException(data['error'] as String);
      return data;
    } finally {
      _free(out);
    }
  } finally {
    malloc.free(input);
  }
});

Uri privateAddress(String value) {
  final url = Uri.tryParse(value.trim());
  if (url == null ||
      !['http', 'https'].contains(url.scheme) ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty ||
      url.hasQuery ||
      url.hasFragment ||
      url.port < 1 ||
      url.port > 65535 ||
      url.host.contains('%')) {
    throw const FormatException('Enter a full server address, including http:// or https:// and the port.');
  }
  return url;
}

class PrivateRoute {
  PrivateRoute(
    this.url,
    this.name,
    this.config, {
    this.state = '',
    this.enabled = true,
    this.provider = 'WireGuard',
    this.control = '',
  });
  final Uri url;
  final String name, config, provider, control;
  String state;
  bool enabled;
  Future<Json>? _opening;
  String? token;
  int? port;
  bool gatewayShared = false;
  final _sockets = <Socket>{};
  bool get tail => provider == 'Tailscale';
  Json toJson() => {
    'control': control,
    'provider': provider,
    'url': url.toString(),
    'name': name,
    'config': config,
    'state': state,
    'enabled': enabled,
  };
  factory PrivateRoute.restore(Json data) => PrivateRoute(
    privateAddress(data['url'] as String),
    data['name'] as String,
    data['config'] as String,
    provider: data['provider'] as String,
    control: data['control'] as String,
    state: data['state'] as String,
    enabled: data['enabled'] as bool,
  );

  Future<Json> start() async {
    if (!enabled) throw const SocketException('Private connection is paused.');
    try {
      final data = await (_opening ??= engine({
        'op': 'start',
        'provider': provider,
        'control': control,
        'config': config,
        'state': state,
        'host': url.host,
        'port': url.port.toString(),
        'dir': Directory.systemTemp.path,
      }));
      token = data['token'] as String;
      port = data['port'] as int;
      return data;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<void> stop() async {
    final old = _opening;
    enabled = false;
    gatewayShared = false;
    _opening = null;
    for (final s in _sockets) {
      s.destroy();
    }
    _sockets.clear();
    if (old == null) return;
    Json data;
    try {
      data = await old;
    } catch (_) {
      return;
    }
    final id = data['token'];
    if (id == token) {
      token = null;
      port = null;
    }
    await engine({'op': 'stop', 'token': id});
  }

  Future<void> shareWithClient(String pairingCode) async {
    if (!enabled) throw const SocketException('Resume this private connection before sharing it.');
    final route = await start();
    final gateway = await engine({'op': 'share', 'token': route['token'], 'gatewayHost': ''});
    final gatewayUrl = gateway['gateway'];
    final gatewayToken = gateway['gatewayToken'];
    final gatewayCa = gateway['gatewayCA'];
    if (gatewayUrl is! String || gatewayToken is! String || gatewayCa is! String) {
      throw const FormatException('Could not prepare a secure local connection.');
    }
    await engine({
      'op': 'gateway-pair',
      'token': pairingCode,
      'routeToken': route['token'],
      'gatewayURL': gatewayUrl,
      'gatewayToken': gatewayToken,
      'gatewayCA': gatewayCa,
      'server': url.toString(),
    });
    gatewayShared = true;
  }

  Future<void> stopSharing() async {
    final id = token;
    if (id == null || !gatewayShared) {
      gatewayShared = false;
      return;
    }
    await engine({'op': 'unshare', 'token': id});
    gatewayShared = false;
  }

  ConnectionTask<Socket> connect(Uri uri) {
    Socket? socket;
    var cancelled = false;
    Future<Socket> dial() async {
      final tls = uri.scheme == 'https' || uri.scheme == 'wss';
      final expectedPort = uri.port == 0 ? (tls ? 443 : 80) : uri.port;
      if (uri.host != url.host || expectedPort != url.port || tls != (url.scheme == 'https')) {
        throw const SocketException('Private server origin changed.');
      }
      final data = await start();
      final local = await Socket.connect(
        InternetAddress.loopbackIPv4,
        data['port'] as int,
        timeout: const Duration(seconds: 5),
      );
      socket = local;
      try {
        if (cancelled || token != data['token']) throw const SocketException('Connection cancelled.');
        local.add(ascii.encode(data['token'] as String));
        await local.flush();
        final result = tls
            ? await SecureSocket.secure(local, host: url.host, context: CertificateTrust.contextFor(url.host))
            : local;
        socket = result;
        if (cancelled || token != data['token']) throw const SocketException('Connection cancelled.');
        _sockets.add(result);
        unawaited(
          result.done.then<void>(
            (_) => _sockets.remove(result),
            onError: (Object e) {
              _sockets.remove(result);
            },
          ),
        );
        return result;
      } catch (_) {
        socket?.destroy();
        rethrow;
      }
    }

    return ConnectionTask.fromSocket(Future<Socket>(dial), () {
      cancelled = true;
      socket?.destroy();
    });
  }

  Future<void> probe() async {
    final client = HttpClient()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = (uri, _, _) async => connect(uri);
    try {
      final req = await client.getUrl(url).timeout(const Duration(seconds: 15));
      req.followRedirects = false;
      final response = await req.close().timeout(const Duration(seconds: 18));
      if (response.statusCode >= 500) throw const HttpException('Server error');
      if (tail) state = (await engine({'op': 'status', 'token': token}))['state'] as String;
    } finally {
      client.close(force: true);
    }
  }
}

class PrivateNetworks {
  static const _key = 'private_connections_v1';

  static final routes = <String, PrivateRoute>{};
  static bool locked = false;
  static final _writes = SerialFutureQueue();
  static Timer? _checkpoint;
  static void _schedule() {
    _checkpoint?.cancel();
    if (routes.values.any((r) => r.tail && r.enabled)) {
      _checkpoint = Timer(const Duration(minutes: 1), () async {
        try {
          for (final r in routes.values.toList()) {
            if (!r.tail || !r.enabled || r.token == null) continue;
            final data = await engine({'op': 'status', 'token': r.token});
            final state = data['state'] as String;
            if (data['ready'] == true && state != r.state) {
              await _writes.run(() async {
                if (routes[r.url.host] != r) return;
                final previous = r.state;
                r.state = state;
                try {
                  await _save(r);
                } catch (_) {
                  r.state = previous;
                  rethrow;
                }
              });
            }
          }
        } catch (_) {
          // A temporarily locked vault or suspended network will be retried.
        } finally {
          _schedule();
        }
      });
    }
  }

  static Future<void> restore() async {
    final index = SharedPreferencesAsync();
    final sealed = await index.getString(_key);
    if (sealed == null) return;
    locked = true;
    try {
      if (!CredentialVault.isProtected(sealed)) return;
      final data = await CredentialVault.reveal(sealed);
      if (data == null) return;
      final items = (jsonDecode(data) as List).cast<Json>().map(PrivateRoute.restore).toList();
      for (final r in items) {
        routes[r.url.host] = r;
      }
      locked = false;
      _schedule();
      for (final r in items.where((r) => r.enabled)) {
        unawaited(r.start().then<void>((_) {}, onError: (Object _) {}));
      }
    } catch (_) {
      locked = true;
    }
  }

  static PrivateRoute? forUri(Uri uri) {
    if (locked) throw const SocketException('Unlock private connection storage first.');
    return routes[uri.host];
  }

  static Future<void> save(PrivateRoute r, {bool remove = false}) => _writes.run(() => _save(r, remove: remove));

  static Future<void> _save(PrivateRoute r, {bool remove = false}) async {
    if (locked) throw const FormatException('Unlock private connection storage first.');
    final next = {...routes, r.url.host: r};
    if (remove) next.remove(r.url.host);
    final index = SharedPreferencesAsync();
    if (next.isEmpty) {
      await index.remove(_key);
    } else {
      await index.setString(_key, await CredentialVault.protect(jsonEncode(next.values.toList())));
    }
    final old = routes[r.url.host];
    routes
      ..clear()
      ..addAll(next);
    _schedule();
    if (old != null && (old != r || remove || !r.enabled)) await old.stop();
  }
}
