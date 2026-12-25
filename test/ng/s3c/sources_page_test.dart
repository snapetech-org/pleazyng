import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/kit/ng_capsule.dart';
import 'package:plezy/ng/tv/kit/ng_rows.dart';
import 'package:plezy/ng/tv/library/ng_sources_page.dart';
import 'package:plezy/ng/tv/settings/pages/ng_checklist_sheet.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_routes.dart';
import 'package:plezy/sources/source_models.dart';
import 'package:plezy/widgets/provider_mark.dart';

import '../../test_helpers/theme.dart';
import '../kit/kit_board.dart' show loadNgFonts;
import 's3c_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadNgFonts);
  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
    UiHooks.tvScreens = ngTvScreens;
  });
  tearDown(() => UiHooks.tvScreens = null);

  Widget themed(Widget child) => Theme(
    data: ThemeData(brightness: Brightness.dark, extensions: const [testMonoTokens]),
    child: ColoredBox(color: const Color(0xFF14110F), child: child),
  );

  TvSources data(List<String> log, {bool grid = false}) => TvSources(
    title: 'Cloud files',
    hint: 'Files from your own cloud and servers.',
    loading: false,
    indexing: false,
    error: null,
    sections: [
      TvSourcesSection(
        rows: [
          TvSourcesRow(
            title: 'Podcasts',
            subtitle: 'Discover shows',
            glyph: TvSourcesGlyph.podcast,
            chevron: true,
            onTap: () => log.add('podcasts'),
          ),
        ],
      ),
      TvSourcesSection(
        title: 'Continue reading',
        rows: [
          TvSourcesRow(
            title: 'The Long Way',
            subtitle: 'Example Author',
            glyph: TvSourcesGlyph.book,
            progress: 0.42,
            onTap: () {},
          ),
        ],
      ),
      TvSourcesSection(
        rows: [
          TvSourcesRow(
            title: 'Home NAS',
            subtitle: 'SMB · Unencrypted',
            glyph: TvSourcesGlyph.source,
            onTap: () => log.add('open nas'),
            menu: [
              TvSourcesMenuItem(label: 'Scan', onTap: () => log.add('scan')),
              TvSourcesMenuItem(label: 'Remove source', destructive: true, onTap: () => log.add('remove')),
            ],
          ),
        ],
      ),
    ],
    rows: const [],
    posters: grid
        ? [
            for (var i = 0; i < 6; i++)
              ngSourcePoster(
                _ctx!,
                TvSourcePoster(
                  title: 'Book number $i',
                  subtitle: 'Example Author',
                  cover: ColoredBox(color: Color(0xFF3A2F2A + i * 0x040404)),
                  progress: i == 1 ? 0.5 : null,
                  onTap: () => log.add('poster $i'),
                ),
              )!,
          ]
        : const [],
    kinds: [
      TvSourcesKind(label: 'All', selected: true, onTap: () {}),
      TvSourcesKind(label: 'Ebooks', selected: false, onTap: () => log.add('ebooks')),
    ],
    actions: [TvSourcesAction(label: 'Add', glyph: 'plus', onTap: () => log.add('add'))],
    menu: [
      TvSourcesMenuGroup(
        header: 'Sort',
        items: [
          TvSourcesMenuItem(label: 'Title', selected: true, onTap: () => log.add('sort title')),
          TvSourcesMenuItem(label: 'Author', onTap: () => log.add('sort author')),
        ],
      ),
    ],
    optionsLabel: 'Options',
    query: '',
    searchLabel: 'Search',
    onSearch: (_) {},
    emptyText: 'Nothing here',
    showEmpty: false,
  );

  testWidgets('rows, sections, kind pills, row menu and options panel; golden', (tester) async {
    final log = <String>[];
    await pumpCanvas(
      tester,
      themed(Builder(builder: (context) => ngSourcesPage(context, data(log))!)),
      canvas: tvCanvas,
      golden: true,
    );
    await expectCanvas('lib-05-sources-1200');
    await tester.tap(find.text('Podcasts'));
    await tester.tap(find.text('Ebooks'));
    await tester.tap(find.text('Add'));
    expect(log, ['podcasts', 'ebooks', 'add']);
    await tester.tap(find.text('Options'));
    await tester.pumpAndSettle();
    expect(find.text('Sort'), findsOneWidget);
    await tester.tap(find.text('Author'));
    await tester.pumpAndSettle();
    expect(log.last, 'sort author');
  });

  testWidgets('a source icon turns dark on the white focused row', (tester) async {
    await pumpCanvas(
      tester,
      themed(
        Column(
          children: [
            NgRow(label: 'First', onPressed: () {}),
            NgRow(label: 'BookOrbit', leading: const FileSourceMark(FileSourceKind.bookorbit), onPressed: () {}),
          ],
        ),
      ),
      canvas: tvCanvas,
    );
    final icon = find.descendant(of: find.byType(FileSourceMark), matching: find.byType(RichText));
    Color? color() => tester.widget<RichText>(icon).text.style?.color;
    expect(color(), isNot(NgCapsule.ink));
    Focus.of(tester.element(find.text('BookOrbit'))).requestFocus();
    await tester.pumpAndSettle();
    expect(color(), NgCapsule.ink);
  });

  testWidgets('a shelf draws posters', (tester) async {
    final log = <String>[];
    late BuildContext captured;
    await pumpCanvas(
      tester,
      themed(
        Builder(
          builder: (context) {
            captured = context;
            _ctx = context;
            return const SizedBox();
          },
        ),
      ),
      canvas: tvCanvas,
    );
    expect(captured, isNotNull);
    await pumpCanvas(
      tester,
      themed(Builder(builder: (context) => ngSourcesPage(context, data(log, grid: true))!)),
      canvas: tvCanvas,
      golden: true,
    );
    expect(find.text('Book number 3'), findsOneWidget);
    await tester.tap(find.text('Book number 2'));
    expect(log, ['poster 2']);
    await expectCanvas('lib-05-sources-shelf-1200');
  });

  testWidgets('checklist panel: loads, ticks save through the callback, Close ends it', (tester) async {
    final ticks = <String>[];
    final state = ValueNotifier<TvChecklist>(
      const TvChecklist(title: 'Pre-roll videos', closeLabel: 'Close', items: [], loading: true),
    );
    await pumpCanvas(
      tester,
      themed(
        Builder(
          builder: (context) => Center(
            child: TextButton(onPressed: () => ngChecklist(context, state), child: const Text('open')),
          ),
        ),
      ),
      canvas: tvCanvas,
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 400));
    state.value = TvChecklist(
      title: 'Pre-roll videos',
      description: 'Pick the ones to play.',
      closeLabel: 'Close',
      items: [
        TvChecklistItem(label: 'Intro one', checked: false, onChanged: (v) => ticks.add('one $v')),
        TvChecklistItem(label: 'Intro two', checked: true, onChanged: (v) => ticks.add('two $v')),
      ],
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Intro one'));
    await tester.tap(find.text('Intro two'));
    expect(ticks, ['one true', 'two false']);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Pre-roll videos'), findsNothing);
  });
}

BuildContext? _ctx;
