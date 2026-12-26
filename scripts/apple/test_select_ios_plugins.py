"""Exercise native selection, regeneration, opt-in telemetry and bundle gates."""
import base64
import json
from pathlib import Path
import plistlib
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from apple import select_ios_plugins as profile


ROOT = Path(__file__).resolve().parents[2]


def encoded(*defines):
    return ",".join(base64.b64encode(value.encode()).decode() for value in defines)


def registrant():
    imports, registrations = [], []
    for name, classname in profile.PLUGIN_CLASSES.items():
        imports.append(f"#if __has_include(<{name}/{classname}.h>)\n#import <{name}/{classname}.h>\n#else\n@import {name};\n#endif\n")
        registrations.append(f'  [{classname} registerWithRegistrar:[registry registrarForPlugin:@"{classname}"]];\n')
    return "// Generated file. Do not edit.\n" + "\n".join(imports) + "\nvoid registerPlugins() {\n" + "".join(registrations) + "}\n"


def macho(*dependencies, command=0xc):
    commands = []
    for dependency in dependencies:
        name = dependency.encode() + b"\0"
        length = (24 + len(name) + 7) & ~7
        commands.append(struct.pack("<6I", command, length, 24, 0, 0, 0) + name + b"\0" * (length - 24 - len(name)))
    data = b"".join(commands)
    return struct.pack("<8I", 0xfeedfacf, 0x100000c, 0, 6, len(commands), len(data), 0, 0) + data


