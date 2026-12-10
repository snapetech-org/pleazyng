import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../profiles/active_profile_provider.dart';
import '../playback_coordinator.dart';
import 'apple_music_kit_client.dart';

/// App-owned MusicKit session. Connector routes only browse/control it; closing
/// a route does not stop playback. Profile changes and competing players do.
class AppleMusicPlaybackService extends ChangeNotifier with WidgetsBindingObserver {
  AppleMusicPlaybackService(
    this.client, {
    PlaybackCoordinator? coordinator,
    this.pollInterval = const Duration(seconds: 1),
  }) : _coordinator = coordinator ?? PlaybackCoordinator.instance {
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _visible = state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
  }

  static final instance = AppleMusicPlaybackService(AppleMusicKitClient());
  final AppleMusicKitClient client;
  final PlaybackCoordinator _coordinator;
  final Duration pollInterval;
  ActiveProfileProvider? _profiles;
  String? _profileId;
  int _profileGeneration = 0;
  Timer? _poll;
  int _generation = 0;
  int _playRequest = 0;
  Future<void>? _retirement;
  bool _polling = false;
  bool _visible = true;
  bool _disposed = false;
  bool _retirementNotificationPending = false;
  bool _claimed = false;
  List<AppleMusicSong> _queue = const [];
  List<AppleMusicSong> get queue => _queue;
  AppleMusicSong? current;
  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  String? errorCode;

  void bindProfile(ActiveProfileProvider profiles) {
    if (identical(profiles, _profiles)) return;
    _profiles?.removeListener(_profileChanged);
    // Binding also invalidates a catalog/ownership request that has not yet
    // reached the native player, even when no queue has been published.
    unawaited(stop());
    _profiles = profiles;
    _profileId = profiles.activeId;
    _profileGeneration = profiles.identityMutationGeneration;
    profiles.addListener(_profileChanged);
  }

  void _profileChanged() {
    final profiles = _profiles;
    if (profiles == null) return;
    if (_profileId != profiles.activeId ||
        _profileGeneration != profiles.identityMutationGeneration ||
        profiles.isBinding ||
        !profiles.lastBindingSucceeded) {
      _profileId = profiles.activeId;
      _profileGeneration = profiles.identityMutationGeneration;
      unawaited(stop());
    }
  }

