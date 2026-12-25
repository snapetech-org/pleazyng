import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/library_query.dart';
import 'package:plezy/media/media_filter.dart';
import 'package:plezy/ng/tv/library/ng_filters_panel.dart';
import 'package:plezy/ng/tv/theme/ng_tokens.dart';

import '../kit/kit_board.dart' show loadNgFonts;
import '../s3c/s3c_board.dart';

/// The filters editor as an NG panel over his filter logic (dlg-05 side panel).

late BuildContext _ctx;

MediaFilter _f(String id, String type, String title, {String key = '', List<LibraryFilterOperator>? operators}) =>
    MediaFilter(filter: id, filterType: type, key: key, title: title, type: 'filter', operators: operators);

final _filters = [
  _f('unwatched', 'boolean', 'Unwatched'),
  _f('genre', 'string', 'Genre', key: '/library/sections/1/genre'),
  _f('year', 'integer', 'Year'),
  _f('addedAt', 'date', 'Added'),
  _f('title', 'string', 'Title'),
];

final _values = {
  'genre': [
    for (final n in ['Action', 'Comedy', 'Drama']) MediaFilterValue(key: n.toLowerCase(), title: n),
  ],
};

Future<void> _open(
  WidgetTester tester, {
  List<LibraryFilter> selected = const [],
  List<List<LibraryFilter>>? log,
  bool golden = false,
  List<MediaFilter>? filters,
  Future<List<MediaFilterValue>> Function(MediaFilter)? loader,
}) async {
  await pumpCanvas(
    tester,
    Scaffold(
      backgroundColor: NgTokens.tv.base,
      body: Builder(
        builder: (context) {
          _ctx = context;
          return const SizedBox.expand();
        },
      ),
    ),
    canvas: tvCanvas,
    golden: golden,
  );
  unawaited(
    showNgFiltersPanel(
      _ctx,
      filters: filters ?? _filters,
      selected: selected,
      onFiltersChanged: (f) => log?.add(f),
      serverId: 's1',
      libraryKey: 's1:1',
      loadFilterValues: loader ?? (_) async => const [],
      cachedValues: loader == null ? _values : null,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() async {
    await loadNgFonts();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  testWidgets('the category list shows each filter with its summary; booleans come first and cycle in place', (
    tester,
  ) async {
    final log = <List<LibraryFilter>>[];
    await _open(tester, log: log, golden: true);
    expect(find.text('Filters'), findsOneWidget);
    for (final n in ['Unwatched', 'Genre', 'Year', 'Added', 'Title']) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    expect(find.text('Any'), findsOneWidget);
    await expectCanvas('dlg-05-filters-panel-1200');
    await _tap(tester, 'Unwatched');
    expect(log.last.single.field, 'unwatched');
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('Clear all'), findsOneWidget);
    await _tap(tester, 'Clear all');
    expect(log.last, isEmpty);
  });

  testWidgets('a value list: pick values, All clears, Back returns to the categories', (tester) async {
    final log = <List<LibraryFilter>>[];
    await _open(tester, log: log);
    await _tap(tester, 'Genre');
    expect(find.text('Action'), findsOneWidget);
    await _tap(tester, 'Action');
    await _tap(tester, 'Drama');
    expect(log.last.single.values, ['action', 'drama']);
    await _tap(tester, 'All');
    expect(log.last, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('Genre'), findsOneWidget);
  });

  testWidgets('Back restores a scrolled category even when Clear all appears', (tester) async {
    await _open(tester, filters: [for (var i = 0; i < 30; i++) _f('title$i', 'string', 'Title $i'), _filters[1]]);
    await tester.scrollUntilVisible(find.text('Genre'), 300, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await _tap(tester, 'Genre');
    await _tap(tester, 'Action');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('Genre'))).hasFocus, isTrue);
  });

  testWidgets('a late Genre response cannot replace another category after Back', (tester) async {
    final gate = Completer<List<MediaFilterValue>>();
    await _open(
      tester,
      filters: [
        _filters[1],
        _f('studio', 'string', 'Studio', key: '/x/studio'),
      ],
      loader: (filter) async => filter.filter == 'genre' ? gate.future : [MediaFilterValue(key: 'a', title: 'Acme')],
    );
    await _tap(tester, 'Genre');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, 'Studio');
    gate.complete(_values['genre']!);
    await tester.pumpAndSettle();
    expect(find.text('Acme'), findsOneWidget);
    expect(find.text('Action'), findsNothing);
  });

  testWidgets('a slow value load shows a row, a failed one offers Retry', (tester) async {
    var calls = 0;
    final gate = Completer<List<MediaFilterValue>>();
    await _open(
      tester,
      filters: [_f('studio', 'string', 'Studio', key: '/x/studio')],
      loader: (_) {
        calls++;
        return calls == 1 ? Future.error(StateError('no')) : gate.future;
      },
    );
    await _tap(tester, 'Studio');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Retry'), findsOneWidget);
    await _tap(tester, 'Retry');
    expect(find.text('Loading...'), findsOneWidget);
    gate.complete([MediaFilterValue(key: 'a', title: 'Acme')]);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Acme'), findsOneWidget);
  });

  testWidgets('relative dates: one window is one clause', (tester) async {
    final log = <List<LibraryFilter>>[];
    await _open(tester, log: log);
    await _tap(tester, 'Added');
    await _tap(tester, t.libraries.advancedFilters.dateLastDays(count: '30'));
    expect(log.last.single.op, LibraryFilterOperator.atLeast);
    expect(log.last.single.values, ['-30d']);
  });

  testWidgets('the saved selection shows on its rows', (tester) async {
    await _open(
      tester,
      selected: const [
        LibraryFilter(field: 'unwatched', op: LibraryFilterOperator.is_, values: ['1']),
      ],
    );
    expect(find.text('Yes'), findsOneWidget);
  });
}
