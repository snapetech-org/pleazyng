#!/usr/bin/env python3
"""Verify that an installed Homebrew app matches the qualified release tag."""

from __future__ import annotations

import argparse
import plistlib
import re
from pathlib import Path


def verify_app_version(info_plist: Path, release_tag: str) -> str:
    if re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", release_tag) is None:
        raise ValueError("release tag must be a stable vMAJOR.MINOR.PATCH version")
    with info_plist.open("rb") as stream:
        metadata = plistlib.load(stream)
    actual = metadata.get("CFBundleShortVersionString")
    expected = release_tag[1:]
    if actual != expected:
        raise ValueError(f"installed app version {actual!r} does not match release {expected!r}")
    return expected


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("info_plist", type=Path)
    parser.add_argument("release_tag")
    args = parser.parse_args()
    try:
        version = verify_app_version(args.info_plist, args.release_tag)
    except (OSError, plistlib.InvalidFileException, ValueError) as error:
        parser.error(str(error))
    print(f"Homebrew app version matches {version}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
