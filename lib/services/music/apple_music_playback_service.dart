import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../profiles/active_profile_provider.dart';
import '../playback_coordinator.dart';
import 'apple_music_kit_client.dart';

/// App-owned MusicKit session. Connector routes only browse/control it; closing
/// a route does not stop playback. Profile changes and competing players do.
class AppleMusicPlaybackService extends ChangeNotifier {
  AppleMusicPlaybackService(
    this.client, {
    PlaybackCoordinator? coordinator,
    this.pollInterval = const Duration(seconds: 1),
  }) : _coordinator = coordinator ?? PlaybackCoordinator.instance;

  static final instance = AppleMusicPlaybackService(AppleMusicKitClient());
  final AppleMusicKitClient client;
  final PlaybackCoordinator _coordinator;
  final Duration pollInterval;
  ActiveProfileProvider? _profiles;
  String? _profileId;
  int _profileGeneration = 0;
  Timer? _poll;
  int _generation = 0;
  bool _polling = false;
  bool _visible = true;
  bool _disposed = false;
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
    if (_claimed) unawaited(stop());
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

  Future<void> play(List<AppleMusicSong> songs, {int start = 0}) async {
    if (_disposed || songs.isEmpty || start < 0 || start >= songs.length) return;
    if (_profiles case final profile?) {
      if (profile.activeId == null || profile.isBinding || !profile.lastBindingSucceeded) return;
    }
    // Claim before catalog network requests. A later competing claim can stop
    // this pending request; the native generation guard prevents a late play.
    final profileId = _profiles?.activeId;
    final profileGeneration = _profiles?.identityMutationGeneration;
    if (!await _coordinator.claimConnectorAudio(stop)) return;
    if (_disposed || profileId != _profiles?.activeId || profileGeneration != _profiles?.identityMutationGeneration) {
      _coordinator.unregisterConnectorAudio(stop);
      return;
    }
    final generation = ++_generation;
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
      playing = state['status'] == 'playing';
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
    } finally {
      _polling = false;
    }
  }

  static Duration _seconds(Object? value) =>
      value is num && value.isFinite && value >= 0 ? Duration(milliseconds: (value * 1000).round()) : Duration.zero;

  Future<void> toggle() => control(playing ? client.pause : client.resume);
  Future<void> next() => control(client.next);
  Future<void> previous() => control(client.previous);
  Future<void> seek(Duration value) => control(() => client.seek(value));

  Future<void> control(Future<void> Function() command) async {
    if (!_claimed || _disposed) return;
    final generation = _generation;
    try {
      await command();
      if (_current(generation)) await refresh();
    } on AppleMusicKitException catch (error) {
      if (_current(generation)) {
        errorCode = error.code;
        notifyListeners();
      }
    }
  }

  Future<void> stop() async {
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
    if (!_disposed) notifyListeners();
    if (wasClaimed) {
      try {
        await client.stop();
      } on AppleMusicKitException {
        /* Plugin may be retiring. */
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _profiles?.removeListener(_profileChanged);
    _profiles = null;
    unawaited(stop());
    super.dispose();
  }
}
