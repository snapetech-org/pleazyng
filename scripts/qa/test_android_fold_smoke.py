import unittest
from unittest.mock import patch

from scripts.qa import android_fold_smoke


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


if __name__ == "__main__":
    unittest.main()
