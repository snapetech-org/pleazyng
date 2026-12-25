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
        self.assertIn("brew install colima docker", self.workflow)
        self.assertIn("colima start --vm-type=vz", self.workflow)
        self.assertIn(".maestro/jellyfin-demo/Dockerfile", self.workflow)
        self.assertIn("pleazyng-ios-jellyfin", self.workflow)
        self.assertIn("Preserve and stop the iOS Jellyfin fixture", self.workflow)
        self.assertIn("ios-jellyfin.log", self.workflow)

    def test_completed_source_app_checkpoint_can_be_reused_with_its_producer(self) -> None:
        self.assertIn("inputs.source_app_run_id != ''", self.workflow)
        self.assertIn("iOS interactive qualification / iOS source app build", self.workflow)


if __name__ == "__main__":
    unittest.main()
