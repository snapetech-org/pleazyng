import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/library/ng_add_source_page.dart';
import 'package:plezy/sources/source_models.dart';

import '../../test_helpers/theme.dart';
import '../kit/kit_board.dart' show loadNgFonts;
import 's3c_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadNgFonts();
    // The marks without brand art are Material symbols.
    final symbols = FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')
      ..addFont(rootBundle.load('packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf'));
    await symbols.load();
  });
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  Widget themed(Widget Function(BuildContext) builder) => Theme(
    data: ThemeData(brightness: Brightness.dark, extensions: const [testMonoTokens]),
    child: Material(
      type: MaterialType.transparency,
      child: Builder(builder: builder),
    ),
  );
  final kinds = [
    for (final kind in FileSourceKind.values)
      if (kind != FileSourceKind.remoteCloud && kind != FileSourceKind.local) kind,
  ];

  Future<void> marks(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('step one; golden, and the remote reaches every tile', (tester) async {
    final picked = <FileSourceKind>[];
    await pumpCanvas(
      tester,
      themed((c) => ngAddSourcePage(c, TvAddSource(title: 'Add source', kinds: kinds, onPick: picked.add))!),
      canvas: tvCanvas,
      golden: true,
    );
    await marks(tester);
    await expectCanvas('add-source-kinds-1200');
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    for (var row = 0; row < 4; row++) {
      final columns = row == 3 ? 1 : 5;
      for (var i = 0; i < columns; i++) {
        await press(LogicalKeyboardKey.select);
        if (i < columns - 1) await press(LogicalKeyboardKey.arrowRight);
      }
      for (var i = 0; i < columns - 1; i++) {
        await press(LogicalKeyboardKey.arrowLeft);
      }
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(picked, hasLength(16));
    expect(picked.toSet(), kinds.toSet());
  });

  testWidgets('step two; golden', (tester) async {
    TextEditingController text([String value = '']) => TextEditingController(text: value);
    await pumpCanvas(
      tester,
      themed(
        (c) => ngSourceForm(
          c,
          TvSourceForm(
            kind: FileSourceKind.audiobookshelf,
            check: 0,
            form: TvSettingsFormRequest(
              title: 'Add source',
              primaryLabel: 'Connect',
              onPrimary: () {},
              busy: false,
              fields: [
                TvSettingsFormText(label: 'Name', controller: text(), placeholder: 'Audiobookshelf'),
                TvSettingsFormText(label: 'Server URL', controller: text('https://books.example.com')),
                TvSettingsFormPair(
                  TvSettingsFormText(label: 'Username', controller: text('reader')),
                  TvSettingsFormText(
                    label: 'Password',
                    controller: text(),
                    obscure: true,
                    error: 'Password is required.',
                  ),
                ),
                TvSettingsFormMulti(
                  label: 'Show in',
                  options: const [('a', 'Audiobooks'), ('e', 'Ebooks')],
                  selected: const {'a', 'e'},
                  onToggle: (_, _) {},
                ),
                TvSettingsFormMore([
                  TvSettingsFormText(label: 'API token', controller: text()),
                  TvSettingsFormSwitch(label: 'Allow unencrypted HTTP', value: false, onChanged: (_) {}),
                ]),
              ],
            ),
          ),
        )!,
      ),
      canvas: tvCanvas,
      golden: true,
    );
    await marks(tester);
    await expectCanvas('add-source-form-1200');
  });
}
