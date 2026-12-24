import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../media/ids.dart';
import '../../media/media_backend.dart';
import '../../media/media_browser_dialect.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../providers/seerr_account_provider.dart';
import '../../services/discord_rpc_service.dart';
import '../../services/music/apple_music_kit_client.dart';
import '../../services/plezy_server.dart';
import '../../services/remote_streams/remote_stream_models.dart';
import '../../services/remote_streams/remote_streaming_provider.dart';
import '../../services/settings_service.dart';
import '../../services/trackers/tracker_constants.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../sources/source_oauth.dart';
import '../../utils/platform_detector.dart';
import '../../utils/apple_store_profile.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/connector_artwork.dart';
import '../../widgets/connector_brand_mark.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_search.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_section.dart';
import '../iptv/add_iptv_source_screen.dart';
import '../games/games_screen.dart';
import '../sources/add_source_screen.dart';
import '../sources/podcasts_screen.dart';
import '../sources/source_widgets.dart';
import 'add_connection_screen.dart';
import 'add_jellyfin_screen.dart';
import 'apple_music_connector_screen.dart';
import 'connector_grid.dart';
import 'hardcover_settings_screen.dart';
import 'integration_matches_screen.dart';
import 'remote_streaming_settings_screen.dart';
import 'seerr_connect_screen.dart';
import 'seerr_settings_screen.dart';
import 'tracker_connection_availability.dart';
import 'tracker_service_info.dart';

/// Entry point for in-app sources and account integrations.
class ServicesSettingsScreen extends StatefulWidget {
  const ServicesSettingsScreen({super.key, this.connectorsOnly = false, this.optionsOnly = false});

  final bool connectorsOnly;
  final bool optionsOnly;

  @override
  State<ServicesSettingsScreen> createState() => _ServicesSettingsScreenState();
}

class _ServicesSettingsScreenState extends State<ServicesSettingsScreen> {
  final _appleMusic = AppleMusicKitClient();
  late final Future<bool> _appleMusicAvailable = PlatformDetector.isAppleTV()
      ? Future.value(false)
      : _appleMusic.hasNativeSupport();

  @override
  Widget build(BuildContext context) {
    if (widget.optionsOnly) return _buildOptions();
    final profileId = context.watch<ActiveProfileProvider?>()?.activeId;
    return FutureBuilder<bool>(
      future: _appleMusicAvailable,
      builder: (context, snapshot) => ConnectorGrid(
        initialQuery: SettingsSearchRequest.of(context) ?? '',
        groups: _groups(context, profileId, appleMusicAvailable: snapshot.data == true),
        onSettings: widget.connectorsOnly ? null : _openSettings,
      ),
    );
  }

