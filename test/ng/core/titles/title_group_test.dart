import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_version.dart';
import 'package:plezy/ng/core/media/ng_format.dart';
import 'package:plezy/ng/core/titles/library_roles.dart';
import 'package:plezy/ng/core/titles/title_group.dart';

import '../../../test_helpers/media_items.dart';

void main() {
  group('TitleGroup', () {
    test('resume stays on the longer cut in either order', () {
      final short = testMediaItem(id: 'short', durationMs: 5400000);
      final long = testMediaItem(id: 'long', durationMs: 7200000, viewOffsetMs: 6000000);
      final copies = [
        TitleCopy(item: short, role: NgLibraryRole.standard),
        TitleCopy(item: long, role: NgLibraryRole.uhd),
      ];
      for (final order in [copies, copies.reversed.toList()]) {
        final title = TitleGroup(order);
        expect(title.cardItem(shared: true), short);
        expect(title.watchItem(shared: false), short);
        expect(title.watchItem(shared: true), long);
        expect(title.watchItem(shared: true).hasActiveProgress, isTrue);
        expect(title.progress, closeTo(5 / 6, 0.001));
      }
    });
    test('orders copies 4K, 1080p, 3D, computes format, watched, resume, and watchItem', () {
      final copy1080 = testMediaItem(
        id: 'av-1080',
        serverId: 'srv-1',
        libraryId: '1',
        libraryTitle: 'Movies',
        title: 'Avatar',
        durationMs: 9720000,
        viewOffsetMs: 1000000,
        lastViewedAt: 100,
        viewCount: 0,
        mediaVersions: const [MediaVersion(id: 'v-1080', width: 1920, height: 1080)],
      );
      final copy4k = testMediaItem(
        id: 'av-4k',
        serverId: 'srv-1',
        libraryId: '2',
        libraryTitle: 'Movies4k',
        title: 'Avatar',
        durationMs: 9720000,
        viewOffsetMs: 4860000,
        lastViewedAt: 250,
        viewCount: 0,
        mediaVersions: const [MediaVersion(id: 'v-4k', width: 3840, height: 2160)],
      );
      final copy3d = testMediaItem(
        id: 'av-3d',
        serverId: 'srv-1',
        libraryId: '3',
        libraryTitle: 'Movies3D',
        title: 'Avatar',
        durationMs: 9720000,
        viewCount: 1,
        lastViewedAt: 200,
        mediaVersions: const [MediaVersion(id: 'v-3d', width: 1920, height: 1080)],
      );

      final group = TitleGroup([
        TitleCopy(item: copy3d, role: NgLibraryRole.stereo3d),
        TitleCopy(item: copy1080, role: NgLibraryRole.standard),
        TitleCopy(item: copy4k, role: NgLibraryRole.uhd),
      ]);

      expect(group.copies.map((c) => c.item.id).toList(), ['av-4k', 'av-1080', 'av-3d']);
      expect(group.display, copy1080);
      expect(group.key, copy1080.globalKey);

      expect(group.format.resolution, NgResolution.uhd);
      expect(group.format.any3D, isTrue);
      expect(group.format.copies, 3);

      expect(group.watched, isTrue);
      expect(group.resumeCopy?.item, copy4k);
      expect(group.lastPlayedCopy?.item, copy4k);
      expect(group.progress, closeTo(0.5, 0.0001));

      final sharedItem = group.watchItem(shared: true);
      expect(sharedItem.globalKey, copy4k.globalKey);
      expect(group.cardItem(shared: true).globalKey, copy1080.globalKey);
      expect(sharedItem.isWatched, isTrue);
      expect(sharedItem.viewOffsetMs, 4860000);
      expect(sharedItem.lastViewedAt, 250);

      final unsharedItem = group.watchItem(shared: false);
      expect(unsharedItem.globalKey, copy1080.globalKey);
      expect(unsharedItem.isWatched, isFalse);
      expect(unsharedItem.viewOffsetMs, 1000000);
      expect(unsharedItem.lastViewedAt, 100);

      expect(group.items, [copy4k, copy1080, copy3d]);
      expect(group.containsItem(copy4k), isTrue);
      expect(group.containsItem(testMediaItem(id: 'other', serverId: 'srv-1')), isFalse);
    });

    test('falls back to best copy when no standard copy exists and handles empty versions', () {
      final copy4k = testMediaItem(
        id: 'm-4k',
        serverId: 'srv-1',
        libraryId: '2',
        libraryTitle: 'Movies4k',
        title: 'Dune',
      );
      final group = TitleGroup.single(copy4k, role: NgLibraryRole.uhd);

      expect(group.display, copy4k);
      expect(group.format.resolution, isNull);
      expect(group.format.copies, 0);
      expect(group.format.any3D, isFalse);
      expect(group.watched, isFalse);
      expect(group.resumeCopy, isNull);
      expect(group.lastPlayedCopy, isNull);
      expect(group.progress, isNull);
    });
  });
}
