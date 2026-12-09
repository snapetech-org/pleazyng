#!/usr/bin/env python3
"""Exercise the release workflow's ORT cache transport and trust boundaries."""
from __future__ import annotations

import os
from pathlib import Path
import subprocess
import tempfile
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[2]
KEY = "a" * 24


class IosOnnxruntimeCacheWorkflowTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        workflow = yaml.safe_load((ROOT / ".github/workflows/build.yml").read_text())
        cls.job = workflow["jobs"]["build-ios"]
        cls.steps = {step.get("name"): step for step in cls.job["steps"]}
        cls.identify = cls.steps["Identify the pinned iOS speech runtime cache"]
        cls.restore = cls.steps["Restore the pinned iOS speech runtime"]
        cls.stage = cls.steps["Stage the verified iOS speech runtime in local build scratch"]
        cls.persist = cls.steps["Stage the completed iOS speech runtime for persistence"]
        cls.save = cls.steps["Save the verified iOS speech runtime"]

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.workspace = self.base / "workflow-checkout"
        self.workspace.mkdir()
        self.product = self.base / "product"
        self.product.mkdir()
        self.local_build = self.base / "run-one-apfs-build"
        self.local_build.mkdir()
        (self.product / "build").symlink_to(self.local_build, target_is_directory=True)
        self.output = self.base / "outputs"
        self.output.touch()
        self.builder = self.product / "scripts/apple/build_onnxruntime_ios.py"
        self.builder.parent.mkdir(parents=True)
        # The native builder tests cover its real Mach-O/hash verification. Here
        # its read-only interface is a controllable boundary for workflow copies.
        self.builder.write_text(
            "import pathlib,sys\n"
            "root=pathlib.Path('.')\n"
            "if '--cache-key' in sys.argv:\n"
            f" print('{KEY}')\n"
            "elif '--verify-cache' in sys.argv:\n"
            " (root/'verified-call').write_text('called')\n"
            " if (root/'reject-cache').exists():sys.exit(7)\n"
            f" assert (root/'build/ios-onnxruntime-native/{KEY}/build-receipt.json').is_file()\n"
            "else:sys.exit(8)\n"
        )

    def run_step(self, step):
        return subprocess.run(
            ["bash", "-c", step["run"]], cwd=self.product,
            env={**os.environ, "GITHUB_WORKSPACE": str(self.workspace),
                 "APPLE_LOCAL_BUILD_DIR": str(self.local_build),
                 "GITHUB_OUTPUT": str(self.output), "ORT_CACHE_KEY": KEY},
            text=True, capture_output=True,
        )

    def completed_runtime(self):
        output = self.local_build / "ios-onnxruntime-native" / KEY
        (output / "artifact/onnxruntime.framework/Headers").mkdir(parents=True)
        (output / "artifact/onnxruntime.framework/onnxruntime").write_bytes(b"native archive")
        (output / "artifact/onnxruntime.framework/Headers/api.h").write_text("public API")
        (output / "artifact/Notices").mkdir()
        (output / "artifact/Notices/LICENSE").write_text("license")
        (output / "build-receipt.json").write_text('{"completed":true}\n')
        return output

    def test_cache_is_exact_trusted_and_shared_by_release_and_store_archive(self):
        for guard in ("github.repository == 'snapetech-org/pleazyng'",
                      "github.event_name == 'workflow_dispatch'",
                      "github.ref == 'refs/heads/main'"):
            self.assertIn(guard, self.identify["if"])
        self.assertIn("steps.ios-ort-key.outputs.key != ''", self.restore["if"])
        self.assertIn("cache-hit == 'true'", self.stage["if"])
        self.assertIn("verified == 'true'", self.save["if"])
        self.assertIn("!cancelled()", self.persist["if"])
        self.assertEqual(self.restore["with"], self.save["with"])
        inputs = self.restore["with"]
        self.assertNotIn("restore-keys", inputs)
        self.assertTrue(inputs["path"].startswith(".cache/pleazyng-ios-onnxruntime/"))
        self.assertNotIn("run_id", inputs["path"])
        self.assertNotIn("APPLE_LOCAL_BUILD_DIR", inputs["path"])
        self.assertNotIn("github.sha", inputs["key"])
        self.assertNotIn("hashFiles", inputs["key"])
        names = [step.get("name") for step in self.job["steps"]]
        for build in ("Build iOS (no codesign)", "Build signed iOS App Store IPA"):
            self.assertLess(names.index(self.stage["name"]), names.index(build))
            self.assertLess(names.index(build), names.index(self.persist["name"]))
        self.assertLess(names.index(self.save["name"]), names.index("Remove short iOS build workspace"))

    def test_completed_runtime_moves_between_unrelated_ephemeral_build_paths(self):
        output = self.completed_runtime()
        (output / "unrelated-signing-material").write_text("must stay local")
        (output.parent / "downloads").mkdir()
        result = self.run_step(self.persist)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.output.read_text(), "verified=true\n")
        staged = self.workspace / ".cache/pleazyng-ios-onnxruntime" / KEY
        self.assertEqual({p.name for p in staged.iterdir()}, {"artifact", "build-receipt.json"})
        self.assertEqual((staged / "artifact/Notices/LICENSE").read_text(), "license")

        (self.product / "build").unlink()
        self.local_build = self.base / "a-different-run-apfs-build"
        self.local_build.mkdir()
        (self.product / "build").symlink_to(self.local_build, target_is_directory=True)
        result = self.run_step(self.stage)
        self.assertEqual(result.returncode, 0, result.stderr)
        restored = self.local_build / "ios-onnxruntime-native" / KEY
        self.assertEqual({p.name for p in restored.iterdir()}, {"artifact", "build-receipt.json"})
        self.assertEqual((restored / "artifact/onnxruntime.framework/onnxruntime").read_bytes(), b"native archive")
        self.assertEqual((restored / "build-receipt.json").read_bytes(), (output / "build-receipt.json").read_bytes())

    def test_failed_native_verification_never_marks_cache_saveable(self):
        self.completed_runtime()
        (self.product / "reject-cache").touch()
        result = self.run_step(self.persist)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.output.read_text(), "")
        self.assertFalse((self.workspace / ".cache/pleazyng-ios-onnxruntime").exists())

    def test_incomplete_native_build_is_not_saved(self):
        result = self.run_step(self.persist)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.output.read_text(), "")
        self.assertFalse((self.product / "verified-call").exists())

    def test_key_comes_from_builder_and_old_frozen_releases_skip_cache(self):
        result = self.run_step(self.identify)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.output.read_text(), f"key={KEY}\n")
        self.output.write_text("")
        self.builder.unlink()
        result = self.run_step(self.identify)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.output.read_text(), "")


if __name__ == "__main__":
    unittest.main()
