import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../../services/remote_streams/real_debrid_client.dart';
import '../../services/remote_streams/additional_debrid_clients.dart';
import '../../services/remote_streams/remote_stream_models.dart';
import '../../services/remote_streams/remote_streaming_provider.dart';
import '../../services/remote_streams/stremio_account_client.dart';
import '../../services/remote_streams/stremio_addon_client.dart';
import '../../sources/source_controller.dart';
import '../../utils/snackbar_helper.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/connector_artwork.dart';
import '../../widgets/device_code_dialog.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/pending_auth_dialog.dart';
import '../../widgets/settings_section.dart';
import '../remote_streams/remote_cloud_files_screen.dart';
import '../../utils/apple_store_profile.dart';

enum _AddonMenuAction { configure, checkForUpdates, moveUp, moveDown, remove }

class RemoteStreamingSettingsScreen extends StatelessWidget {
  const RemoteStreamingSettingsScreen({super.key, this.service, this.addonsOnly = false})
    : assert(service == null || !addonsOnly);

  final RemoteStreamService? service;
  final bool addonsOnly;

  @override
  Widget build(BuildContext context) => appleStoreRestricted
      ? const Scaffold(body: SizedBox.shrink())
      : _UnsignedRemoteStreamingSettingsScreen(service: service, addonsOnly: addonsOnly);
}

class _UnsignedRemoteStreamingSettingsScreen extends StatefulWidget {
  const _UnsignedRemoteStreamingSettingsScreen({required this.service, required this.addonsOnly});

  final RemoteStreamService? service;
  final bool addonsOnly;

  @override
  State<_UnsignedRemoteStreamingSettingsScreen> createState() => _RemoteStreamingSettingsScreenState();
}

enum _TorBoxConnectionMethod { deviceCode, apiKey }

class _RemoteStreamingSettingsScreenState extends State<_UnsignedRemoteStreamingSettingsScreen> {
  bool _connecting = false;
  bool _cloudMetadataSaving = false;
  String? _cloudMetadataProfile;
  SourceController? _cloudMetadataController;
  Future<bool>? _cloudMetadataFuture;
  final Set<String> _checkingAddonIds = {};
  final Set<String> _configuringAddonIds = {};

