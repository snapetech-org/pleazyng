import '../i18n/strings.g.dart';

enum GameStreamFailure {
  pairing,
  network,
  host,
  video,
  audio,
  surface,
  relay,
  stopping,
  stalled;

  static GameStreamFailure? fromState(String state) =>
      state.startsWith('failed:') ? values.where((failure) => 'failed:${failure.name}' == state).firstOrNull : null;

  String get message => switch (this) {
    pairing => t.games.pairHelp,
    network => t.games.streamNetworkFailed,
    host => t.games.streamHostFailed,
    video => t.games.streamVideoFailed,
    audio => t.games.streamAudioFailed,
    surface => t.games.streamSurfaceFailed,
    relay => t.games.streamRelayFailed,
    stopping => t.games.streamStopping,
    stalled => t.games.streamStalled,
  };
}
