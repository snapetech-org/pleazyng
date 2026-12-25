import 'dart:async';
import 'dart:convert';
import 'package:path/path.dart' as p;
import '../../sources/source_picked_file.dart';
import '../../sources/local_file_relink.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../focus/focusable_button.dart';
import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../../i18n/presentation_formats.dart';
import '../../navigation/ui_hooks.dart';
import '../../providers/trackers_provider.dart';
import '../../sources/dlna_discovery.dart';
import '../../sources/adapters/s3_source.dart';
import '../../sources/kavita_opds.dart';
import '../../sources/podcast_opml.dart';
import '../../sources/publication_shelf.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../sources/source_oauth.dart';
import '../../utils/dialogs.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/provider_mark.dart';
import '../settings/trakt_settings_screen.dart';
import 'source_widgets.dart';
import 'source_navigation.dart';
import '../../utils/snackbar_helper.dart';

/// Puts the line breaks back into a PEM key or certificate that went through a one-line text field. Text that still
/// has line breaks, or is no PEM, comes back as it was.
String restorePemLines(String text) {
  final value = text.trim();
  if (value.contains('\n')) return text;
  final blocks = RegExp(r'(-----BEGIN [A-Z0-9 ]+-----)(.*?)(-----END [A-Z0-9 ]+-----)').allMatches(value).toList();
  // An old encrypted key has header lines ("Proc-Type: …") that cannot be told apart from the data any more.
  if (blocks.isEmpty || blocks.any((block) => block[2]!.contains(':'))) return text;
  return [
    for (final block in blocks) ...[
      block[1]!,
      for (final line in RegExp('.{1,64}').allMatches(block[2]!.replaceAll(RegExp(r'\s'), ''))) line[0]!,
      block[3]!,
    ],
  ].join('\n');
}

class AddSourceScreen extends StatefulWidget {
  const AddSourceScreen({super.key, this.existing, this.initialKind, this.initialEndpoint, this.initialShelf});
  final FileSource? existing;
  final FileSourceKind? initialKind;
  final PublicationShelf? initialShelf;
  final String? initialEndpoint;
  @override
  State<AddSourceScreen> createState() => _AddSourceScreenState();
}

class _AddSourceScreenState extends State<AddSourceScreen> {
  static const _projectGutenbergOpdsEndpoint = 'https://www.gutenberg.org/ebooks/search.opds/';

  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  FileSourceKind _kind = FileSourceKind.webdav;
  bool _busy = false, _loadingPodcastFeed = false, _allowHttp = false, _encryptSmb = false, _onlineMetadata = false;
  bool _discoveringDlna = false;
  bool _nfsRpcTls = false;
  bool _nfsTlsIdentitySelected = false;
  bool _clearNfsTlsIdentity = false;
  bool _nfsTlsIdentitySaved = false;
  String? _nfsServerCertificateFileName;
  String? _nfsClientIdentityFileName;
  Set<PublicationShelf> _shelves = defaultPublicationShelves(FileSourceKind.webdav);
  Object? _error;
  SourceController? _connecting;
  TextEditingController field(String key) => _fields.putIfAbsent(key, TextEditingController.new);
  bool get oauth => const {FileSourceKind.googleDrive, FileSourceKind.oneDrive, FileSourceKind.dropbox}.contains(_kind);
  bool get _nativeGoogle => _kind == FileSourceKind.googleDrive && SourceOAuthService.usesNativeGoogle;
  bool get _oauthClientMissing => oauth && !_nativeGoogle && SourceOAuthConfig.defaultClientId(_kind).isEmpty;
  String? get _oauthBlocked {
    if (!oauth) return null;
    if (!SourceOAuthService.supportsSignIn) return t.fileSources.errorUnsupported;
    if (_nativeGoogle && !SourceOAuthService.nativeGoogleConfigured) return t.sourceSetup.cloudMobileBuildRequired;
    return null;
  }

  List<FileSourceKind> get _kinds => {
    ...suggestedPublicationSources(widget.initialShelf),
    for (final kind in FileSourceKind.values)
      if (kind != FileSourceKind.remoteCloud && (kind != FileSourceKind.local || PlatformDetector.isDesktopOS())) kind,
  }.toList();

  void _chooseKind(FileSourceKind kind) {
    _kind = kind;
    _shelves = kind == FileSourceKind.komga ? {PublicationShelf.comics} : defaultPublicationShelves(kind);
    if (widget.initialShelf case final shelf?) _shelves.add(shelf);
    if (kind == FileSourceKind.dlna) _allowHttp = true;
  }

  String? _fileRelinks;

