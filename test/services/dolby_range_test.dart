import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/media/dolby_vision_compatibility.dart';
import 'package:plezy/media/media_display_criteria.dart';
import 'package:plezy/services/jellyfin_display_metadata.dart';
import 'package:plezy/services/plex_display_metadata.dart';

void main() {
  for (final plex in [true, false]) {
    final server = plex ? 'Plex' : 'MediaBrowser';
    MediaDisplayCriteria source(String range, {String? type, int? id, int? profile = 8, String? codec}) {
      return plex
          ? plexDisplayCriteriaFromStream(null, {
              'DOVIProfile': profile,
              'videoRangeType': type,
              'videoRange': range,
              'DOVIBLCompatID': id,
              'codecTag': codec,
            })!
          : jellyfinDisplayCriteriaFromStream({}, {
              'DvProfile': profile,
              'VideoRangeType': type,
              'VideoRange': range,
              'DvBlSignalCompatibilityId': id,
              'CodecTagString': codec,
            })!;
    }

    test('$server preserves an explicit Profile 8 base in either range field', () {
      for (final (label, id, base) in [
        ('DoViWithHDR10', 1, DolbyVisionBaseLayer.hdr10),
        ('DoViWithHDR10Plus', 1, DolbyVisionBaseLayer.hdr10),
        ('DoViWithSDR', 2, DolbyVisionBaseLayer.sdr),
        (' DoViWithHLG ', 4, DolbyVisionBaseLayer.hlg),
      ]) {
        for (final picture in [source(label, type: 'Unknown'), source('HDR', type: label)]) {
          expect(picture.doviCompatibilityId, id);
          expect(compatibleDolbyVisionBaseLayer(picture), base);
          expect(
            shouldRequestCompatibleDolbyVisionRendition(
              requested: true,
              source: picture,
              allowCompatibleBaseLayer: true,
            ),
            false,
          );
        }
      }
    });

    test('$server preserves configuration precedence and avoids unsafe base inference', () {
      expect(source('DoViWithHLG', id: 2).doviCompatibilityId, 2);
      expect(source('DoViWithHLG', codec: 'dvhe.08.06/db1p').doviCompatibilityId, 1);
      expect(source('DoViWithHLG', profile: null).doviCompatibilityId, isNull);
      expect(source('DoViWithHLG', profile: 5).doviCompatibilityId, isNull);
      expect(source('DoViWithHLG', type: 'DoViWithHDR10').doviCompatibilityId, isNull);
      expect(source('DoViWithHLG', type: 'DoViInvalid').doviCompatibilityId, isNull);
      expect(source('DoViWithELHDR10Plus').doviCompatibilityId, isNull);
      expect(source('DoViWithSDR', type: 'HLG').doviCompatibilityId, isNull);
      expect(source('HDR10').doviCompatibilityId, isNull);
    });
  }
}
