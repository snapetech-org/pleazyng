import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/games/game_models.dart';
import 'package:plezy/multiview/moonlight_game_workspace_surface.dart';
import 'package:plezy/multiview/steam_game_workspace_surface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const moonChannel = MethodChannel('com.plezy/games/moonlight_stream/313');
  const steamChannel = MethodChannel('com.plezy/games/steam_stream/314');

  MoonlightGameWorkspaceSession moonlight() {
    final host = GameHost(id: 'pc', name: 'PC', address: 'pc.local', protocol: GameProtocol.gameStream);
    return MoonlightGameWorkspaceSession(
      host: host,
      game: StreamGame(hostKey: host.key, id: '1', name: 'Game'),
      touchControls: false,
    );
  }

  Future<void> state(MethodChannel channel, String value) async {
    final reply = Completer<void>();
    unawaited(
      messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('sessionState', value)),
        (_) => reply.complete(),
      ),
    );
    await reply.future;
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(moonChannel, null);
    messenger.setMockMethodCallHandler(steamChannel, null);
  });

  test('Moonlight ownership is replayed over the channel and does not change receiver identity', () async {
    final session = moonlight();
    addTearDown(session.retire);
    final original = session.creationParams;
    await session.setAudioEnabled(true);
    final methods = <MethodCall>[];
    messenger.setMockMethodCallHandler(moonChannel, (call) async {
      methods.add(call);
      return null;
    });
    session.attachPlatformView(313);
    await Future<void>.delayed(Duration.zero);
    expect(session.creationParams, original);
    expect(methods.first.method, 'setAudioEnabled');
    expect(methods.first.arguments, {'enabled': true});
  });

  test('Moonlight ignores a stale replay that finishes after the first-frame event', () async {
    final session = moonlight();
    addTearDown(session.retire);
    final replay = Completer<String>();
    messenger.setMockMethodCallHandler(moonChannel, (call) async {
      return call.method == 'getSessionState' ? replay.future : null;
    });
    session.attachPlatformView(313);
    await state(moonChannel, 'playing');
    replay.complete('connecting');
    await Future<void>.delayed(Duration.zero);
    expect(session.sessionState.value, 'playing');
  });

  test('Moonlight preserves its slot until native teardown confirms retirement', () async {
    final stopped = Completer<void>();
    messenger.setMockMethodCallHandler(moonChannel, (call) async {
      if (call.method == 'disconnect') await stopped.future;
      return null;
    });
    final session = moonlight();
    session.attachPlatformView(313);
    final retiring = session.retire();
    expect(MoonlightGameWorkspaceSession.hasActiveSession, isTrue);
    stopped.complete();
    await retiring;
    expect(MoonlightGameWorkspaceSession.hasActiveSession, isFalse);
  });

  test('Steam can reconnect after Android retires its old channel', () async {
    final host = GameHost(id: '12', name: 'PC', address: 'pc.local', protocol: GameProtocol.steam);
    var routeAttempts = 0;
    final session = SteamGameWorkspaceSession(
      host: host,
      game: StreamGame(hostKey: host.key, id: '1', name: 'Game'),
      touchControls: false,
      connectInternet: () async {
        routeAttempts++;
        return null;
      },
    );
    addTearDown(session.dispose);
    messenger.setMockMethodCallHandler(
      steamChannel,
      (call) async => call.method == 'getSessionState' ? 'failed' : null,
    );
    session.attachPlatformView(314);
    await state(steamChannel, 'failed');
    messenger.setMockMethodCallHandler(steamChannel, null);
    await session.reconnect();
    expect(session.sessionState.value, 'connecting');
    expect(session.surfaceGeneration.value, 1);
    expect(routeAttempts, 1);
  });

  test('Steam offers one automatic relay attempt when the launch request was unsent', () async {
    final host = GameHost(id: '12', name: 'PC', address: 'pc.local', protocol: GameProtocol.steam);
    var relayAttempts = 0;
    final session = SteamGameWorkspaceSession(
      host: host,
      game: StreamGame(hostKey: host.key, id: '1', name: 'Game'),
      touchControls: false,
      connectRelay: () async {
        relayAttempts++;
        return null;
      },
    );
    addTearDown(session.dispose);
    messenger.setMockMethodCallHandler(steamChannel, (_) async => null);
    session.attachPlatformView(314);
    await state(steamChannel, 'failed:network');
    await Future<void>.delayed(Duration.zero);
    expect(session.sessionState.value, 'failed:relay');
    session.attachPlatformView(314);
    await state(steamChannel, 'failed:network');
    await Future<void>.delayed(Duration.zero);
    expect(relayAttempts, 1);
  });
}
