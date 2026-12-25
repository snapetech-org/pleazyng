#!/usr/bin/env python3
"""Retain or clean the exact task-owned Apple billing sandbox scratch."""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import stat
import subprocess
import sys
from pathlib import Path

from build_apple_billing_sandbox_simulator import BuildError, NFS_SOURCE
import run_apple_tip_storekit_localtest as apple_tip_localtest


NFS_RUNS_ROOT = Path("/Volumes/p/runs")
LSOF = Path("/usr/sbin/lsof")


def task_paths(run_id: str, attempt: str) -> tuple[Path, Path, Path]:
    if not re.fullmatch(r"[1-9][0-9]*", run_id) or not re.fullmatch(r"[1-9][0-9]*", attempt):
        raise BuildError("The billing scratch run ID or attempt is malformed.")
    task_root = NFS_RUNS_ROOT / f"p{run_id}-{attempt}-ios-billing"
    owner_file = NFS_RUNS_ROOT / f".plezyng-apple-scratch-p{run_id}-{attempt}-ios-billing.owner"
    retained_root = NFS_RUNS_ROOT / f"pleazyng-apple-billing-simulator-{run_id}-{attempt}"
    return task_root, owner_file, retained_root


def verify_nfs_mount() -> None:
    if NFS_RUNS_ROOT.is_symlink() or not NFS_RUNS_ROOT.is_dir():
        raise BuildError("The Apple billing NFS run-scratch directory is missing or redirected.")
    if not sys.platform.startswith("darwin"):
        raise BuildError("Apple billing scratch cleanup must run on the Mac JIT host.")
    try:
        mounts = subprocess.check_output(["/sbin/mount"], text=True, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.CalledProcessError) as error:
        raise BuildError("Could not inspect the Apple NFS workspace mount.") from error
    if f"{NFS_SOURCE} on /Volumes/p (nfs," not in mounts:
        raise BuildError("Apple billing scratch is not on the verified kspld0 NFS export.")


def verify_task(run_id: str, attempt: str, sha: str) -> tuple[Path, Path, Path]:
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise BuildError("The billing scratch source SHA is malformed.")
    task_root, owner_file, retained_root = task_paths(run_id, attempt)
    if task_root.is_symlink() or not task_root.is_dir():
        raise BuildError("The owned Apple billing task scratch is missing or redirected.")
    info = task_root.stat()
    if stat.S_IMODE(info.st_mode) != 0o700 or info.st_uid != os.geteuid():
        raise BuildError("The owned Apple billing task scratch has unsafe permissions or ownership.")
    if owner_file.is_symlink() or not owner_file.is_file():
        raise BuildError("The Apple billing scratch owner record is missing or redirected.")
    owner_info = owner_file.stat()
    if (not stat.S_ISREG(owner_info.st_mode) or stat.S_IMODE(owner_info.st_mode) != 0o600
            or owner_info.st_uid != os.geteuid()):
        raise BuildError("The Apple billing scratch owner record has unsafe permissions or ownership.")
    expected = {
        "run_id": run_id,
        "run_attempt": attempt,
        "job": "build",
        "sha": sha,
        "scratch_mode": "nfs-derived-data",
        "task_root": str(task_root),
    }
    actual = {}
    for line in owner_file.read_text(encoding="utf-8").splitlines():
        key, separator, value = line.partition("=")
        if separator:
            actual[key] = value
    if any(actual.get(key) != value for key, value in expected.items()):
        raise BuildError("The Apple billing scratch owner record does not match this workflow run.")
    verify_nfs_mount()
    if retained_root.exists() or retained_root.is_symlink():
        raise BuildError("The retained simulator output path already exists.")
    return task_root, owner_file, retained_root


def _remove_private_defines(task_root: Path) -> None:
    defines = task_root / "billing-defines.json"
    if defines.is_symlink():
        raise BuildError("The staged sandbox define path was redirected; refusing cleanup.")
    if defines.exists():
        if not defines.is_file():
            raise BuildError("The staged sandbox define path is not a regular file.")
        defines.unlink()


def _remove_apple_api_keys(task_root: Path) -> None:
    for path in task_root.glob("AuthKey_*.p8"):
        if path.is_symlink():
            raise BuildError("A staged Apple API key path was redirected; refusing cleanup.")
        try:
            info = path.lstat()
        except FileNotFoundError:
            continue
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid():
            raise BuildError("A staged Apple API key has unsafe ownership or type; refusing cleanup.")
        path.unlink()


def _remove_cache(task_root: Path, name: str) -> None:
    path = task_root / name
    if path.is_symlink():
        raise BuildError(f"The task {name} cache was redirected; refusing cleanup.")
    if path.exists():
        if not path.is_dir():
            raise BuildError(f"The task {name} cache is not a directory.")
        shutil.rmtree(path)


