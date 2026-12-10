import 'package:uuid/uuid.dart';

import 'source_database.dart';
import 'source_models.dart';
import 'source_process_liveness.dart' if (dart.library.ffi) 'source_process_liveness_native.dart';
export 'source_process_liveness.dart' if (dart.library.ffi) 'source_process_liveness_native.dart';

/// Keeps a headless cleanup engine away from a profile owned by a live UI.
/// There is deliberately no timer expiry: native audio can continue while the
/// foreground Dart engine is suspended. Only explicit release or a confirmed
/// dead process retires an owner. An inaccessible process is treated as live.
class SourceForegroundLease {
  SourceForegroundLease._(this.repository, this.profile, this.owner);

  static const _key = 'source-foreground-owners-v1';
  final SourceRepository repository;
  final String profile, owner;
  bool _released = false;

  static Future<SourceForegroundLease> acquire(SourceRepository repository, String profile) async {
    final lease = SourceForegroundLease._(repository, profile, const Uuid().v4());
    await repository.updatePreferenceAtomically(profile, _key, (state) {
      final owners = _liveOwners(state);
      if (owners.length >= 256) throw const SourceException(SourceFailure.conflict);
      owners[lease.owner] = {'pid': sourceProcessId};
      return {'owners': owners};
    });
    return lease;
  }

  Future<void> release() async {
    if (_released) return;
    _released = true;
    await repository.updatePreferenceAtomically(profile, _key, (state) {
      final owners = sourceMap(state['owners'])..remove(owner);
      return {'owners': owners};
    });
  }

  /// The write transaction covers both admission and deletion. A new UI owner
  /// cannot acquire its lease halfway through removing an offline file.
  static Future<bool> runWhenUnused(
    SourceRepository repository,
    String profile,
    Future<void> Function() operation, {
    String? allowedOwner,
    bool Function(int)? processAlive,
  }) => repository.database.transaction(() async {
    final state = await repository.updatePreferenceAtomically(
      profile,
      _key,
      (state) => {'owners': _liveOwners(state, processAlive: processAlive)},
    );
    if (sourceMap(state['owners']).keys.any((owner) => owner != allowedOwner)) return false;
    await operation();
    return true;
  });

  static Map<String, dynamic> _liveOwners(Map<String, dynamic> state, {bool Function(int)? processAlive}) {
    final probe = processAlive ?? sourceProcessMayBeAlive;
    final checked = <int, bool>{};
    final result = <String, dynamic>{};
    for (final entry in sourceMap(state['owners']).entries) {
      final process = sourceInt(sourceMap(entry.value)['pid']);
      if (process == null || process <= 0 || checked.putIfAbsent(process, () => probe(process))) {
        result[entry.key] = entry.value;
      }
    }
    return result;
  }
}