  Future<void> _locateMovedFolder() async {
    final source = widget.existing!;
    final controller = context.read<SourceController>();
    final epoch = controller.generation;
    try {
      final entries = await controller.repository.entries(source.profileId, source: source.id);
      final previous = LocalFileRelink.decode(_fileRelinks ?? source.options['fileRelinks']);
      final mounts = LocalFileRelink.mounts(previous);
      String folderLabel(String folder) {
        final mount = mounts[p.split(folder).firstOrNull];
        return mount == null ? folder : LocalFileRelink.physicalPath(source.root, folder, mount);
      }

      final folders = <String>{'.'};
      for (final entry in entries.where((e) => e.files.isNotEmpty)) {
        var folder = entry.parentId ?? p.dirname(entry.id);
        while (folder != '.' && folder.isNotEmpty && p.dirname(folder) != folder) {
          folders.add(folder);
          folder = p.dirname(folder);
        }
      }
      if (!mounted || !controller.current(epoch)) return;
      final old = await showScopedDialog<String>(
        context: context,
        tvShell: true,
        builder: (dialog) => SimpleDialog(
          title: Text(t.viewing.locateMovedFolder),
          children: [
            for (final f in folders.toList()..sort())
              SimpleDialogOption(child: Text(folderLabel(f)), onPressed: () => Navigator.pop(dialog, f)),
          ],
        ),
      );
      if (old == null) return;
      final path = await FilePicker.getDirectoryPath();
      if (path == null) return;
      final preview = await LocalFileRelink.preview(
        root: field('root').text,
        previous: previous,
        oldFolder: old,
        newFolder: path,
        entries: entries,
        offlineCopy: (file) => controller.downloads.local(source.profileId, source.id, file),
      );
      if (!mounted || !controller.current(epoch)) return;
      final chosen = preview.where((r) => r.verified).toSet();
      final accepted = await showScopedDialog<bool>(
        context: context,
        tvShell: true,
        builder: (dialog) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(t.viewing.locateMovedFolder),
            content: SizedBox(
              width: 520,
              height: 320,
              child: preview.isEmpty
                  ? Text(t.viewing.relinkNone)
                  : ListView.builder(
                      itemCount: preview.length,
                      itemBuilder: (_, i) {
                        final r = preview[i];
                        return CheckboxListTile(
                          value: chosen.contains(r),
                          title: Text(
                            r.mountRoot == null
                                ? r.path
                                : LocalFileRelink.physicalPath(source.root, r.path, r.mountRoot),
                          ),
                          subtitle: Text(r.verified ? r.id : '${t.viewing.relinkAmbiguous} · ${r.id}'),
                          onChanged: (v) => update(() {
                            if (v == true) {
                              chosen.add(r);
                            } else {
                              chosen.remove(r);
                            }
                          }),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(t.common.cancel)),
              FilledButton(
                onPressed: chosen.isEmpty ? null : () => Navigator.pop(dialog, true),
                child: Text(t.viewing.relinkMatched(count: chosen.length)),
              ),
            ],
          ),
        ),
      );
      if (accepted != true || !mounted || !controller.current(epoch)) return;
      final all = {for (final r in LocalFileRelink.decode(_fileRelinks ?? source.options['fileRelinks'])) r.id: r};
      for (final r in chosen) {
        all.removeWhere((_, old) => old.path == r.path);
        all[r.id] = r;
      }
      setState(() {
        _fileRelinks = jsonEncode(all.values.map((r) => r.toJson()).toList());
        if (old == '.' && path != source.root && !p.isWithin(source.root, path)) field('root').text = path;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void initState() {
    super.initState();
    final old = widget.existing;
    if (old == null && (widget.initialKind != null || widget.initialShelf != null)) {
      _chooseKind(widget.initialKind ?? _kinds.first);
      field('endpoint').text = widget.initialEndpoint ?? '';
    }
    if (old != null) {
      _kind = old.kind;
      field('name').text = old.name;
      field('endpoint').text = old.endpoint;
      field('root').text = old.root;
      field('clientId').text = old.options['clientId'] ?? '';
      field('mountPort').text = old.options['mountPort'] ?? '';
      field('uid').text = old.options['uid'] ?? '';
      field('gid').text = old.options['gid'] ?? '';
      field('readAhead').text = old.options['readAhead'] ?? '3';
      _allowHttp = old.options['allowHttp'] == 'true';
      _encryptSmb = old.options['encryptSmb'] == 'true';
      _onlineMetadata = old.options['onlineMetadata'] == 'true';
      _nfsRpcTls = old.options['rpcTls'] == 'required';
      field('rpcTlsServerCertificatePem').text = old.options['rpcTlsServerCertificatePem'] ?? '';
      if (old.kind == FileSourceKind.nfs) {
        if (field('rpcTlsServerCertificatePem').text.isNotEmpty) {
          _nfsServerCertificateFileName = t.sourceSetup.savedCertificate;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadSavedNfsTlsIdentity(old));
      }
      final defaultShelves = defaultPublicationShelves(old.kind).map((shelf) => shelf.name).join(',');
      _shelves = PublicationShelf.values
          .where((shelf) => (old.options['shelves'] ?? defaultShelves).split(',').contains(shelf.name))
          .toSet();
      field('syncRoot').text = old.options['syncRoot'] ?? '';
      field('syncLibrary').text = old.options['syncLibrary'] ?? '';
      field('region').text = old.options['region'] ?? '';
      if (old.kind == FileSourceKind.podcastRss) {
        _loadingPodcastFeed = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadSavedPodcastFeed(old));
      }
    }
  }

  Future<void> _loadSavedPodcastFeed(FileSource source) async {
    try {
      final controller = context.read<SourceController>();
      await controller.ready;
      final saved = await controller.repository.credentials(source);
      if (mounted && saved['feedUrl']?.isNotEmpty == true) field('endpoint').text = saved['feedUrl']!;
    } on Object {
      // Keep the source editable if its encrypted feed URL cannot be read.
    } finally {
      if (mounted) setState(() => _loadingPodcastFeed = false);
    }
  }

  Future<void> _loadSavedNfsTlsIdentity(FileSource source) async {
    try {
      final controller = context.read<SourceController>();
      await controller.ready;
      final credentials = await controller.repository.credentials(source);
      if (mounted) {
        setState(() => _nfsTlsIdentitySaved = credentials['nfsTlsClientIdentity']?.isNotEmpty == true);
      }
    } on Object {
      // Credential state is optional UI context; the saved source still works.
    }
  }

  @override
  void dispose() {
    if (_busy) _connecting?.oauth.cancel();
    for (final f in _fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Widget input(
    String key,
    String label, {
    bool secret = false,
    bool required = false,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    FormFieldValidator<String>? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: FocusableTextFormField(
      key: ValueKey('${_kind.name}:$key'),
      controller: field(key),
      obscureText: secret,
      textDirection: key == 'name' ? null : TextDirection.ltr,
      maxLines: maxLines,
      keyboardType: keyboardType,
      textInputAction: PlatformDetector.isTV() && Theme.of(context).platform == TargetPlatform.android && maxLines == 1
          ? TextInputAction.next
          : null,
      tvTextInputAutoOpenBehavior: PlatformDetector.isTV() && Theme.of(context).platform == TargetPlatform.android
          ? TvTextInputAutoOpenBehavior.never
          : TvTextInputAutoOpenBehavior.automatic,
      textCapitalization: textCapitalization,
      autocorrect: false,
      enableSuggestions: !secret,
      decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 6, errorMaxLines: 4),
      validator:
          validator ??
          (required
              ? (value) => value?.trim().isNotEmpty == true ? null : t.sourceSetup.fieldRequired(label: label)
              : null),
    ),
  );

  String? _validateSmbEndpoint(String? value) {
    try {
      validateSmbSourceEndpoint(value?.trim() ?? '');
      return null;
    } on SourceException {
      return t.fileSources.smbEndpointInvalid;
    }
  }

  String? _validateNfsEndpoint(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (uri == null ||
        uri.scheme != 'nfs' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.hasPort && (uri.port < 1 || uri.port > 65535) ||
        uri.pathSegments.any((part) => part == '.' || part == '..' || part.contains(String.fromCharCode(0)))) {
      return t.sourceSetup.nfsEndpointInvalid;
    }
    return null;
  }

  String? _validateNfsInteger(String? value, {required int min, required int max, required String label}) {
    if (value?.trim().isEmpty != false) return null;
    final parsed = parseLocalizedInteger(value!);
    if (parsed == null || parsed < min || parsed > max) {
      return t.sourceSetup.integerRange(
        label: label,
        min: formatDecimal(min, maximumDecimals: 0),
        max: formatDecimal(max, maximumDecimals: 0),
      );
    }
    return null;
  }

  String? _validatePodcastFeedUrl(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (!PodcastSubscription.acceptsUrl(uri, allowHttp: _allowHttp)) {
      return t.fileSources.errorInvalidData;
    }
    return null;
  }

  String? _validateOpenSubsonicEndpoint(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && _allowHttp)) ||
        uri.toString().length > 2048 ||
        uri.pathSegments.any((part) => part == '.' || part == '..')) {
      return t.fileSources.errorInvalidData;
    }
    return null;
  }

  String? _validateOpdsEndpoint(String? value) {
    final uri = Uri.tryParse(value?.trim() ?? '');
    if (uri == null || uri.host.isEmpty || uri.toString().length > 8192) return t.fileSources.errorInvalidData;
    try {
      final source = secureKavitaOpdsEndpoint(uri, authKey: field('kavitaAuthKey').text);
      validatePublicSourceUri(source.endpoint, allowHttp: _allowHttp);
      return null;
    } on SourceException {
      return t.fileSources.errorInvalidData;
    }
  }

  String? _validateOpenSubsonicCredentials(String? _) {
    if (widget.existing?.kind == FileSourceKind.openSubsonic ||
        field('apiKey').text.trim().isNotEmpty ||
        (field('username').text.trim().isNotEmpty && field('password').text.isNotEmpty)) {
      return null;
    }
    return t.fileSources.errorAuthentication;
  }

  String? _validateAudiobookshelfCredentials(String? _) {
    if (widget.existing?.kind == FileSourceKind.audiobookshelf ||
        field('token').text.trim().isNotEmpty ||
        (field('username').text.trim().isNotEmpty && field('password').text.isNotEmpty)) {
      return null;
    }
    return t.fileSources.errorAuthentication;
  }

  String? _validateSharedLibrary(String? value) {
    final id = value?.trim() ?? '';
    if (id.isEmpty) return null;
    return RegExp(r'^[a-zA-Z0-9._-]{8,100}$').hasMatch(id) ? null : t.sourceSetup.sharedLibraryInvalid;
  }

  Future<void> _pickNfsServerCertificate() async {
    try {
      final selection = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pem', 'crt', 'cer'],
        withReadStream: true,
      );
      final file = selection?.files.single;
      if (file == null) return;
      final bytes = await readSourceFile(file, 256 * 1024);
      final pem = utf8.decode(bytes).trim();
      if (!pem.contains('-----BEGIN CERTIFICATE-----') || pem.contains('PRIVATE KEY')) {
        throw const SourceException(SourceFailure.invalidData);
      }
      if (!mounted) return;
      setState(() {
        field('rpcTlsServerCertificatePem').text = pem;
        _nfsServerCertificateFileName = file.name;
        _error = null;
      });
    } on Object {
      if (mounted) setState(() => _error = const SourceException(SourceFailure.invalidData));
    }
  }

  Future<void> _pickNfsClientIdentity() async {
    try {
      final selection = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['p12', 'pfx'],
        withReadStream: true,
      );
      final file = selection?.files.single;
      if (file == null) return;
      final bytes = await readSourceFile(file, 1024 * 1024);
      if (!mounted) return;
      setState(() {
        field('nfsTlsClientIdentity').text = base64Encode(bytes);
        _nfsClientIdentityFileName = file.name;
        _nfsTlsIdentitySelected = true;
        _clearNfsTlsIdentity = false;
        _error = null;
      });
    } on Object {
      if (mounted) setState(() => _error = const SourceException(SourceFailure.invalidData));
    }
  }

