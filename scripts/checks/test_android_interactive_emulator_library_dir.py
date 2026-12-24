from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/android-tablet-interactive-qa.yml"


class AndroidInteractiveEmulatorLibraryDirTests(unittest.TestCase):
    def test_tablet_workflow_exports_the_emulator_library_directory(self):
        workflow = WORKFLOW.read_text(encoding="utf-8")
        setup = workflow.split(
            "- name: Install QEMU 11 preview for ARM64 tablet emulation", maxsplit=1
        )[1].split("- name: Install and interact with the tablet builds", maxsplit=1)[0]

        self.assertIn(
            'export ANDROID_EMULATOR_LIBRARY_DIR="$preview_sdk/emulators/latest/lib/qemu"', setup
        )
        self.assertIn('test -d "$ANDROID_EMULATOR_LIBRARY_DIR"', setup)
        self.assertIn('ANDROID_EMULATOR_LIBRARY_DIR=%s', setup)
        self.assertIn('"$ANDROID_EMULATOR_LIBRARY_DIR" >> "$GITHUB_ENV"', setup)


if __name__ == "__main__":
    unittest.main()
