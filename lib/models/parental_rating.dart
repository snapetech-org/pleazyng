enum ParentalRatingLimit {
  allAges(0),
  age7(7),
  age13(13),
  age16(16),
  age18(18);

  const ParentalRatingLimit(this.maxAge);

  final int maxAge;
}

const _unratedTokens = {'nr', 'unrated', 'notrated', 'none', 'unknown', 'notapplicable', 'na', 'notavailable'};

const _knownRatings = <String, int>{
  'tvy': 0,
  'tvy7': 7,
  'tvg': 0,
  'tvpg': 7,
  'tv14': 13,
  'tvma': 18,
  'g': 0,
  'u': 0,
  'all': 0,
  'allages': 0,
  'general': 0,
  'kids': 0,
  'e': 0,
  'ec': 0,
  'pg': 7,
  'pg13': 13,
  '12': 12,
  '12a': 12,
  '13': 13,
  '14': 14,
  '15': 15,
  'm': 15,
  'ma15': 16,
  'r': 16,
  '16': 16,
  'fsk12': 12,
  'fsk16': 16,
  'fsk18': 18,
  'vm14': 14,
  'vm16': 16,
  'vm18': 18,
  '18': 18,
  'nc17': 18,
  'x': 18,
  'r18': 18,
  'ao': 18,
  'adult': 18,
  'mature': 18,
};

int? parentalRatingRank(String? rating) {
  if (rating == null) return null;
  final compact = rating.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
  if (compact.isEmpty || _unratedTokens.contains(compact)) return null;
  final known = _knownRatings[compact];
  if (known != null) return known;
  if (compact.startsWith('rated') && compact.length > 5) {
    return parentalRatingRank(compact.substring(5));
  }
  final prefix = _knownRatings.keys
      .where((candidate) => candidate.length > 1 && compact.startsWith(candidate))
      .fold<String?>(null, (best, candidate) => best == null || candidate.length > best.length ? candidate : best);
  if (prefix != null) return _knownRatings[prefix];
  final numeric = RegExp(r'\d{1,2}').firstMatch(compact);
  if (numeric != null) {
    final value = int.parse(numeric.group(0)!);
    if (value <= 18) return value;
  }
  if (compact.contains('mature') || compact.contains('adult') || compact.contains('explicit')) return 18;
  if (compact.contains('teen')) return 13;
  if (compact.contains('child') || compact.contains('kid')) return 0;
  return null;
}

bool parentalRatingAllowed({required String? rating, required ParentalRatingLimit limit, required bool blockUnrated}) {
  final rank = parentalRatingRank(rating);
  if (rank == null) return !blockUnrated;
  return rank <= limit.maxAge;
}
