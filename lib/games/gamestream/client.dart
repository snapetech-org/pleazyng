import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:video_player_drm/webos_video_plane.dart';

import '../../utils/platform_detector.dart';
import '../../utils/apple_store_profile.dart';
import '../../services/video_decode_capabilities.dart';
import '../game_models.dart';
import '../game_streaming_client.dart';
import '../tv_steam.dart';
import 'control.dart';
import 'identity.dart';
import 'stream_request.dart';

/// Owns a PIN handshake and the platform-independent authenticated host
/// control. The chosen platform creates and owns the native media session.
class DirectGameStreamClient {
  static const receiver = MethodChannel('com.plezy/games/moonlight_receiver');
  static const _desktopReceiver = MethodChannel(appleStoreRestricted ? '' : 'com.plezy/games/steam_receiver');
  static const _storage = FlutterSecureStorage();
  static const _tvStorage = MethodChannel('com.plezy/credential_keys');
  static const _tvOS = bool.fromEnvironment('TVOS_BUILD');

  static Future<String?> _read(String key) =>
      _tvOS ? _tvStorage.invokeMethod<String>('read', {'key': key}) : _storage.read(key: key);

  static Future<void> _write(String key, String value) => _tvOS
      ? _tvStorage.invokeMethod<void>('write', {'key': key, 'value': value})
      : _storage.write(key: key, value: value);

  static Future<void> _delete(String key) =>
      _tvOS ? _tvStorage.invokeMethod<void>('delete', {'key': key}) : _storage.delete(key: key);
  GameStreamControl? _operation;

  static String _trustKey(GameHost host) => 'games/moonlight/${host.id.toLowerCase()}';

  // Apple shares the native presentation/session owner with the Steam receiver.
  // The Tizen adapter polls its embedded-library session state.
  static bool get usesPolling => PlatformDetector.isTizenBuild();
  static MethodChannel get _nativeReceiver => usesPolling ? receiver : _desktopReceiver;

  static Future<bool> available() async {
    if (Platform.isAndroid && !PlatformDetector.isTizenBuild()) return false;
    if (PlatformDetector.isWebOSBuild()) return TvSteam.available();
    try {
      return await _nativeReceiver
              .invokeMethod<bool>(usesPolling ? 'available' : 'availableMoonlight')
              .timeout(const Duration(seconds: 3)) ==
          true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  void cancel() => _operation?.close();

  Future<T> _run<T>(GameStreamControl operation, Future<T> Function() action) async {
    if (_operation != null) throw const GameClientException(GameClientFailure.busy);
    _operation = operation;
    try {
      return await action();
    } on TimeoutException {
      throw const GameClientException(GameClientFailure.timedOut);
    } on HandshakeException {
      throw const GameClientException(GameClientFailure.pairingRequired);
    } on SocketException {
      throw const GameClientException(GameClientFailure.network);
    } on StateError {
      throw const GameClientException(GameClientFailure.pairingRequired);
    } on FormatException {
      throw const GameClientException(GameClientFailure.pairingRequired);
    } finally {
      operation.close();
      _operation = null;
    }
  }

  Future<void> pair(GameHost host, String pin, bool Function() current) async {
    final identity = await compute((_) => GameStreamIdentity.generate(), null);
    if (!current()) throw const GameClientException(GameClientFailure.cancelled);
    final operation = GameStreamControl(host, identity);
    final trust = await _run(operation, () => operation.pair(pin));
    if (!current()) throw const GameClientException(GameClientFailure.cancelled);
    try {
      await _write(_trustKey(host), trust.encode());
    } on PlatformException {
      throw const GameClientException(GameClientFailure.trustStore);
    }
  }

  static Future<GameStreamControl> _open(GameHost host) async {
    try {
      final encoded = await _read(_trustKey(host));
      if (encoded == null) throw const GameClientException(GameClientFailure.pairingRequired);
      final trust = GameStreamTrust.decode(encoded);
      return GameStreamControl(host, trust.identity, pinned: trust.server);
    } on PlatformException {
      throw const GameClientException(GameClientFailure.trustStore);
    } on FormatException {
      throw const GameClientException(GameClientFailure.trustStore);
    }
  }

  Future<List<StreamGame>> games(GameHost host) async {
    final operation = await _open(host);
    return _run(operation, operation.games);
  }

  Future<void> forget(GameHost host) async {
    if (_operation != null) throw const GameClientException(GameClientFailure.busy);
    try {
      await _delete(_trustKey(host));
    } on PlatformException {
      throw const GameClientException(GameClientFailure.trustStore);
    }
  }

  static Future<Map<String, dynamic>> create(GameHost host, Map<String, Object?> args) async {
    final app = args['appId'] as String;
    if (!RegExp(r'^[0-9]{1,10}$').hasMatch(app)) throw const FormatException('Invalid GameStream app');
    var displayHdr10 = false;
    List<String>? decoderCodecs;
    if (PlatformDetector.isWebOSBuild()) {
      await VideoDecodeCapabilities.getInstance().timeout(const Duration(seconds: 3));
      displayHdr10 = VideoDecodeCapabilities.webosNativeHdr10('webos');
      decoderCodecs = VideoDecodeCapabilities.webosDirectPlayContainers.values
          .expand((value) => value)
          .toSet()
          .toList();
    }
    final capabilities = await _nativeReceiver
        .invokeMapMethod<String, dynamic>('moonlightCapabilities', {
          ...args,
          'displayHdr10': displayHdr10,
          'decoderCodecs': ?decoderCodecs,
        })
        .timeout(const Duration(seconds: 5));
    final request = GameStreamRequest(args, capabilities ?? const {});
    final operation = await _open(host);
    String? window;
    Map<String, Object>? launch;
    try {
      if (PlatformDetector.isWebOSBuild()) {
        window = await WebOSVideoPlane.windows.invokeMethod<String>('create', const {});
        if (window == null || window.isEmpty || window == 'invalid') {
          throw StateError('LG game video window unavailable');
        }
      }
      launch = await operation.launch(
        app,
        width: request.width,
        height: request.height,
        fps: request.fps,
        audioChannels: request.channels,
        controllerCount: request.controllers,
        hdr10: request.hdr10,
        playHostAudio: args['playHostAudio'] == true,
      );
      final result = await _nativeReceiver.invokeMapMethod<String, dynamic>('createMoonlight', {
        ...args,
        ...request.nativeArguments,
        'displayHdr10': displayHdr10,
        'windowId': ?window,
        'launch': launch,
      });
      if (result?['id'] is! int) throw StateError('GameStream receiver unavailable');
      return {...result!, 'windowId': ?window};
    } catch (_) {
      if (window != null) await TvSteam.releaseWindow(window);
      rethrow;
    } finally {
      operation.close();
      if (launch?['key'] case final Uint8List key) key.fillRange(0, key.length, 0);
    }
  }
}
