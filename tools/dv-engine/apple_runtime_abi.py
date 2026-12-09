"""Verify the private Apple DV framework's public entry points before embedding.

The host loads two C functions, then calls a subclass of the separately linked
DVRuntimeBackend API. Aether's Swift implementation is not a public framework
API. Inspect the actual dyld exports and linked consumers, including universal
macOS slices, instead of treating all nlist symbols as runtime exports.
"""
from __future__ import annotations

import hashlib
import importlib.util
import json
from pathlib import Path
import plistlib
import struct


ROOT = Path(__file__).resolve().parents[2]
_SPEC = importlib.util.spec_from_file_location(
    "pleazyng_runtime_macho_size", ROOT / "scripts/apple/macho_size.py")
_MACHO = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(_MACHO)

EXPORTS_FILE = ROOT / "native/dv/apple/Runtime.exports"
POLICY = "private-implementation-two-c-entry-points-v1"
RUNTIME = "PlezyNGDVRuntime"
_DYLIB_COMMANDS = {0xc, 0x80000018, 0x8000001f, 0x80000023, 0x20}


def required_exports() -> frozenset[str]:
    names = EXPORTS_FILE.read_text().splitlines()
    if len(names) != 2 or len(set(names)) != 2 or any(
            not name.startswith("_PlezyNG") or not name.replace("_", "").isalnum() for name in names):
        raise ValueError("The DV runtime must declare its two exact C entry points")
    return frozenset(names)


def _uleb(data: bytes, cursor: int) -> tuple[int, int]:
    value = 0
    for shift in range(0, 70, 7):
        if cursor >= len(data):
            raise ValueError("Truncated Apple runtime export trie integer")
        byte = data[cursor]
        cursor += 1
        value |= (byte & 0x7f) << shift
        if not byte & 0x80:
            if value > 0xffffffffffffffff:
                break
            return value, cursor
    raise ValueError("Invalid Apple runtime export trie integer")


def _cstring(data: bytes, start: int, limit: int | None = None) -> tuple[str, int]:
    end = data.find(b"\0", start, len(data) if limit is None else limit)
    if end < 0:
        raise ValueError("Unterminated Apple runtime Mach-O string")
    return data[start:end].decode("utf-8"), end + 1


def export_names(trie: bytes) -> dict[str, int]:
    """Decode dyld's compressed prefix tree; record flags as well as names."""
    if not trie:
        return {}
    result = {}
    pending = [(0, "", frozenset())]
    visits = 0
    while pending:
        offset, prefix, ancestors = pending.pop()
        visits += 1
        if offset >= len(trie) or offset in ancestors or len(ancestors) > 512 or visits > 100000:
            raise ValueError("Invalid or cyclic Apple runtime export trie")
        terminal_size, cursor = _uleb(trie, offset)
        terminal_end = cursor + terminal_size
        if terminal_end >= len(trie):
            raise ValueError("Truncated Apple runtime export trie node")
        if terminal_size:
            flags, value_cursor = _uleb(trie, cursor)
            if value_cursor > terminal_end or not prefix or prefix in result:
                raise ValueError("Invalid or duplicate Apple runtime export")
            _, value_cursor = _uleb(trie, value_cursor)  # address or re-export ordinal
            if flags & 0x08:
                _, value_cursor = _cstring(trie, value_cursor, terminal_end)
            elif flags & 0x10:
                _, value_cursor = _uleb(trie, value_cursor)  # resolver address
            if value_cursor != terminal_end:
                raise ValueError("Invalid Apple runtime export terminal")
            result[prefix] = flags
        cursor = terminal_end
        children = trie[cursor]
        cursor += 1
        for _ in range(children):
            suffix, cursor = _cstring(trie, cursor)
            child, cursor = _uleb(trie, cursor)
            if not suffix or len(prefix) + len(suffix) > 16384:
                raise ValueError("Invalid Apple runtime export trie edge")
            pending.append((child, prefix + suffix, ancestors | {offset}))
    return result


