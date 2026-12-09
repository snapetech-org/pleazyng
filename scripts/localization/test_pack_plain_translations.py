from __future__ import annotations

import unittest

from scripts.localization.pack_plain_translations import interpolation_template, literal_value, transform, verify_processed


def catalog(locale: str, entries: str, parent: str = 'Translations') -> str:
    root = 'Translations' if locale == 'en' else 'Translations' + locale.title().replace('_', '')
    header = "part of 'strings.g.dart';\n" if locale == 'en' else "import 'strings.g.dart';\n"
    inheritance = 'with BaseTranslations' if locale == 'en' else 'extends ' + parent
    return (header + f'// Path: <root>\nclass {root} {inheritance} {{\n'
            + f'\tlate final {root} _root = this; // ignore: unused_field\n'
            + f'\t{root} $copyWith({{Object? meta}}) => {root}();\n'
            + '}\n\n// Path: sample\n'
            + f'class Translations$sample${locale} {{\n'
            + f'\tfinal {root} _root; // ignore: unused_field\n'
            + entries + '}\n')


class PlainTranslationPackingTests(unittest.TestCase):
    def sources(self):
        return {
            'strings.g.dart': "library translations;\n",
            'strings_en.g.dart': catalog('en',
                "\tString get hello => 'Hello';\n"
                "\tString get escaped => 'Price: \\$5, it\\'s here\\n';\n"
                "\tString get variant => 'Generic';\n"
                "\tString get gated => appleStoreRestricted ? '' : ('Feature');\n"
                "\tString get linked => '${_root.sample.hello}!';\n"
                "\tString count({required num n}) => resolver(n, one: 'one', other: '$n');\n"),
            'strings_fr.g.dart': catalog('fr',
                "\t@override String get hello => 'Bonjour';\n"
                "\t@override String get escaped => 'Prix : \\$5\\n';\n"
                "\t@override String get variant => '${_root.sample.hello}';\n"
                "\t@override String get gated => appleStoreRestricted ? '' : ('Fonction');\n"
                "\t@override String count({required num n}) => resolver(n, one: 'un', other: '$n');\n"),
            'strings_fr_CA.g.dart': catalog('fr_ca', "\t@override String get hello => 'Allô';\n", 'TranslationsFr'),
        }

    def test_literal_decoder_preserves_escapes_and_unicode(self):
        self.assertEqual(literal_value(r"'Price: \$5, it\'s here\n'"), "Price: $5, it's here\n")
        self.assertEqual(literal_value(r"'\x41\u00e9\u{1f642}\ud83d\ude42'"), 'Aé🙂🙂')
        self.assertEqual(literal_value("''"), '')
        self.assertEqual(literal_value(r"'C:\\files\\'"), 'C:\\files\\')
        for expression in ("'$name'", "'${value}'", r"'\\$name'", "appleStoreRestricted ? '' : ('Text')", "'a' + 'b'"):
            with self.subTest(expression=expression):
                self.assertIsNone(literal_value(expression))

    def test_unknown_literal_syntax_fails_closed(self):
        for expression in (r"'\q'", r"'\u{}'", r"'\u{110000}'", r"'\ud800'"):
            with self.subTest(expression=expression), self.assertRaises((ValueError, UnicodeError)):
                literal_value(expression)

    def test_only_globally_plain_getters_move_and_parent_dispatch_is_retained(self):
        sources = self.sources()
        outputs, summary = transform(sources, 'a' * 64)
        self.assertEqual(summary['plain_getter_keys'], 2)
        self.assertEqual(summary['removed_overrides'], 3)
        self.assertIn("String get hello => _root.$packedText(0, 'Hello');", outputs['strings_en.g.dart'])
        self.assertNotIn('String get hello =>', outputs['strings_fr.g.dart'])
        self.assertIn('_plainTextCatalog[index] ?? super.$packedText(index, fallback)', outputs['strings_fr_CA.g.dart'])
        self.assertIn('class TranslationsFrCa extends TranslationsFr', outputs['strings_fr_CA.g.dart'])
        for name, source in sources.items():
            for line in source.splitlines():
                if any(term in line for term in ('String count(', 'String get linked', 'String get variant', '$copyWith')):
                    self.assertIn(line, outputs[name])
        self.assertIn("String get gated => appleStoreRestricted ? '' : (_root.$packedRestrictedText(0, 'Feature'))", outputs['strings_en.g.dart'])
        self.assertIn('_restrictedTextCatalog = appleStoreRestricted ? null : PackedTranslationCatalog(', outputs['strings_fr.g.dart'])
        self.assertNotIn('$meta.locale', '\n'.join(outputs.values()))
        self.assertEqual(verify_processed(outputs, 'a' * 64)['locales'], 3)

    def test_stale_or_corrupt_output_is_not_silently_accepted(self):
        outputs, _ = transform(self.sources(), 'a' * 64)
        with self.assertRaisesRegex(ValueError, 'stale'):
            verify_processed(outputs, 'b' * 64)
        changed = dict(outputs)
        changed['strings_fr.g.dart'] = changed['strings_fr.g.dart'].replace('entryCount: 2,', 'entryCount: 3,')
        with self.assertRaisesRegex(ValueError, 'length'):
            verify_processed(changed, 'a' * 64)
        changed = dict(outputs)
        changed['strings_en.g.dart'] = changed['strings_en.g.dart'].replace('$packedText(1,', '$packedText(0,')
        with self.assertRaisesRegex(ValueError, 'contiguous'):
            verify_processed(changed, 'a' * 64)
        with self.assertRaisesRegex(ValueError, 'Regenerate canonical'):
            transform(outputs, 'a' * 64)

    def test_template_parser_preserves_repeated_parameter_order_and_literal_markers(self):
        self.assertEqual(interpolation_template(r"'\$literal ${second} ${first} ${second}'", ['first', 'second']),
                         (['$literal ', 1, ' ', 0, ' ', 1, ''], False))
        for expression in ("'${value.toString()}'", "'${_root.sample.hello}'", "'${value + 1}'", "'${unknown}'"):
            self.assertIsNone(interpolation_template(expression, ['value']))

    def test_template_methods_keep_named_signatures_and_exclude_complex_overrides_globally(self):
        sources = self.sources()
        definitions = {
            'strings_en.g.dart':
                "\tString greet({required Object first, required Object second}) => 'Hi ${first} / ${second} / ${first}';\n"
                "\tString hidden({required Object n}) => appleStoreRestricted ? '' : ('Hidden ${n}');\n"
                "\tString linkedMethod({required Object value}) => '${value}';\n",
            'strings_fr.g.dart':
                "\t@override String greet({required Object second, required Object first}) => '${second}: ${first}';\n"
                "\t@override String hidden({required Object n}) => appleStoreRestricted ? '' : ('Masqué ${n}');\n"
                "\t@override String linkedMethod({required Object value}) => '${_root.sample.hello} ${value}';\n",
        }
        for name, extra in definitions.items():
            sources[name] = sources[name].replace('\tString count(', extra + '\tString count(') if name.endswith('_en.g.dart') else sources[name].replace('\t@override String count(', extra + '\t@override String count(')
        outputs, summary = transform(sources, 'a' * 64)
        self.assertEqual(summary['template_keys'], 1)
        self.assertEqual(summary['restricted_template_keys'], 1)
        self.assertEqual(summary['removed_template_overrides'], 2)
        self.assertIn('String greet({required Object first, required Object second}) => formatPackedTranslation(', outputs['strings_en.g.dart'])
        self.assertNotIn('String greet(', outputs['strings_fr.g.dart'])
        for name, extra in definitions.items():
            self.assertIn(next(line for line in extra.splitlines() if 'linkedMethod' in line), outputs[name])
        self.assertIn("String hidden({required Object n}) => appleStoreRestricted ? '' : (formatPackedTranslation(", outputs['strings_en.g.dart'])
        self.assertIn('_restrictedTemplateCatalog = appleStoreRestricted ? null : PackedTranslationTemplateCatalog(', outputs['strings_fr.g.dart'])
        self.assertEqual(verify_processed(outputs, 'a' * 64)['template_keys'], 1)
        changed = dict(outputs)
        changed['strings_fr.g.dart'] = changed['strings_fr.g.dart'].replace('_restrictedTemplateCatalog = appleStoreRestricted ? null : ', '_restrictedTemplateCatalog = ')
        with self.assertRaisesRegex(ValueError, 'ungated'):
            verify_processed(changed, 'a' * 64)


if __name__ == '__main__':
    unittest.main()
