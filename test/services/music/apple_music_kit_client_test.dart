import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/music/apple_music_kit_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('apple_music_connector_test');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('iOS exposes the native connector before the user grants access', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final methods = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return switch (call.method) {
        'isAvailable' => true,
        'isAuthorized' => false,
        'requestAuthorization' => 'authorized',
        'canPlayCatalogContent' => true,
        'search' => [
          {'id': '123', 'title': 'Tom Sawyer', 'artist': 'Rush', 'album': 'Moving Pictures'},
        ],
        'play' => null,
        _ => throw StateError('Unexpected native call'),
      };
    });

    final client = AppleMusicKitClient(channel: channel);
    expect(await client.hasNativeSupport(), isTrue);
    expect(await client.isAuthorized(), isFalse);
    expect(methods, ['isAvailable', 'isAuthorized']);
    expect(await client.requestAuthorization(), isTrue);
    final songs = await client.search('Rush');
    expect(songs.single.artist, 'Rush');
    expect(await client.canPlayCatalogContent(), isTrue);
    await client.play(songs.single);
    expect(methods, ['isAvailable', 'isAuthorized', 'requestAuthorization', 'search', 'canPlayCatalogContent', 'play']);
  });

  test('unsupported platforms and builds without a native bridge stay hidden', () async {
    final client = AppleMusicKitClient(channel: channel);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await client.hasNativeSupport(), isFalse);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await client.hasNativeSupport(), isFalse);
    await expectLater(client.isAuthorized(), throwsA(isA<AppleMusicKitException>()));
  });

  test('an unavailable native state does not masquerade as a paused queue', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    Object? response;
    messenger.setMockMethodCallHandler(channel, (_) async => response);
    final client = AppleMusicKitClient(channel: channel);
    for (final value in [
      null,
      <String, Object?>{},
      {'status': 'unknown'},
    ]) {
      response = value;
      await expectLater(
        client.playbackState(),
        throwsA(isA<AppleMusicKitException>().having((error) => error.code, 'code', 'PLAYBACK_STATE_UNAVAILABLE')),
      );
    }
    response = {'status': 'paused', 'id': 'song', 'position': 12};
    expect(await client.playbackState(), response);
  });
}
