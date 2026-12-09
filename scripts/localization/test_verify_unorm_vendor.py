"""The pinned normalization fork must never silently absorb unrelated changes."""

from pathlib import Path
import shutil
import tempfile
import unittest

from verify_unorm_vendor import ROOT, load_lock, verify


class UnormVendorTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.lock = load_lock()
        self.vendor = self.root / self.lock['vendor_path']
        shutil.copytree(ROOT / self.lock['vendor_path'], self.vendor)

    def test_published_source_and_single_const_change(self):
        self.assertEqual(verify(self.root, self.lock)['patched_upstream_files'], 2)
        self.assertEqual(verify(self.root, self.lock)['exact_upstream_web_tables'], 1)

    def test_rejects_changed_normalization_algorithm(self):
        path = self.vendor / 'lib/src/composite_iterator.dart'
        path.write_bytes(path.read_bytes() + b'\n// unreviewed change\n')
        with self.assertRaisesRegex(ValueError, 'Upstream vendor file changed'):
            verify(self.root, self.lock)

    def test_rejects_regenerated_mutable_table(self):
        path = self.vendor / 'lib/src/unormdata.dart'
        path.write_bytes(path.read_bytes().replace(b'const unormdata=', b'final unormdata=', 1))
        with self.assertRaisesRegex(ValueError, 'native const declaration'):
            verify(self.root, self.lock)

    def test_rejects_changed_web_table(self):
        path = self.vendor / 'lib/src/unormdata_web.dart'
        path.write_bytes(path.read_bytes().replace(b'final unormdata=', b'const unormdata=', 1))
        with self.assertRaisesRegex(ValueError, 'match upstream exactly'):
            verify(self.root, self.lock)

    def test_rejects_changed_platform_condition(self):
        path = self.vendor / 'lib/src/uchar.dart'
        path.write_bytes(path.read_bytes().replace(b'dart.library.js_interop', b'dart.library.io'))
        with self.assertRaisesRegex(ValueError, 'platform import'):
            verify(self.root, self.lock)

    def test_rejects_missing_license(self):
        (self.vendor / 'LICENSE').unlink()
        with self.assertRaisesRegex(ValueError, 'Vendor file inventory changed'):
            verify(self.root, self.lock)

    def test_rejects_unpinned_file(self):
        (self.vendor / 'lib/unreviewed.dart').write_text('// extra runtime source\n')
        with self.assertRaisesRegex(ValueError, 'Vendor file inventory changed'):
            verify(self.root, self.lock)

    def test_rejects_shared_cache_symlink(self):
        path = self.vendor / 'LICENSE'
        path.unlink()
        path.symlink_to(ROOT / self.lock['vendor_path'] / 'LICENSE')
        with self.assertRaisesRegex(ValueError, 'symbolic link'):
            verify(self.root, self.lock)


if __name__ == '__main__':
    unittest.main()
