import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/utils/platform_detector.dart';

void main() {
  test('PS5 Linux changes the presentation while retaining Linux media and reading support', () {
    final console = Platform.environment['PLEAZYNG_PS5_LINUX'] == '1';
    expect(PlatformDetector.isPs5Linux, console);
    expect(PlatformDetector.isTV(), console);
    expect(PlatformDetector.usesTvHomeLayout(), console);
    expect(PlatformDetector.isDesktopOS(), isTrue);
    expect(PlatformDetector.isTVDevice(), isFalse);
    expect(PlatformDetector.usesNativeTvMedia(), isFalse);
    expect(PlatformDetector.localMusicEngine, 'mpv');
    expect(PlatformDetector.canReadPublications, isTrue);
  }, skip: !Platform.isLinux);
}
