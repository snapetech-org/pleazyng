import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../media/media_display_criteria.dart';
import '../mpv/models.dart';
import '../mpv/player/platform/webos_media_proxy.dart';

/// Connects the Linux app to the bundled Kodi addon on a CB1 direct-display
/// session. The addon reports success only after the patched KMS connector
/// accepts Dolby Vision for this playback.
abstract final class LinuxNativeDolbyVision {
  static const _addon = 'service.pleazyng.nativehdmi';
  static const _launcher = '/opt/cb1/bin/kodi-cb1-launch';
  static const _socketName = 'pleazyng-native-hdmi.sock';
  static const _unitGuard = '/etc/systemd/system/kodi-cb1@.service.d/pleazyng-native-hdmi.conf';
  static bool _playing = false;

  static String? get _runtime => Platform.environment['XDG_RUNTIME_DIR'];
  static String? get _user => Platform.environment['USER'];

  static bool get isConfigured {
    if (!Platform.isLinux || _runtime == null || _user == null) return false;
    final home = Platform.environment['HOME'];
    return home != null &&
        RegExp(r'^[a-z_][a-z0-9_-]*[$]?$').hasMatch(_user!) &&
        File(_launcher).existsSync() &&
        File(_unitGuard).existsSync() &&
        File('$home/.kodi/addons/$_addon/addon.xml').existsSync();
  }

  static bool accepts(MediaDisplayCriteria? source) {
    if (source?.hasDolbyVision != true || source?.doviBaseLayerPresent == false || source?.doviRpuPresent == false) {
      return false;
    }
    return switch ((source?.doviProfile, source?.doviCompatibilityId)) {
      (7, null || 6) => source?.doviEnhancementLayerPresent != false,
      (5, null || 0) ||
      (8, null || 1 || 2 || 4) ||
      (10, null || 0 || 1 || 4) => source?.doviEnhancementLayerPresent != true,
      _ => false,
    };
  }

