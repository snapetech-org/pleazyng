part of '../iptv_source_repository.dart';

/// A server reservation owns the recording before Pleazyng leaves the guide.
/// Its journal never enters the local capture queue. A lost HTTP response is
/// reconciled by reading the server; it is never retried as a blind POST.
extension IptvRecordingDispatch on IptvSourceRepository {
  Future<List<IptvSourceSummary>> recordingDestinations(String profileId) async {
    if (appleStoreRestricted) return const [];
    final result = <IptvSourceSummary>[];
    for (final source in await sources(profileId)) {
      try {
        if (await supportsDispatcharrDvr(profileId, source.id)) result.add(source);
      } on Object {
        // Unreadable credentials for one source must not hide other usable
        // recorders in the profile.
      }
    }
    return result;
  }

  Future<void> scheduleDispatcharrRecording(
    String profileId,
    LiveTvChannel channel,
    LiveTvProgram program, {
    String? targetSourceId,
  }) async {
    if (appleStoreRestricted) throw const IptvImportException('recording_disabled');
    final destination = targetSourceId ?? channel.iptvSourceId;
    if (destination == null) throw const IptvImportException('dvr_unavailable');
    final config = await configuration(profileId, destination);
    if (config?.supportsDispatcharrDvr != true) throw const IptvImportException('dvr_unavailable');
    final client = DispatcharrDvrClient(config!);
    try {
      // Resolve against the selected recorder, not the original playlist. A
      // playlist and its durable recording owner can be different sources.
      final remote = await client.resolveChannel(channel);
      final journal = _IptvRecordingDispatchJournal(
        source: destination,
        endpoint: _dispatchEndpoint(config),
        channel: remote.toString(),
        attempted: false,
        localFallback: false,
      );
      final id = await _reserveRecordingSchedule(profileId, channel, program, dispatchJournal: journal.encode());
      await _resumeRecordingDispatch(id, profileId);
    } on SourceException catch (error) {
      throw IptvImportException(_iptvCodeForSourceFailure(error));
    } finally {
      client.close();
    }
  }

  /// Move a future app-owned schedule to a configured durable recorder.
  /// Claiming is atomic with the local scheduler's transition to `starting`.
  Future<void> transferLocalRecording(IptvLocalRecordingSchedule job, {String? targetSourceId}) async {
    if (appleStoreRestricted) throw const IptvImportException('recording_disabled');
    final current = (await localRecordingSchedules(
      profileId: job.profileId,
    )).where((entry) => entry.id == job.id).firstOrNull;
    if (current == null || current.sourceId != job.sourceId) {
      throw const IptvImportException('recording_schedule_invalid');
    }
    if (current.state == 'transfer_pending') {
      await _resumeRecordingDispatch(current.id, current.profileId);
      return;
    }
    if (current.state != 'scheduled' || !current.startsAt.isAfter(DateTime.now())) {
      throw const IptvImportException('recording_schedule_invalid');
    }
    final destination = targetSourceId ?? current.sourceId;
    final config = await configuration(current.profileId, destination);
    if (config?.supportsDispatcharrDvr != true) throw const IptvImportException('dvr_unavailable');
    final client = DispatcharrDvrClient(config!);
    try {
      final channel = (await channels(
        current.profileId,
        sourceId: current.sourceId,
      )).where((entry) => entry.iptvChannelId == current.channelId).firstOrNull;
      if (channel == null) throw const IptvImportException('source_missing');
      final remote = await client.resolveChannel(channel);
      final journal = _IptvRecordingDispatchJournal(
        source: destination,
        endpoint: _dispatchEndpoint(config),
        channel: remote.toString(),
        attempted: false,
        localFallback: true,
      );
      final changed = await _database.runIdentityMutation(
        () => _database.customUpdate(
          "UPDATE iptv_recording_schedules SET state='transfer_pending', recording_id=?, error_code=NULL, updated_at=? "
          "WHERE id=? AND profile_id=? AND source_id=? AND state='scheduled' AND starts_at>?",
          variables: [
            Variable(journal.encode()),
            Variable(DateTime.now().millisecondsSinceEpoch ~/ 1000),
            Variable(current.id),
            Variable(current.profileId),
            Variable(current.sourceId),
            Variable(DateTime.now().millisecondsSinceEpoch ~/ 1000),
          ],
        ),
      );
      if (changed != 1) throw const IptvImportException('recording_schedule_invalid');
      await _resumeRecordingDispatch(current.id, current.profileId);
    } on SourceException catch (error) {
      throw IptvImportException(_iptvCodeForSourceFailure(error));
    } finally {
      client.close();
    }
  }

