"""Read-only, cross-platform Mach-O footprint diagnostics.

Segment compression is an observation of the supplied bytes, not an App Store
prediction. Encryption load commands describe their declared ranges separately
from the range's current cryptid. Repeated code is evidence for investigation;
separate app/extension processes can legitimately need identical copies.
"""

from __future__ import annotations

from collections import Counter, defaultdict
import hashlib
import json
import struct
import zlib


THIN_FORMATS = {
    b"\xce\xfa\xed\xfe": ("<", False), b"\xfe\xed\xfa\xce": (">", False),
    b"\xcf\xfa\xed\xfe": ("<", True), b"\xfe\xed\xfa\xcf": (">", True),
}
FAT_FORMATS = {
    b"\xca\xfe\xba\xbe": (">", False), b"\xbe\xba\xfe\xca": ("<", False),
    b"\xca\xfe\xba\xbf": (">", True), b"\xbf\xba\xfe\xca": ("<", True),
}
MACHO_MAGICS = frozenset(THIN_FORMATS) | frozenset(FAT_FORMATS)
ARCHIVE_MAGICS = (b"!<arch>\n", b"!<thin>\n")
ZERO_FILL_TYPES = {0x1, 0xc, 0x12}
PLATFORMS = {1: "macos", 2: "ios", 3: "tvos", 4: "watchos", 5: "bridgeos",
             6: "maccatalyst", 7: "ios-simulator", 8: "tvos-simulator",
             9: "watchos-simulator", 10: "driverkit", 11: "visionos", 12: "visionos-simulator"}
ARCHITECTURES = {7: "i386", 12: "arm", 0x01000007: "x86_64", 0x0100000c: "arm64",
                 0x0200000c: "arm64_32"}
FILE_TYPES = {1: "object", 2: "executable", 6: "dylib", 8: "bundle", 10: "dsym"}
MAX_BINARY_BYTES = 1024 ** 3


class MachOSizeError(ValueError):
    """The native image has an unsupported or malformed structure."""


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise MachOSizeError(message)


def _range(data: memoryview, offset: int, size: int) -> memoryview:
    _require(0 <= offset <= len(data) and 0 <= size <= len(data) - offset,
             "Mach-O range extends beyond its architecture slice")
    return data[offset:offset + size]


def _unpack(layout: str, data: memoryview, offset: int = 0) -> tuple:
    return struct.unpack(layout, _range(data, offset, struct.calcsize(layout)))


def _name(value: bytes) -> str:
    return value.split(b"\0", 1)[0].decode("utf-8", errors="replace")


def _sha256(data: memoryview) -> str:
    return hashlib.sha256(data).hexdigest()


def _deflate_bytes(data: memoryview) -> int:
    compressor = zlib.compressobj(level=6, wbits=-15)
    return len(compressor.compress(data)) + len(compressor.flush())


def _architecture(cpu: int, subtype: int) -> str:
    if cpu == 0x0100000c:
        return {0: "arm64", 1: "arm64v8", 2: "arm64e"}.get(
            subtype & 0x00ffffff, f"arm64-subtype-{subtype & 0x00ffffff}")
    return ARCHITECTURES.get(cpu, f"cpu-{cpu}")


def _slices(data: memoryview) -> list[tuple[int, memoryview]]:
    magic = bytes(data[:4])
    if magic in THIN_FORMATS or bytes(data[:8]) in ARCHIVE_MAGICS:
        return [(0, data)]
    _require(magic in FAT_FORMATS, "Unrecognized native binary header")
    endian, wide = FAT_FORMATS[magic]
    count, = _unpack(endian + "I", data, 4)
    record_size = 32 if wide else 20
    _require(1 <= count <= 32, "Invalid Mach-O architecture count")
    table_end = 8 + count * record_size
    _range(data, 0, table_end)
    result = []
    for index in range(count):
        fields = _unpack(endian + ("IIQQII" if wide else "IIIII"), data, 8 + index * record_size)
        offset, size = fields[2:4]
        _require(offset >= table_end and size >= 8, "Invalid Mach-O architecture bounds")
        result.append((offset, _range(data, offset, size)))
    spans = sorted((offset, offset + len(part)) for offset, part in result)
    _require(all(left[1] <= right[0] for left, right in zip(spans, spans[1:])),
             "Overlapping Mach-O architecture slices")
    return result


