from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class AndroidTabletInteractiveWorkflowTests(unittest.TestCase):
    def test_interactive_lanes_fall_back_to_the_successful_developer_apk(self) -> None:
        workflow_paths = (
            ".github/workflows/foldable-android.yml",
            ".github/workflows/android-universal-tablet-interactive-qa.yml",
            ".github/workflows/android-legacy-interactive-qa.yml",
        )

        for relative_path in workflow_paths:
            workflow = (ROOT / relative_path).read_text()
            with self.subTest(workflow=relative_path):
                self.assertIn('("android-apk", "android-variant-developer")', workflow)
                self.assertIn("print(f\"artifact_name={artifact_name}\")", workflow)
                self.assertIn("id: verify-artifact", workflow)
                self.assertIn(
                    "name: ${{ steps.verify-artifact.outputs.artifact_name }}",
                    workflow,
                )

    def test_android_release_lanes_validate_target_builds_and_artifacts(self) -> None:
        workflow_paths = (
            ".github/workflows/foldable-android.yml",
            ".github/workflows/android-universal-tablet-interactive-qa.yml",
            ".github/workflows/android-tablet-interactive-qa.yml",
            ".github/workflows/android-legacy-interactive-qa.yml",
            ".github/workflows/android-automotive-interactive-qa.yml",
            ".github/workflows/android-firetv-interactive-qa.yml",
        )

        for relative_path in workflow_paths:
            workflow = (ROOT / relative_path).read_text()
            with self.subTest(workflow=relative_path):
                self.assertIn('run.get("status") != "completed"', workflow)
                self.assertIn(
                    'job.get("status") == "completed" and job.get("conclusion") == "success"',
                    workflow,
                )
                self.assertIn('artifact.get("size_in_bytes", 0) > 0', workflow)
                self.assertNotIn(
                    "Release-only qualification requires a successful canonical Pleazyng build run.",
                    workflow,
                )

    def test_dispatcher_selects_the_release_tablet_lane(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-tablet-interactive-qa.yml").read_text()

        self.assertIn("- tablet", dispatcher)
        self.assertIn("inputs.target == 'all' || inputs.target == 'tablet'", dispatcher)
        self.assertIn("uses: ./.github/workflows/android-tablet-interactive-qa.yml", dispatcher)
        self.assertIn("runs-on: macos-26", workflow)
        self.assertIn('test "$(uname -m)" = arm64', workflow)
        self.assertIn("ANDROID_I_WANT_MY_TCG=yes", workflow)
        self.assertIn("emulators;latest", workflow)
        self.assertIn("QEMU emulator version 11", workflow)
        self.assertIn("emulators/latest/bin/qemu-system-aarch64", workflow)
        self.assertIn('cmdline_tools="$preview_sdk/cmdline-tools/22.0/bin"', workflow)
        self.assertIn(
            'cp -R "$stable_sdk/cmdline-tools/22.0" "$preview_sdk/cmdline-tools/22.0"',
            workflow,
        )
        self.assertIn('ln -s 22.0 "$preview_sdk/cmdline-tools/latest"', workflow)
        self.assertIn('"$cmdline_tools/sdkmanager"', workflow)
        self.assertIn('"$cmdline_tools/avdmanager" create avd', workflow)
        self.assertIn('--list_installed', workflow)
        self.assertIn('grep -F "$system_image" "$RUNNER_TEMP/tablet-sdk-packages.txt"', workflow)
        self.assertIn("-accel off", workflow)
        self.assertIn("-gpu lavapipe", workflow)
        self.assertNotIn("-feature -HVF", workflow)
        self.assertIn("boot_timeout=900", workflow)
        self.assertIn("boot_deadline=$((SECONDS + boot_timeout))", workflow)
        self.assertNotIn("capture_android_emulator_diagnostics.py", workflow)
        self.assertIn('tablet-crash-log.txt', workflow)
        self.assertIn('tablet-failure.xml', workflow)
        self.assertIn("source_sha: ${{ inputs.build_source && needs.source.outputs.source_sha || '' }}", dispatcher)
        self.assertIn("Build the same-source tablet interaction APK", workflow)
        self.assertIn("Set up the private-network Go toolchain for native assets", workflow)
        self.assertIn("uses: actions/setup-go@d8cbb8045d7f43706b9177cceb36c1f91a6644d5", workflow)
        self.assertIn("go-version-file: native/private_network/go.mod", workflow)
        self.assertLess(
            workflow.index("Set up the private-network Go toolchain for native assets"),
            workflow.index("Build the same-source tablet interaction APK"),
        )
        self.assertIn("PLEZY_MAESTRO_E2E=true", workflow)
        self.assertIn("--target-platform=android-arm64", workflow)
        self.assertIn("pleazyng-maestro-tablet.apk", workflow)
        self.assertIn("MAESTRO_SKIP_BUILD: \"true\"", workflow)
        self.assertIn("MAESTRO_SKIP_JELLYFIN_BUILD: \"true\"", workflow)
        self.assertIn("Build the fixture-backed Jellyfin service", workflow)
        self.assertIn("run_maestro_ci.py android-15 --fail-fast", workflow)
        self.assertIn("profile-regressions --disposable-emulator --fail-fast", workflow)
        self.assertIn("build/maestro*/**", workflow)
        self.assertIn("android-variant-tablet", workflow)
        self.assertIn("pleazyng-amazon-tablet.apk", workflow)
        self.assertIn("--profile tablet", workflow)
        self.assertIn("system-images;android-37.0;default;arm64-v8a", workflow)
        self.assertIn("pleazyng-fire-tablet-api37", workflow)
        self.assertIn("--device pixel_tablet", workflow)
        self.assertIn(".maestro/flows/01_auth.yaml", workflow)
        self.assertIn("fire-tablet-interaction-evidence-${{ github.run_id }}", workflow)

    def test_all_target_also_includes_ios(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        self.assertIn("inputs.target == 'all' || inputs.target == 'ios'", dispatcher)

    def test_universal_tablet_lane_uses_hosted_x86_64_and_full_interaction_groups(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-universal-tablet-interactive-qa.yml").read_text()

        self.assertIn("- tablet-universal", dispatcher)
        self.assertIn("inputs.target == 'all' || inputs.target == 'tablet-universal'", dispatcher)
        self.assertIn("uses: ./.github/workflows/android-universal-tablet-interactive-qa.yml", dispatcher)
        self.assertIn("source_sha: ${{ inputs.build_source && needs.source.outputs.source_sha || '' }}", dispatcher)
        self.assertIn("runs-on: ubuntu-latest", workflow)
        self.assertIn("sudo setfacl -m", workflow)
        self.assertIn("system-images;android-36;google_apis;x86_64", workflow)
        self.assertIn("device_type=pixel_tablet", workflow)
        self.assertIn("device_class: tablet", dispatcher)
        self.assertIn("pleazyng-android-x86_64.tar.gz", workflow)
        self.assertIn("pleazyng-maestro.apk", workflow)
        self.assertIn("PLEZY_MAESTRO_E2E=true", workflow)
        self.assertIn(".maestro/flows/01_auth.yaml", workflow)
        self.assertIn("run_maestro_ci.py android-15", workflow)
        self.assertIn("android-15 --fail-fast", workflow)
        self.assertIn("run_maestro_ci.py profile-regressions --disposable-emulator", workflow)
        self.assertIn("profile-regressions --disposable-emulator --fail-fast", workflow)
        self.assertNotIn("capture_android_emulator_diagnostics.py", workflow)
        self.assertIn('android-$DEVICE_CLASS-crash-log.txt', workflow)
        self.assertIn('android-$DEVICE_CLASS-failure.xml', workflow)
        self.assertIn("android-${{ inputs.device_class }}-interaction-evidence-${{ github.run_id }}", workflow)

    def test_phone_lane_runs_the_full_android_journey_on_a_phone_emulator(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-universal-tablet-interactive-qa.yml").read_text()

        self.assertIn("- phone", dispatcher)
        self.assertIn("inputs.target == 'all' || inputs.target == 'phone'", dispatcher)
        self.assertIn("uses: ./.github/workflows/android-universal-tablet-interactive-qa.yml", dispatcher)
        self.assertIn("device_class: phone", dispatcher)
        self.assertIn('phone) avd_name=pleazyng-phone; device_type=pixel_2 ;;', workflow)
        self.assertIn("Android ${{ inputs.device_class }} x86_64", workflow)
        self.assertIn("run_maestro_ci.py android-15 --fail-fast", workflow)
        self.assertIn("profile-regressions --disposable-emulator --fail-fast", workflow)

    def test_fold_and_universal_tablet_can_run_one_maestro_flow_in_isolation(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-universal-tablet-interactive-qa.yml").read_text()

        self.assertEqual(dispatcher.count("flow_path:\n"), 2)
        self.assertIn("flow_path: ${{ inputs.flow_path }}", dispatcher)
        for source in (dispatcher, workflow):
            self.assertIn("MAESTRO_FLOW_PATH: ${{ inputs.flow_path }}", source)
            self.assertIn("python3 scripts/maestro/run_maestro.py basic --flow", source)
            self.assertIn(".maestro/(flows|regression_flows|media_flows|real_flows)", source)
            self.assertIn('test -f "$MAESTRO_FLOW_PATH"', source)
            self.assertIn("if: ${{ inputs.flow_path == '' }}", source)

    def test_fold_posture_smoke_supports_source_script_and_fallback_diagnostics(self) -> None:
        workflow = (ROOT / ".github/workflows/foldable-android.yml").read_text()

        self.assertIn("--dart-define=PLEZY_TEXT_INPUT_DIAGNOSTICS=true", workflow)
        self.assertIn("python3 scripts/qa/android_fold_smoke.py\n", workflow)
        self.assertNotIn("python3 scripts/qa/android_fold_smoke.py --device", workflow)
        self.assertIn("if [[ -f scripts/qa/capture_android_emulator_diagnostics.py ]]; then", workflow)
        self.assertIn("adb -s emulator-5554 logcat -d -b crash -t 300", workflow)
        self.assertIn("adb -s emulator-5554 exec-out screencap -p", workflow)
        self.assertIn("adb -s emulator-5554 shell uiautomator dump /sdcard/window.xml", workflow)


if __name__ == "__main__":
    unittest.main()
