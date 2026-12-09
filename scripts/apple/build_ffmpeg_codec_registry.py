#!/usr/bin/env python3
"""Compile the reviewed iOS FFmpeg registry without changing vendor archives.

Only a Release/iphoneos/arm64 build gets the explicit registry object. The
original codec implementations, helpers, public headers and build configuration
remain the pinned SwiftPM inputs. A separate compiled data probe verifies the
private FFCodec ABI without executing an iOS binary on the build host.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import struct
import subprocess
import tempfile

if __package__:
    from . import prune_static_mpv_frameworks as packages
    from . import verify_ffmpeg_codec_registry as verification
else:
    import prune_static_mpv_frameworks as packages
    import verify_ffmpeg_codec_registry as verification


ROOT = Path(__file__).resolve().parents[2]
LOCK = "scripts/apple/ffmpeg-codec-registry.lock.json"
SOURCE = "scripts/apple/ffmpeg-codec-registry"
OUTPUT = "pleazyng-codec-registry"
DEPLOYMENT_TARGET = "14.0"
SOURCE_SUFFIXES = {".dart", ".swift", ".c", ".cc", ".cpp", ".m", ".mm", ".h", ".hpp"}
API_PATTERN = re.compile(
    r"\b(?:avcodec_(?:find_encoder(?:_by_name)?|send_frame|receive_packet|encode_subtitle)"
    r"|av_codec_is_encoder|ff_[A-Za-z0-9_]+_encoder"
    r"|mpv_(?:create|initialize|set_option(?:_string)?|load_config_file)|createMpvContext)\b"
)
ABI_VALUES = [8, 56, 176, 0, 20, 24, 60, 96]
ABI_FLAGS = 0xAD345678
ABI_SOURCE = """#include <stddef.h>
#include "libavcodec/codec_internal.h"
const unsigned long long pleazyng_ffmpeg_abi[] = {
    sizeof(void *), sizeof(AVCodec), sizeof(FFCodec), offsetof(AVCodec, name),
    offsetof(AVCodec, id), offsetof(AVCodec, capabilities),
    offsetof(FFCodec, priv_data_size), offsetof(FFCodec, cb)
};
const FFCodec pleazyng_ffmpeg_layout = {
    .caps_internal = 0x345678, .is_decoder = 1, .color_ranges = 2,
    .alpha_modes = 1, .cb_type = 5, .priv_data_size = 0x12345678
};
"""


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_file(path: Path, maximum: int = 2 * 1024**2) -> bytes:
    require(path.is_file() and not path.is_symlink(), f"Missing regular input: {path}")
    require(0 < path.stat().st_size <= maximum, f"Invalid input size: {path}")
    data = path.read_bytes()
    require(0 < len(data) <= maximum, f"Input changed while reading: {path}")
    return data


def source_region(text: str, start: str, end: str) -> bytes:
    # Reviewed method boundaries use their complete declaration and matching
    # declaration indentation. No line numbers or surrounding UI text are pinned.
    lines = text.splitlines(keepends=True)
    positions = [i for i, line in enumerate(lines) if line.rstrip("\r\n") == start]
    require(len(positions) == 1, "A reviewed codec consumer declaration changed")
    first = positions[0]
    last = next((i for i in range(first + 1, len(lines)) if lines[i].rstrip("\r\n") == end), None)
    require(last is not None, "A reviewed codec consumer method is incomplete")
    return "".join(lines[first:last + 1]).encode()


def api_inventory(root: Path) -> dict:
    result = {}
    for folder in ("lib", "ios/Runner", "shared/apple", "native"):
        for path in sorted((root / folder).rglob("*")):
            if path.suffix not in SOURCE_SUFFIXES or not path.is_file():
                continue
            matches = [line.strip() for line in path.read_text().splitlines() if API_PATTERN.search(line)]
            if matches:
                result[path.relative_to(root).as_posix()] = matches
    return result


def validate_consumers(root: Path, lock: dict) -> None:
    for relative, expected in lock["consumer_files"].items():
        require(digest(read_file(root / relative)) == expected,
                f"Review the codec profile after changing its native boundary: {relative}")
    for region in lock["consumer_regions"]:
        text = read_file(root / region["path"]).decode()
        require(digest(source_region(text, region["start_line"], region["end_line"])) == region["sha256"],
                f"Review the codec profile after changing its init/command consumer: {region['path']}")
    require(api_inventory(root) == lock["consumer_api_inventory"],
            "Review the codec profile after adding or changing a native encoder/init API route")


def load_lock(root: Path = ROOT) -> dict:
    lock, expected, _ = verification.load_profile(root)
    require(lock["deployment_target"] == DEPLOYMENT_TARGET, "The codec object must preserve the vendor iOS 14 floor")
    require(len(lock["registry"]["records"]) == 719 and len(expected) == 538
            and lock["profile"]["decoder_count"] == 530 and lock["profile"]["encoder_count"] == 8,
            "Review the codec preservation profile before changing its counts")
    for relative, expected_hash in lock["sources"].items():
        require(relative.startswith(SOURCE + "/") and ".." not in Path(relative).parts,
                "Invalid pinned codec source path")
        require(digest(read_file(root / relative)) == expected_hash, f"Pinned FFmpeg source changed: {relative}")
    validate_consumers(root, lock)
    return lock


def generated_registry(lock: dict, *, full: bool = False) -> str:
    symbols = ([row["symbol"] for row in lock["registry"]["records"]] if full
               else lock["registry"]["retained_symbols"])
    return ("static const FFCodec * const codec_list[] = {\n"
            + "".join("    &" + symbol.removeprefix("_") + ",\n" for symbol in symbols)
            + "    NULL };\n")


class Object:
    """Bounded reader for a compiler-produced arm64 iOS relocatable object."""

    def __init__(self, raw: bytes):
        self.raw = raw
        require(32 <= len(raw) <= 4 * 1024**2, "Invalid registry object size")
        magic, cpu, subtype, kind, count, command_bytes, self.flags, _ = self.unpack("<8I", 0)
        require((magic, cpu, subtype, kind) == (0xFEEDFACF, 0x100000C, 0, 1),
                "Expected an arm64 Mach-O object, not LLVM bitcode or a simulator binary")
        require(count <= 64 and 32 + command_bytes <= len(raw), "Invalid object load commands")
        self.sections, self.symbols, self.version = [], [], None
        at, table = 32, None
        for _ in range(count):
            command, size = self.unpack("<II", at)
            require(size >= 8 and at + size <= 32 + command_bytes, "Invalid object command bounds")
            if command == 2:
                require(table is None and size == 24, "Invalid object symbol table")
                table = self.unpack("<4I", at + 8)
            elif command == 0x32:
                require(self.version is None and size >= 24, "Invalid object deployment metadata")
                self.version = self.unpack("<III", at + 8)
            elif command == 0x19:
                require(size >= 72, "Truncated object segment")
                total = self.unpack("<I", at + 64)[0]
                require(size == 72 + 80 * total, "Invalid object section count")
                for i in range(total):
                    name, segment, address, length, offset, _, reloc, nreloc, flags, _, _, _ = self.unpack(
                        "<16s16sQQIIIIIIII", at + 72 + 80 * i)
                    self.range(offset, length)
                    self.range(reloc, nreloc * 8)
                    self.sections.append({"name": segment.rstrip(b"\0").decode("ascii") + ","
                                          + name.rstrip(b"\0").decode("ascii"),
                                          "address": address, "size": length, "offset": offset,
                                          "reloc": reloc, "nreloc": nreloc, "flags": flags})
            at += size
        require(at == 32 + command_bytes and table is not None, "Missing complete object metadata")
        require(self.version is not None and self.version[:2] == (2, 14 << 16),
                "The codec object must target iOS devices with the original iOS 14 floor")
        require(self.flags & 0x2000, "The codec object lost per-symbol dead stripping")
        require(not any("__mod_init" in s["name"] or "__LLVM" in s["name"] for s in self.sections),
                "Unexpected initializer or LLVM payload in codec registry")
        offset, total, strings, string_size = table
        require(total <= 4096, "Excessive registry object symbols")
        self.range(offset, 16 * total)
        self.range(strings, string_size)
        for i in range(total):
            name, kind, section, desc, value = self.unpack("<IBBHQ", offset + 16 * i)
            require(name < string_size and section <= len(self.sections), "Invalid object symbol")
            end = raw.find(b"\0", strings + name, strings + string_size)
            require(end >= 0, "Unterminated object symbol")
            self.symbols.append({"name": raw[strings + name:end].decode("ascii"), "kind": kind,
                                 "section": section, "desc": desc, "value": value})

    def range(self, offset: int, size: int) -> bytes:
        require(0 <= offset <= len(self.raw) and 0 <= size <= len(self.raw) - offset, "Object range is out of bounds")
        return self.raw[offset:offset + size]

    def unpack(self, layout: str, offset: int) -> tuple:
        self.range(offset, struct.calcsize(layout))
        return struct.unpack_from(layout, self.raw, offset)

    def symbol(self, name: str) -> dict:
        matches = [s for s in self.symbols if s["name"] == name and s["kind"] & 0x0E == 0x0E]
        require(len(matches) == 1, f"Expected exactly one definition of {name}")
        return matches[0]

    def symbol_bytes(self, name: str, length: int) -> bytes:
        symbol = self.symbol(name)
        section = self.sections[symbol["section"] - 1]
        offset = symbol["value"] - section["address"]
        require(0 <= offset and offset + length <= section["size"], "Object data symbol is out of bounds")
        return self.range(section["offset"] + offset, length)

    def external_symbols(self) -> tuple[set[str], set[str]]:
        defined, undefined = set(), set()
        for symbol in self.symbols:
            kind = symbol["kind"]
            if kind & 0xE0 or not kind & 1:
                continue
            require(symbol["desc"] & 0xC0 == 0, "Unexpected weak registry symbol")
            if kind & 0x0E == 0 and symbol["value"] == 0:
                undefined.add(symbol["name"])
            elif kind & 0x0E == 0x0E:
                defined.add(symbol["name"])
            else:
                raise ValueError("Unexpected alias or common symbol in codec registry")
        return defined, undefined


def verify_object(raw: bytes, lock: dict, *, full: bool = False) -> dict:
    obj = Object(raw)
    defined, undefined = obj.external_symbols()
    expected = ([r["symbol"] for r in lock["registry"]["records"]] if full
                else lock["registry"]["retained_symbols"])
    require(defined == set(lock["registry"]["public_symbols"]), "Compiled codec registry changed its five C APIs")
    require(undefined == set(expected) | {"_strcmp"}, "Compiled codec registry changed its codec/helper references")
    symbol = obj.symbol("_codec_list")
    section = obj.sections[symbol["section"] - 1]
    start = symbol["value"] - section["address"]
    require(section["size"] == (len(expected) + 1) * 8 and start == 0,
            "Compiled codec pointer table has unexpected data or termination")
    require(obj.symbol_bytes("_codec_list", section["size"]) == bytes(section["size"]),
            "Compiled codec pointers must be relocations with a null terminator")
    refs = {}
    for i in range(section["nreloc"]):
        address, word = obj.unpack("<iI", section["reloc"] + 8 * i)
        index = word & 0xFFFFFF
        require(word >> 28 == 0 and word >> 27 & 1 and word >> 25 & 3 == 3
                and not word >> 24 & 1 and index < len(obj.symbols), "Unexpected codec pointer relocation")
        require(address not in refs, "Repeated codec pointer relocation")
        refs[address] = obj.symbols[index]["name"]
    require(sorted(refs) == list(range(0, len(expected) * 8, 8))
            and [refs[i] for i in sorted(refs)] == expected,
            "Compiled codec registry changed original decoder/encoder priority or order")
    return {"architecture": "arm64", "platform": "iOS", "deployment_target": DEPLOYMENT_TARGET,
            "registry_count": len(expected), "public_symbols": sorted(defined),
            "ordered_symbols_sha256": digest(json.dumps(expected).encode())}


def verify_abi(raw: bytes) -> dict:
    obj = Object(raw)
    defined, undefined = obj.external_symbols()
    require(defined == {"_pleazyng_ffmpeg_abi", "_pleazyng_ffmpeg_layout"} and not undefined,
            "Compiled FFCodec ABI probe has unexpected dependencies")
    values = list(struct.unpack("<8Q", obj.symbol_bytes("_pleazyng_ffmpeg_abi", 64)))
    require(values == ABI_VALUES, "The compiler changed the public/private FFCodec structure ABI")
    expected = bytearray(176)
    struct.pack_into("<II", expected, 56, ABI_FLAGS, 0x12345678)
    require(obj.symbol_bytes("_pleazyng_ffmpeg_layout", 176) == bytes(expected),
            "The compiler changed FFCodec capability, decoder, or callback bitfields")
    return {"layout_values": values, "bitfield_word_at_offset_56": ABI_FLAGS,
            "decoder_bit": 24, "callback_bits": [29, 30, 31]}


def source_packages(root: Path, environment: dict, explicit: Path | None = None) -> Path:
    roots = ([explicit] if explicit else []) + [Path(environment[name]) for name in
             ("APPLE_SOURCE_PACKAGES_DIR", "CLONED_SOURCE_PACKAGES_DIR_PATH") if environment.get(name)]
    if roots:
        resolved = {path.resolve() for path in roots}
        require(len(resolved) == 1, "Explicit Apple SourcePackages roots disagree")
        return next(iter(resolved))
    candidates = []
    if environment.get("BUILD_DIR"):
        build = Path(environment["BUILD_DIR"])
        candidates.extend((build / "SourcePackages", build.parent / "SourcePackages"))
        if len(build.parents) >= 2:
            candidates.append(build.parents[1] / "SourcePackages")
    if environment.get("APPLE_DERIVED_DATA_PATH"):
        candidates.append(Path(environment["APPLE_DERIVED_DATA_PATH"]) / "SourcePackages")
    candidates.append(root / "build/ios/SourcePackages")
    existing = {path.resolve() for path in candidates if (path / "artifacts/mpv-build").is_dir()}
    require(len(existing) == 1, "Missing or ambiguous Xcode SourcePackages inputs")
    return next(iter(existing))


def validate_artifacts(source: Path, root: Path, lock: dict) -> dict[str, Path]:
    resolved = root / "ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    require(packages.package_revision(source, resolved) == lock["mpv_build_revision"],
            "Review the codec profile after changing the native package revision")
    manifest = source / "checkouts/mpv-build/Package.swift"
    require(digest(read_file(manifest)) == lock["package_manifest_sha256"], "The selected native package manifest changed")
    artifacts = source / "artifacts/mpv-build"
    result = {}
    for name, spec in lock["artifacts"].items():
        matches = list(artifacts.rglob(name + ".xcframework"))
        require(len(matches) == 1 and matches[0].is_dir(), f"Expected exactly one selected {name} XCFramework")
        folder = matches[0].resolve()
        require(artifacts.resolve() in folder.parents, "An XCFramework escaped the selected artifact root")
        relative = Path(spec["device_path"])
        require(relative.parts[0] == name + ".xcframework" and ".." not in relative.parts,
                "Invalid pinned device framework path")
        binary = folder.joinpath(*relative.parts[1:])
        require(digest(read_file(binary, 128 * 1024**2)) == spec["device_sha256"],
                f"Review the codec profile after changing the actual {name} device archive")
        result[name] = binary.parent
    for folder, hashes in lock["headers"].items():
        header_dir = result["Libav" + folder.removeprefix("libav")] / "Headers"
        require(header_manifest(header_dir) == hashes, f"The actual {folder} configuration/public headers changed")
    return result


def header_manifest(folder: Path) -> dict:
    require(folder.is_dir() and not folder.is_symlink(), "Expected a regular flat FFmpeg header directory")
    return {path.name: digest(read_file(path)) for path in sorted(folder.iterdir())}


def stage_sources(root: Path, frameworks: dict[str, Path], lock: dict, target: Path, *, full: bool = False) -> Path:
    include = target / "include"
    for name in ("codec", "util"):
        original = frameworks["Libav" + name] / "Headers"
        expected = lock["headers"]["libav" + name]
        require(header_manifest(original) == expected, "FFmpeg public/configuration headers changed before staging")
        destination = include / ("libav" + name)
        destination.mkdir(parents=True)
        for filename in expected:
            shutil.copyfile(original / filename, destination / filename)
        require(header_manifest(destination) == expected, "FFmpeg public/configuration headers changed while staging")
    for name in ("allcodecs.c", "codec_internal.h"):
        shutil.copyfile(root / SOURCE / name, include / "libavcodec" / name)
    (include / "libavcodec/codec_list.c").write_text(generated_registry(lock, full=full))
    return include


def active(environment: dict) -> bool:
    architectures = set(environment.get("ARCHS", environment.get("CURRENT_ARCH", "")).split())
    return (environment.get("CONFIGURATION") == "Release" and environment.get("PLATFORM_NAME") == "iphoneos"
            and architectures == {"arm64"})


def run(arguments: list) -> str:
    result = subprocess.run(list(map(str, arguments)), check=True, capture_output=True, text=True)
    return result.stdout.strip() or result.stderr.strip()


def prepare(root: Path, environment: dict, explicit_packages: Path | None = None) -> dict:
    value = environment.get("DERIVED_FILE_DIR", "")
    require(isinstance(value, str) and value and Path(value).is_absolute() and len(Path(value).parts) >= 3,
            "DERIVED_FILE_DIR must name an absolute Xcode task output directory")
    derived = Path(value).resolve()
    output = derived / OUTPUT
    require(not output.is_symlink(), "Unexpected linked registry output directory")
    require(not output.exists() or output.is_dir(), "Registry task output is not a directory")
    output.mkdir(parents=True, exist_ok=True)
    if not active(environment):
        (output / "allcodecs.o").unlink(missing_ok=True)
        receipt = {"schema_version": 1, "status": "inactive"}
        (output / "preparation.json").write_text(json.dumps(receipt, indent=2) + "\n")
        return receipt
    require(platform.system() == "Darwin", "The iOS registry object requires the actual Xcode SDK")
    lock = load_lock(root)
    selected_packages = source_packages(root, environment, explicit_packages)
    frameworks = validate_artifacts(selected_packages, root, lock)
    sdk = run(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"])
    compiler = run(["xcrun", "--sdk", "iphoneos", "--find", "clang"])
    toolchain = {"sdk_path": sdk, "sdk_version": run(["xcrun", "--sdk", "iphoneos", "--show-sdk-version"]),
                 "clang": run([compiler, "--version"]), "xcode": run(["xcodebuild", "-version"])}
    with tempfile.TemporaryDirectory(prefix=".compile-", dir=output) as temporary:
        work = Path(temporary)
        include = stage_sources(root, frameworks, lock, work)
        flags = [compiler, "-arch", "arm64", "-isysroot", sdk, "-miphoneos-version-min=" + DEPLOYMENT_TARGET,
                 "-std=c11", "-O3", "-fPIC", "-fno-lto", "-DHAVE_AV_CONFIG_H",
                 "-I" + str(include), "-I" + str(include / "libavcodec")]
        binary = work / "allcodecs.o"
        run([*flags, "-c", include / "libavcodec/allcodecs.c", "-o", binary])
        contract = verify_object(read_file(binary), lock)
        (work / "abi.c").write_text(ABI_SOURCE)
        run([*flags, "-c", work / "abi.c", "-o", work / "abi.o"])
        abi = verify_abi(read_file(work / "abi.o"))
        receipt = {"schema_version": 1, "status": "active", "lock_sha256": digest(read_file(root / LOCK)),
                   "object_sha256": digest(read_file(binary)), "object_contract": contract, "abi_contract": abi,
                   "builder_sha256": digest(read_file(root / "scripts/apple/build_ffmpeg_codec_registry.py")),
                   "source_packages_revision": lock["mpv_build_revision"], "toolchain": toolchain,
                   "codec_implementations": "unchanged-vendor-archives", "runtime_qualification": "not-performed-by-this-build"}
        staged_receipt = work / "preparation.json"
        staged_receipt.write_text(json.dumps(receipt, indent=2) + "\n")
        os.replace(binary, output / "allcodecs.o")
        os.replace(staged_receipt, output / "preparation.json")
    return receipt


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, default=ROOT)
    parser.add_argument("--source-packages-dir", type=Path)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--xcode-phase", action="store_true")
    action.add_argument("--verify-consumers", action="store_true")
    args = parser.parse_args()
    root = args.source_root.resolve()
    if args.verify_consumers:
        load_lock(root)
        print("verified: codec source, decoder/encoder profile and consumer boundary")
    else:
        receipt = prepare(root, dict(os.environ), args.source_packages_dir)
        print("ready: iOS codec registry " + receipt["status"])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
