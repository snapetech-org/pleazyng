#!/usr/bin/env python3
"""Measure an Apple app/IPA without confusing upload size with App Store size.

The optional Xcode App Thinning Size Report is a per-device estimate. App Store
Connect reports processed variants, which Apple may change for distribution.
No local IPA byte count is used as a cellular-download pass/fail proxy.
"""

from __future__ import annotations

import argparse
from collections import defaultdict
from decimal import Decimal
import hashlib
import json
from pathlib import Path, PurePosixPath
import plistlib
import re
import sys
import zipfile

if __package__:
    from .macho_size import (ARCHIVE_MAGICS, MACHO_MAGICS, MAX_BINARY_BYTES,
                             MachOSizeError, inspect_native_binary, summarize_native_images)
else:
    from macho_size import (ARCHIVE_MAGICS, MACHO_MAGICS, MAX_BINARY_BYTES,
                            MachOSizeError, inspect_native_binary, summarize_native_images)


SCHEMA_VERSION = 1


def _digest(stream) -> str:
    digest = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(chunk)
    return digest.hexdigest()


def _group(path: str, macho: bool) -> str:
    if "/flutter_assets/" in path:
        if path.lower().endswith((".ttf", ".otf", ".ttf.xz", ".otf.xz")):
            return "flutter_fonts"
        if "/packages/flutter_whisper_ggml/assets/web/" in path:
            return "native_irrelevant_web_assets"
        return "flutter_assets"
    if path.endswith(".car"):
        return "asset_catalogs"
    if macho:
        return "executable_code"
    return "native_resources"


def _component(path: str) -> str:
    if "/flutter_assets/" in path:
        return path.split("/flutter_assets/", 1)[0] + "/flutter_assets"
    parts = PurePosixPath(path).parts
    for index, part in enumerate(parts):
        if part.endswith((".framework", ".appex")):
            return "/".join(parts[:index + 1])
    return path


def _summarize(files: list[dict]) -> dict:
    groups: dict[str, dict] = {}
    components: dict[str, dict] = {}
    for item in files:
        for mapping, key in ((groups, item["category"]), (components, item["component"])):
            record = mapping.setdefault(key, {"bytes": 0, "compressed_bytes": 0, "file_count": 0})
            record["bytes"] += item["bytes"]
            record["file_count"] += 1
            if item["compressed_bytes"] is None:
                record["compressed_bytes"] = None
            elif record["compressed_bytes"] is not None:
                record["compressed_bytes"] += item["compressed_bytes"]
    compressed = None if any(i["compressed_bytes"] is None for i in files) else sum(i["compressed_bytes"] for i in files)
    return {
        "payload_bytes": sum(i["bytes"] for i in files),
        "payload_compressed_bytes": compressed,
        "file_count": len(files),
        "categories": dict(sorted(groups.items())),
        "components": dict(sorted(components.items())),
    }


def compare_reports(baseline: dict, current: dict) -> dict:
    if baseline.get("schema") != SCHEMA_VERSION or current.get("schema") != SCHEMA_VERSION:
        raise ValueError("Size reports use incompatible schemas")
    if baseline.get("format") != current.get("format"):
        raise ValueError("Compare like formats: app with app, or IPA with IPA")
    old = baseline["summary"]
    new = current["summary"]
    components = []
    for name in sorted(old["components"].keys() | new["components"].keys()):
        before = old["components"].get(name, {"bytes": 0, "compressed_bytes": 0})
        after = new["components"].get(name, {"bytes": 0, "compressed_bytes": 0})
        delta = after["bytes"] - before["bytes"]
        compressed_delta = None if None in (before["compressed_bytes"], after["compressed_bytes"]) else after["compressed_bytes"] - before["compressed_bytes"]
        if delta or compressed_delta:
            components.append({"component": name, "bytes_delta": delta,
                               "compressed_bytes_delta": compressed_delta})
    return {
        "baseline_sha256": baseline.get("input_sha256"),
        "payload_bytes_delta": new["payload_bytes"] - old["payload_bytes"],
        "payload_compressed_bytes_delta": None if None in (new["payload_compressed_bytes"], old["payload_compressed_bytes"]) else new["payload_compressed_bytes"] - old["payload_compressed_bytes"],
        "components": sorted(components, key=lambda row: row["bytes_delta"]),
    }


