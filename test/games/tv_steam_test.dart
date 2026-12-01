import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/games/game_models.dart';
import 'package:plezy/games/game_streaming_client.dart';
import 'package:plezy/games/tv_steam.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:video_player_drm/webos_video_plane.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const receiver = MethodChannel('com.plezy/games/steam_receiver');
  const webosControl = MethodChannel('com.plezy/games/webos_steam');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final isTizen = PlatformDetector.isTizenBuild();
  final isWebOS = PlatformDetector.isWebOSBuild();

  test('TV Steam uses the native receiver and no video plane for controller-only sessions', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final control = isTizen ? receiver : webosControl;
    final calls = <String>[];
    final host = GameHost(id: '123', name: 'Steam PC', address: '127.0.0.1', port: 27036, protocol: GameProtocol.steam);
    final key = Uint8List.fromList(List.filled(32, 31));
    Future<dynamic> reply(MethodCall call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'available':
          return true;
        case 'pair':
        case 'cancelPair':
          return null;
        case 'pairResult':
          return {'device': '10', 'user': '20', 'key': key};
        case 'create':
          final arguments = call.arguments as Map;
          expect(arguments['controllerOnly'], isTrue);
          expect(arguments['address'], '127.0.0.1');
          expect(arguments['trust']['user'], '20');
          expect(arguments['trust']['key'], everyElement(31));
          expect(arguments.containsKey('windowId'), isFalse);
          return {'id': 5};
      }
      throw MissingPluginException(call.method);
    }

    messenger.setMockMethodCallHandler(control, reply);
    if (isWebOS) messenger.setMockMethodCallHandler(receiver, reply);
    messenger.setMockMethodCallHandler(WebOSVideoPlane.windows, (_) async {
      fail('Controller-only sessions must not create a video plane');
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(control, null);
      messenger.setMockMethodCallHandler(receiver, null);
      messenger.setMockMethodCallHandler(WebOSVideoPlane.windows, null);
    });
    final client = NativeGameStreamingClient();
    final capability = await client.capabilities(host);
    expect(capability.embeddedSurface, isTrue);
    expect(capability.internetTunnel, isTrue);
    await client.pair(host, '0123');
    expect((await client.games(host)).single.id, '0');
    expect(
      await TvSteam.create(receiver, {
        'controllerOnly': true,
        'hostId': host.id,
        'address': host.address,
        'port': host.port,
        'appId': '0',
      }),
      {'id': 5},
    );
    await client.forgetTrust(host);
    await expectLater(client.games(host), throwsA(isA<GameClientException>()));
    expect(calls, containsAllInOrder(['available', 'pair', 'pairResult', 'cancelPair', 'create']));
  }, skip: !isTizen && !isWebOS);
}
