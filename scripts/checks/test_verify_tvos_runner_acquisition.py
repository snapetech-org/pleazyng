#!/usr/bin/env python3
"""Regression tests for narrow hosted Apple allocation recovery evidence."""

import sys
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

from verify_tvos_runner_acquisition import (  # noqa: E402
    RunnerAcquisitionError,
    verify_unacquired_hosted_apple_run,
    verify_unacquired_hosted_tvos_run,
)


class HostedAppleRunnerAcquisitionTests(unittest.TestCase):
    def setUp(self):
        self.run = {
            "id": 42,
            "event": "workflow_dispatch",
            "head_branch": "main",
            "head_repository": {"full_name": "snapetech-org/pleazyng"},
            "path": ".github/workflows/build.yml@refs/heads/main",
            "status": "completed",
            "conclusion": "failure",
            "head_sha": "a" * 40,
            "display_title": "action:release:pool:private:tag:v3.0.0",
            "run_attempt": 2,
        }
        self.jobs = {
            "total_count": 3,
            "jobs": [
                {"id": 51, "name": "Validate release request", "status": "completed", "conclusion": "success"},
                {"id": 52, "name": "Build tvOS developer package (arm64)",
                 "status": "completed", "conclusion": "cancelled", "labels": ["macos-26"],
                 "runner_id": 0, "runner_name": "", "steps": [],
                 "check_run_url": "https://api.github.com/repos/snapetech-org/pleazyng/check-runs/52"},
                {"id": 53, "name": "create-release", "status": "completed", "conclusion": "skipped"},
            ],
        }
        self.annotations = {
            52: [{
                "annotation_level": "failure",
                "message": "The job was not acquired by Runner of type hosted even after multiple attempts",
            }],
        }

    def verify(self, action="release", **kwargs):
        with patch("verify_tvos_runner_acquisition.gh_api", side_effect=self.api_for_test()):
            return verify_unacquired_hosted_apple_run(
                42, "a" * 40, "3.0.0", action=action, **kwargs
            )

    def api_for_test(self):
        def api(path):
            if path.endswith("/actions/runs/42"):
                return self.run
            if "/check-runs/" in path:
                check_run_id = int(path.split("/check-runs/", 1)[1].split("/", 1)[0])
                return self.annotations.get(check_run_id, [])
            return self.jobs
        return api

    def test_accepts_only_confirmed_no_runner_cancellation(self):
        proof = self.verify()
        self.assertEqual(proof["apple_job_id"], 52)
        self.assertEqual(proof["runner_id"], 0)
        self.assertFalse(proof["requires_full_matrix_retry"])
        self.assertEqual(proof["steps"], 0)

    def test_rejects_an_assigned_runner(self):
        self.jobs["jobs"][1]["runner_id"] = 123
        self.jobs["jobs"][1]["runner_name"] = "macos-hosted-1"
        with self.assertRaisesRegex(RunnerAcquisitionError, "not proven canceled"):
            self.verify()

    def test_rejects_a_job_that_started_steps(self):
        self.jobs["jobs"][1]["steps"] = [{"name": "Set up job", "conclusion": "success"}]
        with self.assertRaisesRegex(RunnerAcquisitionError, "not proven canceled"):
            self.verify()

    def test_accepts_current_xcode_27_hosted_label(self):
        self.jobs["jobs"][1]["labels"] = ["xcode-27"]
        self.assertEqual(self.verify()["labels"], ["xcode-27"])

    def test_accepts_annotated_unacquired_macos_native_reliability_job(self):
        job = self.jobs["jobs"][1]
        job.update({
            "id": 54,
            "name": "Release CI / Apple native reliability (macOS)",
            "labels": ["xcode-27"],
            "check_run_url": "https://api.github.com/repos/snapetech-org/pleazyng/check-runs/54",
        })
        self.annotations[54] = list(self.annotations[52])

        proof = self.verify()

        self.assertEqual(proof["apple_job_id"], 54)
        self.assertEqual(proof["apple_job_name"], "Release CI / Apple native reliability (macOS)")
        self.assertEqual(proof["unacquired_apple_job_ids"], [54])

    def test_accepts_annotated_unacquired_intel_rosetta_qualification(self):
        self.run.update({
            "conclusion": "cancelled",
            "display_title": "action:release:pool:hybrid:tag:v3.0.0",
        })
        job = self.jobs["jobs"][1]
        job.update({
            "id": 54,
            "name": "Intel macOS isolation under Rosetta",
            "labels": ["xcode-27"],
            "check_run_url": "https://api.github.com/repos/snapetech-org/pleazyng/check-runs/54",
        })
        self.annotations[54] = list(self.annotations[52])
        self.jobs["jobs"].append({
            "id": 57, "name": "Build Windows (x64)", "status": "completed",
            "conclusion": "cancelled", "runner_id": 123, "runner_name": "windows-hosted",
            "steps": [{"name": "Build Windows", "conclusion": "cancelled"}],
        })
        self.jobs["total_count"] = len(self.jobs["jobs"])

        proof = self.verify(candidate_ref=f"v3.0.0-candidate.{'a' * 40}")

        self.assertEqual(proof["apple_job_id"], 54)
        self.assertEqual(proof["apple_job_name"], "Intel macOS isolation under Rosetta")
        self.assertEqual(proof["labels"], ["xcode-27"])
        self.assertTrue(proof["requires_full_matrix_retry"])

    def test_legacy_tvos_helper_keeps_its_narrow_job_scope(self):
        job = self.jobs["jobs"][1]
        job.update({
            "id": 54,
            "name": "Release CI / Apple native reliability (macOS)",
            "check_run_url": "https://api.github.com/repos/snapetech-org/pleazyng/check-runs/54",
        })
        self.annotations[54] = list(self.annotations[52])
        with patch("verify_tvos_runner_acquisition.gh_api", side_effect=self.api_for_test()):
            with self.assertRaisesRegex(RunnerAcquisitionError, "tvOS was not proven"):
                verify_unacquired_hosted_tvos_run(42, "a" * 40, "3.0.0", action="release")

    def test_rejects_unassigned_job_without_hosted_acquisition_annotation(self):
        self.annotations[52] = []
        with self.assertRaisesRegex(RunnerAcquisitionError, "did not annotate hosted runner-acquisition failure"):
            self.verify()

    def test_rejects_other_failed_jobs(self):
        self.jobs["jobs"][0]["conclusion"] = "failure"
        with self.assertRaisesRegex(RunnerAcquisitionError, "other incomplete or failed jobs"):
            self.verify()

    def test_rejects_an_incomplete_job_inventory(self):
        self.jobs["total_count"] = 4
        with self.assertRaisesRegex(RunnerAcquisitionError, "inventory is incomplete"):
            self.verify()

    def test_candidate_retry_requires_candidate_title(self):
        self.run["display_title"] = "action:build:pool:private:mode:release:version:3.0.0"
        proof = self.verify(action="build")
        self.assertEqual(proof["action"], "build")

    def test_frozen_candidate_recovery_accepts_hybrid_root_and_operator_cancelled_matrix(self):
        self.run.update({
            "conclusion": "cancelled",
            "display_title": "action:release:pool:hybrid:tag:v3.0.0",
        })
        self.jobs["jobs"].extend([
            {"id": 54, "name": "Release CI / Apple native reliability (tvOS)",
             "status": "completed", "conclusion": "cancelled", "labels": ["macos-26"],
             "runner_id": 0, "runner_name": "", "steps": [],
             "check_run_url": "https://api.github.com/repos/snapetech-org/pleazyng/check-runs/54"},
            {"id": 56, "name": "Release CI / Flutter unit and widget tests (1/3)",
             "status": "completed", "conclusion": "cancelled", "steps": []},
            {"id": 55, "name": "Release CI / Unit Tests", "status": "completed",
             "conclusion": "failure", "steps":[
                 {"name": "Set up job", "conclusion": "success"},
                 {"name": "Run test \"$SHARDS\" = success && test \"$EXTRAS\" = success && test \"$BROWSER\" = success",
                  "conclusion": "failure"},
             ]},
        ])
        self.annotations[54] = list(self.annotations[52])
        self.jobs["total_count"] = len(self.jobs["jobs"])

        proof = self.verify(candidate_ref=f"v3.0.0-candidate.{'a' * 40}")

        self.assertEqual(proof["source_sha"], "a" * 40)
        self.assertEqual(proof["apple_job_id"], 54)
        self.assertEqual(proof["apple_job_name"], "Release CI / Apple native reliability (tvOS)")
        self.assertTrue(proof["requires_full_matrix_retry"])

    def test_canceled_root_may_leave_unstarted_apple_jobs_queued_and_requires_full_retry(self):
        self.run.update({
            "conclusion": "cancelled",
            "display_title": "action:release:pool:hybrid:tag:v3.0.0",
        })
        self.jobs["jobs"].extend([
            {"id": 54, "name": "build-macos", "status": "queued", "conclusion": None,
             "labels": ["xcode-27"], "runner_id": 0, "runner_name": "", "steps": []},
            {"id": 55, "name": "build-ios", "status": "pending", "conclusion": None,
             "labels": ["xcode-27"], "runner_id": None, "runner_name": None, "steps": []},
            {"id": 56, "name": "Release CI / Apple native reliability (macOS)",
             "status": "pending", "conclusion": None, "labels": ["xcode-27"],
             "runner_id": None, "runner_name": None, "steps": []},
        ])
        self.jobs["total_count"] = len(self.jobs["jobs"])

        proof = self.verify(candidate_ref=f"v3.0.0-candidate.{'a' * 40}")

        self.assertEqual(proof["apple_job_name"], "Build tvOS developer package (arm64)")
        self.assertTrue(proof["requires_full_matrix_retry"])

    def test_candidate_version_and_source_are_bound_before_retry(self):
        with self.assertRaisesRegex(RunnerAcquisitionError, "candidate and source SHA disagree"):
            self.verify(candidate_ref=f"v3.0.0-candidate.{'b' * 40}")

    def test_canceled_source_with_a_real_platform_failure_is_rejected(self):
        self.run["conclusion"] = "cancelled"
        self.jobs["jobs"].append({
            "id": 54, "name": "Build Windows (x64)", "status": "completed",
            "conclusion": "failure", "runner_id": 123, "runner_name": "windows-hosted",
            "steps": [{"name": "Build package", "conclusion": "failure"}],
        })
        self.jobs["total_count"] = len(self.jobs["jobs"])
        with self.assertRaisesRegex(RunnerAcquisitionError, "other incomplete or failed jobs"):
            self.verify()

    def test_canceled_required_non_apple_output_forces_full_matrix_retry(self):
        self.run["conclusion"] = "cancelled"
        self.jobs["jobs"].append({
            "id": 54, "name": "Build Windows (x64)", "status": "completed",
            "conclusion": "cancelled", "runner_id": 123, "runner_name": "windows-hosted",
            "steps": [{"name": "Build Windows", "conclusion": "cancelled"}],
        })
        self.jobs["total_count"] = len(self.jobs["jobs"])

        proof = self.verify()

        self.assertTrue(proof["requires_full_matrix_retry"])

    def test_accepts_drained_workflow_cancellation_before_release_assembly(self):
        self.run["conclusion"] = "cancelled"
        assembly = self.jobs["jobs"][2]
        assembly.update({"status": "completed", "conclusion": "cancelled",
                         "runner_id": 0, "runner_name": "", "steps": []})
        proof = self.verify()
        self.assertEqual(proof["run_id"], 42)

    def test_rejects_release_assembly_that_started_before_cancellation(self):
        self.run["conclusion"] = "cancelled"
        assembly = self.jobs["jobs"][2]
        assembly.update({"status": "completed", "conclusion": "cancelled",
                         "runner_id": 12, "runner_name": "ubuntu-1",
                         "steps": [{"name": "Create draft release"}]})
        with self.assertRaisesRegex(RunnerAcquisitionError, "other incomplete or failed jobs"):
            self.verify()


if __name__ == "__main__":
    unittest.main()
