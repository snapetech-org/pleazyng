import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../focus/focusable_text_field.dart';
import '../i18n/strings.g.dart';
import '../integrations/integration_api.dart';
import '../integrations/integration_preferences_store.dart';
import '../profiles/active_profile_provider.dart';
import '../services/book_identifiers.dart';
import '../services/comic_commerce_link_client.dart';
import '../services/music/apple_music_kit_client.dart';
import '../services/music/music_playback_service.dart';
import '../services/watchmode_availability_client.dart';
import '../services/external_access_directory.dart';
import '../utils/snackbar_helper.dart';
import '../widgets/app_icon.dart';
import '../widgets/connector_brand_mark.dart';
import '../widgets/focused_scroll_scaffold.dart';
import '../widgets/focusable_list_tile.dart';
import '../widgets/settings_section.dart';
import '../utils/platform_detector.dart';

/// Title-aware official-site handoff. Provider pages make the final offer,
/// territory, account and access decision; this screen never implies that a
/// title is available or that opening a destination changed library state.
class ExternalAccessScreen extends StatefulWidget {
  const ExternalAccessScreen({
    super.key,
    required this.title,
    this.creator = '',
    this.identifiers = const {},
    this.tmdbType,
    this.tmdbId,
    this.gamePlatformIds = const {},
    required this.categories,
  });

  final String title;
  final String creator;
  final Map<String, String> identifiers;
  final String? tmdbType;
  final int? tmdbId;
  final Map<String, String> gamePlatformIds;
  final List<ExternalAccessCategory> categories;

  @override
  State<ExternalAccessScreen> createState() => _ExternalAccessScreenState();
}

