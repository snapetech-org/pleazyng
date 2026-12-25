import os
from pathlib import Path
import runpy
import tarfile
from tempfile import TemporaryDirectory
import unittest


packager = runpy.run_path(str(Path(__file__).with_name("package-ps5-linux.py")))


class LinuxConsoleArchive(unittest.TestCase):
    def test_shared_libraries(self):
        with TemporaryDirectory() as directory:
            output = Path(directory) / "test.tar.xz"
            root = Path(directory) / "app"
            root.mkdir()
            for name in ("pleazyng", "pleazyng.sh", "pleazyng-ps5.sh", "lib/libapp.so",
                         "lib/libflutter_linux_gtk.so", "lib/libonnxruntime.so",
                         "lib/libopenvino_intel_cpu_plugin.so", "tools/dv/bin/ffmpeg", *packager["OMIT"]):
                file = root / name
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_text(name)
                file.chmod(0o755)
            codec = root / "lib/libcodec.so"
            codec.write_text("shared runtime")
            copy = root / "tools/dv/libcodec.so"
            os.link(codec, copy)
            (root / "lib/libalias.so").symlink_to(codec.name)
            packager["package"](root, output)
            with tarfile.open(output) as tar:
                self.assertTrue(tar.getmember("./tools/dv/libcodec.so").islnk())
                names = {m.name.removeprefix("./") for m in tar}
                self.assertFalse(names & packager["OMIT"])
                self.assertIn("lib/libopenvino_intel_cpu_plugin.so", names)
            copy.unlink()
            copy.write_text("different")
            with self.assertRaisesRegex(ValueError, "Unexpected hard link"):
                packager["verify"](root, output)


if __name__ == "__main__":
    unittest.main()
