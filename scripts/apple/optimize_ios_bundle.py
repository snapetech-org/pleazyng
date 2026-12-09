#!/usr/bin/env python3
"""Reduce a staged iOS Release bundle before Xcode signs the host application.

Only copied frameworks are changed. The source/cache frameworks, external
dSYMs, code, exports, and native speech implementation are preserved. Each
changed framework is prepared and signed in a sibling directory before it
replaces the original. The receipt describes raw bundle bytes, not App Store
download bytes.
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import math
import os
from pathlib import Path
import plistlib
import shlex
import shutil
import struct
import subprocess
import tempfile


WEB_PREFIX = "packages/flutter_whisper_ggml/assets/web/"
WEB_ASSETS = frozenset(WEB_PREFIX + name for name in (
    "README.md", "flutter_whisper.js", "flutter_whisper.wasm",
    "flutter_whisper_worker.js",
))
RECEIPT_NAME = "pleazyng-ios-size-cleanup.json"


class BundleSizeError(ValueError):
    """The bundle cannot be safely optimized."""


class _Codec:
    """The StandardMessageCodec types used by Flutter's asset manifest.

Flutter serializes map/list/string/bool/null/integer/double values, including
aligned doubles for image DPR variants. Reject unknown types instead of
silently damaging a manifest produced by a different Flutter format.
"""

    def __init__(self, data: bytes = b""):
        self.data = data
        self.offset = 0
        self.output = bytearray()

    def take(self, length: int) -> bytes:
        if length < 0 or self.offset + length > len(self.data):
            raise BundleSizeError("Truncated Flutter asset manifest")
        result = self.data[self.offset:self.offset + length]
        self.offset += length
        return result

    def size(self) -> int:
        value = self.take(1)[0]
        return value if value < 254 else struct.unpack("<H" if value == 254 else "<I", self.take(2 if value == 254 else 4))[0]

    def read(self, depth: int = 0):
        if depth > 32:
            raise BundleSizeError("Flutter asset manifest is nested too deeply")
        tag = self.take(1)[0]
        if tag <= 2:
            return (None, True, False)[tag]
        if tag in (3, 4):
            return struct.unpack("<i" if tag == 3 else "<q", self.take(4 if tag == 3 else 8))[0]
        if tag == 6:
            self.take((-self.offset) % 8)
            value, = struct.unpack("<d", self.take(8))
            if not math.isfinite(value):
                raise BundleSizeError("Non-finite image scale in Flutter asset manifest")
            return value
        if tag == 7:
            return self.take(self.size()).decode("utf-8")
        if tag in (12, 13):
            length = self.size()
            if length > len(self.data):
                raise BundleSizeError("Invalid Flutter asset manifest collection size")
            if tag == 12:
                return [self.read(depth + 1) for _ in range(length)]
            result = {}
            for _ in range(length):
                key = self.read(depth + 1)
                if not isinstance(key, str) or key in result:
                    raise BundleSizeError("Invalid or duplicate Flutter asset manifest key")
                result[key] = self.read(depth + 1)
            return result
        raise BundleSizeError(f"Unsupported Flutter asset manifest type: {tag}")

    def put_size(self, length: int) -> None:
        if length < 254:
            self.output.append(length)
        elif length <= 65535:
            self.output.extend(b"\xfe" + struct.pack("<H", length))
        else:
            self.output.extend(b"\xff" + struct.pack("<I", length))

    def write(self, value) -> None:
        if value is None or isinstance(value, bool):
            self.output.append(0 if value is None else 1 if value else 2)
        elif isinstance(value, int):
            small = -(2 ** 31) <= value < 2 ** 31
            self.output.append(3 if small else 4)
            self.output.extend(struct.pack("<i" if small else "<q", value))
        elif isinstance(value, float):
            self.output.append(6)
            self.output.extend(b"\0" * ((-len(self.output)) % 8))
            self.output.extend(struct.pack("<d", value))
        elif isinstance(value, str):
            self.output.append(7)
            encoded = value.encode("utf-8")
            self.put_size(len(encoded))
            self.output.extend(encoded)
        elif isinstance(value, list):
            self.output.append(12)
            self.put_size(len(value))
            for item in value:
                self.write(item)
        elif isinstance(value, dict):
            self.output.append(13)
            self.put_size(len(value))
            for key, item in value.items():
                self.write(key)
                self.write(item)
        else:
            raise BundleSizeError("Unsupported Flutter asset manifest value")


def decode_manifest(data: bytes) -> dict:
    codec = _Codec(data)
    value = codec.read()
    if codec.offset != len(data) or not isinstance(value, dict):
        raise BundleSizeError("Invalid Flutter asset manifest envelope")
    return value


def encode_manifest(value: dict) -> bytes:
    codec = _Codec()
    codec.write(value)
    return bytes(codec.output)


def filtered_manifest(value: dict) -> dict:
    result = {}
    for key, variants in value.items():
        if not isinstance(key, str) or not isinstance(variants, list):
            raise BundleSizeError("Invalid Flutter asset manifest entry")
        if key in WEB_ASSETS:
            continue
        retained = []
        for variant in variants:
            asset = variant if isinstance(variant, str) else variant.get("asset") if isinstance(variant, dict) else None
            if not isinstance(asset, str):
                raise BundleSizeError("Invalid Flutter asset manifest variant")
            if asset not in WEB_ASSETS:
                retained.append(variant)
        if retained or not variants:
            result[key] = retained
    return result


def asset_changes(assets: Path) -> tuple[dict[str, bytes], list[str]]:
    """Plan all edits before deleting anything; keep binary/legacy manifests coherent."""
    if not assets.is_dir():
        return {}, []
    removed = sorted(name for name in WEB_ASSETS if (assets / name).is_file())
    edits = {}
    for name in ("AssetManifest.bin", "AssetManifest.json", "AssetManifest.bin.json"):
        path = assets / name
        if not path.is_file():
            continue
        raw = path.read_bytes()
        if name == "AssetManifest.json":
            original = json.loads(raw)
        else:
            binary = base64.b64decode(json.loads(raw), validate=True) if name.endswith(".json") else raw
            original = decode_manifest(binary)
        changed = filtered_manifest(original)
        if original == changed:
            continue
        if name == "AssetManifest.json":
            encoded = json.dumps(changed, ensure_ascii=False, separators=(",", ":")).encode()
        else:
            encoded = encode_manifest(changed)
            if name.endswith(".json"):
                encoded = json.dumps(base64.b64encode(encoded).decode("ascii")).encode()
        edits[name] = encoded
    if removed and not any((assets / name).is_file() for name in ("AssetManifest.bin", "AssetManifest.json")):
        raise BundleSizeError("Whisper web files exist without a supported Flutter asset manifest")
    return edits, removed


def _slices(data: bytes) -> list[bytes]:
    magic = data[:4]
    if magic in (b"\xcf\xfa\xed\xfe", b"\xfe\xed\xfa\xcf"):
        return [data]
    if magic not in (b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf") or len(data) < 8:
        raise BundleSizeError("Expected a 64-bit iOS Mach-O framework")
    count, = struct.unpack_from(">I", data, 4)
    wide = magic == b"\xca\xfe\xba\xbf"
    record_size = 32 if wide else 20
    if not 1 <= count <= 16 or 8 + count * record_size > len(data):
        raise BundleSizeError("Invalid Mach-O architecture table")
    result = []
    for index in range(count):
        record = struct.unpack_from(">IIQQII" if wide else ">IIIII", data, 8 + index * record_size)
        offset, length = record[2:4]
        if length < 32 or offset + length > len(data):
            raise BundleSizeError("Invalid Mach-O architecture slice")
        result.append(data[offset:offset + length])
    return result


def symbol_inventory(path: Path) -> dict:
    """Count strip-safe locals and fingerprint every external symbol/export trie."""
    externals, exports, uuids = set(), set(), set()
    local_count = 0
    for data in _slices(path.read_bytes()):
        endian = "<" if data[:4] == b"\xcf\xfa\xed\xfe" else ">" if data[:4] == b"\xfe\xed\xfa\xcf" else None
        if endian is None or len(data) < 32:
            raise BundleSizeError("Unsupported Mach-O architecture slice")
        _, cpu, subtype, filetype, commands, command_bytes, _, _ = struct.unpack_from(endian + "8I", data)
        if filetype != 6 or commands > 4096 or 32 + command_bytes > len(data):
            raise BundleSizeError("Expected a valid dynamic framework Mach-O")
        arch = (cpu, subtype)
        cursor = 32
        for _ in range(commands):
            if cursor + 8 > 32 + command_bytes:
                raise BundleSizeError("Invalid Mach-O load commands")
            command, length = struct.unpack_from(endian + "II", data, cursor)
            if length < 8 or cursor + length > 32 + command_bytes:
                raise BundleSizeError("Invalid Mach-O load command length")
            if command == 2:
                if length < 24:
                    raise BundleSizeError("Truncated Mach-O symbol table command")
                symoff, count, stroff, strsize = struct.unpack_from(endian + "4I", data, cursor + 8)
                if symoff + count * 16 > len(data) or stroff + strsize > len(data):
                    raise BundleSizeError("Invalid Mach-O symbol table bounds")
                strings = data[stroff:stroff + strsize]
                for offset in range(symoff, symoff + count * 16, 16):
                    index, kind, section, description, value = struct.unpack_from(endian + "IBBHQ", data, offset)
                    if index >= len(strings):
                        raise BundleSizeError("Invalid Mach-O symbol name offset")
                    end = strings.find(b"\0", index)
                    if end < 0:
                        raise BundleSizeError("Unterminated Mach-O symbol name")
                    # Apple's linker retains an N_OPT toolchain marker even in
                    # otherwise stripped dylibs. It is not useful debug data.
                    if kind == 0x3c:
                        continue
                    if kind & 0xe0 or not kind & 1:
                        local_count += 1
                    else:
                        externals.add((arch, strings[index:end], kind, section, description, value))
            elif command in (0x22, 0x80000022, 0x80000033):
                field_offset = 40 if command in (0x22, 0x80000022) else 8
                if length < field_offset + 8:
                    raise BundleSizeError("Truncated Mach-O export command")
                offset, size = struct.unpack_from(endian + "II", data, cursor + field_offset)
                if offset + size > len(data):
                    raise BundleSizeError("Invalid Mach-O export trie bounds")
                exports.add((arch, hashlib.sha256(data[offset:offset + size]).digest()))
            elif command == 0x1b:
                if length != 24:
                    raise BundleSizeError("Invalid Mach-O UUID command")
                uuids.add((arch, data[cursor + 8:cursor + 24]))
            cursor += length
    return {"local_count": local_count, "externals": externals, "exports": exports, "uuids": uuids}


def _run(arguments: list[str]) -> bytes:
    return subprocess.run(arguments, check=True, capture_output=True).stdout


def _entitlements(framework: Path) -> dict:
    result = subprocess.run(["codesign", "--display", "--entitlements", ":-", str(framework)], capture_output=True)
    if result.returncode:
        if b"not signed at all" in result.stderr:
            return {}
        raise subprocess.CalledProcessError(result.returncode, result.args, result.stdout, result.stderr)
    if not result.stdout.strip():
        return {}
    value = plistlib.loads(result.stdout)
    if not isinstance(value, dict):
        raise BundleSizeError("Framework entitlements are not a dictionary")
    return value


def _bundle_bytes(path: Path) -> int:
    return sum(item.stat().st_size for item in path.rglob("*") if item.is_file())


def _check_paths(framework: Path) -> None:
    # iOS frameworks are flat bundles. Never follow a link into a package cache,
    # another build product, or the host's filesystem during a packaging edit.
    if framework.is_symlink() or any(path.is_symlink() for path in framework.rglob("*")):
        raise BundleSizeError(f"Refusing to modify a symlinked iOS framework: {framework.name}")


def optimize_framework(framework: Path, *, identity: str, keychain: str | None) -> dict | None:
    _check_paths(framework)
    info = plistlib.loads((framework / "Info.plist").read_bytes())
    executable = info.get("CFBundleExecutable")
    if not isinstance(executable, str) or not executable or Path(executable).name != executable:
        raise BundleSizeError(f"Invalid framework executable: {framework.name}")
    binary = framework / executable
    original = symbol_inventory(binary)
    edits, removed = asset_changes(framework / "flutter_assets") if framework.name == "App.framework" else ({}, [])
    if not original["local_count"] and not edits and not removed:
        return None
    before = _bundle_bytes(framework)
    entitlements = _entitlements(framework)
    with tempfile.TemporaryDirectory(prefix=".pleazyng-size-", dir=framework.parent.parent.parent) as temporary:
        work = Path(temporary)
        staged = work / framework.name
        shutil.copytree(framework, staged)
        staged_binary = staged / executable
        removed_symbols = 0
        if original["local_count"]:
            stripped = work / "stripped-binary"
            _run(["xcrun", "strip", "-S", "-x", "-o", str(stripped), str(staged_binary)])
            stripped.chmod(staged_binary.stat().st_mode & 0o777)
            current = symbol_inventory(stripped)
            if (current["local_count"] > original["local_count"]
                    or any(current[key] != original[key] for key in ("externals", "exports", "uuids"))):
                raise BundleSizeError(f"Strip changed public symbols, exports or UUID: {framework.name}")
            removed_symbols = original["local_count"] - current["local_count"]
            # The linker may retain local symbols required by relocations. If
            # strip leaves the bytes unchanged, avoid pointless re-signing on
            # an incremental build while still applying any resource edits.
            if stripped.read_bytes() == staged_binary.read_bytes() and not edits and not removed:
                return None
            stripped.replace(staged_binary)
        assets = staged / "flutter_assets"
        for name, contents in edits.items():
            (assets / name).write_bytes(contents)
        for name in removed:
            (assets / name).unlink()
        sign = ["codesign", "--force", "--sign", identity, "--timestamp=none",
                "--preserve-metadata=identifier,flags,requirements", "--generate-entitlement-der"]
        if keychain:
            sign += ["--keychain", keychain]
        if entitlements:
            entitlement_file = work / "entitlements.plist"
            entitlement_file.write_bytes(plistlib.dumps(entitlements))
            sign += ["--entitlements", str(entitlement_file)]
        _run([*sign, str(staged)])
        _run(["codesign", "--verify", "--strict", str(staged)])
        if _entitlements(staged) != entitlements:
            raise BundleSizeError(f"Re-signing changed framework entitlements: {framework.name}")
        signed = symbol_inventory(staged_binary)
        if any(signed[key] != original[key] for key in ("externals", "exports", "uuids")):
            raise BundleSizeError(f"Re-signing changed framework exports or UUID: {framework.name}")
        after = _bundle_bytes(staged)
        # The staging directory is a sibling on the same volume, outside the
        # host app. Restore the original if installing the signed copy fails.
        backup = work / "original-framework"
        framework.rename(backup)
        try:
            staged.rename(framework)
        except BaseException:
            backup.rename(framework)
            raise
    return {"framework": framework.name, "bytes_before": before, "bytes_after": after,
            "raw_bytes_removed": before - after, "local_symbols_removed": removed_symbols,
            "removed_assets": removed, "rewritten_manifests": sorted(edits),
            "exports_preserved": True, "uuid_preserved": True, "signature_verified": True}


def optimize_bundle(app: Path, *, identity: str, keychain: str | None = None) -> dict:
    if not identity or identity == "-":
        raise BundleSizeError("A real iOS signing identity is required before modifying frameworks")
    if not app.is_dir() or app.suffix != ".app" or app.is_symlink():
        raise BundleSizeError("Expected the current Xcode app build product")
    frameworks = app / "Frameworks"
    if not frameworks.is_dir() or frameworks.is_symlink():
        raise BundleSizeError("Expected the current Xcode Frameworks directory")
    info = plistlib.loads((app / "Info.plist").read_bytes())
    before = _bundle_bytes(app)
    changes = []
    for framework in sorted(frameworks.glob("*.framework")):
        result = optimize_framework(framework, identity=identity, keychain=keychain)
        if result is not None:
            changes.append(result)
    after = _bundle_bytes(app)
    return {"schema_version": 1, "platform": "ios", "scope": "staged_frameworks_before_host_signing",
            "app_bundle_id": info.get("CFBundleIdentifier"),
            "app_version": info.get("CFBundleShortVersionString"), "app_build": info.get("CFBundleVersion"),
            "bytes_before": before, "bytes_after": after, "raw_bytes_removed": before - after,
            "app_store_download_verified": False, "frameworks": changes}


def xcode_phase(environment: dict[str, str]) -> dict:
    if (environment.get("CONFIGURATION") != "Release" or environment.get("PLATFORM_NAME") != "iphoneos"
            or environment.get("CODE_SIGNING_ALLOWED") == "NO"):
        return {"schema_version": 1, "skipped": "Only signed iOS Release products are optimized"}
    required = ("TARGET_BUILD_DIR", "WRAPPER_NAME", "DERIVED_FILE_DIR", "EXPANDED_CODE_SIGN_IDENTITY")
    if any(not environment.get(key) for key in required):
        raise BundleSizeError("Xcode did not provide the app product, receipt directory or signing identity")
    if Path(environment["WRAPPER_NAME"]).name != environment["WRAPPER_NAME"]:
        raise BundleSizeError("Invalid Xcode app product name")
    flags = shlex.split(environment.get("OTHER_CODE_SIGN_FLAGS", ""))
    keychain = None
    for index, flag in enumerate(flags):
        if flag == "--keychain":
            if index + 1 == len(flags):
                raise BundleSizeError("Missing Xcode signing keychain path")
            keychain = flags[index + 1]
        elif flag.startswith("--keychain="):
            keychain = flag.split("=", 1)[1]
    app = Path(environment["TARGET_BUILD_DIR"]) / environment["WRAPPER_NAME"]
    destination = Path(environment.get("PLEAZYNG_SIZE_RECEIPT_PATH") or
                       str(Path(environment["DERIVED_FILE_DIR"]) / RECEIPT_NAME))
    if destination.resolve().is_relative_to(app.resolve()):
        raise BundleSizeError("The size receipt must stay outside the signed app bundle")
    report = optimize_bundle(app, identity=environment["EXPANDED_CODE_SIGN_IDENTITY"], keychain=keychain)
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(json.dumps(report, indent=2) + "\n")
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xcode-phase", action="store_true", required=True)
    parser.parse_args()
    try:
        print(json.dumps(xcode_phase(dict(os.environ)), indent=2))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(f"iOS bundle size cleanup failed: {error}") from error
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
