import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/product/product_capabilities.dart';

void main() {
  test('Apple Store exclusions survive even a positive native receiver probe', () {
    for (final platform in ['ios', 'tvos', 'macos']) {
      final store = ProductEdition(platform: platform, channel: 'appleStore');
      final direct = ProductEdition(platform: platform, channel: 'direct');
      for (final feature in [
        ProductFeature.gameLibrary,
        ProductFeature.moonlight,
        ProductFeature.steamRemotePlay,
        ProductFeature.localIptvRecording,
        ProductFeature.unattendedDvr,
      ]) {
        final result = ProductCapabilities.evaluate(feature, store, runtime: ProductRuntimeAvailability.ready);
        expect(result.availability, ProductAvailability.restricted);
        expect(result.canConfigure, isFalse);
        expect(result.runtime, ProductRuntimeAvailability.unavailable);
        expect(ProductCapabilities.evaluate(feature, direct).canConfigure, isTrue);
      }
      expect(ProductCapabilities.evaluate(ProductFeature.downloads, store).canConfigure, isTrue);
    }
  });

  test('media server outages cannot change independent library inclusion', () {
    const edition = ProductEdition(platform: 'linux', channel: 'direct');
    final unreachable = ProductCapabilities.evaluate(
      ProductFeature.independentLibraries,
      edition,
      runtime: ProductRuntimeAvailability.unavailable,
    );
    expect(unreachable.canConfigure, isTrue);
    expect(unreachable.availability, ProductAvailability.included);
    expect(unreachable.runtime, ProductRuntimeAvailability.unavailable);
  });

  test('HarmonyOS source presence does not inherit Flutter client features', () {
    const edition = ProductEdition(platform: 'harmonyos', channel: 'harmonyStore');
    expect(ProductCapabilities.evaluate(ProductFeature.downloads, edition).canConfigure, isFalse);
    expect(ProductCapabilities.evaluate(ProductFeature.watchTogether, edition).canConfigure, isFalse);
    expect(ProductCapabilities.evaluate(ProductFeature.podcastBackground, edition).canConfigure, isFalse);
    expect(ProductCapabilities.evaluate(ProductFeature.motionSynthesis, edition).canConfigure, isFalse);
    final moonlight = ProductCapabilities.evaluate(ProductFeature.moonlight, edition);
    expect(moonlight.availability, ProductAvailability.limited);
    expect(moonlight.backend, 'harmony-native-gamestream');
    expect(moonlight.limits['uiMaxUhdFps'], 60);
    expect(moonlight.limits['physicalRumble'], isFalse);
    expect(moonlight.limits['physicalMotion'], isFalse);
  });

  test('HDR synthesis and source resolution follow the specific output implementation', () {
    final lg = ProductCapabilities.evaluate(
      ProductFeature.motionSynthesis,
      const ProductEdition(platform: 'webos', channel: 'lgStore'),
    );
    final samsung = ProductCapabilities.evaluate(
      ProductFeature.motionSynthesis,
      const ProductEdition(platform: 'tizen', channel: 'samsungStore'),
    );
    final desktop = ProductCapabilities.evaluate(
      ProductFeature.motionSynthesis,
      const ProductEdition(platform: 'linux', channel: 'direct'),
    );
    expect(lg.limits['sourceMaxWidth'], 4096);
    expect(lg.limits['hdrVectors'], isFalse);
    expect(samsung.limits['hdrSourceMaxWidth'], 3840);
    expect(samsung.limits['hdrBitDepth'], 10);
    expect(samsung.limits['hdrVectors'], isTrue);
    expect(samsung.limits['dolbyVisionVectors'], isFalse);
    expect(desktop.limits['sourceBitDepths'], [8, 10, 12, 16]);
    for (final result in [lg, samsung, desktop]) {
      expect(result.limits['neuralHdr'], isFalse);
      expect(result.runtime, ProductRuntimeAvailability.unknown);
      expect(result.toJson()['physicalQualification'], 'unknown');
    }
  });

  test('Roku gateway retains exact limits and cannot advertise native Moonlight', () {
    const edition = ProductEdition(platform: 'roku', channel: 'rokuStore');
    final steam = ProductCapabilities.evaluate(ProductFeature.steamRemotePlay, edition);
    expect(steam.availability, ProductAvailability.limited);
    expect(steam.backend, 'jpeg-wav-gateway');
    expect(steam.limits, {'maxWidth': 640, 'maxHeight': 360, 'maxFps': 20, 'controllers': 1, 'hdr': false});
    expect(ProductCapabilities.evaluate(ProductFeature.moonlight, edition).canConfigure, isFalse);
  });

  test('a source-level native quality ceiling is not a runtime output claim', () {
    const edition = ProductEdition(platform: 'windows', channel: 'direct');
    final moonlight = ProductCapabilities.evaluate(ProductFeature.moonlight, edition);
    expect(moonlight.limits['requestMaxWidth'], 3840);
    expect(moonlight.runtime, ProductRuntimeAvailability.unknown);
    expect(moonlight.toJson()['physicalQualification'], 'unknown');
    expect(moonlight.toJson().containsKey('outputWidth'), isFalse);
  });

  test('local and unattended recording have different owners and requirements', () {
    const edition = ProductEdition(platform: 'androidTv', channel: 'googlePlay');
    final local = ProductCapabilities.evaluate(ProductFeature.localIptvRecording, edition);
    final server = ProductCapabilities.evaluate(ProductFeature.unattendedDvr, edition);
    expect(local.requirement, 'awakeDevice');
    expect(local.availability, ProductAvailability.limited);
    expect(server.backend, 'dispatcharr');
    expect(server.requirement, 'recordingServer');
  });

  test('unknown platforms fail closed and automotive restrictions preserve music', () {
    const unknown = ProductEdition(platform: 'unrecognized', channel: 'unknown');
    expect(ProductCapabilities.forEdition(unknown).every((capability) => !capability.canConfigure), isTrue);
    const car = ProductEdition(platform: 'android', channel: 'googlePlay', automotive: true);
    expect(ProductCapabilities.evaluate(ProductFeature.gameLibrary, car).canConfigure, isFalse);
    expect(ProductCapabilities.evaluate(ProductFeature.independentLibraries, car).canConfigure, isTrue);
  });

  test('diagnostics include edition and runtime facts without account data', () {
    const edition = ProductEdition(platform: 'webos', channel: 'lgStore');
    final report = ProductCapabilities.diagnostics(
      edition,
      runtime: {ProductFeature.moonlight: ProductRuntimeAvailability.ready},
    );
    expect(report['platform'], 'webos');
    expect(report['channel'], 'lgStore');
    final features = report['features'] as List;
    final moonlight = features.cast<Map<String, Object?>>().singleWhere((row) => row['feature'] == 'moonlight');
    expect(moonlight['runtime'], 'ready');
    expect(moonlight['physicalQualification'], 'unknown');
    expect(report.toString(), isNot(contains('accountId')));
    expect(report.toString(), isNot(contains('token')));
  });
}
