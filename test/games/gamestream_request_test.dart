import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/games/gamestream/stream_request.dart';

void main() {
  const capabilities = {
    'available': true,
    'maxWidth': 3840,
    'maxHeight': 2160,
    'maxFps': 120,
    'audioChannels': [2, 4, 6, 8],
    'hevc': true,
    'av1': true,
    'hdr10': true,
  };

  test('native GameStream preserves 4K, high refresh, bitrate, surround and seats', () {
    final request = GameStreamRequest({
      'streamWidth': 3840,
      'streamHeight': 2160,
      'streamFps': 120,
      'streamBitrateKbps': 80000,
      'audioChannels': 8,
      'controllerCount': 4,
      'allowHdr': true,
    }, capabilities);
    expect(request.nativeArguments, {
      'streamWidth': 3840,
      'streamHeight': 2160,
      'streamFps': 120,
      'streamBitrateKbps': 80000,
      'audioChannels': 8,
      'controllerCount': 4,
      'allowHevc': true,
      'allowAv1': true,
      'allowHdr': true,
    });
  });

  test('the native decoder and actual display gate the codec offer', () {
    final request = GameStreamRequest({'allowHdr': true}, {...capabilities, 'hevc': false, 'hdr10': false});
    expect(request.hevc, isFalse);
    expect(request.av1, isTrue);
    expect(request.hdr10, isFalse);
    final sdr = GameStreamRequest({'allowHdr': true, 'moonlightCodec': 'h264'}, capabilities);
    expect(sdr.hevc, isFalse);
    expect(sdr.av1, isFalse);
    expect(sdr.hdr10, isFalse);
  });

  test('explicit codec preference changes the offer without claiming unsupported HDR', () {
    final av1 = GameStreamRequest({'moonlightCodec': 'av1', 'allowHdr': true}, capabilities);
    expect(av1.av1, isTrue);
    expect(av1.hevc, isFalse);
    expect(av1.hdr10, isFalse);
    final hevc = GameStreamRequest({'moonlightCodec': 'hevc', 'allowHdr': true}, capabilities);
    expect(hevc.hevc, isTrue);
    expect(hevc.av1, isFalse);
    expect(hevc.hdr10, isTrue);
  });

  test('invalid and unsupported selections fail instead of silently clamping', () {
    for (final request in [
      {'streamWidth': 3841},
      {'streamHeight': 1079},
      {'streamFps': 121},
      {'streamBitrateKbps': 100001},
      {'controllerCount': 5},
      {'audioChannels': 3},
      {'moonlightCodec': 'unknown'},
    ]) {
      expect(() => GameStreamRequest(request, capabilities), throwsFormatException);
    }
    expect(
      () => GameStreamRequest(
        {'audioChannels': 8},
        {
          ...capabilities,
          'audioChannels': [2],
        },
      ),
      throwsFormatException,
    );
    expect(() => GameStreamRequest({'streamWidth': 3840}, {...capabilities, 'maxWidth': 1920}), throwsFormatException);
    expect(() => GameStreamRequest({}, {}), throwsFormatException);
  });

  test('receiver defaults retain the normal stream quality and stereo', () {
    final request = GameStreamRequest({'audioChannels': 0}, capabilities);
    expect(request.width, 1920);
    expect(request.height, 1080);
    expect(request.fps, 60);
    expect(request.bitrateKbps, 30000);
    expect(request.controllers, 1);
    expect(request.channels, 2);
  });
}
