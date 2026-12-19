from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class AndroidAutomotiveInteractiveWorkflowTests(unittest.TestCase):
    def test_all_target_dispatches_two_independent_automotive_package_lanes(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-automotive-interactive-qa.yml").read_text()

        self.assertIn("- automotive", dispatcher)
        self.assertIn("inputs.target == 'all' || inputs.target == 'automotive'", dispatcher)
        self.assertIn("uses: ./.github/workflows/android-automotive-interactive-qa.yml", dispatcher)
        self.assertIn("fail-fast: false", workflow)
        self.assertIn("variant: universal", workflow)
        self.assertIn("artifact: android-apk", workflow)
        self.assertIn("variant: amazon", workflow)
        self.assertIn("artifact: android-variant-automotive", workflow)
        self.assertIn("runs-on: macos-26", workflow)
        self.assertIn('test "$(uname -m)" = arm64', workflow)
        self.assertIn("ANDROID_I_WANT_MY_TCG=yes", workflow)
        self.assertIn("-accel off", workflow)
        self.assertIn("-feature -HVF", workflow)
        self.assertIn("capture_android_emulator_diagnostics.py", workflow)
        self.assertIn("system-images;android-36.1;android-automotive;arm64-v8a", workflow)

    def test_automotive_checks_service_before_parked_activity(self) -> None:
        workflow = (ROOT / ".github/workflows/android-automotive-interactive-qa.yml").read_text()
        helper = (ROOT / "scripts/qa/test_automotive_emulator.py").read_text()
        flow = (ROOT / ".maestro/automotive/01_parked_setup.yaml").read_text()

        self.assertIn("test_automotive_emulator.py", workflow)
        self.assertIn("query-services", helper)
        self.assertIn('"service_before_activity"', helper)
        self.assertIn("APPLICATION_PREFERENCES", helper)
        self.assertNotIn("launchApp", flow)
        self.assertIn("Connect to Jellyfin", flow)
        self.assertIn("Add Jellyfin server", flow)


if __name__ == "__main__":
    unittest.main()
