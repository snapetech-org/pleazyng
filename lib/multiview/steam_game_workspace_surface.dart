import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:universal_gamepad/universal_gamepad.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:video_player_drm/webos_video_plane.dart';

import '../widgets/fold_regions.dart';
import '../utils/app_logger.dart';
import '../games/game_models.dart';
import '../games/gamestream/client.dart';
import '../games/game_stream_failure.dart';
import '../utils/platform_detector.dart';
import '../games/steam_internet_tunnel.dart';
import '../games/steam_input_profile.dart';
import '../games/steam_touch_layout.dart';
import '../screens/games/steam_touch_layout_dialog.dart';
import '../games/steam_controller_feedback.dart';
import '../games/steam_text.dart';
import '../screens/games/steam_text_input_dialog.dart';
import '../screens/games/steam_input_dialog.dart';
import '../games/steam_native_plane.dart';
import '../games/steam_stream_preferences.dart';
import '../games/steam_stream_metrics.dart';
import '../games/tv_steam.dart';
import '../services/gamepad_service.dart';
import '../screens/games/steam_stream_diagnostics.dart';
import '../screens/games/steam_touch_controls.dart';
import '../screens/games/game_stream_status.dart';
import '../utils/dialogs.dart';
import '../widgets/app_icon.dart';
import '../widgets/focusable_list_tile.dart';
import '../widgets/dialog_action_button.dart';
import '../utils/snackbar_helper.dart';
import '../utils/apple_store_profile.dart';
import '../focus/focusable_button.dart';
import '../i18n/strings.g.dart';
import 'workspace_game_input.dart';

enum SteamStreamShortcut { overlay, screenshot }

const _tvOSBuild = bool.fromEnvironment('TVOS_BUILD');

const steamGamePlatformViewType = appleStoreRestricted ? '' : 'com.plezy/games/steam_stream';

/// The workspace owns the native receiver, audio/input leases and transport.
/// Presentation widgets may disappear and reattach without retiring the stream.
class SteamGameWorkspaceSession {
  SteamGameWorkspaceSession({
    required this.host,
    required this.game,
    required this.touchControls,
    this.controllerOnly = false,
    this.touchOpacity = 100,
    this.swapTouchSides = false,
    this.controllerRumble = true,
    this.motionController = false,
    this.pyrowave = false,
    this.playHostAudio = false,
    this.allowHdr = false,
    this.quality = SteamStreamQuality.balanced,
    this.codec = SteamStreamCodec.automatic,
    this.moonlightCodec = MoonlightStreamCodec.automatic,
    this.moonlightAudio = MoonlightStreamAudio.receiverDefault,
    this.controllerCount = 1,
    this.audio = SteamStreamAudio.stereo,
    this.onFirstFrame,
    SteamInternetTunnel? internetTunnel,
    this.connectInternet,
    this.connectRelay,
    SteamInputProfile? inputProfile,
    this.persistInputProfile,
    SteamTouchLayout? touchLayout,
    this.persistTouchLayout,
  }) {
    _inputProfile = inputProfile ?? SteamInputProfile.defaults();
    _touchLayout = touchLayout ?? SteamTouchLayout();
    _mappingReady = _inputProfile.isDefault;
    _setTunnel(internetTunnel);
    if (![50, 65, 85, 100].contains(touchOpacity)) throw ArgumentError.value(touchOpacity, 'touchOpacity');
    if (controllerCount < 1 || controllerCount > 4) throw ArgumentError.value(controllerCount, 'controllerCount');
    GamepadService.instance.workspaceInputAvailable.addListener(_inputAvailabilityChanged);
    _inputBinding = WorkspaceGameInputBinding(
      onEvent: handleInput,
      onNativeKeyEvent: handleNativeKey,
      onInputReset: (reason) {
        // The connection event releases that device only; focus/lease changes
        // still neutralize every seat and keyboard key.
        if (reason != WorkspaceGameInputResetReason.controllerDisconnected) resetInput();
      },
    );
  }

  final GameHost host;
  final StreamGame game;
  final bool touchControls;
  final bool controllerOnly;
  final int touchOpacity;
  final bool swapTouchSides;
  final bool controllerRumble, motionController;
  late final _feedback = SteamControllerFeedbackSession(
    owner: _nativeOwner,
    rumble: controllerRumble,
    motion: motionController,
  );
  void _inputAvailabilityChanged() => unawaited(setInputEnabled(_inputEnabled));
  void _syncFeedback() => _feedback.update(_channel, _canInput);
  final bool pyrowave, playHostAudio;
  bool get moonlight => host.protocol == GameProtocol.gameStream;
  bool get _tvCompatibilityRetry => !moonlight && (PlatformDetector.isWebOSBuild() || PlatformDetector.isTizenBuild());
  bool get _pollsReceiver =>
      PlatformDetector.isWebOSBuild() ||
      PlatformDetector.isTizenBuild() ||
      (moonlight && DirectGameStreamClient.usesPolling);
  final bool allowHdr;
  final SteamStreamQuality quality;
  final SteamStreamCodec codec;
  final MoonlightStreamCodec moonlightCodec;
  final MoonlightStreamAudio moonlightAudio;
  final int controllerCount;
  final SteamStreamAudio audio;
  final VoidCallback? onFirstFrame;
  final Future<SteamInternetTunnel?> Function()? connectInternet, connectRelay;
  bool _relayRetried = false, _lowerQuality = false;
  Timer? _frameMonitor;
  SteamStreamMetrics? _frameSample;
  int? _stalledSinceUs;
  bool _readingFrameSample = false;
  SteamInternetTunnel? _tunnel;
  VoidCallback? _tunnelListener;
  final internetPath = ValueNotifier<SteamInternetPath?>(null);
  void _setTunnel(SteamInternetTunnel? tunnel) {
    final old = _tunnel;
    if (_tunnelListener != null) old?.path.removeListener(_tunnelListener!);
    old?.close();
    old?.path.dispose();
    _tunnel = tunnel;
    _tunnelListener = () {
      if (!_disposed) internetPath.value = tunnel?.path.value;
    };
    tunnel?.path.addListener(_tunnelListener!);
    internetPath.value = tunnel?.path.value;
    if (tunnel != null) {
      unawaited(
        tunnel.done.then((_) {
          if (!_disposed && !_restarting && identical(_tunnel, tunnel)) {
            unawaited(_invoke('disconnect'));
            _stateChanged('failed:relay');
          }
        }),
      );
    }
  }

  final Future<void> Function(SteamTouchLayout)? persistTouchLayout;
  late SteamTouchLayout _touchLayout;
  SteamTouchLayout get touchLayout => _touchLayout;
  Future<void> applyTouchLayout(SteamTouchLayout value) async {
    if (!current) throw StateError('Steam session retired');
    await persistTouchLayout?.call(value);
    if (!current) throw StateError('Steam session retired');
    _touchLayout = value;
    releaseTouchControls();
  }

  final Future<void> Function(SteamInputProfile)? persistInputProfile;
  late SteamInputProfile _inputProfile;
  SteamInputProfile get inputProfile => _inputProfile;
  bool get current => !_disposed && !_restarting;
  bool _mappingReady = false, _mappingBusy = false;
  int _mappingEpoch = 0;
  final mappingFailed = ValueNotifier(false);

