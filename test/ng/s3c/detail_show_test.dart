import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/ng/core/detail/ng_extras.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/ng/tv/detail/ng_detail_route.dart';
import 'package:plezy/ng/tv/onboarding/ng_onb_page.dart';

import '../../test_helpers/media_items.dart';
import '../kit/kit_board.dart' show loadNgFonts;
import 'detail_fixtures.dart';
import 's3c_board.dart';

class _Extras extends ChangeNotifier implements NgExtras {
  _Extras(this.previews);

  @override
  final List<MediaItem> previews;
  final List<String> played = [];

  @override
  void play(BuildContext context, MediaItem preview) => played.add(preview.id);

  @override
  void browse(BuildContext context) => played.add('browse');

  @override
  void setLibrary(MediaItem item, List<MediaItem> library) {}
}

Future<FakeDetailActions> _pumpShow(
  WidgetTester tester, {
  Size canvas = boardCanvas,
  bool golden = false,
  NgExtras? extras,
  int? resumeNumber,
}) async {
  final fixture = showBoard();
  final source = fixture.source;
  if (resumeNumber != null) {
    final episodes = source.episodesBySeason['ted-s2']!;
    final index = resumeNumber - 1;
    episodes[index] = episodes[index].copyWith(viewOffsetMs: 60000);
  }
  final actions = FakeDetailActions()..extrasHandle = extras;
  NgClock.debugNow = () => DateTime(2026, 12, 10, 20, 55);
  addTearDown(() => NgClock.debugNow = null);
  await BoardArt.prepare(
    tester,
    [
      fixture.item.artPath,
      fixture.item.clearLogoPath,
      for (final e in fixture.source.episodesBySeason.values.expand((x) => x)) e.thumbPath,
    ],
    frosts: [fixture.item.artPath!],
  );
  await pumpCanvas(
    tester,
    NgDetailPage(
      item: fixture.item,
      source: resumeNumber == null
          ? source
          : FakeDetailSource(
              seasonsList: source.seasonsList,
              episodesBySeason: source.episodesBySeason,
              onDeckItem: source.episodesBySeason['ted-s2']![resumeNumber - 1],
            ),
      actions: actions,
    ),
    canvas: canvas,
    golden: golden,
  );
  await tester.pump();
  await settleArt(tester);
  return actions;
}

