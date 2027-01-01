import 'dart:async';

import 'package:flutter/foundation.dart';

import '../database/app_database.dart';
import '../services/offline_watch_sync_service.dart';

/// Shared by Downloads and the TV auto-downloads page. Never let an old
/// database read overwrite a newer selection or a different profile.
class OfflineWatchRecovery extends ChangeNotifier {
  OfflineWatchRecovery(this.sync) {
    sync.addListener(_changed);
    _changed();
  }

  final OfflineWatchSyncService sync;
  int _request = 0;
  int? _profile;
  bool _disposed = false;
  bool _sending = false;
  List<OfflineWatchProgressItem> _rows = const [];

  List<OfflineWatchProgressItem> get rows => _profile == sync.playbackProfileGeneration ? _rows : const [];
  bool get busy => _sending || sync.isSyncing;
  bool loadFailed = false;

  void _changed() {
    _request++;
    if (_profile != sync.playbackProfileGeneration) {
      _profile = sync.playbackProfileGeneration;
      _rows = const [];
      loadFailed = false;
    }
    notifyListeners();
    if (!busy) unawaited(refresh());
  }

  Future<void> refresh() async {
    final request = ++_request;
    bool current() => !_disposed && request == _request && _profile == sync.playbackProfileGeneration;
    try {
      final result = await sync.stalledWatchActions();
      if (!current()) return;
      _rows = List.unmodifiable(result);
      loadFailed = false;
    } on Object {
      if (!current()) return;
      _rows = const [];
      loadFailed = true;
    }
    notifyListeners();
  }

  Future<void> send([OfflineWatchProgressItem? row]) async {
    if (_disposed || busy || rows.isEmpty || (row != null && !rows.contains(row))) return;
    final selected = row == null ? rows : [row];
    _request++;
    _sending = true;
    notifyListeners();
    try {
      await sync.retryWatchActions(selected);
    } finally {
      _sending = false;
      if (!_disposed) {
        notifyListeners();
        await refresh();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    sync.removeListener(_changed);
    super.dispose();
  }
}
