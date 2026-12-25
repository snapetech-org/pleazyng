from pathlib import Path
import io
import json
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile
import hashlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import streaming


class Clients(unittest.TestCase):
    def bundle(self, extra=None):
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w") as z:
            z.writestr("PPSA99350/eboot.bin", streaming.SELF + bytes(111000))
            z.writestr("PPSA99350/sce_module/libc.prx", b"runtime")
            z.writestr("PPSA99350/sce_sys/param.json", json.dumps({"titleId": "PPSA99350"}))
            z.writestr("PPSA99350/assets/testpattern.h264", b"test")
            if extra:
                z.writestr(extra, b"bad")
        return buf

    def test_only_expected_runtime_files(self):
        with tempfile.TemporaryDirectory() as dest:
            root = Path(dest)
            with self.assertRaises(ValueError):
                streaming.extract_client("steam", self.bundle(), root)
        with patch.dict(streaming.RUNTIME, steam=hashlib.sha256(b"runtime").hexdigest()):
            with tempfile.TemporaryDirectory() as dest:
                streaming.extract_client("steam", self.bundle(), Path(dest))
                self.assertEqual([p.name for p in Path(dest).iterdir()], ["steam.bin"])
            for extra in ("../game", "/abs", "PPSA99350/../escape", "eboot.bin"):
                with tempfile.TemporaryDirectory() as dest, self.assertRaises(ValueError):
                    streaming.extract_client("steam", self.bundle(extra), Path(dest))
