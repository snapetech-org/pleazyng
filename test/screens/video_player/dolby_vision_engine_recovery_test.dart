import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plezy/database/app_database.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/ids.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_display_criteria.dart';
import 'package:plezy/media/media_server_client.dart';
import 'package:plezy/media/media_source_info.dart';
import 'package:plezy/media/runtime_playback_capabilities.dart';
import 'package:plezy/media/server_capabilities.dart';
import 'package:plezy/models/transcode_quality_preset.dart';
import 'package:plezy/models/video_backend.dart';
import 'package:plezy/mpv/player/player_base.dart';
import 'package:plezy/providers/account_preferences_controller.dart';
import 'package:plezy/providers/companion_remote_provider.dart';
import 'package:plezy/providers/multi_server_provider.dart';
import 'package:plezy/providers/playback_state_provider.dart';
import 'package:plezy/providers/shader_provider.dart';
import 'package:plezy/screens/video_player_screen.dart';
import 'package:plezy/services/download_storage_service.dart';
import 'package:plezy/services/music/music_playback_service.dart';
import 'package:plezy/services/offline_watch_sync_service.dart';
import 'package:plezy/services/playback_coordinator.dart';
import 'package:plezy/services/playback_initialization_types.dart';
import 'package:plezy/services/playback_launch_observer.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/watch_together/providers/watch_together_provider.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/hdr_startup.dart';
import '../../test_helpers/io_fakes.dart';
import '../../test_helpers/media_items.dart';
import '../../test_helpers/mock_player_channels.dart';
import '../../test_helpers/multi_server_fixtures.dart';
import '../../test_helpers/playback_report_fakes.dart';
import '../../test_helpers/pump.dart';
import '../../test_helpers/stub_music_playback_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await initializeDateFormatting('en');
    final root = await Directory.systemTemp.createTemp('dolby_vision_engine_recovery_');
    final previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = FakePathProvider(root);
    addTearDown(() async {
      PathProviderPlatform.instance = previousPathProvider;
      DownloadStorageService.resetForTesting();
      RuntimePlaybackCapabilities.reset();
      await root.delete(recursive: true);
    });
    await installHdrStartupHarness();
    await SettingsService.instance.write(SettingsService.desktopAppleVideoBackend, VideoBackend.system);
    DownloadStorageService.resetForTesting();
    await DownloadStorageService.instance.initialize(SettingsService.instance);
  });

  testWidgets('a Profile 5 startup refusal retries the same file and resume point through mpv', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final client = _Profile5Client();
    final multi = testMultiServer(clients: [client]);
    final offlineWatch = OfflineWatchSyncService(database: db, serverManager: multi.manager);
    final account = AccountPreferencesController();
    final observer = PlaybackLaunchObserver(isCurrent: () => true);
    final key = GlobalKey<VideoPlayerScreenState>();
    final loads = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const window = MethodChannel('window_manager');
    const mediaControls = MethodChannel('com.edde746.os_media_controls/methods');
    const mediaEvents = MethodChannel('com.edde746.os_media_controls/events');
    const wakeChannel = 'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
    messenger.setMockMethodCallHandler(window, (call) async => call.method.startsWith('is') ? false : null);
    messenger.setMockMethodCallHandler(mediaControls, (_) async => null);
    messenger.setMockMethodCallHandler(mediaEvents, (_) async => null);
    messenger.setMockMessageHandler(wakeChannel, (_) async => const StandardMessageCodec().encodeMessage([]));
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() async {
      messenger.setMockMethodCallHandler(window, null);
      messenger.setMockMethodCallHandler(mediaControls, null);
      messenger.setMockMethodCallHandler(mediaEvents, null);
      messenger.setMockMessageHandler(wakeChannel, null);
      tester.view.reset();
      account.dispose();
      offlineWatch.dispose();
      await db.close();
    });

    const channel = 'com.plezy/mpv_player/dolby_vision_engine_recovery_test';
    await withMockPlayerChannels(
      channelNameBase: channel,
      methodChannelName: channel,
      eventChannelName: '$channel/events',
      methodHandler: (call) async {
        if (call.method == 'initialize') return true;
        if (call.method == 'getProperty' && (call.arguments as Map)['name'] == 'plezyng-dv-renderer') {
          return 'opengl-next';
        }
        if (call.method != 'command') return null;
        final args = (call.arguments as Map)['args'] as List;
        if (args.firstOrNull != 'loadfile') return null;
        loads.add(args[1] as String);
        final player = key.currentState!.player! as PlayerBase;
        player.handlePlayerEvent('start-file', {'sourceId': 1});
        player.handlePlayerEvent('file-loaded', {'sourceId': 1});
        player.handlePlayerEvent('playback-restart', {'sourceId': 1, 'positionSeconds': 77.0});
        return null;
      },
      testBody: () async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
              ChangeNotifierProvider<MultiServerProvider>.value(value: multi.provider),
              ChangeNotifierProvider<OfflineWatchSyncService>.value(value: offlineWatch),
              ChangeNotifierProvider<AccountPreferencesController>.value(value: account),
              ChangeNotifierProvider(create: (_) => CompanionRemoteProvider()),
              ChangeNotifierProvider(create: (_) => WatchTogetherProvider()),
              ChangeNotifierProvider(create: (_) => ShaderProvider()),
              ChangeNotifierProvider<MusicPlaybackService>(create: (_) => StubMusicPlaybackService()),
              Provider<AppDatabase>.value(value: db),
            ],
            child: MaterialApp(
              home: VideoPlayerScreen(
                key: key,
                metadata: testMediaItem(id: 'dolby', serverId: 'srv-1', backend: MediaBackend.jellyfin),
                selectedMediaSourceId: 'chosen-source',
                selectedQualityPreset: TranscodeQualityPreset.original,
                initialPosition: const Duration(seconds: 77),
                launchObserver: observer,
              ),
            ),
          ),
        );
        await pumpUntil(tester, () => loads.isNotEmpty, timeout: const Duration(seconds: 30));
        expect(client.engines, ['gstreamer', 'mpv']);
        expect(client.requests.map((request) => request.selectedMediaSourceId), ['chosen-source', 'chosen-source']);
        expect(client.requests.map((request) => request.startPosition), List.filled(2, const Duration(seconds: 77)));
        expect(loads, [_Profile5Client.url]);
        expect(observer.failure, isNull);
        expect(SettingsService.preferredVideoBackend, VideoBackend.system);

        var shutdownDone = false;
        final shutdown = PlaybackCoordinator.instance.shutdownVideo().whenComplete(() => shutdownDone = true);
        await pumpUntil(tester, () => shutdownDone);
        await shutdown;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }, skip: !Platform.isLinux);
}

