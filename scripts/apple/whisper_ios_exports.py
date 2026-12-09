#!/usr/bin/env python3
"""Keep Whisper's complete Flutter bridge public while source linking iOS.

Only the Release device target uses this export boundary. The pinned upstream
sources, CPU/Accelerate backend, model formats and bridge options are unchanged.
The linker can then discard implementation entry points with no live callers.
This does not edit an already-linked framework or its export trie.
"""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import re
import sys
from urllib.parse import unquote, urljoin, urlparse


ROOT = Path(__file__).resolve().parents[2]
RUNTIME = "flutter_whisper_ggml"
LOCK_NAME = "whisper-ios-exports.lock.json"
EXPORTS_NAME = "Whisper.exports"
POLICY = "complete-flutter-whisper-bridge-v1"


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def tree_hash(package: Path, relative: str) -> str:
    directory = package / relative
    if not directory.is_dir() or directory.is_symlink():
        raise ValueError(f"Missing or linked Whisper source directory: {relative}")
    manifest = {}
    for path in sorted(directory.rglob("*")):
        if path.is_symlink():
            raise ValueError("Whisper source files must not contain symlinks")
        if path.is_file():
            manifest[path.relative_to(package).as_posix()] = sha256(path)
    return hashlib.sha256(json.dumps(manifest, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def read_policy(root: Path) -> dict:
    directory = root / "scripts/apple"
    lock = json.loads((directory / LOCK_NAME).read_text())
    exports = (directory / EXPORTS_NAME).read_text().splitlines()
    if (lock.get("schema_version") != 1 or lock.get("policy") != POLICY
            or len(exports) != 35 or len(set(exports)) != len(exports)
            or exports != lock.get("exports")
            or len([name for name in exports if name.startswith("_fw_")]) != 31
            or any(not re.fullmatch(r"_[A-Za-z0-9_$]+", name) for name in exports)):
        raise ValueError("Invalid complete Whisper bridge export policy")
    return lock


def package_root(root: Path) -> Path:
    config = root / ".dart_tool/package_config.json"
    rows = [row for row in json.loads(config.read_text())["packages"] if row.get("name") == RUNTIME]
    if len(rows) != 1:
        raise ValueError("Resolve the pinned Flutter Whisper package before CocoaPods")
    uri = urlparse(urljoin(config.as_uri(), rows[0]["rootUri"]))
    if uri.scheme != "file" or uri.netloc:
        raise ValueError("Whisper must resolve to a local verified package")
    return Path(unquote(uri.path)).resolve(strict=True)


def validate_consumers(root: Path, lock: dict) -> None:
    # All package FFI bindings are pinned separately. App code must not acquire
    # a new private GGML/Whisper API through a direct dynamic lookup. Keep the
    # harmless model-directory literal; no UI text or general service file is
    # hashed here. Direct native imports are also checked in the final IPA.
    allowed = set(lock["allowed_app_private_name_literals"])
    for path in (root / "lib").rglob("*.dart"):
        text = path.read_text()
        literals = set(re.findall(r"['\"]((?:ggml_|whisper_)\w+)['\"]", text))
        if literals - allowed or re.search(r"['\"][^'\"]*flutter_whisper_ggml\.framework", text):
            raise ValueError(f"New direct Whisper implementation consumer: {path.relative_to(root)}")
    for relative in ("ios/Runner", "shared/apple", "native"):
        directory = root / relative
        for path in directory.rglob("*"):
            if path.is_file() and path.suffix in (".c", ".cc", ".cpp", ".h", ".m", ".mm", ".swift"):
                if re.search(r"#\s*include\s*[<\"](?:whisper|ggml(?:-[\w-]+)?)\.h[>\"]", path.read_text()):
                    raise ValueError(f"New native Whisper implementation consumer: {path.relative_to(root)}")


def validate_inputs(root: Path, lock: dict, package: Path | None = None) -> dict:
    package = package_root(root) if package is None else package.resolve(strict=True)
    pin = lock["package"]
    entry = re.search(r"(?m)^  flutter_whisper_ggml:\n((?:    .*\n)+)", (root / "pubspec.lock").read_text())
    if (entry is None or pin["pub_archive_sha256"] not in entry[1]
            or not re.search(rf'(?m)^    version: "{re.escape(pin["version"])}"$', entry[1])):
        raise ValueError("Whisper package version or archive pin changed")
    for relative, digest in pin["files"].items():
        path = package / relative
        if path.is_symlink() or not path.is_file() or sha256(path) != digest:
            raise ValueError(f"Pinned Whisper input changed: {relative}")
    for relative, digest in pin["trees"].items():
        if tree_hash(package, relative) != digest:
            raise ValueError(f"Pinned Whisper source tree changed: {relative}")
    header = (package / "windows/include/flutter_whisper/flutter_whisper_bridge.h").read_text()
    declared = re.findall(r"FW_EXPORT[^;]*?\b(fw_[a-z0-9_]+)\s*\(", header)
    if len(declared) != 31 or {"_" + name for name in declared} != {
            name for name in lock["exports"] if name.startswith("_fw_")}:
        raise ValueError("Whisper's complete public bridge no longer matches its export policy")
    validate_consumers(root, lock)
    return {"package_root": str(package), "package_version": pin["version"],
            "pub_archive_sha256": pin["pub_archive_sha256"],
            "lock_sha256": sha256(root / "scripts/apple" / LOCK_NAME)}


def macho_reader(root: Path):
    # Reuse the tested bounded export-trie/ordinal reader in a separate module
    # instance. Its DV-specific policy is never invoked or changed on disk.
    spec = importlib.util.spec_from_file_location(
        "pleazyng_whisper_macho", root / "tools/dv-engine/apple_runtime_abi.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.RUNTIME = RUNTIME
    return module


def verify_binary(root: Path, binary: Path, lock: dict, consumers: list[Path] = ()) -> dict:
    if binary.is_symlink() or not binary.is_file():
        raise ValueError("Whisper framework executable is missing or linked")
    reader = macho_reader(root)
    footprint, slices = reader.read_image(binary)
    if len(slices) != 1 or slices[0]["architecture"] != "arm64":
        raise ValueError("Release iOS Whisper requires its existing single arm64 slice")
    measured, abi = footprint["slices"][0], slices[0]
    expected = set(lock["exports"])
    if (abi["filetype"] != 6 or Path(abi["install_name"] or "").name != RUNTIME
            or set(abi["exports"]) != expected
            or any(flags & 0x1b for flags in abi["exports"].values())):
        raise ValueError("Whisper must export exactly its complete bridge and framework identity")
    minimum = tuple(map(int, measured.get("minimum_os", "999.0.0").split(".")))
    if measured.get("platform") != "ios" or minimum > tuple(lock["maximum_deployment_target"]):
        raise ValueError("Whisper changed its iOS platform or raised the app support floor")
    checked, imports = 0, set()
    for consumer in sorted(set(consumers)):
        if consumer.resolve() == binary.resolve():
            continue
        if consumer.is_symlink() or not consumer.is_file():
            raise ValueError("Missing or linked native consumer while checking Whisper")
        for _, part in reader._MACHO._slices(memoryview(consumer.read_bytes())):
            row = reader._slice_abi(part)
            found = set(row["runtime_imports"])
            if found and (row["architecture"] != "arm64" or not found <= expected):
                raise ValueError(f"{consumer.name} imports a private Whisper implementation symbol")
            imports.update(found)
            checked += 1
    return {"verified": True, "policy": POLICY, "exports": sorted(expected),
            "binary_bytes": footprint["bytes"], "binary_sha256": footprint["sha256"],
            "runtime_sections_sha256": measured["runtime_sections_sha256"],
            "checked_consumer_slices": checked, "linked_whisper_imports": sorted(imports)}


def verify_bundle(root: Path, app: Path, lock: dict) -> dict:
    def executable(bundle: Path) -> Path:
        if bundle.is_symlink():
            raise ValueError("Unexpected linked native bundle while checking Whisper")
        info = plistlib.loads((bundle / "Info.plist").read_bytes())
        name = info.get("CFBundleExecutable")
        if not isinstance(name, str) or not name or Path(name).name != name or name in (".", ".."):
            raise ValueError("Invalid native executable while checking Whisper")
        return bundle / name

    frameworks = app / "Frameworks"
    binary = executable(frameworks / f"{RUNTIME}.framework")
    consumers = [executable(app), *[executable(path) for path in frameworks.glob("*.framework")]]
    return verify_binary(root, binary, lock, consumers)


def xcode_active(environment: dict[str, str]) -> bool:
    return environment.get("CONFIGURATION") == "Release" and environment.get("PLATFORM_NAME") == "iphoneos"


def verify_xcode(root: Path, lock: dict, environment: dict[str, str]) -> dict:
    if not xcode_active(environment):
        return {"verified": False, "reason": "Unchanged non-Release or non-device Whisper target"}
    identity = validate_inputs(root, lock)
    package = Path(identity["package_root"])
    if (environment.get("ARCHS", "").split() != ["arm64"]
            or Path(environment.get("PODS_TARGET_SRCROOT", "")).resolve() != package / "ios"
            or environment.get("DEAD_CODE_STRIPPING") != "YES"
            or Path(environment.get("EXPORTED_SYMBOLS_FILE", "")).resolve()
            != root / "scripts/apple" / EXPORTS_NAME):
        raise ValueError("Whisper source-link settings differ from the reviewed device profile")
    binary = Path(environment["TARGET_BUILD_DIR"]) / environment["EXECUTABLE_PATH"]
    return {**verify_binary(root, binary, lock), "source_identity": identity}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, default=ROOT)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--prepare", action="store_true")
    action.add_argument("--xcode-verify", action="store_true")
    action.add_argument("--verify-bundle", type=Path)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    root = args.source_root.resolve(strict=True)
    lock = read_policy(root)
    if args.prepare:
        result = validate_inputs(root, lock)
    elif args.xcode_verify:
        result = verify_xcode(root, lock, dict(os.environ))
    else:
        result = verify_bundle(root, args.verify_bundle, lock)
    text = json.dumps(result, indent=2) + "\n"
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(text)
    else:
        print(text, end="")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError) as error:
        print(f"Whisper iOS export verification failed: {error}", file=sys.stderr)
        raise SystemExit(1)