  /// Read pending acknowledgements on startup/resume without depending on an
  /// open Recordings screen. Each request is isolated so one offline recorder
  /// cannot hide another server's successful reservation.
  Future<void> reconcileRecordingDispatches() async {
    if (appleStoreRestricted) return;
    final generation = _recordingDispatchGeneration;
    final jobs = (await localRecordingSchedules()).where((job) => job.state == 'transfer_pending').toList()
      ..sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    for (final job in jobs.take(20)) {
      if (generation != _recordingDispatchGeneration) break;
      try {
        await _resumeRecordingDispatch(job.id, job.profileId, reconciliationGeneration: generation);
      } on Object {
        // The persisted pending owner remains visible and can be retried. A
        // connectivity failure must not silently turn it into a local timer.
      } finally {
        await _database.runIdentityMutation(
          () => _database.customStatement(
            "UPDATE iptv_recording_schedules SET updated_at=? WHERE id=? AND profile_id=? AND state='transfer_pending'",
            [DateTime.now().millisecondsSinceEpoch ~/ 1000, job.id, job.profileId],
          ),
        );
      }
    }
  }

  /// Closing the app must not wait on an unreachable recorder. The durable
  /// attempt marker remains available for the next launch to reconcile.
  void cancelRecordingDispatchReconciliation() {
    ++_recordingDispatchGeneration;
    for (final client in _recordingDispatchClients.toList()) {
      client.close();
    }
  }

  Future<void> _forgetDispatchRecording(String profileId, String sourceId, String remoteId) async {
    final rows = await _database
        .customSelect(
          "SELECT id, recording_id FROM iptv_recording_schedules WHERE profile_id=? AND state='transferred'",
          variables: [Variable(profileId)],
        )
        .get();
    for (final row in rows) {
      final encoded = row.readNullable<String>('recording_id');
      if (encoded == null) continue;
      Object? journal;
      try {
        journal = jsonDecode(encoded);
      } on FormatException {
        continue;
      }
      if (journal is! Map || journal['source'] != sourceId || journal['remoteId'] != remoteId) continue;
      await _database.runIdentityMutation(
        () => _database.customStatement(
          "UPDATE iptv_recording_schedules SET state='cancelled', recording_id=NULL, updated_at=? "
          "WHERE id=? AND profile_id=? AND state='transferred' AND recording_id=?",
          [DateTime.now().millisecondsSinceEpoch ~/ 1000, row.read<String>('id'), profileId, encoded],
        ),
      );
    }
  }

