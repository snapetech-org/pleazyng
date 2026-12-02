from __future__ import annotations

import unittest

from scripts.localization.postprocess_apple_store_l10n import process_source


class AppleStoreLocalizationPostprocessorTests(unittest.TestCase):
    def test_gates_excluded_groups_and_connector_only_for_store_profile(self):
        source = """import 'strings.g.dart';

class _Translations$streaming$de extends Translations$streaming$en {
  @override String get realDebrid => 'Real-Debrid';
  @override String torrentHelp() => 'torrent text';
}

class Translations$connectorBrowser$de {
  String get stremio => 'Stremio add-on';
  String get plex => 'Plex library';
}

class _Translations$games$de {
  String get steam => 'Steam library';
}

extension on TranslationsDe {
  dynamic _flatMapFunction(String path) => switch (path) {
    'streaming.realDebrid' => 'Real-Debrid',
    'connectorBrowser.stremio' => 'Stremio add-on',
    'games.steam' => 'Steam library',
    'connectorBrowser.plex' => 'Plex library',
  };
}
"""
        processed, count = process_source(source, needs_profile_import=True)

        self.assertEqual(count, 7)
        self.assertIn("import 'package:plezy/utils/apple_store_profile.dart';", processed)
        self.assertIn("get realDebrid => appleStoreRestricted ? '' : ('Real-Debrid');", processed)
        self.assertIn("torrentHelp() => appleStoreRestricted ? '' : ('torrent text');", processed)
        self.assertIn("get steam => appleStoreRestricted ? '' : ('Steam library');", processed)
        self.assertIn("connectorBrowser.plex' => 'Plex library'", processed)
        self.assertIn("get plex => 'Plex library';", processed)
        self.assertIn("'streaming.realDebrid' => appleStoreRestricted ? '' : ('Real-Debrid'),", processed)
        self.assertIn("'connectorBrowser.stremio' => appleStoreRestricted ? '' : ('Stremio add-on'),", processed)
        self.assertIn("'games.steam' => appleStoreRestricted ? '' : ('Steam library'),", processed)

        second, second_count = process_source(processed, needs_profile_import=True)
        self.assertEqual(second, processed)
        self.assertEqual(second_count, 0)

    def test_english_part_does_not_receive_an_import(self):
        source = """part of 'strings.g.dart';
class Translations$streaming$en {
  String get title => 'Cloud streaming';
}
"""
        processed, _ = process_source(source, needs_profile_import=False)
        self.assertNotIn("apple_store_profile.dart", processed)
        self.assertIn("get title => appleStoreRestricted ? '' : ('Cloud streaming');", processed)


if __name__ == "__main__":
    unittest.main()
