import contextlib
import io
import json
from pathlib import Path
import plistlib
import tempfile
import unittest
import warnings
import zipfile

from report_app_size import build_report, compare_reports, main, parse_thinning_report


class AppSizeReportTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)

    def tearDown(self):
        self.temporary.cleanup()

    def ipa(self, name="app.ipa", extra=None):
        path = self.root / name
        files = {
            "Payload/Pleazyng.app/Info.plist": plistlib.dumps({"CFBundleVersion": "214", "CFBundleShortVersionString": "3.0.52"}),
            "Payload/Pleazyng.app/Pleazyng": b"\xcf\xfa\xed\xfe" + b"CODE" * 1024,
            "Payload/Pleazyng.app/Assets.car": b"CATALOG" * 2048,
            "Payload/Pleazyng.app/Frameworks/App.framework/flutter_assets/assets/a.png": b"LOGO" * 1024,
            "Payload/Pleazyng.app/Frameworks/App.framework/flutter_assets/assets/b.png": b"LOGO" * 1024,
            "Payload/Pleazyng.app/Frameworks/App.framework/flutter_assets/packages/flutter_whisper_ggml/assets/web/flutter_whisper.wasm": b"WEB" * 2048,
            "Symbols/external.symbols": b"DEBUG" * 9000,
        }
        files.update(extra or {})
        with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            for filename, data in files.items():
                archive.writestr(filename, data)
        return path

    def test_ipa_separates_payload_symbols_and_compressed_upload_sizes(self):
        path = self.ipa()
        report = build_report(path)
        with zipfile.ZipFile(path) as archive:
            payload = [i for i in archive.infolist() if i.filename.startswith("Payload/")]
            self.assertEqual(report["summary"]["payload_bytes"], sum(i.file_size for i in payload))
            self.assertEqual(report["summary"]["payload_compressed_bytes"], sum(i.compress_size for i in payload))
        self.assertEqual(report["outside_app"]["bytes"], 45000)
        self.assertFalse(report["app_store_download_verified"])
        self.assertEqual(report["upload_file_bytes"], path.stat().st_size)
        self.assertEqual(report["app"]["CFBundleVersion"], "214")
        self.assertEqual(report["summary"]["categories"]["native_irrelevant_web_assets"]["bytes"], 6144)
        self.assertEqual(report["summary"]["categories"]["executable_code"]["bytes"], 4100)

    def test_exact_duplicate_resources_report_only_redundant_copies(self):
        report = build_report(self.ipa())
        duplicate = report["duplicate_resources"][0]
        self.assertEqual(duplicate["redundant_bytes"], 4096)
        self.assertEqual(len(duplicate["paths"]), 2)
        self.assertTrue(all(path.endswith(("a.png", "b.png")) for path in duplicate["paths"]))

    def test_packed_fonts_remain_in_the_font_category(self):
        prefix = "Payload/Pleazyng.app/Frameworks/App.framework/flutter_assets/assets/"
        report = build_report(self.ipa(extra={prefix + "unicode.ttf.xz": b"packed font fixture"}))
        self.assertEqual(report["summary"]["categories"]["flutter_fonts"]["bytes"], 19)

    def test_native_diagnostics_are_attached_without_changing_package_totals(self):
        from test_macho_size import macho
        report = build_report(self.ipa(extra={"Payload/Pleazyng.app/Pleazyng": macho()}))
        self.assertEqual(report["native_code"]["summary"]["parsed_files"], 1)
        self.assertEqual(report["native_code"]["summary"]["declared_encryption_range_bytes"], 65536)
        self.assertEqual(report["native_code"]["summary"]["currently_encrypted_bytes"], 0)
        self.assertEqual(report["native_code"]["images"][0]["path"], "Pleazyng")
        self.assertFalse(report["app_store_download_verified"])

    def test_unsupported_native_image_is_explicit_without_losing_measured_bytes(self):
        report = build_report(self.ipa())
        self.assertEqual(report["native_code"]["summary"]["unparsed_files"], 1)
        self.assertEqual(report["native_code"]["unparsed_images"][0]["path"], "Pleazyng")
        self.assertEqual(report["summary"]["categories"]["executable_code"]["bytes"], 4100)

    def test_directory_has_no_invented_download_estimate_or_symlink_duplication(self):
        app = self.root / "Pleazyng.app"
        app.mkdir()
        (app / "resource").write_bytes(b"x" * 8000)
        (app / "alias").symlink_to("resource")
        report = build_report(app)
        self.assertEqual(report["summary"]["payload_bytes"], 8000)
        self.assertIsNone(report["summary"]["payload_compressed_bytes"])
        self.assertIsNone(report["upload_file_bytes"])
        self.assertFalse(report["app_store_download_verified"])

    def test_baseline_delta_counts_added_and_removed_components(self):
        before = build_report(self.ipa("old.ipa"))
        after = build_report(self.ipa("new.ipa", {"Payload/Pleazyng.app/new.dat": b"NEW" * 1000}), before)
        self.assertEqual(after["comparison"]["payload_bytes_delta"], 3000)
        self.assertIn({"component": "new.dat", "bytes_delta": 3000,
                       "compressed_bytes_delta": after["summary"]["components"]["new.dat"]["compressed_bytes"]},
                      after["comparison"]["components"])
        reverse = compare_reports(after, before)
        self.assertEqual(reverse["payload_bytes_delta"], -3000)
        with self.assertRaises(ValueError):
            compare_reports({**before, "format": "app"}, after)

    def test_refuses_unsafe_duplicate_or_ambiguous_archive_paths(self):
        for names in [["Payload/A.app/a", "../outside"], ["Payload/A.app/a", "Payload/B.app/b"],
                      ["Payload/A.app/a", "Payload/A.app/a"]]:
            path = self.root / "bad.ipa"
            with warnings.catch_warnings(), zipfile.ZipFile(path, "w") as archive:
                warnings.simplefilter("ignore", UserWarning)
                for name in names:
                    archive.writestr(name, b"data")
            with self.subTest(names=names), self.assertRaises(ValueError):
                build_report(path)

    def test_thinning_parser_uses_app_and_resource_download_with_units(self):
        text = """Variant: phone.ipa
Supported variant descriptors: [device: iPhone17,1, os-version: 26.0]
App + On Demand Resources size: 195.2 MB compressed, 500 MB uncompressed
App size: 190.1 MB compressed, 490 MB uncompressed
On Demand Resources size: 5.1 MB compressed, 10 MB uncompressed
Variant: tablet.ipa
App size: 180.5 MiB compressed, 420 MiB uncompressed
"""
        variants = parse_thinning_report(text)
        self.assertEqual(variants[0]["app_and_resources_compressed_bytes"], 195200000)
        self.assertEqual(variants[1]["app_compressed_bytes"], 189267968)
        self.assertIn("iPhone17,1", variants[0]["descriptors"])

    def test_thinning_parser_fails_closed_on_incomplete_or_duplicate_variants(self):
        for text in ["", "App size: 190 MB compressed", "Variant: phone.ipa\n",
                     "Variant: phone.ipa\nApp size: 190 MB compressed\nVariant: phone.ipa\nApp size: 190 MB compressed",
                     "Variant: phone.ipa\nApp size: 190 MB compressed\nApp size: 185 MB compressed"]:
            with self.subTest(text=text), self.assertRaises(ValueError):
                parse_thinning_report(text)

    def invoke(self, args):
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            return main(args)

    def test_cli_budget_requires_thinning_report_and_writes_failed_estimate(self):
        path = self.ipa()
        output = self.root / "report.json"
        args = ["--input", str(path), "--output", str(output), "--max-download-bytes", "195000000"]
        self.assertEqual(self.invoke(args), 1)
        self.assertFalse(output.exists())
        thinning = self.root / "App Thinning Size Report.txt"
        thinning.write_text("Variant: phone.ipa\nApp size: 195.1 MB compressed, 400 MB uncompressed\n")
        self.assertEqual(self.invoke(args + ["--app-thinning-report", str(thinning)]), 2)
        report = json.loads(output.read_text())
        self.assertFalse(report["xcode_thinning_estimate"]["within_budget"])
        self.assertFalse(report["app_store_download_verified"])
        thinning.write_text("Variant: phone.ipa\nApp size: 194 MB compressed, 400 MB uncompressed\n")
        self.assertEqual(self.invoke(args + ["--app-thinning-report", str(thinning)]), 0)

    def test_cli_refuses_to_modify_input_baseline_or_app_bundle(self):
        path = self.ipa()
        original = path.read_bytes()
        self.assertEqual(self.invoke(["--input", str(path), "--output", str(path)]), 1)
        self.assertEqual(path.read_bytes(), original)
        baseline = self.root / "baseline.json"
        baseline.write_text(json.dumps(build_report(path)))
        original_baseline = baseline.read_bytes()
        self.assertEqual(self.invoke(["--input", str(path), "--baseline", str(baseline), "--output", str(baseline)]), 1)
        self.assertEqual(baseline.read_bytes(), original_baseline)
        app = self.root / "Pleazyng.app"
        app.mkdir()
        self.assertEqual(self.invoke(["--input", str(app), "--output", str(app / "report.json")]), 1)


if __name__ == "__main__":
    unittest.main()
