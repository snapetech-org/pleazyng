import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:video_player_drm/webos_video_plane.dart';

import '../services/video_decode_capabilities.dart';
import '../utils/apple_store_profile.dart';
import '../utils/platform_detector.dart';
import 'game_models.dart';
import 'game_streaming_client.dart';

/// TV clients keep Steam trust in the app's OS-backed credential store. The
/// receiver receives it only for the lifetime of a native connection.
abstract final class TvSteam {
  static MethodChannel get _control => PlatformDetector.isTizenBuild()
      ? const MethodChannel(appleStoreRestricted ? '' : 'com.plezy/games/steam_receiver')
      : const MethodChannel('com.plezy/games/webos_steam');
  static const _storage = FlutterSecureStorage();
  static const _pairWait = Duration(milliseconds: 150);
  static bool _pairing = false;

  static String _key(String id) => 'games/${PlatformDetector.isTizenBuild() ? 'tizen' : 'webos'}/steam/$id';

  static Future<bool> available() async {
    try {
      return await _control.invokeMethod<bool>('available').timeout(const Duration(seconds: 3)) == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  static Future<String> _resolve(String address) async {
    try {
      final addresses = await InternetAddress.lookup(address).timeout(const Duration(seconds: 5));
      final ip = addresses.where((ip) => ip.type == InternetAddressType.IPv4).firstOrNull ?? addresses.firstOrNull;
      if (ip == null || ip.isMulticast || ip.address == '0.0.0.0' || ip.address == '::') {
        throw const GameClientException(GameClientFailure.network);
      }
      return ip.address;
    } on SocketException {
      throw const GameClientException(GameClientFailure.network);
    } on TimeoutException {
      throw const GameClientException(GameClientFailure.timedOut);
    }
  }

  static Future<void> pair(GameHost host, String pin, bool Function() current) async {
    if (_pairing) throw const GameClientException(GameClientFailure.busy);
    _pairing = true;
    try {
      final address = await _resolve(host.address);
      if (!current()) throw const GameClientException(GameClientFailure.cancelled);
      await _control
          .invokeMethod<void>('pair', {'hostId': host.id, 'address': address, 'port': host.port, 'pin': pin})
          .timeout(const Duration(seconds: 3));
      final wait = Stopwatch()..start();
      while (current() && wait.elapsed < const Duration(seconds: 85)) {
        final trust = await _control.invokeMapMethod<String, dynamic>('pairResult').timeout(const Duration(seconds: 3));
        if (trust != null) {
          if (!current()) throw const GameClientException(GameClientFailure.cancelled);
          final key = trust['key'] as Uint8List;
          try {
            await _storage.write(
              key: _key(host.id),
              value: jsonEncode({'device': trust['device'], 'user': trust['user'], 'key': base64Encode(key)}),
            );
          } on PlatformException {
            throw const GameClientException(GameClientFailure.trustStore);
          } finally {
            key.fillRange(0, key.length, 0);
          }
          return;
        }
        await Future<void>.delayed(_pairWait);
      }
      throw GameClientException(current() ? GameClientFailure.timedOut : GameClientFailure.cancelled);
    } on PlatformException catch (error) {
      throw GameClientException(switch (error.code) {
        'PAIRING_REQUIRED' => GameClientFailure.pairingRequired,
        'BUSY' => GameClientFailure.busy,
        'CANCELLED' => GameClientFailure.cancelled,
        _ => GameClientFailure.unavailable,
      });
    } on MissingPluginException {
      throw const GameClientException(GameClientFailure.unavailable);
    } on TimeoutException {
      throw const GameClientException(GameClientFailure.timedOut);
    } finally {
      await cancel();
      _pairing = false;
    }
  }

  static Future<void> cancel() async {
    try {
      await _control.invokeMethod<void>('cancelPair').timeout(const Duration(seconds: 2));
    } catch (_) {
      // The native runtime also applies its own connect and pairing deadline.
    }
  }

  static Future<Map<String, dynamic>> _trust(String id) async {
    try {
      final stored = await _storage.read(key: _key(id));
      if (stored == null) throw const GameClientException(GameClientFailure.pairingRequired);
      final trust = jsonDecode(stored) as Map<String, dynamic>;
      final key = base64Decode(trust['key'] as String);
      if (trust['device'] is! String || trust['user'] is! String || key.length != 32) {
        throw const FormatException('Invalid webOS Steam trust');
      }
      trust['key'] = key;
      return trust;
    } on PlatformException {
      throw const GameClientException(GameClientFailure.trustStore);
    } on FormatException {
      throw const GameClientException(GameClientFailure.trustStore);
    } on TypeError {
      throw const GameClientException(GameClientFailure.trustStore);
    }
  }

  static Future<void> requireTrust(String id) async {
    final trust = await _trust(id);
    (trust['key'] as Uint8List).fillRange(0, 32, 0);
  }

  static Future<void> forget(String id) async {
    if (_pairing) throw const GameClientException(GameClientFailure.busy);
    try {
      await _storage.delete(key: _key(id));
    } on PlatformException {
      throw const GameClientException(GameClientFailure.trustStore);
    }
  }

  static Future<Map<String, dynamic>> create(MethodChannel receiver, Map<String, Object?> args) async {
    final address = await _resolve(args['address'] as String);
    final trust = await _trust(args['hostId'] as String);
    String? window;
    try {
      if (PlatformDetector.isTizenBuild() || args['controllerOnly'] == true) {
        final result = await receiver.invokeMapMethod<String, dynamic>('create', {
          ...args,
          'address': address,
          'trust': trust,
        });
        if (result?['id'] is! int) throw StateError('TV game receiver unavailable');
        return result!;
      }
      var hdr10 = false;
      if (args['allowHdr'] == true && args['allowHevc'] == true) {
        try {
          await VideoDecodeCapabilities.getInstance().timeout(const Duration(seconds: 1));
          hdr10 = VideoDecodeCapabilities.webosNativeHdr10('webos');
        } on TimeoutException {
          // Leave the conventional SDR receiver eligible when the probe stalls.
        }
      }
      window = await WebOSVideoPlane.windows.invokeMethod<String>('create', const {});
      if (window == null || window.isEmpty || window == 'invalid') throw StateError('LG game video window unavailable');
      final result = await receiver.invokeMapMethod<String, dynamic>('create', {
        ...args,
        'address': address,
        'windowId': window,
        'displayHdr10': hdr10,
        'trust': trust,
      });
      if (result?['id'] is! int) throw StateError('LG game receiver unavailable');
      return {...result!, 'windowId': window};
    } catch (_) {
      if (window != null) await releaseWindow(window);
      rethrow;
    } finally {
      (trust['key'] as Uint8List).fillRange(0, 32, 0);
    }
  }

  static Future<void> releaseWindow(String window) async {
    if (window.isEmpty || window == 'invalid') return;
    try {
      await WebOSVideoPlane.windows.invokeMethod<void>('dispose', {'windowId': window});
    } on PlatformException {
      // The engine can destroy the exported window with the app.
    } on MissingPluginException {
      // The engine can destroy the exported window with the app.
    }
  }

  static Future<void> stop(MethodChannel channel) async {
    final wait = Stopwatch()..start();
    while (wait.elapsed < const Duration(seconds: 5)) {
      if (await channel.invokeMethod<bool>('disconnect').timeout(const Duration(seconds: 1)) == true) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw PlatformException(code: 'STREAM_STOP_PENDING');
  }
}
