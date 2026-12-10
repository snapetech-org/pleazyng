import 'dart:convert';

import 'product_capabilities.g.dart';

/// A distribution's inclusion policy is independent of connected accounts,
/// installed native engines, or physical output qualification.
enum ProductFeature {
  independentLibraries,
  downloads,
  gameLibrary,
  moonlight,
  steamRemotePlay,
  localIptvRecording,
  unattendedDvr,
  podcastBackground,
  appleMusic,
  libraryBorrowing,
  nativeDolbyVisionHdmi,
  motionSynthesis,
  watchTogether,
}

enum ProductAvailability { included, limited, unavailable, restricted }

enum ProductRuntimeAvailability { unknown, ready, unavailable }

class ProductEdition {
  const ProductEdition({required this.platform, required this.channel, this.automotive = false});

  final String platform;
  final String channel;
  final bool automotive;

  Map<String, Object> toJson() => {'platform': platform, 'channel': channel, 'automotive': automotive};
}

class ProductCapability {
  const ProductCapability({
    required this.feature,
    required this.availability,
    required this.backend,
    required this.requirement,
    required this.limits,
    required this.evidence,
    required this.runtime,
  });

  final ProductFeature feature;
  final ProductAvailability availability;
  final String backend;
  final String requirement;
  final Map<String, Object?> limits;
  final List<String> evidence;
  final ProductRuntimeAvailability runtime;

  /// Whether this edition may offer setup. Runtime failure must remain visible
  /// and recoverable; it must not erase the connector from discovery.
  bool get canConfigure => availability == ProductAvailability.included || availability == ProductAvailability.limited;

  Map<String, Object?> toJson() => {
    'feature': feature.name,
    'availability': availability.name,
    'backend': backend,
    'requirement': requirement,
    'limits': limits,
    'runtime': runtime.name,
    // The catalog contains source contracts. A source contract is never a
    // claim about this installation, current HDMI sink, or released package.
    'physicalQualification': 'unknown',
    'evidence': evidence,
  };
}

abstract final class ProductCapabilities {
  static final Map<String, dynamic> _catalog = jsonDecode(productCapabilityCatalogJson) as Map<String, dynamic>;

  static String get revision => _catalog['revision'] as String;
  static List<String> get platforms => List<String>.unmodifiable(_catalog['platforms'] as List);
  static List<String> get channels => List<String>.unmodifiable(_catalog['channels'] as List);

  static ProductCapability evaluate(
    ProductFeature feature,
    ProductEdition edition, {
    ProductRuntimeAvailability runtime = ProductRuntimeAvailability.unknown,
  }) {
    final definition = (_catalog['features'] as Map<String, dynamic>)[feature.name] as Map<String, dynamic>;
    final overrides = definition['platformOverrides'] as Map<String, dynamic>? ?? const {};
    final values = <String, dynamic>{...definition, ...?overrides[edition.platform] as Map<String, dynamic>?};
    var availability = ProductAvailability.values.byName(values['availability'] as String);
    if (!(definition['platforms'] as List).contains(edition.platform)) {
      availability = ProductAvailability.unavailable;
    }
    final restricted = definition['restrictedChannels'] as List? ?? const [];
    if (restricted.contains(edition.channel) || (edition.automotive && definition['automotive'] == false)) {
      availability = ProductAvailability.restricted;
    }
    return ProductCapability(
      feature: feature,
      availability: availability,
      backend: values['backend'] as String,
      requirement: values['requirement'] as String,
      limits: Map<String, Object?>.unmodifiable(values['limits'] as Map? ?? const {}),
      evidence: List<String>.unmodifiable(values['evidence'] as List),
      runtime: availability == ProductAvailability.unavailable || availability == ProductAvailability.restricted
          ? ProductRuntimeAvailability.unavailable
          : runtime,
    );
  }

  static List<ProductCapability> forEdition(
    ProductEdition edition, {
    Map<ProductFeature, ProductRuntimeAvailability> runtime = const {},
  }) => [
    for (final feature in ProductFeature.values)
      evaluate(feature, edition, runtime: runtime[feature] ?? ProductRuntimeAvailability.unknown),
  ];

  static Map<String, Object?> diagnostics(
    ProductEdition edition, {
    Map<ProductFeature, ProductRuntimeAvailability> runtime = const {},
  }) => {
    'catalog': revision,
    ...edition.toJson(),
    'features': [for (final capability in forEdition(edition, runtime: runtime)) capability.toJson()],
  };
}