def _inspect_slice(data: memoryview) -> dict:
    if bytes(data[:8]) in ARCHIVE_MAGICS:
        return {"kind": "static_archive", "bytes": len(data)}
    magic = bytes(data[:4])
    _require(magic in THIN_FORMATS, "Unrecognized Mach-O architecture header")
    endian, wide = THIN_FORMATS[magic]
    header_size = 32 if wide else 28
    _, cpu, subtype, filetype, command_count, command_bytes, _ = _unpack(endian + "7I", data)
    _range(data, 0, header_size + command_bytes)
    _require(command_count <= 4096, "Too many Mach-O load commands")
    result = {"kind": "macho", "architecture": _architecture(cpu, subtype),
              "cpu_type": cpu, "cpu_subtype": subtype,
              "filetype": FILE_TYPES.get(filetype, f"type-{filetype}"),
              "bytes": len(data), "segments": [], "encryption_ranges": [],
              "symbols": {}, "code_signature_bytes": 0}
    runtime_sections = []
    export_ranges = set()
    cursor = header_size
    for _ in range(command_count):
        command, length = _unpack(endian + "II", data, cursor)
        _require(length >= 8 and cursor + length <= header_size + command_bytes,
                 "Invalid Mach-O load command length")
        block = _range(data, cursor, length)
        if command in (0x1, 0x19):  # LC_SEGMENT / LC_SEGMENT_64
            segment64 = command == 0x19
            fields = _unpack(endian + ("II16sQQQQiiII" if segment64 else "II16sIIIIiiII"), block)
            _, _, name, address, vm_size, file_offset, file_size, _, _, section_count, _ = fields
            name = _name(name)
            segment_bytes = _range(data, file_offset, file_size)
            segment = {"name": name, "file_offset": file_offset, "file_bytes": file_size,
                       "vm_bytes": vm_size,
                       "observed_deflate6_bytes": _deflate_bytes(segment_bytes) if file_size else 0,
                       "sections": []}
            fixed_size, section_size = (72, 80) if segment64 else (56, 68)
            _require(fixed_size + section_count * section_size <= length,
                     "Mach-O sections extend beyond their segment command")
            for index in range(section_count):
                section = _unpack(endian + ("16s16sQQ8I" if segment64 else "16s16s9I"),
                                  block, fixed_size + index * section_size)
                section_name, section_segment, _, size, offset, _, _, _, flags = section[:9]
                section_name = _name(section_name)
                stored_size = 0 if flags & 0xff in ZERO_FILL_TYPES else size
                contents = _range(data, offset, stored_size)
                _require(not stored_size or file_offset <= offset and offset + stored_size <= file_offset + file_size,
                         "Mach-O section extends beyond its segment file range")
                item = {"name": section_name, "file_offset": offset,
                        "file_bytes": stored_size, "vm_bytes": size}
                if stored_size:
                    item["sha256"] = _sha256(contents)
                segment["sections"].append(item)
                if name not in ("__LINKEDIT", "__DWARF"):
                    runtime_sections.append((name, section_name, size, stored_size, item.get("sha256")))
            result["segments"].append(segment)
        elif command == 0x2:  # LC_SYMTAB
            _require(not result["symbols"], "Repeated Mach-O symbol table")
            symbol_offset, count, string_offset, string_size = _unpack(endian + "4I", block, 8)
            entry_size = 16 if wide else 12
            table = _range(data, symbol_offset, count * entry_size)
            strings = _range(data, string_offset, string_size)
            counts = Counter()
            for index in range(count):
                string_index, kind, _, _, _ = _unpack(endian + ("IBBHQ" if wide else "IBBHI"), table, index * entry_size)
                _require(string_index < string_size, "Invalid Mach-O symbol string offset")
                # N_OPT is an Apple linker/toolchain marker, not useful debug data.
                if kind == 0x3c:
                    category = "tool_markers"
                elif kind & 0xe0:
                    category = "debug"
                elif kind & 1:
                    category = "undefined_external" if kind & 0x0e == 0 else "defined_external"
                else:
                    category = "local"
                counts[category] += 1
            result["symbols"] = {"count": count, **dict(counts),
                                 "nlist_bytes": len(table), "string_table_bytes": len(strings)}
        elif command in (0x21, 0x2c):  # LC_ENCRYPTION_INFO / LC_ENCRYPTION_INFO_64
            _require(not result["encryption_ranges"], "Repeated Mach-O encryption command")
            offset, size, cryptid = _unpack(endian + "3I", block, 8)
            contents = _range(data, offset, size)
            result["encryption_ranges"].append({"file_offset": offset, "bytes": size, "cryptid": cryptid,
                                                 "currently_encrypted": cryptid != 0,
                                                 "observed_deflate6_bytes": _deflate_bytes(contents) if size else 0})
        elif command == 0x1d:  # LC_CODE_SIGNATURE
            offset, size = _unpack(endian + "2I", block, 8)
            _range(data, offset, size)
            result["code_signature_bytes"] += size
        elif command in (0x22, 0x80000022, 0x80000033):
            offset, size = _unpack(endian + "2I", block, 8 if command == 0x80000033 else 40)
            _range(data, offset, size)
            export_ranges.add((offset, size))
        elif command == 0x32:  # LC_BUILD_VERSION
            platform, minimum, _, tools = _unpack(endian + "4I", block, 8)
            _require(24 + tools * 8 <= length, "Truncated Mach-O build tools list")
            result["platform"] = PLATFORMS.get(platform, f"platform-{platform}")
            result["minimum_os"] = f"{minimum >> 16}.{minimum >> 8 & 255}.{minimum & 255}"
        elif command in (0x24, 0x25, 0x2f, 0x30):
            minimum, _ = _unpack(endian + "2I", block, 8)
            result["platform"] = {0x24: "macos", 0x25: "ios", 0x2f: "tvos", 0x30: "watchos"}[command]
            result["minimum_os"] = f"{minimum >> 16}.{minimum >> 8 & 255}.{minimum & 255}"
        cursor += length
    _require(cursor == header_size + command_bytes, "Mach-O command count and size disagree")
    result["export_trie_bytes"] = sum(size for _, size in export_ranges)
    fingerprint = [cpu, subtype, filetype, runtime_sections]
    result["runtime_sections_sha256"] = hashlib.sha256(json.dumps(fingerprint, separators=(",", ":")).encode()).hexdigest()
    return result


