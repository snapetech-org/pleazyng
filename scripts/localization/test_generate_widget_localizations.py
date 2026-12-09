"""Guard the SDK boundary and preserve nested regional factory dispatch."""

import hashlib
from pathlib import Path
import tempfile
import unittest

from generate_widget_localizations import ROOT, app_languages, narrow_factory, verified_sources


FACTORY = '''GlobalMaterialLocalizations? getMaterialTranslation(Locale locale) {
  switch (locale.languageCode) {
    case 'en': {
      switch (locale.countryCode) {
        case 'US':
          return MaterialLocalizationEnUs();
      }
      return MaterialLocalizationEn();
    }
    case 'fr':
      return MaterialLocalizationFr();
    case 'zh': {
      switch (locale.scriptCode) {
        case 'Hant':
          return MaterialLocalizationZhHant();
      }
      return MaterialLocalizationZh();
    }
  }
  assert(false, 'unsupported locale');
  return null;
}
'''


class WidgetLocalizationGenerationTest(unittest.TestCase):
    def test_retains_complete_regional_and_script_cases(self):
        result = narrow_factory(FACTORY, 'material', ['en', 'zh'])
        expected = FACTORY.replace("    case 'fr':\n      return MaterialLocalizationFr();\n", '')
        expected = expected.replace('getMaterialTranslation(', '_getAppMaterialTranslation(')
        self.assertEqual(result, expected)

    def test_rejects_app_language_without_sdk_translation(self):
        with self.assertRaisesRegex(ValueError, 'no material translations'):
            narrow_factory(FACTORY, 'material', ['xx'])

    def test_rejects_duplicate_top_level_case(self):
        with self.assertRaisesRegex(ValueError, 'Duplicate top-level'):
            narrow_factory(FACTORY.replace("case 'fr'", "case 'en'"), 'material', ['en'])

    def test_rejects_unknown_factory_structure(self):
        with self.assertRaisesRegex(ValueError, 'factory fallback'):
            narrow_factory(FACTORY.replace('assert(false,', 'throw Error('), 'material', ['en'])

    def test_sdk_source_drift_fails_before_generation(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / 'source.dart').write_text('original SDK source')
            lock = {'schema': 1, 'files': {'source.dart': hashlib.sha256(b'original SDK source').hexdigest()}}
            self.assertEqual(verified_sources(root, lock)['source.dart'], 'original SDK source')
            (root / 'source.dart').write_text('changed SDK source')
            with self.assertRaisesRegex(ValueError, 'Flutter source drift'):
                verified_sources(root, lock)

    def test_generated_language_registry_tracks_all_app_catalogs(self):
        source = (ROOT / 'lib/i18n/widget_localizations.g.dart').read_text()
        declaration = next(line for line in source.splitlines()
                           if line.startswith('const appWidgetLocalizationLanguages ='))
        for language in app_languages(ROOT):
            self.assertIn(repr(language), declaration)
        self.assertNotIn('getMaterialTranslation(', source)
        self.assertNotIn('getCupertinoTranslation(', source)


if __name__ == '__main__':
    unittest.main()