  List<ConnectorGroup> _groups(BuildContext context, String? profileId, {required bool appleMusicAvailable}) {
    final sourceKinds = context.select<SourceController?, Set<FileSourceKind>>(
      (sources) => {
        if (sources != null && sources.profileId == profileId && !sources.loading)
          for (final source in sources.sources) source.kind,
      },
    );
    final servers = context.watch<MultiServerProvider?>();
    final onlineBackends = <MediaBackend>{
      if (servers != null)
        for (final id in servers.onlineServerIds)
          if (servers.getClientForServer(ServerId(id)) case final client?) client.backend,
    };
    final connectedServices = appleStoreRestricted
        ? const <RemoteStreamService>{}
        : context.select<RemoteStreamingProvider?, Set<RemoteStreamService>>(
            (remote) => {
              if (remote?.profileId == profileId)
                for (final service in RemoteStreamService.values)
                  if (remote?.accountFor(service) != null) service,
            },
          );
    final hasAddons =
        !appleStoreRestricted &&
        context.select<RemoteStreamingProvider?, bool>(
          (remote) => remote?.profileId == profileId && remote?.addons.isNotEmpty == true,
        );
    final seerrConnected = context.watch<SeerrAccountProvider?>()?.isConnected == true;
    final strings = t.connectorBrowser;

    ConnectorCardEntry server(MediaBackend backend, String name, String description, Widget setup) =>
        ConnectorCardEntry(
          id: backend.id,
          title: name,
          description: description,
          artwork: switch (backend) {
            MediaBackend.plex => ConnectorArtwork.plex,
            MediaBackend.jellyfin => ConnectorArtwork.jellyfin,
            MediaBackend.emby => ConnectorArtwork.emby,
          },
          action: onlineBackends.contains(backend) ? strings.add : t.common.connect,
          status: onlineBackends.contains(backend) ? ConnectorStatus.connected : null,
          onOpen: () => _open(setup),
        );

    ConnectorCardEntry file(FileSourceKind kind, String description, ConnectorArtwork artwork) {
      final requiresMobileRegistration =
          kind == FileSourceKind.googleDrive &&
          SourceOAuthService.usesNativeGoogle &&
          !SourceOAuthService.nativeGoogleConfigured;
      final name = sourceKindName(kind);
      return ConnectorCardEntry(
        id: kind.name,
        title: name,
        description: description,
        artwork: artwork,
        action: requiresMobileRegistration ? strings.requirements : strings.add,
        status: requiresMobileRegistration
            ? ConnectorStatus.setupRequired
            : sourceKinds.contains(kind)
            ? ConnectorStatus.configured
            : null,
        onOpen: requiresMobileRegistration
            ? () => _showRequirement(name, t.sourceSetup.cloudMobileBuildRequired)
            : () => _open(AddSourceScreen(initialKind: kind)),
      );
    }

    return [
      ConnectorGroup(
        id: 'media',
        title: strings.media,
        entries: [
          server(MediaBackend.plex, 'Plex', strings.plex, const AddConnectionScreen(backend: MediaBackend.plex)),
          server(MediaBackend.jellyfin, 'Jellyfin', strings.jellyfin, const AddJellyfinScreen()),
          server(MediaBackend.emby, 'Emby', strings.emby, const AddJellyfinScreen(dialect: MediaBrowserDialect.emby)),
          ConnectorCardEntry(
            id: 'iptv',
            title: 'IPTV',
            description: strings.iptv,
            artwork: ConnectorArtwork.iptv,
            action: strings.add,
            onOpen: () => _open(const AddIptvSourceScreen()),
          ),
        ],
      ),
      ConnectorGroup(
        id: 'files',
        title: strings.files,
        entries: [
          if (PlatformDetector.isDesktopOS()) file(FileSourceKind.local, strings.local, ConnectorArtwork.local),
          if (SourceOAuthService.supportsSignIn) ...[
            file(FileSourceKind.googleDrive, strings.googleDrive, ConnectorArtwork.googleDrive),
            file(FileSourceKind.oneDrive, strings.oneDrive, ConnectorArtwork.oneDrive),
            file(FileSourceKind.dropbox, strings.dropbox, ConnectorArtwork.dropbox),
          ],
          file(FileSourceKind.webdav, strings.webdav, ConnectorArtwork.webdav),
          file(FileSourceKind.smb, strings.smb, ConnectorArtwork.smb),
          file(FileSourceKind.sftp, strings.sftp, ConnectorArtwork.sftp),
          file(FileSourceKind.ftp, strings.ftp, ConnectorArtwork.ftp),
          file(FileSourceKind.nfs, strings.nfs, ConnectorArtwork.nfs),
          file(FileSourceKind.dlna, strings.dlna, ConnectorArtwork.dlna),
          file(FileSourceKind.s3, strings.s3, ConnectorArtwork.s3),
        ],
      ),
      ConnectorGroup(
        id: 'reading-audio',
        title: strings.readingAudio,
        entries: [
          file(FileSourceKind.audiobookshelf, strings.audiobookshelf, ConnectorArtwork.audiobookshelf),
          file(FileSourceKind.bookorbit, strings.bookorbit, ConnectorArtwork.bookorbit),
          file(FileSourceKind.komga, strings.komga, ConnectorArtwork.komga),
          file(FileSourceKind.opds, strings.opds, ConnectorArtwork.opds),
          file(FileSourceKind.openSubsonic, strings.openSubsonic, ConnectorArtwork.openSubsonic),
          ConnectorCardEntry(
            id: 'podcasts',
            title: t.podcasts.title,
            description: strings.podcasts,
            artwork: ConnectorArtwork.podcasts,
            action: strings.open,
            status:
                sourceKinds.any((kind) => kind == FileSourceKind.podcastRss || kind == FileSourceKind.audiobookshelf)
                ? ConnectorStatus.configured
                : null,
            onOpen: () => _open(const PodcastsScreen()),
          ),
          if (profileId != null)
            ConnectorCardEntry(
              id: 'hardcover',
              title: t.services.hardcover,
              description: strings.hardcover,
              artwork: ConnectorArtwork.hardcover,
              action: strings.open,
              onOpen: () => _open(HardcoverSettingsScreen(profileId: profileId)),
            ),
          if (appleMusicAvailable)
            ConnectorCardEntry(
              id: 'apple-music',
              title: 'Apple Music',
              description: '${t.services.appleMusicDescription} ${t.services.appleMusicSubscription}',
              artwork: ConnectorArtwork.appleMusic,
              action: strings.open,
              onOpen: () => _open(AppleMusicConnectorScreen(client: _appleMusic)),
            ),
        ],
      ),
      ConnectorGroup(
        id: 'tracking',
        title: strings.tracking,
        entries: [
          for (final tracker in TrackerServiceInfo.all) _tracker(context, tracker),
          ConnectorCardEntry(
            id: 'seerr',
            title: t.services.names.seerr,
            description: t.services.seerrDescription,
            artwork: ConnectorArtwork.seerr,
            action: seerrConnected ? strings.manage : t.common.connect,
            status: seerrConnected ? ConnectorStatus.connected : null,
            onOpen: () => _open(seerrConnected ? const SeerrSettingsScreen() : const SeerrConnectScreen()),
          ),
        ],
      ),
      if (!appleStoreRestricted && profileId != null && PlatformDetector.supportsGameLibrary())
        ConnectorGroup(
          id: 'gaming',
          title: t.games.title,
          entries: [
            ConnectorCardEntry(
              id: 'games',
              title: t.games.title,
              description: t.games.enableDescription,
              artwork: ConnectorArtwork.games,
              searchTerms: [
                t.games.steam,
                t.games.moonlight,
                t.games.moonlightWeb,
                'RomM',
                'Steam',
                'Sunshine',
                'Moonlight',
              ],
              action: SettingsService.instance.read(SettingsService.showGamesTabForProfile(profileId))
                  ? strings.open
                  : strings.setUp,
              onOpen: () => sourceAction(context, () => _openGames(profileId)),
            ),
          ],
        ),
      if (!appleStoreRestricted)
        ConnectorGroup(
          id: 'streaming',
          title: strings.streaming,
          entries: [
            for (final service in RemoteStreamService.values)
              ConnectorCardEntry(
                id: service.brandId,
                title: service.displayName,
                description: service.description,
                artwork: service.artwork,
                action: connectedServices.contains(service) ? strings.manage : t.common.connect,
                status: connectedServices.contains(service) ? ConnectorStatus.connected : null,
                onOpen: () => _open(RemoteStreamingSettingsScreen(service: service)),
              ),
            ConnectorCardEntry(
              id: 'stremio',
              title: t.streaming.addons,
              description: strings.stremio,
              artwork: ConnectorArtwork.stremio,
              action: strings.open,
              status: hasAddons ? ConnectorStatus.configured : null,
              onOpen: () => _open(const RemoteStreamingSettingsScreen(addonsOnly: true)),
            ),
          ],
        ),
    ];
  }

