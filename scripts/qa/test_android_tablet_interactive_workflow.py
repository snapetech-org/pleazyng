from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]


class AndroidTabletInteractiveWorkflowTests(unittest.TestCase):
    def test_dispatcher_selects_the_release_tablet_lane(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        workflow = (ROOT / ".github/workflows/android-tablet-interactive-qa.yml").read_text()

        self.assertIn("- tablet", dispatcher)
        self.assertIn("inputs.target == 'all' || inputs.target == 'tablet'", dispatcher)
        self.assertIn("uses: ./.github/workflows/android-tablet-interactive-qa.yml", dispatcher)
        self.assertIn("runs-on: macos-26", workflow)
        self.assertIn('test "$(uname -m)" = arm64', workflow)
        self.assertIn("ANDROID_I_WANT_MY_TCG=yes", workflow)
        self.assertIn("-accel off", workflow)
        self.assertIn("-feature -HVF", workflow)
        self.assertIn("capture_android_emulator_diagnostics.py", workflow)
        self.assertIn("android-variant-tablet", workflow)
        self.assertIn("pleazyng-amazon-tablet.apk", workflow)
        self.assertIn("--profile tablet", workflow)
        self.assertIn("system-images;android-36;google_apis;arm64-v8a", workflow)
        self.assertIn("--device pixel_tablet", workflow)
        self.assertIn(".maestro/flows/01_auth.yaml", workflow)
        self.assertIn("fire-tablet-interaction-evidence-${{ github.run_id }}", workflow)

    def test_all_target_also_includes_ios(self) -> None:
        dispatcher = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        self.assertIn("inputs.target == 'all' || inputs.target == 'ios'", dispatcher)


if __name__ == "__main__":
    unittest.main()
