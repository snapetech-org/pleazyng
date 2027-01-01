import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:cached_network_image_ce/cached_network_image.dart'
    show FileInfo, FileResponse, HttpInterceptor, HttpRequestData, HttpRequestHandler;
// CE's public conditional export hides the IO-only httpClientFactory parameter
// behind a narrower unsupported-platform stub.
// ignore: implementation_imports
import 'package:cached_network_image_ce/src/cache/default_cache_manager.dart' as ce_cache;
import 'package:crypto/crypto.dart';
import 'package:file/file.dart' show File;
import 'package:flutter/foundation.dart' show ValueListenable, VoidCallback, visibleForTesting;
import 'package:http/http.dart' as http;

import '../utils/app_cache_directory.dart';
import '../utils/media_server_http_client.dart';
import '../utils/platform_http_client_stub.dart'
    if (dart.library.io) '../utils/platform_http_client_io.dart'
    as platform;
import 'device_performance.dart';

part 'artwork_cache.dart';

final _artworkHttpClient = MediaServerHttpClient(client: platform.createArtworkPlatformClient());

@visibleForTesting
int artworkRequestConcurrencyForTier({required bool reduced}) => reduced ? 3 : 6;

// Top-level fields are initialized lazily. The first artwork request happens
// after DevicePerformance has resolved the hardware tier during bootstrap.
final _artworkRequestLimiter = _RequestLimiter(artworkRequestConcurrencyForTier(reduced: DevicePerformance.isReduced));
final _mediaArtworkRequestLimiter = _RequestLimiter(1);
const _mediaArtworkHeader = 'x-pleazyng-media-artwork';

/// UI requests are independent of background audio, downloads, and their artwork.
/// Cancel obsolete work before it can repopulate a hidden UI's image cache.
void setArtworkRequestsVisible(bool visible) => _artworkRequestLimiter.setVisible(visible);

/// Keep the shared artwork fan-out in step with a runtime visual-effects tier change.
void updateArtworkRequestConcurrencyForTier({required bool reduced}) {
  _artworkRequestLimiter.setMaxConcurrent(artworkRequestConcurrencyForTier(reduced: reduced));
}

class ArtworkRequestCancelled extends http.ClientException {
  ArtworkRequestCancelled() : super('UI artwork request cancelled while the application is hidden');
}

Future<void> closeArtworkHttpClientGracefully({Duration drainTimeout = const Duration(seconds: 5)}) {
  return _artworkHttpClient.closeGracefully(drainTimeout: drainTimeout);
}

/// CE closes each factory-created client after a download. Wrap the app-wide
/// shared client so image requests reuse its platform transport without
/// transferring ownership of its lifecycle, and cap artwork fan-out globally.
class _SharedHttpClient extends http.BaseClient {
  final http.Client _inner;
  final _RequestLimiter _limiter;
  final Duration _unclaimedResponseTimeout;
  final Duration _stallTimeout;
  final VoidCallback? _onClose;

  _SharedHttpClient(
    this._inner,
    this._limiter, {
    this._unclaimedResponseTimeout = const Duration(seconds: 2),
    this._stallTimeout = const Duration(seconds: 30),
    this._onClose,
  });

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // This internal cache variant separates active notification artwork from
    // disposable UI requests, including CE's per-key in-flight deduplication.
    // Never forward the marker to the media server.
    final mediaArtwork = request.headers.remove(_mediaArtworkHeader) == '1';
    final permit = await (mediaArtwork ? _mediaArtworkRequestLimiter : _limiter).acquire();
    var released = false;
    final abort = Completer<void>();

    void release() {
      if (released) return;
      released = true;
      permit.release();
    }

    void abortTransport() {
      if (!abort.isCompleted) abort.complete();
    }

    try {
      if (permit.isCancelled) throw ArtworkRequestCancelled();
      permit.onCancel = abortTransport;
      // CE sets no timeouts, so a server that accepts the connection but never
      // answers (or stops mid-body) would hold this slot forever, and once
      // every slot is stuck no artwork loads until restart. Give up after
      // [_stallTimeout] without progress and cancel the transfer.
      final sent = _inner.send(_abortable(request, abort.future));
      final response = await sent.timeout(
        _stallTimeout,
        onTimeout: () {
          abortTransport();
          // Transports without abort support may still answer later.
          unawaited(sent.then<void>((late) => _cancelUnclaimedBody(late.stream), onError: (Object _) {}));
          throw TimeoutException('Artwork response headers stalled', _stallTimeout);
        },
      );

      // CE's cache manager throws for any status other than 200/202 without
      // listening to the body, so _releaseWhenDone would never fire and the
      // permit would leak; six stale-thumb 404s then wedge all artwork loading
      // until restart (#1473). Cancel instead of assuming an untrusted error
      // body is small or finite. Keep the permit until cancellation completes.
      // Hand CE an empty body it never reads. Status set mirrors CE 4.6.4
      // _downloadFile; recheck if the pinned dep is ever bumped.
      if (response.statusCode != 200 && response.statusCode != 202) {
        abortTransport();
        await response.stream.listen(null).cancel().timeout(_stallTimeout);
        release();
        return http.StreamedResponse(
          const Stream<List<int>>.empty(),
          response.statusCode,
          contentLength: 0,
          request: response.request,
          headers: response.headers,
          isRedirect: response.isRedirect,
          persistentConnection: response.persistentConnection,
          reasonPhrase: response.reasonPhrase,
        );
      }

      return http.StreamedResponse(
        _releaseWhenDone(
          response.stream,
          release,
          claimTimeout: _unclaimedResponseTimeout,
          stallTimeout: _stallTimeout,
          onStall: abortTransport,
        ),
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } catch (_) {
      release();
      rethrow;
    }
  }

