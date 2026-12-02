import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/i18n/strings.g.dart';
import 'package:plezy/utils/apple_store_profile.dart';

void main() {
  test('excluded labels are absent only in the Apple Store profile', () {
    final translations = TranslationsEn();

    expect(translations.streaming.title, appleStoreRestricted ? '' : 'Cloud & add-on streaming');
    expect(translations.streaming.realDebrid, appleStoreRestricted ? '' : 'Real-Debrid');
    expect(
      translations.connectorBrowser.stremio,
      appleStoreRestricted ? '' : 'Browse catalogs and use supported streams from Stremio-compatible add-ons.',
    );
    expect(translations.games.title, appleStoreRestricted ? '' : 'Games');
    expect(translations.romm.title, appleStoreRestricted ? '' : 'RomM');
    expect(
      translations.connectorBrowser.plex,
      'Browse and play your Plex libraries. Use your account or connect directly to a server.',
    );
  });
}
