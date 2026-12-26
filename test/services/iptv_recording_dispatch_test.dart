import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/database/app_database.dart';
import 'package:plezy/iptv/iptv_models.dart';
import 'package:plezy/iptv/iptv_source_repository.dart';
import 'package:plezy/models/livetv_channel.dart';
import 'package:plezy/models/livetv_program.dart';

import '../test_helpers/prefs.dart';

class _Fixture {
  final database = AppDatabase.forTesting(NativeDatabase.memory());
  late final repository = IptvSourceRepository(database);
  late HttpServer server;
  late String source;
  late String recorder;
  late LiveTvChannel channel;
  final records = <Map<String, Object?>>[];
  int posts = 0;
  int postStatus = 201;
  bool publishRecording = true;
  bool failConfirmation = false;
  bool failListing = false;
  Completer<void>? beforePost;
  Completer<void>? releasePost;
  Completer<void>? beforeList;
  Completer<void>? releaseList;

  String get base => 'http://127.0.0.1:${server.port}';
  LiveTvProgram get program {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return LiveTvProgram(title: 'Evening news', beginsAt: now + 3600, endsAt: now + 7200);
  }

  Future<void> open() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
        if (request.uri.path == '/playlist') {
          request.response.write('#EXTM3U\n#EXTINF:-1 tvg-id="news",News\n$base/stream.ts\n');
        } else if (request.uri.path == '/api/channels/channels/') {
          request.response.write(
            jsonEncode([
              {'id': 123, 'tvg_id': 'news'},
            ]),
          );
        } else if (request.uri.path == '/api/channels/recordings/' && request.method == 'POST') {
          posts++;
          final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, dynamic>;
          expect(body['channel'], 123);
          final recording = <String, Object?>{...body, 'id': posts, 'status': 'scheduled'};
          if (publishRecording) records.add(recording);
          if (beforePost != null && !beforePost!.isCompleted) beforePost!.complete();
          await releasePost?.future;
          request.response.statusCode = postStatus;
          request.response.write(jsonEncode(recording));
        } else if (request.method == 'DELETE' && request.uri.path.startsWith('/api/channels/recordings/')) {
          final id = request.uri.pathSegments.where((segment) => segment.isNotEmpty).last;
          records.removeWhere((recording) => '${recording['id']}' == id);
          request.response.statusCode = 204;
        } else if (request.uri.path == '/api/channels/recordings/') {
          if (beforeList != null && !beforeList!.isCompleted) beforeList!.complete();
          await releaseList?.future;
          if (failListing || failConfirmation && posts > 0) {
            request.response.statusCode = 503;
          } else {
            request.response.write(jsonEncode(records));
          }
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      } on Object {
        unawaited(request.response.detachSocket().then((socket) => socket.destroy()));
      }
    });
    await database.customStatement(
      "INSERT INTO profiles(id,kind,display_name,config_json,created_at) VALUES('p','local','Local','{}',0)",
    );
    source = await repository.createSource(
      profileId: 'p',
      displayName: 'Independent playlist',
      kind: IptvInputKind.m3u,
      endpoint: '$base/playlist',
      allowHttp: true,
    );
    recorder = await repository.createSource(
      profileId: 'p',
      displayName: 'Recording server',
      kind: IptvInputKind.dispatcharr,
      endpoint: '$base/playlist',
      dispatcharrApiEndpoint: base,
      dispatcharrApiKey: 'fixture-token',
      allowHttp: true,
    );
    await repository.refresh('p', source);
    channel = (await repository.channels('p', sourceId: source)).single;
  }

  Future<Map<String, dynamic>> journal() async {
    final row = await database.customSelect('SELECT recording_id FROM iptv_recording_schedules').getSingle();
    return jsonDecode(row.read<String>('recording_id')) as Map<String, dynamic>;
  }

  Future<String> state() async =>
      (await database.customSelect('SELECT state FROM iptv_recording_schedules').getSingle()).read<String>('state');

  Future<void> close() async {
    if (releasePost != null && !releasePost!.isCompleted) releasePost!.complete();
    if (releaseList != null && !releaseList!.isCompleted) releaseList!.complete();
    await server.close(force: true);
    await database.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Fixture fixture;
  setUp(() async {
    resetSharedPreferencesForTest();
    final previous = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = previous);
    fixture = _Fixture();
    await fixture.open();
    addTearDown(fixture.close);
  });

  test('the guide can use an independent durable recording server and records the accepted owner', () async {
    expect((await fixture.repository.recordingDestinations('p')).map((source) => source.id), [fixture.recorder]);
    final program = fixture.program;
    await fixture.repository.scheduleDispatcharrRecording(
      'p',
      fixture.channel,
      program,
      targetSourceId: fixture.recorder,
    );
    expect(fixture.posts, 1);
    expect(await fixture.repository.dueLocalRecordingSchedules(), isEmpty);
    expect(await fixture.state(), 'transferred');
    expect(await fixture.journal(), containsPair('source', fixture.recorder));
    expect(await fixture.journal(), containsPair('remoteId', '1'));
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording('p', fixture.channel, program, targetSourceId: fixture.recorder),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'recording_schedule_exists')),
    );
    expect(fixture.posts, 1);
  });

  test('an uncertain remote write survives repository restart and reconciles without a duplicate', () async {
    fixture.postStatus = 503;
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording(
        'p',
        fixture.channel,
        fixture.program,
        targetSourceId: fixture.recorder,
      ),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'dvr_confirmation_pending')),
    );
    expect(await fixture.state(), 'transfer_pending');
    expect(await fixture.repository.dueLocalRecordingSchedules(), isEmpty);
    final restarted = IptvSourceRepository(fixture.database);
    await restarted.reconcileRecordingDispatches();
    expect(await fixture.state(), 'transferred');
    expect(fixture.posts, 1);
  });

  test('an unconfirmed response never falls back to capture or blindly repeats the write', () async {
    fixture.publishRecording = false;
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording(
        'p',
        fixture.channel,
        fixture.program,
        targetSourceId: fixture.recorder,
      ),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'dvr_confirmation_pending')),
    );
    await fixture.repository.reconcileRecordingDispatches();
    await fixture.repository.reconcileRecordingDispatches();
    expect(await fixture.state(), 'transfer_pending');
    expect(await fixture.repository.dueLocalRecordingSchedules(), isEmpty);
    expect(fixture.posts, 1);
  });

  test('a definitive server rejection fails a server-owned reservation without creating a local timer', () async {
    fixture.postStatus = 403;
    fixture.publishRecording = false;
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording(
        'p',
        fixture.channel,
        fixture.program,
        targetSourceId: fixture.recorder,
      ),
      throwsA(isA<IptvImportException>()),
    );
    expect(await fixture.state(), 'failed');
    expect(await fixture.repository.dueLocalRecordingSchedules(), isEmpty);
  });

  test('local capture and server transfer cannot both win the same reservation', () async {
    final id = await fixture.repository.scheduleLocalRecording('p', fixture.channel, fixture.program);
    final schedule = (await fixture.repository.localRecordingSchedules(profileId: 'p')).single;
    await fixture.repository.updateLocalRecordingSchedule(id, state: 'starting');
    await expectLater(
      fixture.repository.transferLocalRecording(schedule, targetSourceId: fixture.recorder),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'recording_schedule_invalid')),
    );
    expect(await fixture.state(), 'starting');
    expect(fixture.posts, 0);
  });

  test('resuming while a POST is in flight cannot send a second POST', () async {
    fixture.beforePost = Completer<void>();
    fixture.releasePost = Completer<void>();
    fixture.publishRecording = false;
    final result = fixture.repository
        .scheduleDispatcharrRecording('p', fixture.channel, fixture.program, targetSourceId: fixture.recorder)
        .then<Object?>((_) => null, onError: (Object error) => error);
    await fixture.beforePost!.future;
    await IptvSourceRepository(fixture.database).reconcileRecordingDispatches();
    expect(fixture.posts, 1);
    fixture.releasePost!.complete();
    expect(await result, isA<IptvImportException>());
    expect(await fixture.state(), 'transfer_pending');
  });

  test('a successful write with failed confirmation is recovered by the next read', () async {
    fixture.failConfirmation = true;
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording(
        'p',
        fixture.channel,
        fixture.program,
        targetSourceId: fixture.recorder,
      ),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'dvr_confirmation_pending')),
    );
    fixture.failConfirmation = false;
    await fixture.repository.reconcileRecordingDispatches();
    expect(await fixture.state(), 'transferred');
    expect(fixture.posts, 1);
  });

  test('an unsent reservation resumes its first write after an outage', () async {
    fixture.failListing = true;
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording(
        'p',
        fixture.channel,
        fixture.program,
        targetSourceId: fixture.recorder,
      ),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'dvr_confirmation_pending')),
    );
    expect(fixture.posts, 0);
    expect(await fixture.state(), 'transfer_pending');
    fixture.failListing = false;
    await IptvSourceRepository(fixture.database).reconcileRecordingDispatches();
    expect(await fixture.state(), 'transferred');
    expect(fixture.posts, 1);
  });

  test('upgrading a legacy uncertain transfer never sends its POST again', () async {
    fixture.publishRecording = false;
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording(
        'p',
        fixture.channel,
        fixture.program,
        targetSourceId: fixture.recorder,
      ),
      throwsA(isA<IptvImportException>()),
    );
    final legacy = await fixture.journal()
      ..remove('attempted')
      ..remove('localFallback');
    await fixture.database.customStatement('UPDATE iptv_recording_schedules SET recording_id=?', [jsonEncode(legacy)]);
    await IptvSourceRepository(fixture.database).reconcileRecordingDispatches();
    expect(await fixture.state(), 'transfer_pending');
    expect(fixture.posts, 1);
  });

  test('a changed recorder endpoint cannot acknowledge an older server reservation', () async {
    fixture.postStatus = 503;
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording(
        'p',
        fixture.channel,
        fixture.program,
        targetSourceId: fixture.recorder,
      ),
      throwsA(isA<IptvImportException>()),
    );
    final configuration = (await fixture.repository.configuration('p', fixture.recorder))!;
    await fixture.repository.updateSource(
      IptvSourceConfiguration.fromJson({
        ...configuration.toJson(),
        'dispatcharrApiEndpoint': '${fixture.base}/new-recorder',
      }),
    );
    await fixture.repository.reconcileRecordingDispatches();
    expect(await fixture.state(), 'transfer_pending');
    expect(fixture.posts, 1);
  });

  test('a definitive rejection restores an explicitly transferred local timer', () async {
    await fixture.repository.scheduleLocalRecording('p', fixture.channel, fixture.program);
    final timer = (await fixture.repository.localRecordingSchedules(profileId: 'p')).single;
    fixture.postStatus = 403;
    fixture.publishRecording = false;
    await expectLater(
      fixture.repository.transferLocalRecording(timer, targetSourceId: fixture.recorder),
      throwsA(isA<IptvImportException>()),
    );
    expect(await fixture.state(), 'scheduled');
    expect((await fixture.repository.dueLocalRecordingSchedules()).single.id, timer.id);
  });

  test('closing the scheduler cancels an unavailable acknowledgement read and retains its journal', () async {
    fixture.publishRecording = false;
    await expectLater(
      fixture.repository.scheduleDispatcharrRecording(
        'p',
        fixture.channel,
        fixture.program,
        targetSourceId: fixture.recorder,
      ),
      throwsA(isA<IptvImportException>()),
    );
    fixture.beforeList = Completer<void>();
    fixture.releaseList = Completer<void>();
    final reconciliation = fixture.repository.reconcileRecordingDispatches();
    await fixture.beforeList!.future;
    fixture.repository.cancelRecordingDispatchReconciliation();
    await reconciliation.timeout(const Duration(seconds: 2));
    expect(await fixture.state(), 'transfer_pending');
    expect(fixture.posts, 1);
    fixture.releaseList!.complete();
  });

  test('deleting a server recording releases only its confirmed reservation for rescheduling', () async {
    final program = fixture.program;
    await fixture.repository.scheduleDispatcharrRecording(
      'p',
      fixture.channel,
      program,
      targetSourceId: fixture.recorder,
    );
    final recording = (await fixture.repository.dispatcharrRecordings('p')).single;
    await fixture.repository.deleteDispatcharrRecording('p', recording);
    expect(await fixture.state(), 'cancelled');
    expect(fixture.records, isEmpty);
    await fixture.repository.scheduleDispatcharrRecording(
      'p',
      fixture.channel,
      program,
      targetSourceId: fixture.recorder,
    );
    expect(await fixture.state(), 'transferred');
    expect(fixture.posts, 2);
    expect(fixture.records, hasLength(1));
  });

  test('legacy transfer ownership stays unresolved after current server listing and deletion', () async {
    final program = fixture.program;
    await fixture.repository.scheduleDispatcharrRecording(
      'p',
      fixture.channel,
      program,
      targetSourceId: fixture.recorder,
    );
    await fixture.database.customStatement(
      "UPDATE iptv_recording_schedules SET recording_id='1' WHERE state='transferred'",
    );

    final recording = (await fixture.repository.dispatcharrRecordings('p')).single;
    final beforeDelete = await fixture.database
        .customSelect('SELECT recording_id FROM iptv_recording_schedules')
        .getSingle();
    expect(beforeDelete.read<String>('recording_id'), '1');
    await fixture.repository.deleteDispatcharrRecording('p', recording);
    expect(await fixture.state(), 'transferred');
    final afterDelete = await fixture.database
        .customSelect('SELECT recording_id FROM iptv_recording_schedules')
        .getSingle();
    expect(afterDelete.read<String>('recording_id'), '1');

    await expectLater(
      fixture.repository.scheduleDispatcharrRecording('p', fixture.channel, program, targetSourceId: fixture.recorder),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'recording_schedule_exists')),
    );
    expect(fixture.posts, 1);
  });
}
