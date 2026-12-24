import subprocess
import unittest
from contextlib import redirect_stderr
from io import StringIO
from unittest.mock import patch

from run_with_timeout import run_command


class RunWithTimeoutTests(unittest.TestCase):
    def test_returns_the_command_status(self):
        with patch("run_with_timeout.subprocess.run", return_value=subprocess.CompletedProcess([], 7)) as run:
            self.assertEqual(run_command(["adb", "devices"], 10), 7)
        run.assert_called_once_with(["adb", "devices"], timeout=10, check=False)

    def test_timeout_returns_standard_timeout_status(self):
        output = StringIO()
        with patch(
            "run_with_timeout.subprocess.run",
            side_effect=subprocess.TimeoutExpired(["adb", "shell"], 0.1),
        ) as run:
            with redirect_stderr(output):
                self.assertEqual(run_command(["adb", "shell"], 0.1), 124)
        run.assert_called_once_with(["adb", "shell"], timeout=0.1, check=False)
        self.assertIn("0.1s timeout", output.getvalue())

    def test_rejects_non_positive_timeout_or_missing_command(self):
        with self.assertRaisesRegex(ValueError, "timeout must be positive"):
            run_command(["adb"], 0)
        with self.assertRaisesRegex(ValueError, "command is required"):
            run_command([], 1)


if __name__ == "__main__":
    unittest.main()