void main() {
  setUpAll(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await loadNgFonts();
  });

  group('show page goldens (S2 show)', () {
    testWidgets('show', (tester) async {
      await _pumpShow(tester, golden: true);
      await expectCanvas('s3c-show');
    });

    testWidgets('show-1200', (tester) async {
      await _pumpShow(tester, canvas: tvCanvas, golden: true);
      await expectCanvas('s3c-show-1200');
    });
  });

  group('show page behaviour', () {
    testWidgets('opens on Next for the episode after the watched ones, with its season chosen', (tester) async {
      await _pumpShow(tester);
      expect(find.text('Next S2 E4'), findsOneWidget);
      expect(find.text('Carol of the Bells · 4K'), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'ng-show-play');
      expect(find.text('Next: 4 · Carol of the Bells'), findsNothing);
    });

    testWidgets('plain 1080p is silent: no tag in the meta line, the Play tile or the episode cards', (tester) async {
      await _pumpShow(tester);
      expect(find.textContaining('1080p'), findsNothing);
    });

    testWidgets('the cast row is left out of the S2 540 high canvas', (tester) async {
      await _pumpShow(tester);
      expect(find.byKey(const ValueKey('cast')), findsNothing);
    });

    testWidgets('the cast row fills the bottom of the 675 dp canvas', (tester) async {
      await _pumpShow(tester, canvas: tvCanvas);
      expect(find.byKey(const ValueKey('cast')), findsOneWidget);
      final bottom = tester.getBottomLeft(find.byKey(const ValueKey('cast'))).dy;
      expect(bottom / 2, lessThanOrEqualTo(675)); // the TV canvas draws at 2x
    });

    testWidgets('an Extras row sits under Cast on the TV canvas, and the page moves up to reach it', (tester) async {
      final extras = _Extras([testMediaItem(id: 'extra:1', kind: MediaKind.clip, title: 'Behind the scenes')]);
      await _pumpShow(tester, canvas: tvCanvas, extras: extras);
      expect(find.byKey(const ValueKey('extras')), findsOneWidget);
      expect(find.text('Extras'), findsOneWidget, reason: 'the row heading; no second Extras button (12-23)');
      // Rest: the row is below the canvas (the 675 dp canvas draws at 2x).
      expect(tester.getTopLeft(find.byKey(const ValueKey('extras-title'))).dy / 2, greaterThan(675 - 30));
      // Down from the actions walks to the tabs, the episodes, then the cast row; one more Down is the extras.
      for (var i = 0; i < 12 && !(extras.played.contains('extra:1')); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 300));
        final top = tester.getTopLeft(find.byKey(const ValueKey('extras-title'))).dy / 2;
        if (top < 675 - 30) break;
      }
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getTopLeft(find.byKey(const ValueKey('extras-title'))).dy / 2, lessThan(675 - 30));
    });

    testWidgets('no Extras row on the 540 board canvas', (tester) async {
      final extras = _Extras([testMediaItem(id: 'extra:1', kind: MediaKind.clip, title: 'Behind the scenes')]);
      await _pumpShow(tester, extras: extras);
      expect(find.byKey(const ValueKey('extras')), findsNothing);
    });

    testWidgets('no Extras row for a title without extras', (tester) async {
      await _pumpShow(tester, canvas: tvCanvas);
      expect(find.byKey(const ValueKey('extras')), findsNothing);
    });

    testWidgets('the next episode is first at the content edge, the one before it peeks', (tester) async {
      await _pumpShow(tester);
      expect(tester.getTopLeft(find.text('4 · Carol of the Bells')).dx / 2, closeTo(92, 0.5));
      final before = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.endsWith('ted-s2e3'),
      );
      expect(tester.getTopLeft(before).dx, lessThan(0));
      expect(find.text('3 · Do the Right-Est Thing'), findsNothing);
    });

    testWidgets('OK plays the next episode; the description follows the focused card', (tester) async {
      final actions = await _pumpShow(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 200));
      expect(actions.calls.last, 'episode ted-s2e4');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('5 · Rainbow'), findsWidgets);
      expect(find.textContaining('Next:'), findsNothing);
    });

    testWidgets('Down from the season reaches Resume E9 even at the scroll limit, and Left reaches E8', (tester) async {
      final actions = await _pumpShow(tester, canvas: tvCanvas, resumeNumber: 9);
      // Play, the pills row, the season, then the episodes.
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(actions.calls.last, 'episode ted-s2e9');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(actions.calls.last, 'episode ted-s2e8');
    });

    testWidgets('the route seam opens shows too, with the season it was asked for', (tester) async {
      final show = showBoard().item;
      expect(buildNgDetailRoute(DetailRouteRequest(metadata: show, initialSeasonIndex: 1)), isNotNull);
    });

    test('season and episode items and a show asked for with an episode open the NG pages', () {
      for (final kind in [MediaKind.season, MediaKind.episode]) {
        expect(buildNgDetailRoute(DetailRouteRequest(metadata: testMediaItem(kind: kind))), isNotNull);
      }
      final show = showBoard().item;
      expect(
        buildNgDetailRoute(DetailRouteRequest(metadata: show, initialSeasonId: 'ted-s2', initialEpisodeId: 'ted-s2e4')),
        isNotNull,
      );
      expect(buildNgDetailRoute(DetailRouteRequest(metadata: testMediaItem(kind: MediaKind.album))), isNull);
      expect(
        buildNgDetailRoute(DetailRouteRequest(metadata: show, isOffline: true))?.settings.name,
        'ng-offline-detail',
      );
    });

    testWidgets('OK on a season tab opens the season page; OK on an episode card plays it', (tester) async {
      final actions = await _pumpShow(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 300));
      expect(actions.calls.last, startsWith('season '));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        actions.calls.last,
        startsWith('episode '),
        reason: 'Nick 12-12: OK plays; the page is under hold OK / MENU',
      );
      expect(actions.calls.where((c) => c.startsWith('openEpisode')), isEmpty);
    });
  });
}