  void _requireMappingCurrent(MethodChannel channel, int epoch) {
    if (!current || _channel != channel || _mappingEpoch != epoch || sessionState.value != 'playing') {
      throw StateError('Steam receiver changed');
    }
  }

  Future<void> _writeMapping(MethodChannel channel, int epoch, SteamInputProfile profile) async {
    for (var seat = 0; seat < controllerCount; seat++) {
      _requireMappingCurrent(channel, epoch);
      final accepted = await channel
          .invokeMethod<bool>('setControllerMapping', {'seat': seat, 'mapping': profile.seats[seat]})
          .timeout(const Duration(seconds: 3));
      _requireMappingCurrent(channel, epoch);
      if (accepted != true) throw StateError('Steam mapping rejected');
    }
  }

  /// All seats acknowledge before saving. Partial failures restore the previous
  /// mapping, and input stays disabled if its state cannot be established.
  Future<void> applyInputProfile(SteamInputProfile profile) async {
    final channel = _channel;
    if (_mappingBusy || channel == null) throw StateError('Steam mapping unavailable');
    final epoch = _mappingEpoch;
    _requireMappingCurrent(channel, epoch);
    _mappingBusy = true;
    final previous = _inputProfile;
    try {
      await withInputSuspended(() async {
        _mappingReady = false;
        try {
          await _writeMapping(channel, epoch, profile);
          await persistInputProfile?.call(profile);
          _requireMappingCurrent(channel, epoch);
          _inputProfile = profile;
          _mappingReady = true;
          mappingFailed.value = false;
        } catch (_) {
          try {
            await _writeMapping(channel, epoch, previous);
            _mappingReady = true;
          } catch (_) {
            if (current && _mappingEpoch == epoch) mappingFailed.value = true;
          }
          rethrow;
        }
      });
    } finally {
      _mappingBusy = false;
      if (current && _mappingEpoch != epoch && sessionState.value == 'playing') unawaited(_restoreMapping());
    }
  }

  Future<void> _restoreMapping() async {
    final channel = _channel;
    if (_mappingBusy || channel == null || _mappingReady) return;
    _mappingBusy = true;
    final epoch = _mappingEpoch;
    try {
      await _writeMapping(channel, epoch, _inputProfile);
      _mappingReady = true;
      mappingFailed.value = false;
    } catch (_) {
      if (current && _mappingEpoch == epoch) mappingFailed.value = true;
    } finally {
      _mappingBusy = false;
      if (current && _mappingEpoch == epoch) await setInputEnabled(_inputEnabled);
      if (current && _mappingEpoch != epoch && sessionState.value == 'playing') unawaited(_restoreMapping());
    }
  }

  bool _reportedFirstFrame = false;
  bool _surfaceAttached = false;
  int _receiverGeneration = 0;
  final String _nativeOwner = List.generate(
    16,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  Future<Map<String, dynamic>>? _receiver;
  String? _webosWindow;
  Timer? _webosPoll;
  bool _pollingWebos = false;
  Size _webosResolution = const Size(1920, 1080);
  static const _receiverChannel = MethodChannel(appleStoreRestricted ? '' : 'com.plezy/games/steam_receiver');
  bool _disposed = false;
  bool _restarting = false;
  int _stateRevision = 0;
  final ValueNotifier<int> surfaceGeneration = ValueNotifier(0);
  final ValueNotifier<double> streamAspectRatio = ValueNotifier(16 / 9);
  final ValueNotifier<bool> nativePresentation = ValueNotifier(false);
  final ValueNotifier<String> sessionState = ValueNotifier('connecting');
  final ValueNotifier<bool> inputAvailable = ValueNotifier(false);
  final ValueNotifier<int> inputResets = ValueNotifier(0);
  // Native state: unavailable, muted, starting, actively sending. Consent is
  // deliberately per-session and is never written to preferences.
  final ValueNotifier<int> microphoneState = ValueNotifier(1);
  Timer? _microphoneTimer;
  int _microphoneRevision = 0;
  bool _microphonePolling = false;
  bool _microphoneStarting = false;
  MethodChannel? _channel;
  bool _audioEnabled = false;
  bool _inputEnabled = false;
  int _inputSuspensions = 0;
  int _inputRevision = 0;
  int _nativeInputRevision = 0;
  bool get _canInput =>
      !_disposed &&
      !_restarting &&
      _surfaceAttached &&
      GamepadService.instance.workspaceInputAvailable.value &&
      _mappingReady &&
      _inputEnabled &&
      _inputSuspensions == 0 &&
      sessionState.value == 'playing';
  late final WorkspaceGameInputBinding _inputBinding;
  final GlobalKey _surfaceKey = GlobalKey();

  static String channelNameForViewId(int viewId) => 'com.plezy/games/steam_stream/$viewId';

  Map<String, Object?> get creationParams => {
    'sessionKey': '$_nativeOwner-$_receiverGeneration',
    'hostId': host.id,
    'hostKey': 'steam:${host.id}',
    'address': _tunnel == null ? host.address : '127.0.0.1',
    'port': _tunnel == null ? host.port : _tunnel!.ports[5],
    if (_tunnel != null)
      for (var i = 0; i < 6; i++) 'relayPort$i': _tunnel!.ports[i],
    'appId': game.id,
    'appName': game.name,
    'touchControls': controllerOnly || touchControls,
    'flutterTouchControls': true,
    'controllerOnly': controllerOnly,
    'touchOpacity': touchOpacity,
    'swapTouchSides': swapTouchSides,
    'motionController': motionController,
    'pyrowave': !controllerOnly && pyrowave && !(_tvCompatibilityRetry && _lowerQuality),
    if (moonlight) 'playHostAudio': playHostAudio,
    if (moonlight) 'moonlightCodec': moonlightCodec.name,
    'allowHdr': !controllerOnly && allowHdr && !(_tvCompatibilityRetry && _lowerQuality),
    ...(_lowerQuality ? SteamStreamQuality.balanced : quality).nativeArguments,
    if (_tunnel != null)
      'streamBitrateKbps': min(
        (_lowerQuality ? SteamStreamQuality.balanced : quality).bitrateKbps,
        _tunnel!.relayBitrateCeilingKbps,
      ),
    'allowHevc':
        (moonlight ? moonlightCodec != MoonlightStreamCodec.h264 : codec == SteamStreamCodec.automatic) &&
        !(_tvCompatibilityRetry && _lowerQuality),
    'controllerCount': controllerCount,
    'audioChannels': _tvCompatibilityRetry && _lowerQuality
        ? 2
        : moonlight
        ? moonlightAudio.channels
        : audio.channels,
    'touchLabel': t.games.touchControls,
    'connecting': t.games.connecting,
    'error': t.games.unavailable,
    'disconnected': t.games.disconnected,
  };

  Future<void> setAudioEnabled(bool enabled) async {
    _audioEnabled = enabled;
    await _invoke('setAudioEnabled', {'enabled': enabled});
  }

  Future<void> setInputEnabled(bool enabled) async {
    if (_disposed) return;
    _inputEnabled = enabled;
    await _refreshInputOwnership(reset: !enabled);
  }

  Future<void> _refreshInputOwnership({bool reset = false}) async {
    if (_disposed) return;
    final revision = ++_nativeInputRevision;
    final channel = _channel;
    final canInput = _canInput;
    if (!canInput) {
      muteMicrophone();
      _feedback.stop();
    }
    _inputBinding.setEnabled(canInput);
    inputAvailable.value = canInput;
    // Dispatch the current lease before waiting for any acknowledgement. An
    // older reset must never send its captured lease to a newer owner/receiver.
    await _invoke('setInputEnabled', {'enabled': canInput});
    if (_disposed || revision != _nativeInputRevision || _channel != channel) return;
    if (reset) {
      await _invoke('resetInput');
      if (_disposed || revision != _nativeInputRevision || _channel != channel) return;
    }
    _syncFeedback();
  }

  Future<bool> requestMicrophonePermission() async {
    final channel = _channel;
    if (!current || controllerOnly || channel == null) return false;
    try {
      final granted = await channel.invokeMethod<bool>('requestMicrophonePermission');
      return granted == true && current && _channel == channel;
    } catch (_) {
      // best-effort: Leave microphone input disabled without confirmed permission.
      return false;
    }
  }

  void muteMicrophone() {
    _microphoneRevision++;
    _microphoneTimer?.cancel();
    _microphoneTimer = null;
    if (!_disposed) microphoneState.value = 1;
    unawaited(_invoke('setMicrophoneEnabled', {'enabled': false}));
  }

  Future<bool> enableMicrophone() async {
    if (controllerOnly || _microphoneStarting) return false;
    _microphoneStarting = true;
    try {
      return await _enableMicrophone();
    } finally {
      _microphoneStarting = false;
    }
  }

  Future<bool> _enableMicrophone() async {
    final channel = _channel, revision = ++_microphoneRevision;
    if (!_canInput || channel == null) return false;
    bool live() => _canInput && _channel == channel && revision == _microphoneRevision;
    try {
      final accepted = await channel
          .invokeMethod<bool>('setMicrophoneEnabled', {'enabled': true})
          .timeout(const Duration(seconds: 3));
      if (accepted != true || !live()) {
        await channel
            .invokeMethod<bool>('setMicrophoneEnabled', {'enabled': false})
            .timeout(const Duration(seconds: 2));
        return false;
      }
      microphoneState.value = 2;
      for (var attempt = 0; attempt < 40 && live(); attempt++) {
        final state = await channel.invokeMethod<int>('getMicrophoneState').timeout(const Duration(seconds: 2));
        if (!live()) break;
        if (state == 3) {
          microphoneState.value = 3;
          _microphoneTimer?.cancel();
          _microphoneTimer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
            if (_microphonePolling || !live()) return;
            _microphonePolling = true;
            try {
              final state = await channel.invokeMethod<int>('getMicrophoneState').timeout(const Duration(seconds: 2));
              if (live() && state != 3) muteMicrophone();
            } catch (_) {
              if (live()) muteMicrophone();
            } finally {
              _microphonePolling = false;
            }
          });
          return true;
        }
        if (state != 2) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    } catch (_) {
      // best-effort: Recording is never retried automatically after uncertain delivery.
    }
    if (live()) muteMicrophone();
    try {
      await channel.invokeMethod<bool>('setMicrophoneEnabled', {'enabled': false}).timeout(const Duration(seconds: 2));
    } catch (_) {
      appLogger.d('Could not disable native microphone capture after the session changed.');
    }
    return false;
  }

