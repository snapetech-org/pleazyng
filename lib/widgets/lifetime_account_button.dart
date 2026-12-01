import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/focusable_button.dart';
import '../i18n/strings.g.dart';
import 'app_icon.dart';
import '../services/supporter/lifetime_account_client.dart';
import '../services/supporter/supporter_service.dart';

Future<void> showLifetimeAccountDialog(BuildContext context, SupporterService service) async {
  final account = service.lifetimeAccount;
  if (account == null) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _LifetimeAccountDialog(account: account, service: service),
  );
}

class LifetimeAccountButton extends StatelessWidget {
  const LifetimeAccountButton({super.key, required this.service});

  final SupporterService service;

  @override
  Widget build(BuildContext context) {
    final account = service.lifetimeAccount;
    if (account == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) {
        if (!account.available) return const SizedBox.shrink();
        void open() => showLifetimeAccountDialog(context, service);
        return FocusableButton(
          onPressed: open,
          child: TextButton.icon(
            onPressed: open,
            icon: const AppIcon(Symbols.account_circle_rounded),
            label: Text(t.appAccess.accountTitle),
          ),
        );
      },
    );
  }
}

class _LifetimeAccountDialog extends StatefulWidget {
  const _LifetimeAccountDialog({required this.account, required this.service});

  final LifetimeAccountClient account;
  final SupporterService service;

  @override
  State<_LifetimeAccountDialog> createState() => _LifetimeAccountDialogState();
}

class _LifetimeAccountDialogState extends State<_LifetimeAccountDialog> {
  final _handle = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _creating = false;
  bool _hidePassword = true;
  String? _message;
  bool _error = false;

  Future<void> _run(Future<void> Function() action, {String? success, bool importing = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _error = false;
    });
    try {
      await action();
      if (mounted) _message = success;
    } on LifetimeAccountFailure catch (error) {
      _error = true;
      _message = switch (error.reason) {
        LifetimeAccountError.invalid => t.appAccess.accountInvalid,
        LifetimeAccountError.conflict =>
          importing ? t.appAccess.accountClaimConflict : t.appAccess.accountNameUnavailable,
        LifetimeAccountError.unavailable => t.appAccess.accountUnavailable,
        LifetimeAccountError.noPurchase => t.appAccess.accountNoPurchase,
        LifetimeAccountError.signedOut => t.appAccess.accountSignedOut,
      };
    } on Exception {
      _error = true;
      _message = t.appAccess.accountUnavailable;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() async {
    await _run(() => widget.account.signIn(_handle.text, _password.text, create: _creating));
    if (mounted && widget.account.signedIn) _password.clear();
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.appAccess.accountDelete),
        content: Text(t.appAccess.accountDeleteConfirm),
        actions: [
          _action(t.common.cancel, () => Navigator.pop(context, false)),
          _action(t.appAccess.accountDelete, () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (confirm == true && mounted) await _run(() => widget.account.signOut(delete: true));
  }

  Widget _action(String label, VoidCallback? action) => FocusableButton(
    onPressed: action,
    child: TextButton(onPressed: action, child: Text(label)),
  );

  @override
  void dispose() {
    _handle.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) {
        return AlertDialog(
          scrollable: true,
          title: Text(t.appAccess.accountTitle),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (account.signedIn) ...[
                  Text(t.appAccess.accountSignedIn(handle: account.handle!)),
                  const SizedBox(height: 8),
                  Text(account.owned ? t.appAccess.accountOwned : t.appAccess.accountNoUnlock),
                  _action(t.appAccess.accountRefresh, _busy ? null : () => _run(() => account.refresh(force: true))),
                  if (account.canImport)
                    _action(
                      t.appAccess.accountLinkPurchase,
                      _busy
                          ? null
                          : () => _run(
                              widget.service.linkLifetimeStorePurchase,
                              success: t.appAccess.accountOwned,
                              importing: true,
                            ),
                    ),
                  _action(
                    t.appAccess.accountCopyId,
                    _busy
                        ? null
                        : () => _run(
                            () => Clipboard.setData(ClipboardData(text: account.accountId!)),
                            success: t.appAccess.accountIdCopied,
                          ),
                  ),
                  _action(t.appAccess.accountSignOut, _busy ? null : () => _run(account.signOut)),
                  _action(t.appAccess.accountDelete, _busy ? null : _delete),
                ] else ...[
                  Text(t.appAccess.accountDescription),
                  const SizedBox(height: 12),
                  AutofillGroup(
                    child: Column(
                      children: [
                        TextField(
                          controller: _handle,
                          enabled: !_busy,
                          autofillHints: const [AutofillHints.username],
                          autocorrect: false,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(labelText: t.appAccess.accountName),
                        ),
                        TextField(
                          controller: _password,
                          enabled: !_busy,
                          autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
                          obscureText: _hidePassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          onSubmitted: (_) => _signIn(),
                          decoration: InputDecoration(
                            labelText: t.appAccess.accountPassphrase,
                            suffixIcon: IconButton(
                              tooltip: _hidePassword
                                  ? t.appAccess.accountShowPassword
                                  : t.appAccess.accountHidePassword,
                              onPressed: _busy ? null : () => setState(() => _hidePassword = !_hidePassword),
                              icon: Icon(_hidePassword ? Symbols.visibility_rounded : Symbols.visibility_off_rounded),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_creating) Text(t.appAccess.accountRules),
                  _action(_creating ? t.appAccess.accountCreate : t.appAccess.accountSignIn, _busy ? null : _signIn),
                  _action(
                    _creating ? t.appAccess.accountSignIn : t.appAccess.accountCreate,
                    _busy
                        ? null
                        : () => setState(() {
                            _creating = !_creating;
                            _message = null;
                          }),
                  ),
                ],
                if (_busy) const LinearProgressIndicator(),
                if (_message case final message?)
                  Semantics(
                    liveRegion: true,
                    child: Text(message, style: _error ? TextStyle(color: Theme.of(context).colorScheme.error) : null),
                  ),
              ],
            ),
          ),
          actions: [_action(t.common.close, _busy ? null : () => Navigator.pop(context))],
        );
      },
    );
  }
}
