"""Keep Harmony Steam Cloud exports from clobbering existing user files."""

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
PANEL = ROOT / "harmonyos/entry/src/main/ets/games/SteamAccountPanel.ets"


class HarmonySteamCloudSaveTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source = PANEL.read_text(encoding="utf-8")
        start = source.index("  private async saveCloud(): Promise<void> {")
        end = source.index("  private async changeCloud(): Promise<void> {", start)
        cls.save_cloud = source[start:end]

    def test_existing_nonempty_destination_is_rejected_before_write(self):
        self.assertIn("const destination = fs.openSync(destinations[0], fs.OpenMode.READ_WRITE);", self.save_cloud)
        self.assertIn("fs.statSync(destination.fd).size !== 0", self.save_cloud)
        self.assertLess(self.save_cloud.index("fs.openSync(destinations[0]"), self.save_cloud.index("fs.statSync(destination.fd)"))
        self.assertNotIn("fs.OpenMode.TRUNC", self.save_cloud)

    def test_short_writes_are_completed_and_failed_writes_clear_partial_output(self):
        self.assertIn("while (written < data.length)", self.save_cloud)
        self.assertIn("if (count <= 0 || count > data.length - written)", self.save_cloud)
        self.assertIn("fs.truncateSync(destination.fd, data.length);", self.save_cloud)
        self.assertIn("fs.truncateSync(destination.fd, 0);", self.save_cloud)


if __name__ == "__main__":
    unittest.main()