  void handleInput(GamepadEvent event) {
    if (!_canInput) return;
    if (event is GamepadButtonEvent) {
      unawaited(
        _invoke('setControllerDeviceState', {
          'deviceId': event.gamepadId,
          'buttons': {event.button.name: event.pressed},
        }),
      );
    } else if (event is GamepadAxisEvent) {
      if (!event.value.isFinite) return;
      unawaited(
        _invoke('setControllerDeviceState', {
          'deviceId': event.gamepadId,
          'axes': {event.axis.name: event.value},
        }),
      );
    } else if (event is GamepadConnectionEvent && !event.connected) {
      unawaited(_invoke('disconnectController', {'deviceId': event.gamepadId}));
    }
  }

  Future<bool> sendComposedText(String text) async {
    final channel = _channel, epoch = _mappingEpoch;
    if (!_canInput || channel == null || !validSteamInputText(text)) return false;
    try {
      resetInput();
      final sent = await channel
          .invokeMethod<bool>('inputText', {'text': Uint8List.fromList(utf8.encode(text))})
          .timeout(const Duration(seconds: 3));
      return sent == true && _canInput && _channel == channel && _mappingEpoch == epoch;
    } catch (_) {
      // best-effort: Report unsuccessful delivery so the UI does not acknowledge the input.
      return false;
    }
  }

  bool _shortcutBusy = false;