def _slice_abi(data: memoryview) -> dict:
    raw = bytes(data)
    if raw[:4] not in (b"\xcf\xfa\xed\xfe", b"\xfe\xed\xfa\xcf"):
        raise ValueError("Apple DV runtime requires a 64-bit Mach-O image")
    endian = "<" if raw[:4] == b"\xcf\xfa\xed\xfe" else ">"
    _, cpu, subtype, filetype, count, command_bytes, _, _ = struct.unpack_from(endian + "8I", raw)
    if filetype not in (2, 6, 8) or count > 4096 or 32 + command_bytes > len(raw):
        raise ValueError("Invalid Apple runtime Mach-O header")
    exports = {}
    tries = []
    libraries = []
    symbols = None
    install_name = None
    cursor = 32
    for _ in range(count):
        if cursor + 8 > 32 + command_bytes:
            raise ValueError("Truncated Apple runtime Mach-O command")
        command, length = struct.unpack_from(endian + "II", raw, cursor)
        if length < 8 or cursor + length > 32 + command_bytes:
            raise ValueError("Invalid Apple runtime Mach-O command")
        if command in _DYLIB_COMMANDS | {0xd}:
            if length < 24:
                raise ValueError("Truncated Apple runtime dylib command")
            name_offset, = struct.unpack_from(endian + "I", raw, cursor + 8)
            if not 24 <= name_offset < length:
                raise ValueError("Invalid Apple runtime dylib name offset")
            name, _ = _cstring(raw, cursor + name_offset, cursor + length)
            if command == 0xd:
                install_name = name
            else:
                libraries.append(name)
        elif command == 2:
            if length != 24 or symbols is not None:
                raise ValueError("Invalid Apple runtime symbol table command")
            symbols = struct.unpack_from(endian + "4I", raw, cursor + 8)
        elif command in (0x22, 0x80000022, 0x80000033):
            start = 8 if command == 0x80000033 else 40
            if length < start + 8:
                raise ValueError("Truncated Apple runtime export trie command")
            offset, size = struct.unpack_from(endian + "II", raw, cursor + start)
            if offset + size > len(raw):
                raise ValueError("Apple runtime export trie extends beyond image")
            if size and (offset, size) not in tries:
                tries.append((offset, size))
                for name, flags in export_names(raw[offset:offset + size]).items():
                    if name in exports:
                        raise ValueError("Repeated Apple runtime export definition")
                    exports[name] = flags
        cursor += length
    if cursor != 32 + command_bytes:
        raise ValueError("Apple runtime Mach-O command count disagrees")
    imported_runtime_symbols = set()
    if symbols:
        offset, count, string_offset, string_size = symbols
        if offset + count * 16 > len(raw) or string_offset + string_size > len(raw):
            raise ValueError("Apple runtime symbol table extends beyond image")
        for index in range(count):
            name_index, kind, _, description, _ = struct.unpack_from(endian + "IBBHQ", raw, offset + index * 16)
            # Undefined externals retain their dylib ordinal through stripping.
            # 0xfe/0xff are dynamic lookup/executable ordinals, not dylib indexes.
            if kind & 0xe0 or kind & 0xf != 1:
                continue
            ordinal = description >> 8
            if not 1 <= ordinal <= len(libraries) or Path(libraries[ordinal - 1]).name != RUNTIME:
                continue
            if name_index >= string_size:
                raise ValueError("Invalid Apple runtime import name offset")
            name, _ = _cstring(raw, string_offset + name_index, string_offset + string_size)
            imported_runtime_symbols.add(name)
    return {"architecture": _MACHO._architecture(cpu, subtype), "filetype": filetype,
            "install_name": install_name, "exports": exports,
            "runtime_imports": sorted(imported_runtime_symbols),
            "export_tries_sha256": hashlib.sha256(b"".join(
                raw[offset:offset + size] for offset, size in tries)).hexdigest()}


def read_image(path: Path) -> tuple[dict, list[dict]]:
    data = path.read_bytes()
    footprint = _MACHO.inspect_native_binary(data)
    return footprint, [_slice_abi(part) for _, part in _MACHO._slices(memoryview(data))]


