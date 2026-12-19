import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/media/media_source_info.dart';
import 'package:plezy/widgets/video_controls/models/track_controls_state.dart';
import 'package:plezy/widgets/video_controls/widgets/track_chapter_controls.dart';

import '../test_helpers/theme.dart';
import '../test_helpers/watch_together_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('late Play On availability keeps the track selector in place', (tester) async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final player = FakeSyncPlayer()..playerType = 'exoplayer';
    addTearDown(player.dispose);

    Widget controls({required VoidCallback? onPlayOn}) => MaterialApp(
      theme: ThemeData(extensions: const [testMonoTokens]),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topRight,
          child: TrackChapterControls(
            player: player,
            chapters: const [],
            chaptersLoaded: true,
            trackControlsState: TrackControlsState(reservePlayOnButtonSpace: true, onPlayOn: onPlayOn),
          ),
        ),
      ),
    );

    await tester.pumpWidget(controls(onPlayOn: null));
    final before = tester.getRect(find.bySemanticsLabel(t.videoControls.tracksButton));

    await tester.pumpWidget(controls(onPlayOn: () {}));
    final after = tester.getRect(find.bySemanticsLabel(t.videoControls.tracksButton));

    expect(after, before);
    expect(find.bySemanticsLabel(t.musicDevices.playOn), findsOneWidget);
  });

  testWidgets('late chapter availability keeps the track selector in place', (tester) async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final player = FakeSyncPlayer()..playerType = 'exoplayer';
    addTearDown(player.dispose);
    final chapters = [MediaChapter(id: 1, startTimeOffset: 0, title: 'Opening')];

    Widget controls({required List<MediaChapter> chapters, required bool chaptersLoaded}) => MaterialApp(
      theme: ThemeData(extensions: const [testMonoTokens]),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topRight,
          child: TrackChapterControls(
            player: player,
            chapters: chapters,
            chaptersLoaded: chaptersLoaded,
            trackControlsState: TrackControlsState(),
          ),
        ),
      ),
    );

    await tester.pumpWidget(controls(chapters: const [], chaptersLoaded: false));
    final before = tester.getRect(find.bySemanticsLabel(t.videoControls.tracksButton));
    expect(find.bySemanticsLabel(t.videoControls.chaptersButton), findsNothing);

    await tester.pumpWidget(controls(chapters: chapters, chaptersLoaded: true));
    final after = tester.getRect(find.bySemanticsLabel(t.videoControls.tracksButton));

    expect(after, before);
    expect(find.bySemanticsLabel(t.videoControls.chaptersButton), findsOneWidget);
  });
}
