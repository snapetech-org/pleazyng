import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../services/device_performance.dart';
import '../../utils/app_logger.dart';
import '../../utils/platform_detector.dart';

const _mib = 1024 * 1024;

/// Requested packet-cache ceilings, not a measurement of resident memory.
/// The floor protects the current stream's read-ahead when several players
/// share the process. Explicit user forward budgets remain protected.
class PlayerBufferBudget {
  const PlayerBufferBudget({required this.aheadBytes, required this.backBytes, required this.minimumAheadBytes});

  final int aheadBytes;
  final int backBytes;
  final int minimumAheadBytes;

  int get totalBytes => aheadBytes + backBytes;

  PlayerBufferBudget withBounds(int ahead, int back) =>
      PlayerBufferBudget(aheadBytes: ahead, backBytes: back, minimumAheadBytes: math.min(minimumAheadBytes, ahead));

  @override
  bool operator ==(Object other) =>
      other is PlayerBufferBudget && aheadBytes == other.aheadBytes && backBytes == other.backBytes;

  @override
  int get hashCode => Object.hash(aheadBytes, backBytes);
}

/// Distribute a process packet-cache allowance. Forward read-ahead wins over
/// backward-seek history. Floors may exceed [totalBytes]: a soft allowance
/// must never turn a high-bitrate session into a permanently starving player.
Map<Object, PlayerBufferBudget> distributePlayerBuffers(
  Map<Object, PlayerBufferBudget> requests, {
  required int totalBytes,
  bool discardBackBuffers = false,
}) {
  final floors = <Object, int>{
    for (final entry in requests.entries) entry.key: entry.value.minimumAheadBytes.clamp(0, entry.value.aheadBytes),
  };
  var remaining = math.max(0, totalBytes - floors.values.fold(0, (sum, value) => sum + value));

  Map<Object, int> distribute(Map<Object, int> wanted) {
    final total = wanted.values.fold(0, (sum, value) => sum + value);
    if (total <= remaining) {
      remaining -= total;
      return wanted;
    }
    final available = remaining;
    final grants = <Object, int>{};
    var wantedLeft = total;
    var availableLeft = available;
    for (final entry in wanted.entries) {
      final grant = wantedLeft == 0 ? 0 : (availableLeft * entry.value ~/ wantedLeft);
      grants[entry.key] = grant;
      wantedLeft -= entry.value;
      availableLeft -= grant;
    }
    remaining = 0;
    return grants;
  }

  final extra = distribute({
    for (final entry in requests.entries) entry.key: entry.value.aheadBytes - floors[entry.key]!,
  });
  final back = discardBackBuffers
      ? <Object, int>{}
      : distribute({for (final entry in requests.entries) entry.key: entry.value.backBytes});
  return {
    for (final entry in requests.entries)
      entry.key: entry.value.withBounds(floors[entry.key]! + extra[entry.key]!, back[entry.key] ?? 0),
  };
}

/// Only open, controllable player sessions participate. Creating a plugin or
/// reserving a workspace slot does not claim a budget. The coordinator keeps
/// no reference after release; a failed/asynchronous write cannot re-add it.
class PlayerBufferBudgets with WidgetsBindingObserver {
  PlayerBufferBudgets({int? totalBytes, this.observeLifecycle = true}) : _fixedTotalBytes = totalBytes;

  static final instance = PlayerBufferBudgets();

  final int? _fixedTotalBytes;
  final bool observeLifecycle;
  final Map<Object, _BufferLease> _leases = {};
  bool _observing = false;
  bool _hidden = false;
  bool _pressured = false;

  int get activeSessionCount => _leases.length;

  int get _totalBytes {
    if (_fixedTotalBytes case final fixed?) return fixed;
    final memory = DevicePerformance.totalMemBytes;
    // Leave room for decoders, frame surfaces, the UI, and native libraries.
    // Unknown-device values are soft defaults, never forward-buffer floors.
    final normal = memory != null && memory > 0
        ? (memory ~/ 8).clamp(128 * _mib, 512 * _mib)
        : (PlatformDetector.isDesktopOS() ? 512 : 256) * _mib;
    return (_hidden || _pressured) ? normal ~/ 2 : normal;
  }

  void acquire(Object owner, PlayerBufferBudget request, Future<void> Function(PlayerBufferBudget) apply) {
    if (!_observing && observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      final state = WidgetsBinding.instance.lifecycleState;
      _hidden =
          state == AppLifecycleState.hidden || state == AppLifecycleState.paused || state == AppLifecycleState.detached;
      _observing = true;
    }
    final previous = _leases[owner];
    if (previous == null) {
      _leases[owner] = _BufferLease(request, apply);
    } else {
      previous.request = request;
    }
    _rebalance();
  }

  void release(Object owner) {
    _leases.remove(owner)?.active = false;
    if (_leases.isEmpty) {
      if (_observing) WidgetsBinding.instance.removeObserver(this);
      _observing = false;
      _pressured = false;
    }
    _rebalance();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _hidden = false;
        _pressured = false;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _hidden = true;
      case AppLifecycleState.inactive:
        // Focus loss, permission prompts and visible PiP are not hidden UI.
        return;
    }
    _rebalance();
  }

  @override
  void didHaveMemoryPressure() {
    _pressured = true;
    _rebalance();
  }

  void _rebalance() {
    if (_leases.isEmpty) return;
    final requests = {for (final entry in _leases.entries) entry.key: entry.value.request};
    final desired = !_pressured && _leases.length == 1
        ? {
            for (final entry in requests.entries)
              entry.key: _hidden ? entry.value.withBounds(entry.value.aheadBytes, 0) : entry.value,
          }
        : distributePlayerBuffers(requests, totalBytes: _totalBytes, discardBackBuffers: _hidden || _pressured);
    for (final entry in _leases.entries) {
      final lease = entry.value;
      lease.desired = desired[entry.key]!;
      if (!lease.writing) unawaited(_apply(lease));
    }
  }

  Future<void> _apply(_BufferLease lease) async {
    lease.writing = true;
    try {
      while (lease.active && lease.applied != lease.desired) {
        final next = lease.desired!;
        await lease.apply(next);
        lease.applied = next;
      }
    } catch (error, stack) {
      // A stale or unavailable backend must not interrupt playback. A later
      // lifecycle/request update retries instead of spinning on a failed write.
      appLogger.d('Player buffer budget unavailable', error: error, stackTrace: stack);
    } finally {
      lease.writing = false;
    }
  }
}

class _BufferLease {
  _BufferLease(this.request, this.apply);

  PlayerBufferBudget request;
  final Future<void> Function(PlayerBufferBudget) apply;
  PlayerBufferBudget? desired;
  PlayerBufferBudget? applied;
  bool writing = false;
  bool active = true;
}
