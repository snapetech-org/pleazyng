import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/ng/tv/widgets/ng_text_fit.dart';

/// A caption cut short can be read whole while its card has focus: it slides once to its end and comes back.
void main() {
  const style = TextStyle(fontSize: 12, height: 1.3);
  const long = 'Star Wars: Episode V - The Empire Strikes Back';

  Widget host(String text, {required bool active, bool reduced = false, double scale = 1}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduced, textScaler: TextScaler.linear(scale)),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 120,
          child: NgSlideText(text, style: style, active: active),
        ),
      ),
    ),
  );

  double shift(WidgetTester tester) {
    final moved = find.descendant(of: find.byType(NgSlideText), matching: find.byType(Transform));
    if (moved.evaluate().isEmpty) return 0;
    return tester.widget<Transform>(moved).transform.getTranslation().x;
  }

  Duration travelTime() {
    final painter = TextPainter(
      text: const TextSpan(text: long, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final overflow = painter.width - 120;
    painter.dispose();
    return Duration(milliseconds: (overflow / NgSlideText.speed * 1000).round());
  }

  testWidgets('at rest the line ends in an ellipsis and nothing moves', (tester) async {
    await tester.pumpWidget(host(long, active: false));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.widget<Text>(find.text(long)).overflow, TextOverflow.ellipsis);
    expect(shift(tester), 0);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('with focus a long line waits, slides to its end, waits, and returns to the ellipsis', (tester) async {
    await tester.pumpWidget(host(long, active: false));
    await tester.pumpWidget(host(long, active: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(shift(tester), 0, reason: 'it holds before it moves');
    await tester.pump(NgSlideText.hold);
    final part = shift(tester);
    expect(part, lessThan(0));
    await tester.pump(const Duration(seconds: 1));
    expect(shift(tester), lessThan(part));
    await tester.pumpAndSettle();
    expect(shift(tester), 0);
    expect(tester.widget<Text>(find.text(long)).overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });

  testWidgets('losing focus puts the line back at once', (tester) async {
    await tester.pumpWidget(host(long, active: true));
    await tester.pump();
    await tester.pump(NgSlideText.hold + const Duration(milliseconds: 600));
    expect(shift(tester), lessThan(0));
    await tester.pumpWidget(host(long, active: false));
    await tester.pump();
    expect(shift(tester), 0);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('returns from the full text position with a reverse slide', (tester) async {
    await tester.pumpWidget(host(long, active: true));
    await tester.pump();
    await tester.pump(NgSlideText.hold + travelTime());
    final end = shift(tester);
    expect(end, lessThan(-1));

    await tester.pump(NgSlideText.hold + const Duration(milliseconds: 250));
    final returning = shift(tester);
    expect(returning, greaterThan(end));
    expect(returning, lessThan(0));

    await tester.pumpAndSettle();
    expect(shift(tester), 0);
  });

  testWidgets('a shorter title stops the old slide while the card stays focused', (tester) async {
    await tester.pumpWidget(host(long, active: true));
    await tester.pump();
    await tester.pump(NgSlideText.hold + const Duration(milliseconds: 700));
    expect(shift(tester), lessThan(0));

    await tester.pumpWidget(host('Alien', active: true));
    await tester.pump();
    expect(shift(tester), 0);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.widget<Text>(find.text('Alien')).overflow, TextOverflow.ellipsis);
  });

  testWidgets('text scaling while focused restarts the measurement from the ellipsis', (tester) async {
    await tester.pumpWidget(host(long, active: true));
    await tester.pump();
    await tester.pump(NgSlideText.hold + const Duration(milliseconds: 700));
    expect(shift(tester), lessThan(0));

    await tester.pumpWidget(host(long, active: true, scale: 1.5));
    await tester.pump();
    expect(shift(tester), 0);
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('a line that fits, or reduced motion, never slides', (tester) async {
    await tester.pumpWidget(host('Alien', active: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(shift(tester), 0);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(host(long, active: false, reduced: true));
    await tester.pumpWidget(host(long, active: true, reduced: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(shift(tester), 0);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
