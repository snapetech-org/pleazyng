import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../i18n/strings.g.dart';
import '../../lending/overdrive_circulation.dart';
import '../../sources/source_controller.dart';
import '../../sources/source_models.dart';
import '../../utils/dialogs.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../sources/source_widgets.dart';

class OverDrivePartnerScreen extends StatefulWidget {
  const OverDrivePartnerScreen({super.key});

  @override
  State<OverDrivePartnerScreen> createState() => _OverDrivePartnerScreenState();
}

class _OverDrivePartnerScreenState extends State<OverDrivePartnerScreen> {
  final _token = TextEditingController();
  final _reserveId = TextEditingController();
  OverDriveCirculation? _client;
  SourceController? _owner;
  int? _epoch;
  List<OverDriveLoan> _loans = const [];
  bool _busy = false;
  bool _integration = false;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = context.watch<SourceController>();
    if (!identical(owner, _owner) || owner.generation != _epoch || owner.blocked) {
      _endSession();
      _owner = owner;
      _epoch = owner.generation;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _client != null) return;
        _token.clear();
        _reserveId.clear();
      });
    }
  }

  void _endSession() {
    _client?.close();
    _client = null;
    _loans = const [];
    _busy = false;
    _error = null;
  }

  bool _active(OverDriveCirculation client) =>
      mounted && identical(_client, client) && _owner?.current(_epoch ?? -1) == true && _owner?.blocked == false;

  Future<void> _connect() async {
    if (_busy || _client != null) return;
    try {
      _owner!.requireSession(_epoch!);
      final client = OverDriveCirculation(_token.text.trim(), integration: _integration);
      _token.clear();
      setState(() => _client = client);
      await _run(client, () => _refresh(client));
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _refresh(OverDriveCirculation client) async {
    final loans = await client.checkouts();
    if (_active(client)) setState(() => _loans = loans);
  }

  Future<void> _run(OverDriveCirculation client, Future<void> Function() action) async {
    if (_busy || !_active(client)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (_active(client)) setState(() => _error = error);
    } finally {
      if (_active(client)) setState(() => _busy = false);
    }
  }

  Future<void> _borrow(OverDriveCirculation client) async {
    final id = _reserveId.text.trim();
    if (!OverDriveCirculation.isReserveId(id)) {
      setState(() => _error = const SourceException(SourceFailure.invalidData));
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: t.fileSources.borrowIssue,
      message: id,
      confirmText: t.fileSources.borrowIssue,
    );
    if (!confirmed || !_active(client)) return;
    await _run(client, () async {
      await client.borrow(id);
      if (!_active(client)) return;
      _reserveId.clear();
      await _refresh(client);
    });
  }

  Future<void> _returnLoan(OverDriveCirculation client, OverDriveLoan loan) async {
    final label = t.lending.returnLoan;
    final confirmed = await showConfirmDialog(
      context,
      title: label,
      message: loan.title ?? loan.reserveId,
      confirmText: label,
    );
    if (!confirmed || !_active(client)) return;
    await _run(client, () async {
      await client.returnLoan(loan);
      if (_active(client)) {
        setState(() => _loans = _loans.where((other) => other.reserveId != loan.reserveId).toList());
        await _refresh(client);
      }
    });
  }

  @override
  void dispose() {
    _client?.close();
    _token.dispose();
    _reserveId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;
    return FocusedScrollScaffold(
      title: Text(t.lending.overdrivePartnerTools),
      slivers: [
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.lending.overdrivePartnerHelp),
                    const SizedBox(height: 16),
                    if (_busy) const LinearProgressIndicator(),
                    if (_error case final error?) SourceErrorMessage(message: sourceFailureText(error)),
                    if (client == null) ...[
                      TextField(
                        controller: _token,
                        obscureText: true,
                        enableSuggestions: false,
                        autocorrect: false,
                        maxLength: 4096,
                        decoration: InputDecoration(labelText: t.lending.patronAccessToken, counterText: ''),
                        onSubmitted: (_) => _connect(),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t.lending.useIntegrationPatronApi),
                        value: _integration,
                        onChanged: (value) => setState(() => _integration = value),
                      ),
                      FilledButton(
                        onPressed: _owner?.blocked == false ? _connect : null,
                        child: Text(t.common.connect),
                      ),
                    ] else ...[
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: _busy ? null : () => _run(client, () => _refresh(client)),
                            child: Text(t.fileSources.refresh),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _endSession();
                              _token.clear();
                              _reserveId.clear();
                            }),
                            child: Text(t.common.logout),
                          ),
                        ],
                      ),
                      TextField(
                        controller: _reserveId,
                        enabled: !_busy,
                        maxLength: 36,
                        decoration: InputDecoration(labelText: t.lending.reserveId, counterText: ''),
                        onSubmitted: (_) => _borrow(client),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _busy ? null : () => _borrow(client),
                        child: Text(t.fileSources.borrowIssue),
                      ),
                      const SizedBox(height: 24),
                      if (_loans.isEmpty && !_busy && _error == null) Text(t.lending.empty),
                      for (final loan in _loans) _loanTile(client, loan),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _loanTile(OverDriveCirculation client, OverDriveLoan loan) {
    final date = MaterialLocalizations.of(context).formatMediumDate(loan.expires.toLocal());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(loan.title ?? loan.reserveId, style: Theme.of(context).textTheme.titleMedium),
          Text(t.fileSources.issueLoanUntil(date: date)),
          Wrap(
            spacing: 8,
            children: [
              if (loan.fulfillment != null)
                OutlinedButton(
                  onPressed: _busy || !loan.expires.isAfter(DateTime.now())
                      ? null
                      : () => _run(client, () async {
                          final url = await client.fulfill(loan);
                          if (_active(client) && !await launchUrl(url, mode: LaunchMode.externalApplication)) {
                            throw const SourceException(SourceFailure.unavailable);
                          }
                        }),
                  child: Text(t.lending.continueService),
                ),
              if (loan.returnable)
                TextButton(
                  onPressed: _busy ? null : () => _returnLoan(client, loan),
                  child: Text(t.lending.returnLoan),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
