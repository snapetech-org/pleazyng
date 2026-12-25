import 'labels.dart';
import 'package:plezy/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'dart:async';
import 'dart:io';
import '../utils/platform_detector.dart';
import 'scan.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/file_picker_service.dart';
import 'network.dart';

void showPrivateConnections(BuildContext context) {
  Navigator.push<void>(context, MaterialPageRoute(builder: (_) => const PrivateConnections()));
}

class PrivateConnections extends StatefulWidget {
  const PrivateConnections({super.key, this.signIn = false});
  final bool signIn;
  @override
  State<PrivateConnections> createState() => _PrivateConnectionsState();
}

class _PrivateConnectionsState extends State<PrivateConnections> {
  final address = TextEditingController(),
      name = TextEditingController(),
      secret = TextEditingController(),
      control = TextEditingController();
  String? provider, notice, qr, pairCode, clientPairCode, clientPairId;
  bool busy = false, reveal = false, cancelled = false;
  PrivateRoute? editing;

  @override
  void dispose() {
    cancelled = true;
    for (final c in [address, name, secret, control]) {
      c.dispose();
    }
    super.dispose();
  }

  void change(void Function() fn) {
    if (mounted) setState(fn);
  }

  void reset({String? kind, PrivateRoute? route, bool keepClientPair = false}) {
    editing = route;
    provider = kind;
    address.text = route?.url.toString() ?? '';
    name.text = route?.name ?? '';
    secret.text = route?.config ?? '';
    control.text = route?.control ?? '';
    reveal = false;
    notice = null;
    pairCode = null;
    if (!keepClientPair) {
      clientPairCode = null;
      clientPairId = null;
    }
  }

