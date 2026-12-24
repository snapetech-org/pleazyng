import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/library_filter_result.dart';
import 'package:plezy/media/library_query.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_library.dart';
import 'package:plezy/media/media_sort.dart';
import 'package:plezy/ng/core/library/ng_browse_model.dart';
import 'package:plezy/ng/core/library/ng_copy_watch_sync.dart';
import 'package:plezy/ng/core/library/ng_library_data.dart';
import 'package:plezy/ng/core/titles/library_roles.dart';

import '../../../test_helpers/media_items.dart';

const _shows = MediaLibrary(
  id: '7',
  backend: MediaBackend.plex,
  title: 'TV Shows',
  kind: MediaKind.show,
  serverId: 'tower',
);

class _Data implements NgLibraryData {
  final List<LibraryQuery> pages = [];
  final Map<String, MediaItem> items = {};

  @override
  Future<List<MediaSort>> sortOptions(MediaLibrary library) async => [
    MediaSort(key: 'titleSort', title: 'Title'),
    MediaSort(key: 'addedAt', title: 'Date added'),
  ];

  @override
  Future<LibraryFilterResult> filters(MediaLibrary library) async => LibraryFilterResult.empty;

  @override
  Future<LibraryPage<MediaItem>> page(MediaLibrary library, LibraryQuery query) async {
    pages.add(query);
    final item = items[library.id];
    return LibraryPage(items: [?item], totalCount: item == null ? 0 : 1, offset: query.offset);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Saved choices that arrive when the test says so.
class _Store implements NgBrowseStore {
  final saved = Completer<({MediaSortChoice? sort, List<LibraryFilter> filters})>();

  @override
  Future<({MediaSortChoice? sort, List<LibraryFilter> filters})> read(String key) => saved.future;

  @override
  Future<void> saveSort(String key, MediaSortChoice? sort) async {}

  @override
  Future<void> saveFilters(String key, List<LibraryFilter> filters) async {}
}

/// A choice made while the saved sort is still being read must not cancel reading it.
void main() {
  late _Data data;
  late _Store store;
  late NgBrowseModel model;

  setUp(() {
    data = _Data();
    store = _Store();
    model = NgBrowseModel(data: data, subject: NgLibrarySubject.single(_shows), store: store);
  });
  tearDown(() => model.dispose());

  void savedArrives() => store.saved.complete((
    sort: const MediaSortChoice('addedAt', descending: true),
    filters: const <LibraryFilter>[],
  ));

  test('filtered results leave the last full group intact until an unfiltered refresh', () async {
    final registry = NgCopyRegistry.instance..clear();
    addTearDown(registry.clear);
    final group = NgLibraryGroup(
      kind: MediaKind.movie,
      serverId: 'tower',
      stem: 'movies',
      members: [
        for (final id in ['1', '2'])
          MediaLibrary(
            id: id,
            backend: MediaBackend.plex,
            title: id == '1' ? 'Movies' : 'Movies 4K',
            kind: MediaKind.movie,
            serverId: 'tower',
          ),
      ],
    );
    registry.configure([group]);
    for (final library in group.members) {
      data.items[library.id] = testMediaItem(
        id: library.id,
        libraryId: library.id,
        serverId: 'tower',
        title: 'Movie',
        guid: 'plex://movie/abc',
      );
    }
    final merged = NgBrowseModel(data: data, store: store, subject: NgLibrarySubject.merged(group));
    addTearDown(merged.dispose);
    savedArrives();
    await merged.start();
    final key = data.items['1']!.globalKey;
    expect(registry.siblingsOf(key).single.id, '2');
    data.items.remove('2');
    await merged.applyGenre('12');
    expect(registry.siblingsOf(key).single.id, '2');
    await merged.applyFilters([]);
    expect(registry.siblingsOf(key), isEmpty);
  });

  test('a saved Group by keeps the saved sort', () async {
    final started = model.start();
    final grouped = model.applyGrouping('episodes');
    savedArrives();
    await Future.wait([started, grouped]);
    expect(model.sortOptions, hasLength(2));
    expect(model.sort?.key, 'addedAt');
    expect(model.descending, isTrue);
    expect(model.typeParam, '4');
    expect(data.pages, hasLength(1), reason: 'the titles load once, already grouped');
  });

  test('a genre picked before Browse has opened keeps the saved sort', () async {
    final started = model.start();
    final genre = model.applyGenre('12');
    savedArrives();
    await Future.wait([started, genre]);
    expect(model.sortOptions, hasLength(2));
    expect(model.sort?.key, 'addedAt');
    expect(model.filters.single.values, ['12']);
  });
}
