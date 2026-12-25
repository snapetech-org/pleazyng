import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/subtitle_retimer.dart';
import 'package:plezy/widgets/video_controls/sheets/subtitle_ai_sheet.dart';

void main() {
  test('searches a large transcript once and bounds playhead updates by binary search', () {
    var scannedCues = 0;
    final filter = CapturedTranscriptCueFilter(onCueScanned: () => scannedCues++);
    final cues = List<SubtitleCue>.unmodifiable(
      List<SubtitleCue>.generate(
        50000,
        (index) => SubtitleCue(
          id: 'cue-$index',
          index: index + 1,
          startMs: index * 1000,
          endMs: index * 1000 + 900,
          text: index % 100 == 0 ? '<i>Needle ${index + 1}</i>' : 'Other dialogue ${index + 1}',
        ),
      ),
    );

    final matchingIndexes = filter.matchingSourceIndices(cues, '  NEEDLE  ');
    expect(matchingIndexes, hasLength(500));
    expect(matchingIndexes.take(3), [0, 100, 200]);
    expect(matchingIndexes.last, 49900);
    expect(scannedCues, cues.length);

    for (final visibleCount in [0, 1, 99, 100, 101, 9999, 25000, 50000]) {
      expect(filter.visibleMatchCount(visibleCount), (visibleCount + 99) ~/ 100);
      expect(filter.matchingSourceIndices(cues, 'needle'), same(matchingIndexes));
      expect(scannedCues, cues.length, reason: 'playhead updates reuse the cached search');
    }

    expect(filter.matchingSourceIndices(cues, 'other dialogue'), hasLength(49500));
    expect(scannedCues, cues.length * 2, reason: 'a changed query performs one fresh full search');
  });

  test('an empty query does not scan or build a filtered cue prefix', () {
    var scannedCues = 0;
    final filter = CapturedTranscriptCueFilter(onCueScanned: () => scannedCues++);
    final cues = List<SubtitleCue>.generate(
      1000,
      (index) =>
          SubtitleCue(id: 'cue-$index', index: index + 1, startMs: index, endMs: index + 1, text: 'Dialogue $index'),
    );

    expect(filter.matchingSourceIndices(cues, '  '), isEmpty);
    expect(scannedCues, 0);
  });
}
