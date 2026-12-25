from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from release_coverage import REQUIRED, missing_assets


class PlatformCoverageTest(unittest.TestCase):
    def setUp(self):
        self.names = {pattern.replace('*', 'org.plezy_3.0.0_arm')
                      for patterns in REQUIRED.values() for pattern in patterns}

    def test_ps5_requires_both_install_formats_and_source(self):
        self.assertEqual(len(REQUIRED["PS5"]), 5)
        for name in REQUIRED["PS5"]:
            with self.subTest(name=name):
                self.assertEqual(missing_assets(self.names - {name}), [f"PS5: {name}"])

    def test_immutable_previous_release_can_be_rechecked_without_a_backfill(self):
        original = self.names - set(REQUIRED["PS5"])
        self.assertFalse(missing_assets(original, published_tag="v3.0.61"))
        for tag in ("", "bad", "v3.0.62", "v3.1.0", "v4.0.0"):
            self.assertEqual(len(missing_assets(original, published_tag=tag)), 5)
        self.assertTrue(missing_assets(original - {"pleazyng-linux-x64.tar.gz"}, published_tag="v3.0.61"))

    def test_complete_platform_matrix(self):
        self.assertEqual(missing_assets(self.names), [])

    def test_all_amazon_profiles_are_required_even_without_store_secrets(self):
        self.names.remove('pleazyng-amazon-firetv.apk')
        self.assertEqual(missing_assets(self.names), ['Amazon Fire OS: pleazyng-amazon-firetv.apk'])

    def test_amazon_profiles_require_verification_evidence(self):
        self.names.remove('pleazyng-amazon-firetv-provenance.json')
        self.assertEqual(missing_assets(self.names), ['Amazon Fire OS: pleazyng-amazon-firetv-provenance.json'])

    def test_webos_cannot_be_replaced_with_a_candidate_build_receipt(self):
        self.names = {name for name in self.names if not name.endswith('.ipk')}
        self.names.add('webos-candidate-build-success.json')
        self.assertIn('webOS: *.ipk', missing_assets(self.names))

    def test_webos_handoff_is_optional_for_the_core_release(self):
        self.assertEqual(missing_assets(self.names), [])

    def test_windows_arm64_is_required_independently_of_runner_profile(self):
        self.names.remove('pleazyng-windows-arm64-portable.zip')
        self.assertEqual(missing_assets(self.names), ['Windows ARM64: pleazyng-windows-arm64-portable.zip'])


if __name__ == '__main__':
    unittest.main()
