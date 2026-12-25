import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/subtitle_staging_path.dart';

void main() {
  test('same basenames get unique per-item staged names', () {
    final first = stagedSubtitleFileName(1234, 0, '/source/English.srt');
    final second = stagedSubtitleFileName(1234, 1, '/source/English.srt');

    expect(first, isNot(second));
    expect(first, endsWith('.srt'));
    expect(second, endsWith('.srt'));
  });

  test('bounds long basenames while preserving compound archive extensions', () {
    final staged = stagedSubtitleFileName(1234, 15, '/source/${'a' * 300}.tar.gz');

    expect(staged.length, lessThanOrEqualTo(255));
    expect(staged, endsWith('.tar.gz'));
  });
}
