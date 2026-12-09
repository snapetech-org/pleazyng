import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/supporter/supporter_mode.dart';

void main() {
  test('Amazon billing cannot displace Apple or desktop stores', () {
    for (final platform in TargetPlatform.values) {
      expect(isAmazonStoreBuild(enabled: true, platform: platform), platform == TargetPlatform.android);
      expect(isAmazonStoreBuild(enabled: false, platform: platform), isFalse);
    }
  });

  test('Amazon selection follows the actual Flutter target', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(isAmazonStoreBuild(enabled: true), isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(isAmazonStoreBuild(enabled: true), isTrue);
  });
}
