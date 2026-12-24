from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock

from scripts.qa.capture_android_emulator_diagnostics import capture_diagnostics


class CaptureAndroidEmulatorDiagnosticsTests(unittest.TestCase):
    def test_captures_log_screenshot_and_optional_window_with_bounded_commands(self) -> None:
        screenshot = b"\x89PNG\r\n\x1a\nimage"
        run_command = Mock(
            side_effect=[
                subprocess.CompletedProcess([], 0, b"crash log", b""),
                subprocess.CompletedProcess([], 0, screenshot, b""),
                subprocess.CompletedProcess([], 0, b"dumped", b""),
                subprocess.CompletedProcess([], 0, b"pulled", b""),
            ]
        )
        with tempfile.TemporaryDirectory() as scratch:
            output = Path(scratch)
            report = capture_diagnostics(
                serial="emulator-5554",
                output_dir=output,
                prefix="automotive",
                include_ui=True,
                run_command=run_command,
            )

            self.assertEqual((output / "automotive-crash-log.txt").read_bytes(), b"crash log")
            self.assertEqual((output / "automotive-failure.png").read_bytes(), screenshot)
            self.assertEqual((output / "automotive-failure.xml").read_bytes(), b"pulled")
            self.assertTrue(report.is_file())
            self.assertEqual(run_command.call_count, 4)
            self.assertTrue(all(call.kwargs["timeout"] == 20 for call in run_command.call_args_list))

    def test_unavailable_device_timeout_is_recorded_and_capture_continues(self) -> None:
        run_command = Mock(
            side_effect=[
                subprocess.TimeoutExpired(["adb"], 20),
                subprocess.CompletedProcess([], 1, b"", b"device offline"),
            ]
        )
        with tempfile.TemporaryDirectory() as scratch:
            output = Path(scratch)
            report = capture_diagnostics(
                serial="emulator-5554",
                output_dir=output,
                prefix="tablet",
                run_command=run_command,
            )

            self.assertEqual(run_command.call_count, 2)
            self.assertIn("timed out after 20s", report.read_text())
            self.assertIn("device offline", report.read_text())
            self.assertFalse((output / "tablet-failure.png").exists())

    def test_non_png_screencap_bytes_are_preserved_for_diagnosis(self) -> None:
        raw_capture = b"emulator returned non-PNG screenshot data"
        run_command = Mock(
            side_effect=[
                subprocess.CompletedProcess([], 0, b"crash log", b""),
                subprocess.CompletedProcess([], 0, raw_capture, b""),
            ]
        )
        with tempfile.TemporaryDirectory() as scratch:
            output = Path(scratch)
            report = capture_diagnostics(
                serial="emulator-5554",
                output_dir=output,
                prefix="fold",
                run_command=run_command,
            )

            self.assertEqual((output / "fold-screencap.raw").read_bytes(), raw_capture)
            self.assertFalse((output / "fold-failure.png").exists())
            self.assertIn("raw capture saved as fold-screencap.raw", report.read_text())


if __name__ == "__main__":
    unittest.main()
