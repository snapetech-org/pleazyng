import 'package:flutter/material.dart';

import '../../focus/focusable_text_field.dart';
import '../../games/romm/romm_text.dart';

/// Keeps the game-link draft alive until the dialog route has finished closing.
class RommOpenLinkDialog extends StatefulWidget {
  const RommOpenLinkDialog({super.key});

  @override
  State<RommOpenLinkDialog> createState() => _RommOpenLinkDialogState();
}

class _RommOpenLinkDialogState extends State<RommOpenLinkDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(rommText(context, 'openLink')),
    content: FocusableTextField(
      controller: _text,
      decoration: InputDecoration(labelText: rommText(context, 'linkHelp')),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(rommText(context, 'cancel'))),
      FilledButton(onPressed: () => Navigator.pop(context, _text.text), child: Text(rommText(context, 'openLink'))),
    ],
  );
}
