#!/usr/bin/env python3
"""Temporarily remove excluded-feature notices from Apple Store bundles."""

from __future__ import annotations

from pathlib import Path
import shutil


EXCLUDED_STORE_LICENSES = (
    "Libtorrent.txt",
    "Moonlight_GPL_3.txt",
    "Moonlight_NOTICE.txt",
    "Steam_NATIVE.txt",
)
EXCLUDED_PROVIDER_MARKS = ("dashboard_premiumize.svg", "selfhst_real_debrid.svg", "sources.json")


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
    provider_entries = [index for index, line in enumerate(retained)
                        if line.strip() == b"- assets/provider_marks/"]
    if provider_entries:
        if len(provider_entries) != 1:
            raise ValueError("Expected exactly one provider marks directory asset entry")
        directory_line = provider_entries[0]
        retained.pop(directory_line)
        marks_dir = pubspec_path.parent / "assets/provider_marks"
        marks = sorted(path.name for path in marks_dir.iterdir() if path.is_file())
        marks = [name for name in marks if name not in EXCLUDED_PROVIDER_MARKS]
        retained[directory_line:directory_line] = [
            f"    - assets/provider_marks/{name}\n".encode() for name in marks
        ]
    try:
        pubspec_path.write_bytes(b"".join(retained))
    except BaseException as error:
        # Callers receive the restore bytes only after this write succeeds.
        # Keep the source manifest intact when an interrupted/failed write
        # leaves only a prefix of the Store-specific manifest on disk.
        try:
            pubspec_path.write_bytes(original)
        except BaseException as restore_error:
            error.add_note(f"Apple Store asset manifest rollback also failed: {restore_error}")
        raise
    return original


def purge_generated_store_assets(pubspec_path: Path) -> None:
    """Remove cached Flutter assets so the Store manifest is applied on rebuild.

    Flutter may reuse ``build/flutter_assets`` produced by an earlier unrestricted
    build even after ``pubspec.yaml`` changes. The directory is generated output;
    source assets and unsigned build inputs are left untouched.
    """
    build_dir = pubspec_path.parent / "build"
    if build_dir.is_symlink():
        raise ValueError(f"Refusing to remove Flutter assets through symlinked build directory: {build_dir}")
    generated_assets = pubspec_path.parent / "build/flutter_assets"
    if generated_assets.is_symlink():
        raise ValueError(f"Refusing to remove symlinked Flutter asset output: {generated_assets}")
    if generated_assets.exists():
        if not generated_assets.is_dir():
            raise ValueError(f"Flutter asset output is not a directory: {generated_assets}")
        shutil.rmtree(generated_assets)


def restore_asset_manifest(pubspec_path: Path, original: bytes) -> None:
    pubspec_path.write_bytes(original)