  /// Fixed, user-initiated host shortcuts. Acknowledgement means key submission,
  /// not that Steam opened its overlay, invited a guest or saved a screenshot.
  Future<bool> sendShortcut(SteamStreamShortcut shortcut) async {
    final channel = _channel;
    if (!_canInput || _shortcutBusy || channel == null) return false;
    _shortcutBusy = true;
    final epoch = _mappingEpoch;
    final keys = shortcut == SteamStreamShortcut.overlay ? [(225, 'Shift Left'), (43, 'Tab')] : [(69, 'F12')];
    final pressed = <(int, String)>[];
    try {
      resetInput();
      for (final key in keys) {
        if (!_canInput || _channel != channel || epoch != _mappingEpoch) return false;
        // Record before awaiting: even a failed/late acknowledgement needs key-up.
        pressed.add(key);
        await channel
            .invokeMethod<void>('inputKey', {'usage': key.$1, 'key': key.$2, 'down': true})
            .timeout(const Duration(seconds: 2));
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));
      return _canInput && _channel == channel && epoch == _mappingEpoch;
    } catch (_) {
      // best-effort: Report unsuccessful delivery so the UI does not acknowledge the input.
      return false;
    } finally {
      for (final key in pressed.reversed) {
        try {
          await channel
              .invokeMethod<void>('inputKey', {'usage': key.$1, 'key': key.$2, 'down': false})
              .timeout(const Duration(seconds: 2));
        } catch (_) {
          /* best-effort: Native teardown/reset also releases every held key. */
        }
      }
      _shortcutBusy = false;
    }
  }

  void handleNativeKey(KeyEvent event) {
    if (!_canInput) return;
    final usage = event.physicalKey.usbHidUsage;
    unawaited(
      _invoke('inputKey', {
        'key': event.logicalKey.keyLabel.length == 1 && event.logicalKey.keyLabel.trim().isNotEmpty
            ? event.logicalKey.keyLabel
            : event.logicalKey.debugName ?? event.logicalKey.keyLabel,
        if ((usage >> 16) == 7 && (usage & 0xffff) >= 4 && (usage & 0xffff) <= 231) 'usage': usage & 0xffff,
        'down': event is! KeyUpEvent,
      }),
    );
  }

  void handlePointer(Offset position, {int button = 0, bool down = false}) {
    if (!_canInput || !position.dx.isFinite || !position.dy.isFinite || !{0, 1, 2, 16}.contains(button)) return;
    unawaited(
      _invoke('inputMouse', {
        'x': position.dx.clamp(0.0, 1.0),
        'y': position.dy.clamp(0.0, 1.0),
        'button': button,
        'down': down,
      }),
    );
  }

  void handleWheel(int direction) {
    if (_canInput && direction >= 1 && direction <= 4) unawaited(_invoke('inputWheel', {'direction': direction}));
  }

  void handleTouchButton(String button, bool down) {
    if (_canInput) {
      unawaited(
        _invoke('setTouchControllerState', {
          'buttons': {button: down},
        }),
      );
    }
  }

  void handleTouchStick(String stick, Offset value) {
    if (!_canInput || !{'leftStick', 'rightStick'}.contains(stick) || !value.dx.isFinite || !value.dy.isFinite) return;
    unawaited(
      _invoke('setTouchControllerState', {
        'axes': {'${stick}X': value.dx.clamp(-1.0, 1.0), '${stick}Y': value.dy.clamp(-1.0, 1.0)},
      }),
    );
  }

  void releaseTouchControls() => unawaited(_invoke('releaseTouchControls'));

  void resetInput() {
    _feedback.stop();
    muteMicrophone();
    _inputRevision++;
    inputResets.value = _inputRevision;
    unawaited(_invoke('resetInput').then((_) => _syncFeedback()));
  }

  /// The desired workspace lease may change while a dialog is open. Restore
  /// only its current value, never a captured lease from a different pane.
  Future<void> withInputSuspended(Future<void> Function() action) async {
    if (_disposed) return;
    _inputSuspensions++;
    await _refreshInputOwnership();
    try {
      if (!_disposed) await action();
    } finally {
      _inputSuspensions--;
      await _refreshInputOwnership();
    }
  }

  Future<SteamStreamMetrics?> readMetrics() async {
    final channel = _channel;
    if (_disposed || channel == null || sessionState.value != 'playing') return null;
    try {
      final data = await channel
          .invokeMapMethod<Object?, Object?>('getStreamMetrics')
          .timeout(const Duration(seconds: 4));
      if (_disposed || _channel != channel || data == null) return null;
      return SteamStreamMetrics.fromNative(data);
    } catch (_) {
      // best-effort: Missing streaming metrics leave playback running.
      return null;
    }
  }

  Widget build() {
    if (PlatformDetector.isWebOSBuild() ||
        PlatformDetector.isTizenBuild() ||
        Platform.isLinux ||
        Platform.isMacOS ||
        Platform.isIOS ||
        _tvOSBuild ||
        Platform.isWindows) {
      return ValueListenableBuilder<int>(
        valueListenable: surfaceGeneration,
        builder: (_, generation, _) => _SteamTextureSurface(key: ValueKey(generation), session: this),
      );
    }
    if (!Platform.isAndroid) {
      return ColoredBox(
        color: Colors.black,
        child: Center(child: Text(t.games.engineUnavailable, textAlign: TextAlign.center)),
      );
    }
    return ValueListenableBuilder<int>(
      valueListenable: surfaceGeneration,
      builder: (_, generation, _) => AndroidView(
        key: ValueKey(generation),
        viewType: steamGamePlatformViewType,
        creationParams: creationParams,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: attachPlatformView,
      ),
    );
  }

  /// Stable identity lets the overlay move this surface between its visible
  /// pane and the retained offstage slot without disposing the native stream.
  Widget workspaceSurface() => SteamGameWorkspaceSurface(key: _surfaceKey, session: this);

  /// A single in-flight creation belongs to the session, never to a widget.
  Future<Map<String, dynamic>> acquireReceiver() => _receiver ??= _createReceiver(_receiverGeneration);

  static Future<void> _retireReceiver(int id, {String? window, bool pollStop = false}) async {
    try {
      final channel = MethodChannel(channelNameForViewId(id));
      if (window != null || pollStop) {
        await TvSteam.stop(channel);
        if (window != null) await TvSteam.releaseWindow(window);
      } else {
        await channel.invokeMethod<void>('disconnect').timeout(const Duration(seconds: 6));
      }
    } catch (_) {
      // best-effort: Native shutdown continues; this ID is never reused by this owner.
    }
  }

  Future<Map<String, dynamic>> _createReceiver(int generation) async {
    if (_disposed) throw StateError('Retired Steam session');
    var expired = false;
    final pending = moonlight
        ? DirectGameStreamClient.create(host, creationParams)
        : PlatformDetector.isWebOSBuild() || PlatformDetector.isTizenBuild()
        ? TvSteam.create(_receiverChannel, creationParams)
        : _receiverChannel.invokeMapMethod<String, dynamic>('create', creationParams);
    unawaited(
      pending
          .then((result) {
            final id = result?['id'];
            if ((expired || _disposed || generation != _receiverGeneration) && id is int && id > 0) {
              unawaited(_retireReceiver(id, window: result?['windowId'] as String?, pollStop: _pollsReceiver));
            }
          })
          .catchError((Object _) {}),
    );
    try {
      final result = await pending.timeout(Duration(seconds: moonlight ? 40 : 10));
      if (_disposed || generation != _receiverGeneration) throw StateError('Retired Steam receiver');
      final id = result?['id'], texture = result?['textureId'], window = result?['windowId'];
      if (id is! int || id < 1 || (!controllerOnly && window is! String && (texture is! int || texture < 0))) {
        if (id is int && id > 0) unawaited(_retireReceiver(id, window: window as String?, pollStop: _pollsReceiver));
        throw const FormatException('Invalid Steam receiver');
      }
      if (window is String) _webosWindow = window;
      if (window is String || _pollsReceiver) {
        _webosPoll = Timer.periodic(const Duration(milliseconds: 250), (_) => unawaited(_pollWebosSession()));
      }
      attachPlatformView(id, attachSurface: false);
      return result!;
    } catch (_) {
      expired = true;
      if (!_disposed && generation == _receiverGeneration) _stateChanged('failed');
      rethrow;
    }
  }

  Future<void> _pollWebosSession() async {
    final channel = _channel;
    if (_pollingWebos || !current || channel == null) return;
    _pollingWebos = true;
    try {
      final state = await channel.invokeMethod<String>('getSessionState').timeout(const Duration(seconds: 2));
      if (!current || _channel != channel) return;
      if ((PlatformDetector.isWebOSBuild() || PlatformDetector.isTizenBuild()) && !controllerOnly) {
        final native = await channel.invokeMethod<bool>('getNativePresentation').timeout(const Duration(seconds: 2));
        if (!current || _channel != channel) return;
        if (native != null) nativePresentation.value = native;
      }
      if (state == 'playing' && !controllerOnly) {
        final size = await channel.invokeMapMethod<String, int>('getVideoSize').timeout(const Duration(seconds: 2));
        if (!current || _channel != channel) return;
        if (size?['width'] case final width? when width > 0) {
          if (size?['height'] case final height? when height > 0) {
            _webosResolution = Size(width.toDouble(), height.toDouble());
            streamAspectRatio.value = width / height;
          }
        }
      }
      if (sessionState.value.startsWith('failed') && state == 'playing') return;
      if (state != sessionState.value &&
          !(sessionState.value.startsWith('failed') && state?.startsWith('failed') == true)) {
        _stateChanged(state);
      }
    } on Exception {
      if (current && _channel == channel) _stateChanged('failed');
    } finally {
      _pollingWebos = false;
    }
  }

  void attachPlatformView(int viewId, {bool attachSurface = true}) {
    if (_disposed) {
      unawaited(_retireReceiver(viewId));
      return;
    }
    if (attachSurface) {
      _surfaceAttached = true;
      if (sessionState.value == 'playing') _startFrameMonitor();
    }
    _channel?.setMethodCallHandler(null);
    final channel = MethodChannel(channelNameForViewId(viewId));
    _channel = channel;
    _mappingEpoch++;
    _mappingReady = _inputProfile.isDefault;
    final replayRevision = _stateRevision;
    channel.setMethodCallHandler((call) async {
      if (_disposed || _channel != channel || _restarting) return null;
      if (call.method == 'nativePresentation' && call.arguments is bool) {
        nativePresentation.value = call.arguments as bool;
        return null;
      }
      if (call.method == 'videoSize') {
        final args = call.arguments;
        if (args is Map && args['width'] is int && args['height'] is int) {
          final width = args['width'] as int, height = args['height'] as int;
          if (width > 0 && height > 0 && width <= 3840 && height <= 2160) streamAspectRatio.value = width / height;
        }
        return null;
      }
      if (call.method == 'sessionState') {
        _stateRevision++;
        _stateChanged(call.arguments);
        return null;
      }
      // The native surface renders its own localized inline connection error.
      if (call.method == 'failed') return null;
      throw MissingPluginException('Unknown Steam view callback: ${call.method}');
    });
    // The first frame may precede channel attachment. Replay native state.
    unawaited(
      channel
          .invokeMethod<String>('getSessionState')
          .then((state) {
            if (!_disposed && !_restarting && _channel == channel && _stateRevision == replayRevision) {
              _stateChanged(state);
            }
          })
          .catchError((Object _) {}),
    );
    unawaited(
      channel
          .invokeMethod<bool>('getNativePresentation')
          .then((value) {
            if (!_disposed && !_restarting && _channel == channel && value != null) nativePresentation.value = value;
          })
          .catchError((Object _) {}),
    );
    unawaited(_invoke('setAudioEnabled', {'enabled': _audioEnabled}));
    unawaited(_refreshInputOwnership());
  }

  void _stateChanged(Object? state) {
    if (_disposed || _restarting || state is! String) return;
    final failure = GameStreamFailure.fromState(state);
    final phase = failure == null ? state : 'failed';
    if (!{'connecting', 'playing', 'reconnecting', 'disconnected', 'failed'}.contains(phase)) return;
    if (phase != 'playing') {
      _stopFrameMonitor();
      muteMicrophone();
      _mappingEpoch++;
      _mappingReady = _inputProfile.isDefault;
    }
    final canRetryRelay =
        phase == 'failed' &&
        failure == GameStreamFailure.network &&
        !_reportedFirstFrame &&
        !_relayRetried &&
        _tunnel == null &&
        connectRelay != null;
    sessionState.value = state;
    if (phase == 'playing') {
      _startFrameMonitor();
      if (!_mappingReady) unawaited(_restoreMapping());
    }
    unawaited(_refreshInputOwnership());
    if (phase == 'playing' && !_reportedFirstFrame) {
      _reportedFirstFrame = true;
      onFirstFrame?.call();
    }
    if (phase == 'failed' || phase == 'disconnected' || phase == 'reconnecting') resetInput();
    if (phase == 'failed' || phase == 'disconnected') _setTunnel(null);
    if (canRetryRelay) {
      _relayRetried = true;
      unawaited(reconnect(viaRelay: true));
    } else if ((failure == GameStreamFailure.video || (_tvCompatibilityRetry && failure == GameStreamFailure.audio)) &&
        (!_reportedFirstFrame ||
            (_tvCompatibilityRetry && (pyrowave || allowHdr) && failure == GameStreamFailure.video)) &&
        !_lowerQuality &&
        (quality.width > 1920 ||
            quality.fps > 60 ||
            (_tvCompatibilityRetry && (pyrowave || codec == SteamStreamCodec.automatic || audio.channels > 2)))) {
      _lowerQuality = true;
      unawaited(reconnect());
    }
  }

  void _startFrameMonitor() {
    if (controllerOnly || !_surfaceAttached || _frameMonitor != null) return;
    _frameMonitor = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_checkFrames()));
  }

  void _stopFrameMonitor() {
    _frameMonitor?.cancel();
    _frameMonitor = null;
    _frameSample = null;
    _stalledSinceUs = null;
  }

  Future<void> _checkFrames() async {
    if (_readingFrameSample || _disposed || !_surfaceAttached || sessionState.value != 'playing') return;
    if (WidgetsBinding.instance.lifecycleState case final lifecycle? when lifecycle != AppLifecycleState.resumed) {
      _frameSample = null;
      _stalledSinceUs = null;
      return;
    }
    final revision = _receiverGeneration;
    _readingFrameSample = true;
    try {
      final previous = _frameSample;
      final sample = await readMetrics();
      if (_disposed || !_surfaceAttached || revision != _receiverGeneration || sessionState.value != 'playing') return;
      _frameSample = sample;
      if (sample == null ||
          previous == null ||
          previous.epoch != sample.epoch ||
          sample.receivedFrames <= previous.receivedFrames ||
          sample.presentedFrames != previous.presentedFrames) {
        _stalledSinceUs = null;
        return;
      }
      _stalledSinceUs ??= previous.sampledAtUs;
      if (sample.sampledAtUs - _stalledSinceUs! >= const Duration(seconds: 10).inMicroseconds) {
        _stateChanged('failed:stalled');
      }
    } finally {
      _readingFrameSample = false;
    }
  }

  Future<void> _stopNative() async {
    try {
      final channel = _channel;
      if (channel == null) return;
      if (_pollsReceiver && _webosWindow == null) {
        await TvSteam.stop(channel);
      } else if (_webosWindow case final window?) {
        await TvSteam.stop(channel);
        await TvSteam.releaseWindow(window);
        _webosWindow = null;
      } else {
        await channel.invokeMethod<void>('disconnect').timeout(const Duration(seconds: 6));
      }
    } on MissingPluginException {
      // Android removes the old session's channel when the worker has joined.
    }
  }

  /// A replacement surface may only start after native teardown acknowledges
  /// termination. Retired profiles and repeated taps cannot restart a stream.
  bool _cancelRestart = false;

  Future<void> reconnect({bool viaRelay = false}) async {
    final state = sessionState.value;
    if (_disposed || _restarting || (state != 'disconnected' && !state.startsWith('failed'))) return;
    _restarting = true;
    unawaited(_refreshInputOwnership());
    resetInput();
    nativePresentation.value = false;
    sessionState.value = 'reconnecting';
    _cancelRestart = false;
    try {
      await _stopNative();
      if (_disposed) return;
      _releaseReceiverIdentity();
      _setTunnel(null);
      if (_cancelRestart) {
        sessionState.value = 'disconnected';
        return;
      }
      final route = await (viaRelay ? connectRelay : connectInternet)?.call();
      if (viaRelay && route == null) {
        if (!_disposed && !_cancelRestart) sessionState.value = 'failed:relay';
        return;
      }
      if (_disposed || _cancelRestart) {
        route?.close();
        route?.path.dispose();
        if (!_disposed) sessionState.value = 'disconnected';
        return;
      }
      _setTunnel(route);
      sessionState.value = 'connecting';
      surfaceGeneration.value++;
    } on PlatformException catch (error) {
      if (!_disposed) sessionState.value = error.code == 'STREAM_STOP_PENDING' ? 'failed:stopping' : 'failed';
    } on TimeoutException {
      if (!_disposed) sessionState.value = 'failed:stopping';
    } catch (_) {
      if (!_disposed) sessionState.value = viaRelay ? 'failed:relay' : 'failed';
    } finally {
      if (!_disposed && _cancelRestart) sessionState.value = 'disconnected';
      _restarting = false;
    }
  }

  Future<void> disconnect() async {
    if (_disposed) return;
    if (_restarting) {
      if (sessionState.value == 'reconnecting') {
        _cancelRestart = true;
        resetInput();
        sessionState.value = 'disconnecting';
      }
      return;
    }
    resetInput();
    _restarting = true;
    unawaited(_refreshInputOwnership());
    try {
      await _stopNative();
      if (!_disposed) {
        _releaseReceiverIdentity(); // Native teardown acknowledged.
        sessionState.value = 'disconnected';
      }
    } catch (_) {
      if (!_disposed) sessionState.value = 'failed';
    } finally {
      if (!_disposed) _setTunnel(null);
      _restarting = false;
    }
  }

  Future<void> _invoke(String method, [Map<String, Object?> arguments = const {}]) async {
    final channel = _channel;
    if (channel == null) return;
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // The native view may have been removed while an ownership callback was queued.
    } on PlatformException {
      // A disposed or reconnecting native surface cannot accept a stale lease update.
    }
  }

  void detach() {
    if (_disposed) return;
    _surfaceAttached = false;
    _stopFrameMonitor();
    resetInput();
    unawaited(_refreshInputOwnership());
    unawaited(_invoke('setNativeRect', {'x': 0, 'y': 0, 'width': 0, 'height': 0, 'scale': 1}));
  }

  void _releaseReceiverIdentity() {
    _stopFrameMonitor();
    _webosPoll?.cancel();
    _webosPoll = null;
    _nativeInputRevision++;
    _receiverGeneration++;
    _mappingEpoch++;
    _mappingReady = _inputProfile.isDefault;
    _receiver = null;
    _channel?.setMethodCallHandler(null);
    _channel = null;
  }

  void dispose() {
    if (_disposed) return;
    _stopFrameMonitor();
    _setTunnel(null);
    resetInput();
    if (_webosWindow case final window?) {
      if (_channel case final channel?) {
        unawaited(TvSteam.stop(channel).then((_) => TvSteam.releaseWindow(window)).catchError((Object _) {}));
      }
      _webosWindow = null;
    } else if (_pollsReceiver && _channel != null) {
      unawaited(TvSteam.stop(_channel!).catchError((Object _) {}));
    } else {
      unawaited(_invoke('disconnect'));
    }
    _disposed = true;
    _feedback.stop();
    GamepadService.instance.workspaceInputAvailable.removeListener(_inputAvailabilityChanged);
    _inputBinding.dispose();
    _releaseReceiverIdentity();
    nativePresentation.dispose();
    sessionState.dispose();
    surfaceGeneration.dispose();
    streamAspectRatio.dispose();
    inputAvailable.dispose();
    inputResets.dispose();
    _microphoneTimer?.cancel();
    microphoneState.dispose();
    internetPath.dispose();
    mappingFailed.dispose();
  }
}