  static Future<LinuxNativeDolbyVisionResult> play({
    required String source,
    required List<SubtitleTrack> subtitles,
    required Duration? startPosition,
    required bool mediaBrowserAuthentication,
    required bool Function() isCurrent,
    required void Function(String mode) onStarted,
  }) async {
    if (_playing || !isConfigured || !isCurrent()) return const LinuxNativeDolbyVisionResult();
    _playing = true;
    Socket? connection;
    WebOSMediaProxy? proxy;
    Timer? cancellation;
    StreamIterator<String>? replies;
    var startedSession = false;
    var native = false;
    int? positionMs;
    int? durationMs;
    try {
      Future<String?> resolve(String value, {String? extension}) async {
        final uri = Uri.tryParse(value);
        if (uri == null) return null;
        if ((uri.scheme.isEmpty && value.startsWith('/')) ||
            (uri.scheme == 'file' && uri.host.isEmpty && uri.path.startsWith('/'))) {
          final file = uri.scheme.isEmpty ? File(value) : File.fromUri(uri);
          return await file.exists() ? file.absolute.uri.toString() : null;
        }
        if (!const {'http', 'https'}.contains(uri.scheme)) return null;
        proxy ??= await WebOSMediaProxy.bind();
        return proxy!
            .register(uri, mediaBrowserAuthentication: mediaBrowserAuthentication, localExtension: extension)
            .toString();
      }

      final target = await resolve(source);
      if (target == null || !isCurrent()) return const LinuxNativeDolbyVisionResult();
      final sidecars = <String>[
        for (final track in subtitles.take(32))
          if (track.uri case final uri?)
            ?await resolve(
              uri,
              extension: switch (track.codec?.toLowerCase()) {
                'subrip' => 'srt',
                'webvtt' => 'vtt',
                final codec => codec,
              },
            ),
      ];
      if (!isCurrent()) return const LinuxNativeDolbyVisionResult();

      final existing = await _connect();
      if (!isCurrent()) {
        existing?.destroy();
        return const LinuxNativeDolbyVisionResult();
      }
      connection = existing;
      if (connection == null) {
        // This installed, user-enabled service owns the VT and restores the
        // desktop. The URL never appears in a process argument or the journal.
        final active = await _command('/usr/bin/systemctl', ['is-active', _unit]);
        // An already active unit belongs to another session or is still
        // starting. Never stop it or claim its display.
        if (active.output != 'inactive' || !isCurrent()) return const LinuxNativeDolbyVisionResult();
        startedSession = true;
        if ((await _command(_launcher, const [])).exitCode != 0) return const LinuxNativeDolbyVisionResult();
        final deadline = Stopwatch()..start();
        while (connection == null && deadline.elapsed < const Duration(seconds: 4)) {
          connection = await _connect();
          if (connection == null) await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
      final peer = connection;
      if (peer == null) return const LinuxNativeDolbyVisionResult();
      if (!isCurrent()) {
        peer.writeln(jsonEncode({'version': 1, 'cancel': true, 'returnToDesktop': startedSession}));
        await peer.flush();
        return const LinuxNativeDolbyVisionResult();
      }

      cancellation = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!isCurrent()) peer.destroy();
      });
      replies = StreamIterator(utf8.decoder.bind(peer).transform(const LineSplitter()));
      peer.writeln(
        jsonEncode({
          'version': 1,
          'source': target,
          'subtitles': sidecars,
          'startMs': startPosition?.inMilliseconds,
          'returnToDesktop': startedSession,
        }),
      );
      await peer.flush();
      while (await replies.moveNext().timeout(Duration(seconds: native ? 8 : 27))) {
        final response = jsonDecode(replies.current);
        if (response is! Map<String, dynamic>) break;
        if (response['positionMs'] case final int value when value >= 0) positionMs = value;
        if (response['durationMs'] case final int value when value > 0) durationMs = value;
        switch (response['event']) {
          case 'native':
            if (!const {'tv-led', 'player-led'}.contains(response['mode'])) {
              return LinuxNativeDolbyVisionResult(positionMs: native ? positionMs : null);
            }
            if (!native) {
              native = true;
              onStarted(response['mode'] as String);
            }
          case 'progress':
            break;
          case 'ended' || 'stopped':
            return LinuxNativeDolbyVisionResult(
              completed: native,
              reachedEnd: response['event'] == 'ended',
              positionMs: positionMs,
              durationMs: durationMs,
            );
          default:
            return LinuxNativeDolbyVisionResult(positionMs: native ? positionMs : null);
        }
      }
      return LinuxNativeDolbyVisionResult(positionMs: native ? positionMs : null);
    } on Object {
      // A missing service, disconnect, malformed reply or unsupported HDMI
      // chain all return to the embedded player without logging a media URL.
      return LinuxNativeDolbyVisionResult(positionMs: native ? positionMs : null);
    } finally {
      cancellation?.cancel();
      connection?.destroy();
      try {
        await replies?.cancel();
        await proxy?.close();
        if (startedSession) {
          final deadline = Stopwatch()..start();
          while (deadline.elapsed < const Duration(seconds: 5)) {
            final state = await _command('/usr/bin/systemctl', ['is-active', _unit]);
            if (state.output == 'inactive' || state.output == 'failed' || state.output.isEmpty) break;
            await Future<void>.delayed(const Duration(milliseconds: 150));
          }
        }
      } on Object {
        // The installed session's stop handler owns display restoration.
      } finally {
        _playing = false;
      }
    }
  }

  static String get _unit => 'kodi-cb1@$_user.service';

  static Future<({int exitCode, String output})> _command(String executable, List<String> args) async {
    final process = await Process.start(
      executable,
      args,
      environment: {...Platform.environment}..remove('LD_LIBRARY_PATH'),
      includeParentEnvironment: false,
    );
    final output = utf8.decoder.bind(process.stdout).join();
    unawaited(process.stderr.drain<void>());
    final exitCode = await process.exitCode.timeout(
      const Duration(seconds: 14),
      onTimeout: () {
        process.kill();
        return -1;
      },
    );
    return (exitCode: exitCode, output: (await output).trim());
  }

  static Future<Socket?> _connect() async {
    try {
      return await Socket.connect(
        InternetAddress('$_runtime/$_socketName', type: InternetAddressType.unix),
        0,
        timeout: const Duration(milliseconds: 250),
      );
    } on SocketException {
      return null;
    }
  }
}

class LinuxNativeDolbyVisionResult {
  const LinuxNativeDolbyVisionResult({
    this.completed = false,
    this.reachedEnd = false,
    this.positionMs,
    this.durationMs,
  });

  /// The verified native session ended normally, including an explicit stop.
  final bool completed;
  final bool reachedEnd;
  final int? positionMs;
  final int? durationMs;
}
