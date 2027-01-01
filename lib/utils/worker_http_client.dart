import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../private_network/network.dart';
import 'app_logger.dart';
import 'certificate_trust.dart';
import 'happy_eyeballs.dart';
import 'managed_http_client.dart';
import 'media_server_timeouts.dart';

/// Runs body-less GETs on an isolate of its own, so their sockets, TLS records
/// and chunks never queue on the UI isolate.
///
/// dart:io moves every TLS record through several event-loop turns of the
/// isolate that owns the socket. A rail of posters is hundreds of them, and on
/// a TV box they landed between the frames of the scroll that asked for them:
/// about a third of the UI thread's work while new rows came in. Here the UI
/// isolate sees one message for the headers and one per [_batchBytes] of body.
///
/// Only the transport moves. Redirect policy, concurrency and stall deadlines
/// stay with the callers above, which is also why the worker never follows a
/// redirect itself. Requests with a body, hosts reached through a private
/// connection (its routes live in the UI isolate), and everything after a
/// failed worker start go to [fallback].
class WorkerHttpClient extends http.BaseClient implements GracefulHttpClient {
  WorkerHttpClient(this.fallback, {this.connectTimeout = MediaServerTimeouts.connect});

  final http.Client fallback;
  final Duration connectTimeout;

  final Map<int, _Exchange> _active = {};
  int _nextId = 0;
  Future<SendPort?>? _worker;
  Isolate? _isolate;
  ReceivePort? _port;
  bool _closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_closed) throw http.ClientException('HTTP client is closed', request.url);
    if (request.method != 'GET' || request.contentLength != 0 || PrivateNetworks.forUri(request.url) != null) {
      return fallback.send(request);
    }
    final worker = await (_worker ??= _start());
    if (_closed) throw http.ClientException('HTTP client is closed', request.url);
    if (worker == null) return fallback.send(request);

    request.finalize();
    final exchange = _Exchange(_nextId++, request, worker);
    _active[exchange.id] = exchange;
    exchange.onDone = () => _active.remove(exchange.id);
    final abort = request is http.Abortable ? request.abortTrigger : null;
    unawaited(abort?.then((_) => exchange.abort(), onError: (Object _) => exchange.abort()));
    worker.send((exchange.id, request.url.toString(), request.headers, request.persistentConnection));
    return exchange.response.future;
  }

  Future<SendPort?> _start() async {
    final port = ReceivePort();
    final ready = Completer<SendPort?>();
    port.listen((message) {
      switch (message) {
        case final SendPort worker:
          if (!ready.isCompleted) ready.complete(worker);
        case _Head():
          _active[message.id]?.onHead(message);
        case _Body():
          _active[message.id]?.onBody(message);
        case _Failure():
          _active[message.id]?.fail(http.ClientException(message.message, _active[message.id]?.request.url));
        default:
          // The exit notice: nothing in flight will be answered any more, and
          // later requests start a new worker.
          port.close();
          if (!ready.isCompleted) ready.complete(null);
          if (!identical(_port, port)) return;
          _port = _isolate = _worker = null;
          _failActive('HTTP worker stopped');
      }
    });
    _port = port;
    try {
      final isolate = await Isolate.spawn(
        _runWorker,
        (port.sendPort, CertificateTrust.userAuthoritiesPem, connectTimeout),
        onExit: port.sendPort,
        debugName: 'artwork-http',
      );
      if (_closed) {
        isolate.kill(priority: Isolate.immediate);
      } else {
        _isolate = isolate;
      }
    } catch (error, stackTrace) {
      appLogger.w('HTTP worker unavailable; using the UI isolate', error: error, stackTrace: stackTrace);
      port.close();
      if (identical(_port, port)) _port = null;
      if (!ready.isCompleted) ready.complete(null);
    }
    return ready.future;
  }

  void _failActive(String reason) {
    for (final exchange in _active.values.toList()) {
      exchange.fail(http.ClientException(reason, exchange.request.url));
    }
  }

  void _stopWorker() {
    _closed = true;
    for (final exchange in _active.values.toList()) {
      exchange.abort();
    }
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }

  @override
  void close() {
    _stopWorker();
    fallback.close();
  }

  @override
  Future<void> closeGracefully({Duration drainTimeout = const Duration(seconds: 2)}) async {
    _stopWorker();
    if (fallback case final GracefulHttpClient graceful) {
      await graceful.closeGracefully(drainTimeout: drainTimeout);
    } else {
      fallback.close();
    }
  }
}

/// The UI isolate's end of one request.
class _Exchange {
  _Exchange(this.id, this.request, this._worker);

