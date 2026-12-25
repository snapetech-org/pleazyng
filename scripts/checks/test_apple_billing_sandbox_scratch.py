#!/usr/bin/env python3
"""Check ownership, retention, and cleanup for Apple billing sandbox scratch."""

import importlib.util
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
STORES = ROOT / "scripts/stores"
sys.path.insert(0, str(STORES))
spec = importlib.util.spec_from_file_location(
    "apple_billing_sandbox_scratch", STORES / "apple_billing_sandbox_scratch.py")
scratch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(scratch)


class BillingSandboxScratchTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        scratch.NFS_RUNS_ROOT = self.root
        self.run_id = "12345"
        self.attempt = "2"
        self.sha = "a" * 40
        self.task_root, self.owner_file, self.retained_root = scratch.task_paths(
            self.run_id, self.attempt)
        self.task_root.mkdir(mode=0o700)
        self.owner_file.write_text(
            f"run_id={self.run_id}\nrun_attempt={self.attempt}\njob=build\nsha={self.sha}\n"
            f"scratch_mode=nfs-derived-data\ntask_root={self.task_root}\n",
            encoding="utf-8",
        )
        self.owner_file.chmod(0o600)
        self.addCleanup(setattr, scratch, "NFS_RUNS_ROOT", Path("/Volumes/p/runs"))

    def add_build_output(self):
        output = self.task_root / "signed-simulator-app"
        output.mkdir(mode=0o700)
        (output / "Pleazyng.app").mkdir()
        (output / "build-receipt.json").write_text(json.dumps({
            "source_sha": self.sha,
            "workflow_run_id": self.run_id,
            "bundle_id": "org.snapetech.pleazyng",
        }), encoding="utf-8")
        evidence = output / "apple-tip-localtest"
        evidence.mkdir(mode=0o700)
        record = {
            "environment": "LOCALTEST",
            "appUIFlowTested": False,
            "workerVerificationTested": False,
            "queriedProducts": [
                {"productID": product["product_id"], "productType": "consumable",
                 "displayPrice": f"${product['display_price_localtest']}"}
                for product in scratch.apple_tip_localtest.TIP_PRODUCTS
            ],
            "createdTransactions": [
                {"productID": product["product_id"], "productType": "consumable",
                 "state": "purchased", "transactionID": str(index)}
                for index, product in enumerate(scratch.apple_tip_localtest.TIP_PRODUCTS, start=1)
            ],
            "allLocalTestTransactions": [
                {"productID": product["product_id"], "state": "purchased"}
                for product in scratch.apple_tip_localtest.TIP_PRODUCTS
            ],
        }
        record_path = evidence / "tip-storekit-localtest-record.json"
        record_path.write_text(json.dumps(record), encoding="utf-8")
        catalog = scratch.apple_tip_localtest.TIP_PRODUCTS
        transaction_evidence = scratch.apple_tip_localtest.verify_tip_localtest_record(record, catalog)
        (evidence / "apple-tip-localtest-provenance.json").write_text(json.dumps({
            "environment": "LOCALTEST",
            "product_source_sha": self.sha,
            "workflow_run_id": self.run_id,
            "workflow_run_attempt": self.attempt,
            "product_bundle_id": "org.snapetech.pleazyng",
            "record_attachment": record_path.name,
            "record_attachment_sha256": scratch.apple_tip_localtest.sha256_file(record_path),
            "transaction_evidence": transaction_evidence,
        }), encoding="utf-8")
        return output

    def test_finish_retains_exact_app_and_removes_define_and_caches(self):
        output = self.add_build_output()
        defines = self.task_root / "billing-defines.json"
        defines.write_text("sandbox input", encoding="utf-8")
        defines.chmod(0o600)
        for name in ("tmp", "pub-cache"):
            (self.task_root / name).mkdir(mode=0o700)
            (self.task_root / name / "cache").write_text("disposable", encoding="utf-8")

        with patch.object(scratch.sys, "platform", "darwin"), patch.object(
                scratch.subprocess, "check_output", return_value=(
                    f"{scratch.NFS_SOURCE} on /Volumes/p (nfs, rw)\n")), patch.object(
                scratch, "NFS_RUNS_ROOT", self.root):
            retained = scratch.finish(self.run_id, self.attempt, self.sha, retain_app=True)

        self.assertEqual(retained, self.retained_root)
        self.assertFalse(defines.exists())
        self.assertFalse((self.task_root / "tmp").exists())
        self.assertFalse((self.task_root / "pub-cache").exists())
        self.assertFalse(output.exists())
        self.assertTrue((retained / "Pleazyng.app").is_dir())

    def test_finish_without_a_successful_build_preserves_diagnostics_only(self):
        (self.task_root / "billing-defines.json").write_text("temporary", encoding="utf-8")
        api_key = self.task_root / "AuthKey_ABCDEFGHIJ.p8"
        api_key.write_text("temporary private key", encoding="utf-8")
        api_key.chmod(0o600)
        (self.task_root / "tmp").mkdir(mode=0o700)
        diagnostic = self.task_root / "xcodebuild.log"
        diagnostic.write_text("failure details", encoding="utf-8")

        with patch.object(scratch.sys, "platform", "darwin"), patch.object(
                scratch.subprocess, "check_output", return_value=(
                    f"{scratch.NFS_SOURCE} on /Volumes/p (nfs, rw)\n")), patch.object(
                scratch, "NFS_RUNS_ROOT", self.root):
            retained = scratch.finish(self.run_id, self.attempt, self.sha, retain_app=False)

        self.assertIsNone(retained)
        self.assertFalse((self.task_root / "billing-defines.json").exists())
        self.assertFalse(api_key.exists())
        self.assertFalse((self.task_root / "tmp").exists())
        self.assertEqual(diagnostic.read_text(encoding="utf-8"), "failure details")

    def test_finish_rejects_a_mismatched_owner_record_without_deleting_data(self):
        secret = self.task_root / "billing-defines.json"
        secret.write_text("keep", encoding="utf-8")
        self.owner_file.write_text("run_id=other\n", encoding="utf-8")
        with patch.object(scratch.sys, "platform", "darwin"), patch.object(
                scratch.subprocess, "check_output", return_value=(
                    f"{scratch.NFS_SOURCE} on /Volumes/p (nfs, rw)\n")), patch.object(
                scratch, "NFS_RUNS_ROOT", self.root):
            with self.assertRaisesRegex(scratch.BuildError, "does not match"):
                scratch.finish(self.run_id, self.attempt, self.sha, retain_app=False)
        self.assertEqual(secret.read_text(encoding="utf-8"), "keep")

    def prepare_retained_output(self):
        output = self.add_build_output()
        os.rename(output, self.retained_root)

    def test_discard_checks_mount_and_owner_before_removal(self):
        self.prepare_retained_output()
        lsof = self.root / "lsof"
        lsof.write_text("test stub", encoding="utf-8")
        with patch.object(scratch, "LSOF", lsof), patch.object(
                scratch.sys, "platform", "darwin"), patch.object(
                scratch.subprocess, "check_output", return_value=(
                    f"{scratch.NFS_SOURCE} on /Volumes/p (nfs, rw)\n")), patch.object(
                scratch.subprocess, "run", return_value=SimpleNamespace(returncode=1, stdout="", stderr="")), patch.object(
                scratch, "NFS_RUNS_ROOT", self.root):
            scratch.discard(self.run_id, self.attempt, self.sha)
        self.assertFalse(self.retained_root.exists())

    def test_discard_refuses_an_unverified_mount(self):
        self.prepare_retained_output()
        with patch.object(scratch.sys, "platform", "darwin"), patch.object(
                scratch.subprocess, "check_output", return_value="other:/export on /Volumes/p (nfs, rw)\n"), patch.object(
                scratch, "NFS_RUNS_ROOT", self.root):
            with self.assertRaisesRegex(scratch.BuildError, "verified kspld0 NFS export"):
                scratch.discard(self.run_id, self.attempt, self.sha)
        self.assertTrue(self.retained_root.exists())


if __name__ == "__main__":
    unittest.main()
