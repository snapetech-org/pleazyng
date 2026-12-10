import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../focus/focusable_tile_mixin.dart';
import '../../focus/input_mode_tracker.dart';
import '../../i18n/strings.g.dart';
import '../../product/product_capabilities.dart';
import '../../product/runtime_product_capabilities.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/settings_section.dart';

class ProductCapabilitiesScreen extends StatefulWidget {
  const ProductCapabilitiesScreen({super.key, this.edition, this.probeReceivers = true});

  final ProductEdition? edition;
  final bool probeReceivers;

  @override
  State<ProductCapabilitiesScreen> createState() => _ProductCapabilitiesScreenState();
}

class _ProductCapabilitiesScreenState extends State<ProductCapabilitiesScreen> {
  ProductEdition get _edition => widget.edition ?? PlatformDetector.productEdition;

  @override
  void initState() {
    super.initState();
    if (widget.probeReceivers) unawaited(_probe());
  }

  Future<void> _probe() async {
    await RuntimeProductCapabilities.probeReceivers(_edition);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => FocusedScrollScaffold(
    title: Text(t.productCapabilities.title),
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverList.list(
          children: [
            Text(t.productCapabilities.description),
            const SizedBox(height: 12),
            Text('${_platformLabel(_edition.platform)} · ${_channelLabel(_edition.channel)}'),
            if (_edition.channel == 'appleStore') ...[
              const SizedBox(height: 12),
              Text(t.productCapabilities.storeNotice),
            ],
            const SizedBox(height: 16),
            SettingsGroup(
              children: [
                for (final capability in ProductCapabilities.forEdition(
                  _edition,
                  runtime: RuntimeProductCapabilities.current,
                ))
                  _CapabilityInformation(
                    key: ValueKey('product-capability-${capability.feature.name}'),
                    feature: capability.feature,
                    leading: AppIcon(switch (capability.availability) {
                      ProductAvailability.included => Symbols.check_circle_rounded,
                      ProductAvailability.limited => Symbols.info_rounded,
                      ProductAvailability.restricted => Symbols.lock_rounded,
                      ProductAvailability.unavailable => Symbols.remove_circle_outline_rounded,
                    }, fill: 1),
                    title: Text(_featureLabel(capability.feature)),
                    subtitle: Text(
                      [
                        _availabilityLabel(capability.availability),
                        if (capability.canConfigure) _requirementLabel(capability.requirement),
                        if (capability.feature == ProductFeature.moonlight ||
                            capability.feature == ProductFeature.steamRemotePlay)
                          _runtimeLabel(capability.runtime),
                      ].join('\n'),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(t.productCapabilities.qualificationUnknown),
            const SizedBox(height: 8),
            FocusableListTile(
              leading: const AppIcon(Symbols.compare_rounded, fill: 1),
              title: Text(t.productCapabilities.publicMatrix),
              onTap: () =>
                  launchUrl(Uri.https('plezyng.app', '/capabilities.html'), mode: LaunchMode.externalApplication),
            ),
          ],
        ),
      ),
    ],
  );
}

/// A remote can stop on each informational row and scroll it into view.
/// These rows deliberately have no activation action or button semantics.
class _CapabilityInformation extends StatefulWidget {
  const _CapabilityInformation({
    super.key,
    required this.feature,
    required this.leading,
    required this.title,
    required this.subtitle,
  });

  final ProductFeature feature;
  final Widget leading, title, subtitle;

  @override
  State<_CapabilityInformation> createState() => _CapabilityInformationState();
}

class _CapabilityInformationState extends State<_CapabilityInformation>
    with FocusableTileStateMixin<_CapabilityInformation> {
  bool _focused = false;

  @override
  FocusNode? get widgetFocusNode => null;

  @override
  Widget build(BuildContext context) => Focus(
    key: ValueKey('capability-focus-${widget.feature.name}'),
    focusNode: effectiveFocusNode,
    onFocusChange: (value) => setState(() => _focused = value),
    child: Semantics(
      focusable: true,
      focused: _focused,
      child: ExcludeFocus(
        child: ListTile(
          leading: widget.leading,
          title: widget.title,
          subtitle: widget.subtitle,
          tileColor: _focused && InputModeTracker.isKeyboardMode(context) ? Theme.of(context).focusColor : null,
        ),
      ),
    ),
  );
}

String _availabilityLabel(ProductAvailability value) => switch (value) {
  ProductAvailability.included => t.productCapabilities.included,
  ProductAvailability.limited => t.productCapabilities.limited,
  ProductAvailability.unavailable => t.productCapabilities.unavailable,
  ProductAvailability.restricted => t.productCapabilities.restricted,
};

String _runtimeLabel(ProductRuntimeAvailability value) => switch (value) {
  ProductRuntimeAvailability.ready => t.productCapabilities.runtimeReady,
  ProductRuntimeAvailability.unavailable => t.productCapabilities.runtimeUnavailable,
  ProductRuntimeAvailability.unknown => t.productCapabilities.runtimeUnknown,
};

String _featureLabel(ProductFeature feature) => switch (feature) {
  ProductFeature.independentLibraries => t.productCapabilities.independentLibraries,
  ProductFeature.downloads => t.settings.downloads,
  ProductFeature.gameLibrary => t.games.title,
  ProductFeature.moonlight => t.games.moonlight,
  ProductFeature.steamRemotePlay => t.games.steamSource,
  ProductFeature.localIptvRecording => t.productCapabilities.localIptvRecording,
  ProductFeature.unattendedDvr => t.productCapabilities.unattendedDvr,
  ProductFeature.podcastBackground => t.productCapabilities.podcastBackground,
  ProductFeature.appleMusic => t.externalAccessUi.appleMusic,
  ProductFeature.libraryBorrowing => t.productCapabilities.libraryBorrowing,
  ProductFeature.nativeDolbyVisionHdmi => t.productCapabilities.nativeDolbyVisionHdmi,
  ProductFeature.motionSynthesis => t.productCapabilities.motionSynthesis,
  ProductFeature.watchTogether => t.watchTogether.title,
};

String _requirementLabel(String value) => switch (value) {
  'source' => t.productCapabilities.source,
  'storage' => t.productCapabilities.storage,
  'receiver' => t.productCapabilities.receiver,
  'gateway' => t.productCapabilities.gateway,
  'awakeDevice' => t.productCapabilities.awakeDevice,
  'recordingServer' => t.productCapabilities.recordingServer,
  'profileAuthorization' => t.productCapabilities.profileAuthorization,
  'subscription' => t.productCapabilities.subscription,
  'libraryPartner' => t.productCapabilities.libraryPartner,
  'display' => t.productCapabilities.display,
  'motionProvider' => t.productCapabilities.motionProvider,
  _ => t.productCapabilities.runtimeUnknown,
};

String _platformLabel(String value) => switch (value) {
  'android' => 'Android',
  'androidTv' => 'Android TV',
  'fireTv' => 'Fire TV',
  'ios' => 'iOS',
  'tvos' => 'tvOS',
  'macos' => 'macOS',
  'windows' => 'Windows',
  'linux' => 'Linux',
  'webos' => 'webOS',
  'tizen' => 'Tizen',
  'harmonyos' => 'HarmonyOS NEXT',
  'roku' => 'Roku',
  'vega' => 'Vega',
  _ => t.common.unknown,
};

String _channelLabel(String value) => switch (value) {
  'appleStore' => 'Apple App Store',
  'googlePlay' => 'Google Play',
  'amazon' => 'Amazon Appstore',
  'microsoft' => 'Microsoft Store',
  'lgStore' => 'LG Content Store',
  'samsungStore' => 'Samsung Apps',
  'harmonyStore' => 'AppGallery',
  'rokuStore' => 'Roku Channel Store',
  'direct' => t.productCapabilities.directDistribution,
  _ => t.common.unknown,
};
