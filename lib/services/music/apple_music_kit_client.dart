import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AppleMusicSong {
  const AppleMusicSong({required this.id, required this.title, required this.artist, this.album});

  final String id;
  final String title;
  final String artist;
  final String? album;

  factory AppleMusicSong.fromMap(Map<String, Object?> value) {
    final id = value['id'];
    final title = value['title'];
    final artist = value['artist'];
    final album = value['album'];
    if (id is! String ||
        id.isEmpty ||
        id.length > 128 ||
        title is! String ||
        title.trim().isEmpty ||
        artist is! String ||
        artist.trim().isEmpty) {
      throw const FormatException('Invalid Apple Music result');
    }
    return AppleMusicSong(
      id: id,
      title: title.trim(),
      artist: artist.trim(),
      album: album is String && album.trim().isNotEmpty ? album.trim() : null,
    );
  }
}

/// Native Apple Music catalog search and in-app streaming on iOS.
class AppleMusicKitClient {
  AppleMusicKitClient({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('com.plezy/apple_music_kit');

  final MethodChannel _channel;

  bool get _supportedPlatform => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> hasNativeSupport() async {
    if (!_supportedPlatform) return false;
    try {
      return await _call<bool>('isAvailable') ?? false;
    } on AppleMusicKitException {
      return false;
    }
  }

  Future<bool> isAuthorized() async => await _call<bool>('isAuthorized') ?? false;

  Future<bool> requestAuthorization() async {
    final status = await _call<String>('requestAuthorization');
    return status == 'authorized';
  }

  Future<List<AppleMusicSong>> search(String query) async {
    final term = query.trim();
    if (term.isEmpty || term.length > 160) return const [];
    final rows = await _call<List<Object?>>('search', {'query': term});
    return List.unmodifiable([
      for (final raw in rows ?? const [])
        if (raw is Map) AppleMusicSong.fromMap(Map<String, Object?>.from(raw)),
    ]);
  }

  Future<bool> canPlayCatalogContent() async {
    return await _call<bool>('canPlayCatalogContent') ?? false;
  }

  Future<void> play(AppleMusicSong song) async {
    await _call<void>('play', {'id': song.id});
  }

  Future<void> playQueue(List<AppleMusicSong> songs, {int start = 0}) async {
    if (songs.isEmpty || songs.length > 200 || start < 0 || start >= songs.length) {
      throw const AppleMusicKitException('INVALID_QUEUE');
    }
    await _call<void>('playQueue', {'ids': songs.map((song) => song.id).toList(), 'start': start});
  }

  Future<void> pause() async => _call<void>('pause');
  Future<void> resume() async => _call<void>('resume');
  Future<void> next() async => _call<void>('next');
  Future<void> previous() async => _call<void>('previous');

  Future<void> seek(Duration position) async {
    if (position.isNegative) throw const AppleMusicKitException('INVALID_POSITION');
    await _call<void>('seek', {'seconds': position.inMilliseconds / 1000});
  }

  Future<Map<String, Object?>> playbackState() async {
    final result = await _call<Map<Object?, Object?>>('state');
    if (result == null ||
        !const {
          'playing',
          'paused',
          'stopped',
          'interrupted',
          'seekingBackward',
          'seekingForward',
        }.contains(result['status'])) {
      throw const AppleMusicKitException('PLAYBACK_STATE_UNAVAILABLE');
    }
    return Map<String, Object?>.from(result);
  }

  Future<void> stop() async {
    await _call<void>('stop');
  }

  Future<T?> _call<T>(String method, [Map<String, Object?>? arguments]) async {
    if (!_supportedPlatform) throw const AppleMusicKitException('UNAVAILABLE');
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      throw const AppleMusicKitException('UNAVAILABLE');
    } on PlatformException catch (error) {
      throw AppleMusicKitException(error.code);
    }
  }
}

class AppleMusicKitException implements Exception {
  const AppleMusicKitException(this.code);
  final String code;
}
