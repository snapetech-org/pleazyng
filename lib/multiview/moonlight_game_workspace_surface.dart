import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../games/game_models.dart';
import '../games/steam_stream_preferences.dart';
import '../i18n/strings.g.dart';
import '../screens/games/game_stream_status.dart';
import '../widgets/fold_regions.dart';
import '../widgets/app_icon.dart';

const moonlightGamePlatformViewType = 'com.plezy/games/moonlight_stream';

class MoonlightGameWorkspaceSession {
  static MoonlightGameWorkspaceSession? _activeWorkspaceSession;
  static final _random = Random.secure();

  MoonlightGameWorkspaceSession({
    required this.host,
    required this.game,
    required this.touchControls,
    this.quality = MoonlightStreamQuality.receiverDefault,
    this.codec = MoonlightStreamCodec.automatic,
    this.audio = MoonlightStreamAudio.receiverDefault,
    this.allowHdr = false,
    this.playHostAudio = false,
    this.onFirstConnection,
  }) {
    if (hasActiveSession) throw StateError('Moonlight allows one live GameStream session at a time');
    _activeWorkspaceSession = this;
  }

  static bool get hasActiveSession => _activeWorkspaceSession != null;
  final GameHost host;
  final StreamGame game;
  final bool touchControls, allowHdr, playHostAudio;
  final MoonlightStreamQuality quality;
  final MoonlightStreamCodec codec;
  final MoonlightStreamAudio audio;
  final VoidCallback? onFirstConnection;
  final sessionState = ValueNotifier('connecting');
  final _generation = ValueNotifier(0);
  final _surfaceKey = GlobalKey();
  final _sessionId = List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  MethodChannel? _channel;
  Future<void>? _nativeStop;
  Future<void>? _retirement;
  int _stateVersion = 0;
  bool _audioEnabled = false, _inputEnabled = false;
  bool _disposed = false, _changing = false;
  bool _reportedFrame = false, _compatibility = false;

  static String channelNameForViewId(int viewId) => 'com.plezy/games/moonlight_stream/$viewId';

  Map<String, Object?> get creationParams => {
    'sessionKey': '$_sessionId-${_generation.value}',
    'hostId': host.id,
    'address': host.address,
    'port': host.port,
    'appId': game.id,
    'appName': game.name,
    'hostName': host.name,
    'hdr': game.hdr,
    'allowHdr': allowHdr,
    'touchControls': touchControls,
    'compatibility': _compatibility,
    ...quality.nativeArguments,
    'codec': codec.name,
    'audioChannels': audio.channels,
    'playHostAudio': playHostAudio,
    'connectingLabel': t.games.connecting,
    'failedLabel': t.games.streamConnectHelp,
    'inputUnavailableLabel': t.games.inputUnavailable,
  };

  void attachPlatformView(int id, {int? generation}) {
    final channel = MethodChannel(channelNameForViewId(id));
    if (_disposed || (generation != null && generation != _generation.value)) {
      unawaited(channel.invokeMethod<void>('disconnect').catchError((Object _) {}));
      return;
    }
    _channel?.setMethodCallHandler(null);
    _channel = channel;
    final replayVersion = _stateVersion;
    channel.setMethodCallHandler((call) async {
      if (!_disposed &&
          !_changing &&
          _channel == channel &&
          call.method == 'sessionState' &&
          call.arguments is String) {
        _stateVersion++;
        _updateState(call.arguments as String);
      }
      return null;
    });
    unawaited(_invoke('setAudioEnabled', {'enabled': _audioEnabled}));
    unawaited(_invoke('setInputEnabled', {'enabled': _inputEnabled}));
    unawaited(
      channel
          .invokeMethod<String>('getSessionState')
          .then((state) {
            if (!_disposed && !_changing && _channel == channel && _stateVersion == replayVersion && state != null) {
              _updateState(state);
            }
          })
          .catchError((Object _) {}),
    );
  }

  void _updateState(String state) {
    if ((state == 'failed:video' || state == 'failed:audio') && !_compatibility) {
      unawaited(reconnect(compatible: true));
      return;
    }
    sessionState.value = state;
    if (state == 'playing' && !_reportedFrame) {
      _reportedFrame = true;
      onFirstConnection?.call();
    }
  }

  Future<void> setAudioEnabled(bool enabled) async {
    _audioEnabled = enabled;
    await _invoke('setAudioEnabled', {'enabled': enabled});
  }

  Future<void> setInputEnabled(bool enabled) async {
    _inputEnabled = enabled;
    await _invoke('setInputEnabled', {'enabled': enabled});
  }