  final int id;
  final http.BaseRequest request;
  final SendPort _worker;
  final response = Completer<http.StreamedResponse>();
  late final StreamController<List<int>> _body = StreamController(onCancel: abort);
  void Function()? onDone;
  bool _done = false;

  void onHead(_Head head) {
    if (_done || response.isCompleted) return;
    response.complete(
      http.StreamedResponse(
        _body.stream,
        head.status,
        contentLength: head.contentLength,
        request: request,
        headers: head.headers,
        isRedirect: head.isRedirect,
        persistentConnection: head.persistentConnection,
        reasonPhrase: head.reason,
      ),
    );
  }

  void onBody(_Body body) {
    if (_done) return;
    if (body.bytes case final bytes?) _body.add(bytes.materialize().asUint8List());
    if (body.last) _finish();
  }

  void abort() {
    if (_done) return;
    _worker.send(id);
    fail(http.RequestAbortedException(request.url));
  }

  void fail(Object error) {
    if (_done) return;
    if (response.isCompleted) {
      if (!_body.isClosed) _body.addError(error);
    } else {
      response.completeError(error);
    }
    _finish();
  }

  void _finish() {
    _done = true;
    onDone?.call();
    unawaited(_body.close());
  }
}

class _Head {
  const _Head(
    this.id,
    this.status,
    this.reason,
    this.headers,
    this.contentLength,
    this.isRedirect,
    this.persistentConnection,
  );
  final int id;
  final int status;
  final String? reason;
  final Map<String, String> headers;
  final int? contentLength;
  final bool isRedirect;
  final bool persistentConnection;
}

class _Body {
  const _Body(this.id, this.bytes, {required this.last});
  final int id;
  final TransferableTypedData? bytes;
  final bool last;
}

class _Failure {
  const _Failure(this.id, this.message);
  final int id;
  final String message;
}

/// Most posters fit in one batch; a full-screen backdrop takes a few.
const _batchBytes = 256 * 1024;

/// A slow transfer still reports progress this often, well inside the callers'
/// stall deadline.
const _batchDelay = Duration(milliseconds: 500);

void _runWorker((SendPort, String?, Duration) setup) {
  final (main, authorities, connectTimeout) = setup;
  if (authorities != null) CertificateTrust.useAuthorities(authorities);
  // The same pool as the UI isolate's client (see platform_http_client_io).
  final client = IOClient(
    HttpClient()
      ..connectionTimeout = connectTimeout
      ..maxConnectionsPerHost = 12
      ..idleTimeout = const Duration(seconds: 15)
      ..connectionFactory = _connect,
  );
  final aborts = <int, Completer<void>>{};
  final inbox = ReceivePort();
  main.send(inbox.sendPort);
  inbox.listen((message) {
    switch (message) {
      case final int id:
        aborts.remove(id)?.complete();
      case (final int id, final String url, final Map<String, String> headers, final bool persistent):
        final abort = aborts[id] = Completer<void>();
        final request = http.AbortableRequest('GET', Uri.parse(url), abortTrigger: abort.future)
          ..headers.addAll(headers)
          ..followRedirects = false
          ..persistentConnection = persistent;
        unawaited(_exchange(client, request, id, main).whenComplete(() => aborts.remove(id)));
    }
  });
}

/// [happyEyeballsConnectionFactory] without the private routes, which never
/// reach the worker.
Future<ConnectionTask<Socket>> _connect(Uri url, String? proxyHost, int? proxyPort) {
  if (proxyHost != null) return Socket.startConnect(proxyHost, proxyPort!);
  final secure = url.isScheme('https');
  return Future.value(startHappyEyeballsConnect(url.host, url.port, secure: secure));
}

Future<void> _exchange(http.Client client, http.BaseRequest request, int id, SendPort main) async {
  final batch = BytesBuilder(copy: false);
  Timer? due;
  void flush({bool last = false}) {
    due?.cancel();
    due = null;
    if (batch.isEmpty && !last) return;
    main.send(_Body(id, batch.isEmpty ? null : TransferableTypedData.fromList([batch.takeBytes()]), last: last));
  }

  try {
    final response = await client.send(request);
    main.send(
      _Head(
        id,
        response.statusCode,
        response.reasonPhrase,
        response.headers,
        response.contentLength,
        response.isRedirect,
        response.persistentConnection,
      ),
    );
    await for (final chunk in response.stream) {
      batch.add(chunk);
      if (batch.length >= _batchBytes) {
        flush();
      } else {
        due ??= Timer(_batchDelay, flush);
      }
    }
    flush(last: true);
  } catch (error) {
    due?.cancel();
    main.send(_Failure(id, error is http.ClientException ? error.message : '$error'));
  }
}
