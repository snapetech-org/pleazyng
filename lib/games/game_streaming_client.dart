import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../i18n/strings.g.dart';
import '../utils/platform_detector.dart';

import 'game_models.dart';
import 'gamestream/client.dart';
import 'tv_steam.dart';

enum GameClientFailure { unavailable, pairingRequired, timedOut, cancelled, network, busy, trustStore }

class GameClientException implements Exception {
  const GameClientException(this.failure);
  final GameClientFailure failure;
}

class GameClientCapabilities {
  const GameClientCapabilities({
    required this.available,
    this.inlinePairing = false,
    this.library = false,
    this.embeddedSurface = false,
    this.internetTunnel = false,
    this.canForgetTrust = false,
  });
  const GameClientCapabilities.unavailable() : this(available: false);

  final bool available, inlinePairing, library, embeddedSurface, internetTunnel, canForgetTrust;
}

/// Native engines run inside Pleazyng. Missing engines never launch another app.
abstract class GameStreamingClient {
  Future<GameClientCapabilities> capabilities(GameHost host);
  Future<void> pair(GameHost host, String pin);
  Future<List<StreamGame>> games(GameHost host);
  Future<void> open(GameHost host, {required StreamGame game, bool touchControls = true, bool pyrowave = false});
  void cancel();
}

class NativeGameStreamingClient implements GameStreamingClient {
  static const channel = MethodChannel('com.plezy/games');
  int _generation = 0;
  final _gameStream = DirectGameStreamClient();

  Future<GameClientCapabilities> protocolCapabilities(GameProtocol protocol) =>
      _capabilities({'protocol': protocol.name});

  Map<String, Object?> _host(GameHost host) => {
    'protocol': host.protocol.name,
    'hostId': host.id,
    'hostName': host.name,
    'address': host.address,
    'port': host.port,
  };

  @override
  Future<GameClientCapabilities> capabilities(GameHost host) => _capabilities(_host(host));

  Future<GameClientCapabilities> _capabilities(Map<String, Object?> arguments) async {
    final generation = _generation;
    if ((!Platform.isAndroid || PlatformDetector.isTizenBuild()) &&
        arguments['protocol'] == GameProtocol.gameStream.name) {
      final available = await DirectGameStreamClient.available();
      if (available && generation == _generation) {
        return const GameClientCapabilities(
          available: true,
          inlinePairing: true,
          library: true,
          embeddedSurface: true,
          canForgetTrust: true,
        );
      }
      if (generation != _generation) return const GameClientCapabilities.unavailable();
    }
    if (PlatformDetector.isWebOSBuild() || PlatformDetector.isTizenBuild()) {
      final available = arguments['protocol'] == GameProtocol.steam.name && await TvSteam.available();
      if (available && generation == _generation) {
        return const GameClientCapabilities(
          available: true,
          inlinePairing: true,
          library: true,
          embeddedSurface: true,
          internetTunnel: true,
          canForgetTrust: true,
        );
      }
      return const GameClientCapabilities.unavailable();
    }
    try {
      final result = await channel
          .invokeMapMethod<String, dynamic>('capabilities', arguments)
          .timeout(const Duration(seconds: 5));
      if (generation != _generation) return const GameClientCapabilities(available: false);
      return GameClientCapabilities(
        available: result?['available'] == true,
        inlinePairing: result?['inlinePairing'] == true,
        library: result?['library'] == true,
        embeddedSurface: result?['embeddedSurface'] == true,
        internetTunnel: result?['internetTunnel'] == true,
        canForgetTrust: result?['canForgetTrust'] == true,
      );
    } on PlatformException {
      return const GameClientCapabilities(available: false);
    } on MissingPluginException {
      return const GameClientCapabilities(available: false);
    } on TimeoutException {
      return const GameClientCapabilities(available: false);
    } on TypeError {
      return const GameClientCapabilities(available: false);
    }
  }

  Future<T?> _invoke<T>(String method, Map<String, Object?> arguments, Duration timeout) async {
    final generation = _generation;
    try {
      final value = await channel.invokeMethod<T>(method, arguments).timeout(timeout);
      if (generation != _generation) throw const GameClientException(GameClientFailure.cancelled);
      return value;
    } on TimeoutException {
      cancel();
      throw const GameClientException(GameClientFailure.timedOut);
    } on MissingPluginException {
      throw const GameClientException(GameClientFailure.unavailable);
    } on PlatformException catch (error) {
      throw GameClientException(switch (error.code) {
        'PAIRING_REQUIRED' => GameClientFailure.pairingRequired,
        'CANCELLED' => GameClientFailure.cancelled,
        'BUSY' => GameClientFailure.busy,
        'NETWORK' => GameClientFailure.network,
        'TRUST_STORE' => GameClientFailure.trustStore,
        _ => GameClientFailure.unavailable,
      });
    }
  }

