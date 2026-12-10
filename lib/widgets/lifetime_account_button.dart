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

enum _AccountSecurityAction { recovery, password, others, all }

class _AccountSecurityDialog extends StatefulWidget {
  const _AccountSecurityDialog({required this.account, required this.action});

  final LifetimeAccountClient account;
  final _AccountSecurityAction action;

  @override
  State<_AccountSecurityDialog> createState() => _AccountSecurityDialogState();
}

class _AccountSecurityDialogState extends State<_AccountSecurityDialog> {
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  String? _error;

  String get _title => switch (widget.action) {
    _AccountSecurityAction.recovery => t.appAccess.accountRecoveryGenerate,
    _AccountSecurityAction.password => t.appAccess.accountPasswordChange,
    _AccountSecurityAction.others => t.appAccess.accountRevokeOthers,
    _AccountSecurityAction.all => t.appAccess.accountRevokeAll,
  };

  Future<void> _submit() async {
    if (_busy) return;
    if (widget.action == _AccountSecurityAction.password && _password.text != _confirmation.text) {
      setState(() => _error = t.appAccess.accountPasswordMismatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      String? code;
      switch (widget.action) {
        case _AccountSecurityAction.recovery:
          code = await widget.account.replaceRecoveryCode(_current.text);
        case _AccountSecurityAction.password:
          code = await widget.account.changePassword(_current.text, _password.text);
        case _AccountSecurityAction.others:
          await widget.account.revokeSessions(_current.text, all: false);
        case _AccountSecurityAction.all:
          await widget.account.revokeSessions(_current.text, all: true);
      }
      if (mounted) Navigator.pop(context, code ?? '');
    } on LifetimeAccountFailure catch (error) {
      _error = switch (error.reason) {
        LifetimeAccountError.invalid => t.appAccess.accountSecurityInvalid,
        LifetimeAccountError.signedOut => t.appAccess.accountSignedOut,
        _ => t.appAccess.accountUnavailable,
      };
    } on Exception {
      _error = t.appAccess.accountUnavailable;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController controller, String label, {bool last = false, bool newPassword = false}) =>
      TextField(
        controller: controller,
        enabled: !_busy,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: [newPassword ? AutofillHints.newPassword : AutofillHints.password],
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        onSubmitted: last ? (_) => _submit() : null,
        decoration: InputDecoration(labelText: label),
      );

  Widget _action(String label, VoidCallback? onPressed) => FocusableButton(
    onPressed: onPressed,
    child: TextButton(onPressed: onPressed, child: Text(label)),
  );

  @override
  Widget build(BuildContext context) {
    final changing = widget.action == _AccountSecurityAction.password;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(_title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: AutofillGroup(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(switch (widget.action) {
                  _AccountSecurityAction.password => t.appAccess.accountPasswordChangeHelp,
                  _AccountSecurityAction.recovery => t.appAccess.accountRecoveryGenerateHelp,
                  _ => t.appAccess.accountSessionsHelp,
                }),
                _field(_current, t.appAccess.accountCurrentPassphrase, last: !changing),
                if (changing) ...[
                  _field(_password, t.appAccess.accountNewPassphrase, newPassword: true),
                  _field(_confirmation, t.appAccess.accountConfirmPassphrase, newPassword: true, last: true),
                ],
                if (_busy) const LinearProgressIndicator(),
                if (_error case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          _action(t.common.cancel, _busy ? null : () => Navigator.pop(context)),
          _action(_title, _busy ? null : _submit),
        ],
      ),
    );
  }
}

class _RecoveryCodeDialog extends StatefulWidget {
  const _RecoveryCodeDialog({required this.handle, required this.code});

  final String handle;
  final String code;

  @override
  State<_RecoveryCodeDialog> createState() => _RecoveryCodeDialogState();
}

class _RecoveryCodeDialogState extends State<_RecoveryCodeDialog> {
  bool _copied = false;
  bool _copyFailed = false;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: '${widget.handle}\n${widget.code}'));
      if (mounted) {
        setState(() {
          _copied = true;
          _copyFailed = false;
        });
      }
    } on Exception {
      if (mounted) setState(() => _copyFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(t.appAccess.accountRecoverySaveTitle),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.appAccess.accountRecoverySaveHelp),
          const SizedBox(height: 12),
          SelectableText(widget.handle),
          const SizedBox(height: 8),
          SelectableText(widget.code),
          if (_copied) Semantics(liveRegion: true, child: Text(t.appAccess.accountRecoveryCopied)),
          if (_copyFailed) Text(t.appAccess.accountUnavailable),
        ],
      ),
    ),
    actions: [
      FocusableButton(
        onPressed: _copy,
        child: TextButton(onPressed: _copy, child: Text(t.appAccess.accountRecoveryCopy)),
      ),
      FocusableButton(
        onPressed: () => Navigator.pop(context),
        child: TextButton(onPressed: () => Navigator.pop(context), child: Text(t.appAccess.accountRecoverySaved)),
      ),
    ],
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
  final _recovery = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  bool _creating = false;
  bool _recovering = false;
  bool _hidePassword = true;
  String? _message;
  bool _error = false;

  Future<void> _run(
    Future<void> Function() action, {
    String? success,
    bool importing = false,
    String? invalidMessage,
  }) async {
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
        LifetimeAccountError.invalid => invalidMessage ?? t.appAccess.accountInvalid,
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
    if ((_creating || _recovering) && _password.text != _confirmation.text) {
      setState(() {
        _error = true;
        _message = t.appAccess.accountPasswordMismatch;
      });
      return;
    }
    String? code;
    await _run(() async {
      code = _recovering
          ? await widget.account.recover(_handle.text, _recovery.text, _password.text)
          : await widget.account.signIn(_handle.text, _password.text, create: _creating);
    }, invalidMessage: _recovering ? t.appAccess.accountRecoveryInvalid : null);
    if (mounted && widget.account.signedIn) {
      _password.clear();
      _confirmation.clear();
      _recovery.clear();
      if (code != null) await _showRecoveryCode(code!);
    }
  }

  Future<void> _showRecoveryCode(String code) async {
    final handle = widget.account.handle;
    if (handle == null) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _RecoveryCodeDialog(handle: handle, code: code),
    );
  }

  Future<void> _security(_AccountSecurityAction action) async {
    final code = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AccountSecurityDialog(account: widget.account, action: action),
    );
    if (!mounted || code == null) return;
    if (code.isNotEmpty && widget.account.signedIn) await _showRecoveryCode(code);
    if (!mounted) return;
    if (action == _AccountSecurityAction.password || action == _AccountSecurityAction.others) {
      setState(() {
        _error = false;
        _message = action == _AccountSecurityAction.password
            ? t.appAccess.accountPasswordChanged
            : t.appAccess.accountSessionsRevoked;
      });
    }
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
    _recovery.dispose();
    _confirmation.dispose();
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
                  Text(
                    account.owned
                        ? t.appAccess.accountOwned
                        : account.accessConfirmed
                        ? t.appAccess.accountNoUnlock
                        : t.appAccess.accountAccessPending,
                  ),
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
                  if (account.accountSecurity)
                    ExpansionTile(
                      title: Text(t.appAccess.accountSecurity),
                      children: [
                        _action(
                          t.appAccess.accountRecoveryGenerate,
                          _busy ? null : () => _security(_AccountSecurityAction.recovery),
                        ),
                        _action(
                          t.appAccess.accountPasswordChange,
                          _busy ? null : () => _security(_AccountSecurityAction.password),
                        ),
                        _action(
                          t.appAccess.accountRevokeOthers,
                          _busy ? null : () => _security(_AccountSecurityAction.others),
                        ),
                        _action(
                          t.appAccess.accountRevokeAll,
                          _busy ? null : () => _security(_AccountSecurityAction.all),
                        ),
                      ],
                    ),
                  _action(t.appAccess.accountSignOut, _busy ? null : () => _run(account.signOut)),
                  _action(t.appAccess.accountDelete, _busy ? null : _delete),
                ] else ...[
                  Text(_recovering ? t.appAccess.accountRecoveryHelp : t.appAccess.accountDescription),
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
                        if (_recovering)
                          TextField(
                            controller: _recovery,
                            enabled: !_busy,
                            autocorrect: false,
                            enableSuggestions: false,
                            obscureText: _hidePassword,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(labelText: t.appAccess.accountRecoveryCode),
                          ),
                        TextField(
                          controller: _password,
                          enabled: !_busy,
                          autofillHints: [
                            _creating || _recovering ? AutofillHints.newPassword : AutofillHints.password,
                          ],
                          obscureText: _hidePassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: _creating || _recovering ? TextInputAction.next : TextInputAction.done,
                          onSubmitted: _creating || _recovering ? null : (_) => _signIn(),
                          decoration: InputDecoration(
                            labelText: _recovering ? t.appAccess.accountNewPassphrase : t.appAccess.accountPassphrase,
                            suffixIcon: IconButton(
                              tooltip: _hidePassword
                                  ? t.appAccess.accountShowPassword
                                  : t.appAccess.accountHidePassword,
                              onPressed: _busy ? null : () => setState(() => _hidePassword = !_hidePassword),
                              icon: Icon(_hidePassword ? Symbols.visibility_rounded : Symbols.visibility_off_rounded),
                            ),
                          ),
                        ),
                        if (_creating || _recovering)
                          TextField(
                            controller: _confirmation,
                            enabled: !_busy,
                            obscureText: _hidePassword,
                            autocorrect: false,
                            enableSuggestions: false,
                            autofillHints: const [AutofillHints.newPassword],
                            onSubmitted: (_) => _signIn(),
                            decoration: InputDecoration(labelText: t.appAccess.accountConfirmPassphrase),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_creating || _recovering) Text(t.appAccess.accountRules),
                  _action(
                    _recovering
                        ? t.appAccess.accountRecoveryTitle
                        : _creating
                        ? t.appAccess.accountCreate
                        : t.appAccess.accountSignIn,
                    _busy ? null : _signIn,
                  ),
                  _action(
                    _creating || _recovering ? t.appAccess.accountSignIn : t.appAccess.accountCreate,
                    _busy
                        ? null
                        : () => setState(() {
                            _creating = !_creating && !_recovering;
                            _recovering = false;
                            _password.clear();
                            _confirmation.clear();
                            _recovery.clear();
                            _message = null;
                          }),
                  ),
                  if (!_creating && !_recovering && account.accountSecurity)
                    _action(
                      t.appAccess.accountRecover,
                      _busy
                          ? null
                          : () => setState(() {
                              _recovering = true;
                              _password.clear();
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
