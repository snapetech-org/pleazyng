"""Exercise section accounting on real Mach-O structures without Apple tools."""

import struct
import unittest

from macho_size import MachOSizeError, inspect_native_binary, summarize_native_images


def macho(*, cpu=0x0100000c, platform=2, cryptid=0, code=b"A" * 65536, signature=b"signature"):
    code_offset = 4096
    reflection = b"field\0other\0"
    text_size = code_offset + len(code) + len(reflection)
    strings = b"\0_public\0_local\0_import\0"
    symbols = b"".join(struct.pack("<IBBHQ", strings.index(name), kind, section, 0, value)
                       for name, kind, section, value in (
                           (b"_public", 0x0f, 1, 4096), (b"_local", 0x0e, 1, 4100),
                           (b"_import", 0x01, 0, 0)))
    linkedit = symbols + strings + signature
    def section(name, segment, address, size, offset, flags=0):
        return struct.pack("<16s16sQQ8I", name, segment, address, size, offset, 0, 0, 0, flags, 0, 0, 0)
    def segment(name, vm_size, offset, size, sections=()):
        return (struct.pack("<II16sQQQQiiII", 0x19, 72 + 80 * len(sections), name,
                            offset, vm_size, offset, size, 7, 5, len(sections), 0)
                + b"".join(sections))
    commands = [
        segment(b"__TEXT", text_size, 0, text_size, (
            section(b"__text", b"__TEXT", code_offset, len(code), code_offset),
            section(b"__swift5_reflstr", b"__TEXT", code_offset + len(code), len(reflection), code_offset + len(code)))),
        segment(b"__DATA", 20 * 1024 * 1024, text_size, 0, (
            section(b"__bss", b"__DATA", text_size, 20 * 1024 * 1024, 0, 1),)),
        segment(b"__LINKEDIT", len(linkedit), text_size, len(linkedit)),
        struct.pack("<6I", 2, 24, text_size, 3, text_size + len(symbols), len(strings)),
        struct.pack("<6I", 0x2c, 24, code_offset, len(code), cryptid, 0),
        struct.pack("<6I", 0x32, 24, platform, 0x000f0500, 0x001a0000, 0),
        struct.pack("<4I", 0x1d, 16, text_size + len(symbols) + len(strings), len(signature)),
    ]
    body = b"".join(commands)
    header = struct.pack("<8I", 0xfeedfacf, cpu, 0, 6, len(commands), len(body), 0, 0)
    return header + body + bytes(code_offset - len(header) - len(body)) + code + reflection + linkedit


class MachOSizeTests(unittest.TestCase):
    def test_file_bytes_exclude_large_zero_fill_memory(self):
        data = macho()
        image = inspect_native_binary(data)
        part = image["slices"][0]
        self.assertEqual(sum(s["file_bytes"] for s in part["segments"]), len(data))
        self.assertEqual(part["segments"][1]["vm_bytes"], 20 * 1024 * 1024)
        self.assertEqual(part["segments"][1]["sections"][0]["file_bytes"], 0)
        self.assertEqual(part["symbols"]["defined_external"], 1)
        self.assertEqual(part["symbols"]["local"], 1)
        self.assertEqual(part["symbols"]["undefined_external"], 1)
        self.assertEqual(part["platform"], "ios")
        self.assertEqual(part["minimum_os"], "15.5.0")

    def test_declared_plaintext_range_is_not_reported_as_current_encryption(self):
        image = {"path": "Frameworks/A.framework/A", **inspect_native_binary(macho())}
        report = summarize_native_images([image], [])
        self.assertEqual(report["summary"]["declared_encryption_range_bytes"], 65536)
        self.assertEqual(report["summary"]["currently_encrypted_bytes"], 0)
        encrypted = {"path": "Frameworks/A.framework/A", **inspect_native_binary(macho(cryptid=1))}
        self.assertEqual(summarize_native_images([encrypted], [])["summary"]["currently_encrypted_bytes"], 65536)
        self.assertLess(image["slices"][0]["encryption_ranges"][0]["observed_deflate6_bytes"], 65536)

    def test_same_instruction_bytes_detected_despite_different_signatures(self):
        first = {"path": "Frameworks/A.framework/A", **inspect_native_binary(macho())}
        second = {"path": "PlugIns/B.appex/Frameworks/A.framework/A",
                  **inspect_native_binary(macho(signature=b"different signing data"))}
        third = {"path": "Frameworks/C.framework/C", **inspect_native_binary(macho(code=b"B" * 65536))}
        report = summarize_native_images([first, second, third], [])
        copies, = report["identical_instruction_sections"]
        self.assertEqual(len(copies["copies"]), 2)
        self.assertEqual(copies["repeated_bytes"], 65536)
        self.assertNotEqual(first["sha256"], second["sha256"])
        self.assertEqual(first["slices"][0]["runtime_sections_sha256"], second["slices"][0]["runtime_sections_sha256"])

    def test_universal_device_and_simulator_slices_remain_distinct(self):
        parts = [macho(), macho(cpu=0x01000007, platform=7)]
        header = struct.pack(">II", 0xcafebabe, 2)
        offset = 48
        for cpu, part in zip((0x0100000c, 0x01000007), parts):
            header += struct.pack(">5I", cpu, 0, offset, len(part), 0)
            offset += len(part)
        image = {"path": "Universal", **inspect_native_binary(header + b"".join(parts))}
        report = summarize_native_images([image], [])
        self.assertEqual(report["summary"]["universal_files"], 1)
        self.assertEqual(report["summary"]["simulator_slices"], 1)
        self.assertEqual(image["container_overhead_bytes"], 48)

    def test_static_archive_classified_separately_from_executable_code(self):
        data = b"!<arch>\n" + b"archive fixture" * 10
        image = {"path": "Frameworks/Static.framework/Static", **inspect_native_binary(data)}
        summary = summarize_native_images([image], [])["summary"]
        self.assertEqual(summary["static_archive_bytes"], len(data))
        self.assertEqual(summary["macho_slices"], 0)

    def test_truncated_and_out_of_range_commands_rejected(self):
        values = [b"\xcf\xfa\xed\xfe", macho()[:500], b"\xca\xfe\xba\xbe" + struct.pack(">I", 100)]
        damaged = bytearray(macho())
        struct.pack_into("<Q", damaged, 32 + 48, len(damaged) * 2)
        values.append(damaged)
        for data in values:
            with self.subTest(size=len(data)), self.assertRaises(MachOSizeError):
                inspect_native_binary(data)


if __name__ == "__main__":
    unittest.main()
