import 'package:flutter/material.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';

import '../focus/focusable_button.dart';
import '../i18n/strings.g.dart';
import '../services/supporter/lifetime_account_client.dart';
import '../services/supporter/supporter_service.dart';
import 'lifetime_account_button.dart';

Future<void> showSupporterGiftDialog(BuildContext context, SupporterService service) async {
  if (service.lifetimeAccount?.signedIn != true) {
    await showLifetimeAccountDialog(context, service);
    if (!context.mounted || service.lifetimeAccount?.signedIn != true) return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => _GiftDialog(service: service),
  );
}

class _GiftDialog extends StatefulWidget {
  const _GiftDialog({required this.service});

  final SupporterService service;

  @override
  State<_GiftDialog> createState() => _GiftDialogState();
}

class _GiftDialogState extends State<_GiftDialog> {
  final _email = TextEditingController();
  final _confirm = TextEditingController();
  final _passphrase = TextEditingController();
  late final Future<ProductDetails?> _product = widget.service.loadGiftProduct();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _confirm.dispose();
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _buy(ProductDetails product) async {
    if (_busy) return;
    final email = _email.text.trim();
    final confirm = _confirm.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email) || email != confirm) {
      setState(() => _error = t.appAccess.giftEmailMismatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.buyGift(
        product,
        email,
        confirm,
        password: widget.service.giftRequiresPassphrase ? _passphrase.text : null,
      );
      if (mounted) Navigator.of(context).pop();
    } on LifetimeAccountFailure catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = switch (error.reason) {
            LifetimeAccountError.invalid => t.appAccess.giftEmailMismatch,
            LifetimeAccountError.signedOut when widget.service.giftRequiresPassphrase => t.appAccess.accountInvalid,
            LifetimeAccountError.conflict => t.appAccess.giftRetryMessage,
            _ => t.appAccess.giftUnavailable,
          };
        });
      }
    } on Exception {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = t.appAccess.giftUnavailable;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _product,
    builder: (context, snapshot) {
      final product = snapshot.data;
      final loading = snapshot.connectionState != ConnectionState.done;
      final onBuy = product == null || _busy ? null : () => _buy(product);
      void close() => Navigator.of(context).pop();
      return AlertDialog(
        title: Text(t.appAccess.giftTitle),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.appAccess.giftDescription),
            if (loading)
              const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator())
            else if (product == null)
              Text(t.appAccess.giftUnavailable)
            else ...[
              const SizedBox(height: 12),
              TextField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 254,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: t.appAccess.giftRecipient, counterText: ''),
              ),
              TextField(
                controller: _confirm,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 254,
                decoration: InputDecoration(labelText: t.appAccess.giftConfirmRecipient, counterText: ''),
              ),
              if (widget.service.giftRequiresPassphrase)
                TextField(
                  controller: _passphrase,
                  enabled: !_busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: t.appAccess.accountPassphrase),
                ),
            ],
            if (_error case final error?)
              Semantics(
                liveRegion: true,
                child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
        actions: [
          FocusableButton(
            onPressed: _busy ? null : close,
            child: TextButton(onPressed: _busy ? null : close, child: Text(t.common.cancel)),
          ),
          if (product != null)
            FocusableButton(
              onPressed: onBuy,
              child: FilledButton(
                onPressed: onBuy,
                child: Text(t.appAccess.giftBuy(price: product.price)),
              ),
            ),
        ],
      );
    },
  );
}