  Future<void> _resumeRecordingDispatch(String id, String profileId, {int? reconciliationGeneration}) async {
    final job = (await localRecordingSchedules(profileId: profileId)).where((entry) => entry.id == id).firstOrNull;
    if (job == null || job.state != 'transfer_pending' || job.recordingId == null) {
      throw const IptvImportException('recording_schedule_invalid');
    }
    var journal = _IptvRecordingDispatchJournal.decode(job.recordingId!);
    final config = await configuration(profileId, journal.source);
    if (config?.supportsDispatcharrDvr != true || _dispatchEndpoint(config!) != journal.endpoint) {
      throw const IptvImportException('dvr_unavailable');
    }
    if (reconciliationGeneration != null && reconciliationGeneration != _recordingDispatchGeneration) return;
    final client = DispatcharrDvrClient(config);
    _recordingDispatchClients.add(client);
    final start = job.startsAt.millisecondsSinceEpoch ~/ 1000;
    final end = job.endsAt.millisecondsSinceEpoch ~/ 1000;
    var rejected = false;
    Future<IptvDispatcharrRecording?> verify() async {
      final matches = (await client.recordings())
          .where(
            (recording) =>
                recording.id.isNotEmpty &&
                recording.channelId == journal.channel &&
                recording.startedAt?.millisecondsSinceEpoch == start * 1000 &&
                recording.endsAt?.millisecondsSinceEpoch == end * 1000 &&
                !{'failed', 'cancelled', 'canceled', 'error'}.contains(recording.state.toLowerCase()),
          )
          .toList();
      if (matches.length > 1) throw const IptvImportException('recording_schedule_exists');
      return matches.firstOrNull;
    }

    Future<int> update(String state, String? value, {String? error}) => _database.runIdentityMutation(
      () => _database.customUpdate(
        'UPDATE iptv_recording_schedules SET state=?, recording_id=?, error_code=?, updated_at=? '
        "WHERE id=? AND profile_id=? AND state='transfer_pending' AND recording_id=?",
        variables: [
          Variable(state),
          Variable(value),
          Variable(error),
          Variable(DateTime.now().millisecondsSinceEpoch ~/ 1000),
          Variable(id),
          Variable(profileId),
          Variable(journal.encode()),
        ],
      ),
    );

    try {
      var verified = await verify();
      if (verified == null && !journal.attempted) {
        if (!job.endsAt.isAfter(DateTime.now())) {
          await update('missed', null, error: 'dvr_unavailable');
          throw const IptvImportException('recording_schedule_invalid');
        }
        // Persist before the remote mutation. Only one caller/process wins
        // this compare-and-swap, even when the user taps twice or resumes.
        final attempted = journal.withAttempt();
        if (await update('transfer_pending', attempted.encode()) != 1) {
          throw const IptvImportException('dvr_confirmation_pending');
        }
        journal = attempted;
        try {
          await client.scheduleChannel(
            int.tryParse(journal.channel) ?? journal.channel,
            LiveTvProgram(title: job.programmeTitle ?? job.title, beginsAt: start, endsAt: end),
          );
        } on SourceException catch (error) {
          if ({400, 401, 403, 404, 405, 422}.contains(error.status)) {
            rejected = true;
            await update(journal.localFallback ? 'scheduled' : 'failed', null, error: 'dvr_rejected');
          }
          rethrow;
        }
        verified = await verify();
      }
      if (verified == null) {
        throw const IptvImportException('dvr_confirmation_pending');
      }
      // Keep the complete owner journal. It is useful for retry attribution
      // and avoids erasing which server accepted the recording.
      await update('transferred', journal.encode(remoteId: verified.id));
    } on SourceException catch (error) {
      if (!rejected) throw const IptvImportException('dvr_confirmation_pending');
      throw IptvImportException(_iptvCodeForSourceFailure(error));
    } finally {
      _recordingDispatchClients.remove(client);
      client.close();
    }
  }
}

String _dispatchEndpoint(IptvSourceConfiguration configuration) =>
    sha256.convert(utf8.encode(configuration.dispatcharrApiEndpoint.trim())).toString();

class _IptvRecordingDispatchJournal {
  const _IptvRecordingDispatchJournal({
    required this.source,
    required this.endpoint,
    required this.channel,
    required this.attempted,
    required this.localFallback,
    this.legacyValue,
  });

  final String source;
  final String endpoint;
  final String channel;
  final bool attempted;
  final bool localFallback;
  final String? legacyValue;

  factory _IptvRecordingDispatchJournal.decode(String value) {
    try {
      final data = jsonDecode(value);
      if (data is! Map ||
          data['source'] is! String ||
          (data['source'] as String).isEmpty ||
          data['endpoint'] is! String ||
          (data['endpoint'] as String).isEmpty ||
          data['channel'] is! String ||
          (data['channel'] as String).isEmpty) {
        throw const FormatException();
      }
      return _IptvRecordingDispatchJournal(
        source: data['source'] as String,
        endpoint: data['endpoint'] as String,
        channel: data['channel'] as String,
        // Older transfer journals could already have sent a POST before the
        // process died. Always treat them as uncertain, never as unsent.
        attempted: data['attempted'] != false,
        localFallback: data['localFallback'] != false,
        legacyValue: value,
      );
    } on Object {
      throw const IptvImportException('invalid_data');
    }
  }

  _IptvRecordingDispatchJournal withAttempt() => _IptvRecordingDispatchJournal(
    source: source,
    endpoint: endpoint,
    channel: channel,
    attempted: true,
    localFallback: localFallback,
  );

  String encode({String? remoteId}) => remoteId == null && legacyValue != null
      ? legacyValue!
      : jsonEncode({
          'source': source,
          'endpoint': endpoint,
          'channel': channel,
          'attempted': attempted,
          'localFallback': localFallback,
          'remoteId': ?remoteId,
        });
}
