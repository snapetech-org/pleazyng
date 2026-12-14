#!/usr/bin/env python3
"""Exercise manifest repair and transactional pre-signing bundle cleanup."""

import base64
import json
from pathlib import Path
import plistlib
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import optimize_ios_bundle as size


def macho(*, local=True, export_value=4096, marker=False):
    strings = b"\0_exported\0_local\0radr://5614542\0"
    symbols = [struct.pack("<IBBHQ", 1, 0x0f, 1, 0, export_value)]
    if local:
        symbols.append(struct.pack("<IBBHQ", 11, 0x0e, 1, 0, 8192))
    if marker:
        symbols.append(struct.pack("<IBBHQ", 18, 0x3c, 0, 0, 90260802))
    symbol_data = b"".join(symbols)
    command_bytes = 64
    symbol_offset = 32 + command_bytes
    string_offset = symbol_offset + len(symbol_data)
    exports = b"fixture-export-trie"
    header = struct.pack("<8I", 0xfeedfacf, 0x100000c, 0, 6, 3, command_bytes, 0, 0)
    commands = (struct.pack("<6I", 2, 24, symbol_offset, len(symbols), string_offset, len(strings))
                + struct.pack("<2I", 0x1b, 24) + b"fixture-uuid-123"
                + struct.pack("<4I", 0x80000033, 16, string_offset + len(strings), len(exports)))
    return header + commands + symbol_data + strings + exports


