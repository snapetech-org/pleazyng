import 'dart:io';

import 'package:path/path.dart' as path;

import 'game_models.dart';
import 'game_streaming_client.dart';

/// Explicit handoff to an installed Moonlight Qt client. Pairing, rendering and
/// lifetime belong to that application.
class DesktopMoonlight {
  const DesktopMoonlight._(this._executable, [this._prefix = const []]);

  final String _executable;
  final List<String> _prefix;

  static Future<DesktopMoonlight?> detect() async {
    if (!Platform.isLinux && !Platform.isMacOS && !Platform.isWindows) return null;
    final env = Platform.environment;
    final candidates = <String>[
      if (Platform.isMacOS) ...[
        '/Applications/Moonlight.app/Contents/MacOS/Moonlight',
        if (env['HOME'] case final home?) path.join(home, 'Applications/Moonlight.app/Contents/MacOS/Moonlight'),
      ],
      if (Platform.isWindows)
        for (final key in ['ProgramFiles', 'ProgramFiles(x86)'])
          if (env[key] case final base?) path.join(base, 'Moonlight Game Streaming', 'Moonlight.exe'),
      if (Platform.isLinux) ...['/usr/bin/moonlight', '/usr/local/bin/moonlight'],
      for (final directory in (env['PATH'] ?? '').split(Platform.isWindows ? ';' : ':'))
        if (path.isAbsolute(directory)) path.join(directory, Platform.isWindows ? 'Moonlight.exe' : 'moonlight'),
    ];
    for (final candidate in candidates.toSet()) {
      try {
        if (path.isAbsolute(candidate) && await File(candidate).exists()) return DesktopMoonlight._(candidate);
      } on FileSystemException {
        continue;
      }
    }
    if (Platform.isLinux && await File('/usr/bin/flatpak').exists()) {
      const app = 'com.moonlight_stream.Moonlight';
      final roots = [
        '/var/lib/flatpak',
        if (env['HOME'] case final home?) path.join(env['XDG_DATA_HOME'] ?? path.join(home, '.local/share'), 'flatpak'),
      ];
      for (final root in roots) {
        if (await Directory(path.join(root, 'app', app, 'current/active')).exists()) {
          return const DesktopMoonlight._('/usr/bin/flatpak', ['run', app]);
        }
      }
    }
    return null;
  }

  bool supports(GameHost host) => host.protocol == GameProtocol.gameStream && host.port == 47989;

  Future<void> pair(GameHost host) => _launch(host, 'pair');

  Future<void> open(GameHost host, StreamGame game) {
    if (game.hostKey != host.key || game.name.startsWith('-')) {
      throw const GameClientException(GameClientFailure.unavailable);
    }
    return _launch(host, 'stream', game.name);
  }

  Future<void> _launch(GameHost host, String command, [String? game]) async {
    if (!supports(host)) throw const GameClientException(GameClientFailure.unavailable);
    try {
      await Process.start(_executable, [
        ..._prefix,
        command,
        host.address,
        if (game != null) game,
      ], mode: ProcessStartMode.detached);
    } on ProcessException {
      throw const GameClientException(GameClientFailure.unavailable);
    }
  }
}
