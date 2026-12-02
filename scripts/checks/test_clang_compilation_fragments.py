import json
from pathlib import Path
import tempfile
import unittest

from clang_compilation_fragments import assemble


class CompilationFragmentTests(unittest.TestCase):
    def test_removes_xcode_vfs_stat_cache_hint_for_hosted_clang_tidy(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            (directory / "fragment.json").write_text(json.dumps({
                "directory": temporary,
                "file": "native.mm",
                "arguments": [
                    "/Applications/Xcode/clang", "-cc1", "-triple", "arm64-apple-ios",
                    "-ivfsstatcache", "/tmp/SDKStatCaches/ios.sdkstatcache", "native.mm",
                ],
            }) + ",\n")

            assemble(directory)

            entry, = json.loads((directory / "compile_commands.json").read_text())
            self.assertNotIn("-ivfsstatcache", entry["arguments"])
            self.assertNotIn("/tmp/SDKStatCaches/ios.sdkstatcache", entry["arguments"])
            self.assertEqual(entry["arguments"][-1], "native.mm")


if __name__ == "__main__":
    unittest.main()