  Future<void> _copyAuthorizationCode(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      showAppSnackBar(context, t.services.deviceCode.codeCopied);
    }
  }

  Widget _copyableAuthorizationCode(String value, {required String copyLabel}) {
    final theme = Theme.of(context);
    return Center(
      child: CopyTapRegion(
        onCopy: () => _copyAuthorizationCode(value),
        semanticLabel: copyLabel,
        semanticValue: value,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppIcon(Symbols.content_copy_rounded, size: 16),
                  const SizedBox(width: 6),
                  Text(copyLabel, style: theme.textTheme.labelSmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addAddon() async {
    final result = await showDialog<({String address, bool allowHttp})>(
      context: context,
      builder: (context) => const _AddAddonDialog(),
    );
    if (result == null || !mounted) {
      return;
    }
    try {
      final installed = await _installAddonFromAddress(result.address, allowHttp: result.allowHttp);
      if (installed == true && mounted) {
        showAppSnackBar(context, t.streaming.addonInstalled);
      }
    } on StremioAddonException {
      if (mounted) {
        showAppSnackBar(context, t.streaming.addonError);
      }
    } on Object {
      if (mounted) {
        showAppSnackBar(context, t.streaming.addonError);
      }
    }
  }

  Future<bool?> _installAddonFromAddress(String address, {required bool allowHttp}) async {
    final streaming = context.read<RemoteStreamingProvider>();
    final profile = streaming.profileId;
    if (profile == null || !streaming.isReady) return null;
    final configuration = await streaming.inspectAddon(address, allowHttp: allowHttp);
    if (!mounted || streaming.profileId != profile || !streaming.isReady) return null;
    Map<String, String> values = configuration.initialValues;
    if (configuration.fields.isNotEmpty) {
      final configured = await showDialog<Map<String, String>>(
        context: context,
        builder: (_) => _StremioAddonConfigurationDialog(
          title: configuration.manifest['name'] as String? ?? t.streaming.addons,
          fields: configuration.fields,
          initialValues: configuration.initialValues,
          useCheckboxDefaults: !configuration.isConfiguredAddress,
        ),
      );
      if (configured == null) return null;
      values = configured;
    } else if (configuration.isRequired) {
      throw const StremioAddonException(StremioAddonFailure.unsupportedResource);
    }
    if (!mounted || streaming.profileId != profile || !streaming.isReady) return null;
    await streaming.installAddon(
      address,
      allowHttp: allowHttp,
      configurationValues: values,
      expectedManifestId: configuration.manifest['id'] as String,
    );
    return true;
  }

  Future<void> _configureAddon(StremioAddonInstallation addon) async {
    if (addon.configurationSchema.isEmpty ||
        addon.configurationBaseUrl == null ||
        !_configuringAddonIds.add(addon.id)) {
      return;
    }
    final streaming = context.read<RemoteStreamingProvider>();
    final profile = streaming.profileId;
    setState(() {});
    try {
      final values = await showDialog<Map<String, String>>(
        context: context,
        builder: (_) => _StremioAddonConfigurationDialog(
          title: addon.name,
          fields: addon.configurationSchema,
          initialValues: addon.configurationValues,
        ),
      );
      if (values == null || !mounted || streaming.profileId != profile || !streaming.isReady) return;
      await streaming.configureAddon(addon.id, values);
      if (mounted && streaming.profileId == profile) {
        showAppSnackBar(context, t.streaming.addonInstalled);
      }
    } on Object {
      if (mounted && streaming.profileId == profile) {
        showAppSnackBar(context, t.streaming.addonError);
      }
    } finally {
      _configuringAddonIds.remove(addon.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _checkAddonUpdate(StremioAddonInstallation addon) async {
    if (!_checkingAddonIds.add(addon.id)) {
      return;
    }
    final streaming = context.read<RemoteStreamingProvider>();
    final profile = streaming.profileId;
    setState(() {});
    try {
      final check = await streaming.checkAddonUpdate(addon.id);
      if (!mounted || streaming.profileId != profile || !streaming.isReady) {
        return;
      }
      if (!check.hasChanges) {
        showAppSnackBar(context, t.update.latestVersion);
        return;
      }
      final latestName = check.latestManifest['name'] as String;
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(t.update.available),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(addon.name, style: Theme.of(dialogContext).textTheme.titleSmall),
                if (latestName != addon.name) ...[
                  const SizedBox(height: 4),
                  Text(latestName, style: Theme.of(dialogContext).textTheme.titleMedium),
                ],
                const SizedBox(height: 12),
                Text(t.update.currentVersion(version: check.currentVersion)),
                Text(t.update.versionAvailable(version: check.latestVersion)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(t.common.later)),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(t.common.confirm)),
          ],
        ),
      );
      if (approved != true || !mounted || streaming.profileId != profile || !streaming.isReady) {
        return;
      }
      await streaming.applyAddonUpdate(check);
      if (mounted && streaming.profileId == profile) {
        showAppSnackBar(context, t.update.latestVersion);
      }
    } on Object {
      if (mounted && streaming.profileId == profile) {
        showAppSnackBar(context, t.update.checkFailed);
      }
    } finally {
      _checkingAddonIds.remove(addon.id);
      if (mounted) {
        setState(() {});
      }
    }
  }

  Future<void> _importFromStremio() async {
    if (_connecting) {
      return;
    }
    final streaming = context.read<RemoteStreamingProvider>();
    final profile = streaming.profileId;
    if (profile == null || !streaming.isReady) {
      return;
    }
    if (streaming.addons.length >= 50) {
      showAppSnackBar(context, t.streaming.stremioImportLimitReached);
      return;
    }

    setState(() => _connecting = true);
    final client = StremioAccountClient();
    var cancelled = false;
    var dialogOpen = false;
    Future<void>? dialogResult;
    try {
      final authorization = await client.createLinkAuthorization();
      if (!mounted || streaming.profileId != profile || !streaming.isReady) {
        return;
      }
      dialogResult = showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PendingAuthDialog(
          title: t.streaming.importFromStremio,
          body: t.streaming.stremioImportInstructions,
          url: authorization.link,
          qrData: authorization.qrData,
          displayUrl: Uri.parse(authorization.link).host,
          openLabel: t.streaming.stremioImportOpen,
          onCancel: () {
            cancelled = true;
            dialogOpen = false;
          },
          children: [
            const SizedBox(height: 10),
            Text(t.streaming.stremioImportCode, style: Theme.of(context).textTheme.labelMedium),
            _copyableAuthorizationCode(authorization.code, copyLabel: t.services.deviceCode.copyCode),
          ],
        ),
      );
      dialogOpen = true;
      final collection = await client.importAddonCollection(
        authorization.code,
        shouldCancel: () => cancelled || !mounted || streaming.profileId != profile,
      );
      if (cancelled || !mounted || streaming.profileId != profile || !streaming.isReady) {
        return;
      }
      if (dialogOpen) {
        dialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      await dialogResult;
      if (!mounted || streaming.profileId != profile || !streaming.isReady) {
        return;
      }

      final alreadyInstalled = streaming.addons.map((addon) => addon.manifestUrl).toSet();
      final candidates = collection.addons.where((addon) => !alreadyInstalled.contains(addon.manifestUrl)).toList();
      if (candidates.isEmpty) {
        showAppSnackBar(context, t.streaming.stremioImportEmpty);
        return;
      }
      final remainingSlots = 50 - streaming.addons.length;
      final selected = await showDialog<List<StremioAccountAddon>>(
        context: context,
        builder: (_) => _StremioAddonImportDialog(
          addons: candidates,
          ignoredCount: collection.ignoredCount,
          maxSelected: remainingSlots,
        ),
      );
      if (selected == null || selected.isEmpty || !mounted || streaming.profileId != profile || !streaming.isReady) {
        return;
      }

      var added = 0;
      var failed = 0;
      for (final addon in selected) {
        if (!mounted || streaming.profileId != profile || !streaming.isReady) {
          return;
        }
        try {
          final installed = await _installAddonFromAddress(addon.manifestUrl, allowHttp: false);
          if (installed == null) return;
          added++;
        } on Object {
          failed++;
        }
      }
      if (!mounted || streaming.profileId != profile) {
        return;
      }
      if (added == 0) {
        showAppSnackBar(context, t.streaming.stremioImportFailed);
      } else if (failed == 0) {
        showAppSnackBar(context, t.streaming.stremioImportAdded(count: added));
      } else {
        showAppSnackBar(context, t.streaming.stremioImportPartial(added: added, failed: failed));
      }
    } on StremioAccountException catch (error) {
      if (dialogOpen && mounted) {
        dialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (dialogResult != null) {
        await dialogResult;
      }
      if (mounted && !cancelled && streaming.profileId == profile) {
        showAppSnackBar(
          context,
          error.kind == StremioAccountFailure.timeout
              ? t.streaming.stremioImportTimedOut
              : t.streaming.stremioImportFailed,
        );
      }
    } on Object {
      if (dialogOpen && mounted) {
        dialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (dialogResult != null) {
        await dialogResult;
      }
      if (mounted && !cancelled && streaming.profileId == profile) {
        showAppSnackBar(context, t.streaming.stremioImportFailed);
      }
    } finally {
      client.close();
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  Future<void> _connectRealDebrid() async {
    if (_connecting) {
      return;
    }
    final streaming = context.read<RemoteStreamingProvider>();
    final profile = streaming.profileId;
    if (profile == null || !streaming.isReady) {
      return;
    }
    setState(() => _connecting = true);
    var cancelled = false;
    var dialogOpen = false;
    try {
      final code = await RealDebridClient.startDeviceAuthorization();
      if (!mounted) {
        return;
      }
      final dialogFuture = showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PendingAuthDialog(
          title: t.streaming.realDebrid,
          body: t.streaming.realDebridInstructions,
          url: code.verificationUrl.toString(),
          displayUrl: code.verificationUrl.host,
          openLabel: t.streaming.realDebridActivate,
          onCancel: () => cancelled = true,
          children: [
            const SizedBox(height: 10),
            Text(t.streaming.realDebridCode, style: Theme.of(context).textTheme.labelMedium),
            _copyableAuthorizationCode(code.userCode, copyLabel: t.services.deviceCode.copyCode),
          ],
        ),
      );
      dialogOpen = true;
      final account = await RealDebridClient.finishDeviceAuthorization(
        code,
        shouldCancel: () => cancelled || streaming.profileId != profile,
      );
      if (account != null && !cancelled && mounted && streaming.profileId == profile && streaming.isReady) {
        await streaming.saveAccount(account);
        if (mounted) {
          showAppSnackBar(context, t.streaming.realDebridConnected(username: account.displayName));
        }
      }
      if (dialogOpen && mounted && !cancelled) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      await dialogFuture;
    } on RealDebridException {
      if (dialogOpen && mounted && !cancelled) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (mounted && !cancelled) {
        showAppSnackBar(context, t.streaming.realDebridConnectFailed);
      }
    } on Object {
      if (dialogOpen && mounted && !cancelled) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (mounted && !cancelled) {
        showAppSnackBar(context, t.streaming.realDebridConnectFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  Future<void> _connectAllDebrid() async {
    if (_connecting) {
      return;
    }
    final streaming = context.read<RemoteStreamingProvider>();
    final profile = streaming.profileId;
    if (profile == null || !streaming.isReady) {
      return;
    }
    setState(() => _connecting = true);
    var cancelled = false;
    var dialogOpen = false;
    try {
      final code = await AllDebridClient.startDeviceAuthorization();
      if (!mounted) {
        return;
      }
      final dialogFuture = showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PendingAuthDialog(
          title: t.streaming.allDebrid,
          body: t.streaming.allDebridInstructions,
          url: code.userUrl.toString(),
          displayUrl: code.userUrl.host,
          openLabel: t.streaming.allDebridActivate,
          onCancel: () => cancelled = true,
          children: [
            const SizedBox(height: 10),
            Text(t.streaming.allDebridCode, style: Theme.of(context).textTheme.labelMedium),
            _copyableAuthorizationCode(code.pin, copyLabel: t.services.deviceCode.copyCode),
          ],
        ),
      );
      dialogOpen = true;
      final account = await AllDebridClient.finishDeviceAuthorization(
        code,
        shouldCancel: () => cancelled || streaming.profileId != profile,
      );
      if (account != null && !cancelled && mounted && streaming.profileId == profile && streaming.isReady) {
        await streaming.saveAccount(account);
        if (mounted) {
          showAppSnackBar(context, t.streaming.accountConnected(username: account.displayName));
        }
      }
      if (dialogOpen && mounted && !cancelled) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      await dialogFuture;
      if (account == null && mounted && !cancelled) {
        showAppSnackBar(context, t.streaming.allDebridConnectFailed);
      }
    } on RealDebridException {
      if (dialogOpen && mounted && !cancelled) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (mounted && !cancelled) {
        showAppSnackBar(context, t.streaming.allDebridConnectFailed);
      }
    } on Object {
      if (dialogOpen && mounted && !cancelled) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (mounted && !cancelled) {
        showAppSnackBar(context, t.streaming.allDebridConnectFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  Future<void> _connectTorBox() async {
    if (_connecting) return;
    final method = await showDialog<_TorBoxConnectionMethod>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.streaming.torbox),
        content: Text(t.streaming.torboxDescription),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.common.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(context, _TorBoxConnectionMethod.apiKey),
            child: Text(t.streaming.connectApiKey),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _TorBoxConnectionMethod.deviceCode),
            child: Text(t.streaming.connectAllDebrid),
          ),
        ],
      ),
    );
    if (!mounted || method == null) return;
    if (method == _TorBoxConnectionMethod.apiKey) {
      await _connectWithApiKey(RemoteStreamService.torbox, t.streaming.torbox);
      return;
    }
    await _connectTorBoxWithDeviceCode();
  }

  Future<void> _connectTorBoxWithDeviceCode() async {
    if (_connecting) return;
    final streaming = context.read<RemoteStreamingProvider>();
    final profile = streaming.profileId;
    if (profile == null || !streaming.isReady) return;
    setState(() => _connecting = true);
    var cancelled = false;
    var closingDialog = false;
    var dialogOpen = false;
    Future<void>? dialogFuture;
    try {
      final code = await TorBoxClient.startDeviceAuthorization();
      if (!mounted || streaming.profileId != profile || !streaming.isReady) return;
      dialogFuture = showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DeviceCodeDialog(
          code: code,
          serviceName: t.streaming.torbox,
          onCancel: () {
            if (!closingDialog) cancelled = true;
          },
        ),
      );
      dialogOpen = true;
      final account = await TorBoxClient.finishDeviceAuthorization(
        code,
        shouldCancel: () => cancelled || streaming.profileId != profile,
      );
      if (account != null && !cancelled && mounted && streaming.profileId == profile && streaming.isReady) {
        await streaming.saveAccount(account);
        if (mounted) {
          showAppSnackBar(context, t.streaming.accountConnected(username: account.displayName));
        }
      }
      if (dialogOpen && mounted && !cancelled) {
        closingDialog = true;
        Navigator.of(context, rootNavigator: true).pop();
        closingDialog = false;
      }
      await dialogFuture;
      if (account == null && mounted && !cancelled && streaming.profileId == profile) {
        showAppSnackBar(context, t.services.connectFailed(service: t.streaming.torbox));
      }
    } on Object {
      if (dialogOpen && mounted && !cancelled) {
        closingDialog = true;
        Navigator.of(context, rootNavigator: true).pop();
        closingDialog = false;
      }
      if (dialogFuture != null) await dialogFuture;
      if (mounted && !cancelled && streaming.profileId == profile) {
        showAppSnackBar(context, t.services.connectFailed(service: t.streaming.torbox));
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _connectWithApiKey(RemoteStreamService service, String label) async {
    if (_connecting) {
      return;
    }
    final key = await showDialog<String>(
      context: context,
      builder: (_) => _ApiKeyDialog(service: label),
    );
    if (key == null || !mounted) {
      return;
    }
    final streaming = context.read<RemoteStreamingProvider>();
    final profile = streaming.profileId;
    if (profile == null || !streaming.isReady) {
      return;
    }
    setState(() => _connecting = true);
    try {
      final account = switch (service) {
        RemoteStreamService.premiumize => await PremiumizeClient.connectWithApiKey(key),
        RemoteStreamService.torbox => await TorBoxClient.connectWithApiKey(key),
        _ => throw const RealDebridException(RealDebridFailure.unsupported),
      };
      if (mounted && streaming.profileId == profile && streaming.isReady) {
        await streaming.saveAccount(account);
        if (mounted) {
          showAppSnackBar(context, t.streaming.accountConnected(username: account.displayName));
        }
      }
    } on Object {
      if (mounted && streaming.profileId == profile) {
        showAppSnackBar(context, t.streaming.apiKeyConnectFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
      }
    }
  }

  Future<void> _disconnectAccount(RemoteStreamService service, String label) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.streaming.disconnectConfirm(service: label)),
        content: Text(t.streaming.disconnectBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.common.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.common.disconnect)),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await context.read<RemoteStreamingProvider>().removeAccount(service);
  }

  Future<void> _cancelPreparation(String id) async {
    try {
      await context.read<RemoteStreamingProvider>().cancelPreparation(id);
    } on Object {
      if (mounted) {
        showAppSnackBar(context, t.streaming.settingsLoadFailed);
      }
    }
  }

  Future<void> _retryPreparation(String id) async {
    try {
      await context.read<RemoteStreamingProvider>().retryPreparation(id);
    } on Object {
      if (mounted) {
        showAppSnackBar(context, t.streaming.settingsLoadFailed);
      }
    }
  }

  Future<void> _clearUnreadableSettings() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.streaming.clearUnreadableSettingsConfirm),
        content: Text(t.streaming.clearUnreadableSettingsBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.common.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.streaming.clearUnreadableSettings)),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await context.read<RemoteStreamingProvider>().clearUnreadableSettings();
    } on Object {
      if (mounted) {
        showAppSnackBar(context, t.streaming.clearUnreadableSettingsFailed);
      }
    }
  }

  Future<void> _browseCloud(RemoteStreamService service) async {
    final streaming = context.read<RemoteStreamingProvider>();
    final account = streaming.accountFor(service);
    final profileId = streaming.profileId;
    if (!streaming.isReady || account == null || profileId == null) {
      return;
    }
    final settingsRoute = ModalRoute.of(context);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RemoteCloudFilesScreen(
          service: service,
          onManageConnections: () async {
            if (!mounted || settingsRoute == null) {
              return;
            }
            Navigator.of(context).popUntil((route) => identical(route, settingsRoute));
          },
          expectedAccountId: account.id,
          expectedProfileId: profileId,
        ),
      ),
    );
  }

  Future<void> _setCloudMetadata(SourceController sources, String profile, bool enabled) async {
    if (_cloudMetadataSaving) {
      return;
    }
    setState(() => _cloudMetadataSaving = true);
    try {
      await sources.setRemoteCloudMetadataEnabled(enabled);
      if (!mounted || sources.profileId != profile) {
        return;
      }
      setState(() => _cloudMetadataFuture = Future.value(enabled));
    } on Object {
      if (mounted) {
        showAppSnackBar(context, t.streaming.settingsLoadFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _cloudMetadataSaving = false);
      }
    }
  }

  Widget _providerTile({
    required RemoteStreamService service,
    required RemoteStreamAccount? account,
    required bool canConnect,
    required Future<void> Function() onConnect,
    required Future<void> Function() onBrowse,
  }) {
    final label = service.displayName;
    final description = service.description;
    return FocusableListTile(
      leading: ConnectorEmblem(service.artwork),
      title: Text(label),
      subtitle: Text(account == null ? description : t.streaming.accountConnected(username: account.displayName)),
      trailing: account == null
          ? _connecting
                ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : TextButton.icon(
                    onPressed: canConnect ? onConnect : null,
                    icon: ConnectorEmblem(service.artwork, size: 24),
                    label: Text(
                      service == RemoteStreamService.realDebrid
                          ? t.streaming.connectRealDebrid
                          : service == RemoteStreamService.allDebrid || service == RemoteStreamService.torbox
                          ? t.streaming.connectAllDebrid
                          : t.streaming.connectApiKey,
                    ),
                  )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(onPressed: canConnect ? onBrowse : null, child: Text(t.streaming.browseCloud)),
                IconButton(
                  tooltip: t.common.disconnect,
                  onPressed: () => _disconnectAccount(service, label),
                  icon: const AppIcon(Symbols.link_off_rounded),
                ),
              ],
            ),
      onTap: account == null ? (canConnect ? onConnect : null) : (canConnect ? onBrowse : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sourceController = context.watch<SourceController>();
    final currentProfile = sourceController.profileId;
    if (currentProfile != _cloudMetadataProfile || !identical(_cloudMetadataController, sourceController)) {
      _cloudMetadataProfile = currentProfile;
      _cloudMetadataController = sourceController;
      _cloudMetadataFuture = currentProfile == null
          ? Future.value(false)
          : sourceController.remoteCloudMetadataEnabled();
    }
    return Consumer<RemoteStreamingProvider>(
      builder: (context, streaming, _) {
        final service = widget.service;
        final overview = service == null && !widget.addonsOnly;
        final pendingPreparations = streaming.preparationJobs
            .where(
              (job) => job.state == RemotePreparationState.preparing || job.state == RemotePreparationState.interrupted,
            )
            .toList(growable: false);
        return FocusedScrollScaffold(
          title: Text(service?.displayName ?? (widget.addonsOnly ? t.streaming.addons : t.streaming.title)),
          slivers: [
            SliverList(
              delegate: SliverChildListDelegate([
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: SettingsHelpHint(
                    text:
                        service?.description ??
                        (widget.addonsOnly ? t.streaming.addonsDescription : t.streaming.subtitle),
                  ),
                ),
                if (streaming.loadFailed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          streaming.settingsUnreadable
                              ? t.streaming.settingsUnreadable
                              : t.streaming.settingsLoadFailed,
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          alignment: WrapAlignment.end,
                          children: [
                            if (streaming.settingsUnreadable)
                              TextButton(
                                onPressed: _clearUnreadableSettings,
                                child: Text(t.streaming.clearUnreadableSettings),
                              ),
                            TextButton(
                              onPressed: streaming.retrySettingsLoad,
                              child: Text(t.streaming.retrySettingsLoad),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (service == null)
                  SettingsGroup(
                    title: t.streaming.addons,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: Text(t.streaming.addonsDescription, style: Theme.of(context).textTheme.bodySmall),
                      ),
                      if (streaming.loading)
                        const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (streaming.addons.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          child: Text(t.streaming.addonEmpty, style: Theme.of(context).textTheme.bodyMedium),
                        )
                      else
                        ...streaming.addons.asMap().entries.map((entry) {
                          final addon = entry.value;
                          final busy = _configuringAddonIds.contains(addon.id) || _checkingAddonIds.contains(addon.id);
                          return FocusableListTile(
                            leading: const AppIcon(Symbols.extension_rounded),
                            title: Text(addon.name),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(addon.enabled ? t.streaming.addonInstalled : t.streaming.addonToggle),
                                if (addon.updateAvailable)
                                  Text(
                                    t.update.available,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.primary),
                                  )
                                else if (addon.manifestCheckFailed)
                                  Text(
                                    t.update.checkFailed,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
                                  ),
                              ],
                            ),
                            onTap: () => unawaited(streaming.setAddonEnabled(addon.id, !addon.enabled)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Switch.adaptive(
                                  value: addon.enabled,
                                  onChanged: (value) => unawaited(streaming.setAddonEnabled(addon.id, value)),
                                ),
                                if (busy)
                                  const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  )
                                else
                                  PopupMenuButton<_AddonMenuAction>(
                                    icon: const AppIcon(Symbols.more_vert_rounded),
                                    itemBuilder: (context) => [
                                      if (addon.configurationSchema.isNotEmpty && addon.configurationBaseUrl != null)
                                        PopupMenuItem(value: _AddonMenuAction.configure, child: Text(t.common.edit)),
                                      PopupMenuItem(
                                        value: _AddonMenuAction.checkForUpdates,
                                        child: Text(
                                          addon.updateAvailable ? t.update.available : t.settings.checkForUpdates,
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: _AddonMenuAction.moveUp,
                                        enabled: entry.key > 0,
                                        child: Text(t.fileSources.moveUp),
                                      ),
                                      PopupMenuItem(
                                        value: _AddonMenuAction.moveDown,
                                        enabled: entry.key < streaming.addons.length - 1,
                                        child: Text(t.fileSources.moveDown),
                                      ),
                                      PopupMenuItem(value: _AddonMenuAction.remove, child: Text(t.common.delete)),
                                    ],
                                    onSelected: (action) {
                                      switch (action) {
                                        case _AddonMenuAction.configure:
                                          unawaited(_configureAddon(addon));
                                        case _AddonMenuAction.checkForUpdates:
                                          unawaited(_checkAddonUpdate(addon));
                                        case _AddonMenuAction.moveUp:
                                          unawaited(streaming.moveAddon(addon.id, entry.key - 1));
                                        case _AddonMenuAction.moveDown:
                                          unawaited(streaming.moveAddon(addon.id, entry.key + 1));
                                        case _AddonMenuAction.remove:
                                          unawaited(() async {
                                            await streaming.removeAddon(addon.id);
                                            if (context.mounted) {
                                              showAppSnackBar(context, t.streaming.addonRemoved);
                                            }
                                          }());
                                      }
                                    },
                                  ),
                              ],
                            ),
                          );
                        }),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: FilledButton.tonalIcon(
                          onPressed: streaming.isReady && !_connecting ? _importFromStremio : null,
                          icon: _connecting
                              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const ConnectorEmblem(ConnectorArtwork.stremio, size: 26),
                          label: Text(t.streaming.importFromStremio),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: TextButton.icon(
                          onPressed: streaming.isReady && !_connecting ? _addAddon : null,
                          icon: const AppIcon(Symbols.add_rounded),
                          label: Text(t.streaming.addByManifestUrl),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Text(t.streaming.addonPrivacy, style: Theme.of(context).textTheme.bodySmall),
                      ),
                    ],
                  ),
                if (!widget.addonsOnly)
                  SettingsGroup(
                    title: overview ? t.streaming.providers : null,
                    children: [
                      if (overview && streaming.accounts.isNotEmpty && currentProfile != null)
                        FutureBuilder<bool>(
                          future: _cloudMetadataFuture,
                          builder: (context, snapshot) => FocusableSwitchListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                            title: Text(t.sourceSetup.automaticMetadata),
                            subtitle: Text(t.sourceSetup.metadataPrivacy),
                            value: snapshot.data ?? false,
                            onChanged: !snapshot.hasData || _cloudMetadataSaving
                                ? null
                                : (enabled) => unawaited(_setCloudMetadata(sourceController, currentProfile, enabled)),
                          ),
                        ),
                      if (overview && streaming.nativePeerAvailable)
                        FocusableSwitchListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                          title: Text(t.streaming.nativePeerTitle),
                          subtitle: Text(t.streaming.nativePeerHelp),
                          value: streaming.nativePeerEnabled,
                          onChanged: streaming.isReady
                              ? (value) async {
                                  try {
                                    await streaming.setNativePeerEnabled(value);
                                  } on Object {
                                    if (context.mounted) {
                                      showAppSnackBar(context, t.streaming.streamPrepareFailed);
                                    }
                                  }
                                }
                              : null,
                        ),
                      if (overview && streaming.nativePeerAvailable && streaming.nativePeerEnabled)
                        FocusableListTile(
                          leading: const AppIcon(Symbols.storage_rounded),
                          title: Text('${t.streaming.nativePeerTitle}: ${t.fileSources.offlineQuota}'),
                          subtitle: Text(ByteFormatter.formatBytes(streaming.nativeCacheQuotaBytes)),
                          onTap: !streaming.isReady
                              ? null
                              : () async {
                                  final bytes = await showDialog<int>(
                                    context: context,
                                    builder: (context) => SimpleDialog(
                                      title: Text(t.fileSources.offlineQuota),
                                      children: [
                                        for (final gib in [4, 16, 64, 128, 256])
                                          SimpleDialogOption(
                                            onPressed: () => Navigator.pop(context, gib * 1024 * 1024 * 1024),
                                            child: Text(ByteFormatter.formatBytes(gib * 1024 * 1024 * 1024)),
                                          ),
                                      ],
                                    ),
                                  );
                                  if (bytes == null || !context.mounted) {
                                    return;
                                  }
                                  try {
                                    await streaming.setNativeCacheQuotaBytes(bytes);
                                  } on Object {
                                    if (context.mounted) {
                                      showAppSnackBar(context, t.streaming.streamPrepareFailed);
                                    }
                                  }
                                },
                        ),
                      for (final provider in RemoteStreamService.values)
                        if (service == null || provider == service)
                          _providerTile(
                            service: provider,
                            account: streaming.accountFor(provider),
                            canConnect: streaming.isReady,
                            onConnect: switch (provider) {
                              RemoteStreamService.realDebrid => _connectRealDebrid,
                              RemoteStreamService.allDebrid => _connectAllDebrid,
                              RemoteStreamService.premiumize => () => _connectWithApiKey(
                                provider,
                                provider.displayName,
                              ),
                              RemoteStreamService.torbox => _connectTorBox,
                              _ => throw UnsupportedError('Unknown remote stream provider'),
                            },
                            onBrowse: () => _browseCloud(provider),
                          ),
                    ],
                  ),
                if (overview && pendingPreparations.isNotEmpty)
                  SettingsGroup(
                    title: t.streaming.preparationQueue,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          streaming.scheduledPreparationAvailable == true
                              ? t.streaming.preparationBackground
                              : t.streaming.preparationForeground,
                        ),
                      ),
                      for (final job in pendingPreparations)
                        FocusableListTile(
                          leading: job.state == RemotePreparationState.preparing
                              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const AppIcon(Symbols.error_outline_rounded),
                          title: Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${job.service.displayName} · ${job.state == RemotePreparationState.preparing ? t.streaming.streamPrepare : t.streaming.streamPrepareFailed}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (job.state == RemotePreparationState.interrupted &&
                                  (job.providerJobId != null || job.canReplayStatelessly))
                                IconButton(
                                  tooltip: t.common.retry,
                                  onPressed: streaming.isReady && !streaming.isPreparationRecoveryScheduled(job.id)
                                      ? () => unawaited(_retryPreparation(job.id))
                                      : null,
                                  icon: const AppIcon(Symbols.refresh_rounded),
                                ),
                              IconButton(
                                tooltip: t.common.cancel,
                                onPressed: streaming.isReady ? () => unawaited(_cancelPreparation(job.id)) : null,
                                icon: const AppIcon(Symbols.cancel_rounded),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 24),
              ]),
            ),
          ],
        );
      },
    );
  }
}

