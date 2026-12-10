import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../i18n/strings.g.dart';
import '../../lending/overdrive_account.dart';
import '../../lending/overdrive_circulation.dart';
import '../../services/plezy_server.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../utils/dialogs.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../settings/services_settings_screen.dart';
import '../sources/source_widgets.dart';
import 'overdrive_partner_screen.dart';

enum _LibrarySection { catalog, loans, holds }

/// Patrons authorize on the provider's page. Partner tokens and reserve IDs
/// belong to a separate advanced route, not the ordinary borrowing journey.
class OverDriveLoansScreen extends StatefulWidget {
  const OverDriveLoansScreen({super.key});
  @override
  State<OverDriveLoansScreen> createState() => _OverDriveLoansScreenState();
}

class _OverDriveLoansScreenState extends State<OverDriveLoansScreen> {
  final _search = TextEditingController();
  OverDriveAccount? _account;
  OverDriveCirculation? _client;
  OverDriveAuthorization? _authorization;
  SourceController? _owner;
  int? _epoch;
  String? _relay;
  int _revision = 0;
  List<OverDriveLibrary> _libraries = const [];
  OverDriveLibrary? _selected;
  List<OverDriveLoan> _loans = const [];
  List<OverDriveHold> _holds = const [];
  OverDriveCatalogPage? _catalog;
  _LibrarySection _section = _LibrarySection.catalog;
  String? _format;
  bool _availableOnly = false, _busy = false;
  Object? _error;

