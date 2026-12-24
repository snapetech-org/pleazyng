#!/usr/bin/env python3
"""Build a private, development-signed iOS Simulator billing sandbox app."""

from __future__ import annotations

import argparse
import json
import os
import plistlib
import re
import shutil
import stat
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path


WORKER = "https://pleazyng-billing-test.snape.tech/account/v1/capabilities?store=apple"
NFS_SOURCE = "kspld0.tail.snape.local:/mnt/disks/gamespool0/pleazyng-native-build-20261027"
MIN_LOCAL_APFS_FREE_GIB = 4
MIN_NFS_FREE_GIB = 40


class BuildError(RuntimeError):
    pass


class RejectRedirectHandler(urllib.request.HTTPRedirectHandler):
    """Keep the sandbox pass header on the configured Worker origin only."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def read_billing_defines(path: Path, *, owner_uid: int | None = None) -> dict[str, object]:
    """Read only a private, task-owned file with the expected sandbox values."""
    try:
        info = path.lstat()
    except OSError as error:
        raise BuildError("The staged sandbox define file is unavailable.") from error
    if not stat.S_ISREG(info.st_mode) or stat.S_IMODE(info.st_mode) != 0o600:
        raise BuildError("The staged sandbox define file must be a regular mode-0600 file.")
    if owner_uid is not None and info.st_uid != owner_uid:
        raise BuildError("The staged sandbox define file is not owned by the JIT service user.")
    if info.st_size > 512:
        raise BuildError("The staged sandbox define file is unexpectedly large.")
    try:
        values = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as error:
        raise BuildError("The staged sandbox define file is not valid UTF-8 JSON.") from error
    if (not isinstance(values, dict) or set(values) != {"BILLING_SANDBOX", "BILLING_TEST_PASS"}
            or values.get("BILLING_SANDBOX") is not True
            or not isinstance(values.get("BILLING_TEST_PASS"), str)
            or re.fullmatch(r"[a-f0-9]{64}", values["BILLING_TEST_PASS"]) is None):
        raise BuildError("The staged sandbox define file does not match the required billing format.")
    return values


def parse_billing_defines(raw: str) -> dict[str, object]:
    if not raw or len(raw.encode("utf-8")) > 512:
        raise BuildError("The repository sandbox define secret is missing or unexpectedly large.")
    try:
        values = json.loads(raw)
    except (UnicodeError, json.JSONDecodeError) as error:
        raise BuildError("The repository sandbox define secret is not valid JSON.") from error
    if (not isinstance(values, dict)
            or set(values) not in ({"BILLING_TEST_PASS"}, {"BILLING_SANDBOX", "BILLING_TEST_PASS"})
            or ("BILLING_SANDBOX" in values and values["BILLING_SANDBOX"] is not True)
            or not isinstance(values.get("BILLING_TEST_PASS"), str)
            or re.fullmatch(r"[a-f0-9]{64}", values["BILLING_TEST_PASS"]) is None):
        raise BuildError("The repository sandbox define secret does not match the required billing format.")
    return {"BILLING_SANDBOX": True, "BILLING_TEST_PASS": values["BILLING_TEST_PASS"]}


def stage_billing_defines(root: Path, raw: str) -> tuple[Path, dict[str, object]]:
    values = parse_billing_defines(raw)
    path = root / "billing-defines.json"
    old_umask = os.umask(0o077)
    descriptor: int | None = None
    created = False
    try:
        descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        created = True
        with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
            descriptor = None
            json.dump(values, stream, separators=(",", ":"))
            stream.write("\n")
        os.chmod(path, 0o600)
    except OSError as error:
        if descriptor is not None:
            os.close(descriptor)
        if created and path.is_file() and not path.is_symlink():
            path.unlink()
        raise BuildError("Could not stage the sandbox define file in private task scratch.") from error
    finally:
        os.umask(old_umask)
    return path, values


def stage_apple_api_key(root: Path, key_id: str, private_key: str) -> Path:
    if re.fullmatch(r"[A-Z0-9]{10}", key_id) is None:
        raise BuildError("The App Store Connect key ID is malformed.")
    path = root / f"AuthKey_{key_id}.p8"
    old_umask = os.umask(0o077)
    created = False
    try:
        stream = path.open("x", encoding="utf-8")
        created = True
        with stream:
            stream.write(private_key)
        os.chmod(path, 0o600)
    except OSError as error:
        if created:
            try:
                info = path.lstat()
            except FileNotFoundError:
                info = None
            except OSError as cleanup_error:
                raise BuildError("Could not inspect a partially staged Apple API key for cleanup.") from cleanup_error
        else:
            info = None
        if info is not None:
            if not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid():
                raise BuildError("A partially staged Apple API key has unsafe ownership or type.") from error
            try:
                path.unlink()
            except OSError as cleanup_error:
                raise BuildError("Could not remove the partially staged Apple API key.") from cleanup_error
        raise BuildError("Could not stage the Apple API key in private task scratch.") from error
    finally:
        os.umask(old_umask)
    return path


def _mount_source(mounts: str, mountpoint: str) -> str | None:
    for line in mounts.splitlines():
        if f" on {mountpoint} (nfs," in line:
            return line.split(" on ", 1)[0]
    return None


def validate_disk_capacity(local_free: int, nfs_free: int) -> None:
    gib = 1024 ** 3
    if local_free < MIN_LOCAL_APFS_FREE_GIB * gib:
        raise BuildError(
            f"The NFS-backed Apple build still needs {MIN_LOCAL_APFS_FREE_GIB} GiB local APFS free "
            "for the active macOS and Xcode toolchain."
        )
    if nfs_free < MIN_NFS_FREE_GIB * gib:
        raise BuildError(
            f"The kspld0 NFS workspace needs at least {MIN_NFS_FREE_GIB} GiB free "
            "for sources, caches, temporary files, and Xcode build data."
        )


def preflight_nfs(root: Path) -> None:
    if not sys.platform.startswith("darwin"):
        raise BuildError("The Apple billing sandbox build must run on the Mac JIT host.")
    try:
        mounts = subprocess.check_output(["/sbin/mount"], text=True, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.CalledProcessError) as error:
        raise BuildError("Could not inspect the Apple NFS workspace mount.") from error
    source = _mount_source(mounts, "/Volumes/p")
    if source != NFS_SOURCE:
        raise BuildError("The Apple billing workspace is not on the verified kspld0 NFS export.")
    if not root.is_dir() or root.is_symlink():
        raise BuildError("The staged billing task root is missing or redirected.")
    if stat.S_IMODE(root.stat().st_mode) != 0o700:
        raise BuildError("The staged billing task root must be mode 0700.")
    if root.stat().st_uid != os.geteuid():
        raise BuildError("The staged billing task root is not owned by the JIT service user.")
    root_real = root.resolve()
    if not root_real.is_relative_to(Path("/Volumes/p/runs")):
        raise BuildError("The staged billing task root escaped the NFS run-scratch directory.")
    local_free = shutil.disk_usage("/").free
    nfs_free = shutil.disk_usage(root).free
    validate_disk_capacity(local_free, nfs_free)


def verify_sandbox_pass(test_pass: str) -> dict[str, object]:
    request = urllib.request.Request(WORKER, headers={"X-Billing-Test": test_pass})
    try:
        opener = urllib.request.build_opener(RejectRedirectHandler)
        with opener.open(request, timeout=20) as response:
            result = json.loads(response.read())
    except urllib.error.HTTPError as error:
        error.close()
        raise BuildError("The isolated billing Worker did not accept the staged sandbox pass.") from error
    except (OSError, urllib.error.URLError, json.JSONDecodeError) as error:
        raise BuildError("The isolated billing Worker did not accept the staged sandbox pass.") from error
    if not isinstance(result, dict) or result.get("available") is not True \
            or result.get("nativePurchases") is not True or result.get("nativeTips") is not True:
        raise BuildError("The isolated billing Worker did not report Apple purchases and tips as available.")
    return result


def run_to_private_log(command: list[str], log_path: Path, *, cwd: Path, env: dict[str, str]) -> None:
    log_path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    old_umask = os.umask(0o077)
    try:
        with log_path.open("xb") as log:
            os.chmod(log_path, 0o600)
            result = subprocess.run(command, cwd=cwd, env=env, stdout=log,
                                    stderr=subprocess.STDOUT, check=False)
    finally:
        os.umask(old_umask)
    if result.returncode:
        raise BuildError(f"A protected build command failed; see the private log {log_path}.")


def signature_details(app: Path) -> tuple[str, str]:
    result = subprocess.run(["/usr/bin/codesign", "-dv", "--verbose=4", str(app)],
                            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                            text=True, check=False)
    if result.returncode:
        raise BuildError("The simulator app does not have a valid development signature.")
    fields = [line.split("=", 1) for line in result.stderr.splitlines() if "=" in line]
    team = next((value for key, value in fields if key == "TeamIdentifier"), "")
    authorities = [value for key, value in fields if key == "Authority"]
    authority = next((value for value in authorities if value.startswith("Apple Development:")), "")
    if not team or not authority:
        raise BuildError("The simulator app is not signed by an Apple Development identity.")
    return team, authority


def build(workspace: Path, scratch_root: Path, input_root: Path) -> Path:
    preflight_nfs(scratch_root)
    if input_root != scratch_root:
        preflight_nfs(input_root)
    if not input_root.resolve().is_relative_to(scratch_root.resolve()):
        raise BuildError("The sandbox input root is outside the owned Apple task scratch.")
    raw_defines = os.environ.pop("BILLING_DART_DEFINES_JSON", "")
    try:
        defines_path, values = stage_billing_defines(input_root, raw_defines)
    finally:
        raw_defines = ""
    try:
        return _build_from_defines(workspace, scratch_root, input_root, defines_path, values)
    finally:
        values["BILLING_TEST_PASS"] = ""
        try:
            defines_path.unlink()
        except FileNotFoundError:
            pass


def _build_from_defines(workspace: Path, scratch_root: Path, input_root: Path,
                        defines_path: Path, values: dict[str, object]) -> Path:
    worker_capabilities = verify_sandbox_pass(str(values["BILLING_TEST_PASS"]))

    team_id = os.environ.get("APPLE_TEAM_ID", "")
    issuer_id = os.environ.get("APPLE_API_ISSUER_ID", "")
    key_id = os.environ.get("APPLE_API_KEY_ID", "")
    private_key = os.environ.get("APPLE_API_PRIVATE_KEY", "")
    if not re.fullmatch(r"[A-Z0-9]{10}", team_id):
        raise BuildError("The Apple development team ID is missing or malformed.")
    if not issuer_id or re.fullmatch(r"[A-Z0-9]{10}", key_id) is None \
            or not private_key.startswith("-----BEGIN PRIVATE KEY-----"):
        raise BuildError("The existing App Store Connect signing credentials are incomplete.")

    output_root = input_root / "signed-simulator-app"
    if output_root.exists() or output_root.is_symlink():
        raise BuildError("The signed simulator output path already exists.")
    output_root.mkdir(mode=0o700)
    derived_data = scratch_root / "billing-simulator-derived-data"
    log_flutter = output_root / "flutter-build.log"
    log_xcode = output_root / "xcodebuild.log"
    auth_key = stage_apple_api_key(scratch_root, key_id, private_key)
    os.environ.pop("APPLE_API_PRIVATE_KEY", None)
    private_key = ""
    environment = os.environ.copy()
    environment["DEVELOPMENT_TEAM"] = team_id
    environment["CODE_SIGN_STYLE"] = "Automatic"
    environment["CODE_SIGNING_ALLOWED"] = "YES"
    environment["CODE_SIGN_IDENTITY"] = "Apple Development"
    environment["PLEAZYNG_APPLE_SOURCE_ROOT"] = str(workspace)

    try:
        run_to_private_log([
            "flutter", "build", "ios", "--debug", "--simulator", "--no-codesign", "--no-pub",
            "--dart-define=SUPPORTER_MODE=iap", "--dart-define=ENABLE_UPDATE_CHECK=false",
            f"--dart-define-from-file={defines_path}",
        ], log_flutter, cwd=workspace, env=environment)
        workspace_file = workspace / "ios/Runner.xcworkspace"
        result_bundle = scratch_root / "billing-simulator-signing.xcresult"
        run_to_private_log([
            "/usr/bin/xcodebuild", "-workspace", str(workspace_file), "-scheme", "Runner",
            "-configuration", "Debug", "-sdk", "iphonesimulator",
            "-destination", "generic/platform=iOS Simulator",
            "-derivedDataPath", str(derived_data), "-resultBundlePath", str(result_bundle),
            "-allowProvisioningUpdates", "-authenticationKeyPath", str(auth_key),
            "-authenticationKeyID", key_id, "-authenticationKeyIssuerID", issuer_id,
            "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES",
            "CODE_SIGN_STYLE=Automatic", f"DEVELOPMENT_TEAM={team_id}",
            "CODE_SIGN_IDENTITY=Apple Development",
        ], log_xcode, cwd=workspace, env=environment)
    finally:
        try:
            auth_key.unlink()
        except FileNotFoundError:
            pass
        environment.pop("APPLE_API_PRIVATE_KEY", None)

    app = derived_data / "Build/Products/Debug-iphonesimulator/Pleazyng.app"
    if not app.is_dir() or app.is_symlink():
        raise BuildError("Xcode completed without producing the Pleazyng Simulator app bundle.")
    with (app / "Info.plist").open("rb") as stream:
        info = plistlib.load(stream)
    if info.get("CFBundleIdentifier") != "org.snapetech.pleazyng":
        raise BuildError("The signed simulator bundle has an unexpected identifier.")
    team, authority = signature_details(app)
    if team != team_id:
        raise BuildError("The simulator app signature belongs to a different Apple development team.")
    try:
        subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(app)],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except subprocess.CalledProcessError as error:
        raise BuildError("The signed simulator app failed nested code-signature verification.") from error

    preserved = output_root / "Pleazyng.app"
    subprocess.run(["/usr/bin/ditto", str(app), str(preserved)], check=True)
    signed_team, signed_authority = signature_details(preserved)
    receipt = {
        "source_sha": os.environ.get("GITHUB_SHA", ""),
        "workflow_run_id": os.environ.get("GITHUB_RUN_ID", ""),
        "bundle_id": info["CFBundleIdentifier"],
        "version": info.get("CFBundleShortVersionString", ""),
        "build": info.get("CFBundleVersion", ""),
        "team_id": signed_team,
        "signing_authority": signed_authority,
        "sandbox_worker": "pleazyng-billing-test.snape.tech",
        "worker_capabilities": {
            "available": worker_capabilities["available"],
            "nativePurchases": worker_capabilities["nativePurchases"],
            "nativeTips": worker_capabilities["nativeTips"],
        },
        "defines_file": "removed before the build job exits",
        "artifact_upload": False,
    }
    receipt_path = output_root / "build-receipt.json"
    receipt_path.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    os.chmod(receipt_path, 0o600)
    return preserved


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", type=Path, required=True)
    parser.add_argument("--scratch-root", type=Path, required=True)
    parser.add_argument("--input-root", type=Path, required=True)
    args = parser.parse_args()
    try:
        app = build(args.workspace.resolve(), args.scratch_root.resolve(), args.input_root)
    except BuildError as error:
        print(f"Apple billing sandbox build stopped: {error}", file=sys.stderr)
        return 1
    print(f"Apple billing sandbox app built and signed: {app}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