class ManifestTests(unittest.TestCase):
    def test_removal_preserves_scaled_images_unicode_and_binary_alignment(self):
        web = next(iter(size.WEB_ASSETS))
        original = {
            web: [{"asset": web}],
            "画像.png": [{"asset": "画像.png"}, {"asset": "3.0x/画像.png", "dpr": 3.0}],
            "variants": [{"asset": web}, {"asset": "native.png", "dpr": 1.5}],
        }
        encoded = size.encode_manifest(original)
        self.assertEqual(size.decode_manifest(encoded), original)
        filtered = size.filtered_manifest(size.decode_manifest(encoded))
        self.assertEqual(filtered["画像.png"], original["画像.png"])
        self.assertEqual(filtered["variants"], [{"asset": "native.png", "dpr": 1.5}])
        self.assertNotIn(web, filtered)
        self.assertEqual(size.decode_manifest(size.encode_manifest(filtered)), filtered)

    def test_extended_lengths_and_scalar_metadata_round_trip(self):
        original = {"a" * 66000: [{"asset": "b" * 300, "integer": 2 ** 35,
                                   "small": -1, "boolean": True, "null": None}]}
        self.assertEqual(size.decode_manifest(size.encode_manifest(original)), original)

    def test_invalid_manifests_are_rejected(self):
        for data in (b"", b"\x07\xff", b"\x08\x00", b"\x0d\x00extra", b"\x0d\xfe\x00"):
            with self.subTest(data=data), self.assertRaises(ValueError):
                size.decode_manifest(data)

    def test_plans_binary_json_and_base64_manifests_without_mutating_files(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            web = sorted(size.WEB_ASSETS)[0]
            (root / web).parent.mkdir(parents=True)
            (root / web).write_bytes(b"web resource")
            binary = {web: [{"asset": web}], "native": [{"asset": "native", "dpr": 2.0}]}
            legacy = {web: [web], "native": ["native"]}
            (root / "AssetManifest.bin").write_bytes(size.encode_manifest(binary))
            (root / "AssetManifest.json").write_text(json.dumps(legacy))
            (root / "AssetManifest.bin.json").write_text(json.dumps(base64.b64encode(size.encode_manifest(binary)).decode()))
            edits, removed = size.asset_changes(root)
            self.assertEqual(removed, [web])
            self.assertEqual(len(edits), 3)
            self.assertEqual(size.decode_manifest(edits["AssetManifest.bin"]), {"native": binary["native"]})
            self.assertEqual(json.loads(edits["AssetManifest.json"]), {"native": ["native"]})
            self.assertEqual(size.decode_manifest(base64.b64decode(json.loads(edits["AssetManifest.bin.json"]))), {"native": binary["native"]})
            self.assertTrue((root / web).is_file())
            self.assertEqual(size.decode_manifest((root / "AssetManifest.bin").read_bytes()), binary)

    def test_missing_manifest_does_not_delete_a_web_file(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            path = root / sorted(size.WEB_ASSETS)[0]
            path.parent.mkdir(parents=True)
            path.write_bytes(b"keep until metadata can be repaired")
            with self.assertRaisesRegex(size.BundleSizeError, "without a supported"):
                size.asset_changes(root)
            self.assertTrue(path.is_file())


class FrameworkTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.app = self.root / "Pleazyng.app"
        (self.app / "Frameworks").mkdir(parents=True)
        (self.app / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "org.snapetech.pleazyng", "CFBundleVersion": "215",
            "CFBundleShortVersionString": "3.0.56",
        }))
        self.calls = []
        self.signature_identifier_patch = patch.object(
            size,
            "_signature_identifier",
            side_effect=lambda framework: plistlib.loads((framework / "Info.plist").read_bytes()).get(
                "CFBundleIdentifier"
            ),
        )
        self.signature_identifier_patch.start()
        self.addCleanup(self.signature_identifier_patch.stop)

    def framework(self, name="Example", *, local=True):
        framework = self.app / "Frameworks" / f"{name}.framework"
        framework.mkdir()
        (framework / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleExecutable": name,
            "CFBundleIdentifier": f"org.snapetech.pleazyng.{name.lower()}",
        }))
        (framework / name).write_bytes(macho(local=local))
        (framework / name).chmod(0o755)
        return framework

    def tool(self, arguments):
        self.calls.append(arguments)
        if arguments[:2] == ["xcrun", "strip"]:
            Path(arguments[5]).write_bytes(macho(local=False))
        return b""

    def test_strip_preserves_exports_uuid_entitlements_and_external_symbols(self):
        framework = self.framework()
        original = size.symbol_inventory(framework / "Example")
        symbols = self.root / "Example.framework.dSYM"
        symbols.write_bytes(b"external crash symbols")
        with patch.object(size, "_run", side_effect=self.tool), patch.object(size, "_entitlements", return_value={"fixture": True}):
            result = size.optimize_framework(framework, identity="distribution", keychain="/tmp/signing.keychain-db")
        self.assertEqual(result["local_symbols_removed"], 1)
        self.assertEqual(size.symbol_inventory(framework / "Example")["externals"], original["externals"])
        self.assertEqual(symbols.read_bytes(), b"external crash symbols")
        sign = next(call for call in self.calls if "--sign" in call)
        self.assertIn("--entitlements", sign)
        self.assertIn("/tmp/signing.keychain-db", sign)
        self.assertTrue(any(call[:3] == ["codesign", "--verify", "--strict"] for call in self.calls))
        self.assertEqual((framework / "Example").stat().st_mode & 0o777, 0o755)
        with patch.object(size, "_run") as command:
            self.assertIsNone(size.optimize_framework(framework, identity="distribution", keychain=None))
            command.assert_not_called()

    def test_changed_export_aborts_without_replacing_original_framework(self):
        framework = self.framework()
        original = (framework / "Example").read_bytes()
        def broken_strip(arguments):
            Path(arguments[5]).write_bytes(macho(local=False, export_value=9999))
            return b""
        with patch.object(size, "_run", side_effect=broken_strip), patch.object(size, "_entitlements", return_value={}):
            with self.assertRaisesRegex(size.BundleSizeError, "public symbols"):
                size.optimize_framework(framework, identity="distribution", keychain=None)
        self.assertEqual((framework / "Example").read_bytes(), original)
        self.assertFalse(list(self.root.glob(".pleazyng-size-*")))

    def test_strip_retaining_required_locals_does_not_resign_an_unchanged_binary(self):
        framework = self.framework()
        def no_change(arguments):
            self.calls.append(arguments)
            Path(arguments[5]).write_bytes(Path(arguments[6]).read_bytes())
            return b""
        with patch.object(size, "_run", side_effect=no_change), patch.object(size, "_entitlements", return_value={}):
            self.assertIsNone(size.optimize_framework(framework, identity="distribution", keychain=None))
        self.assertEqual(len(self.calls), 1)

    def test_strip_or_sign_failure_keeps_the_original_framework(self):
        for failure in ("strip", "sign"):
            with self.subTest(failure=failure):
                framework = self.framework(failure)
                original = (framework / failure).read_bytes()
                def tool(arguments):
                    if (failure == "strip" and arguments[:2] == ["xcrun", "strip"]) or (failure == "sign" and "--sign" in arguments):
                        raise subprocess.CalledProcessError(1, arguments)
                    return self.tool(arguments)
                with patch.object(size, "_run", side_effect=tool), patch.object(size, "_entitlements", return_value={}):
                    with self.assertRaises(subprocess.CalledProcessError):
                        size.optimize_framework(framework, identity="distribution", keychain=None)
                self.assertEqual((framework / failure).read_bytes(), original)

    def test_app_framework_is_resigned_after_resource_only_cleanup(self):
        framework = self.framework("App", local=False)
        assets = framework / "flutter_assets"
        assets.mkdir()
        manifest = {"native": [{"asset": "native"}]}
        for name in size.WEB_ASSETS:
            path = assets / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"web only")
            manifest[name] = [{"asset": name}]
        (assets / "native").write_bytes(b"native model data")
        (assets / "AssetManifest.bin").write_bytes(size.encode_manifest(manifest))
        with patch.object(size, "_run", side_effect=self.tool), patch.object(size, "_entitlements", return_value={}):
            report = size.optimize_bundle(self.app, identity="distribution")
        self.assertEqual(report["app_build"], "215")
        self.assertEqual(len(report["frameworks"][0]["removed_assets"]), 4)
        self.assertEqual((assets / "native").read_bytes(), b"native model data")
        self.assertEqual(size.decode_manifest((assets / "AssetManifest.bin").read_bytes()), {"native": [{"asset": "native"}]})
        self.assertFalse(any(call[:2] == ["xcrun", "strip"] for call in self.calls))
        self.assertTrue(any("--sign" in call for call in self.calls))
        self.assertFalse(report["app_store_download_verified"])

    def test_symlinks_and_missing_identity_are_rejected_before_mutation(self):
        framework = self.framework()
        (framework / "external").symlink_to(self.root / "outside")
        with self.assertRaisesRegex(size.BundleSizeError, "symlinked"):
            size.optimize_framework(framework, identity="distribution", keychain=None)
        with self.assertRaisesRegex(size.BundleSizeError, "real iOS signing identity"):
            size.optimize_bundle(self.app, identity="-")

    def test_linker_marker_is_not_mistaken_for_unstripped_debug_symbols(self):
        binary = self.root / "marker"
        binary.write_bytes(macho(local=False, marker=True))
        self.assertEqual(size.symbol_inventory(binary)["local_count"], 0)