class _Profile5Client with PlaybackReportRecorder implements MediaServerClient {
  static const url = 'https://example.invalid/profile5.mp4';
  final engines = <String>[];
  final requests = <PlaybackInitializationOptions>[];

  @override
  ServerId get serverId => ServerId('srv-1');
  @override
  String get serverName => 'Server';
  @override
  MediaBackend get backend => MediaBackend.jellyfin;
  @override
  ServerCapabilities get capabilities => ServerCapabilities.jellyfin;
  @override
  double get watchedThreshold => 0.9;
  @override
  bool get marksWatchedOnPlaybackStopped => true;
  @override
  Map<String, String> get streamHeaders => const {};

  @override
  Future<PlaybackInitializationResult> getPlaybackInitialization(PlaybackInitializationOptions options) async {
    requests.add(options);
    engines.add(RuntimePlaybackCapabilities.negotiationEngine);
    final source = MediaSourceInfo(
      videoUrl: url,
      displayCriteria: const MediaDisplayCriteria(doviProfile: 5, doviRpuPresent: true),
      audioTracks: const [],
      subtitleTracks: const [],
      chapters: const [],
    );
    if (options.requestsCompatibleDolbyVisionRendition(source, container: 'mp4')) {
      throw DolbyVisionCompatibilityException(
        'No compatible Dolby Vision route is available.',
        source: source.displayCriteria,
        container: 'mp4',
      );
    }
    return PlaybackInitializationResult(availableVersions: const [], videoUrl: url, mediaInfo: source);
  }

  @override
  Future<PlaybackExtras> fetchPlaybackExtras(
    String itemId, {
    String? introPattern,
    String? creditsPattern,
    bool forceChapterFallback = false,
    bool forceRefresh = false,
  }) async => PlaybackExtras(chapters: const [], markers: const []);

  @override
  Future<PlaybackExtras?> fetchPlaybackExtrasFromCacheOnly(
    String itemId, {
    String? introPattern,
    String? creditsPattern,
    bool forceChapterFallback = false,
  }) async => null;

  @override
  Future<void> onPlaybackReport(PlaybackReportCall call) async {}

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
