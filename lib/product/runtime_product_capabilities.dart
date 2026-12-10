import '../games/game_models.dart';
import '../games/game_streaming_client.dart';
import 'product_capabilities.dart';

/// Only installation-level probes live here. Never retain account/profile
/// authorization in a process-global capability cache.
abstract final class RuntimeProductCapabilities {
  static final Map<ProductFeature, (DateTime, ProductRuntimeAvailability)> _observations = {};
  static const _validFor = Duration(minutes: 5);

  static Map<ProductFeature, ProductRuntimeAvailability> get current {
    final now = DateTime.now();
    return {
      for (final entry in _observations.entries)
        if (!now.isBefore(entry.value.$1) && now.difference(entry.value.$1) <= _validFor) entry.key: entry.value.$2,
    };
  }

  /// This checks installed receivers. It does not open a host, request pairing,
  /// start playback, or infer a decoder's resolution/HDR/output performance.
  static Future<void> probeReceivers(ProductEdition edition, {NativeGameStreamingClient? client}) async {
    final receiver = client ?? NativeGameStreamingClient();
    await Future.wait([
      for (final pair in const [
        (ProductFeature.moonlight, GameProtocol.gameStream),
        (ProductFeature.steamRemotePlay, GameProtocol.steam),
      ])
        if (ProductCapabilities.evaluate(pair.$1, edition).canConfigure)
          _probe(pair.$1, () async => (await receiver.protocolCapabilities(pair.$2)).available),
    ]);
  }

  static Future<void> _probe(ProductFeature feature, Future<bool> Function() probe) async {
    try {
      final available = await probe().timeout(const Duration(seconds: 8));
      _observations[feature] = (
        DateTime.now(),
        available ? ProductRuntimeAvailability.ready : ProductRuntimeAvailability.unavailable,
      );
    } on Object {
      _observations[feature] = (DateTime.now(), ProductRuntimeAvailability.unknown);
    }
  }
}