class XcodePhaseTests(unittest.TestCase):
    def test_debug_simulator_and_unsigned_products_are_not_mutated(self):
        for values in ({"CONFIGURATION": "Debug"}, {"CONFIGURATION": "Release", "PLATFORM_NAME": "iphonesimulator"},
                       {"CONFIGURATION": "Release", "PLATFORM_NAME": "iphoneos", "CODE_SIGNING_ALLOWED": "NO"}):
            with patch.object(size, "optimize_bundle") as optimize:
                self.assertIn("skipped", size.xcode_phase(values))
                optimize.assert_not_called()

    def test_resolved_keychain_and_external_receipt_path_are_used(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            env = {"CONFIGURATION": "Release", "PLATFORM_NAME": "iphoneos", "TARGET_BUILD_DIR": str(root),
                   "WRAPPER_NAME": "Pleazyng.app", "DERIVED_FILE_DIR": str(root / "Derived"),
                   "EXPANDED_CODE_SIGN_IDENTITY": "distribution", "OTHER_CODE_SIGN_FLAGS": '--keychain "/tmp/task signing.keychain"'}
            with patch.object(size, "optimize_bundle", return_value={"schema_version": 1}) as optimize:
                size.xcode_phase(env)
                optimize.assert_called_once_with(root / "Pleazyng.app", identity="distribution", keychain="/tmp/task signing.keychain")
            self.assertTrue((root / "Derived" / size.RECEIPT_NAME).is_file())
            env["PLEAZYNG_SIZE_RECEIPT_PATH"] = str(root / "Pleazyng.app" / "receipt.json")
            with self.assertRaisesRegex(size.BundleSizeError, "outside the signed app"):
                size.xcode_phase(env)

    def test_phase_runs_after_every_framework_embed_and_keeps_all_icon_choices(self):
        project = (Path(__file__).resolve().parents[2] / "ios/Runner.xcodeproj/project.pbxproj").read_text()
        start = project.index('97C146ED1CF9000F007C117D /* Runner */ = {')
        block = project[start:project.index('buildRules = (', start)]
        self.assertGreater(block.index('Optimize iOS release bundle'), block.index('[CP] Embed Pods Frameworks'))
        self.assertGreater(block.index('Optimize iOS release bundle'), block.index('Prune verified static MPVKit wrappers'))
        release = project[project.index('97C147071CF9000F007C117D /* Release */ = {'):]
        release = release[:release.index('name = Release;')]
        self.assertIn('ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS = YES;', release)
        self.assertIn('ASSETCATALOG_COMPILER_OPTIMIZATION = space;', release)
        self.assertIn('SWIFT_OPTIMIZATION_LEVEL = "-Osize";', release)


if __name__ == "__main__":
    unittest.main()
