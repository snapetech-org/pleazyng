import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/profiles/active_profile_provider.dart';
import 'package:plezy/services/music/apple_music_kit_client.dart';
import 'package:plezy/services/music/apple_music_playback_service.dart';
import 'package:plezy/services/playback_coordinator.dart';

const _song = AppleMusicSong(id: 'one', title: 'One', artist: 'Artist');
const _second = AppleMusicSong(id: 'two', title: 'Two', artist: 'Artist');

class _Profiles extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? activeId = 'profile-one';
  @override
  int identityMutationGeneration = 0;
  @override
  bool isBinding = false;
  @override
  bool lastBindingSucceeded = true;
  void beginRebind() {
    isBinding = true;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client extends AppleMusicKitClient {
  final calls = <String>[];
  Completer<void>? pending;
  Completer<void>? stopPending;
  Object? stateError;
  Object? controlError;
  int stateReads = 0;
  Map<String, Object?> state = {'status': 'playing', 'id': 'one', 'position': 10, 'duration': 100};
  @override
  Future<void> playQueue(List<AppleMusicSong> songs, {int start = 0}) async {
    calls.add('play:${songs.map((s) => s.id).join(',')}:$start');
    await pending?.future;
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    await stopPending?.future;
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    if (controlError != null) throw controlError!;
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
  Future<Map<String, Object?>> playbackState() async {
    stateReads++;
    if (stateError != null) throw stateError!;
    return state;
  }
}

class _OnDispose extends StatefulWidget {
  const _OnDispose({required this.onDispose});
  final VoidCallback onDispose;

  @override
  State<_OnDispose> createState() => _OnDisposeState();
}

class _OnDisposeState extends State<_OnDispose> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }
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

  test('an OS interruption retains the queue without forcing playback to resume', () async {
    await playback.play([_song]);
    client.state = {'status': 'interrupted', 'position': 10};
    await playback.refresh();
    expect(playback.current, _song);
    expect(playback.queue, [_song]);
    expect(playback.playing, isFalse);
    expect(client.calls, ['play:one:0']);
  });

  test('stop cancels a play request still waiting for another player to retire', () async {
    final pending = Completer<void>();
    Future<void> shutdown() => pending.future;
    coordinator.registerVideoSession(shutdown: shutdown);
    addTearDown(() => coordinator.unregisterVideoSession(shutdown));
    final opening = playback.play([_song]);
    await Future<void>.delayed(Duration.zero);
    await playback.stop();
    pending.complete();
    await opening;
    expect(client.calls, isEmpty);
    expect(playback.current, isNull);
  });

  test('a new queue waits for the previous native stop to finish', () async {
    await playback.play([_song]);
    client.stopPending = Completer<void>();
    final stopping = playback.stop();
    final opening = playback.play([_second]);
    await Future<void>.delayed(Duration.zero);
    expect(client.calls, ['play:one:0', 'stop']);
    client.stopPending!.complete();
    await stopping;
    client.state['id'] = 'two';
    await opening;
    expect(client.calls, ['play:one:0', 'stop', 'play:two:0']);
    expect(playback.current, _second);
  });

  test('a stop while a previous stop is pending also cancels the replacement queue', () async {
    await playback.play([_song]);
    client.stopPending = Completer<void>();
    final opening = playback.play([_second]);
    await Future<void>.delayed(Duration.zero);
    final stopping = playback.stop();
    client.stopPending!.complete();
    await Future.wait([opening, stopping]);
    expect(client.calls, ['play:one:0', 'stop']);
    expect(playback.current, isNull);
  });

  test('polling errors retain controls and a later native state clears the failure', () async {
    await playback.play([_song]);
    client.stateError = const FormatException('invalid native reply');
    await playback.refresh();
    expect(playback.errorCode, 'PLAYBACK_STATE_UNAVAILABLE');
    expect(playback.current, _song);
    client.stateError = null;
    await playback.refresh();
    expect(playback.errorCode, isNull);
  });

  test('revocation reported by a control command retires playback ownership', () async {
    await playback.play([_song]);
    client.controlError = const AppleMusicKitException('INVALID_OR_UNAUTHORIZED');
    await playback.toggle();
    expect(playback.current, isNull);
    expect(client.calls.last, 'stop');
  });

  test('common seek controls stay inside the actual track duration', () async {
    await playback.play([_song]);
    await playback.seek(const Duration(seconds: -20));
    await playback.seek(const Duration(hours: 1));
    expect(client.calls, containsAllInOrder(['seek:0', 'seek:100']));
  });

  test('a rebind retires audio before the new profile is authorized', () async {
    final profiles = _Profiles();
    playback.bindProfile(profiles);
    await playback.play([_song]);
    profiles.beginRebind();
    await Future<void>.delayed(Duration.zero);
    expect(client.calls, ['play:one:0', 'stop']);
    expect(playback.current, isNull);
    await playback.play([_second]);
    expect(client.calls, ['play:one:0', 'stop']);
    profiles.dispose();
  });

  test('lifecycle polling follows the service even without a mounted mini player', () async {
    await playback.play([_song]);
    final before = client.stateReads;
    playback.didChangeAppLifecycleState(AppLifecycleState.paused);
    client.state['position'] = 40;
    playback.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(client.stateReads, before + 1);
    expect(playback.position, const Duration(seconds: 40));
  });

  testWidgets('profile teardown releases ownership while mounted controls wait for the frame', (tester) async {
    await playback.play([_song]);
    Widget screen({required bool withSession}) => Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          ListenableBuilder(listenable: playback, builder: (_, _) => Text(playback.current?.id ?? 'stopped')),
          if (withSession)
            _OnDispose(
              onDispose: () {
                unawaited(playback.stop());
                expect(playback.current, isNull);
                expect(coordinator.hasConnectorAudioSession, isFalse);
              },
            ),
        ],
      ),
    );
    await tester.pumpWidget(screen(withSession: true));
    await tester.pumpWidget(screen(withSession: false));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('stopped'), findsOneWidget);
    expect(client.calls, ['play:one:0', 'stop']);
  });

  testWidgets('deferred retirement notification cannot stop the replacement queue', (tester) async {
    await playback.play([_song]);
    Future<void>? replacement;
    await tester.pumpWidget(
      _OnDispose(
        onDispose: () {
          unawaited(playback.stop());
          client.state['id'] = 'two';
          replacement = playback.play([_second]);
        },
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await replacement;
    expect(tester.takeException(), isNull);
    expect(playback.current, _second);
    expect(coordinator.hasConnectorAudioSession, isTrue);
    expect(client.calls, ['play:one:0', 'stop', 'play:two:0']);
    await playback.stop();
  });
}
