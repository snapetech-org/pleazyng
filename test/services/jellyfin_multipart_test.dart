import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/jellyfin_multipart.dart';

void main() {
  int resume(List<int?> offsets, {Set<int> played = const {}}) {
    Map<String, dynamic> file(int index) => {
      'Id': 'part$index',
      'MediaSources': [
        {'Id': 'part$index', 'RunTimeTicks': 100000000},
      ],
      'UserData': {'Played': played.contains(index), 'PlaybackPositionTicks': offsets[index]},
    };
    return JellyfinMultipart.fromItem({
      ...file(0),
      'PartCount': offsets.length,
      jellyfinAdditionalPartDetails: [for (var i = 1; i < offsets.length; i++) file(i)],
    }, 0)!.resumeMs;
  }

  test('completed parts do not mask a later checkpoint', () {
    expect(resume([100000000, 23450000]), 12345);
    expect(resume([null, 100000000, 12340000], played: {0}), 21234);
    expect(resume([100000000, null]), 10000);
  });

  test('completed replay starts at zero and a rewatch retains progress', () {
    expect(resume([null, 100000000], played: {0, 1}), 0);
    expect(resume([100000000, 100000000]), 0);
    expect(resume([23450000, null], played: {0, 1}), 2345);
  });

  test('invalid offsets and isolated end markers never skip an unplayed part', () {
    expect(resume([200000000, null]), 0);
    expect(resume([-10000, 100000000, null]), 0);
    expect(resume([null, 200000000], played: {0}), 10000);
  });
}
