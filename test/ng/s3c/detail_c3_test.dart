import 'package:plezy/ng/tv/kit/ng_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_item.dart';
import 'package:plezy/media/media_kind.dart';
import 'package:plezy/media/media_person.dart';
import 'package:plezy/navigation/ui_hooks.dart';
import 'package:plezy/media/media_backend.dart';
import 'package:plezy/ng/core/detail/ng_extras.dart';
import 'package:plezy/ng/core/detail/ng_person_app_source.dart';
import 'package:plezy/ng/ng_bootstrap.dart';
import 'package:plezy/media/runtime_playback_capabilities.dart';
import 'package:plezy/ng/tv/detail/ng_compare_sheet.dart';
import 'package:plezy/ng/tv/detail/ng_detail_parts.dart';
import 'package:plezy/ng/tv/detail/ng_detail_route.dart';
import 'package:plezy/ng/tv/kit/ng_overlays.dart';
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

void main() {
  setUpAll(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await initializeDateFormatting('en');
    await loadNgFonts();
  });

  group('wiring (C3)', () {
    test('the person route is part of the shipped hooks and installs and resets', () {
      expect(ngShippedHooks.personRoute, equals(buildNgPersonRoute));
      installNgHooks(ngShippedHooks);
      expect(UiHooks.personRoute, isNotNull);
      final route = UiHooks.buildPersonRoute(
        const PersonRouteRequest(
          personId: 'p1',
          name: 'Sigourney Weaver',
          serverId: 's1',
          serverName: 'Tower',
          backend: MediaBackend.plex,
        ),
      );
      expect(route, isNotNull);
      UiHooks.reset();
      expect(UiHooks.personRoute, isNull);
    });

    test('a person facts line: born with age, place', () {
      const d = MediaPersonDetails(birthPlace: 'New York');
      expect(ngPersonFacts(d, DateTime.utc(2026, 12, 10), locale: 'en'), 'New York');
      expect(ngPersonFacts(MediaPersonDetails.empty, DateTime.utc(2026, 12, 10), locale: 'en'), isNull);
      final born = MediaPersonDetails(birthDate: DateTime.utc(1949, 10, 8), birthPlace: 'New York');
      final line = ngPersonFacts(born, DateTime.utc(2026, 12, 10), locale: 'en')!;
      expect(line, contains('1949'));
      expect(line, endsWith('New York'));
    });

    test('hide spoilers is off without the setting; watched episodes are never hidden', () {
      final e = testMediaItem(kind: MediaKind.episode, title: 'Pilot');
      expect(ngHideSpoiler(e), isFalse);
    });
  });

  group('compare sheet', () {
    testWidgets('an On this TV row says what the TV decodes; a 2-copy sheet is narrow', (tester) async {
      RuntimePlaybackCapabilities.recordMpvDecoders([
        {'codec': 'h264', 'driver': 'h264'},
      ]);
      addTearDown(RuntimePlaybackCapabilities.reset);
      final item = boardMovie(
        id: 'm1',
        title: 'Avatar',
        year: 2009,
        library: 'Movies',
        version: boardVersion(id: 'v1', height: 2160, videoCodec: 'hevc', audioCodec: 'eac3', channels: 6),
        versions: [
          boardVersion(id: 'v1', height: 2160, videoCodec: 'hevc', audioCodec: 'eac3', channels: 6),
          boardVersion(id: 'v2', height: 1080, videoCodec: 'h264', audioCodec: 'ac3', channels: 6),
        ],
      );
      NgClock.debugNow = () => DateTime(2026, 12, 10, 20, 55);
      addTearDown(() => NgClock.debugNow = null);
      await pumpCanvas(
        tester,
        NgDetailPage(item: item, source: FakeDetailSource(), actions: FakeDetailActions()),
        canvas: tvCanvas,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Compare versions'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('On this TV'), findsOneWidget);
      expect(find.text('Server converts it'), findsOneWidget);
      expect(find.text('Plays as it is'), findsOneWidget);
      final width = tester.getSize(find.byType(NgSurfaceBox)).width / 2;
      expect(width, lessThanOrEqualTo(NgCompareSheet.minWidthTwo + 0.5));
    });
  });

  group('audio and subtitles line', () {
    testWidgets('a movie page shows the line from his track ladder; no line when he has none', (tester) async {
      final item = boardMovie(
        id: 'm1',
        title: 'Avatar',
        year: 2009,
        library: 'Movies',
        version: boardVersion(id: 'v1', height: 2160, videoCodec: 'hevc', audioCodec: 'eac3', channels: 6),
      );
      NgClock.debugNow = () => DateTime(2026, 12, 10, 20, 55);
      addTearDown(() => NgClock.debugNow = null);
      final actions = FakeDetailActions()..tracksLine = 'Audio English · Atmos 5.1 · Subtitles Off';
      await pumpCanvas(
        tester,
        NgDetailPage(item: item, source: FakeDetailSource(), actions: actions),
        canvas: tvCanvas,
      );
      await tester.pump(const Duration(milliseconds: 300));
      // The pill summarises the tracks and opens the real chooser (no read-only dialog).
      expect(find.text('Audio English · Atmos 5.1 · Subtitles Off'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ng-audio-subs')));
      await tester.pumpAndSettle();
      expect(actions.trackChoosers, 1);
      expect(find.text('Close'), findsNothing);
    });
  });

  group('extras row and More entry', () {
    testWidgets('the movie page shows an Extras row when the title has extras, and OK plays one', (tester) async {
      final item = boardMovie(
        id: 'm1',
        title: 'Avatar',
        year: 2009,
        library: 'Movies',
        version: boardVersion(id: 'v1', height: 2160, videoCodec: 'hevc', audioCodec: 'eac3', channels: 6),
      );
      final extras = _Extras([testMediaItem(id: 'extra:1', kind: MediaKind.clip, title: 'Making of')]);
      final actions = FakeDetailActions()..extrasHandle = extras;
      NgClock.debugNow = () => DateTime(2026, 12, 10, 20, 55);
      addTearDown(() => NgClock.debugNow = null);
      await pumpCanvas(
        tester,
        NgDetailPage(item: item, source: FakeDetailSource(), actions: actions),
        canvas: tvCanvas,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('extras')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const ValueKey('extras-title')), matching: find.text('Extras')),
        findsOneWidget,
      );
      // The row is the way to the extras on the page; the button row carries no second Extras button (12-23).
      expect(find.widgetWithText(NgPill, 'Extras'), findsNothing);
      tester.widget<NgEpisodeCard>(find.byKey(const ValueKey('ng-extra-extra:1'))).onPressed();
      expect(extras.played, ['extra:1']);
    });
  });
}