/// A presentation attachment to a session-owned native receiver.
class _SteamTextureSurface extends StatefulWidget {
  const _SteamTextureSurface({super.key, required this.session});
  final SteamGameWorkspaceSession session;
  @override
  State<_SteamTextureSurface> createState() => _SteamTextureSurfaceState();
}

class _SteamTextureSurfaceState extends State<_SteamTextureSurface> {
  int? _id, _texture;
  bool _nativePlane = false;
  String? _webosWindow;
  Map<String, int>? _sentNativeRect;
  int _buttons = 0;
  int? _touchPointer;
  Offset? _pendingMove;
  int? _moveCallback;
  int _pointerRevision = -1;

  void _pointer(PointerEvent event, Size size, {bool ending = false}) {
    if (!mounted || size.isEmpty) return;
    if (_pointerRevision != widget.session._inputRevision) {
      _pointerRevision = widget.session._inputRevision;
      _buttons = 0;
      _touchPointer = null;
    }
    final touch = event.kind == PointerDeviceKind.touch || event.kind == PointerDeviceKind.stylus;
    if (touch) {
      if (event is PointerDownEvent) _touchPointer ??= event.pointer;
      if (_touchPointer != event.pointer) return;
      if (ending) _touchPointer = null;
    }
    final position = Offset(event.localPosition.dx / size.width, event.localPosition.dy / size.height);
    final buttons = ending
        ? 0
        : touch
        ? kPrimaryMouseButton
        : event.buttons;
    final changed = _buttons ^ buttons;
    _buttons = buttons;
    if (changed != 0) {
      _pendingMove = null;
      for (final entry in {kPrimaryMouseButton: 1, kSecondaryMouseButton: 2, kMiddleMouseButton: 16}.entries) {
        if ((changed & entry.key) != 0) {
          widget.session.handlePointer(position, button: entry.value, down: (buttons & entry.key) != 0);
        }
      }
    } else {
      // Pointer devices can produce thousands of moves per second. Keep one
      // latest move per Flutter frame; button transitions retain ordering.
      _pendingMove = position;
      final revision = widget.session._inputRevision;
      _moveCallback ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
        _moveCallback = null;
        final move = _pendingMove;
        _pendingMove = null;
        if (mounted && move != null && revision == widget.session._inputRevision) widget.session.handlePointer(move);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    widget.session._surfaceAttached = true;
    if (widget.session.sessionState.value == 'playing') widget.session._startFrameMonitor();
    unawaited(_create());
  }

  Future<void> _create() async {
    try {
      final result = await widget.session.acquireReceiver();
      final id = result['id'], texture = result['textureId'], window = result['windowId'];
      if (id is! int ||
          id < 1 ||
          (!widget.session.controllerOnly && window is! String && (texture is! int || texture < 0))) {
        throw const FormatException('Invalid receiver');
      }
      if (!mounted || widget.session._disposed) return;
      _id = id;
      _nativePlane = result['nativePlane'] == true;
      await widget.session.setInputEnabled(widget.session._inputEnabled);
      if (!mounted || widget.session._disposed) return;
      setState(() {
        _texture = texture as int?;
        _webosWindow = window as String?;
      });
    } catch (_) {
      if (mounted && !widget.session._disposed) widget.session._stateChanged('failed');
    }
  }

  void _nativeRect(Map<String, int> rect) {
    if (_id == null || (_sentNativeRect != null && rect.entries.every((e) => _sentNativeRect![e.key] == e.value))) {
      return;
    }
    _sentNativeRect = rect;
    unawaited(
      MethodChannel(
        SteamGameWorkspaceSession.channelNameForViewId(_id!),
      ).invokeMethod<void>('setNativeRect', rect).catchError((Object _) {
        if (identical(_sentNativeRect, rect)) _sentNativeRect = null;
      }),
    );
  }

  @override
  void dispose() {
    if (_moveCallback case final callback?) SchedulerBinding.instance.cancelFrameCallbackWithId(callback);
    unawaited(widget.session._invoke('releasePointer'));
    widget.session.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: _texture == null && _webosWindow == null
        ? const SizedBox.expand()
        : Center(
            child: ValueListenableBuilder<double>(
              valueListenable: widget.session.streamAspectRatio,
              builder: (_, ratio, _) => AspectRatio(
                aspectRatio: ratio,
                child: LayoutBuilder(
                  builder: (context, constraints) => Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) => _pointer(event, constraints.biggest),
                    onPointerMove: (event) => _pointer(event, constraints.biggest),
                    onPointerHover: (event) => _pointer(event, constraints.biggest),
                    onPointerUp: (event) => _pointer(event, constraints.biggest, ending: true),
                    onPointerCancel: (event) => _pointer(event, constraints.biggest, ending: true),
                    onPointerSignal: (event) {
                      if (mounted && event is PointerScrollEvent && widget.session._canInput) {
                        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
                          if (!mounted) return;
                          final delta = event.scrollDelta;
                          if (delta.dy != 0) widget.session.handleWheel(delta.dy < 0 ? 1 : 2);
                          if (delta.dx != 0) widget.session.handleWheel(delta.dx < 0 ? 3 : 4);
                        });
                      }
                    },
                    child: _webosWindow != null
                        ? ValueListenableBuilder<bool>(
                            valueListenable: widget.session.nativePresentation,
                            builder: (_, native, _) => !native && _texture != null
                                ? Texture(textureId: _texture!)
                                : ValueListenableBuilder<String>(
                                    valueListenable: widget.session.sessionState,
                                    builder: (_, state, _) => state == 'playing'
                                        ? WebOSVideoPlane(
                                            window: _webosWindow!,
                                            source: widget.session._webosResolution,
                                            hideOffstage: true,
                                            onError: () => widget.session._stateChanged('failed:video'),
                                          )
                                        : const SizedBox.expand(),
                                  ),
                          )
                        : !_nativePlane
                        ? Texture(textureId: _texture!)
                        : ValueListenableBuilder<bool>(
                            valueListenable: widget.session.nativePresentation,
                            builder: (_, native, _) => Stack(
                              fit: StackFit.expand,
                              children: [
                                if (!native) Texture(textureId: _texture!),
                                SteamNativePlane(enabled: native, onRect: _nativeRect),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
  );
}

class SteamGameWorkspaceSurface extends StatefulWidget {
  const SteamGameWorkspaceSurface({super.key, required this.session});

  final SteamGameWorkspaceSession session;

  @override
  State<SteamGameWorkspaceSurface> createState() => _SteamGameWorkspaceSurfaceState();
}

class _SteamGameWorkspaceSurfaceState extends State<SteamGameWorkspaceSurface> {
  bool _detailsOpen = false;
  late bool _touchVisible =
      widget.session.controllerOnly || (widget.session.touchControls && (Platform.isIOS || Platform.isAndroid));

  Future<void> _showDetails() async {
    if (_detailsOpen) return;
    setState(() => _detailsOpen = true);
    try {
      await widget.session.withInputSuspended(() async {
        if (!mounted) return;
        await showScopedDialog<void>(
          context: context,
          builder: (_) => SteamStreamDiagnostics(
            readMetrics: widget.session.readMetrics,
            internetPath: widget.session.internetPath,
          ),
        );
      });
    } finally {
      if (mounted) setState(() => _detailsOpen = false);
    }
  }

  Future<void> _showInputLayout() async {
    if (_detailsOpen) return;
    setState(() => _detailsOpen = true);
    final session = widget.session;
    try {
      await session.withInputSuspended(() async {
        if (!mounted) return;
        await showScopedDialog<void>(
          context: context,
          builder: (_) => SteamInputDialog(
            initial: session.inputProfile,
            players: session.controllerCount,
            apply: session.applyInputProfile,
            isCurrent: () => session.current,
          ),
        );
      });
    } finally {
      if (mounted) setState(() => _detailsOpen = false);
    }
  }

  Future<void> _showSteamTools() async {
    if (_detailsOpen) return;
    setState(() => _detailsOpen = true);
    final session = widget.session;
    String? selected;
    String? composed;
    SteamTouchLayout? touchLayout;
    try {
      await session.withInputSuspended(() async {
        if (!mounted) return;
        selected = await showScopedDialog<String>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(t.games.steamTools),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FocusableListTile(
                  leading: const AppIcon(Symbols.drag_pan_rounded),
                  title: Text(t.games.touchLayout),
                  subtitle: Text(t.games.touchLayoutHelp),
                  onTap: () => Navigator.pop(dialog, 'touchLayout'),
                ),
                FocusableListTile(
                  leading: const AppIcon(Symbols.group_rounded),
                  title: Text(t.games.steamOverlay),
                  subtitle: Text(t.games.steamOverlayHelp),
                  onTap: () => Navigator.pop(dialog, 'overlay'),
                ),
                FocusableListTile(
                  leading: const AppIcon(Symbols.keyboard_rounded),
                  title: Text(t.games.textInput),
                  subtitle: Text(t.games.textInputHelp),
                  onTap: () => Navigator.pop(dialog, 'text'),
                ),
                FocusableListTile(
                  leading: const AppIcon(Symbols.screenshot_monitor_rounded),
                  title: Text(t.games.steamScreenshot),
                  subtitle: Text(t.games.steamScreenshotHelp),
                  onTap: () => Navigator.pop(dialog, 'screenshot'),
                ),
              ],
            ),
            actions: [DialogActionButton(label: t.common.close, onPressed: () => Navigator.pop(dialog))],
          ),
        );
        if (selected == 'touchLayout' && mounted && session.current) {
          touchLayout = await showScopedDialog<SteamTouchLayout>(
            context: context,
            builder: (_) => SteamTouchLayoutDialog(initial: session.touchLayout, swapSides: session.swapTouchSides),
          );
          if (touchLayout != null) await session.applyTouchLayout(touchLayout!);
        }
        if (selected == 'text' && mounted && session.current) {
          composed = await showScopedDialog<String>(context: context, builder: (_) => const SteamTextInputDialog());
        }
      });
      if (selected == 'touchLayout') {
        if (mounted && touchLayout != null) setState(() => _touchVisible = true);
        return;
      }
      if (selected != null && mounted && session.current && (selected != 'text' || composed != null)) {
        final sent = selected == 'text'
            ? await session.sendComposedText(composed!)
            : await session.sendShortcut(
                selected == 'overlay' ? SteamStreamShortcut.overlay : SteamStreamShortcut.screenshot,
              );
        if (mounted && session.current) {
          if (sent) {
            showSuccessSnackBar(context, selected == 'text' ? t.games.textInputSent : t.games.steamShortcutSent);
          } else {
            showErrorSnackBar(context, t.games.steamShortcutFailed);
          }
        }
      }
    } catch (_) {
      if (mounted) showErrorSnackBar(context, t.games.touchLayoutFailed);
    } finally {
      if (mounted) setState(() => _detailsOpen = false);
    }
  }

  Future<void> _toggleMicrophone() async {
    final session = widget.session;
    if (session.controllerOnly) return;
    if (session.microphoneState.value >= 2) {
      session.muteMicrophone();
      return;
    }
    if (_detailsOpen) return;
    setState(() => _detailsOpen = true);
    var allowed = false;
    var requested = false;
    try {
      await session.withInputSuspended(() async {
        if (!mounted) return;
        final confirmed = await showScopedDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(t.games.microphoneEnable),
            scrollable: true,
            content: Text(t.games.microphoneHelp),
            actions: [
              DialogActionButton(label: t.common.cancel, onPressed: () => Navigator.pop(dialog, false)),
              DialogActionButton(label: t.games.microphoneEnable, onPressed: () => Navigator.pop(dialog, true)),
            ],
          ),
        );
        if (confirmed == true && mounted && session.current) {
          requested = true;
          allowed = await session.requestMicrophonePermission();
        }
      });
      if (requested && mounted && session.current && (!allowed || !await session.enableMicrophone()) && mounted) {
        showErrorSnackBar(context, t.games.microphoneFailed);
      }
    } finally {
      if (mounted) setState(() => _detailsOpen = false);
    }
  }

  @override
  void didUpdateWidget(covariant SteamGameWorkspaceSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) oldWidget.session.detach();
  }

  @override
  void dispose() {
    // A workspace may unmount inactive panes while another is fullscreen.
    // Keep the session's input registration alive so it can be remounted.
    widget.session.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    if (!PlatformDetector.supportsEmbeddedGameStreaming()) {
      return session.build();
    }
    return FoldRegionBuilder(
      builder: (context, regions) {
        final usable = regions.usable(width: 220, height: 150);
        final split = !session.controllerOnly && usable.length > 1;
        final video = split ? usable.first : regions.largest;
        final controls = split ? usable.last : video;
        return Stack(
          fit: StackFit.expand,
          children: [
            regions.place(context, video, session.build()),
            regions.place(
              context,
              controls,
              Stack(
                fit: StackFit.expand,
                children: [
                  if (_touchVisible)
                    ValueListenableBuilder<bool>(
                      valueListenable: session.inputAvailable,
                      builder: (_, enabled, _) => !enabled
                          ? const SizedBox.shrink()
                          : ValueListenableBuilder<int>(
                              valueListenable: session.inputResets,
                              builder: (_, revision, _) => Opacity(
                                opacity: session.touchOpacity / 100,
                                child: SteamTouchControls(
                                  key: ValueKey(revision),
                                  swapSides: session.swapTouchSides,
                                  layout: session.touchLayout,
                                  onButton: session.handleTouchButton,
                                  onStick: session.handleTouchStick,
                                  onRelease: session.releaseTouchControls,
                                ),
                              ),
                            ),
                    ),
                  ValueListenableBuilder<String>(
                    valueListenable: session.sessionState,
                    builder: (context, state, _) {
                      if (state == 'playing') return const SizedBox.shrink();
                      return GameStreamStatus(
                        state: state,
                        gameName: session.game.name,
                        computerName: session.host.name,
                        onReconnect: session.reconnect,
                        onDisconnect: session.disconnect,
                        onRelay: session.connectRelay == null || state == 'failed:pairing'
                            ? null
                            : () => unawaited(session.reconnect(viaRelay: true)),
                      );
                    },
                  ),
                  if (session.controllerOnly)
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      child: ValueListenableBuilder<String>(
                        valueListenable: session.sessionState,
                        builder: (context, state, _) => state != 'playing'
                            ? const SizedBox.shrink()
                            : Material(
                                color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(20),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const AppIcon(Symbols.sports_esports_rounded, size: 18),
                                      const SizedBox(width: 8),
                                      Text(t.games.touchControls, style: Theme.of(context).textTheme.labelMedium),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                    ),
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: ValueListenableBuilder<String>(
                      valueListenable: session.sessionState,
                      builder: (context, state, _) => state != 'playing'
                          ? const SizedBox.shrink()
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!session.controllerOnly && !session.moonlight)
                                  ValueListenableBuilder<int>(
                                    valueListenable: session.microphoneState,
                                    builder: (_, microphone, _) {
                                      final active = microphone >= 2;
                                      final label = switch (microphone) {
                                        2 => t.games.microphoneStarting,
                                        3 => t.games.microphoneActive,
                                        _ => t.games.microphoneMuted,
                                      };
                                      final callback = active || !_detailsOpen ? _toggleMicrophone : null;
                                      return Semantics(
                                        liveRegion: true,
                                        child: FocusableButton(
                                          onPressed: callback,
                                          child: IconButton.filledTonal(
                                            tooltip:
                                                '$label\n${active ? t.games.microphoneMute : t.games.microphoneEnable}',
                                            isSelected: active,
                                            onPressed: callback,
                                            icon: AppIcon(active ? Symbols.mic_rounded : Symbols.mic_off_rounded),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                if (!session.moonlight)
                                  FocusableButton(
                                    onPressed: _detailsOpen ? null : _showSteamTools,
                                    child: IconButton.filledTonal(
                                      tooltip: t.games.steamTools,
                                      onPressed: _detailsOpen ? null : _showSteamTools,
                                      icon: const AppIcon(Symbols.more_horiz_rounded),
                                    ),
                                  ),
                                if (!session.moonlight)
                                  ValueListenableBuilder<bool>(
                                    valueListenable: session.mappingFailed,
                                    builder: (_, failed, _) => FocusableButton(
                                      onPressed: _detailsOpen ? null : _showInputLayout,
                                      child: IconButton.filledTonal(
                                        tooltip: failed ? t.games.controllerLayoutFailed : t.games.controllerLayout,
                                        onPressed: _detailsOpen ? null : _showInputLayout,
                                        icon: AppIcon(failed ? Symbols.warning_rounded : Symbols.tune_rounded),
                                      ),
                                    ),
                                  ),
                                FocusableButton(
                                  onPressed: () => setState(() => _touchVisible = !_touchVisible),
                                  child: IconButton.filledTonal(
                                    tooltip: t.games.touchControls,
                                    isSelected: _touchVisible,
                                    onPressed: () => setState(() => _touchVisible = !_touchVisible),
                                    icon: const AppIcon(Symbols.sports_esports_rounded),
                                  ),
                                ),
                                FocusableButton(
                                  onPressed: _detailsOpen ? null : _showDetails,
                                  child: IconButton.filledTonal(
                                    tooltip: '${t.games.streamDetails}\n${t.games.inputReleaseHint}',
                                    onPressed: _detailsOpen ? null : _showDetails,
                                    icon: const AppIcon(Symbols.monitoring_rounded),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
