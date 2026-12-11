"""Semantic review promotion must reject stale or incomplete evidence atomically."""
import copy
import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from apply_reviewed_journeys import apply


class ReviewPromotionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.catalogs = self.root / 'lib/i18n'
        self.catalogs.mkdir(parents=True)
        self.source = 'Sign out ${name}'
        (self.catalogs / 'locale_catalog.json').write_text(json.dumps({'base': 'en', 'locales': ['en', 'fr']}))
        (self.catalogs / 'en.i18n.json').write_text(json.dumps({'account': {'out': self.source, 'other': 'Other'}}))
        (self.catalogs / 'fr.i18n.json').write_text(json.dumps({'account': {'out': '', 'other': ''}}))
        self.row = {
            'locale': 'fr', 'key': 'account.out',
            'sourceSha256': hashlib.sha256(self.source.encode()).hexdigest(),
            'translation': 'Déconnecter ${name}', 'reviewMethod': 'AI semantic review',
            'confidence': 'high', 'nativeSpeakerReviewed': False, 'deviceTested': False,
        }

    def write_review(self, rows, filename='review.json', **overrides):
        p = self.root / filename
        record = {
            'schemaVersion': 1, 'reviewedAt': '2026-12-11', 'sourceCommit': 'a' * 40,
            'nativeSpeakerReviewed': False, 'deviceTested': False, 'entries': rows,
        }
        p.write_text(json.dumps({**record, **overrides}))
        return p

    def test_only_exact_reviewed_entries_are_written(self):
        report = self.root / 'applied.json'
        count = apply([self.write_review([self.row])], report, self.root)
        self.assertEqual(count, 1)
        target = json.loads((self.catalogs / 'fr.i18n.json').read_text())
        self.assertEqual(target['account']['out'], self.row['translation'])
        self.assertEqual(target['account']['other'], '')
        self.assertEqual(json.loads((self.catalogs / 'en.i18n.json').read_text())['account']['out'], self.source)
        evidence = json.loads(report.read_text())
        self.assertEqual(evidence['reviewedAt'], '2026-12-11')
        self.assertEqual(evidence['sourceCommit'], 'a' * 40)
        self.assertEqual(evidence['entries'][0]['source'], self.source)

    def test_mixed_review_dates_are_rejected_before_writing(self):
        first = self.write_review([self.row])
        second = self.write_review([self.row], 'later.json', reviewedAt='2026-12-12')
        before = (self.catalogs / 'fr.i18n.json').read_bytes()
        with self.assertRaisesRegex(ValueError, 'Review dates differ'):
            apply([first, second], self.root / 'applied.json', self.root)
        self.assertEqual((self.catalogs / 'fr.i18n.json').read_bytes(), before)
        self.assertFalse((self.root / 'applied.json').exists())

    def test_later_stale_entry_does_not_write_earlier_valid_entry(self):
        stale = copy.deepcopy(self.row)
        stale.update(key='account.other', sourceSha256='0' * 64)
        before = (self.catalogs / 'fr.i18n.json').read_bytes()
        with self.assertRaisesRegex(ValueError, 'English changed'):
            apply([self.write_review([self.row, stale])], self.root / 'applied.json', self.root)
        self.assertEqual((self.catalogs / 'fr.i18n.json').read_bytes(), before)
        self.assertFalse((self.root / 'applied.json').exists())

    def test_missing_placeholder_is_rejected(self):
        self.row['translation'] = 'Déconnecter'
        with self.assertRaisesRegex(ValueError, 'placeholder mismatch'):
            apply([self.write_review([self.row])], self.root / 'applied.json', self.root)

    def test_base_locale_cannot_be_overwritten(self):
        self.row['locale'] = 'en'
        with self.assertRaisesRegex(ValueError, 'Invalid or repeated review target'):
            apply([self.write_review([self.row])], self.root / 'applied.json', self.root)

    def test_ai_review_cannot_claim_native_review(self):
        self.row['nativeSpeakerReviewed'] = True
        with self.assertRaisesRegex(ValueError, 'Invalid review provenance'):
            apply([self.write_review([self.row])], self.root / 'applied.json', self.root)


if __name__ == '__main__':
    unittest.main()
