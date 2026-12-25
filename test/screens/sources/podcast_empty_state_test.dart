import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/sources/podcasts_screen.dart';

void main() {
  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));

  test('podcast empty state distinguishes no matches from an empty library', () {
    expect(podcastEmptyStateMessage(hasQuery: false), t.podcasts.empty);
    expect(podcastEmptyStateMessage(hasQuery: true), t.podcasts.noResults);
  });
}