extension RemoteStreamPresentation on RemoteStreamService {
  ConnectorArtwork get artwork => switch (this) {
    RemoteStreamService.realDebrid => ConnectorArtwork.realDebrid,
    RemoteStreamService.allDebrid => ConnectorArtwork.allDebrid,
    RemoteStreamService.premiumize => ConnectorArtwork.premiumize,
    RemoteStreamService.torbox => ConnectorArtwork.torbox,
    _ => ConnectorArtwork.realDebrid,
  };

  String get displayName => switch (this) {
    RemoteStreamService.realDebrid => t.streaming.realDebrid,
    RemoteStreamService.allDebrid => t.streaming.allDebrid,
    RemoteStreamService.premiumize => t.streaming.premiumize,
    RemoteStreamService.torbox => t.streaming.torbox,
    _ => name,
  };

  String get description => switch (this) {
    RemoteStreamService.realDebrid => t.streaming.realDebridDescription,
    RemoteStreamService.allDebrid => t.streaming.allDebridDescription,
    RemoteStreamService.premiumize => t.streaming.premiumizeDescription,
    RemoteStreamService.torbox => t.streaming.torboxDescription,
    _ => '',
  };

  String get brandId => switch (this) {
    RemoteStreamService.realDebrid => 'real-debrid',
    RemoteStreamService.allDebrid => 'all-debrid',
    RemoteStreamService.premiumize => 'premiumize',
    RemoteStreamService.torbox => 'torbox',
    _ => name,
  };
}

