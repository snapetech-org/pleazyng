import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:plezy/database/app_database.dart';
import 'package:plezy/media/library_query.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_server_client.dart';
import 'package:plezy/services/music/music_playlist_loader.dart';
import 'package:plezy/services/playlist_items_loader.dart';
import 'package:plezy/services/playlist_membership.dart';
import 'package:plezy/services/plex_api_cache.dart';

import '../test_helpers/backend_client_fixtures.dart';
import '../test_helpers/http_fixtures.dart';

void main() {
  late AppDatabase db;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    PlexApiCache.initialize(db);
  });
  tearDown(() => db.close());

  test('playlist membership identity retention has a 100000-entry ceiling', () {
    expect(() => PlaylistMembership(maxEntries: 100001), throwsArgumentError);
  });

  test('strict playlist membership rejects exact totals above its 100000-entry ceiling', () {
    final membership = PlaylistMembership(requireOccurrenceIds: true);
    final item = MediaItem.jellyfin(id: 'track', kind: MediaKind.track, playlistItemId: 'entry-1');

    expect(
      () => membership.check(LibraryPage(items: [item], totalCount: 100001), start: 0, size: 1),
      throwsFormatException,
    );
  });

  test('playlist membership rejects oversized UTF-8 occurrence IDs', () {
    final membership = PlaylistMembership(requireOccurrenceIds: true);
    final item = MediaItem.jellyfin(id: 'track', kind: MediaKind.track, playlistItemId: List.filled(129, 'é').join());

    expect(() => membership.check(LibraryPage(items: [item], totalCount: 1), start: 0, size: 1), throwsFormatException);
  });

  test('playlist membership rejects IDs whose aggregate exceeds 8 MiB', () {
    const itemCount = 32769;
    final suffix = List.filled(251, 'x').join();
    final items = [
      for (var i = 0; i < itemCount; i++)
        MediaItem.jellyfin(
          id: 'track-$i',
          kind: MediaKind.track,
          playlistItemId: '${i.toRadixString(36).padLeft(3, '0')}$suffix',
        ),
    ];
    final membership = PlaylistMembership(maxEntries: 40000, requireOccurrenceIds: true);

    expect(
      () => membership.check(
        LibraryPage(items: items, totalCount: itemCount),
        start: 0,
        size: itemCount,
      ),
      throwsFormatException,
    );
  });

  for (final backend in [MediaBackend.plex, MediaBackend.jellyfin, MediaBackend.emby]) {
    final plex = backend == MediaBackend.plex;
    MediaServerClient clientFor(Future<http.Response> Function(http.Request) handler) {
      final client = plex
          ? testPlexClient(handler: handler)
          : testJellyfinClient(
              connection: backend == MediaBackend.emby ? testEmbyConnection() : null,
              handler: handler,
            );
      addTearDown(client.close);
      return client;
    }

    for (final length in [400, 403]) {
      test('$backend preserves $length ordered playlist entries without a server count', () async {
        final client = clientFor((request) async {
          final params = request.url.queryParameters;
          final start = int.parse(params[plex ? 'X-Plex-Container-Start' : 'StartIndex']!);
          final size = int.parse(params[plex ? 'X-Plex-Container-Size' : 'Limit']!);
          final rows = [
            for (int i = start; i < math.min(start + size, length); i++)
              if (plex)
                {'ratingKey': '${i % 7}', 'type': 'track', 'playlistItemID': i + 1}
              else
                {'Id': '${i % 7}', 'Type': 'Audio', 'PlaylistItemId': '${i + 1}'},
          ];
          return jsonResponse(
            plex
                ? {
                    'MediaContainer': {'size': rows.length, 'Metadata': rows},
                  }
                : {'Items': rows},
          );
        });
        final expected = List.generate(length, (i) => '${i % 7}');
        expect((await fetchAllPlaylistItems(client, '42', requireComplete: true)).map((i) => i.id), expected);
        final read = MusicPlaylistRead(client, '42', current: () => true, maxItems: length);
        await read.window(0, active: () => true);
        expect((await read.all(active: () => true)).map((i) => i.id), expected);
      });
    }

    test('$backend stops a repeated playlist page even without a reported count or offset', () async {
      final requests = <int>[];
      final client = clientFor((request) async {
        final start = int.parse(request.url.queryParameters[plex ? 'X-Plex-Container-Start' : 'StartIndex']!);
        requests.add(start);
        final rows = [
          if (start < 4)
            for (var i = 1; i <= 2; i++)
              if (plex)
                {'ratingKey': '7', 'type': 'track', 'playlistItemID': i}
              else
                {'Id': '7', 'Type': 'Audio', 'PlaylistItemId': '$i'},
        ];
        return jsonResponse(
          plex
              ? {
                  'MediaContainer': {'Metadata': rows},
                }
              : {'Items': rows},
        );
      });
      await expectLater(fetchAllPlaylistItems(client, '42', pageSize: 2, requireComplete: true), throwsFormatException);
      expect(requests, [0, 2]);
    });

    test('$backend rejects an occurrence that overlaps a later item from the previous page', () async {
      final requests = <int>[];
      final client = clientFor((request) async {
        final start = int.parse(request.url.queryParameters[plex ? 'X-Plex-Container-Start' : 'StartIndex']!);
        requests.add(start);
        final ids = start == 0
            ? [1, 2]
            : start == 2
            ? [2, 3]
            : const <int>[];
        final rows = [
          for (final id in ids)
            if (plex)
              {'ratingKey': 'same-track', 'type': 'track', 'playlistItemID': id}
            else
              {'Id': 'same-track', 'Type': 'Audio', 'PlaylistItemId': '$id'},
        ];
        return jsonResponse(
          plex
              ? {
                  'MediaContainer': {'size': rows.length, 'totalSize': 4, 'offset': start, 'Metadata': rows},
                }
              : {'Items': rows, 'TotalRecordCount': 4},
        );
      });

      await expectLater(fetchAllPlaylistItems(client, '42', pageSize: 2, requireComplete: true), throwsFormatException);
      expect(requests, [0, 2]);
    });

    test('$backend accepts an identical same-offset window re-read', () async {
      final client = clientFor((request) async {
        final start = int.parse(request.url.queryParameters[plex ? 'X-Plex-Container-Start' : 'StartIndex']!);
        final rows = [
          for (final id in [1, 2])
            if (plex)
              {'ratingKey': 'track-$id', 'type': 'track', 'playlistItemID': id}
            else
              {'Id': 'track-$id', 'Type': 'Audio', 'PlaylistItemId': '$id'},
        ];
        return jsonResponse(
          plex
              ? {
                  'MediaContainer': {'size': rows.length, 'totalSize': 2, 'offset': start, 'Metadata': rows},
                }
              : {'Items': rows, 'TotalRecordCount': 2},
        );
      });
      final read = MusicPlaylistRead(client, '42', current: () => true, maxItems: 2);

      final first = await read.window(0, active: () => true);
      final repeated = await read.window(0, active: () => true);

      expect(first.items.map((item) => playlistOccurrenceId(item)), repeated.items.map(playlistOccurrenceId));
    });

    test('$backend rejects a changed same-offset window', () async {
      var readCount = 0;
      final client = clientFor((request) async {
        final start = int.parse(request.url.queryParameters[plex ? 'X-Plex-Container-Start' : 'StartIndex']!);
        final ids = readCount++ == 0 ? [1, 2] : [1, 3];
        final rows = [
          for (final id in ids)
            if (plex)
              {'ratingKey': 'track-$id', 'type': 'track', 'playlistItemID': id}
            else
              {'Id': 'track-$id', 'Type': 'Audio', 'PlaylistItemId': '$id'},
        ];
        return jsonResponse(
          plex
              ? {
                  'MediaContainer': {'size': rows.length, 'totalSize': 2, 'offset': start, 'Metadata': rows},
                }
              : {'Items': rows, 'TotalRecordCount': 2},
        );
      });
      final read = MusicPlaylistRead(client, '42', current: () => true, maxItems: 2);

      await read.window(0, active: () => true);
      await expectLater(read.window(0, active: () => true), throwsFormatException);
    });

    test('$backend enforces the read identity limit before caching oversized membership', () async {
      final client = clientFor((request) async {
        final start = int.parse(request.url.queryParameters[plex ? 'X-Plex-Container-Start' : 'StartIndex']!);
        final rows = [
          for (final id in [1, 2])
            if (plex)
              {'ratingKey': 'track-$id', 'type': 'track', 'playlistItemID': id}
            else
              {'Id': 'track-$id', 'Type': 'Audio', 'PlaylistItemId': '$id'},
        ];
        return jsonResponse(
          plex
              ? {
                  'MediaContainer': {'size': rows.length, 'totalSize': 3, 'offset': start, 'Metadata': rows},
                }
              : {'Items': rows, 'TotalRecordCount': 3},
        );
      });
      final read = MusicPlaylistRead(client, '42', current: () => true, maxItems: 2);

      await expectLater(read.window(0, active: () => true), throwsStateError);
    });

    test('$backend rejects membership with a missing track identity', () async {
      final client = clientFor(
        (_) async => jsonResponse(
          plex
              ? {
                  'MediaContainer': {
                    'Metadata': [
                      {'type': 'track'},
                    ],
                  },
                }
              : {
                  'Items': [
                    {'Type': 'Audio'},
                  ],
                },
        ),
      );
      await expectLater(fetchAllPlaylistItems(client, '42', requireComplete: true), throwsFormatException);
    });

    test('$backend rejects strict membership without playlist occurrence IDs', () async {
      final client = clientFor(
        (_) async => jsonResponse(
          plex
              ? {
                  'MediaContainer': {
                    'size': 1,
                    'totalSize': 1,
                    'Metadata': [
                      {'ratingKey': 'track-1', 'type': 'track'},
                    ],
                  },
                }
              : {
                  'Items': [
                    {'Id': 'track-1', 'Type': 'Audio'},
                  ],
                  'TotalRecordCount': 1,
                },
        ),
      );

      await expectLater(fetchAllPlaylistItems(client, '42', requireComplete: true), throwsFormatException);
      final read = MusicPlaylistRead(client, '42', current: () => true, maxItems: 2);
      await expectLater(read.window(0, active: () => true), throwsFormatException);
    });

    test('$backend rejects an unrecognizable reply and accepts a confirmed empty playlist', () async {
      var empty = false;
      final client = clientFor(
        (_) async => jsonResponse(
          empty
              ? (plex
                    ? {
                        'MediaContainer': {'size': 0},
                      }
                    : {'Items': []})
              : {'message': 'Please retry'},
        ),
      );
      await expectLater(fetchAllPlaylistItems(client, '42', requireComplete: true), throwsFormatException);
      empty = true;
      expect(await fetchAllPlaylistItems(client, '42', requireComplete: true), isEmpty);
    });
  }
}
