import unittest

from generate_romm_translations import render


class GenerateRommTranslationsTests(unittest.TestCase):
    generated = """class Translations$romm$en {
  String get title => 'RomM';
  String get play => 'Play';
}
"""

    def test_lookup_is_bounded_to_plain_getters_with_an_unknown_id_fallback(self):
        result = render({'title': 'RomM', 'play': 'Play'}, self.generated)
        self.assertIn("'play' => translations.play,", result)
        self.assertIn("'title' => translations.title,", result)
        self.assertIn('_ => null,', result)
        self.assertNotIn('Map<String', result)
        self.assertEqual(result, render({'play': 'Play', 'title': 'RomM'}, self.generated))

    def test_new_parameter_plural_context_or_link_cannot_silently_lose_semantics(self):
        for value in ['$name', {'one': 'One', 'other': 'Many'}, '@:common.play']:
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, 'plain-string getter'):
                render({'title': 'RomM', 'play': value}, self.generated)

    def test_reserved_message_id_uses_the_verified_slang_getter(self):
        generated = self.generated.replace("  String get play => 'Play';", "  String get kContinue => 'Continue';")
        result = render({'title': 'RomM', 'continue': 'Continue'}, generated)
        self.assertIn("'continue' => translations.kContinue,", result)
        self.assertIn("'kContinue' => translations.kContinue,", result)

    def test_missing_or_renamed_generated_getter_requires_canonical_regeneration(self):
        with self.assertRaisesRegex(ValueError, 'typed getters do not match'):
            render({'title': 'RomM', 'play': 'Play', 'save': 'Save'}, self.generated)
        with self.assertRaisesRegex(ValueError, 'plain-string getter'):
            render({'bad-key': 'Message'}, self.generated)


if __name__ == '__main__':
    unittest.main()
