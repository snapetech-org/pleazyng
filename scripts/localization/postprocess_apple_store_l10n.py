#!/usr/bin/env python3
"""Add compile-time App Store gates to excluded-feature translations.

Slang generates the canonical locale classes. This postprocessor is part of
that generation pipeline so the strings remain available in ordinary builds,
but constant-fold to empty in Apple Store builds.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[2]
L10N_DIR = ROOT / "lib/i18n"
STORE_PROFILE_IMPORT = "import 'package:plezy/utils/apple_store_profile.dart';"
TARGET_GROUPS = ("streaming", "games", "romm")
TARGET_PATH = re.compile(r"^(?:streaming|games|romm)\.[^']+$|^connectorBrowser\.stremio$")
CLASS_DECLARATION = re.compile(r"^class ([A-Za-z0-9_$]+)\b")
TRANSLATION_EXPRESSION = re.compile(r"^(\s*(?:@override\s+)?String\s+(?:get\s+\w+|\w+\([^;]*\))\s*=>\s*)(.*)(;\s*)$")
FLAT_MAP_ENTRY = re.compile(r"^(\s*)'([^']+)'\s*=>\s*(.*),\s*$")


def _group_class(name: str) -> bool:
    normalized = name.lstrip("_")
    return any(normalized.startswith(f"Translations${group}$") for group in TARGET_GROUPS)


def _needs_profile_import(path: Path) -> bool:
    return path.name != "strings_en.g.dart"


def process_source(source: str, *, needs_profile_import: bool) -> tuple[str, int]:
    lines = source.splitlines(keepends=True)
    output: list[str] = []
    current_class: str | None = None
    count = 0

    for line in lines:
        declaration = CLASS_DECLARATION.match(line)
        if declaration:
            current_class = declaration.group(1)
        elif line.startswith("}"):
            current_class = None

        if current_class and (_group_class(current_class) or current_class.lstrip("_").startswith("Translations$connectorBrowser$")):
            method = TRANSLATION_EXPRESSION.match(line.rstrip("\r\n"))
            if method:
                # The connector browser exposes many authorized sources; only
                # suppress its single Stremio entry. Other target groups are
                # wholly unavailable in the Store product profile.
                method_name = re.search(
                    r"\bString\s+(?:get\s+)?(\w+)", method.group(1)
                )
                in_group = _group_class(current_class)
                method_name_value = method_name.group(1) if method_name else None
                if (in_group or method_name_value == "stremio") and not method.group(2).startswith("appleStoreRestricted ? '' : "):
                    line_ending = "\n" if line.endswith("\n") else ""
                    expression = method.group(2)
                    line = f"{method.group(1)}appleStoreRestricted ? '' : ({expression}){method.group(3)}{line_ending}"
                    count += 1

        flat_map = FLAT_MAP_ENTRY.match(line.rstrip("\r\n"))
        if (flat_map and TARGET_PATH.match(flat_map.group(2))
                and not flat_map.group(3).startswith("appleStoreRestricted ? '' : ")):
            line_ending = "\n" if line.endswith("\n") else ""
            line = f"{flat_map.group(1)}'{flat_map.group(2)}' => appleStoreRestricted ? '' : ({flat_map.group(3)}),{line_ending}"
            count += 1
        output.append(line)

    result = "".join(output)
    if needs_profile_import and STORE_PROFILE_IMPORT not in result:
        import_line = STORE_PROFILE_IMPORT + "\n"
        lines = result.splitlines(keepends=True)
        insert_at = 0
        for index, line in enumerate(lines):
            if line.startswith("import "):
                insert_at = index + 1
        lines.insert(insert_at, import_line)
        result = "".join(lines)
    return result, count


def process_directory(directory: Path, *, check: bool = False) -> int:
    files = sorted(directory.glob("strings*.g.dart"))
    if len(files) < 2 or not any(path.name == "strings.g.dart" for path in files):
        raise ValueError(f"Expected generated Slang outputs in {directory}")

    changed = 0
    for path in files:
        original = path.read_text(encoding="utf-8")
        if "appleStoreRestricted ? '' :" in original:
            # Already processed output is only accepted if it is idempotent.
            processed, count = process_source(original, needs_profile_import=_needs_profile_import(path))
            if processed != original:
                raise ValueError(f"Non-idempotent Apple Store localization output: {path}")
            continue
        processed, count = process_source(original, needs_profile_import=_needs_profile_import(path))
        if count == 0 and path.name != "strings.g.dart":
            raise ValueError(f"No excluded-feature translations were gated in {path}")
        if path.name == "strings.g.dart" and STORE_PROFILE_IMPORT not in processed:
            raise ValueError(f"Could not import the Apple Store profile in {path}")
        if check:
            if processed != original:
                raise ValueError(f"Apple Store localization output is stale: {path}")
        elif processed != original:
            path.write_text(processed, encoding="utf-8")
            changed += 1
    if check:
        print(f"Verified Apple Store localization gates in {len(files)} generated files.")
    else:
        print(f"Added Apple Store localization gates to {changed} generated files.")
    return changed


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT, help="repository root (for isolated checks)")
    parser.add_argument("--check", action="store_true", help="verify generated outputs without editing")
    args = parser.parse_args(argv)
    try:
        process_directory(args.root / "lib/i18n", check=args.check)
    except (OSError, ValueError) as error:
        print(f"Apple Store localization postprocessing failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
