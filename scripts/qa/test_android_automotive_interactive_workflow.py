from pathlib import Path
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET
from unittest.mock import patch

from test_automotive_emulator import PNG_SIGNATURE, capture, hierarchy_nodes, png_payload


ROOT = Path(__file__).resolve().parents[2]


class AndroidAutomotiveInteractiveWorkflowTests(unittest.TestCase):
    def test_universal_lane_falls_back_to_the_automotive_variant_artifact(self) -> None:
        workflow = (ROOT / ".github/workflows/android-automotive-interactive-qa.yml").read_text()

        self.assertIn('"universal": (("Android release (developer)", "android-apk"),', workflow)
        self.assertIn('("Android release (automotive)", "android-variant-automotive")', workflow)
        self.assertIn('print(f"artifact_name={artifact_name}")', workflow)
        self.assertIn("id: verify-artifact", workflow)
        self.assertIn("name: ${{ steps.verify-artifact.outputs.artifact_name }}", workflow)

    def test_media_source_selection_uses_clickable_app_tile_ancestor(self) -> None:
        hierarchy = ET.fromstring('''
            <hierarchy>
              <node class="android.widget.GridView">
                <node resource-id="com.android.car.carlauncher:id/app_item"
                      class="android.widget.LinearLayout" clickable="true"
                      bounds="[54,213][297,369]">
                  <node resource-id="com.android.car.carlauncher:id/app_icon"
                        class="android.widget.ImageView" clickable="true"
                        bounds="[144,239][207,302]" />
                  <node resource-id="com.android.car.carlauncher:id/app_name"
                        class="android.widget.TextView" text="Pleazyng Music"
                        clickable="false" bounds="[102,314][248,343]" />
                </node>
              </node>
            </hierarchy>
        ''')

        entries = [
            node for node in hierarchy_nodes(hierarchy)
            if "pleazyng" in (node["text"] + " " + node["content_desc"]).lower()
        ]
        target = next(node for node in entries if node["clickable"] == "true")
        self.assertEqual(target["resource_id"], "com.android.car.carlauncher:id/app_item")
        self.assertEqual(target["bounds"], "[54,213][297,369]")

    def test_screenshot_capture_strips_adb_warning_before_png(self) -> None:
        png = PNG_SIGNATURE + b"\x00\x00\x00\rIHDR" + (b"\x00" * 17)
        self.assertEqual(png_payload(b"[Warning] Multiple displays\n" + png), png)
        self.assertEqual(png_payload(png), png)
        with self.assertRaisesRegex(ValueError, "does not contain a PNG"):
            png_payload(b"adb screencap failed")
        with self.assertRaisesRegex(ValueError, "invalid PNG header"):
            png_payload(PNG_SIGNATURE + b"bad header" + (b"\x00" * 30))

    def test_capture_uses_the_standard_fresh_uiautomator_dump_path(self) -> None:
        png = PNG_SIGNATURE + b"\x00\x00\x00\rIHDR" + (b"\x00" * 17)

        def fake_adb(_serial: str, *arguments: str, **_kwargs: object) -> str:
            if arguments[:3] == ("shell", "rm", "-f"):
                self.assertEqual(arguments[3], "/sdcard/window.xml")
                return ""
            if arguments[:3] == ("shell", "uiautomator", "dump"):
                self.assertEqual(arguments[3], "/sdcard/window.xml")
                return "UI hierarchy dumped to: /sdcard/window.xml"
            if arguments[0] == "pull":
                self.assertEqual(arguments[1], "/sdcard/window.xml")
                Path(arguments[2]).write_text(
                    '<hierarchy><node text="Pleazyng Music" clickable="true" '
                    'bounds="[1,2][30,40]" /></hierarchy>',
                    encoding="utf-8",
                )
                return "1 file pulled"
            self.fail(f"Unexpected adb command: {arguments!r}")
            return ""

        with tempfile.TemporaryDirectory() as temporary:
            with patch("test_automotive_emulator.adb", side_effect=fake_adb) as adb_mock, patch(
                "test_automotive_emulator.subprocess.run",
                return_value=subprocess.CompletedProcess(["adb"], 0, stdout=png, stderr=b""),
            ):
                screenshot, nodes = capture("emulator-5554", Path(temporary), "selector")

            self.assertTrue(screenshot.is_file())
            self.assertTrue(any(node["text"] == "Pleazyng Music" for node in nodes))
            adb_mock.assert_any_call(
                "emulator-5554", "shell", "rm", "-f", "/sdcard/window.xml", timeout=15
            )
            adb_mock.assert_any_call(
                "emulator-5554", "shell", "uiautomator", "dump", "/sdcard/window.xml", timeout=45
            )

    def test_all_target_dispatches_two_independent_automotive_package_lanes(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-automotive-interactive-qa.yml").read_text()

        self.assertIn("- automotive", dispatcher)
        self.assertIn("inputs.target == 'all' || inputs.target == 'automotive'", dispatcher)
        self.assertIn("- automotive-amazon", dispatcher)
        self.assertIn("inputs.target == 'automotive-amazon' && 'amazon'", dispatcher)
        self.assertIn("uses: ./.github/workflows/android-automotive-interactive-qa.yml", dispatcher)
        self.assertIn("source_sha: ${{ inputs.build_source && needs.source.outputs.source_sha || '' }}", dispatcher)
        self.assertIn("fail-fast: false", workflow)
        self.assertIn("source_sha:", workflow)
        self.assertIn("ref: ${{ inputs.source_sha || github.sha }}", workflow)
        self.assertIn("Check out the Automotive QA helper from the workflow revision", workflow)
        self.assertIn("ref: ${{ github.sha }}", workflow)
        self.assertIn("path: .automotive-workflow-tools", workflow)
        self.assertIn("/scripts/qa/test_automotive_emulator.py", workflow)
        self.assertIn("/.maestro/automotive/01_parked_setup.yaml", workflow)
        self.assertEqual(
            workflow.count("python3 .automotive-workflow-tools/scripts/qa/test_automotive_emulator.py"),
            2,
        )
        self.assertEqual(
            workflow.count(".automotive-workflow-tools/.maestro/automotive/01_parked_setup.yaml"),
            2,
        )
        self.assertIn("Build the same-source Automotive interaction APK", workflow)
        self.assertIn("Set up the private-network Go toolchain for native assets", workflow)
        self.assertIn("uses: actions/setup-go@d8cbb8045d7f43706b9177cceb36c1f91a6644d5", workflow)
        self.assertIn("go-version-file: native/private_network/go.mod", workflow)
        self.assertLess(
            workflow.index("Set up the private-network Go toolchain for native assets"),
            workflow.index("Build the same-source Automotive interaction APK"),
        )
        self.assertIn("target_platform=android-x64", workflow)
        self.assertIn('scripts/build_automotive_music.sh --debug --target-platform="$target_platform"', workflow)
        self.assertIn("target_platform=android-arm64", workflow)
        self.assertIn("--dart-define=PLEZY_MAESTRO_E2E=true", workflow)
        self.assertIn("SOURCE_SHA: ${{ inputs.source_sha }}", workflow)
        self.assertIn('if [[ -z "$SOURCE_SHA" ]]; then', workflow)
        self.assertIn("trap 'kill \"$emulator_pid\" 2>/dev/null || true' EXIT", workflow)
        self.assertIn("run_with_timeout.py 120 adb -s emulator-5554 uninstall", workflow)
        self.assertIn("Exercise same-source Automotive service and parked setup", workflow)
        self.assertIn("automotive-source-qualification/", workflow)
        self.assertIn("maestro-automotive-source/", workflow)
        self.assertIn('"variant":"universal"', workflow)
        self.assertIn('"artifact":"android-apk"', workflow)
        self.assertIn('"variant":"amazon"', workflow)
        self.assertIn('"artifact":"android-variant-automotive"', workflow)
        self.assertIn("inputs.variant == 'amazon'", workflow)
        self.assertIn('"runner":"ubuntu-24.04"', workflow)
        self.assertIn('"runner":"macos-26"', workflow)
        self.assertIn('test "$(uname -m)" = arm64', workflow)
        self.assertIn("ANDROID_I_WANT_MY_TCG=yes", workflow)
        self.assertIn('cmdline_tools="$ANDROID_HOME/cmdline-tools/22.0/bin"', workflow)
        self.assertIn('sdkmanager --install emulator platform-tools "$system_image"', workflow)
        self.assertIn('"$cmdline_tools/avdmanager" create avd', workflow)
        self.assertIn("python3 scripts/ci/create_automotive_avd.py", workflow)
        self.assertIn('emulator="$ANDROID_HOME/emulator/emulator"', workflow)
        self.assertIn('emulator_args+=(-accel off -feature -HVF)', workflow)
        self.assertIn("-gpu swiftshader_indirect", workflow)
        self.assertIn("-feature -HVF", workflow)
        self.assertIn("boot_timeout=900", workflow)
        self.assertNotIn("boot_timeout=2700", workflow)
        self.assertIn("boot_deadline=$((SECONDS + boot_timeout))", workflow)
        self.assertNotIn("capture_android_emulator_diagnostics.py", workflow)
        self.assertIn('automotive-crash-log.txt', workflow)
        self.assertIn('automotive-failure.xml', workflow)
        self.assertIn("system-images;android-36.1;android-automotive;arm64-v8a", workflow)

    def test_automotive_checks_service_before_parked_activity(self) -> None:
        workflow = (ROOT / ".github/workflows/android-automotive-interactive-qa.yml").read_text()
        helper = (ROOT / "scripts/qa/test_automotive_emulator.py").read_text()
        flow = (ROOT / ".maestro/automotive/01_parked_setup.yaml").read_text()

        self.assertIn("test_automotive_emulator.py", workflow)
        self.assertIn("query-services", helper)
        self.assertIn('"service_before_activity"', helper)
        self.assertIn('"android.intent.category.APP_MUSIC"', helper)
        self.assertIn('"media_host_app_music_launch"', helper)
        self.assertNotIn('"shell", "monkey", "-p", MEDIA_HOST', helper)
        self.assertIn('com.android.car.carlauncher.ACTION_APP_GRID', helper)
        self.assertIn('"MEDIA_ONLY"', helper)
        self.assertIn('"media_source_selector_launch"', helper)
        self.assertIn("APPLICATION_PREFERENCES", helper)
        self.assertIn('"-n", preference_component', helper)
        self.assertIn('"parked_setup_component"', helper)
        self.assertNotIn('f"{PACKAGE}/.PlezyActivity"', helper)
        self.assertNotIn("launchApp", flow)
        self.assertIn("Connect to Jellyfin", flow)
        self.assertIn("Add Jellyfin server", flow)


if __name__ == "__main__":
    unittest.main()