  void setVisible(bool value) {
    _visible = value;
    _restartPoll();
    if (value && _claimed) unawaited(refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      setVisible(state == AppLifecycleState.resumed || state == AppLifecycleState.inactive);

  Future<void> play(List<AppleMusicSong> songs, {int start = 0}) async {
    if (_disposed || songs.isEmpty || start < 0 || start >= songs.length) return;
    if (_profiles case final profile?) {
      if (profile.activeId == null || profile.isBinding || !profile.lastBindingSucceeded) return;
    }
    final request = ++_playRequest;
    await _retire();
    if (_disposed || request != _playRequest) return;
    // Claim before catalog network requests. A later competing claim can stop
    // this pending request; the native generation guard prevents a late play.
    final profileId = _profiles?.activeId;
    final profileGeneration = _profiles?.identityMutationGeneration;
    final generation = ++_generation;
    if (!await _coordinator.claimConnectorAudio(stop)) return;
    if (_disposed ||
        generation != _generation ||
        request != _playRequest ||
        profileId != _profiles?.activeId ||
        profileGeneration != _profiles?.identityMutationGeneration ||
        _profiles?.isBinding == true ||
        _profiles?.lastBindingSucceeded == false) {
      _coordinator.unregisterConnectorAudio(stop);
      return;
    }
    _claimed = true;
    errorCode = null;
    try {
      await client.playQueue(songs, start: start);
      if (!_current(generation)) return;
      _queue = List.unmodifiable(songs);
      current = songs[start];
      playing = true;
      position = Duration.zero;
      notifyListeners();
      _restartPoll();
      await refresh();
    } on Object {
      if (_current(generation)) await stop();
      rethrow;
    }
  }

  bool _current(int generation) => !_disposed && _claimed && generation == _generation;

  void _restartPoll() {
    _poll?.cancel();
    _poll = _claimed && _visible && !_disposed ? Timer.periodic(pollInterval, (_) => unawaited(refresh())) : null;
  }

  Future<void> refresh() async {
    if (_polling || !_claimed || _disposed) return;
    _polling = true;
    final generation = _generation;
    try {
      final state = await client.playbackState();
      if (!_current(generation)) return;
      playing = const {'playing', 'seekingBackward', 'seekingForward'}.contains(state['status']);
      final id = state['id'];
      current = _queue.where((song) => song.id == id).firstOrNull ?? current;
      position = _seconds(state['position']);
      duration = _seconds(state['duration']);
      if (state['status'] == 'stopped' && state['id'] == null) {
        await stop();
      } else {
        errorCode = null;
        notifyListeners();
      }
    } on AppleMusicKitException catch (error) {
      if (_current(generation)) {
        if (error.code == 'INVALID_OR_UNAUTHORIZED') {
          await stop();
        } else {
          errorCode = error.code;
          notifyListeners();
        }
      }
    } on Object {
      // Periodic polling must not leak platform/decoding errors into an
      // unhandled async zone. Keep the queue available for a retry/stop.
      if (_current(generation)) {
        errorCode = 'PLAYBACK_STATE_UNAVAILABLE';
        notifyListeners();
      }
    } finally {
      _polling = false;
    }
  }

  static Duration _seconds(Object? value) =>
      value is num && value.isFinite && value >= 0 ? Duration(milliseconds: (value * 1000).round()) : Duration.zero;

  Future<void> toggle() => control(playing ? client.pause : client.resume);
  Future<void> next() => control(client.next);
  Future<void> previous() => control(client.previous);
  Future<void> seek(Duration value) => control(
    () => client.seek(
      value < Duration.zero
          ? Duration.zero
          : duration > Duration.zero && value > duration
          ? duration
          : value,
    ),
  );

  Future<void> control(Future<void> Function() command) async {
    if (!_claimed || _disposed || current == null) return;
    final generation = _generation;
    try {
      await command();
      if (_current(generation)) await refresh();
    } on AppleMusicKitException catch (error) {
      if (_current(generation)) {
        if (error.code == 'INVALID_OR_UNAUTHORIZED') {
          await stop();
        } else {
          errorCode = error.code;
          notifyListeners();
        }
      }
    } on Object {
      if (_current(generation)) {
        errorCode = 'PLAYBACK_UNAVAILABLE';
        notifyListeners();
      }
    }
  }

  Future<void> stop() {
    ++_playRequest;
    return _retire();
  }

  Future<void> _retire() {
    ++_generation;
    final wasClaimed = _claimed;
    _claimed = false;
    _coordinator.unregisterConnectorAudio(stop);
    _poll?.cancel();
    _poll = null;
    _queue = const [];
    current = null;
    playing = false;
    position = duration = Duration.zero;
    errorCode = null;
    _notifyRetirement();
    if (!wasClaimed) return _retirement ?? Future<void>.value();
    final previous = _retirement;
    final retirement = () async {
      await previous;
      try {
        await client.stop();
      } on AppleMusicKitException {
        /* Plugin may be retiring. */
      }
    }();
    _retirement = retirement;
    unawaited(
      retirement.then<void>(
        (_) {
          if (identical(_retirement, retirement)) _retirement = null;
        },
        onError: (Object _, StackTrace _) {
          if (identical(_retirement, retirement)) _retirement = null;
        },
      ),
    );
    return retirement;
  }

  void _notifyRetirement() {
    if (_disposed) return;
    // A profile navigator can retire playback while Flutter is unmounting its
    // routes. Other mini-player listeners are still attached at that point.
    // Invalidate ownership and native requests immediately; defer only the UI
    // notification until the build/layout/finalization lock has been released.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_retirementNotificationPending) return;
      _retirementNotificationPending = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _retirementNotificationPending = false;
        if (!_disposed) notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _profiles?.removeListener(_profileChanged);
    _profiles = null;
    unawaited(stop());
    super.dispose();
  }
}