def _validate_app_output(
    output_root: Path,
    run_id: str,
    attempt: str,
    sha: str,
    *,
    require_tip_localtest: bool = True,
) -> None:
    if output_root.is_symlink() or not output_root.is_dir():
        raise BuildError("The simulator build output is missing or redirected.")
    app = output_root / "Pleazyng.app"
    receipt = output_root / "build-receipt.json"
    if app.is_symlink() or not app.is_dir() or receipt.is_symlink() or not receipt.is_file():
        raise BuildError("The simulator app or its build receipt is incomplete.")
    try:
        details = json.loads(receipt.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as error:
        raise BuildError("The simulator build receipt is unreadable.") from error
    if (not isinstance(details, dict) or details.get("source_sha") != sha
            or details.get("workflow_run_id") != run_id
            or details.get("bundle_id") != "org.snapetech.pleazyng"):
        raise BuildError("The simulator build receipt does not match this workflow run.")
    if not require_tip_localtest:
        return
    evidence_root = output_root / "apple-tip-localtest"
    provenance_path = evidence_root / "apple-tip-localtest-provenance.json"
    record_path = evidence_root / "tip-storekit-localtest-record.json"
    if evidence_root.is_symlink() or any(
        path.is_symlink() or not path.is_file() for path in (provenance_path, record_path)
    ):
        raise BuildError("The retained simulator output is missing its Apple tip LOCALTEST evidence.")
    try:
        provenance = json.loads(provenance_path.read_text(encoding="utf-8"))
        record = json.loads(record_path.read_text(encoding="utf-8"))
        catalog = apple_tip_localtest.storekit_tip_catalog(
            Path(__file__).resolve().parents[2] / apple_tip_localtest.CATALOG_PATH
        )
        transaction_evidence = apple_tip_localtest.verify_tip_localtest_record(record, catalog)
    except (OSError, UnicodeError, json.JSONDecodeError, ValueError) as error:
        raise BuildError("The retained Apple tip LOCALTEST evidence is unreadable or invalid.") from error
    expected = {
        "environment": "LOCALTEST",
        "product_source_sha": sha,
        "workflow_run_id": run_id,
        "workflow_run_attempt": attempt,
        "product_bundle_id": "org.snapetech.pleazyng",
        "record_attachment": record_path.name,
        "record_attachment_sha256": apple_tip_localtest.sha256_file(record_path),
        "transaction_evidence": transaction_evidence,
    }
    if any(provenance.get(key) != value for key, value in expected.items()):
        raise BuildError("The Apple tip LOCALTEST evidence does not match this retained billing build.")


def finish(run_id: str, attempt: str, sha: str, *, retain_app: bool) -> Path | None:
    task_root, _owner_file, retained_root = verify_task(run_id, attempt, sha)
    _remove_apple_api_keys(task_root)
    _remove_private_defines(task_root)
    _remove_cache(task_root, "tmp")
    _remove_cache(task_root, "pub-cache")
    if not retain_app:
        return None
    output_root = task_root / "signed-simulator-app"
    _validate_app_output(output_root, run_id, attempt, sha)
    os.rename(output_root, retained_root)
    return retained_root


def _verify_retained(retained_root: Path, run_id: str, attempt: str, sha: str) -> None:
    if retained_root.is_symlink() or not retained_root.is_dir():
        raise BuildError("The retained simulator output is missing or redirected.")
    info = retained_root.stat()
    if stat.S_IMODE(info.st_mode) != 0o700 or info.st_uid != os.geteuid():
        raise BuildError("The retained simulator output has unsafe permissions or ownership.")
    _validate_app_output(retained_root, run_id, attempt, sha, require_tip_localtest=False)


def discard(run_id: str, attempt: str, sha: str) -> None:
    _task_root, _owner_file, retained_root = task_paths(run_id, attempt)
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise BuildError("The billing scratch source SHA is malformed.")
    verify_nfs_mount()
    _verify_retained(retained_root, run_id, attempt, sha)
    if not LSOF.is_file():
        raise BuildError("Cannot prove the simulator output is unused because lsof is unavailable.")
    result = subprocess.run([str(LSOF), "-nP", "+D", str(retained_root)],
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            text=True, check=False)
    if result.returncode == 0 and result.stdout.strip():
        raise BuildError("A process still has the simulator output open; refusing cleanup.")
    if result.returncode == 1 and result.stderr.strip():
        raise BuildError("Could not check whether the simulator output is still in use.")
    if result.returncode not in (0, 1):
        raise BuildError("Could not check whether the simulator output is still in use.")
    shutil.rmtree(retained_root)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("finish", "discard"))
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--attempt", required=True)
    parser.add_argument("--sha", required=True)
    parser.add_argument("--retain-app", action="store_true")
    args = parser.parse_args()
    try:
        if args.command == "finish":
            retained = finish(args.run_id, args.attempt, args.sha, retain_app=args.retain_app)
            if retained is not None:
                print(f"Retained simulator app and receipt at {retained}")
            else:
                print("Removed the sandbox define and temporary caches; build diagnostics remain in task scratch.")
        else:
            if args.retain_app:
                raise BuildError("--retain-app is only valid with finish.")
            discard(args.run_id, args.attempt, args.sha)
            print("Removed the unused retained simulator app and receipt.")
    except BuildError as error:
        print(f"Apple billing sandbox scratch stopped: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