class _ApiKeyDialog extends StatefulWidget {
  const _ApiKeyDialog({required this.service});
  final String service;

  @override
  State<_ApiKeyDialog> createState() => _ApiKeyDialogState();
}

class _ApiKeyDialogState extends State<_ApiKeyDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t.streaming.apiKeyTitle(service: widget.service)),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.streaming.apiKeyHint(service: widget.service)),
          const SizedBox(height: 16),
          FocusableTextField(
            controller: _controller,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: t.streaming.apiKey),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(t.common.cancel)),
      FilledButton(
        onPressed: _controller.text.trim().isEmpty ? null : () => Navigator.pop(context, _controller.text.trim()),
        child: Text(t.common.connect),
      ),
    ],
  );
}

class _AddAddonDialog extends StatefulWidget {
  const _AddAddonDialog();

  @override
  State<_AddAddonDialog> createState() => _AddAddonDialogState();
}

class _AddAddonDialogState extends State<_AddAddonDialog> {
  final _address = TextEditingController();
  bool _allowHttp = false;
  bool _valid = false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t.streaming.addAddon),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.streaming.manifestUrlHint),
            const SizedBox(height: 16),
            FocusableTextField(
              controller: _address,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: t.streaming.manifestUrl),
              onChanged: (value) => setState(() => _valid = value.trim().isNotEmpty),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _allowHttp,
              onChanged: (value) => setState(() => _allowHttp = value),
              title: Text(t.streaming.allowHttp),
              subtitle: Text(t.streaming.allowHttpDescription),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(t.common.cancel)),
      FilledButton(
        onPressed: _valid ? () => Navigator.pop(context, (address: _address.text.trim(), allowHttp: _allowHttp)) : null,
        child: Text(t.streaming.installAddon),
      ),
    ],
  );
}

