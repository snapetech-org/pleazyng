import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/screens/sources/podcasts_screen.dart';
import 'package:plezy/sources/publication_library.dart';

void main() {
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  test('podcast publication filters use a generic all label', () {
    expect(podcastPublicationStatusLabel(PublicationStatus.all), t.libraries.all);
  });

  test('podcast empty state distinguishes no matches from an unconfigured library', () {
    expect(podcastEmptyStateMessage(hasQuery: false), t.podcasts.empty);
    expect(podcastEmptyStateMessage(hasQuery: true), t.podcasts.noResults);
  });
}
