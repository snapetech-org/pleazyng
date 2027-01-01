import 'package:flutter/widgets.dart';

import '../i18n/strings.g.dart';
import '../models/download_command.dart';
import 'snackbar_helper.dart';

/// Report only actionable failures. A changed queue or an overlapping press
/// can legitimately skip rows, and a retired profile must leave no notice.
void showDownloadCommandFeedback(BuildContext context, DownloadCommandResult result) {
  if (result.retired || !context.mounted) return;
  final errors = [
    if (result.unavailable > 0) '${t.errors.connectionFailed} (${result.unavailable})',
    if (result.failed > 0) '${t.errors.reasonUnexpected} (${result.failed})',
  ];
  if (errors.isNotEmpty) showErrorSnackBar(context, errors.join(' · '));
}
