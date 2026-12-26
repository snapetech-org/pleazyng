"""Keep iPhone and iPad interactive qualification on the complete app flow suite."""

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/ios-interactive-qa.yml"


class IOSInteractiveWorkflowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.workflow = WORKFLOW.read_text(encoding="utf-8")

    def test_iphone_and_ipad_run_the_complete_maestro_suite(self) -> None:
        self.assertIn("Run the complete iPhone Maestro flow suite", self.workflow)
        self.assertIn("Run the complete iPad Maestro flow suite", self.workflow)
        self.assertEqual(self.workflow.count(".maestro/flows\n"), 2)
        self.assertEqual(self.workflow.count("-e JELLYFIN_URL=http://127.0.0.1:8096"), 2)

    def test_ios_suite_uses_a_seeded_local_jellyfin_fixture(self) -> None:
        self.assertIn("brew install colima docker qemu", self.workflow)
        self.assertIn("colima start --vm-type=qemu", self.workflow)
        self.assertIn("colima-start.log", self.workflow)
        self.assertIn("colima-ha.stderr.log", self.workflow)
        self.assertIn("colima-serial.log", self.workflow)
        self.assertIn(".maestro/jellyfin-demo/Dockerfile", self.workflow)
        self.assertIn("pleazyng-ios-jellyfin", self.workflow)
        self.assertIn("Preserve and stop the iOS Jellyfin fixture", self.workflow)
        self.assertIn("ios-jellyfin.log", self.workflow)

    def test_iphone_simulator_is_released_before_the_ipad_suite(self) -> None:
        iphone = self.workflow.index("Run the complete iPhone Maestro flow suite")
        release = self.workflow.index("Release iPhone simulator resources before iPad", iphone)
        ipad = self.workflow.index("Create and install the iPad simulator app", release)
        self.assertLess(iphone, release)
        self.assertLess(release, ipad)
        self.assertIn('xcrun simctl shutdown "$IOS_SIMULATOR_ID"', self.workflow[release:ipad])
        self.assertIn("ios-iphone-complete.png", self.workflow)

    def test_completed_source_app_checkpoint_can_be_reused_with_its_producer(self) -> None:
        self.assertIn("inputs.source_app_run_id != ''", self.workflow)
        self.assertIn("iOS interactive qualification / iOS source app build", self.workflow)
        source_gate = self.workflow.split(
            "- name: Verify the completed release run", maxsplit=1
        )[1].split("- name: Verify the successful iOS app producer attempt", maxsplit=1)[0]
        self.assertIn("SOURCE_APP_RUN_ID: ${{ inputs.source_app_run_id }}", source_gate)
        self.assertIn("not source_app_run_id", source_gate)


if __name__ == "__main__":
    unittest.main()
