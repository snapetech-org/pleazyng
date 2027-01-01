import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/screens/video_player_screen.dart';

/// Pins the precedence contract of [resolveOpenResumePosition] (#2303):
/// explicit request > shuffle-starts-from-beginning > offline progress >
/// server view offset.
void main() {
  group('resolveOpenResumePosition', () {
    test('explicit request wins over every other source', () {
      expect(
        resolveOpenResumePosition(
          requested: const Duration(minutes: 7),
          shuffleFromBeginning: true,
          offlineOffsetMs: 60_000,
          viewOffsetMs: 120_000,
        ),
        const Duration(minutes: 7),
      );
    });

    test('shuffle override returns zero even with stored offsets', () {
      expect(
        resolveOpenResumePosition(shuffleFromBeginning: true, offlineOffsetMs: 60_000, viewOffsetMs: 120_000),
        Duration.zero,
      );
    });

    test('offline progress beats the server view offset', () {
      expect(resolveOpenResumePosition(offlineOffsetMs: 60_000, viewOffsetMs: 120_000), const Duration(minutes: 1));
    });

    test('falls back to the server view offset', () {
      expect(resolveOpenResumePosition(viewOffsetMs: 120_000), const Duration(minutes: 2));
    });

    test('completed local progress supersedes an older server checkpoint', () {
      expect(resolveOpenResumePosition(offlineOffsetMs: 60000, viewOffsetMs: 12000, durationMs: 60000), Duration.zero);
    });

    test('automatic seeks cannot start before zero or at or past the end', () {
      for (final offset in [-1, 0, 60000, 60001]) {
        expect(resolveOpenResumePosition(viewOffsetMs: offset, durationMs: 60000), Duration.zero);
      }
      expect(resolveOpenResumePosition(viewOffsetMs: 59999, durationMs: 60000), const Duration(milliseconds: 59999));
    });

    test('unknown length and explicit recovery requests preserve the checkpoint', () {
      const seek = Duration(minutes: 1);
      expect(resolveOpenResumePosition(viewOffsetMs: 60000, durationMs: 0), seek);
      expect(resolveOpenResumePosition(requested: seek, durationMs: 59000), seek);
    });

    test('an explicit offline reset wins over stale server progress', () {
      expect(resolveOpenResumePosition(offlineOffsetMs: 0, viewOffsetMs: 60000), Duration.zero);
    });

    test('returns null when nothing is known', () {
      expect(resolveOpenResumePosition(), isNull);
    });
  });
}