def write_bundle(directory, executable, data=None):
    directory.mkdir(parents=True)
    (directory / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": executable}))
    (directory / executable).write_bytes(macho() if data is None else data)


class PluginSelectionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)

    def test_only_explicit_true_enables_sentry_and_unrelated_defines_stay_private(self):
        self.assertFalse(profile.sentry_enabled(""))
        for value in ("false", "1", "TRUE", ""):
            self.assertFalse(profile.sentry_enabled(encoded("ENABLE_SENTRY=" + value)))
        self.assertTrue(profile.sentry_enabled(encoded("ENABLE_SENTRY=true", "SENTRY_DSN=private-value")))
        self.assertFalse(profile.sentry_enabled(encoded("ENABLE_SENTRY=true", "ENABLE_SENTRY=false")))
        with self.assertRaisesRegex(profile.PluginProfileError, "base64 DART_DEFINES") as error:
            profile.sentry_enabled("private-bad-value")
        self.assertNotIn("private-bad-value", str(error.exception))

    def test_active_xcode_environment_takes_precedence_over_last_generated_build(self):
        generated = self.root / "ios/Flutter/Generated.xcconfig"
        generated.parent.mkdir(parents=True)
        generated.write_text("DART_DEFINES=" + encoded("ENABLE_SENTRY=true") + "\n")
        self.assertTrue(profile.sentry_enabled(profile.read_defines(self.root, {})))
        self.assertFalse(profile.sentry_enabled(profile.read_defines(self.root, {"DART_DEFINES": ""})))

    def test_registrant_guards_survive_flutter_regeneration_and_feature_switches(self):
        original = registrant()
        disabled = profile.guarded_registrant(original, False)
        self.assertEqual(disabled.count("#if 0\n"), 6)
        self.assertEqual(profile.guarded_registrant(disabled, False), disabled)
        enabled = profile.guarded_registrant(disabled, True)
        self.assertEqual(enabled.count("#if 0\n"), 4)
        self.assertEqual(enabled.count("#if 1\n"), 2)
        self.assertEqual(profile.guarded_registrant(enabled, False), disabled)
        self.assertEqual(profile.guarded_registrant(original, False), disabled)

    def test_unknown_generated_registrar_shape_fails_instead_of_leaving_native_calls(self):
        with self.assertRaisesRegex(profile.PluginProfileError, "registrar shape"):
            profile.guarded_registrant(registrant().replace("WebViewFlutterPlugin", "FutureWebViewPlugin"), False)

    def test_source_only_codeql_checkout_preserves_pod_inspection_but_cannot_compile(self):
        self.assertIsNone(profile.prepare(self.root, False))
        with self.assertRaisesRegex(profile.PluginProfileError, "selection is missing"):
            profile.check_build(self.root, False)
        (self.root / ".flutter-plugins-dependencies").write_text("{}")
        with self.assertRaisesRegex(profile.PluginProfileError, "flutter pub get"):
            profile.prepare(self.root, False)

    @unittest.skipUnless(shutil.which("clang"), "Clang is required for Objective-C preprocessing")
    def test_disabled_imports_and_registration_do_not_reach_objc_compiler(self):
        source = self.root / "GeneratedPluginRegistrant.m"
        source.write_text(profile.guarded_registrant(registrant(), False))
        result = subprocess.run(["clang", "-fsyntax-only", "-x", "objective-c", str(source)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_prepared_translation_keeps_model_manager_and_omits_only_image_adapter(self):
        source = self.root / "source"
        native = source / "ios/Classes"
        native.mkdir(parents=True)
        manager = "import MLKitCommon\npublic class GenericModelManager {}\n"
        (native / "GenericModelManager.swift").write_text(manager)
        (native / "GoogleMlKitCommonsPlugin.swift").write_text("import Flutter\nimport MLKitVision\n")
        (native / "MLKVisionImage+FlutterPlugin.swift").write_text("original uncompiled image adapter\n")
        (source / "ios/google_mlkit_commons.podspec").write_text("s.source_files = 'Classes/**/*.swift'\ns.dependency 'MLKitVision', '~> 10.0.0'\n")
        (source / "LICENSE").write_text("original license\n")
        (source / "pubspec.yaml").write_text("name: google_mlkit_commons\n")
        original = profile.file_manifest(source)
        destination = self.root / "prepared"
        profile.narrow_plugin(source, destination, "google_mlkit_commons")
        self.assertEqual(profile.file_manifest(source), original)
        self.assertEqual((destination / "ios/Classes/GenericModelManager.swift").read_text(), manager)
        spec = (destination / "ios/google_mlkit_commons.podspec").read_text()
        self.assertIn("Classes/GenericModelManager.swift", spec)
        self.assertNotIn("MLKVisionImage", spec)
        self.assertIn("MLKitCommon", spec)
        self.assertNotIn("MLKitVision", spec)
        self.assertEqual((destination / "LICENSE").read_text(), "original license\n")

    def test_ordered_collection_subspec_keeps_all_webview_source_unchanged(self):
        source = self.root / "source"
        (source / "ios/Classes").mkdir(parents=True)
        (source / "ios/Classes/WKUserContentController.swift").write_text("import Collections\nlet scripts = OrderedSet<Int>()\n")
        (source / "ios/flutter_inappwebview_ios.podspec").write_text("s.dependency 'swift-collections', '~>1.1.1'\n")
        (source / "LICENSE").write_text("original license")
        (source / "pubspec.yaml").write_text("name: flutter_inappwebview_ios\n")
        destination = self.root / "prepared"
        profile.narrow_plugin(source, destination, "flutter_inappwebview_ios")
        self.assertEqual((source / "ios/Classes/WKUserContentController.swift").read_bytes(), (destination / "ios/Classes/WKUserContentController.swift").read_bytes())
        self.assertIn("swift-collections/OrderedCollections", (destination / "ios/flutter_inappwebview_ios.podspec").read_text())

    def test_cast_keeps_all_sources_and_only_removes_its_unused_second_protobuf(self):
        source = self.root / "source"
        (source / "ios/Sources").mkdir(parents=True)
        native = "import GoogleCast\nlet session = GCKCastContext.sharedInstance().sessionManager\n"
        (source / "ios/Sources/Cast.swift").write_text(native)
        (source / "ios/flutter_chrome_cast.podspec").write_text(
            "  s.dependency 'google-cast-sdk', '~> 4.8.4'\n  s.dependency 'Protobuf'\n")
        (source / "LICENSE").write_text("original license")
        (source / "pubspec.yaml").write_text("name: flutter_chrome_cast\n")
        original = profile.file_manifest(source)
        destination = self.root / "prepared"
        profile.narrow_plugin(source, destination, "flutter_chrome_cast")
        self.assertEqual(profile.file_manifest(source), original)
        self.assertEqual((destination / "ios/Sources/Cast.swift").read_text(), native)
        self.assertEqual((destination / "ios/flutter_chrome_cast.podspec").read_text(),
                         "  s.dependency 'google-cast-sdk', '= 4.8.4'\n")

    def check_build(self, enabled):
        profile.check_build(self.root, enabled, lock_path=getattr(self, "lock_path", profile.LOCK))

    def installed_profile(self, enabled):
        lock = json.loads(profile.LOCK.read_text())
        for relative in lock["google_cast_static"]["binaries"]:
            binary = self.root / "ios/Pods/google-cast-sdk" / relative
            binary.parent.mkdir(parents=True, exist_ok=True)
            binary.write_bytes(b"reviewed static Cast SDK fixture\n")
            lock["google_cast_static"]["binaries"][relative] = profile.sha256(binary)
        self.lock_path = self.root / "native-plugins.lock.json"
        self.lock_path.write_text(json.dumps(lock))
        (self.root / "pubspec.yaml").write_text("flutter:\n  config:\n    enable-swift-package-manager: false\n")
        sources = {
            "lib/main.dart": "const _enableSentry = bool.fromEnvironment('ENABLE_SENTRY', defaultValue: false);\n"
                             "if (_enableSentry && _sentryDsn.isNotEmpty) { SentryFlutter.init(); }\n",
            "lib/services/supporter/supporter_service.dart": "amazonStoreBuild isAmazonStoreBuild\n",
            "lib/services/supporter/supporter_mode.dart": "bool isAmazonStoreBuild() => enabled && !kIsWeb && (platform ?? defaultTargetPlatform) == TargetPlatform.android;\n",
        }
        for relative, content in sources.items():
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        config = self.root / ".dart_tool/package_config.json"
        config.parent.mkdir()
        config.write_text(json.dumps({"packages": [{"name": name, "rootUri": self.root.as_uri()}
            for name in ("google_mlkit_commons", "google_mlkit_translation")]}))
        identity = profile.policy_identity(self.lock_path)
        directory = self.root / "build/ios-native-plugins" / identity
        for name in profile.PREPARED_PACKAGES:
            (directory / name).mkdir(parents=True)
            (directory / name / "source").write_text(name)
        outputs = {name: profile.file_manifest(directory / name) for name in profile.PREPARED_PACKAGES}
        (directory / "prepared.json").write_text(json.dumps({"outputs": outputs}))
        receipt = self.root / profile.RECEIPT
        receipt.parent.mkdir(parents=True, exist_ok=True)
        receipt.write_text(json.dumps({"schema": 1, "policy_identity": identity,
                                      "sentry_enabled": enabled, "excluded_plugins": profile.excluded_plugins(enabled),
                                      "prepared_plugins": {name: str(directory / name) for name in profile.PREPARED_PACKAGES}}))
        names = ["flutter_chrome_cast", "google_mlkit_commons", "google_mlkit_translation", "MLKitCommon", "MLKitTranslate", "MLKitNaturalLanguage", "flutter_inappwebview_ios", "in_app_purchase_storekit", "swift-collections/OrderedCollections", "InternalCollectionsUtilities"]
        if enabled:
            names += ["sentry_flutter", "Sentry/HybridSDK"]
        (receipt.parent / "Manifest.lock").write_text("PODS:\n" + "".join(f"  - {name} (1.0)\n" for name in names)
            + f"  - google-cast-sdk (4.8.4)\nSPEC CHECKSUMS:\n  google-cast-sdk: {lock['google_cast_static']['podspec_checksum']}\n")
        target = self.root / "ios/Runner/GeneratedPluginRegistrant.m"
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(registrant())
        return directory

    def test_profile_switch_cannot_silently_lose_enabled_sentry(self):
        self.installed_profile(False)
        with self.assertRaisesRegex(profile.PluginProfileError, "ENABLE_SENTRY setting"):
            self.check_build(True)
        self.check_build(False)

    def test_enabled_sentry_profile_preserves_registration(self):
        self.installed_profile(True)
        self.check_build(True)
        self.assertIn("#if 1\n#if __has_include(<sentry_flutter/", (self.root / "ios/Runner/GeneratedPluginRegistrant.m").read_text())

    def test_pods_with_returned_mlkit_vision_are_rejected(self):
        self.installed_profile(False)
        manifest = self.root / "ios/Pods/Manifest.lock"
        manifest.write_text(manifest.read_text() + "  - MLKitVision (10.0.0)\n")
        with self.assertRaisesRegex(profile.PluginProfileError, "Unconsumed native dependencies returned"):
            self.check_build(False)

    def test_prepared_source_changes_after_install_are_rejected(self):
        directory = self.installed_profile(False)
        (directory / "google_mlkit_commons/source").write_text("changed")
        with self.assertRaisesRegex(profile.PluginProfileError, "changed after pod install"):
            self.check_build(False)

    def test_incremental_build_rechecks_new_native_plugin_consumers(self):
        self.installed_profile(False)
        self.check_build(False)
        (self.root / "lib/new_consumer.dart").write_text("import 'package:webview_flutter/webview_flutter.dart';\n")
        with self.assertRaisesRegex(profile.PluginProfileError, "New webview_flutter consumer"):
            self.check_build(False)

    def test_second_protobuf_pod_or_changed_static_cast_sdk_is_rejected(self):
        self.installed_profile(False)
        manifest = self.root / "ios/Pods/Manifest.lock"
        original = manifest.read_text()
        manifest.write_text(original + "  - Protobuf (5.36.2)\n")
        with self.assertRaisesRegex(profile.PluginProfileError, "Unconsumed native dependencies returned"):
            self.check_build(False)
        manifest.write_text(original.replace("google-cast-sdk (4.8.4)", "google-cast-sdk (4.8.5)"))
        with self.assertRaisesRegex(profile.PluginProfileError, "Google Cast SDK changed"):
            self.check_build(False)
        manifest.write_text(original)
        binary = next((self.root / "ios/Pods/google-cast-sdk").rglob("GoogleCast"))
        binary.write_bytes(b"changed SDK")
        with self.assertRaisesRegex(profile.PluginProfileError, "Google Cast static SDK bytes changed"):
            self.check_build(False)

    def test_exported_bundle_rejects_second_protobuf_runtime_or_link(self):
        app = self.app()
        (app / "Pleazyng").write_bytes(macho("@rpath/Protobuf.framework/Protobuf"))
        with self.assertRaisesRegex(profile.PluginProfileError, "still links an excluded"):
            profile.verify_bundle(app, enabled=False)
        (app / "Pleazyng").write_bytes(macho())
        write_bundle(app / "Frameworks/Protobuf.framework", "Protobuf")
        with self.assertRaisesRegex(profile.PluginProfileError, "still embedded: Protobuf"):
            profile.verify_bundle(app, enabled=False)

    def test_bundle_gate_rejects_framework_directory_symlink_outside_app(self):
        app = self.app()
        frameworks = app / "Frameworks"
        shutil.rmtree(frameworks)
        outside = self.root / "outside-frameworks"
        outside.mkdir()
        for name in ("flutter_inappwebview_ios", "in_app_purchase_storekit", "Collections"):
            write_bundle(outside / f"{name}.framework", name)
        frameworks.symlink_to(outside, target_is_directory=True)
        with self.assertRaisesRegex(profile.PluginProfileError, "symlinked iOS Frameworks directory"):
            profile.verify_bundle(app, enabled=False)

    def test_bundle_gate_rejects_framework_metadata_symlink_outside_app(self):
        app = self.app()
        info = app / "Frameworks/flutter_inappwebview_ios.framework/Info.plist"
        info.unlink()
        outside = self.root / "outside-info.plist"
        outside.write_bytes(plistlib.dumps({"CFBundleExecutable": "flutter_inappwebview_ios"}))
        info.symlink_to(outside)
        with self.assertRaisesRegex(profile.PluginProfileError, "metadata escapes its bundle"):
            profile.verify_bundle(app, enabled=False)

    def app(self, enabled=False):
        app = self.root / "Pleazyng.app"
        write_bundle(app, "Pleazyng")
        names = ["flutter_inappwebview_ios", "in_app_purchase_storekit", "Collections"]
        if enabled:
            names += ["Sentry", "sentry_flutter"]
        for name in names:
            write_bundle(app / "Frameworks" / f"{name}.framework", name)
        return app

    def test_bundle_gate_preserves_ios_purchases_webview_and_enabled_sentry(self):
        app = self.app(True)
        self.assertTrue(profile.verify_bundle(app, enabled=True)["verified"])
        with self.assertRaisesRegex(profile.PluginProfileError, "still embedded: Sentry"):
            profile.verify_bundle(app, enabled=False)

    def test_old_sdk_copy_is_rejected_after_embedding(self):
        app = self.app()
        write_bundle(app / "Frameworks/OpenIAP.framework", "OpenIAP")
        with self.assertRaisesRegex(profile.PluginProfileError, "still embedded: OpenIAP"):
            profile.verify_bundle(app, enabled=False)

    def test_removed_framework_still_referenced_by_native_code_is_rejected(self):
        app = self.app()
        (app / "Pleazyng").write_bytes(macho("@rpath/OpenIAP.framework/OpenIAP", command=0x80000018))
        with self.assertRaisesRegex(profile.PluginProfileError, "still links an excluded"):
            profile.verify_bundle(app, enabled=False)

    def test_missing_enabled_sentry_or_storekit_is_rejected(self):
        app = self.app()
        with self.assertRaisesRegex(profile.PluginProfileError, "Required iOS frameworks are missing"):
            profile.verify_bundle(app, enabled=True)
        shutil.rmtree(app / "Frameworks/in_app_purchase_storekit.framework")
        with self.assertRaisesRegex(profile.PluginProfileError, "in_app_purchase_storekit"):
            profile.verify_bundle(app, enabled=False)

    def test_unknown_extra_mlkit_consumer_requires_review(self):
        with self.assertRaisesRegex(profile.PluginProfileError, "ML Kit consumers changed"):
            profile.validate_consumers(ROOT, {"google_mlkit_commons": Path("."), "google_mlkit_translation": Path("."), "google_mlkit_face_detection": Path(".")})

    def test_objc_registrar_phase_precedes_sources_and_bundle_gate_follows_embedding(self):
        project = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()
        target = project.split("97C146ED1CF9000F007C117D /* Runner */ = {", 1)[1].split("buildRules =", 1)[0]
        self.assertLess(target.index("Select reachable iOS plugins"), target.index("/* Sources */"))
        self.assertLess(target.index("[CP] Embed Pods Frameworks"), target.index("Verify scoped iOS plugins"))
        self.assertLess(target.index("Optimize iOS release bundle"), target.index("Verify scoped iOS plugins"))

    @unittest.skipUnless(shutil.which("ruby"), "Ruby is required for the CocoaPods hook")
    def test_ruby_plugin_hook_composes_without_changing_other_platforms(self):
        # Isolate the call to the Python preparer; feed the hook a real profile
        # JSON as CocoaPods sees it, then verify composition and path selection.
        metadata = self.root / "build/ios-native-plugins/profile.json"
        metadata.parent.mkdir(parents=True)
        metadata.write_text(json.dumps({"excluded_plugins": list(profile.PLUGIN_CLASSES), "prepared_plugins": {"google_mlkit_commons": "/prepared/commons"}}))
        script = f'''require {str(ROOT / "scripts/apple/ios_native_plugins.rb")!r}
def system(*args); true; end
def flutter_get_plugins_list(dependencies, platform)
  %w[flutter_inapp_purchase webview_flutter_wkwebview sentry_flutter google_mlkit_commons in_app_purchase_storekit flutter_inappwebview_ios sherpa_onnx_ios].map {{ |name| {{'name' => name, 'path' => '/original/' + name}} }}
end
pleazyng_select_ios_plugins({str(self.root / "ios")!r})
ios = flutter_get_plugins_list({{}}, 'ios')
raise 'excluded plugin remained' if ios.any? {{ |p| %w[flutter_inapp_purchase webview_flutter_wkwebview sentry_flutter].include?(p['name']) }}
raise 'prepared plugin was not used' unless ios.find {{ |p| p['name'] == 'google_mlkit_commons' }}['path'] == '/prepared/commons'
raise 'unrelated plugin removed' unless ios.map {{ |p| p['name'] }} == %w[google_mlkit_commons in_app_purchase_storekit flutter_inappwebview_ios sherpa_onnx_ios]
raise 'macOS changed' unless flutter_get_plugins_list({{}}, 'macos').length == 7
'''
        result = subprocess.run(["ruby", "-e", script], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
