part of 'offline_watch_sync_service.dart';

enum OfflineWatchFailure {
  signIn,
  network,
  other;

  // Older databases may contain full exception strings. Never display them.
  static OfflineWatchFailure classify(String? error) {
    if (error == null) return other;
    if (error == signIn.name || RegExp(r'\b(401|403)\b|unauth', caseSensitive: false).hasMatch(error)) return signIn;
    if (RegExp(r'timeout|timed out|socket|network|connection refused', caseSensitive: false).hasMatch(error)) {
      return network;
    }
    return other;
  }
}

extension _PendingWatchReplay on OfflineWatchSyncService {
  Future<void> _pushPendingItems({Map<int, OfflineWatchProgressItem>? retries}) async {
    if (_backgroundSyncStopped || isDisposed) return;
    _isSyncing = true;
    safeNotifyListeners();

    try {
      final profileId = _activeProfileId, generation = _profileGeneration;
      await _adoptLegacyWatchActionsForActiveProfile();
      if (_backgroundSyncStopped || isDisposed || generation != _profileGeneration) return;
      if (profileId == null || profileId.isEmpty) {
        // No active profile: dropping the filter would replay EVERY
        // profile's queued actions through whatever clients happen to be
        // bound — the wrong user's account. Actions stay queued.
        appLogger.d('No active profile — deferring pending watch sync');
        return;
      }
      final pendingActions = await _database.getPendingWatchActions(profileId: profileId);

      if (pendingActions.isEmpty) {
        appLogger.d('No pending watch actions to sync');
        return;
      }

      // Match the entire row, including attempt count. A second queued tap
      // must not retry an already failed attempt or a newer edit. Preserve
      // ordering for earlier and later actions on the same title and owner.
      final selected = retries == null
          ? null
          : {
              for (final row in pendingActions)
                if (retries[row.id] == row) (row.globalKey, row.clientScopeId, row.accountScope),
            };
      final blocked = <(String, String?, String?)>{};
      for (final action in pendingActions) {
        final lineage = (action.globalKey, action.clientScopeId, action.accountScope);
        if (selected != null && !selected.contains(lineage)) continue;
        if (blocked.contains(lineage)) continue;
        if (_backgroundSyncStopped) return;
        if (isDisposed || generation != _profileGeneration) {
          // A profile switch mid-loop rebinds server clients to the NEW
          // user's tokens under the same server ids — replaying the rest
          // would write this profile's watch history to another account.
          // Remaining actions stay queued for the next sync.
          appLogger.i('Active profile changed mid-sync — requeueing remaining watch actions');
          return;
        }
        if (action.syncAttempts >= OfflineWatchSyncService.maxSyncAttempts && retries?[action.id] != action) {
          blocked.add(lineage);
          continue;
        }

        final synced = await serializeWatchWrite(action.globalKey, () async {
          if (_backgroundSyncStopped || isDisposed || generation != _profileGeneration) return false;
          if (!await _database.watchActionIsCurrent(action.id, action.updatedAt)) return true;
          return _withOnlineClientForAction(action, (client, clientScopeId) async {
            try {
              final result = await _syncAction(client, action, clientScopeId: clientScopeId, generation: generation);
              if (!result.persisted) {
                // The write did not land — MediaBrowser drops a stop for a
                // session its Started never opened. Leave the row queued and
                // count the attempt so a later pass retries it.
                blocked.add(lineage);
                appLogger.d('Action ${action.id} did not persist; keeping it queued');
                await _database.updateSyncAttemptIfUnchanged(action.id, action.updatedAt, 'write did not persist');
                return;
              }
              final deleted = await _database.deleteWatchActionIfUnchanged(result.rowId, result.revision);
              if (!deleted) {
                appLogger.d('Synced action ${action.id} revision ${action.updatedAt}; a newer revision remains queued');
                return;
              }
              WatchPatchPromotionNotifier().promote(
                WatchPatchId.offlineAction(profileId: result.profileId, rowId: result.rowId, revision: result.revision),
              );
              appLogger.d('Successfully synced action ${action.id}: ${action.actionType} for ${action.ratingKey}');
            } on _RetiredWatchOwner {
              return;
            } catch (e) {
              blocked.add(lineage);
              final failure = OfflineWatchFailure.classify(e.toString());
              appLogger.w('Failed to sync action ${action.id} (${failure.name})');
              await _database.updateSyncAttemptIfUnchanged(action.id, action.updatedAt, failure.name);
            }
          });
        });
        if (!synced) {
          blocked.add(lineage);
          appLogger.d('Keeping action ${action.id} queued until server is available');
          continue;
        }
      }
    } finally {
      _isSyncing = false;
      safeNotifyListeners();
    }
  }
}
