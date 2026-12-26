import os
from pathlib import Path
import subprocess
import tempfile
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[2]


class GuardTestDiscoveryTests(unittest.TestCase):
    def test_device_qa_scripts_are_not_run_as_argumentless_unit_tests(self):
        script = (ROOT / "scripts/ci_guard_checks.sh").read_text(encoding="utf-8")
        loop_start = script.index("for guard_test in scripts/test_*.py")
        loop_end = script.index("done", loop_start)
        loop = script[loop_start:loop_end]
        self.assertIn('if [[ "$guard_test" == scripts/qa/* ]]; then', loop)
        self.assertLess(loop.index('if [[ "$guard_test" == scripts/qa/* ]]'),
                        loop.index('python3 "$guard_test"'))

    def test_public_only_ci_can_run_on_a_qa_branch(self):
        result, summary = self._run_runner_validation("public", "refs/heads/qa/headless-check")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("runner pool: **public**", summary)

    def test_private_ci_stays_restricted_to_trusted_refs(self):
        result, _ = self._run_runner_validation("hybrid", "refs/heads/qa/headless-check")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Private or hybrid CI runner selection requires trusted main", result.stderr)

        tagged, _ = self._run_runner_validation("hybrid", "refs/tags/v3.0.64")
        self.assertEqual(tagged.returncode, 0, tagged.stderr)

    def test_public_pool_enables_the_full_ci_matrix_on_qa_branches(self):
        workflow = yaml.safe_load((ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8"))
        public_branch_jobs = (
            "test-shards",
            "test-extras",
            "reader-browser",
            "android-test",
            "native-format",
            "linux-native-test",
            "apple-native-suite",
            "apple-native-ios-suite",
            "windows-native-test",
            "dependency-check",
            "server",
            "linux-packages",
            "appimage-update-smoke",
        )
        for job_name in public_branch_jobs:
            with self.subTest(job=job_name):
                self.assertIn("inputs.runner_pool == 'public'", workflow["jobs"][job_name]["if"])

    def _run_runner_validation(self, runner_pool, ref):
        workflow = yaml.safe_load((ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8"))
        steps = [step for job in workflow["jobs"].values() for step in job.get("steps", [])]
        validate = next(step for step in steps if step.get("name") == "Validate the requested runner profile")
        with tempfile.TemporaryDirectory() as directory:
            summary_path = Path(directory) / "summary.md"
            env = os.environ.copy()
            env.update(
                RUNNER_POOL_INPUT=runner_pool,
                EXECUTION_PROFILE_INPUT="hybrid",
                GITHUB_REF=ref,
                GITHUB_STEP_SUMMARY=str(summary_path),
            )
            result = subprocess.run(
                ["bash", "-e", "-u", "-o", "pipefail", "-c", validate["run"]],
                capture_output=True,
                text=True,
                env=env,
                check=False,
            )
            summary = summary_path.read_text(encoding="utf-8") if summary_path.exists() else ""
            return result, summary


if __name__ == "__main__":
    unittest.main()
