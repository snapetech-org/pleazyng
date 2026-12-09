"""Exercise the exported-IPA native checks with selected-source revisions."""
import base64
import json
import os
from pathlib import Path
import plistlib
import shutil
import struct
import tempfile
import unittest
from unittest.mock import patch
import warnings
import zipfile

from verify_native_profiles import verify_native_profiles


ROOT = Path(__file__).resolve().parents[2]
APP = 'Payload/Pleazyng.app'


def macho():
    return struct.pack('<8I', 0xfeedfacf, 0x100000c, 0, 6, 0, 0, 0, 0)


class ExportedNativeProfileTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / 'selected-source'
        self.source.mkdir()
        self.ipa = self.root / 'export.ipa'
        self.entries = {}
        self.add_bundle(APP, 'Pleazyng')
        for name in ('flutter_inappwebview_ios', 'in_app_purchase_storekit', 'Collections'):
            self.add_bundle(f'{APP}/Frameworks/{name}.framework', name)
        # Deliberately not a real app resource: native validation must not copy
        # or inspect unrelated Flutter assets.
        self.entries[APP + '/Frameworks/App.framework/flutter_assets/large.bin'] = b'asset'
        self.add_bundle(f'{APP}/Frameworks/App.framework', 'App')

    def add_bundle(self, path, executable):
        self.entries[path + '/Info.plist'] = plistlib.dumps({'CFBundleExecutable': executable})
        self.entries[path + '/' + executable] = macho()

    def install_plugin_verifier(self, enabled=False):
        directory = self.source / 'scripts/apple'
        directory.mkdir(parents=True, exist_ok=True)
        for name in ('select_ios_plugins.py', 'optimize_ios_bundle.py'):
            shutil.copy2(ROOT / 'scripts/apple' / name, directory / name)
        config = self.source / 'ios/Flutter/Generated.xcconfig'
        config.parent.mkdir(parents=True)
        value = base64.b64encode(f'ENABLE_SENTRY={str(enabled).lower()}'.encode()).decode()
        config.write_text('DART_DEFINES=' + value + '\n')

    def check(self, platform='ios', environment=None):
        with zipfile.ZipFile(self.ipa, 'w') as archive:
            for name, value in self.entries.items():
                archive.writestr(name, value)
        with zipfile.ZipFile(self.ipa) as archive, patch.dict(os.environ, environment or {}, clear=True):
            return verify_native_profiles(archive, source_root=self.source, app_root=APP, platform=platform)

    def test_historical_source_has_no_new_native_requirement(self):
        self.assertFalse(self.check()['verified'])

    def test_selected_source_verifies_native_images_and_keeps_required_plugins(self):
        self.install_plugin_verifier()
        result = self.check()
        self.assertTrue(result['verified'])
        self.assertTrue(result['ios_plugins']['verified'])
        self.assertEqual(result['ios_plugins']['verified_binaries'], 5)

    def test_excluded_framework_in_export_is_rejected(self):
        self.install_plugin_verifier()
        self.add_bundle(f'{APP}/Frameworks/OpenIAP.framework', 'OpenIAP')
        with self.assertRaisesRegex(ValueError, 'still embedded'):
            self.check()

    def test_enabled_sentry_uses_selected_build_defines(self):
        self.install_plugin_verifier(enabled=True)
        with self.assertRaisesRegex(ValueError, 'Required iOS frameworks are missing'):
            self.check()
        for name in ('Sentry', 'sentry_flutter'):
            self.add_bundle(f'{APP}/Frameworks/{name}.framework', name)
        self.assertTrue(self.check()['ios_plugins']['sentry_enabled'])
        # A separate control checkout must not select its own disabled profile.
        unrelated = base64.b64encode(b'ENABLE_SENTRY=false').decode()
        self.assertTrue(self.check(environment={'DART_DEFINES': unrelated})['ios_plugins']['sentry_enabled'])

    def test_ios_plugin_profile_does_not_apply_to_tvos(self):
        self.install_plugin_verifier()
        self.assertFalse(self.check('tvos')['verified'])

    def test_codec_verifier_receives_selected_source_and_actual_exported_main(self):
        verifier = self.source / 'scripts/apple/verify_ffmpeg_codec_registry.py'
        verifier.parent.mkdir(parents=True)
        verifier.write_text(
            "import argparse,json,pathlib\n"
            "p=argparse.ArgumentParser();p.add_argument('--verify-bundle');p.add_argument('--source-root');a=p.parse_args()\n"
            "assert pathlib.Path(a.source_root).resolve()==pathlib.Path(__file__).resolve().parents[2]\n"
            "app=pathlib.Path(a.verify_bundle)\n"
            "assert (app/'Pleazyng').read_bytes()[:4]==bytes.fromhex('cffaedfe')\n"
            "assert not (app/'Frameworks/App.framework/flutter_assets').exists()\n"
            "print(json.dumps({'verified':True,'checked_exported_main':True}))\n"
        )
        self.assertTrue(self.check()['ffmpeg_registry']['checked_exported_main'])
        self.assertFalse(self.check('tvos')['verified'])

    def test_current_codec_verifier_without_its_selected_lock_fails_closed(self):
        destination = self.source / 'scripts/apple/verify_ffmpeg_codec_registry.py'
        destination.parent.mkdir(parents=True)
        shutil.copy2(ROOT / 'scripts/apple/verify_ffmpeg_codec_registry.py', destination)
        with self.assertRaisesRegex(ValueError, 'ffmpeg-codec-registry.lock.json'):
            self.check()

    def test_whisper_guard_is_selected_by_product_revision_and_reads_exported_framework(self):
        verifier = self.source / 'scripts/apple/whisper_ios_exports.py'
        verifier.parent.mkdir(parents=True)
        self.add_bundle(f'{APP}/Frameworks/flutter_whisper_ggml.framework', 'flutter_whisper_ggml')
        verifier.write_text(
            "import argparse,json,pathlib\n"
            "p=argparse.ArgumentParser();p.add_argument('--verify-bundle');p.add_argument('--source-root');a=p.parse_args()\n"
            "assert pathlib.Path(a.source_root).resolve()==pathlib.Path(__file__).resolve().parents[2]\n"
            "app=pathlib.Path(a.verify_bundle)\n"
            "assert (app/'Frameworks/flutter_whisper_ggml.framework/flutter_whisper_ggml').read_bytes()[:4]==bytes.fromhex('cffaedfe')\n"
            "print(json.dumps({'checked_exported_whisper':True}))\n"
        )
        self.assertTrue(self.check()['whisper_exports']['checked_exported_whisper'])
        self.assertFalse(self.check('tvos')['verified'])

    def test_current_whisper_guard_without_its_selected_policy_fails_closed(self):
        destination = self.source / 'scripts/apple/whisper_ios_exports.py'
        destination.parent.mkdir(parents=True)
        shutil.copy2(ROOT / 'scripts/apple/whisper_ios_exports.py', destination)
        with self.assertRaisesRegex(ValueError, 'whisper-ios-exports.lock.json'):
            self.check()

    def test_unlisted_framework_without_metadata_is_not_silently_dropped(self):
        self.install_plugin_verifier()
        self.entries[f'{APP}/Frameworks/OpenIAP.framework/OpenIAP'] = macho()
        with self.assertRaisesRegex(ValueError, 'Info.plist'):
            self.check()

    def test_dv_gate_is_selected_by_product_source_and_gets_exported_receipt(self):
        verifier = self.source / 'tools/dv-engine/apple_runtime_abi.py'
        verifier.parent.mkdir(parents=True)
        # The real binary/receipt validator has separate native fixture tests.
        # This subprocess checks the archive adapter passes the exported bytes.
        verifier.write_text(
            "import argparse,json,pathlib\n"
            "p=argparse.ArgumentParser();p.add_argument('--app');a=p.parse_args()\n"
            "r=pathlib.Path(a.app)/'PlezyNGDVRuntime.provenance.json'\n"
            "assert json.loads(r.read_text())=={'source':'exported IPA'}\n"
            "assert not (pathlib.Path(a.app)/'Frameworks/App.framework/flutter_assets').exists()\n"
            "print(json.dumps({'checked_exported_receipt':True}))\n"
        )
        export_list = self.source / 'native/dv/apple/Runtime.exports'
        export_list.parent.mkdir(parents=True)
        export_list.write_text('_entry\n')
        self.entries[APP + '/PlezyNGDVRuntime.provenance.json'] = json.dumps({'source': 'exported IPA'}).encode()
        self.assertTrue(self.check('tvos')['dv_runtime']['checked_exported_receipt'])

    def test_duplicate_native_archive_entries_are_rejected(self):
        self.install_plugin_verifier()
        self.check()
        with warnings.catch_warnings(), zipfile.ZipFile(self.ipa, 'a') as archive:
            warnings.simplefilter('ignore', UserWarning)
            archive.writestr(APP + '/Pleazyng', macho())
        with zipfile.ZipFile(self.ipa) as archive, self.assertRaisesRegex(ValueError, 'Duplicate IPA entry'):
            verify_native_profiles(archive, source_root=self.source, app_root=APP, platform='ios')


if __name__ == '__main__':
    unittest.main()
