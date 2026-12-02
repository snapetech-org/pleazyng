#!/usr/bin/env python3
"""Apply temporary Apple Store-only translation-map pruning before AOT builds."""

from __future__ import annotations

from pathlib import Path
import re


_EXCLUDED_PATH = re.compile(r"^\s*'(?:(?:streaming\.(?:[^']*(?:stremio|debrid|premiumize|torbox|torrent)[^']*))|(?:games|romm)\.[^']+|connectorBrowser\.stremio)'\s*=>", re.IGNORECASE)


def restrict_store_localizations(directory: Path) -> dict[Path, bytes]:
    """Remove dynamically-addressable excluded labels during Store AOT compile.

    Static locale getters remain available to the full product build. Their
    excluded values already compile to empty for the Store define; this removes
    Slang's dynamic flat-map copies of those names and values as well.
    """
    outputs = sorted(directory.glob("strings*.g.dart"))
    if len(outputs) < 2 or not any(path.name == "strings.g.dart" for path in outputs):
        raise ValueError(f"Expected generated Slang outputs in {directory}")
    original: dict[Path, bytes] = {}
    removed = 0
    for path in outputs:
        data = path.read_bytes()
        lines = data.splitlines(keepends=True)
        filtered = [line for line in lines if not _EXCLUDED_PATH.match(line.decode("utf-8"))]
        removed += len(lines) - len(filtered)
        if len(lines) != len(filtered):
            original[path] = data
            path.write_bytes(b"".join(filtered))
    if removed == 0:
        raise ValueError("No excluded Apple Store translations were removed from generated Slang maps")
    return original


def restore_store_localizations(original: dict[Path, bytes]) -> None:
    for path, data in original.items():
        path.write_bytes(data)
