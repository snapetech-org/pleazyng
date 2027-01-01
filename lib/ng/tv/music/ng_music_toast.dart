import 'package:flutter/widgets.dart';

import '../../../utils/snackbar_helper.dart';
import '../kit/ng_transient.dart';

/// Shows an NG toast for music actions, keeping snackbar behavior in previews
/// that do not install the app-wide toast host.
void showNgMusicToast(BuildContext context, String message, {NgToastKind kind = NgToastKind.error}) {
  if (ngToast(message, kind: kind) || !context.mounted) return;

  switch (kind) {
    case NgToastKind.done:
      showSuccessSnackBar(context, message);
      break;
    case NgToastKind.error:
      showErrorSnackBar(context, message);
      break;
    case NgToastKind.neutral:
    case NgToastKind.progress:
      showAppSnackBar(context, message);
      break;
  }
}
