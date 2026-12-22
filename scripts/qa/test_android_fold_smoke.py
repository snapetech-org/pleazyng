from pathlib import Path
import unittest
from unittest.mock import patch

from scripts.qa import android_fold_smoke


ROOT = Path(__file__).resolve().parents[2]


class AdbCommandTests(unittest.TestCase):
    def test_device_serial_is_used_for_every_adb_command(self) -> None:
        with patch.object(android_fold_smoke.subprocess, "check_output", return_value="ok") as call:
            android_fold_smoke.ADB_DEVICE = "emulator-5554"
            try:
                self.assertEqual(android_fold_smoke.adb("shell", "getprop"), "ok")
            finally:
                android_fold_smoke.ADB_DEVICE = None

        call.assert_called_once_with(
            ["adb", "-s", "emulator-5554", "shell", "getprop"],
            text=True,
            timeout=35,
        )


class FoldableWorkflowDiagnosticsTests(unittest.TestCase):
    def test_failure_diagnostics_have_bounded_adb_calls_and_preserve_outputs(self) -> None:
        workflow = (ROOT / ".github/workflows/foldable-android.yml").read_text()
        diagnostics = workflow.split("- name: Print emulator diagnostics", 1)[1].split(
            "- name: Record release and Maestro APK identities", 1
        )[0]

        self.assertIn("timeout --kill-after=5s 15s adb", diagnostics)
        self.assertIn("capture_android_emulator_diagnostics.py", diagnostics)
        self.assertIn("timeout --kill-after=5s 15s adb -s emulator-5554 logcat", diagnostics)
        for artifact in (
            "fold-crash-log.txt",
            "fold-failure.png",
            "fold-failure.xml",
            "fold-diagnostic-collection.log",
        ):
            self.assertIn(artifact, workflow)


if __name__ == "__main__":
    unittest.main()
