#!/usr/bin/env python3
"""Temporarily remove excluded-feature notices from Apple Store bundles."""

from __future__ import annotations

from pathlib import Path


EXCLUDED_STORE_LICENSES = (
    "Libtorrent.txt",
    "Moonlight_GPL_3.txt",
    "Moonlight_NOTICE.txt",
    "Steam_NATIVE.txt",
)


def restrict_store_asset_manifest(pubspec_path: Path) -> bytes:
    """Remove excluded-feature asset entries and return exact bytes to restore."""
    original = pubspec_path.read_bytes()
    lines = original.splitlines(keepends=True)
    retained = list(lines)
    for filename in EXCLUDED_STORE_LICENSES:
        entry = f"- assets/licenses/{filename}".encode()
        matches = [index for index, line in enumerate(retained) if line.strip() == entry]
        if len(matches) != 1:
            raise ValueError(
                f"Expected exactly one Flutter asset entry for excluded Store notice {filename}; "
                f"found {len(matches)}"
            )
        del retained[matches[0]]
    pubspec_path.write_bytes(b"".join(retained))
    return original


def restore_asset_manifest(pubspec_path: Path, original: bytes) -> None:
    pubspec_path.write_bytes(original)
