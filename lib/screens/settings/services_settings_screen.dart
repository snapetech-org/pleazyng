import '../../profiles/active_profile_provider.dart';
import '../../media/media_backend.dart';
import '../../utils/platform_detector.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../models/catalog/catalog_item.dart';
import '../../providers/seerr_account_provider.dart';
import '../../services/remote_streams/remote_streaming_provider.dart';
import '../../services/discord_rpc_service.dart';
import '../../services/music/apple_music_kit_client.dart';
import '../../services/plezy_server.dart';
import '../../services/settings_service.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/catalog_source_logo.dart';
import '../../widgets/backend_badge.dart';
import '../../widgets/connector_brand_mark.dart';
import '../../widgets/provider_mark.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_section.dart';
import 'add_connection_screen.dart';
import 'apple_music_connector_screen.dart';
import 'hardcover_settings_screen.dart';
import '../sources/add_source_screen.dart';
import '../sources/podcasts_screen.dart';
import 'integration_matches_screen.dart';
import 'seerr_connect_screen.dart';
import 'seerr_settings_screen.dart';
import 'remote_streaming_settings_screen.dart';
import 'tracker_service_info.dart';
import 'tracker_connection_availability.dart';

/// Entry point for in-app sources and account integrations.
class ServicesSettingsScreen extends StatefulWidget {
  const ServicesSettingsScreen({super.key, this.connectorsOnly = false});

  final bool connectorsOnly;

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
    final profileId = context.watch<ActiveProfileProvider?>()?.activeId;
    return FocusedScrollScaffold(
      title: Text(t.services.title),
      slivers: [
        SliverList(
          delegate: SliverChildListDelegate([
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SettingsHelpHint(text: t.services.hubSubtitle),
            ),
            SettingsGroup(
              children: [
                FocusableListTile(
                  leading: const _MediaServerMarks(),
                  title: Text(t.addServer.addConnectionTitle),
                  subtitle: Text(t.connections.addConnectionSubtitleNoProfile),
                  trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                  onTap: () => Navigator.push<bool>(
                    context,
                    MaterialPageRoute<bool>(builder: (_) => const AddConnectionScreen()),
                  ),
                ),
                FocusableListTile(
                  leading: const _FileSourceMarks(),
                  title: Text(t.fileSources.title),
                  subtitle: Text(t.fileSources.subtitle),
                  trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                  onTap: () =>
                      Navigator.push<bool>(context, MaterialPageRoute<bool>(builder: (_) => const AddSourceScreen())),
                ),
                FocusableListTile(
                  leading: const AppIcon(Symbols.podcasts_rounded),
                  title: Text(t.podcasts.title),
                  subtitle: Text(t.podcasts.discover),
                  trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PodcastsScreen())),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SettingsGroup(
              title: t.services.integrations,
              children: [
                for (final info in TrackerServiceInfo.all)
                  _TrackerHubRow(info, onConfigureRelay: () => _editUserRelay(context)),
                _seerr(),
                _remoteStreaming(),
                FocusableListTile(
                  leading: ConnectorBrandMark(providerId: 'hardcover', name: t.services.hardcover),
                  title: Text(t.services.hardcover),
                  trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                  onTap: profileId == null
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(builder: (_) => HardcoverSettingsScreen(profileId: profileId)),
                        ),
                ),
                FutureBuilder<bool>(
                  future: _appleMusicAvailable,
                  builder: (context, snapshot) => snapshot.data != true
                      ? const SizedBox.shrink()
                      : FocusableListTile(
                          leading: ConnectorBrandMark(providerId: 'apple-music', name: t.externalAccessUi.appleMusic),
                          title: Text(t.externalAccessUi.appleMusic),
                          subtitle: Text(t.services.appleMusicDescription),
                          trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                          onTap: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(builder: (_) => AppleMusicConnectorScreen(client: _appleMusic)),
                          ),
                        ),
                ),
              ],
            ),
            if (!widget.connectorsOnly)
              SettingsGroup(
                children: [
                  FocusableListTile(
                    leading: const AppIcon(Symbols.dns_rounded),
                    title: Text(t.services.userRelayTitle),
                    subtitle: Text(
                      configuredUserRelayBaseUrl == null ? t.services.userRelayOff : t.services.userRelayConfigured,
                    ),
                    trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                    onTap: () => _editUserRelay(context),
                  ),
                  if (profileId != null)
                    FocusableListTile(
                      leading: const AppIcon(Symbols.link_rounded),
                      title: Text(t.services.linkedCatalogTitles),
                      trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(builder: (_) => IntegrationMatchesScreen(profileId: profileId)),
                      ),
                    ),
                ],
              ),
            if (!widget.connectorsOnly && profileId != null && PlatformDetector.supportsGameLibrary())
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
            if (!widget.connectorsOnly && DiscordRPCService.isAvailable)
              SettingsGroup(
                title: t.services.integrations,
                children: [
                  SettingSwitchTile(
                    pref: SettingsService.enableDiscordRPC,
                    icon: Symbols.chat_rounded,
                    secondary: ConnectorBrandMark(providerId: 'discord', name: 'Discord'),
                    title: t.settings.discordRichPresence,
                    subtitle: t.settings.discordRichPresenceDescription,
                  ),
                ],
              ),
            const SizedBox(height: 24),
          ]),
        ),
      ],
    );
  }

  Future<void> _editUserRelay(BuildContext context) async {
    final controller = TextEditingController(text: configuredUserRelayBaseUrl ?? '');
    final formKey = GlobalKey<FormState>();
    var testing = false;
    bool? reachable;
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          title: Text(t.services.userRelayTitle),
          content: Form(
            key: formKey,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.services.userRelayPrivacy),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: controller,
                    autofocus: true,
                    keyboardType: TextInputType.url,
                    onChanged: (_) => update(() => reachable = null),
                    decoration: InputDecoration(
                      labelText: t.services.userRelayAddress,
                      hintText: t.services.userRelayHint,
                    ),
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
                  if (reachable != null)
                    Text(reachable! ? t.services.userRelayReachable : t.services.userRelayUnreachable),
                ],
              ),
            ),
          ),
          actions: [
            if (configuredUserRelayBaseUrl != null)
              TextButton(onPressed: () => Navigator.pop(dialogContext, ''), child: Text(t.common.clear)),
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(t.common.cancel)),
            TextButton(
              onPressed: testing || controller.text.trim().isEmpty
                  ? null
                  : () async {
                      if (formKey.currentState?.validate() != true) return;
                      final candidate = controller.text.trim();
                      update(() {
                        testing = true;
                        reachable = null;
                      });
                      final result = await verifyUserRelayHealth(candidate);
                      if (!dialogContext.mounted) return;
                      update(() {
                        testing = false;
                        if (candidate == controller.text.trim()) reachable = result;
                      });
                    },
              child: Text(testing ? t.common.loading : t.services.userRelayVerify),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.pop(dialogContext, controller.text.trim());
                }
              },
              child: Text(t.common.save),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (value == null || !context.mounted) return;
    final normalized = value.trim().isEmpty ? null : normalizeUserRelayBaseUrl(value);
    await SettingsService.instance.write(SettingsService.userRelayBaseUrl, normalized);
    if (mounted) setState(() {});
  }

  Widget _seerr() => Consumer<SeerrAccountProvider>(
    builder: (context, account, _) => _ServiceHubRow(
      leading: const CatalogSourceLogo(CatalogSourceId.seerr, size: 24),
      title: t.services.names.seerr,
      description: t.services.seerrDescription,
      username: account.isConnected ? account.displayName : null,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => account.isConnected ? const SeerrSettingsScreen() : const SeerrConnectScreen(),
          ),
        );
      },
    ),
  );

  Widget _remoteStreaming() => Consumer<RemoteStreamingProvider>(
    builder: (context, streaming, _) {
      final configured = streaming.accounts.length + streaming.addons.length;
      return FocusableListTile(
        leading: const AppIcon(Symbols.play_circle_rounded, fill: 1),
        title: Text(t.streaming.title),
        subtitle: Text(
          streaming.loading
              ? t.streaming.subtitle
              : configured == 0
              ? t.streaming.addonsDescription
              : t.streaming.connectionsConfigured(count: configured),
        ),
        trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RemoteStreamingSettingsScreen())),
      );
    },
  );
}

