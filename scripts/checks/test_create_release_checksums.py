"""Release checksum coverage includes update metadata and excludes incidental XML."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile


ROOT = Path(__file__).resolve().parents[2]
CHECKSUM_SCRIPT = ROOT / "scripts" / "create_release_checksums.py"


class ReleaseChecksumTests(unittest.TestCase):
    def test_checksums_bind_architecture_feeds_and_provenance_to_release(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            names = ('platform-reuse-provenance.json', 'appcast-macos-arm64.xml', 'appcast-macos-x86_64.xml',
                     'pleazyng-ps5-PPSA98637.ffpfsc', 'pleazyng-ps5-provenance.json',
                     'pleazyng-amazon-firetv-provenance.json',
                     'pleazyng-amazon-firetv-emulator-provenance.json',
                     'pleazyng-tizen-arm-tester.tpk.json',
                     'pleazyng-tizen-arm-tester.tpk.sha256')
            for name in names:
                (root / name).write_text(name + '\n')
            subprocess.run([sys.executable, str(CHECKSUM_SCRIPT), str(root), '--enforce-size-policy'],
                           check=True, capture_output=True, text=True)
            lines = (root / 'SHA256SUMS.txt').read_text().splitlines()
            for name in names:
                self.assertIn(f'{hashlib.sha256((root / name).read_bytes()).hexdigest()}  {name}', lines)
            report = json.loads((root / 'release-size-manifest.json').read_text())
            self.assertTrue(report['size_policy_enforced'])
            self.assertEqual(report['size_policy_violations'], [])

    def test_fresh_release_fails_on_sdk_leak_but_retains_measured_evidence(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            with zipfile.ZipFile(root / 'pleazyng-windows-arm64-portable.zip', 'w') as package:
                package.writestr('lib/libtorrent.a', b'build-only static library')
            result = subprocess.run([sys.executable, str(CHECKSUM_SCRIPT), str(root), '--enforce-size-policy'],
                                    check=False, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            report = json.loads((root / 'release-size-manifest.json').read_text())
            self.assertTrue(any('build-only file' in error for error in report['size_policy_violations']))
            self.assertTrue((root / 'SHA256SUMS.txt').is_file())

    def test_appcast_is_hashed_without_treating_all_xml_as_release_assets(self):
        with tempfile.TemporaryDirectory() as temporary:
            artifacts = Path(temporary)
            appcast = artifacts / "appcast.xml"
            appcast.write_text("<rss><channel><item /></channel></rss>\n", encoding="utf-8")
            installer = artifacts / "pleazyng-macos.dmg"
            installer.write_bytes(b"verified release payload")
            artifacts.joinpath("embedded-manifest.xml").write_text(
                "<manifest />\n", encoding="utf-8"
            )

            subprocess.run(
                [sys.executable, str(CHECKSUM_SCRIPT), str(artifacts),
                 "--source-sha", "a" * 40, "--workflow-sha", "b" * 40],
                check=True,
                capture_output=True,
                text=True,
            )

            lines = (artifacts / "SHA256SUMS.txt").read_text(encoding="utf-8").splitlines()
            self.assertIn(
                f"{hashlib.sha256(appcast.read_bytes()).hexdigest()}  appcast.xml", lines
            )
            self.assertIn(
                f"{hashlib.sha256(installer.read_bytes()).hexdigest()}  pleazyng-macos.dmg",
                lines,
            )
            self.assertFalse(any("embedded-manifest.xml" in line for line in lines))
            manifest = artifacts / "release-size-manifest.json"
            report = json.loads(manifest.read_text())
            self.assertEqual(report["source_sha"], "a" * 40)
            self.assertEqual(report["workflow_sha"], "b" * 40)
            self.assertEqual({item["name"]: item["bytes"] for item in report["assets"]}, {
                "appcast.xml": appcast.stat().st_size, "pleazyng-macos.dmg": installer.stat().st_size,
            })
            self.assertIn(f"{hashlib.sha256(manifest.read_bytes()).hexdigest()}  release-size-manifest.json", lines)
            self.assertEqual(report["production_p90_compliance"], "not_measured")


if __name__ == "__main__":
    unittest.main()