  @override
  Future<void> pair(GameHost host, String pin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) throw const GameClientException(GameClientFailure.unavailable);
    final generation = _generation;
    if (_directMoonlight(host) && await DirectGameStreamClient.available()) {
      if (generation != _generation) throw const GameClientException(GameClientFailure.cancelled);
      return _gameStream.pair(host, pin, () => _generation == generation);
    }
    if (_tvSteam(host)) {
      if (generation != _generation) throw const GameClientException(GameClientFailure.cancelled);
      return TvSteam.pair(host, pin, () => _generation == generation);
    }
    if (generation != _generation) throw const GameClientException(GameClientFailure.cancelled);
    if (await _invoke<bool>('pair', {..._host(host), 'pin': pin}, const Duration(seconds: 90)) != true) {
      throw const GameClientException(GameClientFailure.pairingRequired);
    }
  }

  Future<void> forgetTrust(GameHost host) async {
    if (_directMoonlight(host) && await DirectGameStreamClient.available()) {
      return _gameStream.forget(host);
    }
    if (_tvSteam(host)) return TvSteam.forget(host.id);
    if (await _invoke<bool>('forget', _host(host), const Duration(seconds: 15)) != true) {
      throw const GameClientException(GameClientFailure.trustStore);
    }
  }

  @override
  Future<List<StreamGame>> games(GameHost host) async {
    final generation = _generation;
    if (_directMoonlight(host) && await DirectGameStreamClient.available()) {
      if (generation != _generation) throw const GameClientException(GameClientFailure.cancelled);
      final games = await _gameStream.games(host);
      if (generation != _generation) throw const GameClientException(GameClientFailure.cancelled);
      return games;
    }
    final List<dynamic>? rows;
    if (_tvSteam(host)) {
      await TvSteam.requireTrust(host.id);
      rows = const [];
    } else {
      rows = await _invoke<List<dynamic>>('games', _host(host), const Duration(seconds: 30));
    }
    final games = (rows ?? [])
        .take(2000)
        .map(
          (row) => StreamGame(
            hostKey: host.key,
            id: (row as Map)['id'].toString(),
            name: row['name'] as String,
            hdr: row['hdr'] == true,
          ),
        )
        .toList();
    if (generation != _generation) throw const GameClientException(GameClientFailure.cancelled);
    if (host.protocol == GameProtocol.steam) {
      games.insert(0, StreamGame(hostKey: host.key, id: '0', name: t.games.steamLibrary));
    }
    return games;
  }

  @override
  Future<void> open(GameHost host, {required StreamGame game, bool touchControls = true, bool pyrowave = false}) async {
    if (game.hostKey != host.key) throw const GameClientException(GameClientFailure.unavailable);
    final ok = await _invoke<bool>('open', {
      ..._host(host),
      'appId': game.id,
      'appName': game.name,
      'touchControls': touchControls,
      'pyrowave': pyrowave,
      'hdr': game.hdr,
      'connecting': t.games.connecting,
      'error': t.games.unavailable,
      'disconnect': t.games.disconnect,
      'menu': t.games.streamControls,
      'touchLabel': t.games.touchControls,
      'touchDescription': t.games.touchDescription,
      'ok': t.common.ok,
      'cancel': t.common.cancel,
    }, const Duration(seconds: 10));
    if (ok != true) throw const GameClientException(GameClientFailure.unavailable);
  }

  @override
  void cancel() {
    _generation++;
    _gameStream.cancel();
    if (PlatformDetector.isWebOSBuild() || PlatformDetector.isTizenBuild()) {
      unawaited(TvSteam.cancel());
    } else {
      unawaited(channel.invokeMethod<void>('cancel').catchError((Object _) {}));
    }
  }

  static bool _tvSteam(GameHost host) =>
      host.protocol == GameProtocol.steam && (PlatformDetector.isWebOSBuild() || PlatformDetector.isTizenBuild());

  static bool _directMoonlight(GameHost host) =>
      host.protocol == GameProtocol.gameStream && (!Platform.isAndroid || PlatformDetector.isTizenBuild());
}
