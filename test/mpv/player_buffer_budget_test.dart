import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/mpv/player/player_buffer_budget.dart';
import 'package:plezy/mpv/player/player_native.dart';

import '../test_helpers/mock_player_channels.dart';

const mib = 1024 * 1024;

PlayerBufferBudget request(int ahead, int back, {int floor = 32}) =>
    PlayerBufferBudget(aheadBytes: ahead * mib, backBytes: back * mib, minimumAheadBytes: floor * mib);

Future<void> settle() => Future<void>.delayed(Duration.zero);

class _BudgetProbePlayer extends PlayerNative {
  _BudgetProbePlayer() : super(listenToNativeEvents: false);

  void markInitialized() => initialized = true;
  Future<PlayerBufferBudget?> readBudget() => readPlayerBufferBudget();
  Future<void> applyBudget(PlayerBufferBudget budget) => applyPlayerBufferBudget(budget);
  void endSource() => onPlayerBufferSourceEnded();
  void observeRate(int bytes) => observePlayerBufferRate(bytes);
}

Future<void> _withPacketProperties(
  Future<void> Function(_BudgetProbePlayer player, Map<String, String> properties) body, {
  void Function(String name)? onRead,
}) async {
  final properties = <String, String>{
    'demuxer-max-bytes': '${100 * mib}',
    'demuxer-max-back-bytes': '${48 * mib}',
    'file-size': '${100 * mib}',
    'duration': '100',
  };
  await withMockPlayerChannels(
    methodChannelName: 'com.plezy/mpv_player',
    eventChannelName: 'com.plezy/mpv_player/events',
    methodHandler: (call) async {
      if (call.method == 'getProperty') {
        final name = (call.arguments as Map)['name'] as String;
        onRead?.call(name);
        return properties[name];
      }
      if (call.method == 'setProperty') {
        final args = call.arguments as Map;
        final name = (args['name'] as String).replaceFirst('file-local-options/', '');
        final value = args['value'] as String;
        properties[name] = value.endsWith('MiB') ? '${int.parse(value.replaceFirst('MiB', '')) * mib}' : value;
      }
      return call.method == 'initialize' ? true : null;
    },
    testBody: () async {
      final player = _BudgetProbePlayer()..markInitialized();
      try {
        await body(player, properties);
      } finally {
        await player.dispose();
      }
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only loaded sessions register and stale end events cannot release a successor', () async {
    await _withPacketProperties((player, _) async {
      expect(PlayerBufferBudgets.instance.activeSessionCount, 0);
      player.handlePlayerEvent('start-file', {'sourceId': 1});
      await settle();
      expect(PlayerBufferBudgets.instance.activeSessionCount, 1);
      player.handlePlayerEvent('file-loaded', {'sourceId': 1});
      await settle();
      expect(PlayerBufferBudgets.instance.activeSessionCount, 1);
      player.handlePlayerEvent('end-file', {'sourceId': 0, 'reason': 'stop'});
      expect(PlayerBufferBudgets.instance.activeSessionCount, 1);
      player.handlePlayerEvent('end-file', {'sourceId': 1, 'reason': 'stop'});
      expect(PlayerBufferBudgets.instance.activeSessionCount, 0);
    });
  });

  test('file-local DVR budgets and temporary shares do not replace the next file request', () async {
    await _withPacketProperties((player, properties) async {
      expect(await player.readBudget(), request(100, 48));
      await player.applyBudget(request(60, 0));
      await player.setProperty('demuxer-max-bytes', '80MiB');
      expect(await player.readBudget(), request(80, 48));
      await player.setProperty('file-local-options/demuxer-max-bytes', '32MiB');
      await player.setProperty('file-local-options/demuxer-max-back-bytes', '64MiB');
      final local = await player.readBudget();
      expect(local, request(32, 64));
      expect(local!.minimumAheadBytes, 32 * mib);
      await player.applyBudget(request(32, 16));
      // Emulate mpv resetting file-local options to the values it backed up.
      properties['demuxer-max-bytes'] = '${80 * mib}';
      properties['demuxer-max-back-bytes'] = '0';
      player.endSource();
      final restored = await player.readBudget();
      expect(restored, request(80, 48));
      expect(restored!.minimumAheadBytes, 80 * mib, reason: 'the explicit global forward request stays protected');
    });
  });

  test('gradually rising stream rates refresh their floor cumulatively', () async {
    var reads = 0;
    await _withPacketProperties(
      (player, _) async {
        player.handlePlayerEvent('start-file', {'sourceId': 1});
        await settle();
        final before = reads;
        for (var step = 1; step <= 6; step++) {
          player.observeRate(mib + step * 100 * 1024);
          await settle();
        }
        expect(reads, greaterThan(before));
      },
      onRead: (name) {
        if (name == 'file-size') reads++;
      },
    );
  });

  test('forward buffers share the pool before backward history', () {
    final budgets = distributePlayerBuffers({'one': request(100, 48), 'two': request(100, 48)}, totalBytes: 240 * mib);
    expect(budgets['one']!.aheadBytes, 100 * mib);
    expect(budgets['two']!.aheadBytes, 100 * mib);
    expect(budgets['one']!.backBytes, 20 * mib);
    expect(budgets['two']!.backBytes, 20 * mib);
  });

  test('concurrent read-ahead shares spare bytes while respecting stream floors', () {
    final budgets = distributePlayerBuffers({
      'highBitrate': request(160, 50, floor: 90),
      'ordinary': request(100, 48),
    }, totalBytes: 160 * mib);
    expect(budgets['highBitrate']!.aheadBytes, greaterThanOrEqualTo(90 * mib));
    expect(budgets['ordinary']!.aheadBytes, greaterThanOrEqualTo(32 * mib));
    expect(budgets.values.fold(0, (sum, value) => sum + value.totalBytes), 160 * mib);
    expect(budgets.values.every((value) => value.backBytes == 0), isTrue);
  });

  test('explicit and high-bitrate floors can exceed the soft process allowance', () {
    final budgets = distributePlayerBuffers({
      'custom': request(300, 48, floor: 300),
      'remux': request(100, 48, floor: 90),
    }, totalBytes: 128 * mib);
    expect(budgets['custom']!.aheadBytes, 300 * mib);
    expect(budgets['remux']!.aheadBytes, 90 * mib);
    expect(budgets.values.every((value) => value.backBytes == 0), isTrue);
  });

  test('closing a session restores the remaining requested budget', () async {
    final coordinator = PlayerBufferBudgets(totalBytes: 240 * mib, observeLifecycle: false);
    final one = <PlayerBufferBudget>[];
    final two = <PlayerBufferBudget>[];
    coordinator.acquire('one', request(100, 48), (budget) async => one.add(budget));
    await settle();
    expect(one.last, request(100, 48));
    coordinator.acquire('two', request(100, 48), (budget) async => two.add(budget));
    await settle();
    expect(coordinator.activeSessionCount, 2);
    expect(one.last.backBytes, 20 * mib);
    coordinator.release('two');
    await settle();
    expect(one.last, request(100, 48));
    coordinator.release('one');
    expect(coordinator.activeSessionCount, 0);
  });

  test('hidden UI drops backward caches and resume restores them', () async {
    final coordinator = PlayerBufferBudgets(totalBytes: 240 * mib, observeLifecycle: false);
    final writes = <PlayerBufferBudget>[];
    coordinator.acquire('music', request(32, 16), (budget) async => writes.add(budget));
    await settle();
    coordinator.didChangeAppLifecycleState(AppLifecycleState.inactive);
    await settle();
    expect(writes.length, 1, reason: 'focus loss and visible PiP retain their budget');
    coordinator.didChangeAppLifecycleState(AppLifecycleState.hidden);
    await settle();
    expect(writes.last.aheadBytes, 32 * mib);
    expect(writes.last.backBytes, 0);
    coordinator.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await settle();
    expect(writes.last, request(32, 16));
    coordinator.release('music');
  });

  test('a session acquired while detached starts without optional history', () async {
    final binding = WidgetsBinding.instance;
    final coordinator = PlayerBufferBudgets(totalBytes: 240 * mib);
    final writes = <PlayerBufferBudget>[];
    binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
    try {
      coordinator.acquire('detached', request(100, 48), (budget) async => writes.add(budget));
      await settle();
      expect(writes.last.aheadBytes, 100 * mib);
      expect(writes.last.backBytes, 0);
    } finally {
      coordinator.release('detached');
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
  });

  test('changes coalesce behind an in-flight write and released owners stay released', () async {
    final coordinator = PlayerBufferBudgets(totalBytes: 240 * mib, observeLifecycle: false);
    final first = Completer<void>();
    final writes = <PlayerBufferBudget>[];
    coordinator.acquire('one', request(100, 48), (budget) async {
      writes.add(budget);
      if (writes.length == 1) await first.future;
    });
    coordinator.didHaveMemoryPressure();
    coordinator.didChangeAppLifecycleState(AppLifecycleState.resumed);
    coordinator.didChangeAppLifecycleState(AppLifecycleState.hidden);
    first.complete();
    await settle();
    expect(writes.length, 2);
    expect(writes.last.backBytes, 0);
    coordinator.release('one');
    coordinator.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await settle();
    expect(writes.length, 2);
  });
}
