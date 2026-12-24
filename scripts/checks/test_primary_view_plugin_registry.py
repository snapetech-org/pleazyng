#!/usr/bin/env python3
"""Source guards for the primary-window macOS plugin registrar adapter."""

from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
ADAPTER = ROOT / "macos/Runner/PrimaryViewPluginRegistry.swift"
PROJECT = ROOT / "macos/Runner.xcodeproj/project.pbxproj"
WORKFLOW = ROOT / ".github/workflows/desktop-workspace-views.yml"


class PrimaryViewPluginRegistryTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.adapter = ADAPTER.read_text(encoding="utf-8")
        cls.project = PROJECT.read_text(encoding="utf-8")
        cls.workflow = WORKFLOW.read_text(encoding="utf-8")

    def test_adapter_is_compiled_in_the_runner_target(self) -> None:
        file_reference = "AF7190A1627D4698991BE101"
        build_file = "AF7190A1627D4698991BE100"
        self.assertRegex(
            self.project,
            rf"{file_reference} /\* PrimaryViewPluginRegistry\.swift \*/ = "
            rf"\{{isa = PBXFileReference;[^\n]*path = PrimaryViewPluginRegistry\.swift;",
        )
        self.assertRegex(
            self.project,
            rf"{build_file} /\* PrimaryViewPluginRegistry\.swift in Sources \*/ = "
            rf"\{{isa = PBXBuildFile; fileRef = {file_reference} /\* PrimaryViewPluginRegistry\.swift \*/;",
        )
        self.assertIn(f"{file_reference} /* PrimaryViewPluginRegistry.swift */", self.project)
        self.assertIn(f"{build_file} /* PrimaryViewPluginRegistry.swift in Sources */", self.project)

    def test_native_workspace_probe_runs_when_adapter_or_project_wiring_changes(self) -> None:
        paths_block = re.search(r"(?m)^    paths:\n((?:      - .*\n)+)", self.workflow)
        self.assertIsNotNone(paths_block)
        assert paths_block is not None
        paths = set(re.findall(r"(?m)^      - (.+)$", paths_block.group(1)))
        self.assertTrue(
            {
                "macos/Runner/PrimaryViewPluginRegistry.swift",
                "macos/Runner.xcodeproj/project.pbxproj",
            }.issubset(paths)
        )

    def test_windows_workspace_probe_uses_the_flutter_setup_with_unzip_support(self) -> None:
        windows_x64_setup = self.workflow.split(
            "      - name: Set up pinned Flutter on Windows x64\n", maxsplit=1
        )[1].split("      - name: Set up pinned Flutter from git on Windows ARM64\n", maxsplit=1)[0]
        windows_arm64_setup = self.workflow.split(
            "      - name: Set up pinned Flutter from git on Windows ARM64\n", maxsplit=1
        )[1].split("      - name: Set up pinned Flutter on Linux and macOS\n", maxsplit=1)[0]
        self.assertIn("runner.os == 'Windows' && matrix.arch == 'x64'", windows_x64_setup)
        self.assertIn("uses: ./.github/actions/setup-flutter-windows", windows_x64_setup)
        self.assertIn("flutter-version: ${{ env.FLUTTER_VERSION }}", windows_x64_setup)
        self.assertIn('cache-key: "flutter-:os:-:channel:-:version:-:arch:-:hash:"', windows_x64_setup)
        self.assertIn("runner.os == 'Windows' && matrix.arch == 'arm64'", windows_arm64_setup)
        self.assertIn("uses: ./.github/actions/setup-flutter-git", windows_arm64_setup)

    def test_workspace_probe_covers_every_desktop_release_architecture(self) -> None:
        for entry in (
            "platform: linux\n            arch: x64\n            runner: ubuntu-24.04",
            "platform: linux\n            arch: arm64\n            runner: ubuntu-24.04-arm",
            "platform: windows\n            arch: x64\n            runner: windows-2025",
            "platform: windows\n            arch: arm64\n            runner: windows-11-vs2026-arm",
            "platform: macos\n            arch: x64\n            runner: macos-26-intel",
            "platform: macos\n            arch: arm64\n            runner: macos-26",
        ):
            with self.subTest(entry=entry):
                self.assertIn(entry, self.workflow)
        self.assertIn("scripts/checks/test_qualify_workspace_views.py", self.workflow)

    def test_linux_arm64_bootstraps_the_pinned_flutter_source_revision(self) -> None:
        arm64_setup = self.workflow.split(
            "      - name: Set up pinned Flutter from git on Linux ARM64\n", maxsplit=1
        )[1].split(
            "      - name: Set up pinned Flutter on Linux x64 and macOS\n", maxsplit=1
        )[0]
        self.assertIn("if: runner.os == 'Linux' && matrix.arch == 'arm64'", arm64_setup)
        self.assertIn(
            'git -C "$root" fetch --depth 1 origin "refs/tags/${version}:refs/tags/${version}"',
            arm64_setup,
        )
        self.assertIn('[[ "$actual_commit" != "$expected_commit" ]]', arm64_setup)
        self.assertIn('[[ "$reported_version" == "$version" ]]', arm64_setup)
        self.assertIn('[[ "$reported_commit" == "$expected_commit" ]]', arm64_setup)
        linux_x64_setup = self.workflow.split(
            "      - name: Set up pinned Flutter on Linux x64 and macOS\n", maxsplit=1
        )[1].split("      - name: Install Linux desktop build dependencies\n", maxsplit=1)[0]
        self.assertIn("matrix.arch == 'x64'", linux_x64_setup)
        self.assertIn("uses: subosito/flutter-action", linux_x64_setup)

    def test_only_view_dependent_plugins_receive_cached_proxies(self) -> None:
        match = re.search(
            r"primaryViewPluginKeys:\s*Set<String>\s*=\s*\[(.*?)\]",
            self.adapter,
            re.DOTALL,
        )
        self.assertIsNotNone(match)
        assert match is not None
        self.assertEqual(
            set(re.findall(r'"([^\"]+)"', match.group(1))),
            {"DesktopDropPlugin", "FilePickerPlugin", "WindowManagerPlugin"},
        )
        self.assertIn("private var registrarProxies: [String: PrimaryViewPluginRegistrar] = [:]", self.adapter)
        self.assertIn("registrarProxies[pluginKey] = proxy", self.adapter)
        self.assertRegex(
            self.adapter,
            r"guard Self\.primaryViewPluginKeys\.contains\(pluginKey\) else \{\s*"
            r"return engine\.registrar\(forPlugin: pluginKey\)",
        )

    def test_primary_controller_is_weak_and_only_supplies_legacy_view_accessors(self) -> None:
        self.assertIn("private weak var primaryViewController: FlutterViewController?", self.adapter)
        attached_controller = re.search(
            r"private var attachedPrimaryViewController: FlutterViewController\?\s*\{(.*?)\n  \}",
            self.adapter,
            re.DOTALL,
        )
        self.assertIsNotNone(attached_controller)
        assert attached_controller is not None
        self.assertIn("controller.attached()", attached_controller.group(1))
        self.assertIn("controller.isViewLoaded", attached_controller.group(1))
        self.assertIn("controller.view.window != nil", attached_controller.group(1))
        self.assertRegex(
            self.adapter,
            r"var view:\s*NSView\?\s*\{\s*attachedPrimaryViewController\?\.view\s*\}",
        )
        self.assertRegex(
            self.adapter,
            r"var viewController:\s*NSViewController\?\s*\{\s*attachedPrimaryViewController\s*\}",
        )
        self.assertIn("private let engineRegistrar: FlutterPluginRegistrar", self.adapter)

    def test_pinned_registrar_contract_is_forwarded_to_engine(self) -> None:
        forwarded = (
            "engineRegistrar.messenger",
            "engineRegistrar.textures",
            "engineRegistrar.addMethodCallDelegate(delegate, channel: channel)",
            "engineRegistrar.addApplicationDelegate(delegate)",
            "engineRegistrar.register(factory, withId: factoryId)",
            "engineRegistrar.publish(value)",
            "engineRegistrar.lookupKey(forAsset: asset)",
            "engineRegistrar.lookupKey(forAsset: asset, fromPackage: package)",
            "engine.valuePublished(byPlugin: pluginKey)",
        )
        for operation in forwarded:
            with self.subTest(operation=operation):
                self.assertIn(operation, self.adapter)

    def test_adapter_does_not_install_global_runtime_hooks(self) -> None:
        forbidden = (
            "method_exchangeImplementations",
            "class_replaceMethod",
            "class_addMethod",
            "objc_msgSend",
            "forwardingTarget(for:",
            "NSClassFromString",
        )
        for symbol in forbidden:
            with self.subTest(symbol=symbol):
                self.assertNotIn(symbol, self.adapter)


if __name__ == "__main__":
    unittest.main()
