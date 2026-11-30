import json
from pathlib import Path
import tempfile
import unittest

from verify_p7_frame_markers import _decode_layer, _mean_luma, verify


class P7FrameMarkerTest(unittest.TestCase):
    def test_decodes_six_bit_ids_from_ordered_layer_samples(self):
        samples = [
            [40.0 + 20.0 * ((frame_index >> bit) & 1) for bit in range(6)]
            for frame_index in range(48)
        ]

        decoded, thresholds = _decode_layer(
            samples, expected_frames=48, layer="base"
        )

        self.assertEqual(decoded, list(range(48)))
        self.assertEqual(len(thresholds), 6)

    def test_rejects_an_invisible_marker_bit(self):
        samples = [
            [40.0 + 20.0 * ((frame_index >> bit) & 1) for bit in range(6)]
            for frame_index in range(48)
        ]
        for frame in samples:
            frame[3] = 40.0

        with self.assertRaisesRegex(RuntimeError, "insufficient rendered contrast"):
            _decode_layer(samples, expected_frames=48, layer="enhancement")

    def test_reads_luma_from_a_rendered_rgb_patch(self):
        pixels = bytes((100, 100, 100)) * 16

        value = _mean_luma(pixels, 4, 4, (0, 0, 4, 4))

        self.assertAlmostEqual(value, 100.0)

    def test_verifies_all_base_and_enhancement_ids_in_ordered_readbacks(self):
        width, height = 384, 216
        with tempfile.TemporaryDirectory(prefix="p7-frame-markers-") as directory:
            root = Path(directory)
            (root / "manifest.json").write_text(json.dumps({
                "frame_count": 48,
                "frame_markers": {"enabled": True},
            }))
            for frame_index in range(48):
                pixels = bytearray(width * height * 3)
                for bit in range(6):
                    base_x = round((64 + bit * 96) * width / 3840)
                    base_y = round(64 * height / 2160)
                    base_w = round(48 * width / 3840)
                    base_h = round(64 * height / 2160)
                    el_x = round((1920 // 4 + 16 + bit * 40) * width / 1920)
                    el_y = round((1080 // 2 - 16) * height / 1080)
                    el_w = round(20 * width / 1920)
                    el_h = round(32 * height / 1080)
                    value = 200 if frame_index & (1 << bit) else 40
                    for x, y, patch_w, patch_h in (
                        (base_x, base_y, base_w, base_h),
                        (el_x, el_y, el_w, el_h),
                    ):
                        for row in range(y, y + patch_h):
                            for column in range(x, x + patch_w):
                                offset = (row * width + column) * 3
                                pixels[offset:offset + 3] = bytes((value, value, value))
                (root / f"frame-{frame_index:03}.ppm").write_bytes(
                    f"P6\n{width} {height}\n255\n".encode() + pixels
                )

            report = verify(root, expected_frames=48)

        self.assertTrue(report["base_enhancement_pairing_matches"])


if __name__ == "__main__":
    unittest.main()
