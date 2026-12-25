import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/focus/focusable_button.dart';
import 'package:plezy/focus/input_mode_tracker.dart';
import 'package:plezy/utils/platform_detector.dart';
import 'package:plezy/widgets/focused_scroll_scaffold.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TvDetectionService.debugSetAppleTVOverride(false);
  });

  tearDown(() {
    TvDetectionService.debugSetAppleTVOverride(null);
  });

  testWidgets('scrolls to top on the iOS status-bar tap', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(top: 25)),
          child: FocusedScrollScaffold(
            title: const Text('Settings'),
            slivers: [
              SliverList.builder(
                itemCount: 40,
                itemBuilder: (context, index) => SizedBox(height: 100, child: Text('Row $index')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final position = tester.state<ScrollableState>(find.byType(Scrollable)).position;
    position.jumpTo(1500);
    await tester.pump();
    expect(position.pixels, 1500);

    // The scroll view inherits the route's PrimaryScrollController, which is
    // how the Scaffold finds it when the status-bar channel event arrives.
    tester.simulateStatusBarTap();
    await tester.pumpAndSettle();

    expect(position.pixels, 0);
  });

  testWidgets('app bar actions open to the remote when the caller focused a row first', (tester) async {
    final row = FocusNode();
    addTearDown(row.dispose);
    var pressed = 0;
    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          home: FocusedScrollScaffold(
            title: const Text('Games'),
            focusableAppBarActions: true,
            actions: [FocusableButton(autoScroll: false, onPressed: () => pressed++, child: const Text('Action'))],
            slivers: [
              SliverToBoxAdapter(
                child: FocusableButton(
                  focusNode: row,
                  onPressed: () {},
                  child: const SizedBox(width: double.infinity, height: 60, child: Text('Row')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // A tab shown from the sidebar focuses its own first control before the page assigns initial focus.
    InputModeTracker.reportNonPointerInput();
    WidgetsBinding.instance.addPostFrameCallback((_) => row.requestFocus());
    await tester.pumpAndSettle();
    expect(row.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(row.hasFocus, isFalse, reason: 'Up leaves the row for the app bar action');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(pressed, 1);
  });
}
