import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:plezy/providers/playback_state_provider.dart';
import 'package:plezy/services/parental_controls_service.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/sources/source_controller.dart';
import 'package:plezy/sources/source_database.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/sources/source_playback.dart';
import 'package:plezy/screens/sources/source_video_navigation.dart';

import '../services/music/music_playback_service_test.dart' show FakePlayer, FakeMediaControlsManager;
import '../test_helpers/prefs.dart';
import 'fixtures/memory_sources.dart';

class _Controls extends FakeMediaControlsManager {
  @override
  Future<void> setBackgroundMode(bool enabled) async {}

  @override
  Future<void> updateFileMetadata({
    required String title,
    String? author,
    String? album,
    Duration? duration,
    Uint8List? artwork,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late SourceDatabase database;
  late MemorySources sources;
  late SourcePlayback playback;
  late FakePlayer player;
  late _Controls controls;
  const audioFile = PublicationFile(id: 'audio', name: 'episode.mp3', mimeType: 'audio/mpeg', durationMs: 60000);
  const audioEntry = SourceEntry(
    sourceId: 'open:session',
    id: 'playing-audio',
    title: 'Playing audio',
    kind: SourceItemKind.audiobook,
    files: [audioFile],
  );
  const videoFile = PublicationFile(id: 'video', name: 'episode.mp4', mimeType: 'video/mp4', durationMs: 60000);
  const videoEntry = SourceEntry(
    sourceId: 'open:session',
    id: 'restricted-video',
    title: 'Restricted video',
    kind: SourceItemKind.video,
    files: [videoFile],
  );

  setUp(() async {
    resetSharedPreferencesForTest();
    final settings = await SettingsService.getInstance();
    directory = await Directory.systemTemp.createTemp('source-video-navigation-');
    database = SourceDatabase(NativeDatabase.memory());
    sources = MemorySources(SourceRepository(database), directory);
    player = FakePlayer();
    controls = _Controls();
    playback = SourcePlayback(
      sources,
      playerFactory: (_) => player,
      controlsFactory: () => controls,
      wakelockToggle: (_) async {},
    );
    await playback.start(
      audioEntry,
      audioEntry.audio,
      localOverrides: {'audio': Uri.file('${directory.path}/episode.mp3')},
    );
    await settings.write(SettingsService.parentalControlsEnabled, true);
    await settings.write(SettingsService.parentalControlsBlockUnrated, true);
    await settings.write(SettingsService.parentalControlsPinHash, null);
    ParentalControlsService.lockNow();
  });

  tearDown(() async {
    ParentalControlsService.lockNow();
    await playback.stop();
    playback.dispose();
    controls.closeControllers();
    sources.dispose();
    await database.close();
    await directory.delete(recursive: true);
  });

  testWidgets('denied restricted video leaves current audio playing', (tester) async {
    final state = PlaybackStateProvider();
    addTearDown(state.dispose);
    late BuildContext context;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SourceController>.value(value: sources),
          ChangeNotifierProvider<SourcePlayback>.value(value: playback),
          ChangeNotifierProvider<PlaybackStateProvider>.value(value: state),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(playback.active, isTrue);

    await openSourceVideo(context, videoEntry, [videoFile]);

    expect(playback.active, isTrue);
    expect(player.stopCalls, 0);
    expect(state.isQueueActive, isFalse);
  });
}