def inspect_native_binary(data: bytes) -> dict:
    """Measure native file contents without running Apple tools or changing bytes."""
    _require(len(data) <= MAX_BINARY_BYTES, "Native image exceeds the diagnostic size limit")
    parts = _slices(memoryview(data))
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
            "container_overhead_bytes": len(data) - sum(len(part) for _, part in parts),
            "slices": [{"container_offset": offset, **_inspect_slice(part)} for offset, part in parts]}


def summarize_native_images(images: list[dict], errors: list[dict]) -> dict:
    totals = Counter()
    instruction_copies = defaultdict(list)
    for image in images:
        totals["native_file_bytes"] += image["bytes"]
        totals["universal_files"] += len(image["slices"]) > 1
        for item in image["slices"]:
            if item["kind"] == "static_archive":
                totals["static_archive_bytes"] += item["bytes"]
                totals["static_archive_slices"] += 1
                continue
            totals["macho_slices"] += 1
            totals["simulator_slices"] += str(item.get("platform", "")).endswith("-simulator")
            symbols = item["symbols"]
            totals["symbol_table_bytes"] += symbols.get("nlist_bytes", 0) + symbols.get("string_table_bytes", 0)
            totals["local_and_debug_symbols"] += symbols.get("local", 0) + symbols.get("debug", 0)
            totals["code_signature_bytes"] += item["code_signature_bytes"]
            for encryption in item["encryption_ranges"]:
                totals["declared_encryption_range_bytes"] += encryption["bytes"]
                if encryption["currently_encrypted"]:
                    totals["currently_encrypted_bytes"] += encryption["bytes"]
            for segment in item["segments"]:
                if segment["name"] in ("__TEXT", "__LINKEDIT", "__DWARF", "__LLVM"):
                    key = {"__TEXT": "text_segment_bytes", "__LINKEDIT": "linkedit_segment_bytes",
                           "__DWARF": "dwarf_segment_bytes", "__LLVM": "embedded_bitcode_segment_bytes"}[segment["name"]]
                    totals[key] += segment["file_bytes"]
                for section in segment["sections"]:
                    if section["name"].startswith("__swift5_"):
                        totals["swift_metadata_section_bytes"] += section["file_bytes"]
                    if section["name"] == "__swift5_reflstr":
                        totals["swift_reflection_name_bytes"] += section["file_bytes"]
                    if (segment["name"] == "__TEXT" and section["name"] == "__text"
                            and section["file_bytes"] >= 65536):
                        key = (item["architecture"], section["file_bytes"], section["sha256"])
                        instruction_copies[key].append({"path": image["path"], "architecture": item["architecture"]})
    duplicates = [{"architecture": arch, "section_bytes": size, "sha256": digest,
                   "repeated_bytes": size * (len(members) - 1), "copies": members}
                  for (arch, size, digest), members in instruction_copies.items() if len(members) > 1]
    keys = ("native_file_bytes", "universal_files", "static_archive_bytes", "static_archive_slices",
            "macho_slices", "simulator_slices", "symbol_table_bytes", "local_and_debug_symbols",
            "code_signature_bytes", "declared_encryption_range_bytes", "currently_encrypted_bytes",
            "text_segment_bytes", "linkedit_segment_bytes", "dwarf_segment_bytes",
            "embedded_bitcode_segment_bytes", "swift_metadata_section_bytes", "swift_reflection_name_bytes")
    return {"measurement": "Observed native bytes. Encryption ranges, segments and symbol tables overlap; do not add them. Local DEFLATE is not App Store download size. Identical code is not automatically removable.",
            "summary": {"parsed_files": len(images), "unparsed_files": len(errors),
                        **{key: totals[key] for key in keys}},
            "images": sorted(images, key=lambda row: (-row["bytes"], row["path"])),
            "unparsed_images": errors,
            "identical_instruction_sections": sorted(duplicates, key=lambda row: -row["repeated_bytes"])}
