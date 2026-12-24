from pathlib import Path
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/checks"))
import qualify_workspace_views  # noqa: E402


class NativeWorkspaceBinaryPathTests(unittest.TestCase):
    def test_workspace_probe_waits_for_rendered_frame_and_reports_attempts(self) -> None:
        self.assertIn("attempt <= 40", qualify_workspace_views.DART)
        self.assertIn("await WidgetsBinding.instance.endOfFrame;", qualify_workspace_views.DART)
        self.assertIn("distinctColors=${colors.length}", qualify_workspace_views.DART)

    def test_linux_binary_path_uses_the_host_architecture(self) -> None:
        root = Path("workspace-probe")
        self.assertEqual(
            qualify_workspace_views.native_binary_path(root, "linux", "arm64"),
            root / "build/linux/arm64/debug/bundle/workspace_probe",
        )

    def test_windows_binary_path_uses_the_host_architecture(self) -> None:
        root = Path("workspace-probe")
        self.assertEqual(
            qualify_workspace_views.native_binary_path(root, "windows", "arm64"),
            root / "build/windows/arm64/runner/Debug/workspace_probe.exe",
        )

    def test_macos_binary_path_requires_one_built_app(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            products = root / "build/macos/Build/Products/Debug"
            app = products / "workspace_probe.app"
            (app / "Contents/MacOS").mkdir(parents=True)
            expected = app / "Contents/MacOS/workspace_probe"
            self.assertEqual(
                qualify_workspace_views.native_binary_path(root, "macos", "x64"),
                expected,
            )

    def test_unknown_platform_is_rejected(self) -> None:
        with self.assertRaisesRegex(ValueError, "unsupported workspace platform"):
            qualify_workspace_views.native_binary_path(Path("workspace-probe"), "ios", "arm64")


if __name__ == "__main__":
    unittest.main()
