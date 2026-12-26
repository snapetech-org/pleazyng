import '../../../private_network/network.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player_drm/video_player.dart' as captions;
import 'package:video_player_drm/webos_video_plane.dart';

import '../../../media/webos_hd_pacing.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/platform_detector.dart';

import 'package:video_player_win/video_player_win.dart' as win;

import '../../../models/audio_channel_limit.dart';
import '../../../models/motion_processing_mode.dart';
import '../../../utils/serial_future_queue.dart';
import '../../models.dart';
import '../player_base.dart';
import '../video_rect_support.dart';
import '../subtitle_pcm_capture_source.dart';
import 'webos_media_proxy.dart';
import 'native_tv_video_framing.dart';
import 'webos_video_layout.dart';
import 'system_subtitles.dart';
import '../../font_loader.dart';

/// One native session per source. Its ID also identifies the video surface:
/// a delayed prepare, poll or dispose cannot target a replacement source.
class PlayerSystem extends PlayerBase
    with NativeTvVideoFraming
    implements PlayerMediaSessionIdentity, VideoRectSupport {
  PlayerSystem(this.playerType, {this.hardwareDecoding = true}) : super(listenToNativeEvents: false);

  @override
  final String playerType;
  final bool hardwareDecoding;
  bool webOsHdDetail = false;
  bool hdDetail10 = false;
  bool _requireWebOsDolbyVisionOutput = false;
  bool _activeWebOsDolbyVisionOutputRequired = false;

  void requireWebOsDolbyVisionOutputForNextOpen() {
    _requireWebOsDolbyVisionOutput = true;
  }

  bool _nextTvMotion = false;
  bool _nextTvHdrOutput = false;
  bool _tvMotionRequested = false;
  bool get tvMotionRequested => _tvMotionRequested;
  String? _motionProvider, _motionAlgorithm;
  int? _motionWidth, _motionHeight;

  bool _nextTvEligible = false;
  bool _tvEligible = false;
  NeuralInterpolationPreset _nextTvPreset = NeuralInterpolationPreset.balanced;
  NeuralInterpolationPreset? _activeTvMotionPreset;
  NeuralInterpolationPreset? get activeTvMotionPreset => _activeTvMotionPreset;
  bool get canChangeTvMotion => _tvEligible && _ready && !_live && !_ended && !_closing;

  Future<bool> supportsNativeTvHdrMotion() => playerType == 'tvmpv' ? probeNativeTvHdrMotion() : Future.value(false);

  static Future<bool> probeNativeTvHdrMotion() async {
    try {
      return await const MethodChannel(
            'org.snapetech.pleazyng/system_video',
          ).invokeMethod<bool>('hdrMotionAvailable', const {'id': 0}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  void prepareTvMotion(
    bool requested, {
    bool eligible = true,
    bool nativeHdrOutput = false,
    NeuralInterpolationPreset preset = NeuralInterpolationPreset.balanced,
  }) {
    final nativeDolbyVisionOutputRequired = _requireWebOsDolbyVisionOutput;
    _nextTvEligible = eligible && !nativeDolbyVisionOutputRequired;
    _nextTvMotion = requested && eligible && !nativeDolbyVisionOutputRequired;
    _nextTvPreset = preset;
    _nextTvHdrOutput = nativeHdrOutput && !nativeDolbyVisionOutputRequired;
  }

  Future<void> disableTvMotion() => setTvMotion(false);

  Future<void> setTvMotion(bool enable, {NeuralInterpolationPreset preset = NeuralInterpolationPreset.balanced}) {
    final generation = _generation;
    return _sources.run(() async {
      if (!_current(generation) || !_ready || _id == null) throw StateError('TV playback changed');
      if (enable && !canChangeTvMotion) throw UnsupportedError('Motion processing is unavailable for this source');
      if (enable && _texture == -2) {
        await _switchPlaneToMotionTexture(generation, _id!, preset);
      } else {
        await _control(enable ? 'enableMotion' : 'disableMotion', preset.name);
      }
      if (!_current(generation)) throw StateError('TV playback changed');
      _activeTvMotionPreset = enable ? preset : null;
      _tvMotionRequested = enable;
      _motionProvider = null;
    });
  }

  Future<void> _switchPlaneToMotionTexture(int generation, int id, NeuralInterpolationPreset preset) async {
    final candidate = ++_nextId;
    final args = {'id': id, 'candidate': candidate, 'value': preset.name};
    final texture = await methodChannel.invokeMethod<int>('prepareMotionTexture', args);
    try {
      if (texture == null || texture < 0) throw StateError('Motion texture unavailable');
      final wait = Stopwatch()..start();
      while (_current(generation) && !_ended) {
        final snapshot = await _snapshot(candidate);
        if (!_current(generation) || _ended) break;
        if (snapshot['failed'] == true) throw StateError('Motion texture failed');
        if (snapshot['ready'] == true && snapshot['frame'] == true) {
          await methodChannel.invokeMethod<void>('commitMotionTexture', args);
          if (!_current(generation)) break;
          _texture = texture;
          _overlayTexture = null;
          _updateSurfaceGeometry(snapshot);
          surfaceRevision.value++;
          await _closeWindow();
          return;
        }
        if (wait.elapsed >= const Duration(seconds: 10)) throw TimeoutException('Motion texture preroll');
        await Future<void>.delayed(const Duration(milliseconds: 80));
      }
      throw StateError('TV playback changed');
    } finally {
      // After the atomic swap the candidate ID owns the outgoing plane.
      await methodChannel.invokeMethod<void>('dispose', {'id': candidate});
    }
  }

  String? _window;
  String? _output, _decoder, _displayMode;
  int? _detailFrames, _detailDrops;
  final _detailClock = Stopwatch();
  int _nextDetailReport = 0;
  WebOsHdPacing _pacing = WebOsHdPacing();
  void Function(Duration)? onHdDetailTooSlow;
  int? _outputWidth, _outputHeight;
  @override
  String get logPrefix => playerType;
  @override
  MethodChannel get methodChannel => const MethodChannel('org.snapetech.pleazyng/system_video');
  @override
  EventChannel get eventChannel => const EventChannel('org.snapetech.pleazyng/system_video/events');
  @override
  bool get supportsSecondarySubtitles => false;

  @override
  Set<String> get supportedLocalSubtitleExtensions => const {'srt', 'vtt'};
  final _caption = ValueNotifier<String>('');
  SystemSubtitleTimeline? _cues;
  List<SubtitleTrack> _sidecars = const [];
  Media? _media;
  int _subtitleSelection = 0;
  Duration _subtitleDelay = Duration.zero;
  int _audioDelayUs = 0;
  @override
  bool get supportsAudioDelay => playerType == 'gstreamer' || playerType == 'tvmpv';
  bool _subtitlesVisible = true;
  @override
  final surfaceRevision = ValueNotifier<int>(0);
  final _sources = SerialFutureQueue();
  static int _nextId = 0;
  int? _id;
  int? _texture;
  Size _size = Size.zero;
  bool _visible = true;
  bool _live = false;
  bool _rendered = false;
  bool _videoOutputStarted = false;
  bool _ended = false;
  bool _closing = false;
  bool _ready = false;
  static const _windowsChannel = MethodChannel('video_player_win');
  int? _trackRevision;
  int? _overlayTexture;
  int _generation = 0;
  int _surfaceGeneration = 0;
  // A retry can replace the native surface without replacing the media source.
  int get videoSurfaceGeneration => _surfaceGeneration;
  Completer<void>? _opening;
  bool _desktopPlane = false;
  bool get usesDesktopPlane => _desktopPlane && _visible;
  bool get _nativeHdrPlane => playerType == 'tvmpv' && _texture == -3;

  Future<void> _applyHdrFraming() async {
    if (_nativeHdrPlane && _id != null) {
      await methodChannel.invokeMethod<void>('hdrFraming', {'id': _id, 'cover': coverVideo, 'zoom': videoZoom});
    }
  }

  @override
  Future<void> setBoxFitMode(int mode) async {
    await super.setBoxFitMode(mode);
    await _applyHdrFraming();
  }

  @override
  Future<void> setVideoZoom(double scale) async {
    await super.setVideoZoom(scale);
    await _applyHdrFraming();
  }

  int _newGeneration() {
    _opening?.complete();
    _opening = null;
    return ++_generation;
  }

  @override
  Future<void> setVideoRect({
    required int left,
    required int top,
    required int right,
    required int bottom,
    required double devicePixelRatio,
  }) async {
    if (!_desktopPlane || !_visible || _id == null) return;
    final windows = _windows;
    await (windows == null ? methodChannel : _windowsChannel).invokeMethod<void>('planeRect', {
      'id': _id,
      'textureId': windows?.value.textureId,
      'left': left,
      'top': top,
      'width': right - left,
      'height': bottom - top,
      'scale': devicePixelRatio.round(),
    });
  }

  @override
  int get mediaSessionGeneration => _generation;
  Timer? _poll;
  WebOSMediaProxy? _proxy;
  win.WinVideoPlayerController? _windows;
  StreamSubscription<dynamic>? _windowsEvents;
  Future<void>? _disposal;
  bool _current(int generation) => !_closing && generation == _generation;

  Widget videoSurface({Widget? desktopPlane}) => Stack(
    fit: StackFit.expand,
    children: [
      if (usesDesktopPlane && desktopPlane != null && _nativeHdrPlane)
        desktopPlane
      else if (usesDesktopPlane && desktopPlane != null && !_size.isEmpty)
        Center(
          child: AspectRatio(aspectRatio: _size.aspectRatio, child: desktopPlane),
        )
      else
        _surface(),
      if (usesDesktopPlane && _overlayTexture != null && _overlayTexture! >= 0 && !_size.isEmpty)
        LayoutBuilder(
          builder: (context, constraints) {
            final frame = nativeTvVideoLayout(
              constraints.biggest,
              _size.aspectRatio,
              cover: _nativeHdrPlane && coverVideo,
              zoom: _nativeHdrPlane ? videoZoom : 1.0,
            );
            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fromRect(
                  rect: frame.fullPicture,
                  child: IgnorePointer(child: Texture(textureId: _overlayTexture!)),
                ),
              ],
            );
          },
        ),
      if (_visible)
        IgnorePointer(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
              child: ValueListenableBuilder<String>(
                valueListenable: _caption,
                builder: (context, text, _) =>
                    text.isEmpty ? const SizedBox.shrink() : captions.ClosedCaption(text: text),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _surface() {
    final id = _id;
    if (!_visible || id == null) return const SizedBox.expand();
    if (playerType == 'avplayer') {
      const type = 'org.snapetech.pleazyng/avplayer';
      final view = Platform.isMacOS
          ? AppKitView(
              key: ValueKey(id),
              viewType: type,
              creationParams: id,
              creationParamsCodec: const StandardMessageCodec(),
            )
          : UiKitView(
              key: ValueKey(id),
              viewType: type,
              creationParams: id,
              creationParamsCodec: const StandardMessageCodec(),
            );
      return IgnorePointer(child: view);
    }
    if (playerType == 'tvmpv' && !_size.isEmpty) {
      final plane = _texture == -2 && _window != null;
      final texture = _texture;
      if (!plane && (texture == null || texture < 0)) return const SizedBox.expand();
      return LayoutBuilder(
        builder: (context, constraints) {
          final frame = nativeTvVideoLayout(constraints.biggest, _size.aspectRatio, cover: coverVideo, zoom: videoZoom);
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              // The texture covers only the picture. Fill the rest of the
              // viewport while leaving the native webOS plane unobstructed.
              if (!plane) const Positioned.fill(child: ColoredBox(color: Color(0xff000000))),
              if (plane)
                Positioned.fromRect(
                  rect: frame.destination,
                  child: WebOSVideoPlane(
                    key: ValueKey(_window),
                    window: _window!,
                    source: _size,
                    crop: frame.source,
                    onError: () {
                      if (_id == id && _texture == -2) _fail(id);
                    },
                  ),
                )
              else
                Positioned.fromRect(
                  rect: frame.fullPicture,
                  child: Texture(textureId: texture!),
                ),
              if (plane && _overlayTexture != null && _overlayTexture! >= 0)
                Positioned.fromRect(
                  rect: frame.fullPicture,
                  child: IgnorePointer(child: Texture(textureId: _overlayTexture!)),
                ),
            ],
          );
        },
      );
    }
    final texture = _texture;
    if (texture == null || texture < 0 || _size.isEmpty) return const SizedBox.expand();
    return Center(
      child: AspectRatio(
        aspectRatio: _size.aspectRatio,
        child: Texture(textureId: texture),
      ),
    );
  }

  @override
  Future<void> open(
    Media media, {
    bool play = true,
    bool isLive = false,
    List<SubtitleTrack>? externalSubtitles,
    Duration? timelineDuration,
    Duration timelineOffset = Duration.zero,
  }) {
    final requireNativeDolbyVisionOutput = _requireWebOsDolbyVisionOutput;
    _requireWebOsDolbyVisionOutput = false;
    final generation = _newGeneration();
    final motion = _nextTvMotion && !isLive;
    final detail =
        webOsHdDetail &&
        !isLive &&
        !motion &&
        !requireNativeDolbyVisionOutput &&
        !_nextTvHdrOutput &&
        playerType == 'tvmpv' &&
        PlatformDetector.usesNativeTvMedia();
    final ten = detail && hdDetail10;
    hdDetail10 = false;
    webOsHdDetail = false; // A subsequent source needs its own eligibility check.
    final nativeHdrOutput = _nextTvHdrOutput;
    _nextTvHdrOutput = false;
    final eligible = _nextTvEligible && !isLive;
    final preset = _nextTvPreset;
    _nextTvEligible = false;
    _nextTvMotion = false;
    return _sources.run(() async {
      if (!_current(generation)) return;
      await _release();
      if (!_current(generation)) return;
      final id = ++_nextId;
      _id = id;
      _activeWebOsDolbyVisionOutputRequired = requireNativeDolbyVisionOutput;
      _media = media;
      _tvMotionRequested = motion;
      _tvEligible = eligible;
      _activeTvMotionPreset = null;
      _sidecars = externalSubtitles?.where((t) => t.uri != null).toList() ?? const [];
      _cues = null;
      _caption.value = '';
      _subtitlesVisible = true;
      _live = isLive;
      _rendered = _videoOutputStarted = _ended = _ready = false;
      configureTimeline(duration: timelineDuration, offset: timelineOffset);
      final start = media.start ?? timelineOffset;
      resetPlaybackProgress(start);
      clearTracks();
      setSeekable(false);
      handlePlayerEvent('start-file', {'sourceId': id});
      try {
        var uri = File(media.uri).isAbsolute ? File(media.uri).uri : Uri.parse(media.uri);
        final requiresPrivateRoute =
            (uri.scheme == 'http' || uri.scheme == 'https') && PrivateNetworks.forUri(uri) != null;
        if ((uri.scheme == 'http' || uri.scheme == 'https') &&
            (requiresPrivateRoute || media.mediaBrowserAuthentication || (media.headers?.isNotEmpty ?? false))) {
          final proxy = _proxy = await WebOSMediaProxy.bind();
          uri = proxy.register(
            uri,
            headers: media.headers,
            mediaBrowserAuthentication: media.mediaBrowserAuthentication,
            requiresPrivateRoute: requiresPrivateRoute,
          );
        }
        if (!_current(generation)) return;
        if (playerType == 'mediafoundation') {
          final interrupted = _opening = Completer<void>();
          final deadline = Stopwatch()..start();
          try {
            for (final nativeSurface in [true, false]) {
              if (!_current(generation)) return;
              final controller = _windows = uri.scheme == 'file'
                  ? win.WinVideoPlayerController.file(File.fromUri(uri))
                  : win.WinVideoPlayerController.networkUrl(uri);
              controller.nativeSurface = nativeSurface;
              _windowsEvents = controller.videoEventStream.listen((_) {}, onError: (Object _) {});
              await Future.any([
                controller.initialize(),
                interrupted.future,
              ]).timeout(const Duration(seconds: 35) - deadline.elapsed);
              if (!_current(generation)) return;
              if (controller.value.isInitialized) {
                _texture = controller.value.textureId;
                break;
              }
              if (!nativeSurface) throw StateError('Media Foundation could not prepare the source');
              await _windowsEvents?.cancel();
              await controller.dispose();
              _windows = null;
            }
          } finally {
            if (identical(_opening, interrupted)) _opening = null;
          }
        } else {
          if (playerType == 'tvmpv' && !motion && !detail && hardwareDecoding && PlatformDetector.isWebOSBuild()) {
            try {
              _window = await WebOSVideoPlane.windows.invokeMethod<String>('create', {});
            } on PlatformException {
              /* An unavailable plane can still use a texture. */
            }
          }
          if (!motion) {
            await _create(
              id,
              uri,
              hdDetail: detail,
              hdDetail10: ten,
              hdStartMs: detail ? sourcePositionFor(start).inMilliseconds : 0,
              requireNativeOutput: requireNativeDolbyVisionOutput,
              nativeHdrOutput: nativeHdrOutput,
            );
          }
        }
        if (!_current(generation)) return;
        try {
          if (motion) await _create(id, uri, motion: true, preset: preset, nativeHdrOutput: nativeHdrOutput);
          await _prepare(
            generation,
            id,
            canRetry: detail || motion || _texture == -2,
            requireNativeOutput: requireNativeDolbyVisionOutput,
          );
          if (motion) _activeTvMotionPreset = preset;
        } catch (_) {
          if (!_current(generation) ||
              requireNativeDolbyVisionOutput ||
              (!motion && _texture != -2 && _texture != -3)) {
            rethrow;
          }
          // Retry once without the filter. HDR keeps its native 10-bit output;
          // it must never silently retry through the SDR Flutter texture.
          await methodChannel.invokeMethod<void>('dispose', {'id': id});
          await _closeWindow();
          if (!_current(generation)) return;
          await _create(id, uri, nativeSurface: false, nativeHdrOutput: nativeHdrOutput);
          await _prepare(generation, id);
        }
        if (!_current(generation)) return;
        await _applyHdrFraming();
        if (!_current(generation)) return;
        if (_audioDelayUs != 0 && supportsAudioDelay) {
          await _control('audioDelay', _audioDelayUs);
          if (!_current(generation)) return;
        }
        await _readTracks(id);
        if (!_current(generation)) return;
        if (!detail && sourcePositionFor(start) > Duration.zero) await seek(start);
        if (!_current(generation)) return;
        await setVolume(state.volume);
        if (!_current(generation)) return;
        if (state.rate != 1) await setRate(state.rate);
        if (!_current(generation)) return;
        if (play) await this.play();
        _schedulePoll(generation, id);
      } catch (error, stackTrace) {
        if (!_current(generation)) return;
        if (detail) {
          final kind = error is PlatformException ? error.code : error.runtimeType;
          appLogger.w('[HD detail] open failed ($kind)');
        }
        await _release();
        if (error is PlatformException &&
            {PlayerError.webOsProfile7NativeRouteFailed, PlayerError.nativeHdrOutputUnavailable}.contains(error.code)) {
          Error.throwWithStackTrace(error, stackTrace);
        }
        if (nativeHdrOutput) {
          Error.throwWithStackTrace(
            PlatformException(
              code: PlayerError.nativeHdrOutputUnavailable,
              message: 'The native HDR10 surface could not present this source.',
            ),
            stackTrace,
          );
        }
        throw PlatformException(code: 'system-video-open', message: '$playerType could not open this media.');
      }
    });
  }

  Future<void> _create(
    int id,
    Uri uri, {
    bool hdDetail = false,
    bool hdDetail10 = false,
    int hdStartMs = 0,
    bool nativeSurface = true,
    bool motion = false,
    bool requireNativeOutput = false,
    bool nativeHdrOutput = false,
    NeuralInterpolationPreset preset = NeuralInterpolationPreset.balanced,
  }) async {
    final fonts = playerType == 'tvmpv' ? await SubtitleFontLoader.loadSubtitleFont() : null;
    try {
      _texture = await methodChannel.invokeMethod<int>('create', {
        'id': id,
        if (hdDetail) 'hdDetail': true,
        if (hdDetail10) 'hdDetail10': true,
        if (hdDetail && hdStartMs > 0) 'hdStartMs': hdStartMs,
        if (motion) ...{'motion': true, 'motionPreset': preset.name},
        if (nativeHdrOutput) 'nativeHdrOutput': true,
        'nativeSurface': nativeSurface,
        'uri': uri.toString(),
        'hardwareDecoding': hardwareDecoding,
        if (requireNativeOutput) 'requireWebOsDolbyVisionOutput': true,
        if (_window != null) 'windowId': _window,
        'fontDir': ?fonts,
      });
      _surfaceGeneration++;
      if (nativeHdrOutput && _texture != -3) {
        throw PlatformException(
          code: PlayerError.nativeHdrOutputUnavailable,
          message: 'The native HDR surface did not accept this output.',
        );
      }
      if (requireNativeOutput && _texture != -2) {
        throw PlatformException(
          code: PlayerError.webOsProfile7NativeRouteFailed,
          message: 'LG native Dolby Vision output did not select the native plane.',
        );
      }
    } catch (error, stackTrace) {
      if (requireNativeOutput) {
        Error.throwWithStackTrace(
          PlatformException(
            code: PlayerError.webOsProfile7NativeRouteFailed,
            message: 'LG native Dolby Vision output could not be prepared.',
          ),
          stackTrace,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
    if (_texture != -2) await _closeWindow();
  }

  Future<void> _closeWindow() async {
    final window = _window;
    _window = null;
    if (window != null) await WebOSVideoPlane.windows.invokeMethod<void>('dispose', {'windowId': window});
  }

  Future<void> _prepare(int generation, int id, {bool canRetry = false, bool requireNativeOutput = false}) async {
    surfaceRevision.value++;
    final elapsed = Stopwatch()..start();
    Duration? firstFrameWait;
    while (_current(generation)) {
      final info = await _snapshot(id);
      if (!_current(generation)) return;
      if (info['failed'] == true) {
        if (requireNativeOutput && info['nativeVideoOutputFailed'] == true) {
          throw PlatformException(
            code: PlayerError.webOsProfile7NativeRouteFailed,
            message: 'LG native Dolby Vision output rejected the source.',
          );
        }
        if (info['hdFailure'] case final String reason) {
          appLogger.w('[HD detail] $reason after ${elapsed.elapsedMilliseconds}ms');
        }
        throw StateError('Could not prepare media');
      }
      if (playerType == 'tvmpv') _updateSurfaceGeometry(info);
      if (info['ready'] == true) {
        if (info.containsKey('hdSeeking')) appLogger.i('[HD detail] ready after ${elapsed.elapsedMilliseconds}ms');
        _ready = true;
        _trackRevision = info['trackRevision'] as int?;
        handlePlayerEvent('file-loaded', {'sourceId': id});
        primaryMediaReadyController.add(null);
        _update(info, id);
        return;
      }
      // mpv reports file-loaded before decoding from the preceding keyframe
      // to the saved position. Only HD detail sends hdSeeking.
      if (info['hdSeeking'] == true && elapsed.elapsed >= const Duration(seconds: 15)) {
        throw TimeoutException('HD detail resume seek stalled');
      }
      if (canRetry && info['loaded'] == true && info['buffering'] != true && info['hdSeeking'] != true) {
        firstFrameWait ??= elapsed.elapsed;
        if (elapsed.elapsed - firstFrameWait > const Duration(seconds: 5)) {
          if (requireNativeOutput) {
            throw PlatformException(
              code: PlayerError.webOsProfile7NativeRouteFailed,
              message: 'LG native Dolby Vision output did not report a playing pipeline.',
            );
          }
          throw TimeoutException('TV player produced no first frame');
        }
      } else {
        firstFrameWait = null;
      }
      if (elapsed.elapsed > const Duration(seconds: 35)) throw TimeoutException('Native player preparation');
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
  }

  Future<Map<dynamic, dynamic>> _snapshot(int id) async {
    final windows = _windows;
    if (windows == null) {
      return await methodChannel.invokeMapMethod<dynamic, dynamic>('state', {'id': id}) ?? const {'failed': true};
    }
    final v = windows.value;
    return {
      ...?await _windowsChannel.invokeMapMethod<String, dynamic>('trackState', {'textureId': v.textureId}),
      'ready': v.isInitialized,
      'failed': v.hasError,
      'playing': v.isPlaying && !v.isCompleted,
      'buffering': v.isBuffering,
      'ended': v.isCompleted,
      'frame': v.isPlaying && v.position > Duration.zero,
      'position': v.position.inMilliseconds,
      'duration': v.duration.inMilliseconds,
      'width': v.size.width,
      'height': v.size.height,
    };
  }

  void _schedulePoll(int generation, int id) {
    if (!_current(generation) || _ended) return;
    _poll = Timer(const Duration(milliseconds: 200), () async {
      try {
        final info = await _snapshot(id);
        if (!_current(generation)) return;
        final revision = info['trackRevision'] as int?;
        if (revision != null && revision != _trackRevision) {
          await _readTracks(id);
          if (!_current(generation)) return;
          _trackRevision = revision;
        }
        _update(info, id);
        _schedulePoll(generation, id);
      } catch (_) {
        if (_current(generation)) _fail(id);
      }
    });
  }

  void _fail(int id, {String? cause}) {
    if (_ended) return;
    _ended = true;
    handlePlayerEvent('end-file', {
      'reason': 'error',
      'sourceId': id,
      'cause': ?cause,
      'message': '$playerType could not play this media. Try another engine in Playback settings.',
    });
  }

  void _update(Map<dynamic, dynamic> info, int id) {
    if (info['failed'] == true) {
      final nativeDolbyVisionFailure = _activeWebOsDolbyVisionOutputRequired && info['nativeVideoOutputFailed'] == true;
      _fail(
        id,
        cause: nativeDolbyVisionFailure
            ? PlayerError.webOsProfile7NativeRouteFailed
            : _nativeHdrPlane && info['nativeVideoOutputFailed'] == true
            ? PlayerError.nativeHdrOutputUnavailable
            : info['videoDecoderRejected'] == true
            ? PlayerError.videoCodecUnsupported
            : null,
      );
      return;
    }
    _motionProvider = info['motionProvider'] as String?;
    _motionAlgorithm = info['motionAlgorithm'] as String?;
    _motionWidth = (info['motionWidth'] as num?)?.toInt();
    _motionHeight = (info['motionHeight'] as num?)?.toInt();
    _output = info['output'] as String?;
    _decoder = info['hardwareDecoder'] as String?;
    _displayMode = info['displayMode'] as String?;
    if (_output == 'tv-hd-detail') {
      final decoder = _decoder == 'no' ? 'software' : _decoder ?? 'unknown';
      _displayMode = info['hdDepth'] == 10 ? 'HD detail · 10-bit input · $decoder' : 'HD detail · $decoder';
      _detailFrames = info['hdFrames'] as int?;
      _detailDrops = info['hdDrops'] as int?;
      if (!_detailClock.isRunning) _detailClock.start();
      if (_detailClock.elapsedMilliseconds >= _nextDetailReport) {
        _reportDetail();
        _nextDetailReport = _detailClock.elapsedMilliseconds + 5000;
      }
    }
    _outputWidth = (info['outputWidth'] as num?)?.toInt();
    _outputHeight = (info['outputHeight'] as num?)?.toInt();
    final duration = (info['duration'] as num?) ?? 0;
    final position = (info['position'] as num?) ?? 0;
    _caption.value = !_subtitlesVisible
        ? ''
        : _cues?.at(Duration(milliseconds: position.toInt()) - _subtitleDelay) ?? (info['caption'] as String? ?? '');
    setSeekable(!_live && duration > 0);
    final playing = info['playing'] == true;
    final buffering = info['buffering'] == true;
    if (playerType == 'tvmpv') {
      handleTvSnapshot(durationMs: duration, playing: playing, buffering: buffering);
      handlePropertyChange('time-pos', position / 1000);
    } else {
      handlePropertyChange('duration', duration / 1000);
      handlePropertyChange('time-pos', position / 1000);
      handlePropertyChange('pause', !playing);
      handlePropertyChange('paused-for-cache', buffering);
    }
    if (_output == 'tv-hd-detail' && _detailFrames != null) {
      final slow = _pacing.sample(
        nowMs: _detailClock.elapsedMilliseconds,
        positionMs: position.toInt(),
        frames: _detailFrames!,
        fps: (info['hdFps'] as num?)?.toDouble() ?? 0,
        active: playing && !buffering && info['hdSeeking'] != true && state.rate == 1,
      );
      if (slow && _ready && !_ended) onHdDetailTooSlow?.call(Duration(milliseconds: position.toInt()) + timelineOffset);
    }
    _updateSurfaceGeometry(info);
    if (!_videoOutputStarted && info['nativeVideoPacketAccepted'] == true) {
      _videoOutputStarted = true;
      appLogger.i(
        _activeWebOsDolbyVisionOutputRequired && info['nativeVideoPipelinePlaying'] == true
            ? '[$playerType] LG NDL reported its pipeline playing; decoded frame, Dolby Vision composition and panel format remain unconfirmed'
            : '[$playerType] native video output accepted an access unit; rendered frame and panel format are unconfirmed',
      );
      handlePlayerEvent('video-output-started', {'sourceId': id, 'positionSeconds': position / 1000});
    }
    if (!_rendered && info['frame'] == true) {
      if (_output == 'tv-hd-detail') appLogger.i('[HD detail] first frame rendered');
      _rendered = true;
      handlePlayerEvent('playback-restart', {'sourceId': id, 'positionSeconds': position / 1000});
    }
    if (!_ended && info['ended'] == true) {
      _ended = true;
      handlePropertyChange('eof-reached', true);
    }
  }

  void _updateSurfaceGeometry(Map<dynamic, dynamic> info) {
    // Native HDR cannot produce its first frame until Flutter has laid out the
    // plane. Publish this during preparation, before ready/frame can be true.
    final plane = info['nativePlane'] == true;
    final size = Size((info['width'] as num?)?.toDouble() ?? 0, (info['height'] as num?)?.toDouble() ?? 0);
    final overlay = info['overlayTexture'] as int?;
    if (_desktopPlane != plane || _size != size || _overlayTexture != overlay) {
      _desktopPlane = plane;
      _overlayTexture = overlay;
      _size = size;
      surfaceRevision.value++;
    }
  }

  Future<void> _readTracks(int id) async {
    final tracks = _windows == null
        ? await methodChannel.invokeListMethod<dynamic>('tracks', {'id': id}) ?? const []
        : await _windowsChannel.invokeListMethod<dynamic>('tracks', {'textureId': _windows!.value.textureId}) ??
              const [];
    if (id != _id || _closing) return;
    final audio = <AudioTrack>[];
    final subs = <SubtitleTrack>[SubtitleTrack.off];
    String? aid, sid;
    for (final row in tracks.whereType<Map>()) {
      final key = row['id'].toString();
      final lang = row['language'] as String?;
      final title = row['title'] as String?;
      if (row['type'] == 'audio') {
        audio.add(AudioTrack(id: key, language: lang, title: title));
        if (row['selected'] == true) aid = key;
      } else if (row['type'] == 'subtitle') {
        subs.add(SubtitleTrack(id: key, language: lang, title: title, isContainer: true));
        if (row['selected'] == true) sid = key;
      }
    }
    updateTracks(Tracks(audio: audio, subtitle: [...subs, ..._sidecars]));
    updateSelectedAudioTrack(aid);
    final external = state.track.subtitle;
    updateSelectedSubtitleTrack(sid ?? (external?.uri != null ? external!.id : SubtitleTrack.off.id));
  }

  Future<void> _control(String method, [Object? value]) async {
    if (_closing || !_ready || _id == null) return;
    final windows = _windows;
    if (windows == null) {
      await methodChannel.invokeMethod<void>(method, {'id': _id, 'value': value});
      return;
    }
    switch (method) {
      case 'audio':
      case 'subtitle':
        final track = value == SubtitleTrack.off.id ? -1 : int.parse(value as String);
        await _windowsChannel.invokeMethod<void>(method, {'textureId': windows.value.textureId, 'track': track});
      case 'play':
        await windows.play();
      case 'pause':
        await windows.pause();
      case 'seek':
        await windows.seekTo(Duration(milliseconds: value as int));
      case 'volume':
        await windows.setVolume(value as double);
      case 'rate':
        await windows.setPlaybackSpeed(value as double);
    }
  }

  @override
  Future<void> play() => _control('play');
  @override
  Future<void> pause() => _control('pause');
  @override
  Future<void> seek(Duration position) async {
    _pacing.interrupt();
    await runSeek(position, () => _control('seek', sourcePositionFor(position).inMilliseconds));
    if (_ended && _ready && _id != null) {
      _ended = false;
      handlePropertyChange('eof-reached', false);
      _schedulePoll(_generation, _id!);
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0, 100).toDouble();
    await _control('volume', clamped / 100);
    setVolumeState(clamped);
  }

  @override
  Future<void> setRate(double rate) async {
    await _control('rate', rate);
    setRateState(rate);
  }

  @override
  Future<void> selectAudioTrack(AudioTrack track) async {
    if (!_ready || track.id == 'auto') return;
    final generation = _generation;
    await _control('audio', track.id);
    if (_current(generation)) updateSelectedAudioTrack(track.id);
  }

  @override
  Future<void> selectSubtitleTrack(SubtitleTrack track) async {
    if (!_ready || track.id == 'auto') return;
    final selection = ++_subtitleSelection;
    final generation = _generation;
    final cues = track.uri != null ? await loadSystemSubtitles(track, _media!, _proxy) : null;
    if (!_current(generation) || selection != _subtitleSelection) return;
    await _control('subtitle', track.uri == null ? track.id : SubtitleTrack.off.id);
    if (!_current(generation) || selection != _subtitleSelection) return;
    _cues = cues;
    _subtitlesVisible = track.id != SubtitleTrack.off.id;
    _caption.value = '';
    updateSelectedSubtitleTrack(track.id);
  }

  @override
  Future<void> setProperty(String name, String value) async {
    switch (name) {
      case 'pause':
        await (value == 'yes' ? pause() : play());
      case 'audio-delay':
        if (!supportsAudioDelay) throw UnsupportedError('Audio delay is unavailable on $playerType');
        if (!_ready || _closing || _id == null) throw StateError('No active playback session for audio delay.');
        final generation = _generation;
        final delayUs = (double.parse(value) * Duration.microsecondsPerSecond).round();
        await _control('audioDelay', delayUs);
        if (!_current(generation)) throw StateError('Playback session changed during audio adjustment.');
        _audioDelayUs = delayUs;
      case 'sub-delay':
        if (playerType == 'tvmpv' && _ready) await _control('subtitleDelay', value);
        _subtitleDelay = Duration(milliseconds: ((double.tryParse(value) ?? 0) * 1000).round());
      case 'sub-visibility':
        if (playerType == 'tvmpv' && _ready) await _control('subtitleVisible', value);
        _subtitlesVisible = value == 'yes';
        if (!_subtitlesVisible) _caption.value = '';
      case 'volume':
        await setVolume(double.parse(value));
      case 'speed':
        await setRate(double.parse(value));
    }
  }

  @override
  Future<String?> getProperty(String name) async => switch (name) {
    'current-vo' => [_output ?? playerType, if (_displayMode?.isNotEmpty == true) _displayMode!].join(' · '),
    'video-params/w' => _size.width > 0 ? _size.width.round().toString() : null,
    'video-params/h' => _size.height > 0 ? _size.height.round().toString() : null,
    'interpolation' when playerType == 'tvmpv' => _motionProvider?.isNotEmpty == true ? 'yes' : 'no',
    'video-out-interpolation' when playerType == 'tvmpv' => _motionProvider,
    'motion-algorithm' when playerType == 'tvmpv' => _motionAlgorithm,
    'motion-width' when playerType == 'tvmpv' => _motionWidth?.toString(),
    'motion-height' when playerType == 'tvmpv' => _motionHeight?.toString(),
    'hwdec-current' => _decoder,
    'frame-drop-count' => _detailDrops?.toString(),
    'width' || 'dwidth' => _size.width.toInt().toString(),
    'height' || 'dheight' => _size.height.toInt().toString(),
    'seekable' => state.seekable ? 'yes' : 'no',
    'time-pos' => (sourcePositionFor(currentPosition).inMilliseconds / 1000).toString(),
    _ => null,
  };
  @override
  Future<Map<String, dynamic>> getStats() async => {
    'player': playerType,
    if (_output != null) 'videoOutput': _output,
    if (_displayMode?.isNotEmpty == true) 'displayMode': _displayMode,
    if (_decoder != null && _decoder!.isNotEmpty) 'hwdec': _decoder,
    if (_motionAlgorithm?.isNotEmpty == true) 'motionAlgorithm': _motionAlgorithm,
    if (_motionWidth != null && _motionWidth! > 0) 'motionWidth': _motionWidth,
    if (_motionHeight != null && _motionHeight! > 0) 'motionHeight': _motionHeight,
    if (_outputWidth != null) 'outputWidth': _outputWidth,
    if (_outputHeight != null) 'outputHeight': _outputHeight,
  };

  @override
  Future<void> configureSubtitleFonts() async {}
  @override
  Future<void> setLogLevel(String level) async {}
  @override
  Future<void> command(List<String> args) async {
    if (args.isEmpty || args.first != 'sub-add') return;
    if (!_ready || args.length < 2) throw StateError('No source for the subtitle');
    final uri = File(args[1]).uri;
    final title = uri.pathSegments.last;
    final ext = title.split('.').last.toLowerCase();
    if (!supportedLocalSubtitleExtensions.contains(ext)) throw UnsupportedError('Unsupported subtitle format');
    final track = SubtitleTrack.uri(uri.toString(), title: title, codec: ext);
    if (!_sidecars.any((s) => s.uri == track.uri)) {
      _sidecars = [..._sidecars, track];
      updateTracks(Tracks(audio: state.tracks.audio, subtitle: [...state.tracks.subtitle, track]));
    }
    if (args.length < 3 || args[2] == 'select') await selectSubtitleTrack(track);
  }

  @override
  Future<void> setAudioNormalization(bool enabled) async {}
  @override
  Future<void> setAudioChannelLimit(
    AudioChannelLimit limit, {
    required int centerBoostDb,
    required bool normalize,
  }) async {}
  @override
  Future<bool> setVisible(bool visible, {bool restoreOnWindowVisible = false}) async {
    if (!_closing && _visible != visible) {
      if (!visible && _desktopPlane && _id != null) {
        await (_windows == null ? methodChannel : _windowsChannel).invokeMethod<void>('hidePlane', {
          'id': _id,
          'textureId': _windows?.value.textureId,
        });
      }
      _visible = visible;
      surfaceRevision.value++;
    }
    return !_closing;
  }

  void _reportDetail() {
    appLogger.i(
      '[HD detail] decoder=$_decoder elapsedMs=${_detailClock.elapsedMilliseconds} activeMs=${_pacing.activeMs} activeUpdates=${_pacing.updates} rendered=$_detailFrames voDrops=$_detailDrops',
    );
  }

  Future<void> _release() async {
    if (_detailClock.isRunning) _reportDetail();
    _detailClock
      ..stop()
      ..reset();
    _nextDetailReport = 0;
    _pacing = WebOsHdPacing();
    _detailFrames = _detailDrops = null;
    _poll?.cancel();
    final id = _id;
    _id = null;
    _ready = false;
    _videoOutputStarted = false;
    _tvEligible = false;
    _activeTvMotionPreset = null;
    _desktopPlane = false;
    _texture = null;
    _overlayTexture = null;
    _trackRevision = null;
    _size = Size.zero;
    _motionProvider = _motionAlgorithm = _decoder = _output = _displayMode = null;
    _motionWidth = _motionHeight = null;
    _outputWidth = _outputHeight = null;
    _activeWebOsDolbyVisionOutputRequired = false;
    final windows = _windows;
    _windows = null;
    try {
      if (windows != null) {
        await _windowsEvents?.cancel();
        await windows.dispose();
      } else if (id != null && playerType != 'mediafoundation') {
        await methodChannel.invokeMethod<void>('dispose', {'id': id});
      }
    } finally {
      try {
        await _closeWindow();
      } finally {
        await _proxy?.close();
      }
      _proxy = null;
      if (!_closing && id != null) surfaceRevision.value++;
    }
  }

  @override
  Future<void> stop() {
    _newGeneration();
    return _sources.run(() async {
      final id = _id;
      await _release();
      if (_closing) return;
      if (id != null) handlePlayerEvent('end-file', {'sourceId': id, 'reason': 'stop'});
      resetPlaybackProgress(Duration.zero);
      setSeekable(false);
      handlePropertyChange('pause', true);
      clearTracks();
    });
  }

  @override
  Future<void> dispose({bool preserveDisplayMode = false}) => _disposal ??= _disposeSystem();

  Future<void> _disposeSystem() async {
    _closing = true;
    _newGeneration();
    try {
      await _sources.run(_release);
    } finally {
      _caption.dispose();
      surfaceRevision.dispose();
      await super.dispose();
    }
  }
}
