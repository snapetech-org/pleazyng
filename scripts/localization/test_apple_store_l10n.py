from pathlib import Path
import tempfile
import unittest

from scripts.localization.apple_store_l10n import restrict_store_localizations, restore_store_localizations


class AppleStoreLocalizationTests(unittest.TestCase):
    def test_typed_catalogs_keep_all_locale_bytes_and_require_store_gates(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            header = b"import 'package:plezy/utils/apple_store_profile.dart';\n"
            typed = (
                "part of 'strings.g.dart';\n"
                "class Translations$games$en {\n"
                "  String get title => appleStoreRestricted ? '' : ('Games');\n"
                "}\n"
            ).encode()
            (directory / 'strings.g.dart').write_bytes(header)
            (directory / 'strings_en.g.dart').write_bytes(typed)
            self.assertEqual(restrict_store_localizations(directory), {})
            self.assertEqual((directory / 'strings_en.g.dart').read_bytes(), typed)
            (directory / 'strings_en.g.dart').write_bytes(
                typed.replace(b"appleStoreRestricted ? '' : ('Games')", b"'Games'"))
            with self.assertRaisesRegex(ValueError, 'localization output is stale'):
                restrict_store_localizations(directory)

    def test_prunes_only_excluded_dynamic_translation_paths_and_restores_exact_bytes(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            canonical = (
                "dynamic _flatMapFunction(String path) {\n"
                "  return switch (path) {\n"
                "    'streaming.realDebrid' => 'Real-Debrid',\n"
                "    'streaming.availableCopiesCount' => 'Available copies',\n"
                "    'games.steam' => 'Steam library',\n"
                "    'romm.play' => 'Play',\n"
                "    'connectorBrowser.stremio' => 'Stremio add-on',\n"
                "    'connectorBrowser.plex' => 'Plex',\n"
                "  };\n"
                "}\n"
            ).encode()
            (directory / "strings.g.dart").write_bytes(canonical)
            (directory / "strings_en.g.dart").write_bytes(b"part of 'strings.g.dart';\n" + canonical)
            originals = restrict_store_localizations(directory)
            reduced = (directory / "strings.g.dart").read_bytes()
            self.assertNotIn(b"streaming.realDebrid", reduced)
            self.assertNotIn(b"games.steam", reduced)
            self.assertNotIn(b"romm.play", reduced)
            self.assertNotIn(b"connectorBrowser.stremio", reduced)
            self.assertIn(b"streaming.availableCopiesCount", reduced)
            self.assertIn(b"connectorBrowser.plex", reduced)
            restore_store_localizations(originals)
            self.assertEqual((directory / "strings.g.dart").read_bytes(), canonical)


if __name__ == "__main__":
    unittest.main()
