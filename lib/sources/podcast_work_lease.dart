import 'dart:async';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'source_database.dart';
import 'source_models.dart';

/// A durable, expiring claim shared by foreground and OS worker engines.
/// SQLite's write transaction decides the winner; a crashed worker cannot
/// permanently block the next refresh or overwrite a successor's journal.
class PodcastWorkLease {
  PodcastWorkLease._(this.repository, this.profile, this.owner, this.now);
  static const _key = 'podcast-worker-lease-v1';
  static const manualRequestKey = 'podcast-manual-request-v1';
  static const _duration = Duration(minutes: 2);
  final SourceRepository repository;
  final String profile, owner;
  final DateTime Function() now;
  Timer? _heartbeat;
  bool _valid = true;
  late DateTime _expires;
  bool get valid => _valid && now().isBefore(_expires);
  bool _renewing = false;
  Completer<void>? _renewalFinished;

  static Future<PodcastWorkLease?> acquire(
    SourceRepository repository,
    String profile, {
    DateTime Function()? now,
    bool heartbeat = true,
    bool manual = false,
  }) async {
    final clock = now ?? DateTime.now;
    final lease = PodcastWorkLease._(repository, profile, const Uuid().v4(), clock);
    lease._expires = clock().add(_duration);
    try {
      final result = await repository.database.transaction(() async {
        if (await profileRemoved(repository, profile)) return <String, dynamic>{};
        if (!manual && await manualRequested(repository, profile, now: clock())) return <String, dynamic>{};
        return repository.updatePreferenceAtomically(profile, _key, (state) {
          if ((sourceInt(state['expires']) ?? 0) > clock().millisecondsSinceEpoch) return state;
          return lease._state();
        });
      });
      if (result['owner'] != lease.owner) return null;
    } on Object {
      // A simultaneous SQLite writer may win before this transaction commits.
      return null;
    }
    if (heartbeat) lease._heartbeat = Timer.periodic(const Duration(seconds: 30), (_) => unawaited(lease.renew()));
    return lease;
  }

  static Future<bool> manualRequested(SourceRepository repository, String profile, {DateTime? now}) async =>
      (sourceInt((await repository.preference(profile, manualRequestKey))['until']) ?? 0) >
      (now ?? DateTime.now()).millisecondsSinceEpoch;

  static Future<bool> profileRemoved(SourceRepository repository, String profile) async =>
      await repository.database
          .customSelect('SELECT 1 FROM remote_deleted_profiles WHERE profile = ?', variables: [Variable(profile)])
          .getSingleOrNull() !=
      null;

  /// Foreground work and profile deletion announce their priority before
  /// waiting. The headless watchdog stops current writers before releasing
  /// its lease; a failed takeover leaves files and journals untouched.
  static Future<T> withForegroundPriority<T>(
    SourceRepository repository,
    String profile,
    Future<T> Function() operation, {
    Future<void>? retireLocal,
    void Function()? check,
  }) async {
    check?.call();
    final owner = const Uuid().v4();
    await repository.savePreference(profile, manualRequestKey, {
      'owner': owner,
      'until': DateTime.now().add(const Duration(minutes: 2)).millisecondsSinceEpoch,
    });
    PodcastWorkLease? lease;
    try {
      await retireLocal;
      final until = DateTime.now().add(const Duration(seconds: 10));
      while (lease == null) {
        check?.call();
        lease = await acquire(repository, profile, manual: true);
        if (lease != null) break;
        if (!DateTime.now().isBefore(until)) throw const SourceException(SourceFailure.conflict);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      check?.call();
      return await operation();
    } finally {
      await lease?.release();
      await _removeOwnedPreference(repository, profile, manualRequestKey, owner);
    }
  }

  static Future<void> _removeOwnedPreference(SourceRepository repository, String profile, String key, String owner) =>
      repository.database.customStatement(
        "DELETE FROM preferences WHERE profile=? AND key=? AND json_extract(payload,'\$.owner')=?",
        [profile, key, owner],
      );

  Map<String, dynamic> _state() {
    _expires = now().add(_duration);
    return {'owner': owner, 'expires': _expires.millisecondsSinceEpoch};
  }

  Future<bool> renew() async {
    if (!valid || _renewing) return valid;
    _renewing = true;
    _renewalFinished = Completer<void>();
    try {
      final result = await repository.updatePreferenceAtomically(
        profile,
        _key,
        (state) => valid && state['owner'] == owner && (sourceInt(state['expires']) ?? 0) > now().millisecondsSinceEpoch
            ? _state()
            : state,
      );
      _valid = _valid && result['owner'] == owner && (sourceInt(result['expires']) ?? 0) > now().millisecondsSinceEpoch;
    } on Object {
      _valid = false;
    } finally {
      _renewing = false;
      _renewalFinished!.complete();
      if (!valid) _heartbeat?.cancel();
    }
    return valid;
  }

  Future<void> release() async {
    _valid = false;
    _heartbeat?.cancel();
    await _renewalFinished?.future;
    await _removeOwnedPreference(repository, profile, _key, owner);
  }
}
