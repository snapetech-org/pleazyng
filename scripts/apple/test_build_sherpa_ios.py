#!/usr/bin/env python3
"""Verify native replacement rejection, archive handling and cache integrity."""
import hashlib
import io
import json
import os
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
    def test_flat_framework_keeps_notices_and_requires_root_plist_seal(self):
        framework = self.root / "SherpaOnnxC.framework"
        framework.mkdir()
        (self.root / "LICENSE").write_bytes(b"license")
        (self.root / "Notices").mkdir()
        (self.root / "Notices/ORT").write_bytes(b"ort")
        with patch.object(build, "run"), patch.object(build, "_verify_info_plist_seal") as verify:
            notices = build.package_notices(framework, {"sherpa": self.root}, self.root)
            verify.assert_called_once_with(framework)
        self.assertEqual(notices, framework / "Notices")
        self.assertFalse((framework / "Resources").exists())
        self.assertEqual((notices / "sherpa-LICENSE").read_bytes(), b"license")
        self.assertEqual((notices / "ORT").read_bytes(), b"ort")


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

    def test_new_consumers_and_changed_models_or_providers_require_review(self):
        source = self.root / "lib/service.dart"
        source.parent.mkdir()
        original = "import 'package:sherpa_onnx/sherpa_onnx.dart' as speech;\n speech.OfflineRecognizer(moonshine);"
        source.write_text(original)
        lock = {"app_profile": {"consumer_files": {"lib/service.dart": build.sha256(source)}}}
        self.assertEqual(build.validate_consumer(self.root, lock), lock["app_profile"]["consumer_files"])
        sidecar = source.with_name("._service.dart")
        sidecar.write_bytes(bytes.fromhex("00051607ff"))
        build.validate_consumer(self.root, lock)
        sidecar.write_bytes(b"\xff")
        with self.assertRaises(UnicodeDecodeError):
            build.validate_consumer(self.root, lock)
        sidecar.unlink()
        for changed in (original.replace("moonshine", "whisper"), original + "\n speech.OfflineTts(config);",
                        original + "\n provider = 'new-provider';"):
            source.write_text(changed)
            with self.assertRaisesRegex(ValueError, "consumer/model configuration changed"):
                build.validate_consumer(self.root, lock)
        source.write_text(original)
        extra = self.root / "lib/other.dart"
        for text in ("export 'package:sherpa_onnx/sherpa_onnx.dart';", "lookup('SherpaOnnxCreateKeywordSpotter');"):
            extra.write_text(text)
            with self.assertRaisesRegex(ValueError, "consumer/model configuration changed"):
                build.validate_consumer(self.root, lock)
        extra.unlink()
        for name, text in (("packages/new_speech/lib/wrapper.dart", "export 'package:sherpa_onnx/sherpa_onnx.dart';"),
                           ("ios/Runner/Speech.mm", "SherpaOnnxCreateKeywordSpotter(config);"),
                           ("native/speech/engine.cc", '#include "sherpa-onnx/c-api/c-api.h"')):
            extra = self.root / name
            extra.parent.mkdir(parents=True, exist_ok=True)
            extra.write_text(text)
            with self.assertRaisesRegex(ValueError, "consumer/model configuration changed"):
                build.validate_consumer(self.root, lock)
            extra.unlink()
        generated = self.root / "ios/Runner/GeneratedPluginRegistrant.m"
        generated.write_text("[SherpaOnnxIosPlugin registerWithRegistrar: registrar];")
        build.validate_consumer(self.root, lock)

    def test_current_profile_pins_match_the_actual_consumer_patch_and_dart_contract(self):
        lock = json.loads(build.LOCK.read_text())
        result = build.profile_identity(build.ROOT, lock)
        self.assertEqual(result["name"], "pleazyng-moonshine-vad-v1")
        self.assertEqual(len(result["consumer_files"]), 1)
        self.assertEqual(set(lock["app_profile"]["patched_sources"]),
                         {"sherpa-onnx/c-api/c-api.cc", "sherpa-onnx/csrc/offline-recognizer-impl.cc"})
        self.assertEqual(lock["app_profile"]["preserved_sources"]["sherpa-onnx/c-api/c-api.h"],
                         lock["upstream_plugin"]["c_api_header_sha256"])

    def test_upstream_plugin_tree_pin_rejects_podspec_and_simulator_changes(self):
        plugin = self.root / "sherpa_onnx_ios"
        device = plugin / build.DEVICE
        device.mkdir(parents=True)
        (device / "SherpaOnnxC").write_bytes(b"pinned device framework")
        (device / build.HEADER).parent.mkdir(parents=True)
        (device / build.HEADER).write_bytes(b"pinned C API header")
        anchor = plugin / "ios/sherpa_onnx_ios/Sources/sherpa_onnx_ios/SherpaOnnxIosPlugin.swift"
        anchor.parent.mkdir(parents=True)
        anchor.write_text("import Foundation\n")
        podspec = plugin / "ios/sherpa_onnx_ios.podspec"
        clean_podspec = ("Pod::Spec.new do |s|\n"
                         "  s.name = 'sherpa_onnx_ios'\n"
                         "  s.vendored_frameworks = 'sherpa_onnx_ios/SherpaOnnxC.xcframework'\n"
                         "end\n")
        podspec.write_text(clean_podspec)
        (plugin / "pubspec.yaml").write_text("name: sherpa_onnx_ios\nversion: 2.0.1\n")
        simulator = plugin / build.SIMULATOR / "SherpaOnnxC"
        simulator.parent.mkdir(parents=True)
        simulator.write_bytes(b"pinned simulator framework")
        archive_sha = "a" * 64
        pins = {"pub_archive_sha256": archive_sha,
                "device_binary_sha256": build.sha256(device / "SherpaOnnxC"),
                "c_api_header_sha256": build.sha256(device / build.HEADER),
                "package_tree_sha256": build.package_tree_fingerprint(plugin, archive_sha)}
        lock = {"version": "2.0.1", "upstream_plugin": pins}
        build.validate_upstream(plugin, lock)
        pub_lock = ("  sherpa_onnx_ios:\n"
                    "    description:\n"
                    "      name: sherpa_onnx_ios\n"
                    f"      sha256: \"{archive_sha}\"\n"
                    "      url: \"https://pub.dev\"\n"
                    "    source: hosted\n"
                    "    version: \"2.0.1\"\n")
        (self.root / "pubspec.lock").write_text(pub_lock)
        build.validate_pubspec_archive_pin(self.root, lock)
        (self.root / "pubspec.lock").write_text(pub_lock.replace(archive_sha, "b" * 64))
        with self.assertRaisesRegex(ValueError, "version/archive"):
            build.validate_pubspec_archive_pin(self.root, lock)

        anchor_line = ("  s.source_files = 'sherpa_onnx_ios/Sources/sherpa_onnx_ios/"
                       "SherpaOnnxIosPlugin.swift'\n")
        podspec.write_text(clean_podspec.replace(
            "  s.vendored_frameworks", anchor_line + "  s.vendored_frameworks", 1))
        build.validate_upstream(plugin, lock)

        podspec.write_text(podspec.read_text() + "\ns.script_phase = { :name => 'unexpected build step' }\n")
        with self.assertRaisesRegex(ValueError, "package tree differs"):
            build.validate_upstream(plugin, lock)
        podspec.write_text(clean_podspec)
        simulator.write_bytes(b"changed simulator framework")
        with self.assertRaisesRegex(ValueError, "package tree differs"):
            build.validate_upstream(plugin, lock)

    def test_package_tree_hash_rejects_links_and_non_regular_entries(self):
        root = self.root / "tree"
        root.mkdir()
        target = root / "target"
        target.write_bytes(b"reviewed")
        link = root / "link"
        link.symlink_to(target)
        with self.assertRaisesRegex(ValueError, "linked native build output"):
            build.tree_hashes(root)
        link.unlink()
        if hasattr(os, "mkfifo"):
            fifo = root / "fifo"
            os.mkfifo(fifo)
            with self.assertRaisesRegex(ValueError, "non-regular native tree entry"):
                build.tree_hashes(root)

    def test_changed_dart_wrappers_require_profile_review(self):
        package = self.root / "dart"
        lib = package / "lib"
        lib.mkdir(parents=True)
        wrapper = lib / "wrapper.dart"
        wrapper.write_text("known wrapper")
        digest = hashlib.sha256(json.dumps(build.tree_hashes(lib), sort_keys=True).encode()).hexdigest()
        lock = {"app_profile": {"dart_lib_sha256": digest}}
        build.validate_dart_package(package, lock)
        wrapper.write_text("new native API calls")
        with self.assertRaisesRegex(ValueError, "Dart wrappers changed"):
            build.validate_dart_package(package, lock)

    def test_fixed_patch_requires_exact_inputs_and_outputs_and_preserves_model_code(self):
        source = self.root / "source"
        source.mkdir()
        original = source / "implementation.cc"
        original.write_text("old body\n")
        preserved = source / "model.cc"
        preserved.write_text("unchanged model and providers\n")
        patch_file = self.root / "profile.patch"
        patch_file.write_text("--- a/implementation.cc\n+++ b/implementation.cc\n@@ -1 +1 @@\n-old body\n+new body\n")
        lock = {"app_profile": {
            "patch": {"path": "profile.patch", "sha256": build.sha256(patch_file)},
            "patched_sources": {"implementation.cc": {
                "before_sha256": build.sha256(original),
                "after_sha256": hashlib.sha256(b"new body\n").hexdigest()}},
            "preserved_sources": {"model.cc": build.sha256(preserved)},
        }}
        build.apply_app_profile(source, lock, root=self.root)
        self.assertEqual(original.read_text(), "new body\n")
        self.assertEqual(preserved.read_text(), "unchanged model and providers\n")
        with self.assertRaisesRegex(ValueError, "source changed before"):
            build.apply_app_profile(source, lock, root=self.root)
        original.write_text("old body\n")
        lock["app_profile"]["patched_sources"]["implementation.cc"]["after_sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "reviewed app profile result"):
            build.apply_app_profile(source, lock, root=self.root)
        original.write_text("old body\n")
        preserved.write_text("unexpected model change\n")
        with self.assertRaisesRegex(ValueError, "preserved model/provider/header source changed"):
            build.apply_app_profile(source, lock, root=self.root)
        patch_file.write_text("altered patch")
        with self.assertRaisesRegex(ValueError, "reviewed SHA256 pin"):
            build.apply_app_profile(source, lock, root=self.root)

    def test_incremental_compile_rechecks_a_warm_receipt_without_pod_install(self):
        scripts = self.root / "scripts/apple"
        scripts.mkdir(parents=True)
        consumer = self.root / "lib/service.dart"
        consumer.parent.mkdir()
        consumer.write_text("import 'package:sherpa_onnx/sherpa_onnx.dart';\nOfflineRecognizer(moonshine);")
        profile_patch = scripts / "fixture.patch"
        profile_patch.write_text("reviewed fixed patch")
        package = self.root / "dart-package"
        library = package / "lib"
        library.mkdir(parents=True)
        wrapper = library / "wrapper.dart"
        wrapper.write_text("reviewed Dart wrapper")
        dart_digest = hashlib.sha256(json.dumps(build.tree_hashes(library), sort_keys=True).encode()).hexdigest()
        lock = {"app_profile": {"name": "fixture profile", "dart_lib_sha256": dart_digest,
                                "patch": {"path": "scripts/apple/fixture.patch", "sha256": build.sha256(profile_patch)},
                                "consumer_files": {"lib/service.dart": build.sha256(consumer)}}}
        source_lock = scripts / "sherpa-ios.lock.json"
        source_lock.write_text(json.dumps(lock))
        builder = scripts / "build_sherpa_ios.py"
        builder.write_text("fixture builder")
        identity = {"lock": build.sha256(source_lock), "builder": build.sha256(builder),
                    "app_profile": build.profile_identity(self.root, lock)}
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
        with patch.object(build, "package_root", return_value=package), \
                patch.object(build, "prepare", side_effect=AssertionError("An incremental build must not run pod preparation")):
            build.check_build(self.root)
            original = consumer.read_text()
            consumer.write_text(original.replace("moonshine", "whisper"))
            with self.assertRaisesRegex(ValueError, "consumer/model configuration changed"):
                build.check_build(self.root)
            consumer.write_text(original)
            wrapper.write_text("new wrapper calls unsupported APIs")
            with self.assertRaisesRegex(ValueError, "Dart wrappers changed"):
                build.check_build(self.root)
            wrapper.write_text("reviewed Dart wrapper")
            binary.write_bytes(macho(code=b"changed executable bytes"))
            with self.assertRaisesRegex(ValueError, "input/output hashes"):
                build.check_build(self.root)

    def test_preparation_caches_verified_output_and_rejects_tampering(self):
        plugin = self.root / "upstream"
        plugin.mkdir()
        (plugin / "pubspec.yaml").write_text("name: sherpa_onnx_ios\nversion: 2.0.1\n")
        archive_sha = json.loads(build.LOCK.read_text())["upstream_plugin"]["pub_archive_sha256"]
        (self.root / "pubspec.lock").write_text(
            "  sherpa_onnx_ios:\n"
            "    description:\n"
            "      name: sherpa_onnx_ios\n"
            f"      sha256: \"{archive_sha}\"\n"
            "      url: \"https://pub.dev\"\n"
            "    source: hosted\n"
            "    version: \"2.0.1\"\n"
        )
        dart = self.root / "dart"
        (dart / "lib/src").mkdir(parents=True)
        (dart / "lib/src/sherpa_onnx_bindings.dart").write_text("lookup('SherpaOnnxGetVersionStr');")

        def compile_plugin(original, dart_package, work, downloads, lock, *, root):
            staged = work / "plugin"
            staged.mkdir()
            (staged / "framework").write_bytes(b"verified replacement")
            return staged, {"original_device_binary_bytes": 200, "device_binary_bytes": 100}

        with patch.object(build, "package_root", side_effect=lambda root, name: plugin if name.endswith("_ios") else dart), \
                patch.object(build, "validate_upstream", return_value={}), \
                patch.object(build.platform, "system", return_value="Darwin"), \
                patch.object(build, "profile_identity", return_value={"name": "verified profile"}), \
                patch.object(build.ort_builder(), "profile_identity", return_value={"name": "verified ORT profile"}), \
                patch.object(build.ort_builder(), "validate_prepared_receipt"), \
                patch.object(build, "validate_dart_package"), \
                patch.object(build.shutil, "which", return_value="/tool"), patch.object(build, "run", return_value="toolchain"), \
                patch.object(build, "build_plugin", side_effect=compile_plugin) as compiler:
            first = build.prepare(self.root)
            second = build.prepare(self.root)
            self.assertEqual(first, second)
            self.assertEqual(compiler.call_count, 1)
            with patch.object(build.sys, "version_info", (3, 99, 0)):
                changed_python = build.prepare(self.root)
            self.assertNotEqual(first, changed_python)
            self.assertEqual(compiler.call_count, 2)
            (first / "framework").write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "Cached Sherpa framework changed"):
                build.prepare(self.root)
            self.assertEqual(compiler.call_count, 2)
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
