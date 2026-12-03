import 'dart:async';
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
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_server_client.dart';
import 'package:plezy/media/media_source_info.dart';
import 'package:plezy/media/media_version.dart';
import 'package:plezy/media/runtime_playback_capabilities.dart';
import 'package:plezy/media/server_capabilities.dart';
import 'package:plezy/models/transcode_quality_preset.dart';
import 'package:plezy/models/video_backend.dart';
import 'package:plezy/mpv/models.dart';
import 'package:plezy/mpv/player/player_base.dart';
import 'package:plezy/profiles/active_profile_provider.dart';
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
import 'package:plezy/services/scrub_preview_source.dart';
import 'package:plezy/services/settings_service.dart';
import 'package:plezy/watch_together/providers/watch_together_provider.dart';
import 'package:provider/provider.dart';

import 'hdr_startup.dart';
import 'io_fakes.dart';
import 'media_items.dart';
import 'mock_player_channels.dart';
import 'multi_server_fixtures.dart';
import 'playback_report_fakes.dart';
import 'pump.dart';
import 'stub_music_playback_service.dart';
import 'profile_stack.dart';

void registerDolbyVisionRecoveryTest(DolbyVisionRecoveryScenario scenario) {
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
    DownloadStorageService.resetForTesting();
    await DownloadStorageService.instance.initialize(SettingsService.instance);
  });

  final description = switch (scenario) {
    DolbyVisionRecoveryScenario.initial =>
      'a Profile 5 startup refusal retries the same file and resume point through mpv',
    DolbyVisionRecoveryScenario.running =>
      'a playing Profile 5 source retries verified server video at its current playhead',
    DolbyVisionRecoveryScenario.reload =>
      'a rejected Profile 5 replacement retries the replacement and keeps its resume point',
    DolbyVisionRecoveryScenario.baseLayer =>
      'Profile 8.1 base-layer rejection retries server HDR when the paired engine is unavailable',
  };
  testWidgets(description, (tester) async {
    await SettingsService.instance.write(
      SettingsService.desktopAppleVideoBackend,
      scenario == DolbyVisionRecoveryScenario.initial ? VideoBackend.system : VideoBackend.mpv,
    );
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final profileStack = await ProfileStack.create(db: db, withStorage: false);
    final client = _DolbyVisionClient(scenario);
    final multi = testMultiServer(clients: [client]);
    final offlineWatch = OfflineWatchSyncService(database: db, serverManager: multi.manager);
    final account = AccountPreferencesController();
    final observer = PlaybackLaunchObserver(isCurrent: () => true);
    final key = GlobalKey<VideoPlayerScreenState>();
    final loads = <String>[];
    final appliedVideoFilters = <String>[];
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
      await profileStack.dispose();
      await db.close();
    });

    const channel = 'com.plezy/mpv_player/dolby_vision_engine_recovery_test';
    Future<Object?> handlePlayerMethod(MethodCall call) async {
      if (call.method == 'initialize') return true;
      if (call.method == 'getProperty' && (call.arguments as Map)['name'] == 'plezyng-dv-renderer') {
        return 'opengl-next';
      }
      if (call.method == 'getProperty' && (call.arguments as Map)['name'] == 'plezyng-dv-engine') {
        return scenario == DolbyVisionRecoveryScenario.baseLayer ? null : 'plezyng-dv-fel-v1';
      }
      if (call.method == 'setProperty' && (call.arguments as Map)['name'] == 'dv-base-layer-only') {
        throw PlatformException(code: 'SET_PROPERTY_FAILED', message: 'property not found');
      }
      if (call.method != 'command') return null;
      final args = (call.arguments as Map)['args'] as List;
      if (args.firstOrNull == 'vf' && args[1] == 'add') appliedVideoFilters.add(args[2] as String);
      if (args.firstOrNull != 'loadfile') return null;
      final url = args[1] as String;
      loads.add(url);
      if (scenario == DolbyVisionRecoveryScenario.reload && url == _DolbyVisionClient.url) {
        throw PlatformException(code: PlayerError.videoCodecUnsupported, message: 'Selected decoder rejected DV');
      }
      final sourceId = loads.length;
      final player = key.currentState!.player! as PlayerBase;
      player.handlePlayerEvent('start-file', {'sourceId': sourceId});
      player.handlePlayerEvent('file-loaded', {'sourceId': sourceId});
      player.handlePlayerEvent('playback-restart', {'sourceId': sourceId, 'positionSeconds': 77.0});
      return null;
    }

    const workspaceMethod = MethodChannel('$channel/workspace');
    const workspaceEvents = MethodChannel('$channel/workspace/events');
    messenger.setMockMethodCallHandler(workspaceMethod, handlePlayerMethod);
    messenger.setMockMethodCallHandler(workspaceEvents, (_) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(workspaceMethod, null);
      messenger.setMockMethodCallHandler(workspaceEvents, null);
    });
    await withMockPlayerChannels(
      channelNameBase: channel,
      methodChannelName: channel,
      eventChannelName: '$channel/events',
      methodHandler: handlePlayerMethod,
      testBody: () async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(create: (_) => PlaybackStateProvider()),
              ChangeNotifierProvider<MultiServerProvider>.value(value: multi.provider),
              ChangeNotifierProvider<ActiveProfileProvider>.value(value: profileStack.active),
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
        if (scenario == DolbyVisionRecoveryScenario.initial) {
          expect(client.engines, ['gstreamer', 'gstreamer', 'mpv']);
          expect(client.requests.map((request) => request.selectedMediaSourceId), List.filled(3, 'chosen-source'));
          expect(client.requests.map((request) => request.startPosition), List.filled(3, const Duration(seconds: 77)));
          expect(loads, [_DolbyVisionClient.url]);
          expect(SettingsService.preferredVideoBackend, VideoBackend.system);
        } else {
          final player = key.currentState!.player! as PlayerBase;
          player.handlePropertyChange('time-pos', 121.0, sourceId: 1);
          await tester.pump();
          // The public PlayerState is throttled by a real Stopwatch, which
          // fake frame pumps do not advance. Wait for that throttle window,
          // then deliver another backend tick before testing the snapshot.
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
          player.handlePropertyChange('time-pos', 121.0, sourceId: 1);
          await tester.pump();
          if (scenario == DolbyVisionRecoveryScenario.reload) {
            await pumpUntil(tester, () => key.currentState!.debugMediaControlsActiveForTesting);
            unawaited(key.currentState!.debugSwitchPlaybackSourceForTesting(newMediaIndex: 1));
          } else {
            player.errorController.add(
              const PlayerError('Decoder rejected Dolby Vision parameters', cause: PlayerError.videoCodecUnsupported),
            );
          }
          await pumpUntil(tester, () => loads.length >= (scenario == DolbyVisionRecoveryScenario.reload ? 3 : 2));
          final request = client.requests.last;
          expect(request.startPosition, const Duration(seconds: 121));
          if (scenario == DolbyVisionRecoveryScenario.baseLayer) {
            expect(request.forceVideoConversion, isTrue);
            expect(loads, [_DolbyVisionClient.profile8, _DolbyVisionClient.converted]);
            expect(appliedVideoFilters, contains('@pleazy-dv-base:format=dolbyvision=no'));
          } else {
            expect(request.forceVideoConversion, isTrue);
            expect(
              request.selectedMediaSourceId,
              scenario == DolbyVisionRecoveryScenario.reload ? 'profile5-source' : 'chosen-source',
            );
            expect(loads, [
              if (scenario == DolbyVisionRecoveryScenario.reload) _DolbyVisionClient.sdr,
              _DolbyVisionClient.url,
              _DolbyVisionClient.converted,
            ]);
          }
          expect(client.requests, hasLength(scenario == DolbyVisionRecoveryScenario.reload ? 3 : 2));
        }
        expect(observer.failure, isNull);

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

enum DolbyVisionRecoveryScenario { initial, running, reload, baseLayer }

class _DolbyVisionClient with PlaybackReportRecorder implements MediaServerClient {
  _DolbyVisionClient(this.scenario);

  final DolbyVisionRecoveryScenario scenario;
  static const url = 'https://example.invalid/profile5.mp4';
  static const profile8 = 'https://example.invalid/profile8.mp4';
  static const sdr = 'https://example.invalid/original-sdr.mp4';
  static const converted = 'https://example.invalid/verified-sdr.m3u8';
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
  bool get isOfflineMode => false;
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
    final index = options.selectedMediaIndex;
    final sourceId = scenario == DolbyVisionRecoveryScenario.reload && index == 1 ? 'profile5-source' : 'chosen-source';
    final isOriginalSdr = scenario == DolbyVisionRecoveryScenario.reload && index == 0;
    final transcode = options.requiresServerVideo;
    final videoUrl = transcode
        ? converted
        : isOriginalSdr
        ? sdr
        : scenario == DolbyVisionRecoveryScenario.baseLayer
        ? profile8
        : url;
    final source = MediaSourceInfo(
      videoUrl: videoUrl,
      mediaIndex: index,
      mediaSourceId: sourceId,
      displayCriteria: transcode || isOriginalSdr
          ? null
          : scenario == DolbyVisionRecoveryScenario.baseLayer
          ? const MediaDisplayCriteria(doviProfile: 8, doviCompatibilityId: 1)
          : const MediaDisplayCriteria(doviProfile: 5, doviRpuPresent: true),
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
    return PlaybackInitializationResult(
      availableVersions: const [
        MediaVersion(id: 'chosen-source', container: 'mp4'),
        MediaVersion(id: 'profile5-source', container: 'mp4'),
      ],
      videoUrl: videoUrl,
      mediaInfo: source,
      selectedMediaIndex: index,
      selectedMediaSourceId: sourceId,
      isTranscoding: transcode,
      playMethod: transcode ? 'Transcode' : 'DirectPlay',
    );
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
  Future<ScrubPreviewSource?> createScrubPreviewSource({
    required MediaItem item,
    required MediaSourceInfo mediaSource,
  }) async => null;

  @override
  Future<void> onPlaybackReport(PlaybackReportCall call) async {}

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