  Future<void> work(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = null;
      cancelled = false;
    });
    try {
      await action();
    } on FormatException catch (e) {
      notice = e.message;
    } catch (_) {
      if (mounted) notice = privateLabel(context, PrivateLabel.error);
    } finally {
      change(() {
        busy = false;
        qr = null;
      });
    }
  }

  String _pairDisplay(String value) {
    final normalized = value.toUpperCase();
    if (normalized.length < 8) return normalized;
    return '${normalized.substring(0, 4)}-${normalized.substring(4, 8)}';
  }

  Future<void> importFile() async {
    final file = (await FilePickerService.instance.pickFiles(withReadStream: true))?.files.single;
    if (file == null || !mounted) return;
    const limit = 12000000;
    if (file.size > limit || file.readStream == null) throw const FormatException('Choose a file smaller than 12 MB.');
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.readStream!) {
      if (bytes.length + chunk.length > limit) throw const FormatException('File too large.');
      bytes.add(chunk);
    }
    final raw = bytes.takeBytes();
    if (!mounted) return;
    Json data;
    if (raw.isNotEmpty && (raw.first == 137 || raw.first == 255)) {
      data = await engine({'op': 'qr', 'image': base64Encode(raw)});
    } else {
      if (raw.length > 65536) throw const FormatException('Choose a WireGuard file or a PNG or JPEG QR image.');
      final text = utf8.decode(raw, allowMalformed: true).trim();
      data = text.startsWith('pleazyng-pair-v1:')
          ? {'code': text}
          : text.startsWith('pleazyng-client-gateway-v1:')
          ? {'gatewayPair': text}
          : {'config': text};
    }
    if (!mounted) return;
    await accept(data);
  }

  Future<void> scan() async {
    final result = await Navigator.push<Json>(context, MaterialPageRoute(builder: (_) => const PrivateScanner()));
    if (result != null && mounted) await accept(result);
  }

  Future<void> accept(Json data) async {
    if (data['gatewayPair'] is String) {
      final code = data['gatewayPair'] as String;
      final preview = data['gatewayID'] is String ? data : await engine({'op': 'gateway-preview', 'token': code});
      if (!mounted) return;
      reset();
      clientPairCode = code;
      clientPairId = preview['gatewayID'] as String? ?? preview['id'] as String?;
      notice = privateLabel(context, PrivateLabel.clientPairFound);
    } else if (data['code'] != null) {
      reset(kind: 'WireGuard');
      pairCode = data['code'] as String;
    } else {
      if (provider != 'WireGuard') reset(kind: 'WireGuard', keepClientPair: clientPairCode != null);
      secret.text = data['config'] as String;
      notice = privateLabel(context, PrivateLabel.loaded);
    }
  }

  Future<void> receive() async {
    change(() => notice = privateLabel(context, PrivateLabel.preparing));
    final data = await engine({'op': 'receive'});
    try {
      change(() {
        qr = data['code'] as String;
        notice = privateLabel(context, PrivateLabel.instructions);
      });
      while (mounted && !cancelled) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (!mounted || cancelled) return;
        final result = await engine({'op': 'poll', 'token': data['id']});
        if (result.isEmpty) continue;
        if (!mounted || cancelled) return;
        reset(kind: 'WireGuard', keepClientPair: clientPairCode != null);
        address.text = result['address'] as String;
        name.text = result['name'] as String;
        secret.text = result['config'] as String;
        notice = privateLabel(context, PrivateLabel.received);
        return;
      }
    } finally {
      await engine({'op': 'cancel', 'token': data['id']});
    }
  }

  Future<bool> confirm(String title, String detail, String button) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(privateLabel(context, PrivateLabel.cancel)),
            ),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(button)),
          ],
        ),
      ) ??
      false;

  Future<void> submit() async {
    final url = privateAddress(address.text);
    final config = secret.text.trim();
    final kind = provider!;
    if (kind != 'Tailscale' && config.isEmpty) throw const FormatException('Add your connection details first.');
    final custom = control.text.trim();
    if (custom.isNotEmpty && privateAddress(custom).scheme != 'https') {
      throw const FormatException('Use an HTTPS control server.');
    }
    if (pairCode != null) {
      if (!await confirm(
        privateLabel(context, PrivateLabel.sendQuestion),
        privateLabel(context, PrivateLabel.sendWarning),
        privateLabel(context, PrivateLabel.send),
      )) {
        return;
      }
      await engine({
        'op': 'send',
        'name': name.text.trim(),
        'config': config,
        'address': url.toString(),
        'token': pairCode,
      });
      if (mounted) {
        reset(keepClientPair: clientPairCode != null);
        notice = privateLabel(context, PrivateLabel.sent);
      }
      return;
    }
    final old = PrivateNetworks.routes[url.host];
    if (old != null &&
        old != editing &&
        !await confirm(
          privateLabel(context, PrivateLabel.replaceQuestion, old.name),
          privateLabel(context, PrivateLabel.replaceDetail, url.host),
          privateLabel(context, PrivateLabel.replace),
        )) {
      return;
    }
    final r = PrivateRoute(
      url,
      name.text.trim().isEmpty ? url.host : name.text.trim(),
      config,
      provider: kind,
      control: custom,
      state: editing?.control == custom ? editing!.state : '',
    );
    var saved = false;
    try {
      change(() => notice = privateLabel(context, PrivateLabel.starting, kind));
      await r.start();
      if (r.tail) {
        for (var i = 0; i < 120; i++) {
          if (cancelled || !mounted) return;
          final data = await engine({'op': 'status', 'token': r.token});
          if (data['ready'] == true) break;
          final link = data['url'] as String;
          if (link.isNotEmpty && Uri.tryParse(link)?.scheme == 'https') {
            change(() {
              qr = link;
              notice = privateLabel(context, PrivateLabel.approve);
            });
          }
          if (i == 119) throw const FormatException('Approval timed out. Try signing in again.');
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
      if (cancelled || !mounted) return;
      change(() {
        qr = null;
        notice = privateLabel(context, PrivateLabel.checking);
      });
      try {
        await r.probe();
      } catch (_) {
        throw const FormatException(
          'No response through the private connection. Check the server address, port and network access.',
        );
      }
      if (!mounted || cancelled) return;
      await PrivateNetworks.save(r);
      saved = true;
      if (mounted) {
        reset(keepClientPair: clientPairCode != null);
        notice = privateLabel(context, PrivateLabel.saved, r.url);
      }
    } finally {
      if (!saved) await r.stop();
    }
  }

  Widget option(IconData icon, String title, String hint, VoidCallback tap) => ListTile(
    leading: AppIcon(icon),
    title: Text(title),
    subtitle: Text(hint),
    trailing: const AppIcon(Symbols.chevron_right_rounded),
    onTap: busy ? null : tap,
  );
  Widget field(TextEditingController controller, String label, {String? hint, bool enabled = true}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: TextField(
      controller: controller,
      enabled: enabled && !busy,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder()),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pairReadyNotice = privateLabel(context, PrivateLabel.clientPairReady);
    final pairStoppedNotice = privateLabel(context, PrivateLabel.clientPairStopped);
    final canScan =
        (Platform.isIOS || Platform.isAndroid) && !PlatformDetector.isTV() && !PlatformDetector.isAutomotive();
    final kind = provider;
    return Scaffold(
      appBar: AppBar(
        title: Text(kind ?? privateLabel(context, PrivateLabel.title)),
        leading: kind != null && !busy
            ? BackButton(onPressed: () => setState(() => reset(keepClientPair: clientPairCode != null)))
            : null,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (notice != null)
                Card(
                  child: Padding(padding: const EdgeInsets.all(16), child: Text(notice!)),
                ),
              if (qr != null) ...[
                Center(
                  child: QrImageView(data: qr!, size: 224, backgroundColor: Colors.white),
                ),
                if (qr!.startsWith('https://'))
                  FilledButton(
                    onPressed: () => launchUrl(Uri.parse(qr!), mode: LaunchMode.externalApplication),
                    child: Text(privateLabel(context, PrivateLabel.login)),
                  ),
              ],
              if (busy)
                TextButton(
                  onPressed: () => setState(() {
                    cancelled = true;
                    notice = privateLabel(context, PrivateLabel.cancelling);
                  }),
                  child: Text(privateLabel(context, PrivateLabel.cancel)),
                ),
              if (PrivateNetworks.locked)
                Text(privateLabel(context, PrivateLabel.locked))
              else if (!busy && kind == null) ...[
                if (clientPairCode != null)
                  Card(
                    child: ListTile(
                      leading: const AppIcon(Symbols.tv_rounded),
                      title: Text(privateLabel(context, PrivateLabel.clientPairTitle)),
                      subtitle: Text(
                        privateLabel(
                          context,
                          PrivateLabel.clientPairCheck,
                          clientPairId == null ? 'on the device' : _pairDisplay(clientPairId!),
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: privateLabel(context, PrivateLabel.clientPairCancel),
                        onPressed: () => setState(() => reset()),
                        icon: const AppIcon(Symbols.close_rounded),
                      ),
                    ),
                  ),
                for (final r in PrivateNetworks.routes.values)
                  Card(
                    child: Column(
                      children: [
                        option(
                          Symbols.lock_rounded,
                          r.name,
                          '${r.provider} · ${r.enabled ? privateLabel(context, PrivateLabel.automatic) : privateLabel(context, PrivateLabel.paused)}\n${r.url}',
                          () =>
                              setState(() => reset(kind: r.provider, route: r, keepClientPair: clientPairCode != null)),
                        ),
                        if (widget.signIn && r.enabled)
                          Wrap(
                            children: [
                              for (final backend in ['Jellyfin', 'Emby', 'Plex'])
                                FilledButton.tonal(
                                  onPressed: () => Navigator.pop(context, (backend, r.url.toString())),
                                  child: Text(backend),
                                ),
                            ],
                          ),
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: () => work(() async {
                                final replacement = PrivateRoute.restore(r.toJson())..enabled = !r.enabled;
                                await PrivateNetworks.save(replacement);
                                if (replacement.enabled) await replacement.start();
                              }),
                              child: Text(
                                r.enabled
                                    ? privateLabel(context, PrivateLabel.pause)
                                    : privateLabel(context, PrivateLabel.resume),
                              ),
                            ),
                            if (r.enabled)
                              TextButton(
                                onPressed: () => work(() async {
                                  await r.probe();
                                  if (context.mounted) notice = privateLabel(context, PrivateLabel.success, r.provider);
                                }),
                                child: Text(privateLabel(context, PrivateLabel.test)),
                              ),
                            if (r.enabled && clientPairCode != null)
                              TextButton(
                                onPressed: () => work(() async {
                                  if (!await confirm(
                                    privateLabel(context, PrivateLabel.clientPairConfirm, r.name),
                                    '${privateLabel(context, PrivateLabel.clientPairCode, clientPairId == null ? 'shown on its screen' : _pairDisplay(clientPairId!))}\n${privateLabel(context, PrivateLabel.clientPairAccess, r.url.host)}\n${privateLabel(context, PrivateLabel.clientPairTrust)}',
                                    privateLabel(context, PrivateLabel.sendSetup),
                                  )) {
                                    return;
                                  }
                                  await r.shareWithClient(clientPairCode!);
                                  if (mounted) {
                                    setState(() => reset());
                                    notice = pairReadyNotice;
                                  }
                                }),
                                child: Text(privateLabel(context, PrivateLabel.clientPairAction)),
                              ),
                            if (r.gatewayShared)
                              TextButton(
                                onPressed: () => work(() async {
                                  await r.stopSharing();
                                  if (mounted) notice = pairStoppedNotice;
                                }),
                                child: Text(privateLabel(context, PrivateLabel.clientPairStop)),
                              ),
                            TextButton(
                              onPressed: () => work(() async {
                                if (await confirm(
                                  privateLabel(context, PrivateLabel.forgetQuestion, r.name),
                                  privateLabel(context, PrivateLabel.forgetWarning),
                                  privateLabel(context, PrivateLabel.forget),
                                )) {
                                  await PrivateNetworks.save(r, remove: true);
                                }
                              }),
                              child: Text(privateLabel(context, PrivateLabel.forget)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                Text(privateLabel(context, PrivateLabel.heading), style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(privateLabel(context, PrivateLabel.intro)),
                if (canScan)
                  option(
                    Symbols.qr_code_scanner_rounded,
                    privateLabel(context, PrivateLabel.scan),
                    privateLabel(context, PrivateLabel.scanHint),
                    () => work(scan),
                  ),
                option(
                  Symbols.folder_open_rounded,
                  privateLabel(context, PrivateLabel.open),
                  'WireGuard .conf, PNG or JPEG',
                  () => work(importFile),
                ),
                option(
                  Symbols.devices_rounded,
                  privateLabel(context, PrivateLabel.phone),
                  privateLabel(context, PrivateLabel.phoneHint),
                  () => work(receive),
                ),
                option(
                  Symbols.send_rounded,
                  privateLabel(context, PrivateLabel.another),
                  privateLabel(context, PrivateLabel.anotherHint),
                  () => work(() async {
                    final text = (await Clipboard.getData('text/plain'))?.text?.trim();
                    if (!mounted) return;
                    if (text == null || !text.startsWith('pleazyng-pair-v1:')) {
                      throw const FormatException(
                        'Copy the pairing code first, or choose Open a file or QR image and select a photo of the code.',
                      );
                    }
                    reset(kind: 'WireGuard');
                    pairCode = text;
                  }),
                ),
                option(
                  Symbols.hub_rounded,
                  privateLabel(context, PrivateLabel.tailnet),
                  privateLabel(context, PrivateLabel.tailnetHint),
                  () => setState(() => reset(kind: 'Tailscale', keepClientPair: clientPairCode != null)),
                ),
                option(
                  Symbols.link_rounded,
                  'Tailcat',
                  privateLabel(context, PrivateLabel.catHint),
                  () => setState(() => reset(kind: 'Tailcat', keepClientPair: clientPairCode != null)),
                ),
                option(
                  Symbols.tune_rounded,
                  'WireGuard',
                  privateLabel(context, PrivateLabel.edit),
                  () => setState(() => reset(kind: 'WireGuard', keepClientPair: clientPairCode != null)),
                ),
              ] else if (!busy) ...[
                if (clientPairCode != null)
                  Card(
                    child: ListTile(
                      leading: const AppIcon(Symbols.tv_rounded),
                      title: Text(privateLabel(context, PrivateLabel.clientPairWaiting)),
                      subtitle: Text(
                        privateLabel(
                          context,
                          PrivateLabel.clientPairSaved,
                          clientPairId == null ? 'shown on the device' : _pairDisplay(clientPairId!),
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: privateLabel(context, PrivateLabel.clientPairCancel),
                        onPressed: () => setState(() => reset()),
                        icon: const AppIcon(Symbols.close_rounded),
                      ),
                    ),
                  ),
                Text(
                  pairCode != null ? privateLabel(context, PrivateLabel.newSetup) : 'Always use $kind for this server',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  pairCode != null
                      ? privateLabel(context, PrivateLabel.fresh)
                      : privateLabel(context, PrivateLabel.check),
                ),
                field(
                  address,
                  privateLabel(context, PrivateLabel.address),
                  hint: 'http://10.0.0.2:8096',
                  enabled: editing == null,
                ),
                field(name, privateLabel(context, PrivateLabel.name), hint: privateLabel(context, PrivateLabel.home)),
                if (kind == 'Tailscale')
                  field(control, privateLabel(context, PrivateLabel.control), hint: 'https://headscale.example.org')
                else ...[
                  if (kind == 'WireGuard' && canScan)
                    OutlinedButton(
                      onPressed: () => work(scan),
                      child: Text(privateLabel(context, PrivateLabel.scanWire)),
                    ),
                  if (kind == 'WireGuard')
                    OutlinedButton(
                      onPressed: () => work(importFile),
                      child: Text(privateLabel(context, PrivateLabel.choose)),
                    ),
                  if (secret.text.isEmpty || reveal)
                    TextField(
                      controller: secret,
                      minLines: 3,
                      maxLines: 10,
                      autocorrect: false,
                      enableSuggestions: false,
                      enableIMEPersonalizedLearning: false,
                      decoration: InputDecoration(
                        labelText: kind == 'WireGuard'
                            ? privateLabel(context, PrivateLabel.config)
                            : privateLabel(context, PrivateLabel.catAddress),
                        border: const OutlineInputBorder(),
                      ),
                    )
                  else
                    ListTile(
                      leading: const AppIcon(Symbols.lock_rounded),
                      title: Text(privateLabel(context, PrivateLabel.hidden)),
                    ),
                  TextButton(
                    onPressed: () => setState(() => reveal = !reveal),
                    child: Text(
                      reveal ? privateLabel(context, PrivateLabel.hide) : privateLabel(context, PrivateLabel.show),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => work(submit),
                  icon: AppIcon(pairCode != null ? Symbols.send_rounded : Symbols.lock_rounded),
                  label: Text(
                    pairCode != null
                        ? privateLabel(context, PrivateLabel.sendSetup)
                        : privateLabel(context, PrivateLabel.save),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
