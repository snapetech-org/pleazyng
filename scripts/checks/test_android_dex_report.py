import contextlib
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile

SPEC = importlib.util.spec_from_file_location("android_dex_report", Path(__file__).resolve().parents[1] / "android_dex_report.py")
report = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(report)


class DexReportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def bundle(self, entries=None, stats=None, version="9.3.16", metadata=True, options=None):
        entries = entries or {"base/dex/classes.dex": b"x" * report.APP_DEX_THRESHOLD}
        data = {
            "version": version,
            "stats": stats if stats is not None else {
                "noShrinkingPercentage": 20.0,
                "noOptimizationPercentage": 10.0,
                "noObfuscationPercentage": 5.0,
            },
            "options": options or {},
            "dexFiles": [
                {"checksum": hashlib.sha256(content).hexdigest(), "sizeInBytes": len(content)}
                for name, content in entries.items() if report.DEX_PATH.fullmatch(name)
            ],
        }
        if isinstance(metadata, dict):
            data.update(metadata)
        path = self.root / "play.aab"
        with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            for name, content in entries.items():
                archive.writestr(name, content)
            if metadata is not False:
                archive.writestr(report.METADATA_PATH, json.dumps(data))
        return path

    def test_uncompressed_dex_all_modules_and_three_separate_scores(self):
        path = self.bundle({"base/dex/classes.dex": b"a" * 6_000_000,
                            "feature/dex/classes2.dex": b"b" * 5_000_000,
                            "base/lib/arm64-v8a/libapp.so": b"n" * 400,
                            "base/assets/example.dex": b"asset"})
        result, _ = report.analyze(path)
        self.assertLess(path.stat().st_size, 100_000)
        self.assertEqual(result["uncompressedDexSizeBytes"], 11_000_000)
        self.assertEqual(result["status"], "pass")
        self.assertEqual(result["r8DexChecksumStatus"], "exact-match")
        self.assertEqual([x["percent"] for x in result["metrics"].values()], [80, 90, 95])

    def test_feature_split_checksum_records_are_included(self):
        path = self.bundle({"base/dex/classes.dex": b"base", "feature/dex/classes.dex": b"feature"}, metadata={
            "dexFiles": [{"checksum": hashlib.sha256(b"base").hexdigest(), "sizeInBytes": 4}],
            "featureSplits": {"feature": {"dexFiles": [
                {"checksum": hashlib.sha256(b"feature").hexdigest(), "sizeInBytes": 7}]}}
        })
        result, _ = report.analyze(path)
        self.assertEqual(result["r8DexChecksumStatus"], "exact-match")

    def test_exact_boundary_applies_and_a_single_low_score_fails(self):
        path = self.bundle(stats={"noShrinkingPercentage": 75, "noOptimizationPercentage": 75.01,
                                  "noObfuscationPercentage": 0})
        result, _ = report.analyze(path)
        self.assertTrue(result["thresholdApplies"])
        self.assertEqual(result["metrics"]["shrinking"]["status"], "pass")
        self.assertEqual(result["status"], "fail")
        result, _ = report.analyze(self.bundle(stats={"noOptimizationPercentage": 75.00001}))
        self.assertEqual(result["metrics"]["optimization"]["status"], "fail")

    def test_small_artifact_has_no_app_gate_even_with_low_scores(self):
        result, _ = report.analyze(self.bundle({"base/dex/classes.dex": b"small"},
                                               stats={"noShrinkingPercentage": 100}))
        self.assertFalse(result["thresholdApplies"])
        self.assertEqual(result["status"], "below-dex-threshold")

    def test_missing_metadata_is_unknown(self):
        result, _ = report.analyze(self.bundle(metadata=False))
        self.assertEqual(result["status"], "unknown")
        self.assertTrue(all(x["percent"] is None for x in result["metrics"].values()))

    def test_partial_statistics_remain_unknown_but_known_failure_is_actionable(self):
        result, _ = report.analyze(self.bundle(stats={"noObfuscationPercentage": 5}))
        self.assertEqual(result["status"], "unknown")
        self.assertEqual(result["metrics"]["obfuscation"]["percent"], 95)
        result, _ = report.analyze(self.bundle(stats={"noObfuscationPercentage": 99}))
        self.assertEqual(result["status"], "fail")

    def test_stale_metadata_never_claims_a_score(self):
        result, _ = report.analyze(self.bundle(metadata={"dexFiles": [{"checksum": "0" * 64,
                                                                      "sizeInBytes": report.APP_DEX_THRESHOLD}]}))
        self.assertEqual(result["status"], "unknown")
        self.assertEqual(result["r8DexChecksumStatus"], "mismatch")

    def test_unsupported_overflow_versions_are_unknown(self):
        for version in ["8.9.99", "8.10.32", "8.11.22", "8.12.18", "8.13.3", "unknown"]:
            with self.subTest(version=version):
                self.assertFalse(report.reliable_version(version))
        for version in ["8.10.33", "8.11.23", "8.12.19", "8.13.4", "9.3.16"]:
            self.assertTrue(report.reliable_version(version))
        result, _ = report.analyze(self.bundle(version="8.13.3"))
        self.assertEqual(result["status"], "unknown")

    def test_invalid_values_are_unknown(self):
        for value in [True, "0.5", -1, 101, 10 ** 400, float("nan"), float("inf")]:
            with self.subTest(value=value):
                result, _ = report.analyze(self.bundle(stats={"noOptimizationPercentage": value}))
                self.assertIsNone(result["metrics"]["optimization"]["percent"])

    def test_malformed_optimizer_flags_never_claim_passing_coverage(self):
        for value in ["false", "true", 0, 1, None, {}, []]:
            with self.subTest(value=value):
                result, _ = report.analyze(self.bundle(options={"isOptimizationsEnabled": value}))
                self.assertEqual(result["status"], "unknown")
                self.assertIsNone(result["metrics"]["optimization"]["percent"])
        result, _ = report.analyze(self.bundle(metadata={"options": "disabled"}))
        self.assertEqual(result["status"], "unknown")
        self.assertTrue(all(item["percent"] is None for item in result["metrics"].values()))

    def test_duplicate_json_fields_are_unknown_instead_of_last_value_wins(self):
        path = self.bundle()
        with zipfile.ZipFile(path) as source:
            entries = {name: source.read(name) for name in source.namelist()}
        raw = entries[report.METADATA_PATH].decode()
        entries[report.METADATA_PATH] = raw.replace('"noOptimizationPercentage": 10.0',
                                                  '"noOptimizationPercentage": 99, "noOptimizationPercentage": 10').encode()
        with zipfile.ZipFile(path, "w") as target:
            for name, value in entries.items():
                target.writestr(name, value)
        result, _ = report.analyze(path)
        self.assertEqual(result["status"], "unknown")
        self.assertIn("duplicate JSON field", " ".join(result["warnings"]))

    def test_deep_metadata_does_not_abort_diagnostic_output(self):
        for depth in [report.MAX_METADATA_DEPTH + 1, 1500]:
            with self.subTest(depth=depth):
                path = self.bundle()
                with zipfile.ZipFile(path) as source:
                    entries = {name: source.read(name) for name in source.namelist()}
                raw = entries[report.METADATA_PATH].decode()
                entries[report.METADATA_PATH] = (raw[:-1] + ',"unexpected":' + '[' * depth + '0' + ']' * depth + '}').encode()
                with zipfile.ZipFile(path, "w") as target:
                    for name, value in entries.items():
                        target.writestr(name, value)
                output = self.root / f"deep-{depth}"
                with contextlib.redirect_stdout(io.StringIO()):
                    code = report.main([str(path), "--output-dir", str(output), "--enforce"])
                self.assertEqual(code, 0)
                result = json.loads((output / "dex-report.json").read_text())
                self.assertEqual(result["status"], "unknown")
                self.assertTrue(result["warnings"])

    def test_excessive_version_string_is_unknown_without_integer_conversion(self):
        result, _ = report.analyze(self.bundle(version="9" * 5000 + ".3.16"))
        self.assertEqual(result["status"], "unknown")

    def test_disabled_optimizer_cannot_report_positive_coverage(self):
        result, _ = report.analyze(self.bundle(options={"isObfuscationEnabled": False}))
        self.assertEqual(result["metrics"]["obfuscation"]["percent"], 0)
        self.assertEqual(result["status"], "fail")

    def test_enforcement_writes_diagnostics_before_failure(self):
        path = self.bundle(stats={"noObfuscationPercentage": 100})
        mapping = self.root / "mapping"
        mapping.mkdir()
        (mapping / "mapping.txt").write_text("Class -> a:\n")
        output = self.root / "reports"
        summary = self.root / "step-summary.md"
        summary.write_text("Earlier step\n\n")
        with contextlib.redirect_stdout(io.StringIO()):
            code = report.main([str(path), "--output-dir", str(output), "--mapping-dir", str(mapping),
                                "--summary", str(summary), "--enforce"])
        self.assertEqual(code, 1)
        self.assertEqual(json.loads((output / "dex-report.json").read_text())["status"], "fail")
        self.assertTrue((output / "r8.json").is_file())
        self.assertEqual((output / "mapping.txt").read_text(), "Class -> a:\n")
        self.assertTrue(summary.read_text().startswith("Earlier step\n\n## DEX optimization"))
        self.assertIn("Status: **fail**", summary.read_text())

    def test_unknown_metadata_does_not_invent_a_failure(self):
        path = self.bundle(metadata=False)
        with contextlib.redirect_stdout(io.StringIO()):
            code = report.main([str(path), "--output-dir", str(self.root / "report"), "--enforce"])
        self.assertEqual(code, 0)

    def test_duplicate_entries_are_rejected(self):
        path = self.bundle()
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(path, "a") as archive:
                archive.writestr("base/dex/classes.dex", b"replacement")
        with self.assertRaisesRegex(ValueError, "duplicate"):
            report.analyze(path)


if __name__ == "__main__":
    unittest.main()