  bool get _valid => mounted && _owner?.current(_epoch ?? -1) == true && _owner?.blocked == false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = context.watch<SourceController>();
    if (!identical(_owner, owner) || _epoch != owner.generation || _relay != configuredUserRelayBaseUrl) {
      _reset();
      _owner = owner;
      _epoch = owner.generation;
      _relay = configuredUserRelayBaseUrl;
      final revision = _revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_valid && revision == _revision) unawaited(_initialize());
      });
    }
  }

  void _reset() {
    _revision++;
    _client?.close();
    _account?.close();
    _client = null;
    _account = null;
    _authorization = null;
    _libraries = const [];
    _selected = null;
    _loans = const [];
    _holds = const [];
    _catalog = null;
    _busy = false;
    _error = null;
    _section = _LibrarySection.catalog;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!_valid || _busy) return;
    final revision = _revision;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (_valid && revision == _revision) {
        setState(() {
          _error = error;
          if (_client != null && _account?.signedIn != true) {
            _client?.close();
            _client = null;
            _catalog = null;
            _loans = const [];
            _holds = const [];
          }
        });
      }
    } finally {
      if (_valid && revision == _revision) setState(() => _busy = false);
    }
  }

  Future<void> _initialize() => _run(() async {
    final relay = _relay, owner = _owner!, epoch = _epoch!;
    if (relay == null || owner.profileId == null) return;
    _account?.close();
    final account = OverDriveAccount(
      repository: owner.repository,
      profile: owner.profileId!,
      relay: relay,
      valid: () => _valid && owner.current(epoch),
    );
    _account = account;
    await account.restore();
    if (!_valid || !identical(_account, account)) return;
    if (account.signedIn) {
      _attach(account);
      await _load();
    } else {
      final libraries = await account.libraries();
      if (_valid && identical(_account, account)) {
        setState(() {
          _libraries = libraries;
          _selected = libraries.firstOrNull;
        });
      }
    }
  });

  void _attach(OverDriveAccount account) {
    _client?.close();
    _client = OverDriveCirculation.authenticated(account.token, integration: account.library!.integration);
  }

  Future<void> _signIn() => _run(() async {
    final account = _account, library = _selected;
    if (account == null || library == null) return;
    final authorization = await account.begin(library);
    if (!_valid || !identical(account, _account)) return;
    setState(() => _authorization = authorization);
    try {
      await account.finish(authorization);
      if (!_valid || !identical(account, _account) || !identical(_authorization, authorization)) return;
      setState(() {
        _authorization = null;
        _attach(account);
      });
      await _load();
    } on SourceException {
      if (identical(_authorization, authorization)) rethrow;
    } finally {
      if (_valid && identical(_authorization, authorization)) setState(() => _authorization = null);
    }
  });

  Future<void> _cancelSignIn() async {
    final account = _account, authorization = _authorization;
    if (account == null || authorization == null) return;
    setState(() => _authorization = null);
    try {
      await account.cancel(authorization);
    } on Object catch (error) {
      if (_valid && identical(account, _account)) setState(() => _error = error);
    }
  }

  Future<void> _signOut() => _run(() async {
    final account = _account;
    if (account == null) return;
    _client?.close();
    setState(() {
      _client = null;
      _catalog = null;
      _loans = const [];
      _holds = const [];
    });
    await account.signOut();
    final libraries = await account.libraries();
    if (_valid && identical(account, _account)) {
      setState(() {
        _libraries = libraries;
        _selected = libraries.firstOrNull;
      });
    }
  });

  Future<void> _load({bool more = false, bool previousPage = false}) async {
    final client = _client;
    if (client == null) return;
    switch (_section) {
      case _LibrarySection.catalog:
        final offset = previousPage
            ? ((_catalog?.offset ?? 0) - 25).clamp(0, 100000)
            : more
            ? (_catalog?.offset ?? 0) + 25
            : 0;
        final page = await client.search(
          _search.text.trim(),
          offset: offset,
          format: _format,
          availableOnly: _availableOnly,
        );
        if (!_valid || !identical(client, _client)) return;
        setState(() => _catalog = page);
      case _LibrarySection.loans:
        final loans = await client.checkouts(metadata: true);
        if (_valid && identical(client, _client)) setState(() => _loans = loans);
      case _LibrarySection.holds:
        final holds = await client.holds();
        if (_valid && identical(client, _client)) setState(() => _holds = holds);
    }
  }

  Future<void> _borrow(String id, String title, {bool readyHold = false}) async {
    final client = _client;
    if (client == null || _busy) return;
    final accepted = await showConfirmDialog(
      context,
      title: t.lending.overdriveBorrow,
      message: title,
      confirmText: t.lending.overdriveBorrow,
    );
    if (!accepted || !_valid || !identical(client, _client)) return;
    await _run(() async {
      if (!readyHold && !await client.available(id)) {
        if (mounted && _valid) showSnackBar(context, t.lending.overdriveUnavailableTitle);
        return;
      }
      await client.borrow(id);
      if (!_valid || !identical(client, _client)) return;
      setState(() => _section = _LibrarySection.loans);
      await _load();
    });
  }

  Future<void> _placeHold(OverDriveTitle title) async {
    final client = _client;
    if (client == null || _busy) return;
    final accepted = await showConfirmDialog(
      context,
      title: t.lending.overdrivePlaceHold,
      message: '${title.title}\n\n${t.lending.overdriveNoEmailHelp}',
      confirmText: t.lending.overdrivePlaceHold,
    );
    if (!accepted || !_valid || !identical(client, _client)) return;
    await _run(() async {
      await client.placeHold(title.id);
      if (!_valid || !identical(client, _client)) return;
      setState(() => _section = _LibrarySection.holds);
      await _load();
    });
  }

  Future<void> _remove(String title, String label, Future<void> Function() action) async {
    if (_busy) return;
    final revision = _revision;
    final accepted = await showConfirmDialog(context, title: label, message: title, confirmText: label);
    if (!accepted || !_valid || revision != _revision) return;
    await _run(() async {
      await action();
      if (_valid && revision == _revision) await _load();
    });
  }

  Future<void> _open(Uri url) async {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw const SourceException(SourceFailure.unavailable);
    }
  }

  Future<void> _settings() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ServicesSettingsScreen(optionsOnly: true)));
    if (!mounted) return;
    setState(() {
      _reset();
      _relay = configuredUserRelayBaseUrl;
    });
    await _initialize();
  }

  @override
  void dispose() {
    _reset();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusedScrollScaffold(
    title: Text(t.lending.overdrive),
    slivers: [
      SliverToBoxAdapter(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (_error case final error?) SourceErrorMessage(message: sourceFailureText(error)),
                  if (_client == null) ..._signInContent() else ..._libraryContent(),
                  const SizedBox(height: 24),
                  if (_authorization == null)
                    ExpansionTile(
                      title: Text(t.lending.overdrivePartnerTools),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.lending.overdrivePartnerHelp),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: _busy
                                    ? null
                                    : () => Navigator.of(
                                        context,
                                      ).push(MaterialPageRoute<void>(builder: (_) => const OverDrivePartnerScreen())),
                                child: Text(t.common.connect),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  List<Widget> _signInContent() {
    final authorization = _authorization;
    if (authorization != null) {
      return [
        Text(t.lending.overdriveAuthorize),
        const SizedBox(height: 16),
        Center(
          child: QrImageView(data: authorization.url.toString(), size: 224, backgroundColor: Colors.white),
        ),
        Wrap(
          spacing: 12,
          children: [
            FilledButton(
              onPressed: () async {
                try {
                  await _open(authorization.url);
                } on Object catch (error) {
                  if (_valid) setState(() => _error = error);
                }
              },
              child: Text(t.lending.overdriveOpenSignIn),
            ),
            TextButton(onPressed: _cancelSignIn, child: Text(t.common.cancel)),
          ],
        ),
      ];
    }
    return [
      Text(t.lending.overdriveSignInHelp),
      const SizedBox(height: 16),
      if (_relay == null) ...[
        Text(t.lending.overdriveRelayRequired),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _busy ? null : _settings, child: Text(t.connectorBrowser.settings)),
      ] else if (_libraries.isEmpty) ...[
        if (!_busy) Text(t.lending.overdriveUnavailable),
        OutlinedButton(onPressed: _busy ? null : _initialize, child: Text(t.common.retry)),
      ] else ...[
        DropdownButtonFormField<OverDriveLibrary>(
          initialValue: _selected,
          isExpanded: true,
          decoration: InputDecoration(labelText: t.lending.overdriveChooseLibrary),
          items: [for (final library in _libraries) DropdownMenuItem(value: library, child: Text(library.name))],
          onChanged: _busy ? null : (library) => setState(() => _selected = library),
        ),
        if (_selected?.integration == true) Text(t.lending.overdriveIntegration),
        const SizedBox(height: 12),
        FilledButton(onPressed: _busy || _selected == null ? null : _signIn, child: Text(t.lending.overdriveSignIn)),
      ],
    ];
  }

  List<Widget> _libraryContent() => [
    Text(_account!.library!.name, style: Theme.of(context).textTheme.titleLarge),
    if (_account!.library!.integration) Text(t.lending.overdriveIntegration),
    const SizedBox(height: 8),
    Text(t.lending.overdriveFulfillment),
    Wrap(
      spacing: 8,
      children: [
        OutlinedButton(onPressed: _busy ? null : () => _run(_load), child: Text(t.fileSources.refresh)),
        TextButton(onPressed: _busy ? null : _signOut, child: Text(t.common.logout)),
      ],
    ),
    const SizedBox(height: 12),
    Wrap(
      spacing: 8,
      children: [
        for (final section in _LibrarySection.values)
          ChoiceChip(
            label: Text(switch (section) {
              _LibrarySection.catalog => t.lending.overdriveCatalog,
              _LibrarySection.loans => t.lending.overdriveLoans,
              _LibrarySection.holds => t.lending.overdriveHolds,
            }),
            selected: _section == section,
            onSelected: _busy
                ? null
                : (_) {
                    setState(() => _section = section);
                    unawaited(_run(_load));
                  },
          ),
      ],
    ),
    const SizedBox(height: 16),
    if (_section == _LibrarySection.catalog) ...[
      TextField(
        controller: _search,
        enabled: !_busy,
        maxLength: 500,
        decoration: InputDecoration(labelText: t.lending.search, counterText: ''),
        onSubmitted: (_) => _run(_load),
      ),
      DropdownButtonFormField<String>(
        initialValue: _format ?? '',
        isExpanded: true,
        items: [
          DropdownMenuItem(value: '', child: Text(t.lending.overdriveAllFormats)),
          DropdownMenuItem(value: 'ebook-overdrive', child: Text(t.fileSources.ebooks)),
          DropdownMenuItem(value: 'audiobook-overdrive', child: Text(t.fileSources.audiobooks)),
          DropdownMenuItem(value: 'magazine-overdrive', child: Text(t.fileSources.magazines)),
        ],
        onChanged: _busy
            ? null
            : (value) {
                setState(() => _format = value == '' ? null : value);
                unawaited(_run(_load));
              },
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(t.lending.overdriveAvailableOnly),
        value: _availableOnly,
        onChanged: _busy
            ? null
            : (value) {
                setState(() => _availableOnly = value);
                unawaited(_run(_load));
              },
      ),
      FilledButton(onPressed: _busy ? null : () => _run(_load), child: Text(t.common.search)),
      for (final title in _catalog?.titles ?? const <OverDriveTitle>[]) _title(title),
      if ((_catalog?.offset ?? 0) > 0)
        OutlinedButton(
          onPressed: _busy ? null : () => _run(() => _load(previousPage: true)),
          child: Text(t.fileSources.previousPage),
        ),
      if (_catalog?.more == true)
        OutlinedButton(
          onPressed: _busy ? null : () => _run(() => _load(more: true)),
          child: Text(t.fileSources.nextPage),
        ),
      if (!_busy && _catalog?.titles.isEmpty == true) Text(t.lending.empty),
    ],
    if (_section == _LibrarySection.loans) ...[
      if (!_busy && _loans.isEmpty) Text(t.lending.empty),
      for (final loan in _loans) _loan(loan),
    ],
    if (_section == _LibrarySection.holds) ...[
      if (!_busy && _holds.isEmpty) Text(t.lending.empty),
      for (final hold in _holds) _hold(hold),
    ],
  ];

  Widget _entry(String title, String subtitle, List<Widget> actions, {Uri? cover}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cover != null) ...[
          Image.network(
            cover.toString(),
            width: 56,
            height: 84,
            cacheWidth: 112,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox(width: 56, height: 84),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (subtitle.isNotEmpty) Text(subtitle),
              Wrap(spacing: 8, children: actions),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _title(OverDriveTitle title) =>
      _entry(title.title, [title.author, title.formats.join(' · ')].where((s) => s.isNotEmpty).join('\n'), [
        FilledButton(
          onPressed: _busy ? null : () => _borrow(title.id, title.title),
          child: Text(t.lending.overdriveBorrow),
        ),
        OutlinedButton(onPressed: _busy ? null : () => _placeHold(title), child: Text(t.lending.overdrivePlaceHold)),
      ], cover: title.cover);

  Widget _loan(OverDriveLoan loan) {
    final client = _client!, title = loan.title ?? t.lending.overdriveBorrowedTitle;
    return _entry(
      title,
      t.fileSources.issueLoanUntil(date: MaterialLocalizations.of(context).formatMediumDate(loan.expires.toLocal())),
      [
        if (loan.fulfillment != null)
          FilledButton(
            onPressed: _busy || !loan.expires.isAfter(DateTime.now())
                ? null
                : () => _run(() async {
                    final target = await client.fulfill(loan);
                    if (_valid && identical(client, _client)) await _open(target);
                  }),
            child: Text(t.lending.overdriveGetBook),
          ),
        if (loan.returnable)
          TextButton(
            onPressed: _busy ? null : () => _remove(title, t.lending.returnLoan, () => client.returnLoan(loan)),
            child: Text(t.lending.returnLoan),
          ),
      ],
      cover: loan.metadata?.cover,
    );
  }

  Widget _hold(OverDriveHold hold) {
    final client = _client!, title = hold.metadata?.title ?? t.lending.overdriveHeldTitle;
    return _entry(
      title,
      [
        if (hold.ready) t.lending.overdriveReady,
        if (hold.position != null) t.lending.overdrivePosition(position: hold.position!),
        if (hold.waitDays != null) t.lending.overdriveWait(days: hold.waitDays!),
      ].join('\n'),
      [
        if (hold.ready)
          FilledButton(
            onPressed: _busy ? null : () => _borrow(hold.id, title, readyHold: true),
            child: Text(t.lending.overdriveBorrow),
          ),
        if (hold.removable)
          TextButton(
            onPressed: _busy
                ? null
                : () => _remove(title, t.lending.overdriveRemoveHold, () => client.removeHold(hold)),
            child: Text(t.lending.overdriveRemoveHold),
          ),
      ],
      cover: hold.metadata?.cover,
    );
  }
}
