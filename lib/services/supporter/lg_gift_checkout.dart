import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A packaged, ephemeral checkout window owned by the native webOS app.
class LgGiftCheckout {
  Process? _process;
  bool _disposed = false;

  String get _helper => p.join(p.dirname(Platform.resolvedExecutable), 'lib', 'pleazyng_lg_checkout');

  bool get isActive => _process != null;

  Future<bool> isAvailable() => File(_helper).exists();

  Future<bool> open(Uri url) async {
    if (_disposed || isActive || !await isAvailable()) return false;
    final process = await Process.start(_helper, const []);
    if (_disposed) {
      process.kill();
      return false;
    }
    _process = process;
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    try {
      process.stdin.writeln(url.toString());
      await process.stdin.close();
      return await process.exitCode == 0;
    } on Exception {
      process.kill();
      rethrow;
    } finally {
      _process = null;
    }
  }

  void dispose() {
    _disposed = true;
    _process?.kill();
  }
}
