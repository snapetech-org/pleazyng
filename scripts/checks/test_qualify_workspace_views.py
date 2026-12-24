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
        self.assertIn("WORKSPACE_DART_SEMANTICS_OK", qualify_workspace_views.DART)

    def test_only_hosted_macos_x64_skips_gpu_frame_readback(self) -> None:
        self.assertEqual(
            qualify_workspace_views.expected_frame_marker("macos", "x64"),
            "WORKSPACE_DART_FRAME_SAMPLE_SKIPPED reason=macos_x64_metal_readback",
        )
        for platform, arch in (
            ("linux", "x64"),
            ("linux", "arm64"),
            ("windows", "x64"),
            ("windows", "arm64"),
            ("macos", "arm64"),
        ):
            with self.subTest(platform=platform, arch=arch):
                self.assertEqual(
                    qualify_workspace_views.expected_frame_marker(platform, arch),
                    "WORKSPACE_DART_FRAME_OK",
                )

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

    def test_desktop_workflow_dispatch_can_select_one_lane(self) -> None:
        workflow = (ROOT / ".github/workflows/desktop-workspace-views.yml").read_text()
        self.assertIn("lane:", workflow)
        self.assertIn("include: ${{ fromJSON(inputs.lane == 'linux-x64'", workflow)
        self.assertIn("inputs.lane == 'macos-x64'", workflow)
        self.assertIn("inputs.lane == 'linux-x64'", workflow)
        self.assertNotIn("if: ${{", workflow.split("jobs:", 1)[1].split("steps:", 1)[0])


if __name__ == "__main__":
    unittest.main()