  @override
  void close() => _onClose?.call();
}

/// CE sends plain [http.Request]s; re-issue one as abortable so a stalled
/// transfer is cancelled at the transport instead of only being abandoned.
http.BaseRequest _abortable(http.BaseRequest request, Future<void> abortTrigger) {
  if (request is! http.Request || request is http.Abortable) return request;
  final abortable = http.AbortableRequest(request.method, request.url, abortTrigger: abortTrigger)
    ..headers.addAll(request.headers)
    ..followRedirects = request.followRedirects
    ..maxRedirects = request.maxRedirects
    ..persistentConnection = request.persistentConnection;
  if (request.bodyBytes.isNotEmpty) abortable.bodyBytes = request.bodyBytes;
  return abortable;
}

// ignore: unused-code
/// Test hook: builds the throttled artwork client with an isolated limiter.
@visibleForTesting
http.Client createArtworkHttpClientForTest(
  http.Client inner, {
  int maxConcurrent = 6,
  Duration unclaimedResponseTimeout = const Duration(seconds: 2),
  Duration stallTimeout = const Duration(seconds: 30),
  ValueListenable<bool>? visibility,
  ValueListenable<bool>? reducedTier,
}) {
  final limiter = _RequestLimiter(maxConcurrent);
  void visibilityChanged() => limiter.setVisible(visibility!.value);
  void tierChanged() => limiter.setMaxConcurrent(artworkRequestConcurrencyForTier(reduced: reducedTier!.value));
  if (visibility != null) {
    visibilityChanged();
    visibility.addListener(visibilityChanged);
  }
  if (reducedTier != null) {
    tierChanged();
    reducedTier.addListener(tierChanged);
  }
  return _SharedHttpClient(
    inner,
    limiter,
    unclaimedResponseTimeout: unclaimedResponseTimeout,
    stallTimeout: stallTimeout,
    onClose: () {
      visibility?.removeListener(visibilityChanged);
      reducedTier?.removeListener(tierChanged);
      limiter.setVisible(false);
    },
  );
}

Stream<List<int>> _releaseWhenDone(
  Stream<List<int>> stream,
  void Function() release, {
  required Duration claimTimeout,
  required Duration stallTimeout,
  required void Function() onStall,
}) {
  var claimed = false;
  var abandoned = false;

  // A cache request can be cancelled after response headers arrive but before
  // CE subscribes to the body (for example when a rail card is disposed).
  // An async* wrapper that is never listened to never enters its `finally`, so
  // without this guard the permit is lost permanently and artwork wedges once
  // every slot has leaked. Give CE ample time to claim the body, then release
  // the slot and cancel the orphaned transport request.
  final claimTimer = Timer(claimTimeout, () {
    if (claimed) return;
    abandoned = true;
    release();
    _cancelUnclaimedBody(stream);
  });

  return (() async* {
    if (abandoned) {
      throw http.ClientException('Artwork response body was abandoned before it was consumed');
    }
    claimed = true;
    claimTimer.cancel();
    try {
      await for (final chunk in stream.timeout(stallTimeout)) {
        yield chunk;
      }
    } on TimeoutException {
      onStall();
      rethrow;
    } finally {
      release();
    }
  })();
}

void _cancelUnclaimedBody(Stream<List<int>> stream) {
  try {
    final subscription = stream.listen((_) {}, onError: (_, _) {});
    unawaited(subscription.cancel().catchError((_) {}));
  } catch (_) {
    // best-effort: The body may already have terminated while the timeout callback ran.
  }
}

class _RequestLimiter {
  int maxConcurrent;
  final Queue<Completer<_RequestPermit>> _queue = Queue<Completer<_RequestPermit>>();
  final Set<_RequestPermit> _active = {};
  bool _visible = true;

  _RequestLimiter(this.maxConcurrent);

  Future<_RequestPermit> acquire() {
    if (!_visible) return Future.error(ArtworkRequestCancelled());
    if (_active.length < maxConcurrent) {
      final permit = _RequestPermit(this);
      _active.add(permit);
      return Future.value(permit);
    }

    final completer = Completer<_RequestPermit>();
    _queue.add(completer);
    return completer.future;
  }

  void setVisible(bool visible) {
    _visible = visible;
    if (visible) return;
    while (_queue.isNotEmpty) {
      _queue.removeFirst().completeError(ArtworkRequestCancelled());
    }
    for (final permit in _active.toList(growable: false)) {
      permit.cancel();
    }
  }

  void setMaxConcurrent(int value) {
    if (value < 1) throw ArgumentError.value(value, 'value', 'must be at least 1');
    maxConcurrent = value;
    _dispatchAvailable();
  }

  void _release(_RequestPermit permit) {
    if (!_active.remove(permit)) return;
    _dispatchAvailable();
  }

  void _dispatchAvailable() {
    while (_visible && _active.length < maxConcurrent && _queue.isNotEmpty) {
      final next = _RequestPermit(this);
      _active.add(next);
      _queue.removeFirst().complete(next);
    }
  }
}

class _RequestPermit {
  final _RequestLimiter _limiter;
  bool _released = false;
  bool isCancelled = false;
  VoidCallback? _onCancel;

  _RequestPermit(this._limiter);

  set onCancel(VoidCallback callback) {
    _onCancel = callback;
    if (isCancelled) callback();
  }

  void cancel() {
    if (_released || isCancelled) return;
    isCancelled = true;
    _onCancel?.call();
  }

  void release() {
    if (_released) return;
    _released = true;
    _onCancel = null;
    _limiter._release(this);
  }
}
