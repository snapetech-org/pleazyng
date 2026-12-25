import json
from pathlib import Path
import tempfile
import unittest
import zipfile

from release_sizes import measure_release, policy_for, POLICY_PATH


class ReleaseSizePolicyTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.policy = json.loads(POLICY_PATH.read_text())

    def archive(self, name, contents):
        path = self.root / name
        with zipfile.ZipFile(path, 'w') as output:
            for member, data in contents.items():
                output.writestr(member, data)
        return path

    def test_arm_package_rejects_other_architectures(self):
        path = self.archive('pleazyng-android-arm64-v8a.apk', {'lib/x86_64/libapp.so': b'x'})
        reports, errors = measure_release([path])
        self.assertEqual(reports[0]['profile'], 'android-arm64')
        self.assertTrue(any('ABI set differs' in error for error in errors))

    def test_malformed_install_package_fails_closed(self):
        path = self.archive('pleazyng-android-arm64-v8a.apk', {'../a': b'bad'})
        with self.assertRaisesRegex(ValueError, 'Unsafe'):
            measure_release([path])

    def test_source_distribution_is_distinct_from_installed_runtime(self):
        path = self.archive('pleazyng-tizen-arm-native-sources.tar.gz', {'build/test.a': b'build input'})
        reports, errors = measure_release([path])
        self.assertEqual(errors, [])
        self.assertIsNone(reports[0]['runtime_payload_bytes'])
        self.assertEqual(reports[0]['distribution_kind'], 'source')

    def test_handoff_cannot_grow_back_into_an_installer_source_bundle(self):
        path = self.archive('pleazyng-tizen-arm-tester-handoff.zip', {'payload': bytes(3*1024**2)})
        reports, errors = measure_release([path])
        self.assertTrue(any('ceiling' in error for error in errors))
        self.assertEqual(reports[0]['distribution_kind'], 'handoff')

    def test_new_harmony_and_vega_profiles_have_explicit_unknown_baselines(self):
        for name in ('pleazyng.hap', 'pleazyng.vpk'):
            selected = policy_for(name, self.policy)
            self.assertEqual(selected['kind'], 'runtime')
            self.assertNotIn('baseline_archive_bytes', selected)
            self.assertGreater(selected['maximum_archive_bytes'], 0)
            self.assertIn('not_a_size_estimate', selected['ceiling_basis'])

    def test_checked_in_ceiling_is_a_measured_format_specific_comparison(self):
        selected = policy_for('pleazyng-ios-unsigned.ipa', self.policy)
        self.assertEqual(selected['baseline_archive_bytes'], 145070713)
        self.assertEqual(selected['maximum_archive_bytes'], 149422835)
        signed = policy_for('pleazyng-ios-appstore.ipa', self.policy)
        self.assertEqual(signed['baseline_archive_bytes'], 154636889)
        self.assertEqual(signed['maximum_payload_bytes'], 246726066)
        self.assertEqual(signed['ceiling_basis'], 'measured_release_plus_3_percent')

    def test_appimage_has_an_independent_limit_and_excludes_zsync(self):
        name = 'pleazyng-linux-x86_64.AppImage'
        selected = policy_for(name, self.policy)
        self.assertEqual(selected['baseline_archive_bytes'], 355645944)
        self.assertEqual(selected['maximum_archive_bytes'], 366315323)
        self.assertEqual(policy_for(name + '.zsync', self.policy)['kind'], 'metadata')

    def test_required_private_connections_packages_fit_scoped_measured_headroom(self):
        observed = (
            ('pleazyng-automotive-play.aab', 352884325, 8),
            ('pleazyng-tizen-arm-tester.tpk', 78853193, 8),
            ('pleazyng-tvos-unsigned.ipa', 101423002, 5),
        )
        for name, measured_bytes, growth_percent in observed:
            with self.subTest(name=name):
                selected = policy_for(name, self.policy)
                self.assertEqual(selected['growth_percent'], growth_percent)
                self.assertGreaterEqual(selected['maximum_archive_bytes'], measured_bytes)

    def test_bundled_android_motion_models_fit_existing_archive_headroom(self):
        npu_bytes = 3_272_116
        tensor_bytes = 6_907_880
        additions = {
            'pleazyng-android-arm64-v8a.apk': npu_bytes + tensor_bytes,
            'pleazyng-android-x86_64.apk': npu_bytes,
            'pleazyng-amazon-firetv.apk': npu_bytes,
            'pleazyng-amazon-firetv-emulator-x86_64.apk': npu_bytes,
        }
        for name, model_bytes in additions.items():
            with self.subTest(name=name):
                selected = policy_for(name, self.policy)
                headroom = selected['maximum_archive_bytes'] - selected['baseline_archive_bytes']
                self.assertGreaterEqual(headroom, model_bytes)

    def test_app_store_symbols_do_not_exhaust_runtime_budget(self):
        policy = {'schema_version': 1, 'profiles': [{'pattern': '*.ipa', 'maximum_payload_bytes': 4}],
                  'default_runtime_archive_ceiling': 10000}
        files = {'Payload/Test.app/Test': b'code', 'Symbols/test.symbols': b'x' * 100,
                 'SwiftSupport/iphoneos/test.dylib': b'lib', 'Signatures/a': b'sig'}
        reports, errors = measure_release([self.archive('test.ipa', files)], policy=policy)
        self.assertFalse(errors)
        self.assertEqual(reports[0]['runtime_payload_bytes'], 4)
        self.assertEqual(reports[0]['upload_metadata_bytes'], 106)
        self.assertEqual(reports[0]['largest_files'][0]['category'], 'native_code')
        files['Payload/Test.app/Symbols/a'] = b'x'
        _, errors = measure_release([self.archive('test.ipa', files)], policy=policy)
        self.assertIn('runtime exceeds', errors[0])

    def test_apk_detects_stored_jni_without_counting_other_assets(self):
        name = 'pleazyng-android-arm64-v8a.apk'
        members = {'lib/arm64-v8a/libapp.so': b'a' * 100, 'assets/foo.so': b'asset'}
        path = self.archive(name, members)
        reports, errors = measure_release([path])
        self.assertEqual(reports[0]['stored_jni_bytes'], 100)
        self.assertIn('uncompressed APK', errors[0])
        with zipfile.ZipFile(path, 'w', compression=zipfile.ZIP_DEFLATED) as output:
            for key, value in members.items():
                output.writestr(key, value)
        self.assertEqual(measure_release([path])[1], [])

    def test_ratchet_compares_qualified_receipt_and_detects_payload_growth(self):
        small = self.archive('app.apk', {'assets/data': b'x'})
        original, _ = measure_release([small])
        baseline = {'schema_version': 2, 'package_sizes': original}
        self.archive('app.apk', {'assets/data': bytes(2*1024**2)})
        _, errors = measure_release([small], baseline=baseline)
        self.assertTrue(any('grew' in error for error in errors))
        baseline['package_sizes'][0]['profile'] = 'other'
        with self.assertRaisesRegex(ValueError, 'same profile'):
            measure_release([small], baseline=baseline)


if __name__ == '__main__':
    unittest.main()