def build_report(path: Path | str, baseline: dict | None = None) -> dict:
    path = Path(path)
    files: list[dict] = []
    duplicate_groups: dict[str, list[dict]] = defaultdict(list)
    external = {"bytes": 0, "compressed_bytes": 0, "file_count": 0}
    metadata = {}
    native_images = []
    native_errors = []

    def add(name: str, size: int, compressed: int | None, stream) -> None:
        first = stream.read(8)
        is_macho = first[:4] in MACHO_MAGICS
        is_archive = first in ARCHIVE_MAGICS
        item = {"path": name, "bytes": size, "compressed_bytes": compressed,
                "category": _group(name, is_macho), "component": _component(name)}
        files.append(item)
        if is_macho or is_archive:
            try:
                if size > MAX_BINARY_BYTES:
                    raise MachOSizeError("Native image exceeds the diagnostic size limit")
                diagnostics = inspect_native_binary(first + stream.read())
                native_images.append({"path": name, "compressed_bytes": compressed, **diagnostics})
            except MachOSizeError as error:
                # Retain the measured package totals even if a new/unsupported
                # native format cannot be diagnosed. This is not a code gate.
                native_errors.append({"path": name, "bytes": size, "error": str(error)})
        # Exact duplicate resource detection is independent of compression.
        if size >= 4096 and not is_macho and not is_archive and name not in ("Assets.car",):
            digest = hashlib.sha256(first)
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                digest.update(chunk)
            duplicate_groups[digest.hexdigest()].append(item)

    if path.is_dir() and path.suffix == ".app":
        format_name = "app"
        for item in sorted(path.rglob("*")):
            if item.is_symlink():
                # macOS framework aliases are not additional file contents.
                continue
            if item.is_file():
                with item.open("rb") as stream:
                    add(item.relative_to(path).as_posix(), item.stat().st_size, None, stream)
        plist = path / "Info.plist"
        if plist.is_file():
            metadata = plistlib.loads(plist.read_bytes())
        input_digest = None
        upload_bytes = None
    elif path.is_file() and path.suffix.lower() == ".ipa":
        format_name = "ipa"
        with path.open("rb") as stream:
            input_digest = _digest(stream)
        upload_bytes = path.stat().st_size
        with zipfile.ZipFile(path) as archive:
            infos = archive.infolist()
            names = [i.filename for i in infos]
            if len(names) != len(set(names)):
                raise ValueError("IPA contains duplicate archive paths")
            for name in names:
                parts = PurePosixPath(name).parts
                if name.startswith("/") or ".." in parts or "\\" in name:
                    raise ValueError("IPA contains an unsafe archive path")
            roots = {i.filename.split("/", 2)[1] for i in infos
                     if i.filename.startswith("Payload/") and len(i.filename.split("/", 2)) >= 3
                     and i.filename.split("/", 2)[1].endswith(".app")}
            if len(roots) != 1:
                raise ValueError("IPA must contain exactly one main Payload app")
            prefix = "Payload/" + roots.pop() + "/"
            for item in infos:
                if item.is_dir():
                    continue
                if item.filename.startswith(prefix):
                    with archive.open(item) as stream:
                        add(item.filename[len(prefix):], item.file_size, item.compress_size, stream)
                else:
                    external["bytes"] += item.file_size
                    external["compressed_bytes"] += item.compress_size
                    external["file_count"] += 1
            try:
                metadata = plistlib.loads(archive.read(prefix + "Info.plist"))
            except KeyError:
                pass
    else:
        raise ValueError("Input must be an existing .app directory or .ipa file")
    if not files:
        raise ValueError("App contains no payload files")
    duplicates = []
    for digest, members in sorted(duplicate_groups.items()):
        if len(members) < 2:
            continue
        duplicates.append({"sha256": digest, "paths": sorted(i["path"] for i in members),
                           "redundant_bytes": sum(i["bytes"] for i in members[1:]),
                           "redundant_compressed_bytes": None if format_name == "app" else sum(i["compressed_bytes"] for i in members[1:])})
    report = {
        "schema": SCHEMA_VERSION,
        "format": format_name,
        "input_name": path.name,
        "input_sha256": input_digest,
        "upload_file_bytes": upload_bytes,
        "app": {k: metadata[k] for k in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion", "MinimumOSVersion") if k in metadata},
        "measurement": "Local package contents; not Apple-processed download size.",
        "app_store_download_verified": False,
        "summary": _summarize(files),
        "outside_app": external,
        "largest_files": sorted(files, key=lambda item: (-item["bytes"], item["path"]))[:40],
        "duplicate_resources": sorted(duplicates, key=lambda item: -item["redundant_bytes"]),
        "native_code": summarize_native_images(native_images, native_errors),
    }
    if baseline is not None:
        report["comparison"] = compare_reports(baseline, report)
    return report


_SIZE = r"([0-9]+(?:\.[0-9]+)?)\s*(B|KB|MB|GB|KiB|MiB|GiB)"
_COMPRESSED = re.compile(r"^(App(?: \+ On Demand Resources)? size):\s*" + _SIZE + r"\s+compressed\b", re.IGNORECASE)


def _bytes(number: str, unit: str) -> int:
    units = {"b": 1, "kb": 1000, "mb": 1000 ** 2, "gb": 1000 ** 3,
             "kib": 1024, "mib": 1024 ** 2, "gib": 1024 ** 3}
    return int(Decimal(number) * units[unit.lower()])


def parse_thinning_report(text: str) -> list[dict]:
    variants: list[dict] = []
    active: dict | None = None
    seen = set()
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("Variant:"):
            name = line.partition(":")[2].strip()
            if not name or name in seen:
                raise ValueError("Xcode size report has an empty or duplicate variant")
            seen.add(name)
            active = {"variant": name}
            variants.append(active)
        elif active is not None:
            if line.startswith("Supported variant descriptors:"):
                active["descriptors"] = line.partition(":")[2].strip()
            match = _COMPRESSED.match(line)
            if match:
                key = "app_and_resources_compressed_bytes" if "+" in match[1] else "app_compressed_bytes"
                if key in active:
                    raise ValueError("Xcode size report repeats a size for one variant")
                active[key] = _bytes(match[2], match[3])
    if not variants or any("app_compressed_bytes" not in v for v in variants):
        raise ValueError("Xcode size report has no complete app-size variants")
    return variants


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--app-thinning-report", type=Path)
    parser.add_argument("--max-download-bytes", type=int,
                        help="Gate Xcode's estimated per-variant compressed size, never raw IPA bytes")
    args = parser.parse_args(argv)
    try:
        if args.max_download_bytes is not None and (args.max_download_bytes <= 0 or args.app_thinning_report is None):
            raise ValueError("A positive download budget requires an Xcode App Thinning Size Report")
        if args.output.resolve() == args.input.resolve() or (args.baseline and args.output.resolve() == args.baseline.resolve()):
            raise ValueError("Output must not replace the input or baseline")
        if args.app_thinning_report and args.output.resolve() == args.app_thinning_report.resolve():
            raise ValueError("Output must not replace the Xcode size report")
        if args.input.is_dir() and args.output.resolve().is_relative_to(args.input.resolve()):
            raise ValueError("Size reports must be written outside the measured app bundle")
        baseline = json.loads(args.baseline.read_text()) if args.baseline else None
        report = build_report(args.input, baseline)
        failed = []
        if args.app_thinning_report:
            variants = parse_thinning_report(args.app_thinning_report.read_text())
            report["xcode_thinning_estimate"] = {"variants": variants, "final_app_store_size": False}
            if args.max_download_bytes is not None:
                failed = [v["variant"] for v in variants
                          if v.get("app_and_resources_compressed_bytes", v["app_compressed_bytes"]) > args.max_download_bytes]
                report["xcode_thinning_estimate"].update(max_download_bytes=args.max_download_bytes,
                                                         within_budget=not failed,
                                                         over_budget_variants=failed)
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report, indent=2) + "\n")
        print(f"Measured {report['summary']['file_count']} payload files; {report['summary']['payload_bytes']} bytes uncompressed.")
        print("Review App Store Connect's per-device Download Size before qualifying the cellular budget.")
        if failed:
            print("Xcode estimated size exceeds budget: " + ", ".join(failed), file=sys.stderr)
            return 2
        return 0
    except (OSError, ValueError, KeyError, TypeError, zipfile.BadZipFile, plistlib.InvalidFileException) as error:
        print(f"Could not measure app size: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