class _StremioAddonConfigurationDialog extends StatefulWidget {
  const _StremioAddonConfigurationDialog({
    required this.title,
    required this.fields,
    required this.initialValues,
    this.useCheckboxDefaults = true,
  });

  final String title;
  final List<StremioAddonConfigurationField> fields;
  final Map<String, String> initialValues;
  final bool useCheckboxDefaults;

  @override
  State<_StremioAddonConfigurationDialog> createState() => _StremioAddonConfigurationDialogState();
}

class _StremioAddonConfigurationDialogState extends State<_StremioAddonConfigurationDialog> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _textValues = {};
  final Map<String, bool> _checkboxValues = {};
  final Map<String, String?> _selectValues = {};

  @override
  void initState() {
    super.initState();
    for (final field in widget.fields) {
      final initial = widget.initialValues[field.key];
      switch (field.type) {
        case 'text':
        case 'number':
        case 'password':
          _textValues[field.key] = TextEditingController(text: initial ?? field.defaultValue ?? '');
          break;
        case 'checkbox':
          _checkboxValues[field.key] =
              initial == 'on' || (initial == null && widget.useCheckboxDefaults && field.defaultValue == 'checked');
          break;
        case 'select':
          _selectValues[field.key] = field.options.contains(initial)
              ? initial
              : field.options.contains(field.defaultValue)
              ? field.defaultValue
              : field.options.firstOrNull;
          break;
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _textValues.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validate(StremioAddonConfigurationField field, String? value) {
    if (field.isRequired && (value == null || value.trim().isEmpty)) return t.addServer.required;
    if (field.type == 'number' && value != null && value.trim().isNotEmpty) {
      final number = num.tryParse(value);
      if (number == null || !number.isFinite) return t.common.error;
    }
    return null;
  }

  Widget _field(StremioAddonConfigurationField field) {
    switch (field.type) {
      case 'text':
      case 'number':
      case 'password':
        final controller = _textValues[field.key]!;
        return FormField<String>(
          key: ValueKey(field.key),
          initialValue: controller.text,
          validator: (value) => _validate(field, value),
          builder: (state) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FocusableTextField(
                controller: controller,
                keyboardType: field.type == 'number'
                    ? const TextInputType.numberWithOptions(decimal: true, signed: true)
                    : TextInputType.text,
                obscureText: field.type == 'password',
                maxLength: 4096,
                textDirection: TextDirection.ltr,
                autocorrect: false,
                enableSuggestions: field.type != 'password',
                decoration: InputDecoration(
                  labelText: field.title,
                  suffixText: field.isRequired ? t.addServer.required : null,
                ),
                onChanged: state.didChange,
              ),
              if (state.errorText case final error?)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12, top: 4),
                  child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
          ),
        );
      case 'checkbox':
        return SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: _checkboxValues[field.key] ?? false,
          onChanged: (value) => setState(() => _checkboxValues[field.key] = value),
          title: Text(field.title),
        );
      case 'select':
        final selected = _selectValues[field.key];
        return DropdownButtonFormField<String>(
          initialValue: selected,
          decoration: InputDecoration(labelText: field.title),
          items: [for (final value in field.options) DropdownMenuItem(value: value, child: Text(value))],
          onChanged: (value) => setState(() => _selectValues[field.key] = value),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Map<String, String> _values() {
    final result = <String, String>{};
    for (final field in widget.fields) {
      switch (field.type) {
        case 'text':
        case 'number':
        case 'password':
          final value = _textValues[field.key]!.text;
          if (value.isNotEmpty) result[field.key] = value;
          break;
        case 'checkbox':
          result[field.key] = _checkboxValues[field.key] == true ? 'on' : 'off';
          break;
        case 'select':
          final value = _selectValues[field.key];
          if (value != null) result[field.key] = value;
          break;
      }
    }
    return Map.unmodifiable(result);
  }

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height * 0.58).clamp(180.0, 480.0).toDouble();
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 520,
        height: height,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final field in widget.fields) ...[_field(field), const SizedBox(height: 12)],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.common.cancel)),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            Navigator.pop(context, _values());
          },
          child: Text(t.common.save),
        ),
      ],
    );
  }
}

