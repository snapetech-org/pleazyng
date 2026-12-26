from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile
import unittest
import yaml

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT / "ps5"))
import create_release_checksums as checksums
import release_coverage
import release as native
from release_sizes import policy_for, POLICY_PATH


class PS5Release(unittest.TestCase):
    def test_required_ps5_assets_match_checksum_and_size_rules(self):
        files = {native.IMAGE, native.FOLDER, native.SOURCE, native.PROVENANCE, "pleazyng-ps5-linux-x64.tar.xz"}
        self.assertEqual(set(release_coverage.REQUIRED["PS5"]), files)
        policy = json.loads(POLICY_PATH.read_text())
        for file in files:
            self.assertTrue(checksums.is_release_asset(Path(file)), file)
            rule = policy_for(file, policy)
            if file == native.SOURCE:
                self.assertEqual(rule["kind"], "source")
            if file in (native.IMAGE, native.FOLDER):
                self.assertEqual(rule["kind"], "runtime")
                self.assertEqual(rule["maximum_archive_bytes"], 512 * 1024**2)

    def test_release_waits_for_native_build_and_validates_matching_revision(self):
        jobs = yaml.safe_load((ROOT / ".github/workflows/build.yml").read_text())["jobs"]
        job = jobs["build-ps5"]
        self.assertEqual(job["permissions"], {"contents": "read"})
        self.assertEqual(job["uses"], "./.github/workflows/build-ps5.yml")
        self.assertIn("build-ps5", jobs["create-release"]["needs"])
        self.assertIn("needs.build-ps5.result == 'success'", jobs["create-release"]["if"])
        steps = {s.get("name"): s for s in jobs["create-release"]["steps"]}
        verify = steps["Verify native PS5 packages"]
        self.assertEqual(verify["env"]["PRODUCT_SHA"], job["with"]["source"])
        self.assertEqual(verify["env"]["PS5_VERSION"], job["with"]["version"])
        self.assertIn("append_only != 'true'", verify["if"])
        self.assertIn("artifacts/ps5/*", steps["Collect release files"]["run"])

    def test_owner_qa_dispatch_builds_ps5_without_publishing(self):
        workflow = yaml.safe_load((ROOT / ".github/workflows/build-ps5.yml").read_text())
        condition = workflow["jobs"]["package"]["if"]
        self.assertIn("github.event_name == 'workflow_dispatch'", condition)
        self.assertIn("github.actor == 'snapetech'", condition)
        self.assertIn("startsWith(github.ref, 'refs/heads/qa/')", condition)
        self.assertIn("Build native PS5 and PS5 Pro app, image and corresponding source",
                      [step.get("name") for step in workflow["jobs"]["package"]["steps"]])
        self.assertFalse(any(step.get("uses", "").startswith("softprops/action-gh-release")
                             for step in workflow["jobs"]["package"]["steps"]))

    def test_linux_variant_retained_in_portable_job_and_release(self):
        jobs = yaml.safe_load((ROOT / ".github/workflows/build.yml").read_text())["jobs"]
        format_steps = jobs["linux-format"]["steps"]
        run = "\n".join(s.get("run", "") for s in format_steps)
        self.assertIn('package-ps5-linux.py "$BUNDLE_DIR"', run)
        name = "pleazyng-ps5-linux-x64.tar.xz"
        for job in ("linux-format", "build-linux"):
            paths = [s.get("with", {}).get("path", "") for s in jobs[job]["steps"]]
            self.assertTrue(any(name in value for value in paths))
        build_steps = {s.get("name"): s for s in jobs["build-linux"]["steps"]}
        generic_subjects = next(
            s["with"]["subject-path"]
            for s in jobs["build-linux"]["steps"]
            if "subject-path" in s.get("with", {}) and s.get("name") != "Attest x64 PS5 Linux archive"
        )
        self.assertNotIn(name, generic_subjects)
        ps5_attestation = build_steps["Attest x64 PS5 Linux archive"]
        self.assertEqual(ps5_attestation["if"], "matrix.arch == 'x64'")
        self.assertIn("actions/attest-build-provenance@", ps5_attestation["uses"])
        self.assertEqual(ps5_attestation["with"]["subject-path"], name)
        portable = next(s for s in format_steps
                        if s.get("with", {}).get("name") == "linux-format-${{ matrix.arch }}-portable")
        self.assertIn(name, portable["with"]["path"])

        linux_steps = jobs["build-linux"]["steps"]
        collect = next(s for s in linux_steps if s.get("name") == "Collect verified Linux formats")
        self.assertEqual(collect["with"]["pattern"], "linux-format-${{ matrix.arch }}-*")
        verify = next(s for s in linux_steps if s.get("name") == "Verify required package outputs")
        self.assertIn(name, verify["run"])
        attest = next(s for s in linux_steps if s.get("name") == "Attest x64 PS5 Linux archive")
        self.assertEqual(attest["with"]["subject-path"], name)
        upload = next(s for s in linux_steps if s.get("name") == "Upload Linux ${{ matrix.arch }} artifacts")
        self.assertIn(name, upload["with"]["path"])

        release_steps = jobs["create-release"]["steps"]
        download = next(s for s in release_steps if s.get("name") == "Download Linux x64 artifacts")
        self.assertEqual(download["with"]["name"], "linux-x64")
        self.assertEqual(download["with"]["path"], "artifacts/linux-x64")
        collect_release = next(s for s in release_steps if s.get("name") == "Collect release files")
        self.assertIn("artifacts/linux-x64/*", collect_release["run"])

    def test_linux_launch_is_session_only_and_preserves_arguments(self):
        with tempfile.TemporaryDirectory(prefix="ps5 tv ") as tmp:
            folder = Path(tmp)
            run = folder / "pleazyng-ps5.sh"
            run.write_bytes((ROOT / "linux/packaging/pleazyng-ps5.sh").read_bytes())
            command = ["bash", str(run), "my film.mkv", "--extra=two words"]
            self.assertNotEqual(subprocess.run(command, capture_output=True).returncode, 0)
            for name in ("pleazyng", "pleazyng.sh"):
                app = folder / name
                app.write_text('#!/bin/sh\nprintf "%s\\n" "$PLEAZYNG_PS5_LINUX" "$@"\n')
                app.chmod(0o755)
            old = os.environ.get("PLEAZYNG_PS5_LINUX")
            result = subprocess.run(command, text=True, check=True, capture_output=True)
            self.assertEqual(result.stdout.splitlines(), ["1", *command[2:]])
            self.assertEqual(os.environ.get("PLEAZYNG_PS5_LINUX"), old)
