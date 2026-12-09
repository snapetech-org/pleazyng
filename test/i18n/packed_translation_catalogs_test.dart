import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/i18n/strings_fr.g.dart';
import 'package:plezy/i18n/strings_fr_CA.g.dart';

void main() {
  test('direct regional constructors keep synchronous parent fallback', () {
    final french = TranslationsFr();
    final canadian = TranslationsFrCa();
    expect(french.mediaConveniences.readNext, 'Lire le suivant');
    expect(canadian.mediaConveniences.readNext, french.mediaConveniences.readNext);
    expect(canadian.common.cancel, 'Annuler');
    expect(canadian.auth.quickConnect, 'Connexion rapide');
    expect(
      canadian.common.episodeNumberTitle(number: 2, title: r'${title} [0] 日本語'),
      french.common.episodeNumberTitle(number: 2, title: r'${title} [0] 日本語'),
    );
  });

  test('copy metadata does not change the generated class language', () {
    final french = TranslationsFr();
    final copied = french.$copyWith(
      meta: TranslationMetadata<AppLocale, Translations>(
        locale: AppLocale.de,
        overrides: {},
        cardinalResolver: null,
        ordinalResolver: null,
      ),
    );
    expect(copied.$meta.locale, AppLocale.de);
    expect(copied.mediaConveniences.readNext, 'Lire le suivant');
    expect(copied.mediaConveniences.rotationHelp, french.mediaConveniences.rotationHelp);
    expect(identical(copied.mediaConveniences.rotationHelp, french.mediaConveniences.rotationHelp), isTrue);
    expect(
      copied.common.episodeNumberTitle(number: 2, title: '日本語'),
      french.common.episodeNumberTitle(number: 2, title: '日本語'),
    );
  });

  test('async and synchronous builders retain the same typed values', () async {
    for (final locale in AppLocale.values) {
      final loaded = await locale.build();
      final sync = locale.buildSync();
      expect(sync.common.cancel, loaded.common.cancel, reason: locale.languageTag);
      expect(sync.mediaConveniences.rotationHelp, loaded.mediaConveniences.rotationHelp, reason: locale.languageTag);
      expect(
        sync.common.episodeNumberTitle(number: 2, title: '日本語'),
        loaded.common.episodeNumberTitle(number: 2, title: '日本語'),
        reason: locale.languageTag,
      );
    }
  });
}