  Future<void> _invoke(String method, [Map<String, Object?>? arguments]) async {
    try {
      if (!_disposed) await _channel?.invokeMethod<void>(method, arguments).timeout(const Duration(seconds: 4));
    } on PlatformException {
      // The attached native view can retire during a workspace ownership update.
    } on MissingPluginException {
      // The callback may target an already detached view.
    } on TimeoutException {
      // The native stream retains authority over its own timeout state.
    }
  }

  Future<String?> performance() async {
    try {
      if (!_disposed) return await _channel?.invokeMethod<String>('getPerformance').timeout(const Duration(seconds: 3));
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } on TimeoutException {
      return null;
    }
    return null;
  }

  Future<void> _stopNative() {
    final channel = _channel;
    if (channel == null) return Future.value();
    return _nativeStop ??= () async {
      try {
        await channel.invokeMethod<void>('disconnect');
      } on MissingPluginException {
        // The native channel is removed only after teardown or after a rebind.
        if (channel != _channel) rethrow;
      } catch (_) {
        _nativeStop = null;
        rethrow;
      }
    }();
  }

  Future<void> reconnect({bool compatible = false}) async {
    if (_disposed || _changing) return;
    _changing = true;
    sessionState.value = 'reconnecting';
    try {
      await _stopNative().timeout(const Duration(seconds: 14));
      if (_disposed) return;
      _channel?.setMethodCallHandler(null);
      _channel = null;
      _nativeStop = null;
      _compatibility = compatible;
      sessionState.value = 'connecting';
      _generation.value++;
    } catch (_) {
      if (!_disposed) sessionState.value = 'failed:stopping';
    } finally {
      _changing = false;
    }
  }

  Future<void> disconnect() async {
    if (_disposed || _changing) return;
    _changing = true;
    sessionState.value = 'disconnecting';
    try {
      await _stopNative().timeout(const Duration(seconds: 14));
      if (!_disposed) sessionState.value = 'disconnected';
    } catch (_) {
      if (!_disposed) sessionState.value = 'failed:stopping';
    } finally {
      _changing = false;
    }
  }

  Widget workspaceSurface() => _MoonlightGameSurface(key: _surfaceKey, session: this);

  Future<void> retire() => _retirement ??= _retire();

  Future<void> _retire() async {
    _disposed = true;
    sessionState.dispose();
    _generation.dispose();
    try {
      await _stopNative();
    } catch (_) {
      // The native factory remains the authority on whether its slot is free.
    } finally {
      _channel?.setMethodCallHandler(null);
      _channel = null;
      if (identical(_activeWorkspaceSession, this)) _activeWorkspaceSession = null;
    }
  }

  void dispose() => unawaited(retire());
}

class _MoonlightGameSurface extends StatelessWidget {
  const _MoonlightGameSurface({super.key, required this.session});
  final MoonlightGameWorkspaceSession session;

  Future<void> _details(BuildContext context) async {
    final performance = await session.performance();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.games.moonlightStreamDetails),
        scrollable: true,
        content: Text(performance?.isNotEmpty == true ? performance! : t.games.streamMetricsUnavailable),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t.common.close))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FoldRegionBuilder(
    builder: (context, regions) {
      final usable = regions.usable(width: 220, height: 150);
      final video = usable.length > 1 ? usable.first : regions.largest;
      final controls = usable.length > 1 ? usable.last : video;
      return Stack(
        fit: StackFit.expand,
        children: [
          regions.place(
            context,
            video,
            ValueListenableBuilder<int>(
              valueListenable: session._generation,
              builder: (_, generation, _) => AndroidView(
                key: ValueKey(generation),
                viewType: moonlightGamePlatformViewType,
                creationParams: session.creationParams,
                creationParamsCodec: const StandardMessageCodec(),
                onPlatformViewCreated: (id) => session.attachPlatformView(id, generation: generation),
              ),
            ),
          ),
          regions.place(
            context,
            controls,
            ValueListenableBuilder<String>(
              valueListenable: session.sessionState,
              builder: (context, state, _) => state == 'playing'
                  ? Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: IconButton.filledTonal(
                        tooltip: t.games.streamDetails,
                        onPressed: () => unawaited(_details(context)),
                        icon: const AppIcon(Symbols.monitoring_rounded),
                      ),
                    )
                  : GameStreamStatus(
                      state: state,
                      gameName: session.game.name,
                      computerName: session.host.name,
                      showSteamBadge: false,
                      onReconnect: () => unawaited(session.reconnect()),
                      onDisconnect: () => unawaited(session.disconnect()),
                    ),
            ),
          ),
        ],
      );
    },
  );
}
