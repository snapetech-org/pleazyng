#!/usr/bin/env python3
"""Check the runtime profile, deployment contract and independent cache binding."""
import copy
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

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_onnxruntime_ios as build
import build_sherpa_ios as sherpa


def static_archive(*, cpu=0x100000C, target=2, minimum=(15 << 16) | (5 << 8), code=b"runtime"):
    command = struct.pack("<6I", 0x32, 24, target, minimum, 27 << 16, 0)
    member = struct.pack("<8I", 0xFEEDFACF, cpu, 0, 1, 1, len(command), 0, 0) + command + code
    header = f"{'runtime.o/':<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(member):<10}`\n".encode()
    return b"!<arch>\n" + header + member + (b"\n" if len(member) % 2 else b"")


class OnnxRuntimeBuildTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.scripts = self.root / "scripts/apple"
        self.scripts.mkdir(parents=True)
        for name in ("build_onnxruntime_ios.py", "build_sherpa_ios.py"):
            (self.scripts / name).write_text("reviewed " + name)
        self.consumer = self.root / "lib/speech.dart"
        self.consumer.parent.mkdir()
        self.consumer.write_text("import 'package:sherpa_onnx/sherpa_onnx.dart';\nOfflineRecognizer(moonshine);")
        self.config = self.scripts / "operators.config"
        self.config.write_text("ai.onnx;13;Add\n")
        self.profile = {
            "version": "1.28.2", "source": {"sha256": "0" * 64}, "dependencies": [],
            "python_dependency": {"sha256": "1" * 64},
            "operator_config": {"path": "scripts/apple/operators.config", "sha256": sherpa.sha256(self.config)},
            "providers": build.PROVIDERS, "deployment_target": "15.5",
            "consumer_files": {"lib/speech.dart": sherpa.sha256(self.consumer)},
        }
        self.profile_path = self.scripts / "runtime.lock.json"
        self.profile_path.write_text(json.dumps(self.profile))
        self.lock = {"onnxruntime": {"version": "1.28.2", "build_lock": {
            "path": "scripts/apple/runtime.lock.json", "sha256": sherpa.sha256(self.profile_path)}},
            "app_profile": {"consumer_files": self.profile["consumer_files"]}}
        self.toolchain = {"python": [3, 12, 0], "xcode": "Xcode", "sdk": "SDK", "cmake": "CMake", "clang": "Clang"}

    def identity(self):
        return build.runtime_identity(self.root, self.profile, self.toolchain)

    def cached(self):
        identity = self.identity()
        cache = self.root / "build/ios-onnxruntime-native"
        output = cache / build.cache_key(identity)
        artifact = output / "artifact"
        library = artifact / "onnxruntime.framework/onnxruntime"
        library.parent.mkdir(parents=True)
        library.write_bytes(static_archive())
        receipt = {"schema_version": 1, "identity": identity,
                   "settings": dict(build.PRESERVED_SETTINGS), "providers": list(build.PROVIDERS),
                   "contract": build.static_contract(library), "dependency_archives": {},
                   "tensor_type_overrides_unchanged": True, "files": sherpa.tree_hashes(artifact)}
        path = output / "build-receipt.json"
        path.write_text(json.dumps(receipt))
        return cache, library, path, receipt

    def test_static_device_archive_rejects_architecture_platform_and_floor_regressions(self):
        library = self.root / "library"
        library.write_bytes(static_archive())
        self.assertEqual(build.static_contract(library)["objects"], 1)
        for changed in ({"cpu": 0x1000007}, {"target": 7}, {"minimum": 16 << 16}):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                library.write_bytes(static_archive(**changed))
                build.static_contract(library)
        for payload in (b"dylib", static_archive()[:-2]):
            with self.subTest(payload=payload[:8]), self.assertRaises(ValueError):
                library.write_bytes(payload)
                build.static_contract(library)

    def test_runtime_cache_ignores_consumer_text_but_binds_real_compilation_inputs(self):
        before = self.identity()
        changed = copy.deepcopy(self.profile)
        changed["consumer_files"] = {"lib/speech.dart": "different reviewed UI text"}
        self.assertEqual(build.runtime_identity(self.root, changed, self.toolchain), before)
        changed["operator_config"]["sha256"] = "f" * 64
        self.assertNotEqual(build.runtime_identity(self.root, changed, self.toolchain), before)
        self.assertNotEqual(build.runtime_identity(self.root, self.profile, dict(self.toolchain, sdk="new SDK")), before)
        (self.scripts / "build_onnxruntime_ios.py").write_text("changed build recipe")
        self.assertNotEqual(self.identity(), before)

    def test_source_profile_rechecks_consumer_and_operator_pins_before_warm_cache_use(self):
        build.profile_identity(self.root, self.lock)
        original = self.consumer.read_text()
        self.consumer.write_text(original + "\nOfflineTts(config);")
        with self.assertRaisesRegex(ValueError, "consumer/model configuration changed"):
            build.profile_identity(self.root, self.lock)
        self.consumer.write_text(original)
        self.config.write_text("different operators")
        with self.assertRaisesRegex(ValueError, "operator profile"):
            build.profile_identity(self.root, self.lock)

    def test_verified_cache_rejects_changed_output_and_forged_contract(self):
        cache, library, path, receipt = self.cached()
        build.verify_cache(cache, self.identity())
        library.write_bytes(static_archive(code=b"changed runtime"))
        with self.assertRaisesRegex(ValueError, "input/output hashes"):
            build.verify_cache(cache, self.identity())
        library.write_bytes(static_archive())
        receipt["settings"]["onnxruntime_USE_COREML"] = "OFF"
        path.write_text(json.dumps(receipt))
        with self.assertRaisesRegex(ValueError, "preserved runtime contract"):
            build.verify_cache(cache, self.identity())

    def test_selected_sherpa_receipt_requires_matching_nested_runtime_evidence(self):
        _, _, _, receipt = self.cached()
        outer = {"identity": dict(self.toolchain),
                 "onnxruntime_build": receipt}
        build.validate_prepared_receipt(self.root, self.lock, outer)
        for mutation, message in (("missing", "missing its ONNX Runtime"),
                                  ("toolchain", "toolchains do not match"),
                                  ("archive", "static iOS 15.5 archive"),
                                  ("source", "selected build inputs")):
            bad = copy.deepcopy(outer)
            if mutation == "missing":
                bad.pop("onnxruntime_build")
            elif mutation == "toolchain":
                bad["onnxruntime_build"]["identity"]["toolchain"]["sdk"] = "wrong SDK"
            elif mutation == "archive":
                bad["onnxruntime_build"]["contract"]["static_archive_sha256"] = "0" * 64
            else:
                bad["onnxruntime_build"]["identity"]["operators"] = "0" * 64
            with self.subTest(mutation=mutation), self.assertRaisesRegex(ValueError, message):
                build.validate_prepared_receipt(self.root, self.lock, bad)

    def test_required_loader_provider_and_type_settings_are_checked_in_actual_cache(self):
        cache = self.root / "CMakeCache.txt"
        cache.write_text("\n".join(f"{key}:STRING={value}" for key, value in build.PRESERVED_SETTINGS.items()))
        build.validate_cmake_cache(cache)
        original = cache.read_text()
        for key in ("onnxruntime_USE_XNNPACK", "onnxruntime_USE_COREML", "onnxruntime_DISABLE_EXCEPTIONS",
                    "onnxruntime_MINIMAL_BUILD", "onnxruntime_DISABLE_FLOAT8_TYPES", "CMAKE_OSX_DEPLOYMENT_TARGET"):
            with self.subTest(setting=key), self.assertRaisesRegex(ValueError, "required provider/loader/type/error/platform"):
                cache.write_text(original.replace(f"{key}:STRING={build.PRESERVED_SETTINGS[key]}", f"{key}:STRING=changed"))
                build.validate_cmake_cache(cache)

    def test_selective_source_extraction_retains_native_tools_and_rejects_hidden_traversal(self):
        archive = self.root / "source.tar.gz"
        with tarfile.open(archive, "w:gz") as output:
            for name in ("source/cmake/CMakeLists.txt", "source/onnxruntime/core/runtime.cc", "source/onnxruntime/test/fixture"):
                member = tarfile.TarInfo(name)
                member.size = 3
                output.addfile(member, io.BytesIO(b"abc"))
        destination = self.root / "source"
        sherpa.extract_archive(archive, destination, include=build.build_source_file)
        self.assertTrue((destination / "onnxruntime/core/runtime.cc").is_file())
        self.assertFalse((destination / "onnxruntime/test/fixture").exists())
        with tarfile.open(archive, "w:gz") as output:
            member = tarfile.TarInfo("source/onnxruntime/test/../../../escape")
            member.size = 3
            output.addfile(member, io.BytesIO(b"abc"))
        with self.assertRaisesRegex(ValueError, "Unsafe native"):
            sherpa.extract_archive(archive, self.root / "unsafe", include=build.build_source_file)

    def test_dependencies_are_local_hash_checked_and_undeclared_fetches_fail_closed(self):
        source = self.root / "source"
        (source / "cmake").mkdir(parents=True)
        data = b"locked archive"
        digest = hashlib.sha256(data).hexdigest()
        cache = self.root / "downloads"
        cache.mkdir()
        (cache / digest).write_bytes(data)
        spec = {"name": "dep", "url": "https://example.invalid/dep.zip",
                "sha256": digest, "sha1": hashlib.sha1(data).hexdigest()}
        manifest = source / "cmake/deps.txt"
        manifest.write_text(f"dep;{spec['url']};{spec['sha1']}\nunused;https://example.invalid/unused.zip;{'0' * 40}\n")
        with patch.object(sherpa, "urlopen", side_effect=AssertionError("Network must not be used for pinned cached inputs")):
            result = build.localize_dependencies(source, {"dependencies": [spec]}, self.root / "inputs", cache)
        self.assertEqual(result, {"dep": digest})
        self.assertNotIn("https://", manifest.read_text())
        self.assertIn("undeclared-unused.zip", manifest.read_text())
        self.assertFalse((self.root / "inputs/undeclared-unused.zip").exists())

    def test_current_checked_in_runtime_profile_is_bound_to_the_real_app_consumer(self):
        root = Path(__file__).resolve().parents[2]
        lock = json.loads((root / "scripts/apple/sherpa-ios.lock.json").read_text())
        profile = build.load_profile(root, lock)
        self.assertEqual(profile["retained_operator_families"], 201)
        self.assertEqual(profile["providers"], build.PROVIDERS)
        self.assertEqual(len(profile["dependencies"]), 20)


if __name__ == "__main__":
    unittest.main()