  ConnectorCardEntry _tracker(BuildContext context, TrackerServiceInfo tracker) {
    final connected = tracker.isConnected(context);
    final requirement = connected ? null : trackerConnectionRequirement(tracker.service);
    return ConnectorCardEntry(
      id: tracker.service.name,
      title: tracker.displayName,
      description: tracker.description,
      artwork: switch (tracker.service) {
        TrackerService.trakt => ConnectorArtwork.trakt,
        TrackerService.mal => ConnectorArtwork.mal,
        TrackerService.anilist => ConnectorArtwork.anilist,
        TrackerService.simkl => ConnectorArtwork.simkl,
        TrackerService.mdblist => ConnectorArtwork.mdblist,
      },
      action: connected
          ? t.connectorBrowser.manage
          : switch (requirement) {
              TrackerConnectionRequirement.appRegistration => t.connectorBrowser.requirements,
              TrackerConnectionRequirement.userRelay => t.connectorBrowser.setUp,
              null => t.common.connect,
            },
      status: connected
          ? ConnectorStatus.connected
          : requirement != null
          ? ConnectorStatus.setupRequired
          : null,
      onOpen: () {
        if (connected) {
          _open(tracker.buildSettingsScreen());
        } else {
          switch (requirement) {
            case TrackerConnectionRequirement.appRegistration:
              _showRequirement(tracker.displayName, TrackerConnectionRequirement.appRegistration.message);
            case TrackerConnectionRequirement.userRelay:
              _editUserRelay(context);
            case null:
              tracker.startConnection(context);
          }
        }
      },
    );
  }

