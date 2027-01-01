import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../database/app_database.dart';
import '../../i18n/strings.g.dart';
import '../../providers/offline_watch_recovery.dart';
import '../../services/offline_watch_sync_service.dart';
import '../../utils/offline_watch_labels.dart';
import '../../utils/snackbar_helper.dart';

class OfflineWatchRetries extends StatelessWidget {
  const OfflineWatchRetries({super.key, required this.sync, required this.titleFor});

  final OfflineWatchSyncService sync;
  final String? Function(String key) titleFor;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    key: ObjectKey(sync),
    create: (_) => OfflineWatchRecovery(sync),
    child: Consumer<OfflineWatchRecovery>(
      builder: (context, recovery, _) {
        final rows = recovery.rows;
        if (recovery.loadFailed) {
          return ListTile(
            title: Text(t.errors.reasonUnexpected),
            trailing: TextButton(onPressed: recovery.refresh, child: Text(t.common.retry)),
          );
        }
        if (rows.isEmpty) return const SizedBox.shrink();
        Future<void> send([OfflineWatchProgressItem? row]) async {
          try {
            await recovery.send(row);
          } on Object {
            if (context.mounted) showErrorSnackBar(context, t.errors.connectionFailed);
          }
        }

        // A later session cannot be sent until its predecessor succeeds.
        final seen = <(String, String?, String?)>{};
        return ExpansionTile(
          title: Text(t.ng.b6.downloads.auto.unsentTitle(n: rows.length)),
          children: [
            if (recovery.busy) const LinearProgressIndicator(),
            if (rows.length > 1)
              TextButton(onPressed: recovery.busy ? null : () => send(), child: Text(t.downloads.retryAll)),
            for (final row in rows)
              ListTile(
                title: Text(titleFor(row.globalKey) ?? row.ratingKey),
                subtitle: Text(offlineWatchLabel(row)),
                trailing: seen.add((row.globalKey, row.clientScopeId, row.accountScope))
                    ? TextButton(onPressed: recovery.busy ? null : () => send(row), child: Text(t.common.retry))
                    : const Icon(Icons.schedule),
              ),
          ],
        );
      },
    ),
  );
}
