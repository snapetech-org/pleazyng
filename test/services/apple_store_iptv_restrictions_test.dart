import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/database/app_database.dart';
import 'package:plezy/iptv/iptv_hls_archive.dart';
import 'package:plezy/iptv/iptv_models.dart';
import 'package:plezy/iptv/iptv_scheduled_stream_recorder.dart';
import 'package:plezy/iptv/iptv_source_repository.dart';
import 'package:plezy/models/livetv_channel.dart';
import 'package:plezy/models/livetv_program.dart';
import 'package:plezy/services/remote_streams/remote_stream_models.dart';
import 'package:plezy/services/remote_streams/remote_streaming_provider.dart';
import 'package:plezy/screens/settings/remote_streaming_settings_screen.dart';
import 'package:plezy/utils/apple_store_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Apple Store profile blocks user IPTV recording paths', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    final repository = IptvSourceRepository(database);

    await expectLater(
      repository.scheduleLocalRecording(
        'profile',
        LiveTvChannel(key: 'channel', title: 'Channel', iptvSourceId: 'source', iptvChannelId: 'channel'),
        LiveTvProgram(title: 'Programme', beginsAt: 1, endsAt: 2),
      ),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'recording_disabled')),
    );
    await expectLater(
      repository.beginLocalRecording(
        IptvLocalRecording(
          id: 'recording',
          profileId: 'profile',
          sourceId: 'source',
          channelId: 'channel',
          title: 'Programme',
          programmeTitle: 'Programme',
          filePath: '/tmp/recording.ts',
          startedAt: DateTime.now(),
          completedAt: null,
          durationSeconds: null,
          sizeBytes: null,
          state: 'recording',
          errorCode: null,
        ),
      ),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'recording_disabled')),
    );
    await expectLater(
      repository.scheduleDispatcharrRecording(
        'profile',
        LiveTvChannel(key: 'channel', title: 'Channel', iptvSourceId: 'source', iptvChannelId: 'channel'),
        LiveTvProgram(title: 'Programme', beginsAt: 1, endsAt: 2),
      ),
      throwsA(isA<IptvImportException>().having((error) => error.code, 'code', 'recording_disabled')),
    );
    await expectLater(
      repository.seriesRules.add('profile', 'source', 'channel', 'Programme', 1),
      throwsUnsupportedError,
    );

    await repository.recoverLocalRecordingSchedules();
    expect(await repository.dueLocalRecordingSchedules(), isEmpty);
    expect(await repository.localRecordingSchedules(profileId: 'profile'), isEmpty);
    expect(await repository.localRecordings('profile'), isEmpty);
    expect(await repository.dispatcharrRecordings('profile'), isEmpty);
    expect(await repository.dispatcharrRules('profile'), isEmpty);
    expect(await repository.seriesRules.list('profile'), isEmpty);

    final recorder = IptvScheduledStreamRecorder(
      uri: Uri.parse('https://example.invalid/live.m3u8'),
      allowHttp: false,
      outputFile: File('/tmp/recording.ts'),
      endsAt: DateTime.now().add(const Duration(seconds: 1)),
    );
    await expectLater(recorder.record(), throwsUnsupportedError);

    final archive = IptvHlsArchive(
      uri: Uri.parse('https://example.invalid/live.m3u8'),
      allowHttp: false,
      headers: const {},
      output: File('/tmp/recording.m3u8'),
      directory: Directory('/tmp/recording'),
      endsAt: DateTime.now().add(const Duration(seconds: 1)),
    );
    await expectLater(archive.record(), throwsUnsupportedError);
  }, skip: !appleStoreRestricted);

  test('Apple Store profile skips Stremio account restoration and background work', () async {
    final streaming = RemoteStreamingProvider();
    addTearDown(streaming.dispose);

    streaming.attachProfile('profile');
    await streaming.runBackgroundProfile('profile', DateTime.now().add(const Duration(minutes: 1)));

    expect(streaming.profileId, isNull);
    expect(streaming.isReady, isFalse);
    expect(streaming.addons, isEmpty);
    expect(streaming.preparationJobs, isEmpty);
    await expectLater(
      streaming.inspectAddon('https://example.invalid/manifest.json', allowHttp: false),
      throwsA(
        isA<RemoteProviderException>().having((error) => error.reason, 'reason', RemoteProviderFailure.unsupported),
      ),
    );
    await expectLater(
      streaming.setNativePeerEnabled(true),
      throwsA(
        isA<RemoteProviderException>().having((error) => error.reason, 'reason', RemoteProviderFailure.unsupported),
      ),
    );
    await expectLater(
      streaming.browseCloud(RemoteStreamService.realDebrid),
      throwsA(
        isA<RemoteProviderException>().having((error) => error.reason, 'reason', RemoteProviderFailure.unsupported),
      ),
    );
    await expectLater(
      streaming.resolveHosterLink(Uri.parse('https://example.invalid/file'), service: RemoteStreamService.realDebrid),
      throwsA(
        isA<RemoteProviderException>().having((error) => error.reason, 'reason', RemoteProviderFailure.unsupported),
      ),
    );
    expect(
      (await streaming.streamsFor(const RemoteStreamRequest(type: 'movie', id: 'id', title: 'Title'))).candidates,
      isEmpty,
    );
    await expectLater(
      streaming.removeAddon('addon'),
      throwsA(
        isA<RemoteProviderException>().having((error) => error.reason, 'reason', RemoteProviderFailure.unsupported),
      ),
    );
  }, skip: !appleStoreRestricted);

  testWidgets('Apple Store remote streaming settings has no Stremio or debrid controls', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RemoteStreamingSettingsScreen()));

    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(TextField), findsNothing);
  }, skip: !appleStoreRestricted);
}
