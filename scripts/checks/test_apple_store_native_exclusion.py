#!/usr/bin/env python3
"""Verify native game streaming is excluded by the Apple Store profile."""

from pathlib import Path
import importlib.util
import os
import sys
import tempfile
import shutil
import unittest
from unittest import mock
import plistlib
import subprocess


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from apple_store_compile_profile import apply_profile
from apple_store_assets import EXCLUDED_STORE_LICENSES, restrict_store_asset_manifest, restore_asset_manifest
import build_macos_app_store_candidate
from build_macos_app_store_candidate import inspect_app


def _load_steam_builder():
    path = ROOT / "scripts/games/build_steam_apple.py"
    spec = importlib.util.spec_from_file_location("build_steam_apple", path)
    module = importlib.util.module_from_spec(spec)
    assert spec and spec.loader
    spec.loader.exec_module(module)
    return module


class AppleStoreNativeExclusionTests(unittest.TestCase):
    def test_store_profile_is_opt_in_and_unsigned_apple_jobs_keep_full_features(self):
        profile = (ROOT / "lib/utils/apple_store_profile.dart").read_text(encoding="utf-8")
        self.assertIn("bool.fromEnvironment('APPLE_STORE_RESTRICTED', defaultValue: false)", profile)

        workflow = (ROOT / ".github/workflows/build.yml").read_text(encoding="utf-8")
        self.assertNotIn("APPLE_STORE_RESTRICTED", workflow[:workflow.index("jobs:")])

        def step(name):
            start = workflow.index(f"      - name: {name}")
            end = workflow.find("\n      - name:", start + 1)
            return workflow[start:] if end == -1 else workflow[start:end]

        for name in ("Build iOS (no codesign)", "Build tvOS app", "Build macOS"):
            with self.subTest(name=name):
                self.assertNotIn("APPLE_STORE_RESTRICTED", step(name))

        ios_store = step("Build signed iOS App Store IPA")
        tvos_store = step("Build signed tvOS App Store IPA")
        self.assertIn("export APPLE_STORE_RESTRICTED=1", ios_store)
        self.assertIn("--dart-define=APPLE_STORE_RESTRICTED=true", ios_store)
        self.assertIn("APPLE_STORE_RESTRICTED: '1'", tvos_store)

    def test_store_profile_does_not_offer_a_public_iptv_playlist_preset(self):
        source = (ROOT / "lib/screens/iptv/add_iptv_source_screen.dart").read_text(encoding="utf-8")
        start = source.index("if (!appleStoreRestricted &&\n                        _sourceId == null")
        end = source.index("if (_kind == IptvInputKind.m3uFile)", start)
        preset = source[start:end]
        self.assertIn("_kind == IptvInputKind.m3u", preset)
        self.assertIn("https://iptv-org.github.io/iptv/countries/us.m3u", preset)

    def test_store_profile_blocks_stremio_rebinding_and_iptv_recording_recovery(self):
        catalog = (ROOT / "lib/providers/catalog_sources_provider.dart").read_text(encoding="utf-8")
        self.assertIn("if (!appleStoreRestricted) {\n      final stremioSignature = jsonEncode([", catalog)
        self.assertIn("if (streaming?.isReady == true)", catalog)
        self.assertIn("if (!appleStoreRestricted && _stremioSource != null)", catalog)

        remote = (ROOT / "lib/services/remote_streams/remote_streaming_provider.dart").read_text(encoding="utf-8")
        self.assertIn("(String, int) _requireProfile() {\n    if (appleStoreRestricted)", remote)
        self.assertIn("if (appleStoreRestricted) return;\n    _profileId = profile;", remote)

        models = (ROOT / "lib/services/remote_streams/remote_stream_models.dart").read_text(encoding="utf-8")
        self.assertIn("appleStoreRestricted ? const [] : const [realDebrid, allDebrid, premiumize, torbox]", models)

        companion = (ROOT / "lib/providers/companion_remote_provider.dart").read_text(encoding="utf-8")
        self.assertIn("dynamic _cloudSettings;", companion)
        self.assertIn("Future<dynamic> requestCloudSetting", companion)
        self.assertIn("if (!appleStoreRestricted) {\n      _cloudSettings = SteamCloudSettingsExchange(", companion)

        repository = (ROOT / "lib/iptv/iptv_source_repository.dart").read_text(encoding="utf-8")
        for marker in (
            "if (appleStoreRestricted) throw const IptvImportException('recording_disabled');",
            "if (appleStoreRestricted) return const [];",
            "Future<void> recoverLocalRecordingSchedules() async {\n    if (appleStoreRestricted) return;",
        ):
            self.assertIn(marker, repository)
        self.assertIn("Future<void> beginLocalRecording(IptvLocalRecording recording) async {\n    if (appleStoreRestricted)", repository)

        recorder = (ROOT / "lib/iptv/iptv_scheduled_stream_recorder.dart").read_text(encoding="utf-8")
        archive = (ROOT / "lib/iptv/iptv_hls_archive.dart").read_text(encoding="utf-8")
        self.assertIn("Future<String> record() async {\n    if (appleStoreRestricted)", recorder)
        self.assertIn("Future<void> record() async {\n    if (appleStoreRestricted)", archive)

        series = (ROOT / "lib/iptv/iptv_series_rules.dart").read_text(encoding="utf-8")
        self.assertIn("if (appleStoreRestricted) return;\n    final rules = await list(profile, sourceId: source);", series)
        self.assertIn("Future<List<IptvSeriesRule>> list(String profileId, {String? sourceId}) async {\n    if (appleStoreRestricted) return const [];", series)

        lease_renewal = (ROOT / "lib/sources/content_access/lease_renewal.dart").read_text(encoding="utf-8")
        self.assertIn("if (appleStoreRestricted) {\n    throw const SourceException(SourceFailure.unsupported);\n  }", lease_renewal)

        oauth = (ROOT / "lib/services/trackers/oauth_proxy_client.dart").read_text(encoding="utf-8")
        self.assertIn("if (appleStoreRestricted && service == 'steam')", oauth)
        self.assertIn("if (appleStoreRestricted) throw const OAuthProxyException('Unsupported OAuth service');", oauth)
        self.assertIn("if (appleStoreRestricted) {\n        final accessToken = body['accessToken'];", oauth)

        licenses = (ROOT / "lib/screens/settings/licenses_screen.dart").read_text(encoding="utf-8")
        self.assertIn("if (!appleStoreRestricted) {\n      final moonlightNotice", licenses)

        brands = (ROOT / "lib/widgets/connector_brand_mark.dart").read_text(encoding="utf-8")
        self.assertIn("if (!appleStoreRestricted) 'stremio': 'stremio'", brands)
        self.assertIn("if (!appleStoreRestricted) 'premiumize': 'dashboard_premiumize.svg'", brands)

    def test_profile_adds_native_and_swift_guards_to_each_runner_configuration(self):
        project = {
            "rootObject": "PROJECT",
            "objects": {
                "PROJECT": {"targets": ["RUNNER", "PODS"]},
                "RUNNER": {"isa": "PBXNativeTarget", "name": "Runner", "buildConfigurationList": "RUNNER_CONFIGS"},
                "PODS": {"isa": "PBXNativeTarget", "name": "Pods-Runner", "buildConfigurationList": "PODS_CONFIGS"},
                "RUNNER_CONFIGS": {"buildConfigurations": ["DEBUG", "RELEASE"]},
                "PODS_CONFIGS": {"buildConfigurations": ["PODS_RELEASE"]},
                "DEBUG": {"buildSettings": {"SWIFT_ACTIVE_COMPILATION_CONDITIONS": ["$(inherited)", "DEBUG"]}},
                "RELEASE": {"buildSettings": {}},
                "PODS_RELEASE": {"buildSettings": {}},
            },
        }
        apply_profile(project)
        apply_profile(project)
        for identifier in ("DEBUG", "RELEASE"):
            settings = project["objects"][identifier]["buildSettings"]
            self.assertIn("APPLE_STORE_RESTRICTED=1", settings["GCC_PREPROCESSOR_DEFINITIONS"])
            self.assertIn("APPLE_STORE_RESTRICTED", settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"])
        self.assertEqual(project["objects"]["PODS_RELEASE"]["buildSettings"], {})

    def test_store_mode_builds_only_a_tiny_stub_archive(self):
        module = _load_steam_builder()
        calls = []

        def fake_run(*args):
            calls.append(args)
            for option in ("-o", "-output"):
                if option in args:
                    Path(args[args.index(option) + 1]).write_bytes(b"stub")

        with tempfile.TemporaryDirectory(prefix="apple-store-steam-profile-") as temporary:
            env = {
                "PLATFORM_NAME": "iphoneos",
                "IPHONEOS_DEPLOYMENT_TARGET": "15.5",
                "ARCHS": "arm64",
                "DERIVED_FILE_DIR": temporary,
                "APPLE_STORE_RESTRICTED": "1",
            }
            with mock.patch.dict(os.environ, env, clear=True), \
                 mock.patch.object(module.subprocess, "check_output", return_value="/mock/iphoneos.sdk"), \
                 mock.patch.object(module, "run", side_effect=fake_run):
                module.build()
            archive = Path(temporary) / "plezy-steam/libplezy_steam.a"
            self.assertTrue(archive.is_file())
            self.assertTrue(any("libtool" in call for call in calls))
            self.assertTrue(any("lipo" in call and "-create" in call for call in calls))
            self.assertFalse(any("prepare_steam.py" in arg for call in calls for arg in call))
            self.assertFalse(any("cmake" in arg for call in calls for arg in call))

    def test_store_asset_profile_removes_only_excluded_feature_notices(self):
        pubspec = (ROOT / "pubspec.yaml").read_bytes()
        with tempfile.TemporaryDirectory(prefix="apple-store-assets-") as temporary:
            path = Path(temporary) / "pubspec.yaml"
            path.write_bytes(pubspec)
            shutil.copytree(ROOT / "assets/provider_marks", Path(temporary) / "assets/provider_marks")
            original = restrict_store_asset_manifest(path)
            filtered = path.read_bytes()
            self.assertEqual(original, pubspec)
            for filename in EXCLUDED_STORE_LICENSES:
                self.assertNotIn(f"assets/licenses/{filename}".encode(), filtered)
                self.assertIn(f"assets/licenses/{filename}".encode(), original)
            self.assertIn(b"assets/licenses/MilkRust_Native.txt", filtered)

        for script in (
            "scripts/build_apple_store_archive.py",
            "scripts/build_macos_app_store_candidate.py",
            "scripts/build_macos_app_store_signed.py",
        ):
            source = (ROOT / script).read_text(encoding="utf-8")
            self.assertIn("restrict_store_asset_manifest", source, script)
        candidate = (ROOT / "scripts/build_macos_app_store_candidate.py").read_text(encoding="utf-8")
        self.assertIn("original_pubspec", candidate)
        self.assertIn("restore_asset_manifest(pubspec_path, original_pubspec)", candidate)
        apple_archive = (ROOT / "scripts/build_apple_store_archive.py").read_text(encoding="utf-8")
        self.assertIn("original_pubspec", apple_archive)
        self.assertIn("restore_asset_manifest(pubspec_path, original_pubspec)", apple_archive)
        signed = (ROOT / "scripts/build_macos_app_store_signed.py").read_text(encoding="utf-8")
        self.assertIn("source_dir / \"pubspec.yaml\"", signed)
        self.assertIn(
            "if path == source_dir / \"pubspec.yaml\":\n                restore_asset_manifest(path, original)", signed,
        )
        main = (ROOT / "lib/main.dart").read_text(encoding="utf-8")
        self.assertIn("if (!appleStoreRestricted)", main)
        self.assertIn("assets/licenses/Libtorrent.txt", main)

    def test_native_sources_and_store_capture_builds_use_the_restriction(self):
        app_delegate = (ROOT / "ios/Runner/AppDelegate.swift").read_text(encoding="utf-8")
        self.assertIn(
            "#if !APPLE_STORE_RESTRICTED\n      RommAppleBroker.install()\n    #endif",
            app_delegate,
        )
        for filename in (
            "native/games/apple/PlezySteamPlugin.mm",
            "native/games/apple/PlezyMoonlightPlugin.mm",
            "native/games/apple/SteamAppleSink.mm",
            "native/games/apple/SteamMetalPyrowave.mm",
        ):
            source = (ROOT / filename).read_text(encoding="utf-8")
            self.assertIn("#if !defined(APPLE_STORE_RESTRICTED)", source, filename)
            self.assertTrue(source.rstrip().endswith("#endif  // !APPLE_STORE_RESTRICTED"), filename)
        for platform in ("ios", "macos", "tvos"):
            source = (ROOT / f"{platform}/Runner/Runner-Bridging-Header.h").read_text(encoding="utf-8")
            self.assertIn("#if !defined(APPLE_STORE_RESTRICTED)", source)
            info = plistlib.loads((ROOT / f"{platform}/Runner/Info.plist").read_bytes())
            self.assertNotIn("steam", info.get("NSMicrophoneUsageDescription", "").casefold())
        for script in (
            "scripts/build_apple_store_archive.py",
            "scripts/build_macos_app_store_candidate.py",
            "scripts/build_macos_app_store_signed.py",
        ):
            self.assertIn("apply_profile", (ROOT / script).read_text(encoding="utf-8"), script)
        screenshots = (ROOT / ".github/workflows/apple-store-screenshots.yml").read_text(encoding="utf-8")
        self.assertIn("python3 scripts/apple_store_compile_profile.py ios", screenshots)
        self.assertIn("python3 scripts/apple_store_compile_profile.py tvos", screenshots)
        self.assertNotIn("python3 scripts/games/prepare_steam.py", screenshots)

    def test_macos_store_profile_skips_romm_worker_and_cores(self):
        installer = (ROOT / "scripts/games/install_macos_worker.sh").read_text(encoding="utf-8")
        self.assertIn('if [[ "${APPLE_STORE_RESTRICTED:-0}" == 1 ]]; then', installer)
        self.assertIn('rm -f "$destination"', installer)
        self.assertIn("Skipping RomM worker and cores", installer)
        self.assertLess(installer.index("APPLE_STORE_RESTRICTED"), installer.index('[[ -f "$source"'))

    def test_store_cocoapods_filter_excludes_only_the_torrent_ffi_pod(self):
        root = ROOT
        helper = root / "scripts/apple_store_flutter_pods.rb"
        for platform in ("ios", "macos"):
            podfile = (root / platform / "Podfile").read_text(encoding="utf-8")
            self.assertIn("apple_store_flutter_pods.rb", podfile)
            self.assertIn("pleazyng_exclude_store_torrent_plugin", podfile)
        script = f'''\
def flutter_get_plugins_list(_dependencies, platform)
  {{ "ios" => [{{"name" => "plezy_torrent"}}, {{"name" => "other"}}],
     "macos" => [{{"name" => "plezy_torrent"}}, {{"name" => "other"}}],
     "android" => [{{"name" => "plezy_torrent"}}] }}.fetch(platform)
end
require {str(helper)!r}
ENV["APPLE_STORE_RESTRICTED"] = "1"
pleazyng_exclude_store_torrent_plugin
raise "iOS torrent pod retained" if flutter_get_plugins_list({{}}, "ios").any? {{ |p| p["name"] == "plezy_torrent" }}
raise "macOS torrent pod retained" if flutter_get_plugins_list({{}}, "macos").any? {{ |p| p["name"] == "plezy_torrent" }}
raise "unrelated plugin removed" unless flutter_get_plugins_list({{}}, "ios").map {{ |p| p["name"] }} == ["other"]
raise "non-Apple plugin list changed" unless flutter_get_plugins_list({{}}, "android").map {{ |p| p["name"] }} == ["plezy_torrent"]
'''
        subprocess.run(["ruby", "-e", script], check=True, capture_output=True, text=True)

    def test_developer_cocoapods_install_keeps_the_full_torrent_plugin(self):
        helper = ROOT / "scripts/apple_store_flutter_pods.rb"
        script = f'''\
def flutter_get_plugins_list(_dependencies, platform)
  [{{"name" => "plezy_torrent"}}, {{"name" => "other"}}]
end
require {str(helper)!r}
ENV.delete("APPLE_STORE_RESTRICTED")
pleazyng_exclude_store_torrent_plugin
raise "developer plugin list changed" unless flutter_get_plugins_list({{}}, "ios").map {{ |p| p["name"] }} == ["plezy_torrent", "other"]
'''
        subprocess.run(["ruby", "-e", script], check=True, capture_output=True, text=True)

    def test_macos_store_candidate_rejects_native_game_streaming_code(self):
        with tempfile.TemporaryDirectory(prefix="mac-store-native-payload-") as temporary:
            app = Path(temporary) / "Pleazyng.app"
            executable = app / "Contents/MacOS/Pleazyng"
            executable.parent.mkdir(parents=True)
            executable.write_bytes(b"PlezyMoonlightPlugin")
            (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier": "org.snapetech.pleazyng",
                "CFBundlePackageType": "APPL",
                "CFBundleShortVersionString": "3.0.53",
                "CFBundleVersion": "212",
                "CFBundleExecutable": "Pleazyng",
            }))
            with self.assertRaisesRegex(ValueError, "Steam/Moonlight game"):
                inspect_app(app)

    def test_macos_store_candidate_rejects_excluded_feature_license_assets(self):
        with tempfile.TemporaryDirectory(prefix="mac-store-feature-notice-") as temporary:
            app = Path(temporary) / "Pleazyng.app"
            executable = app / "Contents/MacOS/Pleazyng"
            executable.parent.mkdir(parents=True)
            executable.write_bytes(b"macos app executable fixture")
            flutter_aot = app / "Contents/Frameworks/App.framework/Versions/A/App"
            flutter_aot.parent.mkdir(parents=True)
            flutter_aot.write_bytes(b"flutter aot fixture")
            (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier": "org.snapetech.pleazyng",
                "CFBundlePackageType": "APPL",
                "CFBundleShortVersionString": "3.0.54",
                "CFBundleVersion": "213",
                "CFBundleExecutable": "Pleazyng",
            }))
            licenses = app / "Contents/Frameworks/App.framework/Versions/A/Resources/flutter_assets/assets/licenses"
            licenses.mkdir(parents=True)
            (licenses / "Libtorrent.txt").write_text("license", encoding="utf-8")
            with mock.patch.object(build_macos_app_store_candidate, "run", return_value="arm64 x86_64"):
                with self.assertRaisesRegex(ValueError, "licenses for excluded torrent or game features"):
                    inspect_app(app)

    def test_macos_store_candidate_audits_flutter_aot_for_excluded_features(self):
        with tempfile.TemporaryDirectory(prefix="mac-store-feature-aot-") as temporary:
            app = Path(temporary) / "Pleazyng.app"
            executable = app / "Contents/MacOS/Pleazyng"
            executable.parent.mkdir(parents=True)
            executable.write_bytes(b"macos app executable fixture")
            flutter_aot = app / "Contents/Frameworks/App.framework/Versions/A/App"
            flutter_aot.parent.mkdir(parents=True)
            flutter_aot.write_bytes(b"StremioAddonClient")
            (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier": "org.snapetech.pleazyng",
                "CFBundlePackageType": "APPL",
                "CFBundleShortVersionString": "3.0.54",
                "CFBundleVersion": "213",
                "CFBundleExecutable": "Pleazyng",
            }))
            with mock.patch.object(build_macos_app_store_candidate, "run", return_value="arm64 x86_64"):
                with self.assertRaisesRegex(ValueError, "feature excluded"):
                    inspect_app(app)


if __name__ == "__main__":
    unittest.main()
