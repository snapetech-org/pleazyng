import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/media_part.dart';
import 'package:plezy/media/media_stream.dart';
import 'package:plezy/media/media_version.dart';
import 'package:plezy/ng/core/media/ng_format.dart';
import 'package:plezy/ng/core/detail/ng_versions.dart';

import '../../../test_helpers/media_items.dart';

void main() {
  test('picture labels preserve explicit source information', () {
    String? label({String? range, String? transfer, bool dv = false, bool hdr = true}) {
      final version = MediaVersion(
        id: 'v',
        parts: [
          MediaPart(
            id: 'p',
            streams: [
              MediaStream(
                id: 's',
                kind: MediaStreamKind.video,
                hdr: hdr,
                dolbyVision: dv,
                hdrType: MediaHdrType.fromTags(range, transfer),
              ),
            ],
          ),
        ],
      );
      return ngRangeWord(NgCopyFormat.of(version), version);
    }

    expect(label(), 'HDR');
    expect(label(transfer: 'arib-std-b67'), 'HLG');
    expect(label(range: 'HLG'), 'HLG');
    expect(label(transfer: 'smpte2084'), 'PQ');
    expect(label(range: 'HDR10', transfer: 'smpte2084'), 'HDR10');
    expect(label(range: 'HDR10Plus'), 'HDR10+');
    expect(label(range: 'HDR10', dv: true), 'Dolby Vision');
    expect(label(hdr: false), 'SDR');
    expect(ngRangeWord(const NgCopyFormat(), const MediaVersion(id: 'none')), isNull);
  });

  group('ngResolutionOf', () {
    test('classifies standard, scope, named 4k, and unknown dimensions', () {
      expect(ngResolutionOf(const MediaVersion(id: 'v1', width: 3840, height: 2160)), NgResolution.uhd);
      expect(ngResolutionOf(const MediaVersion(id: 'v2', width: 3840, height: 1600)), NgResolution.uhd);
      expect(ngResolutionOf(const MediaVersion(id: 'v3', width: 1920, height: 1080)), NgResolution.fullHd);
      expect(ngResolutionOf(const MediaVersion(id: 'v4', width: 1920, height: 800)), NgResolution.fullHd);
      expect(ngResolutionOf(const MediaVersion(id: 'v5', width: 1280, height: 720)), NgResolution.hd);
      expect(ngResolutionOf(const MediaVersion(id: 'v6', width: 720, height: 480)), NgResolution.sd);
      expect(ngResolutionOf(const MediaVersion(id: 'v7', videoResolution: '4k')), NgResolution.uhd);
      expect(ngResolutionOf(const MediaVersion(id: 'v8')), isNull);
    });
  });

  group('ngIs3D', () {
    test('detects stereo markers in filenames and library titles without false positives', () {
      const hsbs = MediaVersion(
        id: 'v-hsbs',
        parts: [MediaPart(id: 'p1', file: '/movies/Movie (2010) 3D HSBS.mkv')],
      );
      const halfSbs = MediaVersion(
        id: 'v-half-sbs',
        parts: [MediaPart(id: 'p2', file: '/movies/Avatar.Half-SBS.mkv')],
      );
      const plain1080p = MediaVersion(
        id: 'v-plain',
        parts: [MediaPart(id: 'p3', file: '/movies/Inception (2010) 1080p.mkv')],
      );
      const threeDays = MediaVersion(
        id: 'v-3days',
        parts: [MediaPart(id: 'p4', file: '/movies/The.3Days.mkv')],
      );

      expect(ngIs3D(hsbs), isTrue);
      expect(ngIs3D(halfSbs), isTrue);
      expect(ngIs3D(plain1080p, libraryTitle: 'Movies3D'), isTrue);
      expect(ngIs3D(plain1080p), isFalse);
      expect(ngIs3D(threeDays), isFalse);
    });
  });

  group('NgCopyFormat.of', () {
    test('extracts Dolby Vision, HDR, Atmos, and DTS:X from streams', () {
      const dvAtmosVersion = MediaVersion(
        id: 'v-dv',
        width: 3840,
        height: 2160,
        parts: [
          MediaPart(
            id: 'p1',
            streams: [
              MediaStream(id: 's1', kind: MediaStreamKind.video, dolbyVision: true, hdr: true),
              MediaStream(id: 's2', kind: MediaStreamKind.audio, displayTitle: 'English (TrueHD 7.1 Atmos)'),
            ],
          ),
        ],
      );
      final dvFormat = NgCopyFormat.of(dvAtmosVersion);
      expect(dvFormat.resolution, NgResolution.uhd);
      expect(dvFormat.dynamicRange, NgDynamicRange.dolbyVision);
      expect(dvFormat.atmos, isTrue);
      expect(dvFormat.dtsX, isFalse);

      const hdrDtsXVersion = MediaVersion(
        id: 'v-hdr',
        width: 1920,
        height: 1080,
        parts: [
          MediaPart(
            id: 'p2',
            streams: [
              MediaStream(id: 's3', kind: MediaStreamKind.video, hdr: true),
              MediaStream(id: 's4', kind: MediaStreamKind.audio, title: 'English DTS:X 7.1'),
            ],
          ),
        ],
      );
      final hdrFormat = NgCopyFormat.of(hdrDtsXVersion);
      expect(hdrFormat.resolution, NgResolution.fullHd);
      expect(hdrFormat.dynamicRange, NgDynamicRange.hdr);
      expect(hdrFormat.atmos, isFalse);
      expect(hdrFormat.dtsX, isTrue);
    });
  });

  group('NgTitleFormat.of', () {
    test('combines 4K and 1080p 3D copies, falls back to 3D-only copy, and handles missing versions', () {
      final mixedItem = testMediaItem(
        id: 'mixed',
        mediaVersions: const [
          MediaVersion(id: 'v-4k', width: 3840, height: 2160),
          MediaVersion(
            id: 'v-3d',
            width: 1920,
            height: 1080,
            parts: [MediaPart(id: 'p1', file: '/movies/Feature.1080p.3D.HSBS.mkv')],
          ),
        ],
      );
      final mixedFormat = NgTitleFormat.of(mixedItem);
      expect(mixedFormat.resolution, NgResolution.uhd);
      expect(mixedFormat.any3D, isTrue);
      expect(mixedFormat.copies, 2);

      final only3DItem = testMediaItem(
        id: 'only-3d',
        mediaVersions: const [
          MediaVersion(
            id: 'v-3d-only',
            width: 1920,
            height: 1080,
            parts: [MediaPart(id: 'p2', file: '/movies/Avatar.Half-SBS.mkv')],
          ),
        ],
      );
      final only3DFormat = NgTitleFormat.of(only3DItem);
      expect(only3DFormat.resolution, NgResolution.fullHd);
      expect(only3DFormat.any3D, isTrue);
      expect(only3DFormat.copies, 1);

      final emptyItem = testMediaItem(id: 'no-versions');
      final emptyFormat = NgTitleFormat.of(emptyItem);
      expect(emptyFormat.resolution, isNull);
      expect(emptyFormat.any3D, isFalse);
      expect(emptyFormat.copies, 0);
      expect(emptyFormat.best, isNull);
    });
  });

  group('ngResolutionWord', () {
    test('maps every NgResolution value to its display token', () {
      expect(ngResolutionWord(NgResolution.uhd), '4K');
      expect(ngResolutionWord(NgResolution.fullHd), '1080p');
      expect(ngResolutionWord(NgResolution.hd), '720p');
      expect(ngResolutionWord(NgResolution.sd), 'SD');
    });
  });
}