class _ExternalAccessScreenState extends State<ExternalAccessScreen> {
  final TextEditingController _filter = TextEditingController();
  final IntegrationPreferencesStore _preferences = IntegrationPreferencesStore();
  final ComicCommerceLinkClient _commerceLinks = ComicCommerceLinkClient();
  final WatchmodeAvailabilityClient _watchmode = WatchmodeAvailabilityClient();
  final AppleMusicKitClient _appleMusic = AppleMusicKitClient();
  String? _profileId;
  String? _countryCode;
  Set<String> _preferredProviderIds = const {};
  Map<String, String> _subscriptionTiers = const {};
  bool _savingCountry = false;
  bool _dependenciesInitialized = false;
  bool _watchmodeLoading = false;
  int _availabilityGeneration = 0;
  WatchmodeAvailabilityResult? _watchmodeResult;
  bool _appleMusicLoading = false;
  AppleMusicSong? _appleMusicPlaying;
  int _appleMusicGeneration = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profileId = Provider.of<ActiveProfileProvider?>(context)?.activeId;
    if (_dependenciesInitialized && profileId == _profileId) return;
    _appleMusicGeneration++;
    if (_appleMusicPlaying != null) unawaited(_stopAppleMusic());
    _dependenciesInitialized = true;
    _availabilityGeneration++;
    _watchmodeResult = null;
    _watchmodeLoading = false;
    _profileId = profileId;
    _countryCode = _defaultCountryCode();
    _savingCountry = false;
    unawaited(_loadCountry(profileId));
  }

  String _defaultCountryCode() =>
      ExternalAccessDirectory.profileRegion(null, locale: Localizations.localeOf(context).countryCode);

  Future<void> _loadCountry(String? profileId) async {
    if (profileId == null) {
      if (mounted) {
        setState(() {
          _countryCode = _defaultCountryCode();
          _preferredProviderIds = const {};
          _subscriptionTiers = const {};
        });
      }
      unawaited(_loadWatchmodeAvailability());
      return;
    }
    try {
      final preference = await _preferences.load(profileId);
      if (!mounted || _profileId != profileId) return;
      setState(() {
        _countryCode = ExternalAccessDirectory.profileRegion(preference.countryCode, locale: _defaultCountryCode());
        _preferredProviderIds = preference.preferredProviderIds.toSet();
        _subscriptionTiers = Map.unmodifiable(preference.subscriptionTiers);
      });
      unawaited(_loadWatchmodeAvailability());
    } on Object {
      if (mounted && _profileId == profileId) {
        setState(() {
          _countryCode = _defaultCountryCode();
          _preferredProviderIds = const {};
          _subscriptionTiers = const {};
        });
        unawaited(_loadWatchmodeAvailability());
      }
    }
  }

  Future<void> _setCountry(String countryCode) async {
    final profileId = _profileId;
    final old = _countryCode;
    setState(() {
      _countryCode = countryCode;
      _savingCountry = true;
    });
    unawaited(_loadWatchmodeAvailability());
    try {
      if (profileId != null) await _preferences.setCountryCode(profileId, countryCode);
    } on Object {
      if (mounted && _profileId == profileId) {
        setState(() => _countryCode = old);
        unawaited(_loadWatchmodeAvailability());
        showErrorSnackBar(context, t.common.error);
      }
    } finally {
      if (mounted && _profileId == profileId) setState(() => _savingCountry = false);
    }
  }

  Future<void> _setPreferred(String providerId, bool preferred) async {
    final profileId = _profileId;
    final previous = _preferredProviderIds;
    final next = Set<String>.of(previous);
    if (preferred) {
      next.add(providerId);
    } else {
      next.remove(providerId);
    }
    setState(() => _preferredProviderIds = next);
    try {
      if (profileId != null) {
        await _preferences.setPreferredProvider(profileId, providerId, preferred: preferred);
      }
    } on Object {
      if (mounted && _profileId == profileId) {
        setState(() => _preferredProviderIds = previous);
        showErrorSnackBar(context, t.common.error);
      }
    }
  }

  Future<void> _editTier(ExternalAccessDestination destination) async {
    final profileId = _profileId;
    if (profileId == null) return;
    final controller = TextEditingController(text: _subscriptionTiers[destination.id] ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(destination.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.services.planNote),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 80,
              decoration: InputDecoration(labelText: t.services.planLabel),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(t.common.cancel)),
          TextButton(onPressed: () => Navigator.pop(dialogContext, controller.text), child: Text(t.common.save)),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted || _profileId != profileId) return;
    final previous = _subscriptionTiers;
    final updated = Map<String, String>.of(previous);
    if (value.trim().isEmpty) {
      updated.remove(destination.id);
    } else {
      updated[destination.id] = value.trim();
    }
    setState(() => _subscriptionTiers = Map.unmodifiable(updated));
    try {
      await _preferences.setSubscriptionTier(profileId, destination.id, value);
    } on Object {
      if (mounted && _profileId == profileId) {
        setState(() => _subscriptionTiers = previous);
        showErrorSnackBar(context, t.common.error);
      }
    }
  }

  Future<void> _loadWatchmodeAvailability() async {
    final type = widget.tmdbType?.toLowerCase();
    final tmdbId = widget.tmdbId;
    if (!_watchmode.isConfigured ||
        type == null ||
        (type != 'movie' && type != 'tv') ||
        tmdbId == null ||
        tmdbId < 1 ||
        !widget.categories.contains(ExternalAccessCategory.video) ||
        widget.title.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _watchmodeResult = null;
          _watchmodeLoading = false;
        });
      }
      return;
    }

    final generation = ++_availabilityGeneration;
    final region = (_countryCode ?? _defaultCountryCode()).toUpperCase();
    if (mounted) {
      setState(() {
        _watchmodeLoading = true;
        _watchmodeResult = null;
      });
    }
    final result = await _watchmode.lookup(tmdbType: type, tmdbId: tmdbId, region: region);
    if (!mounted || generation != _availabilityGeneration || region != (_countryCode ?? _defaultCountryCode())) {
      return;
    }
    setState(() {
      _watchmodeResult = result;
      _watchmodeLoading = false;
    });
  }

  Iterable<Uri> _watchmodeUris(WatchmodeAvailabilitySource source) sync* {
    final native = PlatformDetector.isTV()
        ? (PlatformDetector.isAppleTV()
              ? source.tvosUrl
              : (Theme.of(context).platform == TargetPlatform.android ? source.androidTvUrl : null))
        : switch (Theme.of(context).platform) {
            TargetPlatform.iOS => source.iosUrl,
            TargetPlatform.android => source.androidUrl,
            _ => null,
          };
    for (final raw in {native, source.webUrl}.whereType<String>()) {
      final uri = Uri.tryParse(raw);
      if (uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty &&
          !uri.hasFragment &&
          !uri.hasPort) {
        yield uri;
      }
    }
  }

  Iterable<({ExternalAccessDestination destination, Uri uri})> _watchmodeTargets(
    WatchmodeAvailabilitySource source,
  ) sync* {
    final candidates = [
      ...ExternalAccessDirectory.forCategory(ExternalAccessCategory.video, region: source.region),
      ...ExternalAccessDirectory.forCategory(ExternalAccessCategory.rentals, region: source.region),
    ];
    for (final uri in _watchmodeUris(source)) {
      for (final destination in candidates) {
        final provider = destination.integrationDefinition(source.region.toLowerCase());
        if (!provider.officialHosts.contains(uri.host.toLowerCase())) continue;
        final decision = ActionPolicyEvaluator.evaluate(
          provider: provider,
          target: OfficialExternalTarget(providerId: destination.id, uri: uri),
          action: AccessAction.open,
          channel: DistributionChannel.unknown,
          countryCode: source.region,
          entityKind: widget.tmdbType?.toLowerCase() == 'movie'
              ? IntegrationEntityKind.movie
              : IntegrationEntityKind.series,
          now: DateTime.now(),
        );
        if (decision.decision == PolicyDecision.allowed) {
          yield (destination: destination, uri: uri);
          break;
        }
      }
    }
  }

  Future<void> _openWatchmodeSource(Iterable<Uri> urls) async {
    for (final target in urls) {
      try {
        if (await launchUrl(target, mode: LaunchMode.externalApplication)) return;
      } on Object {
        // Try another route for this provider if the platform could not open this URL.
      }
      if (!mounted) return;
    }
    if (mounted) showErrorSnackBar(context, t.common.error);
  }

  Widget _buildWatchmodeSection() {
    final result = _watchmodeResult;
    if (result == null || result.sources.isEmpty) return const SizedBox.shrink();
    final sources = [for (final source in result.sources) (source: source, targets: _watchmodeTargets(source).toList())]
      ..sort((a, b) {
        final aPreferred = _preferredProviderIds.contains(a.targets.firstOrNull?.destination.id);
        final bPreferred = _preferredProviderIds.contains(b.targets.firstOrNull?.destination.id);
        if (aPreferred != bPreferred) return aPreferred ? -1 : 1;
        return a.source.name.compareTo(b.source.name);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsGroup(
          title: t.explore.detail.watchOn,
          children: [
            for (final row in sources)
              FocusableListTile(
                leading: ConnectorBrandMark(
                  providerId: row.targets.firstOrNull?.destination.id ?? '',
                  name: row.source.name,
                  logoDomain: row.targets.firstOrNull?.destination.host,
                ),
                title: Text(row.source.name),
                subtitle: Text(
                  [row.source.typeLabel, row.source.region, ?row.source.price, ?row.source.format].join(' · '),
                ),
                trailing: row.targets.isEmpty ? null : const AppIcon(Symbols.open_in_new_rounded),
                onTap: row.targets.isEmpty ? null : () => _openWatchmodeSource(row.targets.map((target) => target.uri)),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16, top: 2, bottom: 8),
          child: Text(
            context.t.externalAccessUi.streamingAvailabilityPoweredByWatchmode,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  bool get _showAppleMusic =>
      _appleMusic.isAvailable &&
      !PlatformDetector.isAppleTV() &&
      widget.categories.contains(ExternalAccessCategory.music);

  Future<String?> _appleMusicQuery() async {
    final initial = [widget.title.trim(), widget.creator.trim()].where((part) => part.isNotEmpty).join(' ');
    if (initial.isNotEmpty) return initial.length <= 150 ? initial : String.fromCharCodes(initial.runes.take(75));
    var query = '';
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Apple Music'),
        content: TextField(
          autofocus: true,
          maxLength: 80,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(labelText: t.lending.search),
          onChanged: (value) => query = value,
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(t.common.cancel)),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, query.trim()), child: Text(t.lending.search)),
        ],
      ),
    );
  }

  Future<void> _searchAppleMusic() async {
    if (_appleMusicLoading || !_showAppleMusic) return;
    setState(() => _appleMusicLoading = true);
    final generation = _appleMusicGeneration;
    bool current() => mounted && generation == _appleMusicGeneration;
    try {
      final query = await _appleMusicQuery();
      if (query == null || query.isEmpty || !current()) return;
      if (!await _appleMusic.requestAuthorization()) {
        if (current()) showErrorSnackBar(context, t.common.error);
        return;
      }
      if (!current()) return;
      final songs = await _appleMusic.search(query);
      if (!current()) return;
      final selected = await showModalBottomSheet<AppleMusicSong>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.68,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                  child: Text(
                    context.t.externalAccessUi.appleMusic,
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                ),
                if (songs.isEmpty)
                  Expanded(child: Center(child: Text(t.messages.noResultsFound)))
                else
                  Expanded(
                    child: ListView(
                      children: [
                        for (final song in songs)
                          FocusableListTile(
                            leading: const AppIcon(Symbols.play_circle_rounded),
                            title: Text(song.title),
                            subtitle: Text([song.artist, ?song.album].join(' · ')),
                            onTap: () => Navigator.of(sheetContext).pop(song),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      if (selected == null || !current()) return;
      if (!await _appleMusic.canPlayCatalogContent()) {
        if (current()) showErrorSnackBar(context, t.common.error);
        return;
      }
      if (!current()) return;
      final localPlayer = Provider.of<MusicPlaybackService?>(context, listen: false);
      if (localPlayer != null && localPlayer.status != MusicPlaybackStatus.idle) {
        await localPlayer.stop();
      }
      if (!current()) return;
      await _appleMusic.play(selected);
      if (current()) {
        setState(() => _appleMusicPlaying = selected);
      } else {
        await _stopAppleMusic();
      }
    } on Object {
      if (current()) showErrorSnackBar(context, t.common.error);
    } finally {
      if (mounted) setState(() => _appleMusicLoading = false);
    }
  }

  Future<void> _stopAppleMusic() async {
    try {
      await _appleMusic.stop();
    } on Object {
      // The provider may be unavailable after a profile or platform transition.
    }
    if (mounted) setState(() => _appleMusicPlaying = null);
  }

  Widget _buildAppleMusicSection() {
    if (!_showAppleMusic) return const SizedBox.shrink();
    return SettingsGroup(
      title: 'Apple Music',
      children: [
        FocusableListTile(
          leading: const AppIcon(Symbols.music_note_rounded),
          title: Text(t.lending.search),
          subtitle: Text(context.t.externalAccessUi.appleMusic),
          trailing: _appleMusicLoading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const AppIcon(Symbols.search_rounded),
          onTap: _appleMusicLoading ? null : _searchAppleMusic,
        ),
        if (_appleMusicPlaying case final song?)
          FocusableListTile(
            leading: const AppIcon(Symbols.music_note_rounded),
            title: Text(song.title),
            subtitle: Text(song.artist),
            trailing: IconButton(
              tooltip: context.t.companionRemote.remote.stop,
              onPressed: _stopAppleMusic,
              icon: const AppIcon(Symbols.stop_rounded),
            ),
          ),
      ],
    );
  }

  String _sectionLabel(ExternalAccessCategory category) => switch (category) {
    ExternalAccessCategory.video => t.explore.detail.watchOn,
    ExternalAccessCategory.rentals => t.explore.detail.links,
    ExternalAccessCategory.books => t.fileSources.read,
    ExternalAccessCategory.audiobooks => t.fileSources.listen,
    ExternalAccessCategory.comics => t.fileSources.read,
    ExternalAccessCategory.music => t.fileSources.listen,
    ExternalAccessCategory.games => t.games.title,
  };

  @override
  void dispose() {
    _availabilityGeneration++;
    _filter.dispose();
    _commerceLinks.dispose();
    _watchmode.dispose();
    super.dispose();
  }

  Future<void> _open(BuildContext context, ExternalAccessDestination destination) async {
    final region = _countryCode ?? _defaultCountryCode();
    final uri = destination.searchUri(
      widget.title,
      creator: widget.creator,
      region: region,
      identifiers: widget.identifiers,
      gamePlatformIds: widget.gamePlatformIds,
    );
    final provider = destination.integrationDefinition(region.toLowerCase());
    final target = OfficialExternalTarget(providerId: destination.id, uri: uri);
    final decision = ActionPolicyEvaluator.evaluate(
      provider: provider,
      target: target,
      action: AccessAction.open,
      channel: DistributionChannel.unknown,
      countryCode: region,
      entityKind: IntegrationEntityKind.unknown,
      now: DateTime.now(),
    );
    if (decision.decision != PolicyDecision.allowed) {
      showErrorSnackBar(context, t.common.error);
      return;
    }
    var launchUri = target.uri;
    final commerceProviderId = destination.commerceProviderId;
    if (commerceProviderId != null) {
      final tracked = await _commerceLinks.resolve(
        providerId: commerceProviderId,
        destination: target.uri,
        isbn: const {'ebooks-comics', 'bookshop-comics', 'kobo-comics'}.contains(commerceProviderId)
            ? BookIdentifiers.preferred(widget.identifiers)
            : null,
      );
      if (!context.mounted) return;
      if (tracked != null) {
        final affiliateTarget = AffiliateExternalTarget(providerId: destination.id, uri: tracked);
        final affiliateDecision = ActionPolicyEvaluator.evaluate(
          provider: provider,
          target: affiliateTarget,
          action: AccessAction.open,
          channel: DistributionChannel.unknown,
          countryCode: region,
          entityKind: IntegrationEntityKind.unknown,
          now: DateTime.now(),
        );
        if (affiliateDecision.decision == PolicyDecision.allowed) launchUri = tracked;
      }
    }
    try {
      if (await launchUrl(launchUri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // best-effort: Report the same recovery state for platform handlers and launch errors.
    }
    if (context.mounted) showErrorSnackBar(context, t.common.error);
  }

  @override
  Widget build(BuildContext context) {
    final query = _filter.text.trim().toLowerCase();
    final region = _countryCode ?? _defaultCountryCode();
    final destinationsByCategory = {
      for (final category in widget.categories)
        category:
            ExternalAccessDirectory.forCategory(
                category,
                region: region,
              ).where((destination) => destination.name.toLowerCase().contains(query)).toList(growable: false)
              ..sort((a, b) {
                final aPreferred = _preferredProviderIds.contains(a.id);
                final bPreferred = _preferredProviderIds.contains(b.id);
                if (aPreferred != bPreferred) return aPreferred ? -1 : 1;
                if (category == ExternalAccessCategory.video) {
                  final aFreeAdSupported = a.accessModels.contains(ProviderAccessModel.freeAdSupported);
                  final bFreeAdSupported = b.accessModels.contains(ProviderAccessModel.freeAdSupported);
                  if (aFreeAdSupported != bFreeAdSupported) return aFreeAdSupported ? -1 : 1;
                }
                return a.name.compareTo(b.name);
              }),
    };
    final hasResults =
        destinationsByCategory.values.any((destinations) => destinations.isNotEmpty) ||
        _watchmodeLoading ||
        (_watchmodeResult?.sources.isNotEmpty ?? false) ||
        _showAppleMusic;
    return FocusedScrollScaffold(
      title: Text(t.explore.detail.links),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.title.trim().isNotEmpty)
                        Text(widget.title, style: Theme.of(context).textTheme.headlineSmall),
                      if (widget.creator.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(widget.creator, style: Theme.of(context).textTheme.bodyMedium),
                      ],
                    ],
                  ),
                ),
                FocusableTextField(
                  controller: _filter,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: t.lending.search,
                    prefixIcon: const AppIcon(Symbols.search_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey(_countryCode),
                  initialValue: _countryCode ?? _defaultCountryCode(),
                  decoration: InputDecoration(
                    labelText: t.explore.detail.country,
                    suffixIcon: _savingCountry
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                          )
                        : null,
                  ),
                  items: [
                    for (final countryCode in ExternalAccessDirectory.profileRegions)
                      DropdownMenuItem(value: countryCode, child: Text(countryCode)),
                  ],
                  onChanged: _savingCountry
                      ? null
                      : (countryCode) => countryCode == null ? null : _setCountry(countryCode),
                ),
                const SizedBox(height: 12),
                if (_watchmodeLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: LinearProgressIndicator(),
                  ),
                if (_watchmodeResult?.sources.isNotEmpty ?? false) ...[
                  _buildWatchmodeSection(),
                  const SizedBox(height: 8),
                ],
                if (_showAppleMusic) ...[_buildAppleMusicSection(), const SizedBox(height: 8)],
                for (final category in widget.categories)
                  if (destinationsByCategory[category]!.isNotEmpty)
                    SettingsGroup(
                      title: _sectionLabel(category),
                      children: [
                        for (final destination in destinationsByCategory[category]!)
                          FocusableListTile(
                            leading: ConnectorBrandMark(
                              providerId: destination.id,
                              name: destination.name,
                              logoDomain: destination.host,
                            ),
                            title: Text(destination.name),
                            subtitle: Text(
                              [
                                t.explore.detail.openOn(site: destination.name),
                                if (_subscriptionTiers[destination.id] case final tier?) 'Plan: $tier',
                                if (destination.commerceProviderId != null) 'Pleazyng may earn a commission',
                                ?destination.offerNote,
                              ].join(' · '),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: _preferredProviderIds.contains(destination.id)
                                      ? t.games.unfavorite
                                      : t.games.favorite,
                                  onPressed: () =>
                                      _setPreferred(destination.id, !_preferredProviderIds.contains(destination.id)),
                                  icon: AppIcon(
                                    _preferredProviderIds.contains(destination.id)
                                        ? Symbols.star_rounded
                                        : Symbols.star_outline_rounded,
                                  ),
                                ),
                                IconButton(
                                  tooltip: t.services.setPlanLabel,
                                  onPressed: () => unawaited(_editTier(destination)),
                                  icon: const AppIcon(Symbols.edit_rounded),
                                ),
                                const AppIcon(Symbols.open_in_new_rounded),
                              ],
                            ),
                            onTap: () => _open(context, destination),
                          ),
                      ],
                    ),
                if (!hasResults)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text(t.messages.noResultsFound)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