  Future<void> _discoverDlna() async {
    setState(() => _discoveringDlna = true);
    try {
      final devices = await DlnaDiscovery().discover();
      if (!mounted) return;
      if (devices.isEmpty) {
        showSnackBar(context, t.sourceSetup.dlnaNone);
        return;
      }
      if (_tvForm) {
        setState(() => _dlnaDevices = devices);
        return;
      }
      final selected = await showModalBottomSheet<DlnaDiscoveredDevice>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(t.sourceSetup.dlnaServers, style: Theme.of(sheetContext).textTheme.titleLarge),
              ),
              for (final device in devices)
                FocusableListTile(
                  title: Text(isolateDisplayText(device.name), maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    isolateDisplayText(device.location.toString()),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                  ),
                  onTap: () => Navigator.pop(sheetContext, device),
                ),
            ],
          ),
        ),
      );
      if (selected == null || !mounted) return;
      _useDlna(selected);
    } on Object {
      if (mounted) {
        showSnackBar(context, t.sourceSetup.dlnaUnavailable);
      }
    } finally {
      if (mounted) setState(() => _discoveringDlna = false);
    }
  }

  void _useDlna(DlnaDiscoveredDevice device) => setState(() {
    field('endpoint').text = device.location.toString();
    _allowHttp = device.location.scheme == 'http';
  });

  Future<void> connect() async {
    if (!(_form.currentState?.validate() ?? _validateTvFields())) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final controller = context.read<SourceController>();
    _connecting = controller;
    final epoch = controller.generation;
    try {
      await controller.ready;
      controller.requireSession(epoch);
      final preservedOptions = widget.existing?.kind == _kind
          ? Map<String, String>.of(widget.existing!.options)
          : <String, String>{};
      for (final key in const [
        'allowHttp',
        'encryptSmb',
        'shelves',
        'onlineMetadata',
        'mountPort',
        'uid',
        'gid',
        'rpcTls',
        'rpcTlsServerCertificatePem',
        'clientId',
        'region',
        'syncRoot',
        'syncLibrary',
        'readAhead',
      ]) {
        preservedOptions.remove(key);
      }
      var endpoint = field('endpoint').text.trim();
      if (_kind == FileSourceKind.opds) {
        final secured = secureKavitaOpdsEndpoint(Uri.parse(endpoint), authKey: field('kavitaAuthKey').text);
        endpoint = secured.endpoint.toString();
        field('kavitaAuthKey').text = secured.authKey;
      }
      final source = FileSource(
        id: widget.existing?.id ?? const Uuid().v4(),
        profileId: controller.profileId!,
        kind: _kind,
        name: field('name').text.trim().isEmpty ? sourceKindName(_kind) : field('name').text.trim(),
        endpoint: _kind == FileSourceKind.podcastRss ? sourceOrigin(Uri.parse(endpoint)) : endpoint,
        root: _kind == FileSourceKind.s3
            ? S3SourceAdapter.folderPrefix(field('root').text.trim())
            : field('root').text.trim(),
        options: {
          ...preservedOptions,
          'fileRelinks': ?_fileRelinks,
          'allowHttp': '${_kind != FileSourceKind.smb && _allowHttp}',
          if (_kind == FileSourceKind.smb) 'encryptSmb': '$_encryptSmb',
          'shelves': _shelves.map((s) => s.name).join(','),
          'onlineMetadata': '$_onlineMetadata',
          if (_kind == FileSourceKind.nfs && field('mountPort').text.trim().isNotEmpty)
            'mountPort': normalizeDecimalDigits(field('mountPort').text.trim()),
          if (_kind == FileSourceKind.nfs && field('uid').text.trim().isNotEmpty)
            'uid': normalizeDecimalDigits(field('uid').text.trim()),
          if (_kind == FileSourceKind.nfs && field('gid').text.trim().isNotEmpty)
            'gid': normalizeDecimalDigits(field('gid').text.trim()),
          if (_kind == FileSourceKind.nfs)
            'readAhead': field('readAhead').text.trim().isEmpty ? '3' : field('readAhead').text.trim(),
          if (_kind == FileSourceKind.nfs && _nfsRpcTls) ...{
            'rpcTls': 'required',
            'rpcTlsServerCertificatePem': field('rpcTlsServerCertificatePem').text.trim(),
          },
          if (field('clientId').text.trim().isNotEmpty) 'clientId': field('clientId').text.trim(),
          if (_kind == FileSourceKind.s3)
            'region': field('region').text.trim().isEmpty ? 'us-east-1' : field('region').text.trim(),
          if (_kind == FileSourceKind.webdav && field('syncRoot').text.trim().isNotEmpty)
            'syncRoot': field('syncRoot').text.trim(),
          if (field('syncLibrary').text.trim().isNotEmpty)
            'syncLibrary': field('syncLibrary').text.trim().toLowerCase(),
        },
      );
      final credentialKeys = [
        ...switch (_kind) {
          FileSourceKind.webdav || FileSourceKind.podcastRss => const ['username', 'password'],
          FileSourceKind.opds => const ['username', 'password', kavitaOpdsAuthKeyCredential],
          FileSourceKind.smb => const ['username', 'password', 'domain'],
          FileSourceKind.ftp => const ['username', 'password'],
          FileSourceKind.sftp => const [
            'username',
            'password',
            'hostKeyFingerprint',
            'privateKey',
            'privateKeyPassphrase',
          ],
          FileSourceKind.nfs => const ['nfsTlsClientIdentity', 'nfsTlsClientIdentityPassword'],
          FileSourceKind.s3 => const ['accessKey', 'secretKey', 'sessionToken'],
          FileSourceKind.audiobookshelf => const ['token', 'username', 'password'],
          FileSourceKind.bookorbit => const ['username', 'password'],
          FileSourceKind.openSubsonic => const ['username', 'password', 'apiKey'],
          FileSourceKind.komga => const ['username', 'password', 'token'],
          _ => const <String>[],
        },
        'openSubtitlesApiKey',
        'openSubtitlesUsername',
        'openSubtitlesPassword',
      ];
      Map<String, String> credentials;
      if (oauth) {
        final previous = widget.existing == null
            ? const <String, String>{}
            : await controller.repository.credentials(widget.existing!);
        credentials = {
          for (final entry in previous.entries)
            if (!const {
              'accessToken',
              'refreshToken',
              'expiresAt',
              'clientSecret',
              'accountId',
              'nativeGoogle',
            }.contains(entry.key))
              entry.key: entry.value,
          ...await controller.oauth.authorize(source, clientSecret: field('clientSecret').text),
          for (final key in ['openSubtitlesApiKey', 'openSubtitlesUsername', 'openSubtitlesPassword'])
            if (field(key).text.isNotEmpty) key: field(key).text,
        };
      } else {
        credentials = {
          if (widget.existing != null) ...await controller.repository.credentials(widget.existing!),
          for (final key in credentialKeys)
            if (field(key).text.isNotEmpty) key: field(key).text,
          if (_kind == FileSourceKind.podcastRss) 'feedUrl': field('endpoint').text.trim(),
        };
        if (_kind == FileSourceKind.openSubsonic &&
            field('apiKey').text.trim().isEmpty &&
            field('username').text.trim().isNotEmpty &&
            field('password').text.isNotEmpty) {
          credentials.remove('apiKey');
        }
        if (_kind == FileSourceKind.audiobookshelf &&
            widget.existing != null &&
            (source.endpoint != widget.existing!.endpoint ||
                ['username', 'password', 'token'].any((key) => field(key).text.isNotEmpty))) {
          if (credentials['authMode'] == 'legacyLogin' && field('token').text.isEmpty) credentials.remove('token');
          for (final key in ['accessToken', 'refreshToken', 'authMode']) {
            credentials.remove(key);
          }
        }
      }
      if (_clearNfsTlsIdentity) {
        credentials.remove('nfsTlsClientIdentity');
        credentials.remove('nfsTlsClientIdentityPassword');
      }
      if (_nfsTlsIdentitySelected && field('nfsTlsClientIdentityPassword').text.trim().isEmpty) {
        credentials.remove('nfsTlsClientIdentityPassword');
      }
      controller.requireSession(epoch);
      if (!mounted) return;
      await controller.connectSource(source, credentials, epoch: epoch);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --- The TV pages (UiHooks.tvScreens). They have no [Form]: each field's check is kept in [_tvChecks] while the
  // page is built, and [_validateTvFields] runs them all.

  bool get _tvForm => _tvChecks.isNotEmpty;
  final _tvChecks = <String, FormFieldValidator<String>>{};
  final _tvErrors = <String, String>{};
  int _tvCheck = 0;
  List<DlnaDiscoveredDevice> _dlnaDevices = const [];

  bool _validateTvFields() {
    // The TV keyboard has one line, so a key or certificate typed or pasted there lost its line breaks.
    for (final key in const ['privateKey', 'rpcTlsServerCertificatePem']) {
      field(key).text = restorePemLines(field(key).text);
    }
    _tvErrors.clear();
    for (final MapEntry(:key, value: check) in _tvChecks.entries) {
      final problem = check(field(key).text);
      if (problem != null) _tvErrors[key] = problem;
    }
    setState(() {
      if (_tvErrors.isNotEmpty) _tvCheck++;
    });
    return _tvErrors.isEmpty;
  }

  TvSettingsFormText _tvText(
    String key,
    String label, {
    bool secret = false,
    bool required = false,
    String? hint,
    String? example,
    FormFieldValidator<String>? validator,
  }) {
    _tvChecks[key] = (value) => required && value?.trim().isNotEmpty != true
        ? t.sourceSetup.fieldRequired(label: label)
        : validator?.call(value);
    return TvSettingsFormText(
      label: label,
      controller: field(key),
      obscure: secret,
      helper: hint,
      placeholder: example,
      error: _tvErrors[key],
      onChanged: (_) => setState(() => _tvErrors.remove(key)),
    );
  }

  /// The form of [build] for the TV page: what most people need first, everything else under [TvSettingsFormMore].
  TvSourceForm _tvPage(BuildContext context) {
    _tvChecks.clear();
    final isNew = widget.existing == null;
    final help = t.sourceSetup;
    final files = t.fileSources;
    bool kindIn(Set<FileSourceKind> kinds) => kinds.contains(_kind);
    // Servers and catalogs that hold no video files.
    final library = kindIn(const {
      FileSourceKind.opds,
      FileSourceKind.audiobookshelf,
      FileSourceKind.bookorbit,
      FileSourceKind.komga,
      FileSourceKind.openSubsonic,
      FileSourceKind.podcastRss,
    });
    final canAllowHttp = kindIn(const {
      FileSourceKind.webdav,
      FileSourceKind.opds,
      FileSourceKind.s3,
      FileSourceKind.audiobookshelf,
      FileSourceKind.bookorbit,
      FileSourceKind.dlna,
      FileSourceKind.komga,
      FileSourceKind.openSubsonic,
      FileSourceKind.podcastRss,
    });
    final allowHttp = TvSettingsFormSwitch(
      label: files.allowHttp,
      value: _allowHttp,
      onChanged: _busy
          ? null
          : (value) => setState(() {
              _allowHttp = value;
              _tvErrors.remove('endpoint');
            }),
    );
    // An http address does not connect without the switch, so it comes up next to such an address.
    final plainHttp =
        canAllowHttp &&
        _kind != FileSourceKind.dlna &&
        field('endpoint').text.trim().toLowerCase().startsWith('http://');

    // The account checks sit on fields that are folded away in this form (the token, the API key), so their message
    // goes to the password.
    final passwordMissing = help.fieldRequired(label: files.password);
    final signIn = TvSettingsFormPair(
      _tvText(
        'username',
        files.username,
        required: isNew && kindIn(const {FileSourceKind.sftp, FileSourceKind.bookorbit}),
      ),
      _tvText(
        'password',
        files.password,
        secret: true,
        validator: switch (_kind) {
          FileSourceKind.audiobookshelf =>
            (value) => _validateAudiobookshelfCredentials(value) == null ? null : passwordMissing,
          FileSourceKind.openSubsonic =>
            (value) => _validateOpenSubsonicCredentials(value) == null ? null : passwordMissing,
          FileSourceKind.bookorbit when isNew => (value) => value?.isNotEmpty == true ? null : passwordMissing,
          FileSourceKind.sftp when isNew =>
            (value) =>
                value?.isNotEmpty == true || field('privateKey').text.trim().isNotEmpty ? null : help.passwordOrKey,
          _ => null,
        },
      ),
    );
    final hasSignIn =
        !oauth && !kindIn(const {FileSourceKind.nfs, FileSourceKind.dlna, FileSourceKind.s3, FileSourceKind.local});

    final fields = <TvSettingsFormField>[
      _tvText('name', files.name, example: sourceKindName(_kind)),
      if (_kind == FileSourceKind.podcastRss) TvSettingsFormNote(t.podcasts.addFeedHelp),
      if (_kind == FileSourceKind.dlna) ...[
        TvSettingsFormButton(
          label: _discoveringDlna ? help.networkSearching : help.dlnaDiscover,
          onPressed: _busy || _discoveringDlna ? null : _discoverDlna,
        ),
        for (final device in _dlnaDevices)
          TvSettingsFormButton(
            label: isolateDisplayText(device.name),
            caption: device.location.toString(),
            onPressed: _busy ? null : () => _useDlna(device),
          ),
      ],
      if (!oauth && _kind != FileSourceKind.local)
        _tvText(
          'endpoint',
          files.endpoint,
          required: true,
          hint: _kind == FileSourceKind.dlna ? help.dlnaHelp : null,
          example: _endpointExample,
          validator: _endpointValidator,
        ),
      if (plainHttp) allowHttp,
      if (_kind == FileSourceKind.opds)
        TvSettingsFormButton(label: help.projectGutenberg, onPressed: _busy ? null : _useProjectGutenberg),
      if (_kind == FileSourceKind.local) ...[
        if (widget.existing?.kind == FileSourceKind.local)
          TvSettingsFormButton(label: t.viewing.locateMovedFolder, onPressed: _busy ? null : _locateMovedFolder),
        _tvText('root', files.root, required: true),
        TvSettingsFormButton(label: files.localFolder, onPressed: _busy ? null : _pickLocalFolder),
      ],
      if (hasSignIn && _kind != FileSourceKind.podcastRss) signIn,
      if (_kind == FileSourceKind.bookorbit) TvSettingsFormNote(help.bookorbitHelp),
      if (_kind == FileSourceKind.ftp) TvSettingsFormNote(help.ftpHelp),
      if (_kind == FileSourceKind.sftp)
        _tvText(
          'hostKeyFingerprint',
          help.sshFingerprint,
          required: isNew,
          hint: isNew ? help.sshFingerprintHelp : help.sshFingerprintKeep,
        ),
      if (_kind == FileSourceKind.s3) ...[
        TvSettingsFormPair(
          _tvText('accessKey', files.accessKey, required: isNew),
          _tvText('secretKey', files.secretKey, secret: true, required: isNew),
        ),
        _tvText('region', files.region, example: 'us-east-1'),
      ],
      if (_oauthBlocked case final message?) TvSettingsFormNote(message),
      if (_oauthClientMissing && _oauthBlocked == null)
        _tvText('clientId', files.clientId, required: true, hint: help.cloudClientRequired),
      if (!library && _kind != FileSourceKind.local)
        _tvText(
          'root',
          files.root,
          hint: switch (_kind) {
            FileSourceKind.dlna => help.dlnaRoot,
            FileSourceKind.smb => files.smbFolderHelp,
            FileSourceKind.s3 => files.folderHelp,
            _ => null,
          },
        ),
      TvSettingsFormMulti(
        label: t.ng.s3c.sources.showIn,
        options: [for (final shelf in PublicationShelf.values) (shelf.name, _shelfName(shelf))],
        selected: {for (final shelf in _shelves) shelf.name},
        onToggle: _busy
            ? null
            : (name, on) => setState(() {
                final shelf = PublicationShelf.values.byName(name);
                on ? _shelves.add(shelf) : _shelves.remove(shelf);
              }),
      ),
      TvSettingsFormMore([
        if (_kind == FileSourceKind.podcastRss) signIn,
        if (_kind == FileSourceKind.audiobookshelf) _tvText('token', files.token, secret: true),
        if (_kind == FileSourceKind.komga)
          _tvText('token', files.token, secret: true, hint: help.sshAuthenticationHelp),
        if (_kind == FileSourceKind.openSubsonic) _tvText('apiKey', help.apiKey, secret: true),
        if (_kind == FileSourceKind.opds) _tvText('kavitaAuthKey', help.apiKey, secret: true),
        if (_kind == FileSourceKind.s3) _tvText('sessionToken', files.sessionToken, secret: true),
        if (canAllowHttp && !plainHttp) allowHttp,
        if (_kind == FileSourceKind.smb) ...[
          _tvText('domain', files.smbDomain),
          TvSettingsFormSwitch(
            label: files.smbEncryption,
            caption: files.smbEncryptionHint,
            value: _encryptSmb,
            onChanged: _busy ? null : (value) => setState(() => _encryptSmb = value),
          ),
        ],
        if (_kind == FileSourceKind.sftp) ...[
          TvSettingsFormHeading(help.sshAuthentication),
          TvSettingsFormNote(help.sshAuthenticationHelp),
          _tvText('privateKey', help.privateKey),
          _tvText('privateKeyPassphrase', help.privateKeyPassphrase, secret: true),
        ],
        if (_kind == FileSourceKind.nfs) ..._tvNfs(),
        if (oauth &&
            !_nativeGoogle &&
            _oauthBlocked == null &&
            (!_oauthClientMissing || _kind == FileSourceKind.googleDrive)) ...[
          TvSettingsFormHeading(files.advancedSetup),
          if (!_oauthClientMissing) _tvText('clientId', files.clientId),
          if (_kind == FileSourceKind.googleDrive) _tvText('clientSecret', files.clientSecret, secret: true),
        ],
        if (_kind == FileSourceKind.webdav) _tvText('syncRoot', files.syncLocation, hint: files.syncLocationHint),
        _tvText('syncLibrary', help.sharedLibraryId, hint: help.sharedLibraryHelp, validator: _validateSharedLibrary),
        TvSettingsFormButton(
          label: help.generateSharedLibraryId,
          onPressed: _busy
              ? null
              : () => setState(() {
                  field('syncLibrary').text = const Uuid().v4();
                  _tvErrors.remove('syncLibrary');
                }),
        ),
        if (!library) ...[
          TvSettingsFormSwitch(
            label: help.automaticMetadata,
            value: _onlineMetadata,
            onChanged: _busy ? null : (value) => setState(() => _onlineMetadata = value),
          ),
          TvSettingsFormNote(help.metadataPrivacy),
          TvSettingsFormHeading(help.openSubtitles),
          TvSettingsFormNote('${help.subtitleSetup} ${help.subtitlePrivacy}'),
          _tvText('openSubtitlesApiKey', help.apiKey, secret: true),
          TvSettingsFormPair(
            _tvText('openSubtitlesUsername', help.optionalUsername),
            _tvText('openSubtitlesPassword', help.optionalPassword, secret: true),
          ),
        ],
        if (context.watch<TrackersProvider?>()?.traktCatalogClient == null)
          TvSettingsFormButton(label: '${t.common.connect} ${t.trakt.title}', onPressed: _connectTrakt),
      ]),
    ];
    final error = _error;
    return TvSourceForm(
      kind: _kind,
      name: widget.existing?.name,
      check: _tvCheck,
      form: TvSettingsFormRequest(
        title: isNew ? files.add : files.reconnect,
        primaryLabel: _connectLabel,
        onPrimary: _busy || _loadingPodcastFeed || _oauthBlocked != null ? null : connect,
        busy: _busy,
        message: error == null
            ? null
            : [
                sourceFailureText(error),
                if (_kind == FileSourceKind.nfs && _nfsRpcTls) help.nfsEncryptionFailure,
              ].join('\n'),
        fields: fields,
      ),
    );
  }

  List<TvSettingsFormField> _tvNfs() {
    final help = t.sourceSetup;
    final identity = _nfsClientIdentityFileName;
    final savedIdentity = _nfsTlsIdentitySaved && !_clearNfsTlsIdentity;
    return [
      TvSettingsFormNote(help.nfsLimitations),
      TvSettingsFormChoice(
        label: help.nfsReadAhead,
        options: [for (var n = 1; n <= 4; n++) ('$n', formatDecimal(n, maximumDecimals: 0))],
        value: '${int.tryParse(field('readAhead').text) ?? 3}',
        onChanged: _busy ? null : (value) => setState(() => field('readAhead').text = value),
      ),
      TvSettingsFormNote(help.nfsReadAheadHelp),
      _tvText(
        'mountPort',
        help.nfsMountPort,
        hint: help.nfsMountPortHelp,
        validator: (value) => _validateNfsInteger(value, min: 1, max: 65535, label: help.nfsMountPort),
      ),
      _tvText(
        'uid',
        help.nfsUserId,
        hint: help.nfsUserIdHelp,
        validator: (value) => _validateNfsInteger(value, min: 0, max: 0xffffffff, label: help.nfsUserId),
      ),
      _tvText(
        'gid',
        help.nfsGroupId,
        hint: help.nfsGroupIdHelp,
        validator: (value) => _validateNfsInteger(value, min: 0, max: 0xffffffff, label: help.nfsGroupId),
      ),
      TvSettingsFormSwitch(
        label: help.nfsEncryption,
        value: _nfsRpcTls,
        onChanged: _busy ? null : (value) => setState(() => _nfsRpcTls = value),
      ),
      TvSettingsFormNote(help.nfsEncryptionHelp),
      if (_nfsRpcTls) ...[
        _tvText(
          'rpcTlsServerCertificatePem',
          help.nfsTrustCertificate,
          hint: help.nfsTrustHelp,
          validator: _validateTrustCertificate,
        ),
        TvSettingsFormButton(label: _trustCertificateLabel, onPressed: _busy ? null : _pickNfsServerCertificate),
        TvSettingsFormNote(help.nfsTlsHelp),
        TvSettingsFormHeading(help.clientCertificate),
        TvSettingsFormNote(
          [
            help.clientCertificateHelp,
            if (identity != null)
              help.selectedIdentity(name: isolateDisplayText(identity))
            else if (savedIdentity)
              help.savedIdentity,
          ].join('\n'),
        ),
        TvSettingsFormButton(label: _clientIdentityLabel, onPressed: _busy ? null : _pickNfsClientIdentity),
        _tvText(
          'nfsTlsClientIdentityPassword',
          help.identityPassphrase,
          secret: true,
          hint: help.identityPassphraseHelp,
        ),
        TvSettingsFormButton(label: help.removeIdentity, onPressed: _busy ? null : _removeNfsIdentity),
        TvSettingsFormNote(help.identityStorageHelp),
      ],
      TvSettingsFormHeading(help.nfsSetupHelp),
      TvSettingsFormNote('${help.nfsSetupHint}\n${help.nfsSetupDetails}'),
    ];
  }

  Future<void> _pickKind(FileSourceKind kind) async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddSourceScreen(initialKind: kind, initialShelf: widget.initialShelf),
      ),
    );
    if (added == true && mounted) Navigator.pop(context, true);
  }

  // --- Shared by both forms.

  String? get _endpointExample => switch (_kind) {
    FileSourceKind.smb => 'smb://nas/Movies',
    FileSourceKind.ftp => 'ftp://nas:21',
    FileSourceKind.sftp => 'sftp://nas:22',
    FileSourceKind.nfs => 'nfs://nas:2049/export',
    FileSourceKind.dlna => 'http://192.168.1.20:8200/rootDesc.xml',
    FileSourceKind.komga => 'https://komga.example.com',
    FileSourceKind.openSubsonic => 'https://music.example.com',
    FileSourceKind.bookorbit => 'https://books.example.com',
    FileSourceKind.podcastRss => 'https://podcast.example/feed.xml',
    FileSourceKind.opds => 'https://kavita.example.com/api/opds',
    _ => null,
  };

  FormFieldValidator<String>? get _endpointValidator => switch (_kind) {
    FileSourceKind.nfs => _validateNfsEndpoint,
    FileSourceKind.smb => _validateSmbEndpoint,
    FileSourceKind.podcastRss => _validatePodcastFeedUrl,
    FileSourceKind.opds => _validateOpdsEndpoint,
    FileSourceKind.openSubsonic || FileSourceKind.bookorbit => _validateOpenSubsonicEndpoint,
    _ => null,
  };

  void _useProjectGutenberg() => setState(() {
    field('endpoint').text = _projectGutenbergOpdsEndpoint;
    if (field('name').text.trim().isEmpty) field('name').text = t.sourceSetup.projectGutenberg;
    _tvErrors.remove('endpoint');
  });

  Future<void> _pickLocalFolder() async {
    final path = await FilePicker.getDirectoryPath();
    if (path != null && mounted) setState(() => field('root').text = path);
  }

  String? _validateTrustCertificate(String? value) {
    final pem = value?.trim() ?? '';
    if (pem.isNotEmpty && (!pem.contains('-----BEGIN CERTIFICATE-----') || pem.contains('PRIVATE KEY'))) {
      return t.sourceSetup.nfsTrustInvalid;
    }
    return null;
  }

  String get _trustCertificateLabel => _nfsServerCertificateFileName != null
      ? t.sourceSetup.replaceFile(name: isolateDisplayText(_nfsServerCertificateFileName!))
      : field('rpcTlsServerCertificatePem').text.trim().isEmpty
      ? t.sourceSetup.addTrustCertificate
      : t.sourceSetup.replaceTrustCertificate;

  String get _clientIdentityLabel => _nfsClientIdentityFileName != null
      ? t.sourceSetup.replaceFile(name: isolateDisplayText(_nfsClientIdentityFileName!))
      : _nfsTlsIdentitySaved && !_clearNfsTlsIdentity
      ? t.sourceSetup.replaceIdentity
      : t.sourceSetup.chooseIdentity;

  void _removeNfsIdentity() => setState(() {
    _clearNfsTlsIdentity = true;
    _nfsTlsIdentitySelected = false;
    _nfsClientIdentityFileName = null;
    field('nfsTlsClientIdentity').clear();
    field('nfsTlsClientIdentityPassword').clear();
  });

  void _connectTrakt() => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const TraktSettingsScreen()));

  String _shelfName(PublicationShelf shelf) => switch (shelf) {
    PublicationShelf.ebooks => t.fileSources.ebooks,
    PublicationShelf.audiobooks => t.fileSources.audiobooks,
    PublicationShelf.music => t.downloads.music,
    PublicationShelf.comics => t.fileSources.comics,
    PublicationShelf.magazines => t.fileSources.magazines,
    PublicationShelf.videos => t.fileSources.video,
  };

  String get _connectLabel => _kind == FileSourceKind.oneDrive
      ? t.fileSources.microsoftSignIn
      : oauth
      ? t.fileSources.signIn
      : t.fileSources.connect;

  @override
  Widget build(BuildContext context) {
    final hooks = UiHooks.tvScreens;
    if (hooks != null) {
      final page = widget.existing == null && widget.initialKind == null
          ? hooks.addSource?.call(
              context,
              TvAddSource(title: t.fileSources.add, kinds: _kinds, onPick: (kind) => unawaited(_pickKind(kind))),
            )
          : hooks.sourceForm?.call(context, _tvPage(context));
      if (page != null) return page;
      _tvChecks.clear();
    }
    return _keithForm(context);
  }

  Widget _keithForm(BuildContext context) => FocusedScrollScaffold(
    title: Text(widget.existing == null ? t.fileSources.add : t.fileSources.reconnect),
    focusableAppBarActions: true,
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.all(24),
        sliver: SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<FileSourceKind>(
                      isExpanded: true,
                      initialValue: _kind,
                      decoration: InputDecoration(labelText: t.fileSources.source),
                      items: [
                        for (final kind in _kinds)
                          DropdownMenuItem(
                            value: kind,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FileSourceMark(kind, size: 24),
                                const SizedBox(width: 12),
                                Flexible(child: Text(sourceKindName(kind), overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ),
                      ],
                      onChanged: _busy || widget.existing != null ? null : (kind) => setState(() => _chooseKind(kind!)),
                    ),
                    const SizedBox(height: 24),
                    input('name', t.fileSources.name),
                    if (_kind == FileSourceKind.podcastRss)
                      Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(t.podcasts.addFeedHelp)),
                    if (!oauth && _kind != FileSourceKind.local)
                      input(
                        'endpoint',
                        t.fileSources.endpoint,
                        required: true,
                        hint: switch (_kind) {
                          FileSourceKind.smb => t.fileSources.smbEndpointHint,
                          _ => _endpointExample,
                        },
                        validator: _endpointValidator,
                      ),
                    if (_kind == FileSourceKind.opds) input('kavitaAuthKey', t.sourceSetup.apiKey, secret: true),
                    if (_kind == FileSourceKind.opds)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _useProjectGutenberg,
                            icon: const AppIcon(Symbols.menu_book_rounded),
                            label: Text(t.sourceSetup.projectGutenberg),
                          ),
                        ),
                      ),
                    if (_kind == FileSourceKind.dlna) ...[
                      OutlinedButton.icon(
                        onPressed: _busy || _discoveringDlna ? null : _discoverDlna,
                        icon: _discoveringDlna
                            ? Semantics(
                                label: t.sourceSetup.dlnaSearching,
                                liveRegion: true,
                                child: const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : const AppIcon(Symbols.search_rounded),
                        label: Text(_discoveringDlna ? t.sourceSetup.networkSearching : t.sourceSetup.dlnaDiscover),
                      ),
                      const SizedBox(height: 8),
                      Text(t.sourceSetup.dlnaHelp, style: Theme.of(context).textTheme.bodySmall),
                    ],
                    if (_kind == FileSourceKind.local) ...[
                      if (widget.existing?.kind == FileSourceKind.local)
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _locateMovedFolder,
                          icon: const AppIcon(Symbols.drive_file_move_rounded),
                          label: Text(t.viewing.locateMovedFolder),
                        ),
                      input('root', t.fileSources.root, required: true),
                      OutlinedButton(
                        onPressed: _busy ? null : _pickLocalFolder,
                        child: Text(t.fileSources.localFolder),
                      ),
                    ] else if (_kind != FileSourceKind.audiobookshelf &&
                        _kind != FileSourceKind.bookorbit &&
                        _kind != FileSourceKind.opds &&
                        _kind != FileSourceKind.komga &&
                        _kind != FileSourceKind.openSubsonic &&
                        _kind != FileSourceKind.podcastRss)
                      input(
                        'root',
                        t.fileSources.root,
                        hint: _kind == FileSourceKind.dlna
                            ? t.sourceSetup.dlnaRoot
                            : _kind == FileSourceKind.smb
                            ? t.fileSources.smbFolderHelp
                            : _kind == FileSourceKind.s3
                            ? t.fileSources.folderHelp
                            : null,
                      ),
                    input(
                      'syncLibrary',
                      t.sourceSetup.sharedLibraryId,
                      hint: t.sourceSetup.sharedLibraryHelp,
                      validator: _validateSharedLibrary,
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FocusableButton(
                        onPressed: _busy ? null : () => setState(() => field('syncLibrary').text = const Uuid().v4()),
                        child: TextButton.icon(
                          onPressed: _busy ? null : () => setState(() => field('syncLibrary').text = const Uuid().v4()),
                          icon: const AppIcon(Symbols.key_rounded),
                          label: Text(t.sourceSetup.generateSharedLibraryId),
                        ),
                      ),
                    ),
                    if (const {
                      FileSourceKind.webdav,
                      FileSourceKind.opds,
                      FileSourceKind.komga,
                      FileSourceKind.audiobookshelf,
                      FileSourceKind.bookorbit,
                      FileSourceKind.openSubsonic,
                      FileSourceKind.nfs,
                      FileSourceKind.smb,
                      FileSourceKind.ftp,
                      FileSourceKind.sftp,
                      FileSourceKind.podcastRss,
                    }.contains(_kind)) ...[
                      if (_kind != FileSourceKind.nfs) ...[
                        input(
                          'username',
                          t.fileSources.username,
                          required:
                              const {FileSourceKind.sftp, FileSourceKind.bookorbit}.contains(_kind) &&
                              widget.existing == null,
                        ),
                        input(
                          'password',
                          t.fileSources.password,
                          secret: true,
                          validator: _kind == FileSourceKind.bookorbit && widget.existing == null
                              ? (value) => value?.isNotEmpty == true
                                    ? null
                                    : t.sourceSetup.fieldRequired(label: t.fileSources.password)
                              : _kind == FileSourceKind.sftp && widget.existing == null
                              ? (value) => value?.isNotEmpty == true || field('privateKey').text.trim().isNotEmpty
                                    ? null
                                    : t.sourceSetup.passwordOrKey
                              : null,
                        ),
                      ],
                      if (_kind == FileSourceKind.smb) input('domain', t.fileSources.smbDomain),
                      if (_kind == FileSourceKind.sftp) ...[
                        input(
                          'hostKeyFingerprint',
                          t.sourceSetup.sshFingerprint,
                          required: widget.existing == null,
                          hint: widget.existing == null
                              ? t.sourceSetup.sshFingerprintHelp
                              : t.sourceSetup.sshFingerprintKeep,
                        ),
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text(t.sourceSetup.sshAuthentication),
                          subtitle: Text(t.sourceSetup.sshAuthenticationHelp),
                          children: [
                            input('privateKey', t.sourceSetup.privateKey, maxLines: 5),
                            input('privateKeyPassphrase', t.sourceSetup.privateKeyPassphrase, secret: true),
                          ],
                        ),
                      ],
                      if (_kind == FileSourceKind.nfs) ...[
                        DropdownButtonFormField<int>(
                          initialValue: int.tryParse(field('readAhead').text) ?? 3,
                          decoration: InputDecoration(
                            labelText: t.sourceSetup.nfsReadAhead,
                            helperText: t.sourceSetup.nfsReadAheadHelp,
                            helperMaxLines: 3,
                          ),
                          items: [
                            for (var count = 1; count <= 4; count++)
                              DropdownMenuItem(value: count, child: Text(formatDecimal(count, maximumDecimals: 0))),
                          ],
                          onChanged: _busy ? null : (value) => field('readAhead').text = '${value ?? 3}',
                        ),
                        const SizedBox(height: 12),
                        input(
                          'mountPort',
                          t.sourceSetup.nfsMountPort,
                          hint: t.sourceSetup.nfsMountPortHelp,
                          keyboardType: TextInputType.number,
                          validator: (value) =>
                              _validateNfsInteger(value, min: 1, max: 65535, label: t.sourceSetup.nfsMountPort),
                        ),
                        input(
                          'uid',
                          t.sourceSetup.nfsUserId,
                          hint: t.sourceSetup.nfsUserIdHelp,
                          keyboardType: TextInputType.number,
                          validator: (value) =>
                              _validateNfsInteger(value, min: 0, max: 0xffffffff, label: t.sourceSetup.nfsUserId),
                        ),
                        input(
                          'gid',
                          t.sourceSetup.nfsGroupId,
                          hint: t.sourceSetup.nfsGroupIdHelp,
                          keyboardType: TextInputType.number,
                          validator: (value) =>
                              _validateNfsInteger(value, min: 0, max: 0xffffffff, label: t.sourceSetup.nfsGroupId),
                        ),
                        FocusableSwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(t.sourceSetup.nfsEncryption),
                          subtitle: Text(t.sourceSetup.nfsEncryptionHelp),
                          value: _nfsRpcTls,
                          onChanged: _busy ? null : (value) => setState(() => _nfsRpcTls = value),
                        ),
                        if (_nfsRpcTls) ...[
                          input(
                            'rpcTlsServerCertificatePem',
                            t.sourceSetup.nfsTrustCertificate,
                            maxLines: 6,
                            hint: t.sourceSetup.nfsTrustHelp,
                            validator: _validateTrustCertificate,
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _pickNfsServerCertificate,
                            icon: const AppIcon(Symbols.upload_file_rounded),
                            label: Text(_trustCertificateLabel),
                          ),
                          Padding(padding: EdgeInsets.only(top: 8, bottom: 12), child: Text(t.sourceSetup.nfsTlsHelp)),
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text(t.sourceSetup.clientCertificate),
                            subtitle: Text(t.sourceSetup.clientCertificateHelp),
                            children: [
                              if (_nfsClientIdentityFileName != null)
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    t.sourceSetup.selectedIdentity(
                                      name: isolateDisplayText(_nfsClientIdentityFileName!),
                                    ),
                                  ),
                                )
                              else if (_nfsTlsIdentitySaved && !_clearNfsTlsIdentity)
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(t.sourceSetup.savedIdentity),
                                ),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _pickNfsClientIdentity,
                                icon: const AppIcon(Symbols.upload_file_rounded),
                                label: Text(_clientIdentityLabel),
                              ),
                              input(
                                'nfsTlsClientIdentityPassword',
                                t.sourceSetup.identityPassphrase,
                                secret: true,
                                hint: t.sourceSetup.identityPassphraseHelp,
                              ),
                              TextButton.icon(
                                onPressed: _busy ? null : _removeNfsIdentity,
                                icon: const AppIcon(Symbols.delete_outline_rounded),
                                label: Text(t.sourceSetup.removeIdentity),
                              ),
                              Padding(
                                padding: EdgeInsets.only(bottom: 12),
                                child: Text(t.sourceSetup.identityStorageHelp),
                              ),
                            ],
                          ),
                        ],
                        Padding(
                          padding: EdgeInsets.only(top: 8, bottom: 12),
                          child: Text(t.sourceSetup.nfsLimitations),
                        ),
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text(t.sourceSetup.nfsSetupHelp),
                          subtitle: Text(t.sourceSetup.nfsSetupHint),
                          children: [
                            Padding(padding: EdgeInsets.only(bottom: 12), child: Text(t.sourceSetup.nfsSetupDetails)),
                          ],
                        ),
                      ],
                      if (_kind == FileSourceKind.ftp)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(t.sourceSetup.ftpHelp, style: Theme.of(context).textTheme.bodySmall),
                        ),
                      if (_kind == FileSourceKind.smb)
                        FocusableSwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(t.fileSources.smbEncryption),
                          subtitle: Text(t.fileSources.smbEncryptionHint),
                          value: _encryptSmb,
                          onChanged: _busy ? null : (value) => setState(() => _encryptSmb = value),
                        ),
                    ],
                    if (_kind == FileSourceKind.audiobookshelf)
                      input('token', t.fileSources.token, secret: true, validator: _validateAudiobookshelfCredentials),
                    if (_kind == FileSourceKind.bookorbit)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(t.sourceSetup.bookorbitHelp, style: Theme.of(context).textTheme.bodySmall),
                      ),
                    if (_kind == FileSourceKind.openSubsonic) ...[
                      input('apiKey', t.sourceSetup.apiKey, secret: true, validator: _validateOpenSubsonicCredentials),
                    ],
                    if (_kind == FileSourceKind.komga)
                      input('token', t.fileSources.token, secret: true, hint: t.sourceSetup.sshAuthenticationHelp),
                    if (_kind == FileSourceKind.s3) ...[
                      input('region', t.fileSources.region),
                      input('accessKey', t.fileSources.accessKey, required: widget.existing == null),
                      input('secretKey', t.fileSources.secretKey, secret: true, required: widget.existing == null),
                      input('sessionToken', t.fileSources.sessionToken, secret: true),
                    ],
                    if (_kind != FileSourceKind.opds &&
                        _kind != FileSourceKind.audiobookshelf &&
                        _kind != FileSourceKind.bookorbit &&
                        _kind != FileSourceKind.komga &&
                        _kind != FileSourceKind.openSubsonic &&
                        _kind != FileSourceKind.podcastRss)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(t.sourceSetup.openSubtitles),
                        subtitle: Text(t.sourceSetup.subtitleSetup),
                        children: [
                          input('openSubtitlesApiKey', t.sourceSetup.apiKey, secret: true),
                          input('openSubtitlesUsername', t.sourceSetup.optionalUsername),
                          input('openSubtitlesPassword', t.sourceSetup.optionalPassword, secret: true),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(t.sourceSetup.subtitlePrivacy, style: Theme.of(context).textTheme.bodySmall),
                          ),
                        ],
                      ),
                    if (_oauthBlocked case final message?)
                      Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(message)),
                    if (_oauthClientMissing && _oauthBlocked == null)
                      input(
                        'clientId',
                        t.fileSources.clientId,
                        required: true,
                        hint: t.sourceSetup.cloudClientRequired,
                      ),
                    if (oauth &&
                        !_nativeGoogle &&
                        _oauthBlocked == null &&
                        (!_oauthClientMissing || _kind == FileSourceKind.googleDrive))
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(t.fileSources.advancedSetup),
                        children: [
                          if (!_oauthClientMissing) input('clientId', t.fileSources.clientId),
                          if (_kind == FileSourceKind.googleDrive)
                            input('clientSecret', t.fileSources.clientSecret, secret: true),
                        ],
                      ),
                    if (_kind != FileSourceKind.opds &&
                        _kind != FileSourceKind.audiobookshelf &&
                        _kind != FileSourceKind.bookorbit &&
                        _kind != FileSourceKind.komga &&
                        _kind != FileSourceKind.openSubsonic &&
                        _kind != FileSourceKind.podcastRss)
                      FocusableSwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t.sourceSetup.automaticMetadata),
                        subtitle: Text(t.sourceSetup.metadataPrivacy),
                        value: _onlineMetadata,
                        onChanged: _busy ? null : (v) => setState(() => _onlineMetadata = v),
                      ),
                    if (context.watch<TrackersProvider?>()?.traktCatalogClient == null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: _connectTrakt,
                          icon: const AppIcon(Symbols.link_rounded),
                          label: Text('${t.common.connect} ${t.trakt.title}'),
                        ),
                      ),
                    if (const {
                      FileSourceKind.webdav,
                      FileSourceKind.opds,
                      FileSourceKind.s3,
                      FileSourceKind.audiobookshelf,
                      FileSourceKind.bookorbit,
                      FileSourceKind.dlna,
                      FileSourceKind.komga,
                      FileSourceKind.openSubsonic,
                      FileSourceKind.podcastRss,
                    }.contains(_kind))
                      FocusableSwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t.fileSources.allowHttp),
                        value: _allowHttp,
                        onChanged: _busy ? null : (v) => setState(() => _allowHttp = v),
                      ),
                    if (_kind == FileSourceKind.webdav)
                      input('syncRoot', t.fileSources.syncLocation, hint: t.fileSources.syncLocationHint),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: SourceErrorMessage(message: sourceFailureText(_error!)),
                      ),
                    if (_error != null && _kind == FileSourceKind.nfs && _nfsRpcTls)
                      Padding(padding: EdgeInsets.only(bottom: 12), child: Text(t.sourceSetup.nfsEncryptionFailure)),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final shelf in PublicationShelf.values)
                          FilterChip(
                            label: Text(_shelfName(shelf)),
                            selected: _shelves.contains(shelf),
                            onSelected: _busy
                                ? null
                                : (selected) => setState(() {
                                    selected ? _shelves.add(shelf) : _shelves.remove(shelf);
                                  }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _busy || _loadingPodcastFeed || _oauthBlocked != null ? null : connect,
                      child: _busy
                          ? Semantics(
                              label: t.sourceSetup.sourceConnecting,
                              liveRegion: true,
                              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _kind == FileSourceKind.oneDrive
                                    ? const ProviderMark('microsoft.svg', size: 23)
                                    : FileSourceMark(_kind, size: 23),
                                const SizedBox(width: 8),
                                Flexible(child: Text(_connectLabel, textAlign: TextAlign.center)),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
