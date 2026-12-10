import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/music/apple_music_kit_client.dart';
import 'package:plezy/services/music/apple_music_playback_service.dart';
import 'package:plezy/services/playback_coordinator.dart';

const _song = AppleMusicSong(id: 'one', title: 'One', artist: 'Artist');
const _second = AppleMusicSong(id: 'two', title: 'Two', artist: 'Artist');

class _Client extends AppleMusicKitClient {
  final calls = <String>[];
  Completer<void>? pending;
  Map<String, Object?> state = {'status': 'playing', 'id': 'one', 'position': 10, 'duration': 100};
  @override
  Future<void> playQueue(List<AppleMusicSong> songs, {int start = 0}) async {
    calls.add('play:${songs.map((s) => s.id).join(',')}:$start');
    await pending?.future;
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    state['status'] = 'paused';
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    state['status'] = 'playing';
  }

  @override
  Future<void> next() async {
    calls.add('next');
    state['id'] = 'two';
  }

  @override
  Future<void> previous() async {
    calls.add('previous');
    state['id'] = 'one';
  }

  @override
  Future<void> seek(Duration position) async {
    calls.add('seek:${position.inSeconds}');
    state['position'] = position.inSeconds;
  }

  @override
  Future<Map<String, Object?>> playbackState() async => state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final coordinator = PlaybackCoordinator.instance;
  late _Client client;
  late AppleMusicPlaybackService playback;
  setUp(() {
    client = _Client();
    playback = AppleMusicPlaybackService(client, pollInterval: const Duration(hours: 1));
  });
  tearDown(() async {
    await playback.stop();
    playback.dispose();
  });

  test('queue and controls follow native state without owning a connector route', () async {
    await playback.play([_song, _second]);
    expect(playback.current, _song);
    expect(playback.position, const Duration(seconds: 10));
    expect(playback.queue, [_song, _second]);
    await playback.toggle();
    expect(playback.playing, false);
    await playback.toggle();
    expect(playback.playing, true);
    await playback.next();
    expect(playback.current, _second);
    await playback.previous();
    expect(playback.current, _song);
    await playback.seek(const Duration(seconds: 30));
    expect(playback.position, const Duration(seconds: 30));
  });

  for (final claim in <String, Future<void> Function()>{
    'video': () => coordinator.claimVideo(),
    'files': () => coordinator.claimFiles(),
    'music': coordinator.claimMusic,
    'karaoke': coordinator.claimKaraoke,
  }.entries) {
    test('${claim.key} retires native subscription playback before taking audio', () async {
      await playback.play([_song]);
      await claim.value();
      expect(client.calls, ['play:one:0', 'stop']);
      expect(playback.current, isNull);
      expect(playback.playing, false);
    });
  }

  test('a late catalog result cannot reclaim audio after a competing player', () async {
    client.pending = Completer<void>();
    final opening = playback.play([_song]);
    while (client.calls.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    await coordinator.claimVideo();
    client.pending!.complete();
    await opening;
    expect(playback.current, isNull);
    expect(client.calls, ['play:one:0', 'stop']);
  });

  test('a later playback claim wins while the connector waits for video retirement', () async {
    final pending = Completer<void>();
    Future<void> shutdown() => pending.future;
    coordinator.registerVideoSession(shutdown: shutdown);
    addTearDown(() => coordinator.unregisterVideoSession(shutdown));
    final opening = playback.play([_song]);
    await Future<void>.delayed(Duration.zero);
    await coordinator.claimMusic();
    pending.complete();
    await opening;
    expect(client.calls, isEmpty);
    expect(playback.current, isNull);
  });

  test('native queue completion releases the ownership registration', () async {
    await playback.play([_song]);
    client.state = {'status': 'stopped', 'position': 0};
    await playback.refresh();
    expect(playback.current, isNull);
    expect(playback.queue, isEmpty);
    expect(client.calls.last, 'stop');
  });
}
