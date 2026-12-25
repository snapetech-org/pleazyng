import tempfile
import unittest
import zipfile
from pathlib import Path

from verify_play_ai_packs import verify


class PlayAiBundleTest(unittest.TestCase):
    def test_rejects_missing_variant_or_modified_model(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            bundle = root / "play.aab"
            names = [
                "motion_npu/assets/models/jit.tflite",
                "motion_tensor/assets/models#group_tensor_g5/g5.tflite",
                "motion_tensor/assets/models#group_tensor_g6/g6.tflite",
            ]
            for name in names:
                (root / name).parent.mkdir(parents=True)
                (root / name).write_bytes(b"original")
            with zipfile.ZipFile(bundle, "w") as archive:
                for name in names[:-1]:
                    archive.write(root / name, name)
            with self.assertRaisesRegex(ValueError, "assets differ"):
                verify(bundle, root)
            with zipfile.ZipFile(bundle, "a") as archive:
                archive.write(root / names[-1], names[-1])
            self.assertEqual(verify(bundle, root), 3)
            (root / names[0]).write_bytes(b"modified")
            with self.assertRaisesRegex(ValueError, "digest"):
                verify(bundle, root)
