import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from roku.package import ROOT, build_package


class PrivateConnectionPackageTests(unittest.TestCase):
    def test_pairing_adapter_and_qr_generator_are_in_the_roku_archive(self):
        with tempfile.TemporaryDirectory(prefix="pleazyng-roku-private-test-") as directory:
            output = Path(directory) / "pleazyng-roku.zip"
            build_package(ROOT, output)

            with ZipFile(output) as archive:
                entries = set(archive.namelist())
                required = {
                    "source/private_network.brs",
                    "components/PrivatePairTask.brs",
                    "components/PrivatePairTask.xml",
                    "components/qrCode/qrCode.brs",
                    "components/qrCode/qrCode.xml",
                    "licenses/QR-Code-generator-brightscript-MIT.txt",
                    "THIRD_PARTY_NOTICES.md",
                }
                self.assertTrue(required <= entries, sorted(required - entries))
                self.assertTrue(any(name.startswith("components/qrCode/") and name.endswith(".brs") for name in entries))
                adapter = archive.read("source/private_network.brs").decode()
                self.assertIn("RokuPrivateMapURL", adapter)
                self.assertIn("roDeviceCrypto", adapter)
                self.assertIn("roEVPCipher", adapter)
                self.assertNotIn("PRIVATE KEY", adapter)


if __name__ == "__main__":
    unittest.main()
