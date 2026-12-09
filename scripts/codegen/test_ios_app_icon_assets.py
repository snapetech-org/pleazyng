import io
import json
from pathlib import Path
import unittest

from PIL import Image

from ios_app_icon_assets import ios_app_icon_exports


class AlternateIconAssetsTests(unittest.TestCase):
    def source(self, *, size=(1024, 1024), alpha=255):
        image = Image.new("RGBA", size, (17, 39, 84, alpha))
        # A distinct edge and center exercise resize orientation and opacity.
        image.paste((241, 70, 21, alpha), (0, 0, size[0] // 4, size[1]))
        buffer = io.BytesIO()
        image.save(buffer, format="PNG")
        return buffer.getvalue()

    def test_all_runtime_slots_have_correct_dimensions_and_marketing_source(self):
        base = "ios/Runner/AlternateAppIcons.xcassets/AppIcon-ocean.appiconset/"
        source = self.source()
        result = ios_app_icon_exports({base + "icon.png": source}, ["ocean"])
        catalog = json.loads(result[base + "Contents.json"])
        slots = {(i["idiom"], i["size"], i["scale"]): i for i in catalog["images"]}
        self.assertEqual(len(slots), 18)
        for key in [("iphone", "60x60", "3x"), ("iphone", "60x60", "2x"),
                    ("ipad", "76x76", "2x"), ("ipad", "83.5x83.5", "2x")]:
            self.assertIn(key, slots)
        self.assertEqual(slots[("ios-marketing", "1024x1024", "1x")]["filename"], "icon.png")
        self.assertNotIn(base + "icon.png", result)
        self.assertFalse(any(i["idiom"] == "universal" for i in catalog["images"]))
        for record in catalog["images"]:
            if record["idiom"] == "ios-marketing":
                continue
            expected = round(float(record["size"].split("x")[0]) * int(record["scale"][0]))
            with Image.open(io.BytesIO(result[base + record["filename"]])) as image:
                self.assertEqual(image.size, (expected, expected))
                self.assertEqual(image.mode, "RGB")
                self.assertGreater(image.getpixel((0, expected // 2))[0], 200)
                self.assertLess(image.getpixel((expected - 1, expected // 2))[0], 30)

    def test_equal_pixel_sizes_share_one_generated_file(self):
        base = "ios/Runner/AlternateAppIcons.xcassets/AppIcon-ocean.appiconset/"
        result = ios_app_icon_exports({base + "icon.png": self.source()}, ["ocean"])
        records = json.loads(result[base + "Contents.json"])["images"]
        used_120 = [i for i in records if i["filename"] == "icon-120.png"]
        self.assertEqual(len(used_120), 2)
        self.assertEqual(len([p for p in result if p.endswith(".png")]), 12)

    def test_deterministic_output_and_preserved_theme_ids(self):
        paths = {f"ios/Runner/AlternateAppIcons.xcassets/AppIcon-{t}.appiconset/icon.png": self.source()
                 for t in ("ocean", "midnight")}
        first = ios_app_icon_exports(paths, ["ocean", "midnight"])
        self.assertEqual(first, ios_app_icon_exports(paths, ["ocean", "midnight"]))
        self.assertEqual({p.split("/")[3] for p in first}, {"AppIcon-ocean.appiconset", "AppIcon-midnight.appiconset"})

    def test_rejects_missing_transparent_wrong_size_or_unsafe_sources(self):
        base = "ios/Runner/AlternateAppIcons.xcassets/AppIcon-ocean.appiconset/icon.png"
        cases = [({}, ["ocean"]), ({base: self.source(alpha=0)}, ["ocean"]),
                 ({base: self.source(size=(180, 180))}, ["ocean"]),
                 ({base: self.source()}, ["../ocean"]),
                 ({base: self.source()}, ["ocean", "ocean"]), ({}, [])]
        for sources, names in cases:
            with self.subTest(names=names), self.assertRaises(ValueError):
                ios_app_icon_exports(sources, names)

    def test_all_committed_alternate_catalogs_match_canonical_exports(self):
        from generate_brand_assets import ICONS

        root = Path(__file__).resolve().parents[2]
        catalogs = root / "ios/Runner/AlternateAppIcons.xcassets"
        actual = {p.name.removeprefix("AppIcon-").removesuffix(".appiconset")
                  for p in catalogs.glob("AppIcon-*.appiconset")}
        self.assertEqual(actual, set(ICONS))
        self.assertEqual(len(actual), 23)
        sources = {}
        for theme in ICONS:
            path = f"ios/Runner/AlternateAppIcons.xcassets/AppIcon-{theme}.appiconset/icon.png"
            sources[path] = (root / path).read_bytes()
        for path, expected in ios_app_icon_exports(sources, ICONS).items():
            with self.subTest(path=path):
                committed = (root / path).read_bytes()
                if path.endswith(".json"):
                    # Catalog serialization is canonical and independent of
                    # the host's image-compression libraries.
                    self.assertEqual(committed, expected)
                    continue
                # PNG compression can differ between hosts even with the
                # same Pillow version. Require the exact rendered pixels and
                # color profile, while allowing an equivalent byte encoding.
                with Image.open(io.BytesIO(committed)) as actual_image, \
                        Image.open(io.BytesIO(expected)) as expected_image:
                    self.assertEqual(actual_image.format, "PNG")
                    self.assertEqual(actual_image.size, expected_image.size)
                    self.assertEqual(actual_image.info.get("icc_profile"),
                                     expected_image.info.get("icc_profile"))
                    self.assertEqual(actual_image.convert("RGBA").tobytes(),
                                     expected_image.convert("RGBA").tobytes())


if __name__ == "__main__":
    unittest.main()