/// Hub row for a watch tracker. Owns the `watch` on that service's account
/// provider so only this row rebuilds when the connection state changes.
class _TrackerHubRow extends StatelessWidget {
  final TrackerServiceInfo info;
  final VoidCallback onConfigureRelay;

  const _TrackerHubRow(this.info, {required this.onConfigureRelay});

  @override
  Widget build(BuildContext context) {
    final connected = info.isConnected(context);
    final requirement = connected ? null : trackerConnectionRequirement(info.service);
    return _ServiceHubRow(
      leading: CatalogSourceLogo(info.logoSource, size: 24),
      title: info.displayName,
      description: info.description,
      username: connected ? info.username(context) : null,
      disconnectedStatus: requirement?.message,
      onTap: requirement == TrackerConnectionRequirement.appRegistration
          ? null
          : () {
              if (connected) {
                Navigator.push(context, MaterialPageRoute(builder: (_) => info.buildSettingsScreen()));
              } else if (requirement == TrackerConnectionRequirement.userRelay) {
                onConfigureRelay();
              } else {
                info.startConnection(context);
              }
            },
    );
  }
}

class _ServiceHubRow extends StatelessWidget {
  final Widget leading;
  final String title;
  final String description;

  /// Non-null when connected. When null, the subtitle shows "Not connected".
  final String? username;

  final String? disconnectedStatus;
  final VoidCallback? onTap;

  const _ServiceHubRow({
    required this.leading,
    required this.title,
    required this.description,
    required this.username,
    this.disconnectedStatus,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FocusableListTile(
      leading: leading,
      title: Text(title),
      subtitle: Text(
        '${username != null ? t.services.connectedAs(username: username!) : disconnectedStatus ?? t.services.notConnected} · $description',
      ),
      trailing: onTap == null ? null : const AppIcon(Symbols.chevron_right_rounded, fill: 1),
      onTap: onTap,
    );
  }
}

class _MediaServerMarks extends StatelessWidget {
  const _MediaServerMarks();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BackendBadge(backend: MediaBackend.plex, size: 22),
      SizedBox(width: 4),
      BackendBadge(backend: MediaBackend.jellyfin, size: 22),
      SizedBox(width: 4),
      BackendBadge(backend: MediaBackend.emby, size: 22),
    ],
  );
}

class _FileSourceMarks extends StatelessWidget {
  const _FileSourceMarks();

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ProviderMark('google_drive.png', size: 22),
      SizedBox(width: 3),
      ProviderMark('onedrive.svg', size: 22),
      SizedBox(width: 3),
      ProviderMark('dropbox.png', size: 22),
    ],
  );
}
