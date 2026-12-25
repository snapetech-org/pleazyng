from __future__ import annotations

import builtins
from contextlib import ExitStack
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import stat
import sys
import tempfile
import threading
from types import SimpleNamespace
import unittest
from unittest.mock import patch
from zipfile import ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from scripts.cache_macos_flutter_sdk import (
    INSTALL_SAFETY_MARGIN_BYTES,
    MIN_FREE_BYTES,
    _archive_uncompressed_size,
    _ensure_private_directory,
    _extract_sdk_archive,
    cache_is_valid,
    download_archive,
    ensure_sdk,
    require_install_headroom,
    require_per_job_cache_root,
    release_metadata,
)


class FlutterSdkCacheTest(unittest.TestCase):
    def test_measured_peaks_fit_small_local_reserve(self) -> None:
        gib = 1024**3
        self.assertEqual(MIN_FREE_BYTES, 4 * gib)
        self.assertEqual(INSTALL_SAFETY_MARGIN_BYTES, 4 * gib // 5)
        archive_size = int(2.2 * gib)
        expanded_size = 4 * gib
        free_at_start = 11 * gib
        require_install_headroom(free_at_start, archive_size * 2, "download")
        require_install_headroom(free_at_start - archive_size, expanded_size, "extraction")
        with self.assertRaisesRegex(RuntimeError, "extraction needs"):
            require_install_headroom(free_at_start - archive_size, expanded_size + gib, "extraction")

    def test_each_phase_retains_the_reserve_and_margin(self) -> None:
        for phase in ("download", "extraction"):
            with self.subTest(phase=phase):
                transient = 4 * 1024**3
                threshold = MIN_FREE_BYTES + transient + INSTALL_SAFETY_MARGIN_BYTES
                require_install_headroom(threshold, transient, phase)
                with self.assertRaisesRegex(RuntimeError, phase + " needs"):
                    require_install_headroom(threshold - 1, transient, phase)
        for invalid in (-1, 0.5, None, True):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                require_install_headroom(40 * 1024**3, invalid, "download")

    def test_flutter_sdk_cache_must_be_inside_the_current_job_temp_directory(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            runner_temp = Path(temporary).resolve() / "runner-temp"
            runner_temp.mkdir()
            cache = runner_temp / "flutter-sdk"

            self.assertEqual(
                require_per_job_cache_root(cache, str(runner_temp)),
                cache.resolve(),
            )
            with self.assertRaisesRegex(RuntimeError, "RUNNER_TEMP"):
                require_per_job_cache_root(Path(temporary) / "persistent-cache", str(runner_temp))
            with self.assertRaisesRegex(RuntimeError, "RUNNER_TEMP"):
                require_per_job_cache_root(cache, None)

    def test_nfs_flutter_cache_requires_the_current_private_apple_task_receipt(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            runner_temp = root / "runner-temp"
            runner_temp.mkdir()
            runs = root / "nfs" / "runs"
            runs.mkdir(parents=True)
            task = runs / "p12345-2-macos"
            task.mkdir(mode=0o700)
            owner = runs / f".plezyng-apple-scratch-{task.name}.owner"
            source_sha = "a" * 40
            owner.write_text(
                "run_id=12345\n"
                "run_attempt=2\n"
                "job=apple-native-suite\n"
                f"sha={source_sha}\n"
                "scratch_mode=nfs-intermediates\n"
                f"task_root={task}\n"
                "local_xcode_root=/tmp/xcode\n"
                "local_source_root=/tmp/source\n",
                encoding="utf-8",
            )
            owner.chmod(0o600)
            cache = task / "flutter-sdk"

            selected = require_per_job_cache_root(
                cache,
                str(runner_temp),
                task_root=str(task),
                owner_file=str(owner),
                run_id="12345",
                run_attempt="2",
                job="apple-native-suite",
                source_sha=source_sha,
            )
            self.assertEqual(selected, cache)
            private_cache = _ensure_private_directory(selected, allowed_root=task)
            self.assertEqual(private_cache, cache)
            self.assertEqual(stat.S_IMODE(cache.stat().st_mode), 0o700)
            downloads = _ensure_private_directory(cache / ".downloads", allowed_root=task)
            self.assertEqual(downloads, cache / ".downloads")
            self.assertEqual(stat.S_IMODE(downloads.stat().st_mode), 0o700)

            with self.assertRaisesRegex(RuntimeError, "owner receipt"):
                require_per_job_cache_root(
                    cache,
                    str(runner_temp),
                    task_root=str(task),
                    owner_file=str(owner),
                    run_id="12345",
                    run_attempt="2",
                    job="apple-native-suite",
                    source_sha="b" * 40,
                )
            with self.assertRaisesRegex(RuntimeError, "flutter-sdk directory"):
                require_per_job_cache_root(
                    task / "outside",
                    str(runner_temp),
                    task_root=str(task),
                    owner_file=str(owner),
                    run_id="12345",
                    run_attempt="2",
                    job="apple-native-suite",
                    source_sha=source_sha,
                )

    def runner_temp_aliases(self, root: Path) -> tuple[Path, Path, Path]:
        home = root / "home"
        runner = home / "job/runner"
        runner.mkdir(parents=True)
        # The workspace can be remote while _temp links back to local storage.
        # Only the runner-owned base is allowed to traverse those aliases.
        workspace = root / "nfs-workspace"
        workspace.mkdir()
        local_temp = home / "job/temp"
        local_temp.mkdir()
        (runner / "_work").symlink_to(workspace, target_is_directory=True)
        (workspace / "_temp").symlink_to(local_temp, target_is_directory=True)
        return home, runner / "_work/_temp", local_temp

    def test_job_temp_cannot_authorize_an_external_volume_or_the_home_itself(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            home = root / "home"
            home.mkdir()
            temp = root / "external" / "runs" / ("a" * 32) / "runner/_work/_temp"
            temp.mkdir(parents=True)
            selected = require_per_job_cache_root(temp / "flutter-sdk", str(temp))
            with patch("scripts.cache_macos_flutter_sdk.Path.home", return_value=home):
                for path in (selected, home):
                    with self.subTest(path=path), self.assertRaisesRegex(RuntimeError, "home directory"):
                        _ensure_private_directory(path)
            self.assertFalse(selected.exists())

    def test_runner_work_and_temp_aliases_select_the_physical_job_cache(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            home, runner_temp, local_temp = self.runner_temp_aliases(Path(directory).resolve())
            requested = runner_temp / "flutter-sdk"
            selected = require_per_job_cache_root(requested, str(runner_temp))
            self.assertEqual(selected, local_temp / "flutter-sdk")
            self.assertEqual(require_per_job_cache_root(selected, str(runner_temp)), selected)
            with patch("scripts.cache_macos_flutter_sdk.Path.home", return_value=home):
                self.assertEqual(_ensure_private_directory(selected), selected)
            self.assertTrue(selected.is_dir())
            self.assertFalse(selected.is_symlink())
            self.assertEqual(selected.resolve(), requested.resolve())
            self.assertEqual(stat.S_IMODE(selected.stat().st_mode), 0o700)

    def test_runner_alias_does_not_hide_a_symlink_at_the_cache_root(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            home, runner_temp, local_temp = self.runner_temp_aliases(Path(directory).resolve())
            target = local_temp / "different-cache"
            target.mkdir()
            cache = local_temp / "flutter-sdk"
            cache.symlink_to(target, target_is_directory=True)
            selected = require_per_job_cache_root(runner_temp / "flutter-sdk", str(runner_temp))
            self.assertEqual(selected, cache)
            self.assertTrue(selected.is_symlink())
            with patch("scripts.cache_macos_flutter_sdk.Path.home", return_value=home):
                with self.assertRaisesRegex(RuntimeError, "refusing a symlink"):
                    _ensure_private_directory(selected)

    def test_download_directory_symlinks_inside_and_outside_the_job_are_rejected(self) -> None:
        for inside_job in (True, False):
            with self.subTest(inside_job=inside_job), tempfile.TemporaryDirectory() as directory:
                home, runner_temp, local_temp = self.runner_temp_aliases(Path(directory).resolve())
                selected = require_per_job_cache_root(runner_temp / "flutter-sdk", str(runner_temp))
                target = (local_temp if inside_job else home) / "different-downloads"
                target.mkdir()
                with patch("scripts.cache_macos_flutter_sdk.Path.home", return_value=home):
                    _ensure_private_directory(selected)
                    (selected / ".downloads").symlink_to(target, target_is_directory=True)
                    with self.assertRaisesRegex(RuntimeError, "refusing a symlink"):
                        _ensure_private_directory(selected / ".downloads")
                self.assertEqual(list(target.iterdir()), [])

    def test_an_arbitrary_alias_outside_runner_temp_cannot_select_the_job_cache(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            home, runner_temp, local_temp = self.runner_temp_aliases(Path(directory).resolve())
            alias = home / "unrelated-alias"
            alias.symlink_to(local_temp, target_is_directory=True)
            with self.assertRaisesRegex(RuntimeError, "RUNNER_TEMP"):
                require_per_job_cache_root(alias / "flutter-sdk", str(runner_temp))

    def test_insufficient_extraction_space_stops_before_installing(self) -> None:
        with tempfile.TemporaryDirectory() as temporary, ExitStack() as stack:
            root = Path(temporary).resolve()
            metadata = {
                "archive_url": "https://unused.invalid/sdk.zip",
                "archive_name": "sdk.zip",
                "sha256": "a" * 64,
            }
            module = "scripts.cache_macos_flutter_sdk."
            stack.enter_context(patch(module + "sys.platform", "darwin"))
            stack.enter_context(patch(module + "Path.home", return_value=root))
            stack.enter_context(patch(module + "os.uname", return_value=SimpleNamespace(machine="arm64")))
            stack.enter_context(patch.dict("os.environ", {"RUNNER_TEMP": temporary}))
            stack.enter_context(patch(module + "fetch_release_metadata", return_value=metadata))
            stack.enter_context(patch(module + "_archive_length", return_value=2 * 1024**3))
            stack.enter_context(patch(module + "download_archive", return_value=root / "sdk.zip"))
            stack.enter_context(patch(module + "_archive_uncompressed_size", return_value=6 * 1024**3))
            stack.enter_context(patch(module + "shutil.disk_usage", side_effect=[
                SimpleNamespace(free=12 * 1024**3),
                SimpleNamespace(free=10 * 1024**3),
            ]))
            extract = stack.enter_context(patch(module + "_extract_sdk_archive"))
            with self.assertRaisesRegex(RuntimeError, "extraction needs"):
                ensure_sdk("3.47.1", root / "flutter-cache")
            extract.assert_not_called()

    def test_selects_exact_stable_macos_arm64_release(self) -> None:
        manifest = {
            "releases": [
                {
                    "channel": "stable",
                    "version": "3.47.1",
                    "dart_sdk_arch": "arm64",
                    "archive": "stable/macos/flutter_macos_arm64_3.47.1-stable.zip",
                    "sha256": "a" * 64,
                    "hash": "b" * 40,
                },
                {
                    "channel": "stable",
                    "version": "3.47.1",
                    "dart_sdk_arch": "x64",
                    "archive": "stable/macos/flutter_macos_x64_3.47.1-stable.zip",
                    "sha256": "c" * 64,
                    "hash": "d" * 40,
                },
            ]
        }

        metadata = release_metadata(manifest, "3.47.1")

        self.assertEqual(metadata["archive_name"], "flutter_macos_arm64_3.47.1-stable.zip")
        self.assertEqual(metadata["sha256"], "a" * 64)
        self.assertTrue(metadata["archive_url"].endswith(metadata["archive"]))

    def test_rejects_unsafe_archive_path(self) -> None:
        manifest = {
            "releases": [
                {
                    "channel": "stable",
                    "version": "3.47.1",
                    "dart_sdk_arch": "arm64",
                    "archive": "stable/macos/../../unexpected.zip",
                    "sha256": "a" * 64,
                    "hash": "b" * 40,
                }
            ]
        }

        with self.assertRaisesRegex(ValueError, "unsafe"):
            release_metadata(manifest, "3.47.1")

    def test_parallel_ranges_are_resumed_and_reassembled(self) -> None:
        payload = bytes(range(251)) * 701
        head_requests = []

        class RangeHandler(BaseHTTPRequestHandler):
            def do_HEAD(self) -> None:
                head_requests.append(self.path)
                self.send_response(200)
                self.send_header("Content-Length", str(len(payload)))
                self.send_header("Accept-Ranges", "bytes")
                self.end_headers()

            def do_GET(self) -> None:
                value = self.headers.get("Range", "")
                start_text, end_text = value.removeprefix("bytes=").split("-", 1)
                start, end = int(start_text), int(end_text)
                content = payload[start : end + 1]
                self.send_response(206)
                self.send_header("Content-Range", f"bytes {start}-{end}/{len(payload)}")
                self.send_header("Content-Length", str(len(content)))
                self.end_headers()
                self.wfile.write(content)

            def log_message(self, format: str, *args: object) -> None:
                return

        server = ThreadingHTTPServer(("127.0.0.1", 0), RangeHandler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        self.addCleanup(thread.join, 2)

        with tempfile.TemporaryDirectory() as temporary:
            for index, expected_size in enumerate((None, len(payload))):
                with self.subTest(expected_size=expected_size):
                    destination = Path(temporary) / f"flutter-{index}.zip"
                    # The Mac's Python 3.9 zip() does not accept keyword args.
                    with patch(
                        "scripts.cache_macos_flutter_sdk.zip",
                        side_effect=lambda *iterables: builtins.zip(*iterables),
                        create=True,
                    ):
                        result = download_archive(
                            f"http://127.0.0.1:{server.server_port}/flutter.zip",
                            sha256(payload).hexdigest(),
                            destination,
                            segment_bytes=32_000,
                            max_workers=4,
                            expected_size=expected_size,
                        )
                    self.assertEqual(result.read_bytes(), payload)
                    self.assertEqual(list(Path(temporary).glob(".*.part-*")), [])
            self.assertEqual(len(head_requests), 1, "the preflight size must avoid a second HEAD")

    def test_slow_trickling_range_obeys_one_total_archive_deadline(self) -> None:
        payload = b"abc"

        class SlowRangeHandler(BaseHTTPRequestHandler):
            def do_GET(self) -> None:
                self.send_response(206)
                self.send_header("Content-Range", f"bytes 0-2/{len(payload)}")
                self.send_header("Content-Length", str(len(payload)))
                self.end_headers()
                try:
                    for byte in payload:
                        self.wfile.write(bytes([byte]))
                        self.wfile.flush()
                        threading.Event().wait(0.04)
                except (BrokenPipeError, ConnectionResetError):
                    pass

            def log_message(self, format: str, *args: object) -> None:
                return

        server = ThreadingHTTPServer(("127.0.0.1", 0), SlowRangeHandler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        self.addCleanup(thread.join, 2)

        with tempfile.TemporaryDirectory() as temporary, patch(
            "scripts.cache_macos_flutter_sdk.ARCHIVE_DOWNLOAD_TIMEOUT_SECONDS", 0.06
        ):
            with self.assertRaisesRegex(RuntimeError, "total deadline"):
                download_archive(
                    f"http://127.0.0.1:{server.server_port}/flutter.zip",
                    sha256(payload).hexdigest(),
                    Path(temporary) / "flutter.zip",
                    segment_bytes=len(payload),
                    max_workers=1,
                    expected_size=len(payload),
                )

    def test_invalid_download_size_never_starts_a_network_request(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            for invalid in (0, -1, True, 1.5):
                with self.subTest(invalid=invalid), patch(
                    "scripts.cache_macos_flutter_sdk._archive_length",
                    side_effect=AssertionError("unexpected network request"),
                ), self.assertRaises(ValueError):
                    download_archive("https://unused.invalid", "a" * 64, Path(temporary) / "sdk.zip", expected_size=invalid)

    def test_expanded_size_uses_uncompressed_members_and_rejects_invalid_zip(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "sdk.zip"
            with ZipFile(archive, "w") as bundle:
                bundle.writestr("flutter/first", b"first")
                bundle.writestr("flutter/second", b"second")
            self.assertEqual(_archive_uncompressed_size(archive), len(b"firstsecond"))
            archive.write_bytes(b"not a ZIP")
            with self.assertRaisesRegex(RuntimeError, "not a valid ZIP"):
                _archive_uncompressed_size(archive)

    def test_verified_archive_is_extracted_and_marked_for_reuse(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            archive = root / "flutter.zip"
            with ZipFile(archive, "w") as bundle:
                flutter = ZipInfo("flutter/bin/flutter")
                flutter.external_attr = (stat.S_IFREG | 0o755) << 16
                bundle.writestr(flutter, b"#!/bin/sh\nexit 0\n")
            digest = sha256(archive.read_bytes()).hexdigest()

            cache = _extract_sdk_archive(archive, root / "cache", "3.47.1", digest)

            self.assertTrue(cache_is_valid(cache, "3.47.1", digest))
            self.assertTrue((cache / "flutter" / "bin" / "flutter").stat().st_mode & stat.S_IXUSR)
            self.assertFalse(cache_is_valid(cache, "3.47.1", "0" * 64))


if __name__ == "__main__":
    unittest.main()
