import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/utils/worker_http_client.dart';

void main() {
  late HttpServer server;
  late WorkerHttpClient client;
  late List<http.BaseRequest> direct;
  final hang = <HttpResponse>[];

  Uri at(String path) => Uri.parse('http://${server.address.address}:${server.port}$path');

  setUp(() async {
    direct = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      switch (request.uri.path) {
        case '/art':
          response.headers.set('etag', request.headers.value('x-probe') ?? 'none');
          response.add(List.filled(1000, 7));
          await response.close();
        case '/big':
          for (var i = 0; i < 10; i++) {
            response.add(List.filled(100000, i));
            await response.flush();
          }
          await response.close();
        case '/moved':
          response.statusCode = 302;
          response.headers.set('location', '/art');
          await response.close();
        case '/gone':
          response.statusCode = 404;
          await response.close();
        case '/half':
          response.contentLength = 2000;
          response.add(List.filled(1000, 1));
          await response.flush();
          hang.add(response);
      }
    });
    client = WorkerHttpClient(
      MockClient((request) async {
        direct.add(request);
        return http.Response('direct', 200);
      }),
    );
  });

  tearDown(() async {
    client.close();
    hang.clear();
    await server.close(force: true);
  });

  test('a GET is answered by the worker with its headers, status and body', () async {
    final response = await client.send(http.Request('GET', at('/art'))..headers['x-probe'] = 'seen');
    expect(response.statusCode, 200);
    expect(response.headers['etag'], 'seen');
    expect(response.contentLength, anyOf(1000, isNull));
    expect(await response.stream.toBytes(), List.filled(1000, 7));
    expect(direct, isEmpty);
  });

  test('a large body arrives whole, in order and in few pieces', () async {
    final response = await client.send(http.Request('GET', at('/big')));
    final chunks = await response.stream.toList();
    final bytes = [for (final chunk in chunks) ...chunk];
    expect(bytes.length, 1000000);
    expect([for (var i = 0; i < 10; i++) bytes[i * 100000 + 50000]], [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
    expect(chunks.length, lessThan(12));
  });

  test('requests share the worker without mixing answers', () async {
    final all = await Future.wait([
      for (var i = 0; i < 20; i++) client.get(at('/art'), headers: {'x-probe': 'n$i'}),
    ]);
    expect([for (final r in all) r.headers['etag']], [for (var i = 0; i < 20; i++) 'n$i']);
  });

  test('redirects and error statuses are handed up, never followed', () async {
    final moved = await client.send(http.Request('GET', at('/moved')));
    expect(moved.statusCode, 302);
    expect(moved.headers['location'], '/art');
    await moved.stream.drain<void>();
    final gone = await client.get(at('/gone'));
    expect(gone.statusCode, 404);
  });

  test('an abort ends a stalled body with an error', () async {
    final abort = Completer<void>();
    final response = await client.send(http.AbortableRequest('GET', at('/half'), abortTrigger: abort.future));
    final body = expectLater(response.stream.toBytes(), throwsA(isA<http.RequestAbortedException>()));
    abort.complete();
    await body;
    // The worker is still good for the next request.
    expect((await client.get(at('/art'))).statusCode, 200);
  });

  test('a refused connection is a client error', () async {
    final port = server.port;
    await server.close(force: true);
    await expectLater(client.get(Uri.parse('http://127.0.0.1:$port/art')), throwsA(isA<http.ClientException>()));
  });

  test('a request with a body stays on the direct client', () async {
    await client.post(at('/art'), body: 'x');
    expect(direct.single.method, 'POST');
  });

  test('closing fails what is in flight and refuses more', () async {
    final response = await client.send(http.Request('GET', at('/half')));
    final body = expectLater(response.stream.toBytes(), throwsA(isA<http.ClientException>()));
    await client.closeGracefully();
    await body;
    await expectLater(client.get(at('/art')), throwsA(isA<http.ClientException>()));
  });
}
