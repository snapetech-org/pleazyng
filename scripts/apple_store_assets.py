#!/usr/bin/env python3
"""Temporarily remove excluded-feature notices from Apple Store bundles."""

from __future__ import annotations

import os
from pathlib import Path
import shutil
import stat
import tempfile


EXCLUDED_STORE_LICENSES = (
    "Libtorrent.txt",
    "Moonlight_GPL_3.txt",
    "Moonlight_NOTICE.txt",
    "Steam_NATIVE.txt",
)
EXCLUDED_PROVIDER_MARKS = ("dashboard_premiumize.svg", "selfhst_real_debrid.svg", "sources.json")


def _atomic_write_bytes(path: Path, data: bytes) -> None:
    """Replace a file only after its complete contents have reached a temp file."""
    if path.is_symlink():
        raise ValueError(f"Refusing to atomically replace symlinked Store manifest: {path}")
    mode = stat.S_IMODE(path.stat().st_mode) if path.exists() else None
    fd, temporary_name = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=path.parent)
    temporary = Path(temporary_name)
    try:
        view = memoryview(data)
        while view:
            written = os.write(fd, view)
            if written <= 0:
                raise OSError("Could not write the complete Store asset manifest")
            view = view[written:]
        if mode is not None:
            os.chmod(temporary, mode)
        os.fsync(fd)
        os.close(fd)
        fd = -1
        os.replace(temporary, path)
    except BaseException as error:
        if fd >= 0:
            try:
                os.close(fd)
            except OSError as close_error:
                error.add_note(f"Closing temporary Store asset manifest also failed: {close_error}")
        try:
            temporary.unlink(missing_ok=True)
        except OSError as cleanup_error:
            error.add_note(f"Removing temporary Store asset manifest also failed: {cleanup_error}")
        raise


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
    _atomic_write_bytes(pubspec_path, b"".join(retained))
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
    _atomic_write_bytes(pubspec_path, original)
