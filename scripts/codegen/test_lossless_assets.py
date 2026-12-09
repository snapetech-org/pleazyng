"""Verify exact artwork preservation and stable regeneration across encoders."""

import base64
import hashlib
import io
import struct
import tempfile
import unittest
from pathlib import Path

from PIL import Image

from lossless_assets import retain_equivalent_encoding, runtime_artwork_exports, same_pixels


def png(image, level=9, **kwargs):
    buffer = io.BytesIO()
    image.save(buffer, format='PNG', compress_level=level, **kwargs)
    return buffer.getvalue()


class LosslessArtworkTests(unittest.TestCase):
    def test_lossless_webp_preserves_transparent_rgb_and_dimensions(self):
        image = Image.new('RGBA', (128, 96), (30, 80, 120, 0))
        for x in range(20, 100):
            for y in range(10, 80):
                image.putpixel((x, y), (x, y, 200, 128))
        data = png(image, level=0)
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'source.png').write_bytes(data)
            target = {'source': 'source.png', 'source_sha256': hashlib.sha256(data).hexdigest(),
                      'path': 'runtime.webp'}
            encoded = runtime_artwork_exports(root, [target])['runtime.webp']
            self.assertLess(len(encoded), len(data))
            with Image.open(io.BytesIO(encoded)) as decoded:
                self.assertEqual(decoded.size, image.size)
                self.assertEqual(decoded.convert('RGBA').tobytes(), image.tobytes())
            with self.assertRaisesRegex(ValueError, 'checksum changed'):
                runtime_artwork_exports(root, [{**target, 'source_sha256': '0' * 64}])

    def test_unchanged_png_keeps_committed_encoding_but_changed_pixels_do_not(self):
        image = Image.new('RGBA', (8, 8), (12, 34, 56, 78))
        original, rendered = png(image, 0), png(image, 9)
        self.assertNotEqual(original, rendered)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'mark.png'
            path.write_bytes(original)
            self.assertEqual(retain_equivalent_encoding(path, rendered), original)
            image.putpixel((0, 0), (13, 34, 56, 78))
            changed = png(image)
            self.assertEqual(retain_equivalent_encoding(path, changed), changed)

    def test_color_profile_changes_are_not_ignored(self):
        image = Image.new('RGB', (2, 2), 'red')
        self.assertFalse(same_pixels(png(image), png(image, icc_profile=b'changed-profile')))

    def test_ico_retains_all_equivalent_frames_but_rejects_small_frame_changes(self):
        small = Image.new('RGBA', (16, 16), (12, 34, 56, 78))
        large = Image.new('RGBA', (32, 32), (90, 80, 70, 255))

        def ico(level, *, depth=32, profile=None):
            frames = [png(small, level, icc_profile=profile), png(large, level)]
            offset, entries = 38, []
            for size, data in zip((16, 32), frames):
                entries.append(struct.pack('<BBBBHHII', size, size, 0, 0, 0, depth, len(data), offset))
                offset += len(data)
            return struct.pack('<HHH', 0, 1, 2) + b''.join(entries + frames)

        original, rendered = ico(0), ico(9)
        self.assertNotEqual(original, rendered)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'mark.ico'
            path.write_bytes(original)
            self.assertEqual(retain_equivalent_encoding(path, rendered), original)
            for changed in (ico(9, depth=24), ico(9, profile=b'changed-profile')):
                self.assertEqual(retain_equivalent_encoding(path, changed), changed)
            small.putpixel((0, 0), (13, 34, 56, 78))
            changed = ico(9)
            self.assertTrue(same_pixels(original, changed))  # Largest frame alone still matches.
            self.assertEqual(retain_equivalent_encoding(path, changed), changed)

    def test_svg_reuses_only_equivalent_pixels_and_identical_template(self):
        image = Image.new('RGBA', (8, 8), (12, 34, 56, 78))

        def svg(data, width=8):
            return (f'<svg width="{width}"><image href="data:image/png;base64,'.encode()
                    + base64.b64encode(data) + b'"/></svg>')

        original, rendered = svg(png(image, 0)), svg(png(image, 9))
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'mark.svg'
            path.write_bytes(original)
            self.assertEqual(retain_equivalent_encoding(path, rendered), original)
            changed = svg(png(image, 9), width=9)
            self.assertEqual(retain_equivalent_encoding(path, changed), changed)

    def test_corrupt_image_does_not_hide_a_new_render(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'mark.png'
            path.write_bytes(b'broken')
            rendered = png(Image.new('RGB', (1, 1)))
            self.assertEqual(retain_equivalent_encoding(path, rendered), rendered)


if __name__ == '__main__':
    unittest.main()