class _StremioAddonImportDialog extends StatefulWidget {
  const _StremioAddonImportDialog({required this.addons, required this.ignoredCount, required this.maxSelected});

  final List<StremioAccountAddon> addons;
  final int ignoredCount;
  final int maxSelected;

  @override
  State<_StremioAddonImportDialog> createState() => _StremioAddonImportDialogState();
}

class _StremioAddonImportDialogState extends State<_StremioAddonImportDialog> {
  late final Set<String> _selected = widget.addons.take(widget.maxSelected).map((addon) => addon.manifestUrl).toSet();

  void _toggle(StremioAccountAddon addon) {
    setState(() {
      if (!_selected.remove(addon.manifestUrl) && _selected.length < widget.maxSelected) {
        _selected.add(addon.manifestUrl);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height * 0.52).clamp(220.0, 480.0).toDouble();
    final canImport = _selected.isNotEmpty;
    return AlertDialog(
      title: Text(t.streaming.stremioImportPreviewTitle),
      content: SizedBox(
        width: 520,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.streaming.stremioImportPreviewBody),
            if (widget.ignoredCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                t.streaming.stremioImportIgnored(count: widget.ignoredCount),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (widget.maxSelected == 0) ...[
              const SizedBox(height: 8),
              Text(t.streaming.stremioImportLimitReached, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: widget.addons.length,
                itemBuilder: (context, index) {
                  final addon = widget.addons[index];
                  final selected = _selected.contains(addon.manifestUrl);
                  final canSelect = selected || _selected.length < widget.maxSelected;
                  final capabilities = [
                    if (addon.supportsCatalogs) t.streaming.stremioCatalogs,
                    if (addon.supportsStreams) t.streaming.stremioStreams,
                  ].join(' · ');
                  return FocusableListTile(
                    leading: Checkbox.adaptive(value: selected, onChanged: canSelect ? (_) => _toggle(addon) : null),
                    title: Text(addon.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${addon.host} · $capabilities',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                    ),
                    onTap: canSelect ? () => _toggle(addon) : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.common.cancel)),
        FilledButton(
          onPressed: canImport
              ? () => Navigator.pop(
                  context,
                  widget.addons.where((addon) => _selected.contains(addon.manifestUrl)).toList(growable: false),
                )
              : null,
          child: Text(t.streaming.stremioImportAddSelected(count: _selected.length)),
        ),
      ],
    );
  }
}
