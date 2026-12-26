from pathlib import Path
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/ci"))
from create_automotive_avd import SYSTEM_IMAGE, create_arm64_automotive_avd  # noqa: E402


class CreateAutomotiveAvdTests(unittest.TestCase):
    def test_writes_a_headless_arm64_automotive_configuration(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            sdk = root / "sdk"
            image = sdk / SYSTEM_IMAGE
            image.mkdir(parents=True)
            (image / "system.img").touch()
            avd_home = root / "state/avd"

            avd = create_arm64_automotive_avd(sdk, avd_home, "qa-automotive")

            self.assertEqual(avd, avd_home / "qa-automotive.avd")
            ini = (avd_home / "qa-automotive.ini").read_text(encoding="utf-8")
            config = (avd / "config.ini").read_text(encoding="utf-8")
            self.assertIn(f"path={avd}", ini)
            self.assertIn("path.rel=avd/qa-automotive.avd", ini)
            for expected in (
                "abi.type = arm64-v8a",
                "hw.cpu.arch = arm64",
                f"image.sysdir.1 = {SYSTEM_IMAGE}",
                "tag.id = android-automotive",
                "hw.device.name = hawk",
                "hw.lcd.width = 1920",
                "hw.lcd.height = 1080",
            ):
                with self.subTest(expected=expected):
                    self.assertIn(expected, config)

    def test_missing_system_image_fails_before_creating_an_avd(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            avd_home = root / "state/avd"
            with self.assertRaisesRegex(FileNotFoundError, "system image not found"):
                create_arm64_automotive_avd(root / "sdk", avd_home, "qa-automotive")
            self.assertFalse(avd_home.exists())

    def test_existing_avd_is_preserved(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            image = root / "sdk" / SYSTEM_IMAGE
            image.mkdir(parents=True)
            (image / "system.img").touch()
            avd_home = root / "state/avd"
            existing = avd_home / "qa-automotive.avd"
            existing.mkdir(parents=True)
            marker = existing / "keep.txt"
            marker.write_text("owned", encoding="utf-8")
            with self.assertRaises(FileExistsError):
                create_arm64_automotive_avd(root / "sdk", avd_home, "qa-automotive")
            self.assertEqual(marker.read_text(encoding="utf-8"), "owned")

    def test_name_is_restricted_to_safe_avd_characters(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            image = root / "sdk" / SYSTEM_IMAGE
            image.mkdir(parents=True)
            (image / "system.img").touch()
            with self.assertRaisesRegex(ValueError, "invalid AVD name"):
                create_arm64_automotive_avd(root / "sdk", root / "avd", "../escape")

    def test_automotive_workflow_uses_manual_config_for_arm64_only(self) -> None:
        workflow = (ROOT / ".github/workflows/android-automotive-interactive-qa.yml").read_text(
            encoding="utf-8"
        )
        create_step = workflow.split(
            "      - name: Create the target-ABI Android Automotive emulator\n", maxsplit=1
        )[1].split("      - name: Exercise Automotive service-first media host and parked setup\n", maxsplit=1)[0]
        self.assertIn("if [[ \"$VARIANT\" == universal ]]; then", create_step)
        self.assertIn("avdmanager\" create avd", create_step)
        self.assertIn("python3 scripts/ci/create_automotive_avd.py", create_step)
        self.assertIn('emulator="$ANDROID_HOME/emulator/emulator"', create_step)

    def test_arm64_automotive_guest_uses_hosted_arm64_software_emulation(self) -> None:
        workflow = (ROOT / ".github/workflows/android-automotive-interactive-qa.yml").read_text(
            encoding="utf-8"
        )
        self.assertIn('"variant":"amazon","runner":"macos-26"', workflow)
        self.assertIn("runs-on: ${{ matrix.runner }}", workflow)
        self.assertIn("system-images;android-36.1;android-automotive;arm64-v8a", workflow)
        self.assertIn('test "$(uname -m)" = arm64', workflow)
        self.assertIn("ANDROID_I_WANT_MY_TCG=yes", workflow)
        self.assertIn("emulator_args+=(-accel off -feature -HVF)", workflow)
        self.assertIn("boot_timeout=5400", workflow)
        self.assertNotIn("emulators/latest", workflow)
        self.assertNotIn("QEMU 11 preview", workflow)


if __name__ == "__main__":
    unittest.main()
