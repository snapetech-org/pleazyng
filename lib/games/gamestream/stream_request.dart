/// A direct GameStream request keeps the viewer's selected quality. Native
/// decoder probes determine the codec/output offer; host negotiation then
/// chooses from that offer. Invalid requests fail instead of being clamped.
class GameStreamRequest {
  GameStreamRequest(Map<String, Object?> arguments, Map<Object?, Object?> capabilities)
    : width = _integer(arguments, 'streamWidth', 1920, 640, 3840),
      height = _integer(arguments, 'streamHeight', 1080, 360, 2160),
      fps = _integer(arguments, 'streamFps', 60, 15, 120),
      bitrateKbps = _integer(arguments, 'streamBitrateKbps', 30000, 1000, 100000),
      controllers = _integer(arguments, 'controllerCount', 1, 1, 4),
      channels = _integer(arguments, 'audioChannels', 2, 0, 8) {
    if (width.isOdd || height.isOdd || ![0, 2, 4, 6, 8].contains(channels)) {
      throw const FormatException('Invalid GameStream dimensions or speaker layout');
    }
    if (channels == 0) channels = 2;
    if (capabilities['available'] != true ||
        width > _capability(capabilities, 'maxWidth') ||
        height > _capability(capabilities, 'maxHeight') ||
        fps > _capability(capabilities, 'maxFps') ||
        !(capabilities['audioChannels'] as List? ?? const []).contains(channels)) {
      throw const FormatException('The GameStream receiver cannot support the selected quality or speaker layout');
    }
    final codec = arguments['moonlightCodec'] ?? 'automatic';
    if (!['automatic', 'h264', 'hevc', 'av1'].contains(codec)) {
      throw const FormatException('Invalid GameStream codec');
    }
    final advanced = arguments['allowHevc'] != false;
    hevc = advanced && (codec == 'automatic' || codec == 'hevc') && capabilities['hevc'] == true;
    av1 = advanced && (codec == 'automatic' || codec == 'av1') && capabilities['av1'] == true;
    hdr10 = arguments['allowHdr'] == true && hevc && capabilities['hdr10'] == true;
  }

  final int width, height, fps, bitrateKbps, controllers;
  int channels;
  late final bool hevc, av1, hdr10;

  Map<String, Object> get nativeArguments => {
    'streamWidth': width,
    'streamHeight': height,
    'streamFps': fps,
    'streamBitrateKbps': bitrateKbps,
    'controllerCount': controllers,
    'audioChannels': channels,
    'allowHevc': hevc,
    'allowAv1': av1,
    'allowHdr': hdr10,
  };

  static int _integer(Map<String, Object?> values, String key, int fallback, int minimum, int maximum) {
    final value = values[key] ?? fallback;
    if (value is! int || value < minimum || value > maximum) throw FormatException('Invalid GameStream $key');
    return value;
  }

  static int _capability(Map<Object?, Object?> values, String key) {
    final value = values[key];
    if (value is! int || value <= 0) throw const FormatException('Invalid GameStream receiver capabilities');
    return value;
  }
}
