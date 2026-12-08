import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/models/parental_rating.dart';

void main() {
  group('parentalRatingRank', () {
    test('maps common movie and TV ratings', () {
      expect(parentalRatingRank('G'), 0);
      expect(parentalRatingRank('TV-Y7'), 7);
      expect(parentalRatingRank('PG'), 7);
      expect(parentalRatingRank('PG-13'), 13);
      expect(parentalRatingRank('TV-14'), 13);
      expect(parentalRatingRank('R'), 16);
      expect(parentalRatingRank('TV-MA'), 18);
      expect(parentalRatingRank('NC-17'), 18);
      expect(parentalRatingRank('FSK 16'), 16);
      expect(parentalRatingRank('MA 15+'), 16);
      expect(parentalRatingRank('18+'), 18);
      expect(parentalRatingRank('Rated R'), 16);
      expect(parentalRatingRank('TV-14 (US)'), 13);
      expect(parentalRatingRank('PG-13 (US)'), 13);
      expect(parentalRatingRank('TV-MA (US)'), 18);
      expect(parentalRatingRank('R18+'), 18);
    });

    test('treats missing and unrated values as unrated', () {
      for (final rating in [null, '', 'NR', 'Not Rated', 'Unrated', 'Unknown']) {
        expect(parentalRatingRank(rating), isNull, reason: '$rating');
      }
    });

    test('uses numeric fallbacks and unknown tokens', () {
      expect(parentalRatingRank('16'), 16);
      expect(parentalRatingRank('Rated 12'), 12);
      expect(parentalRatingRank('Mature audiences'), 18);
      expect(parentalRatingRank('Some made-up label'), isNull);
    });
  });

  group('parentalRatingAllowed', () {
    test('allows ratings at or below the limit', () {
      expect(parentalRatingAllowed(rating: 'PG', limit: ParentalRatingLimit.age13, blockUnrated: true), isTrue);
      expect(parentalRatingAllowed(rating: 'R', limit: ParentalRatingLimit.age13, blockUnrated: true), isFalse);
      expect(parentalRatingAllowed(rating: 'R', limit: ParentalRatingLimit.age16, blockUnrated: true), isTrue);
      expect(parentalRatingAllowed(rating: 'TV-MA', limit: ParentalRatingLimit.age18, blockUnrated: true), isTrue);
    });

    test('applies the unrated policy', () {
      expect(parentalRatingAllowed(rating: null, limit: ParentalRatingLimit.age18, blockUnrated: true), isFalse);
      expect(parentalRatingAllowed(rating: null, limit: ParentalRatingLimit.age18, blockUnrated: false), isTrue);
    });
  });
}
