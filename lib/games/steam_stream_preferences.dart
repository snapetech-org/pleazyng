/// Requested ceilings, not claims about the negotiated stream or network.
/// Keep the default identical to older receivers: 1080p60 at 30 Mbps.
enum SteamStreamQuality {
  balanced(1920, 1080, 60, 30000),
  reducedBandwidth(1280, 720, 60, 12000),
  sharperPicture(1920, 1080, 60, 50000),
  reducedFrameRate(1920, 1080, 30, 15000),
  ultraHd(3840, 2160, 60, 80000),
  highRefresh(1920, 1080, 120, 50000);

  const SteamStreamQuality(this.width, this.height, this.fps, this.bitrateKbps);
  final int width, height, fps, bitrateKbps;

  Map<String, int> get nativeArguments => {
    'streamWidth': width,
    'streamHeight': height,
    'streamFps': fps,
    'streamBitrateKbps': bitrateKbps,
  };
}

enum SteamStreamCodec { automatic, h264 }

/// The receiver may negotiate fewer channels or retry with stereo when the
/// host omits a verifiable multichannel mapping or the output cannot open it.
enum SteamStreamAudio {
  stereo(2),
  quad(4),
  surround51(6);

  const SteamStreamAudio(this.channels);
  final int channels;
}

enum MoonlightStreamQuality {
  receiverDefault(null),
  balanced(SteamStreamQuality.balanced),
  reducedBandwidth(SteamStreamQuality.reducedBandwidth),
  reducedFrameRate(SteamStreamQuality.reducedFrameRate),
  ultraHd(SteamStreamQuality.ultraHd),
  highRefresh(SteamStreamQuality.highRefresh);

  const MoonlightStreamQuality(this.preset);
  final SteamStreamQuality? preset;
  Map<String, int> get nativeArguments => preset?.nativeArguments ?? const {};
}

enum MoonlightStreamCodec { automatic, h264, hevc, av1 }

enum MoonlightStreamAudio {
  receiverDefault(0),
  stereo(2),
  surround51(6),
  surround71(8);

  const MoonlightStreamAudio(this.channels);
  final int channels;
}