def verify_runtime(binary: Path, consumers: list[Path], *, release: bool) -> dict:
    """Check exports and all supplied linked consumers; produce signing-stable evidence."""
    required = required_exports()
    footprint, abi_slices = read_image(binary)
    if not abi_slices or any(item["filetype"] != 6 for item in abi_slices):
        raise ValueError("Apple DV implementation is not a dynamic framework")
    slices = []
    available = {}
    for measured, abi in zip(footprint["slices"], abi_slices, strict=True):
        names = set(abi["exports"])
        if not required <= names:
            raise ValueError("Apple DV runtime is missing a required C entry point")
        if any(abi["exports"][name] & 0x1b for name in required):
            raise ValueError("Apple DV entry points must be regular definitions, not re-exports or resolvers")
        if release and names != required:
            raise ValueError("Release Apple DV runtime exports private implementation symbols")
        if Path(abi["install_name"] or "").name != RUNTIME:
            raise ValueError("Apple DV framework has an unexpected install name")
        available[abi["architecture"]] = names
        slices.append({"architecture": abi["architecture"], "binary_bytes": measured["bytes"],
                       "runtime_sections_sha256": measured["runtime_sections_sha256"],
                       "export_tries_sha256": abi["export_tries_sha256"],
                       "exports": sorted(names),
                       "sections": [{"segment": segment["name"], **section}
                                    for segment in measured["segments"]
                                    for section in segment["sections"]]})
    checked = []
    for consumer in sorted(set(consumers)):
        if consumer.resolve() == binary.resolve():
            continue
        _, imports = read_image(consumer)
        for abi in imports:
            names = set(abi["runtime_imports"])
            if names and (abi["architecture"] not in available or not names <= available[abi["architecture"]]):
                raise ValueError(f"{consumer.name} imports an unavailable Apple DV implementation symbol")
            checked.append({"image": consumer.name, "architecture": abi["architecture"],
                            "runtime_imports": sorted(names)})
    return {"schema_version": 1, "export_policy": POLICY if release else "unrestricted-debug",
            "binary_sha256_before_signing": footprint["sha256"], "binary_bytes": footprint["bytes"],
            "slices": slices, "checked_linked_consumers": checked}


def signing_stable_identity(receipt: dict) -> list[dict]:
    """Exclude mutable code signatures/local symbol tables from stage comparison."""
    return [{key: item[key] for key in ("architecture", "runtime_sections_sha256",
                                       "export_tries_sha256", "exports")}
            for item in receipt["slices"]]


def verify_app_bundle(app: Path) -> dict:
    """Check the final linked host and every embedded framework against the receipt."""
    macos = (app / "Contents").is_dir()
    frameworks = app / ("Contents/Frameworks" if macos else "Frameworks")
    resources = app / "Contents/Resources" if macos else app
    info = plistlib.loads((app / ("Contents/Info.plist" if macos else "Info.plist")).read_bytes())
    executable = info.get("CFBundleExecutable")
    if not isinstance(executable, str) or Path(executable).name != executable:
        raise ValueError("Invalid Apple host executable in Info.plist")
    host = app / "Contents/MacOS" / executable if macos else app / executable
    provenance = json.loads((resources / "PlezyNGDVRuntime.provenance.json").read_text())
    if provenance.get("schema_version") != 2 or provenance.get("configuration") not in ("Debug", "Release"):
        raise ValueError("Apple DV runtime has no current linked-code provenance")
    consumers = [host, *[path / path.stem for path in frameworks.glob("*.framework")]]
    current = verify_runtime(frameworks / f"{RUNTIME}.framework" / RUNTIME, consumers,
                             release=provenance["configuration"] == "Release")
    if signing_stable_identity(current) != signing_stable_identity(provenance.get("linkage", {"slices": []})):
        raise ValueError("Packaged Apple DV runtime differs from its linked-code receipt")
    return current


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    report = json.dumps(verify_app_bundle(args.app), indent=2) + "\n"
    if args.report:
        args.report.write_text(report)
    else:
        print(report, end="")
