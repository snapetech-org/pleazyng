#!/usr/bin/env python3
"""Apply native compile-time exclusions to Apple Store app targets."""

from __future__ import annotations

import argparse
import plistlib
from pathlib import Path
import subprocess
import sys


PLATFORMS = ("ios", "macos", "tvos")


def _append_setting(settings: dict, key: str, value: str) -> None:
    current = settings.get(key, "$(inherited)")
    values = current if isinstance(current, list) else str(current).split()
    if value not in values:
        values.append(value)
    settings[key] = values


def apply_profile(project: dict, *, configurations: set[str] | None = None) -> None:
    objects = project["objects"]
    targets = [objects[key] for key in objects[project["rootObject"]]["targets"]]
    runners = [target for target in targets if target.get("isa") == "PBXNativeTarget" and target.get("name") == "Runner"]
    if len(runners) != 1:
        raise ValueError("Expected exactly one Apple Runner app target")
    configuration_ids = objects[runners[0]["buildConfigurationList"]]["buildConfigurations"]
    if not configuration_ids:
        raise ValueError("Apple Runner target has no build configurations")
    for configuration_id in configuration_ids:
        configuration = objects[configuration_id]
        if configurations is not None and configuration.get("name") not in configurations:
            continue
        settings = configuration.setdefault("buildSettings", {})
        _append_setting(settings, "GCC_PREPROCESSOR_DEFINITIONS", "APPLE_STORE_RESTRICTED=1")
        _append_setting(settings, "SWIFT_ACTIVE_COMPILATION_CONDITIONS", "APPLE_STORE_RESTRICTED")


def project_path(root: Path, platform: str) -> Path:
    return root / platform / "Runner.xcodeproj" / "project.pbxproj"


def apply_project_file(path: Path) -> None:
    converted = subprocess.run(
        ["plutil", "-convert", "xml1", "-o", "-", str(path)],
        check=True,
        capture_output=True,
    ).stdout
    project = plistlib.loads(converted)
    apply_profile(project)
    path.write_bytes(plistlib.dumps(project, sort_keys=False))
    subprocess.run(["plutil", "-lint", str(path)], check=True, capture_output=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=PLATFORMS)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    try:
        path = project_path(args.root.resolve(), args.platform)
        apply_project_file(path)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Could not apply restricted Apple native compile profile: {error}", file=sys.stderr)
        return 1
    print(f"Applied restricted native compile flags to {args.platform} Runner.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
