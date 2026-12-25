#!/usr/bin/env python3
"""Guard the private, no-upload Apple billing sandbox build inputs."""

import importlib.util
import os
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location(
    "apple_billing_sandbox_build", ROOT / "scripts/stores/build_apple_billing_sandbox_simulator.py")
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)


class BillingSandboxInputTests(unittest.TestCase):
    def test_signature_details_preserves_the_full_authority_chain(self):
        report = (
            "TeamIdentifier=ABCDEFGHIJ\n"
            "Authority=Apple Development: Example (ABCDEFGHIJ)\n"
            "Authority=Apple Worldwide Developer Relations Certification Authority\n"
            "Authority=Apple Root CA\n"
        )
        with patch.object(build.subprocess, "run", return_value=SimpleNamespace(
                returncode=0, stderr=report)):
            self.assertEqual(
                build.signature_details(Path("Pleazyng.app")),
                ("ABCDEFGHIJ", "Apple Development: Example (ABCDEFGHIJ)"),
            )

    def test_sandbox_pass_validation_does_not_follow_redirects(self):
        class RedirectingOpener:
            def open(self, request, timeout):
                raise build.urllib.error.HTTPError(
                    request.full_url, 302, "Found", {}, None)

        with patch.object(build.urllib.request, "build_opener", return_value=RedirectingOpener()) as opener:
            with self.assertRaisesRegex(build.BuildError, "did not accept"):
                build.verify_sandbox_pass("a" * 64)
        opener.assert_called_once_with(build.RejectRedirectHandler)

    def test_apple_api_key_is_staged_private_and_rejects_path_values(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            root.chmod(0o700)
            path = build.stage_apple_api_key(root, "ABCDEFGHIJ", "-----BEGIN PRIVATE KEY-----\nkey")
            self.assertEqual(path.name, "AuthKey_ABCDEFGHIJ.p8")
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            with self.assertRaisesRegex(build.BuildError, "key ID is malformed"):
                build.stage_apple_api_key(root, "../escape", "private")
            with self.assertRaisesRegex(build.BuildError, "Could not stage"):
                build.stage_apple_api_key(root, "ABCDEFGHIJ", "replacement")
            self.assertEqual(path.read_text(encoding="utf-8"), "-----BEGIN PRIVATE KEY-----\nkey")

    def test_nfs_backed_build_accepts_less_than_twelve_gib_local_apfs(self):
        gib = 1024 ** 3
        build.validate_disk_capacity(8 * gib, 40 * gib)

    def test_nfs_backed_build_keeps_local_toolchain_floor(self):
        with self.assertRaisesRegex(build.BuildError, "4 GiB local APFS"):
            build.validate_disk_capacity(4 * 1024 ** 3 - 1, 40 * 1024 ** 3)

    def test_nfs_backed_build_requires_its_full_workspace_reserve(self):
        with self.assertRaisesRegex(build.BuildError, "40 GiB free"):
            build.validate_disk_capacity(16 * 1024 ** 3, 40 * 1024 ** 3 - 1)

    def write_defines(self, root: Path, content: str, mode: int = 0o600) -> Path:
        path = root / "billing-defines.json"
        path.write_text(content, encoding="utf-8")
        path.chmod(mode)
        return path

    def test_accepts_only_the_expected_private_sandbox_defines(self):
        with tempfile.TemporaryDirectory() as scratch:
            path = self.write_defines(
                Path(scratch),
                '{"BILLING_SANDBOX":true,"BILLING_TEST_PASS":"' + "a" * 64 + '"}',
            )
            values = build.read_billing_defines(path, owner_uid=os.geteuid())
            self.assertIs(values["BILLING_SANDBOX"], True)
            self.assertEqual(len(values["BILLING_TEST_PASS"]), 64)

    def test_secret_json_is_staged_as_a_private_file(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            root.chmod(0o700)
            raw = '{"BILLING_TEST_PASS":"' + "b" * 64 + '"}'
            path, values = build.stage_billing_defines(root, raw)
            self.assertEqual(path.name, "billing-defines.json")
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertIs(values["BILLING_SANDBOX"], True)
            self.assertEqual(values["BILLING_TEST_PASS"], "b" * 64)
            self.assertEqual(build.read_billing_defines(path, owner_uid=os.geteuid()), values)

    def test_secret_json_rejects_empty_or_extra_values(self):
        for raw in (
            "",
            '{"BILLING_SANDBOX":true,"BILLING_TEST_PASS":"' + "a" * 64 + '","OTHER":true}',
            '{"BILLING_SANDBOX":false,"BILLING_TEST_PASS":"' + "a" * 64 + '"}',
        ):
            with self.subTest(raw=raw[:30]):
                with self.assertRaises(build.BuildError):
                    build.parse_billing_defines(raw)

    def test_secret_json_refuses_to_replace_existing_scratch_file(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            root.chmod(0o700)
            existing = root / "billing-defines.json"
            existing.write_text("keep", encoding="utf-8")
            with self.assertRaisesRegex(build.BuildError, "Could not stage"):
                build.stage_billing_defines(
                    root, '{"BILLING_SANDBOX":true,"BILLING_TEST_PASS":"' + "a" * 64 + '"}')
            self.assertEqual(existing.read_text(encoding="utf-8"), "keep")

    def test_build_removes_staged_secret_after_a_failed_build(self):
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            root.chmod(0o700)
            raw = '{"BILLING_TEST_PASS":"' + "a" * 64 + '"}'
            with patch.dict(os.environ, {"BILLING_DART_DEFINES_JSON": raw}), patch.object(
                    build, "preflight_nfs"), patch.object(
                    build, "_build_from_defines", side_effect=build.BuildError("expected failure")):
                with self.assertRaisesRegex(build.BuildError, "expected failure"):
                    build.build(root, root, root)
                self.assertNotIn("BILLING_DART_DEFINES_JSON", os.environ)
                self.assertFalse((root / "billing-defines.json").exists())

    def test_rejects_group_or_world_readable_defines(self):
        with tempfile.TemporaryDirectory() as scratch:
            path = self.write_defines(
                Path(scratch),
                '{"BILLING_SANDBOX":true,"BILLING_TEST_PASS":"' + "a" * 64 + '"}',
                0o640,
            )
            with self.assertRaisesRegex(build.BuildError, "mode-0600"):
                build.read_billing_defines(path)

    def test_rejects_extra_fields_and_malformed_passes(self):
        cases = [
            '{"BILLING_SANDBOX":true,"BILLING_TEST_PASS":"' + "a" * 64 + '","EXTRA":1}',
            '{"BILLING_SANDBOX":false,"BILLING_TEST_PASS":"' + "a" * 64 + '"}',
            '{"BILLING_SANDBOX":true,"BILLING_TEST_PASS":"short"}',
        ]
        for content in cases:
            with self.subTest(content=content[:35]):
                with tempfile.TemporaryDirectory() as scratch:
                    path = self.write_defines(Path(scratch), content)
                    with self.assertRaisesRegex(build.BuildError, "required billing format"):
                        build.read_billing_defines(path)


if __name__ == "__main__":
    unittest.main()
