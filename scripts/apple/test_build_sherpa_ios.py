#!/usr/bin/env python3
"""Verify native replacement rejection, archive handling and cache integrity."""
import hashlib
import io
import json
from pathlib import Path
import struct
import sys
import tarfile
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_sherpa_ios as build


def macho(symbols=("_SherpaOnnxGetVersionStr", "_SherpaOnnxCreateOfflineRecognizer"),
          *, coreml=True, minimum=13 << 16, target=2, dependency=None,
          signature=b"fixture signature", code=b"\xc0\x03\x5f\xd6"):
    commands = []
    for command, name in [(0xD, build.INSTALL_NAME), (0xC, "/usr/lib/libSystem.B.dylib"),
                          *([(0xC, "/System/Library/Frameworks/CoreML.framework/CoreML")] if coreml else []),
                          *([(0xC, dependency)] if dependency else [])]:
        text = name.encode() + b"\0"
        text += b"\0" * (-(24 + len(text)) % 8)
        commands.append(struct.pack("<6I", command, 24 + len(text), 24, 0, 0, 0) + text)
    commands.append(struct.pack("<6I", 0x32, 24, target, minimum, 27 << 16, 0))
    command_bytes = sum(map(len, commands)) + 24 + 152 + 16
    code_offset = 32 + command_bytes
    commands.append(struct.pack("<II16sQQQQIIII", 0x19, 152, b"__TEXT", 0, 4096, 0,
                                code_offset + len(code), 7, 5, 1, 0)
                    + struct.pack("<16s16sQQIIIIIIII", b"__text", b"__TEXT", 4096, len(code),
                                  code_offset, 2, 0, 0, 0x80000400, 0, 0, 0))
    strings, records = b"\0", b""
    for name in symbols:
        records += struct.pack("<IBBHQ", len(strings), 0xF, 1, 0, 4096)
        strings += name.encode() + b"\0"
    symbol_offset = code_offset + len(code)
    commands.append(struct.pack("<6I", 2, 24, symbol_offset, len(symbols),
                                symbol_offset + len(records), len(strings)))
    commands.append(struct.pack("<4I", 0x1D, 16, symbol_offset + len(records) + len(strings), len(signature)))
    return (struct.pack("<8I", 0xFEEDFACF, 0x100000C, 0, 6, len(commands), command_bytes, 0, 0)
            + b"".join(commands) + code + records + strings + signature)


class SherpaBuildTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)

    def binary(self, name, **kwargs):
        path = self.root / name
        path.write_bytes(macho(**kwargs))
        return path

    def test_replacement_requires_the_full_original_abi_and_all_eager_bindings(self):
        original = self.binary("original")
        same = self.binary("same")
        bindings = self.root / "bindings.dart"
        bindings.write_text("lookup('SherpaOnnxGetVersionStr'); lookup('SherpaOnnxCreateOfflineRecognizer');")
        result = build.verify_replacement(original, same, bindings)
        self.assertEqual(result["exported_c_api_count"], 2)
        missing = self.binary("missing", symbols=("_SherpaOnnxGetVersionStr",))
        with self.assertRaisesRegex(ValueError, "exported C ABI"):
            build.verify_replacement(original, missing, bindings)
        bindings.write_text("lookup('SherpaOnnxCreateNewApi');")
        with self.assertRaisesRegex(ValueError, "eager Dart"):
            build.verify_replacement(original, same, bindings)

    def test_coreml_platform_deployment_and_dependency_regressions_are_rejected(self):
        cases = ({"coreml": False}, {"minimum": 16 << 16}, {"target": 7},
                 {"dependency": "@rpath/onnxruntime.framework/onnxruntime"})
        for index, case in enumerate(cases):
            with self.subTest(case=case), self.assertRaises(ValueError):
                build.binary_contract(self.binary(str(index), **case))

    def test_corrupt_native_load_commands_are_rejected(self):
        data = bytearray(macho())
        struct.pack_into("<I", data, 36, len(data) * 2)
        path = self.root / "corrupt"
        path.write_bytes(data)
        with self.assertRaisesRegex(ValueError, "load command"):
            build.binary_contract(path)

    def test_receipt_fingerprint_allows_signing_but_detects_changed_code(self):
        original = self.binary("original")
        signed = self.binary("signed", signature=b"different signature with different size")
        changed = self.binary("changed", code=b"\x00\x00\x00\x00")
        self.assertEqual(build.payload_fingerprint(original), build.payload_fingerprint(signed))
        self.assertNotEqual(build.payload_fingerprint(original), build.payload_fingerprint(changed))

    def test_exported_ipa_is_bound_to_the_prepared_source_and_runtime_payload(self):
        scripts = self.root / "scripts/apple"
        scripts.mkdir(parents=True)
        source_lock = scripts / "sherpa-ios.lock.json"
        source_lock.write_text("{}")
        builder = scripts / "build_sherpa_ios.py"
        builder.write_text("fixture builder")
        identity = {"lock": build.sha256(source_lock), "builder": build.sha256(builder)}
        key = hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()[:24]
        cache = self.root / "build/ios-sherpa-native"
        plugin = cache / key / "plugin"
        binary = plugin / build.DEVICE / "SherpaOnnxC"
        binary.parent.mkdir(parents=True)
        binary.write_bytes(macho())
        receipt = {"identity": identity, "files": build.tree_hashes(plugin),
                   "device_payload_fingerprint": build.payload_fingerprint(binary)}
        (plugin.parent / "build-receipt.json").write_text(json.dumps(receipt))
        (cache / "plugin-path.txt").write_text(str(plugin))
        archive = self.root / "app.ipa"
        entry = "Payload/Pleazyng.app/Frameworks/SherpaOnnxC.framework/SherpaOnnxC"
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as output:
            output.writestr(entry, macho(signature=b"distribution signature"))
        result = build.read_prepared_receipt(self.root, ipa=archive)
        self.assertTrue(result["ipa_binary_correspondence_verified"])
        with zipfile.ZipFile(archive, "w") as output:
            output.writestr(entry, macho(code=b"\x00\x00\x00\x00"))
        with self.assertRaisesRegex(ValueError, "runtime payload"):
            build.read_prepared_receipt(self.root, ipa=archive)
        builder.write_text("different builder")
        with self.assertRaisesRegex(ValueError, "selected source"):
            build.read_prepared_receipt(self.root)

    def test_archive_extracts_regular_files_but_never_example_links(self):
        archive = self.root / "source.tar.gz"
        with tarfile.open(archive, "w:gz") as output:
            member = tarfile.TarInfo("source/header.h")
            member.size = 6
            output.addfile(member, io.BytesIO(b"header"))
            link = tarfile.TarInfo("source/redirect")
            link.type = tarfile.SYMTYPE
            link.linkname = "../../outside"
            output.addfile(link)
        target = self.root / "extracted"
        build.extract_archive(archive, target)
        self.assertEqual((target / "header.h").read_bytes(), b"header")
        self.assertFalse((target / "redirect").exists())

    def test_archive_traversal_multiple_roots_and_size_overflow_fail(self):
        for index, names in enumerate((("source/../../escape",), ("one/a", "two/b"), ("source/big",))):
            archive = self.root / f"{index}.zip"
            with zipfile.ZipFile(archive, "w") as output:
                for name in names:
                    output.writestr(name, b"123456789")
            with self.subTest(names=names), patch.object(build, "MAX_EXTRACT", 8 if index == 2 else 100), \
                    self.assertRaises(ValueError):
                build.extract_archive(archive, self.root / f"out-{index}")
        self.assertFalse((self.root / "escape").exists())

    def test_bad_download_cannot_replace_a_known_good_input(self):
        cache = self.root / "downloads"
        cache.mkdir()
        expected = hashlib.sha256(b"wanted").hexdigest()
        spec = {"url": "https://example.invalid/input", "sha256": expected}
        with patch.object(build, "urlopen", return_value=io.BytesIO(b"wrong")), self.assertRaisesRegex(ValueError, "SHA256"):
            build.download(spec, cache)
        self.assertEqual(list(cache.iterdir()), [])
        target = cache / expected
        target.write_bytes(b"wanted")
        with patch.object(build, "urlopen", side_effect=AssertionError("cache should avoid network")):
            self.assertEqual(build.download(spec, cache), target)

    def test_future_tts_or_diarization_consumers_require_review(self):
        source = self.root / "lib/service.dart"
        source.parent.mkdir()
        source.write_text("import 'package:sherpa_onnx/sherpa_onnx.dart' as speech;\n speech.OfflineTts(config);")
        with self.assertRaisesRegex(ValueError, "now consumed"):
            build.validate_consumer(self.root)
        source.write_text("import 'package:sherpa_onnx/sherpa_onnx.dart' as speech;\n speech.OfflineRecognizer(config);")
        build.validate_consumer(self.root)

    def test_preparation_caches_verified_output_and_rejects_tampering(self):
        plugin = self.root / "upstream"
        plugin.mkdir()
        (plugin / "pubspec.yaml").write_text("name: sherpa_onnx_ios\nversion: 2.0.1\n")
        dart = self.root / "dart"
        (dart / "lib/src").mkdir(parents=True)
        (dart / "lib/src/sherpa_onnx_bindings.dart").write_text("lookup('SherpaOnnxGetVersionStr');")

        def compile_plugin(original, dart_package, work, downloads, lock):
            staged = work / "plugin"
            staged.mkdir()
            (staged / "framework").write_bytes(b"verified replacement")
            return staged, {"original_device_binary_bytes": 200, "device_binary_bytes": 100}

        with patch.object(build, "package_root", side_effect=lambda root, name: plugin if name.endswith("_ios") else dart), \
                patch.object(build, "validate_upstream"), patch.object(build.platform, "system", return_value="Darwin"), \
                patch.object(build.shutil, "which", return_value="/tool"), patch.object(build, "run", return_value="toolchain"), \
                patch.object(build, "build_plugin", side_effect=compile_plugin) as compiler:
            first = build.prepare(self.root)
            second = build.prepare(self.root)
            self.assertEqual(first, second)
            self.assertEqual(compiler.call_count, 1)
            (first / "framework").write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "Cached Sherpa framework changed"):
                build.prepare(self.root)
            self.assertEqual(compiler.call_count, 1)
        self.assertEqual((plugin / "pubspec.yaml").read_text(), "name: sherpa_onnx_ios\nversion: 2.0.1\n")

    def test_source_only_checkout_preserves_codeql_pod_install(self):
        with patch.object(build, "package_root", return_value=None):
            self.assertIsNone(build.prepare(self.root))

    def test_podfile_checksum_is_current(self):
        root = Path(__file__).resolve().parents[2]
        expected = hashlib.sha1((root / "ios/Podfile").read_bytes()).hexdigest()
        self.assertIn("PODFILE CHECKSUM: " + expected, (root / "ios/Podfile.lock").read_text())


if __name__ == "__main__":
    unittest.main()