  void _open(Widget screen) {
    Navigator.of(context).push<Object?>(MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _openGames(String profileId) async {
    if (appleStoreRestricted) return;
    final active = context.read<ActiveProfileProvider>();
    if (!PlatformDetector.supportsGameLibrary() || active.activeId != profileId) return;
    await SettingsService.instance.write(SettingsService.showGamesTabForProfile(profileId), true);
    if (!mounted || active.activeId != profileId) return;
    setState(() {});
    _open(const GamesScreen());
  }

  void _showRequirement(String name, String description) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(name),
        content: Text(description),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t.common.close))],
      ),
    );
  }

  void _openSettings() => _open(const ServicesSettingsScreen(optionsOnly: true));

  Widget _buildOptions() => StatefulBuilder(
    builder: (context, update) {
      final profileId = context.watch<ActiveProfileProvider?>()?.activeId;
      return SettingsPage(
        title: Text(t.connectorBrowser.settings),
        searchable: true,
        children: [
          SettingsGroup(
            children: [
              FocusableListTile(
                leading: const AppIcon(Symbols.dns_rounded),
                title: Text(t.services.userRelayTitle),
                subtitle: Text(
                  configuredUserRelayBaseUrl == null ? t.services.userRelayOff : t.services.userRelayConfigured,
                ),
                onTap: () async {
                  await _editUserRelay(context);
                  if (context.mounted) update(() {});
                },
              ),
              if (profileId != null)
                FocusableListTile(
                  leading: const AppIcon(Symbols.link_rounded),
                  title: Text(t.services.linkedCatalogTitles),
                  onTap: () => _open(IntegrationMatchesScreen(profileId: profileId)),
                ),
              if (!appleStoreRestricted)
                FocusableListTile(
                  leading: const AppIcon(Symbols.cloud_rounded),
                  title: Text(t.streaming.title),
                  onTap: () => _open(const RemoteStreamingSettingsScreen()),
                ),
            ],
          ),
          if (profileId != null && PlatformDetector.supportsGameLibrary())
            SettingsGroup(
              title: t.games.title,
              children: [
                SettingSwitchTile(
                  pref: SettingsService.showGamesTabForProfile(profileId),
                  icon: Symbols.sports_esports_rounded,
                  title: t.games.enable,
                  subtitle: t.games.enableDescription,
                ),
              ],
            ),
          if (DiscordRPCService.isAvailable)
            SettingsGroup(
              children: [
                SettingSwitchTile(
                  pref: SettingsService.enableDiscordRPC,
                  icon: Symbols.chat_rounded,
                  secondary: const ConnectorBrandMark(providerId: 'discord', name: 'Discord'),
                  title: t.settings.discordRichPresence,
                  subtitle: t.settings.discordRichPresenceDescription,
                ),
              ],
            ),
          const SizedBox(height: 24),
        ],
      );
    },
  );

  Future<void> _editUserRelay(BuildContext context) async {
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _UserRelayDialog(initialValue: configuredUserRelayBaseUrl ?? ''),
    );
    if (value == null || !context.mounted) return;
    final normalized = value.trim().isEmpty ? null : normalizeUserRelayBaseUrl(value);
    await SettingsService.instance.write(SettingsService.userRelayBaseUrl, normalized);
    if (mounted) setState(() {});
  }
}

class _UserRelayDialog extends StatefulWidget {
  const _UserRelayDialog({required this.initialValue});

  final String initialValue;

  @override
  State<_UserRelayDialog> createState() => _UserRelayDialogState();
}

class _UserRelayDialogState extends State<_UserRelayDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;
  bool _testing = false;
  bool? _reachable;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t.services.userRelayTitle),
    content: Form(
      key: _formKey,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.services.userRelayPrivacy),
            const SizedBox(height: 16),
            TextFormField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() => _reachable = null),
              decoration: InputDecoration(labelText: t.services.userRelayAddress, hintText: t.services.userRelayHint),
              validator: (input) {
                if (input == null || input.trim().isEmpty) return null;
                try {
                  normalizeUserRelayBaseUrl(input);
                  return null;
                } on FormatException {
                  return t.services.userRelayInvalid;
                }
              },
            ),
            if (_reachable != null) Text(_reachable! ? t.services.userRelayReachable : t.services.userRelayUnreachable),
          ],
        ),
      ),
    ),
    actions: [
      if (configuredUserRelayBaseUrl != null)
        TextButton(onPressed: () => Navigator.pop(context, ''), child: Text(t.common.clear)),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(t.common.cancel)),
      TextButton(
        onPressed: _testing || _controller.text.trim().isEmpty
            ? null
            : () async {
                if (_formKey.currentState?.validate() != true) return;
                final candidate = _controller.text.trim();
                setState(() {
                  _testing = true;
                  _reachable = null;
                });
                final result = await verifyUserRelayHealth(candidate);
                if (!mounted) return;
                setState(() {
                  _testing = false;
                  if (candidate == _controller.text.trim()) _reachable = result;
                });
              },
        child: Text(_testing ? t.common.loading : t.services.userRelayVerify),
      ),
      FilledButton(
        onPressed: () {
          if (_formKey.currentState?.validate() ?? false) {
            Navigator.pop(context, _controller.text.trim());
          }
        },
        child: Text(t.common.save),
      ),
    ],
  );
}
