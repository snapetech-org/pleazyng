#!/usr/bin/env python3
"""Measure a final AAB's DEX and verify its embedded R8 optimization evidence.

No rebuild, Android SDK, or new tool download is needed. R8 serializes the
percentage *blocked* from each optimization as stats.no*Percentage; the available
coverage is its complement. See R8StatsMetadataImpl and D8R8DexFileMetadataImpl:
https://r8.googlesource.com/r8/+/refs/heads/main/src/main/java/com/android/tools/r8/metadata/impl/

This report is build evidence, not a claim about production Android vitals.
Unknown/missing/old metadata remains unknown. Only verified, applicable metric
failures make --enforce return a failing status.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
import math
from pathlib import Path
import re
import shutil
import sys
import zipfile

METADATA_PATH = "BUNDLE-METADATA/com.android.tools/r8.json"
DEX_PATH = re.compile(r"^[^/]+/dex/[^/]+\.dex$")
# Conservative decimal boundary: the announcement says >10 MB while the
# technical page says at least 10 MB. Never exempt an artifact at the boundary.
APP_DEX_THRESHOLD = 10_000_000
MINIMUM_PERCENT = 25.0
MAX_METADATA_BYTES = 4 * 1024 * 1024
MAX_METADATA_DEPTH = 64
METRICS = {
    "shrinking": ("noShrinkingPercentage", "isShrinkingEnabled"),
    "optimization": ("noOptimizationPercentage", "isOptimizationsEnabled"),
    "obfuscation": ("noObfuscationPercentage", "isObfuscationEnabled"),
}
DIAGNOSTICS = ("configuration.txt", "usage.txt", "seeds.txt", "mapping.txt", "configanalyzer.html")


def sha256_stream(stream) -> str:
    digest = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(chunk)
    return digest.hexdigest()


def reliable_version(version: object) -> bool:
    if not isinstance(version, str) or len(version) > 100:
        return False
    match = re.match(r"^(\d+)\.(\d+)\.(\d+)(?:\D|$)", version)
    if match is None:
        return False
    major, minor, patch = map(int, match.groups())
    if major > 8:
        return True
    if major < 8 or minor < 10:
        return False
    minimum_patch = {10: 33, 11: 23, 12: 19, 13: 4}
    return minor > 13 or patch >= minimum_patch[minor]


def metadata_nodes(metadata):
    """Bound nesting without Python recursion or a queue of every child node."""
    stack = [iter((metadata,))]
    while stack:
        try:
            value = next(stack[-1])
        except StopIteration:
            stack.pop()
            continue
        yield value
        if isinstance(value, (dict, list)):
            if len(stack) > MAX_METADATA_DEPTH:
                raise ValueError("R8 metadata exceeds the supported nesting depth")
            stack.append(iter(value.values() if isinstance(value, dict) else value))


def recorded_dex(metadata: dict) -> list[tuple[str, int]]:
    """Collect base and feature-split dex records without depending on their order."""
    result = []
    for value in metadata_nodes(metadata):
        if isinstance(value, dict):
            for key, item in value.items():
                if key == "dexFiles":
                    if not isinstance(item, list):
                        raise ValueError("R8 dexFiles metadata is not a list")
                    for entry in item:
                        if not isinstance(entry, dict):
                            raise ValueError("R8 dexFiles entry is not an object")
                        checksum, size = entry.get("checksum"), entry.get("sizeInBytes")
                        if (not isinstance(checksum, str) or not re.fullmatch(r"[0-9a-f]{64}", checksum)
                                or type(size) is not int or size < 0):
                            raise ValueError("R8 DEX checksum/size metadata is invalid")
                        result.append((checksum, size))
    return result


def metadata_object(pairs):
    """Do not let a duplicate field silently replace evidence in a report."""
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("R8 metadata contains a duplicate JSON field")
        result[key] = value
    return result


def invalid_json_constant(value):
    raise ValueError("R8 metadata contains a non-finite JSON number")


def analyze(bundle: Path) -> tuple[dict, dict | None]:
    warnings: list[str] = []
    metadata = None
    dex = []
    with bundle.open("rb") as stream:
        artifact_hash = sha256_stream(stream)
    with zipfile.ZipFile(bundle) as archive:
        names = [entry.filename for entry in archive.infolist()]
        if len(names) != len(set(names)):
            raise ValueError("AAB contains duplicate ZIP entry names")
        for entry in archive.infolist():
            if DEX_PATH.fullmatch(entry.filename):
                with archive.open(entry) as stream:
                    checksum = sha256_stream(stream)
                dex.append({"path": entry.filename, "bytes": entry.file_size, "sha256": checksum})
        if METADATA_PATH in names:
            if archive.getinfo(METADATA_PATH).file_size > MAX_METADATA_BYTES:
                warnings.append("R8 metadata exceeds the bounded report input size")
            else:
                try:
                    candidate = json.loads(archive.read(METADATA_PATH),
                                           object_pairs_hook=metadata_object,
                                           parse_constant=invalid_json_constant)
                    if not isinstance(candidate, dict):
                        raise ValueError("R8 metadata is not an object")
                    # Validate even unsupported versions, before retaining the
                    # parsed object for pretty-printed diagnostic output.
                    for _ in metadata_nodes(candidate):
                        pass
                    metadata = candidate
                except (ValueError, UnicodeDecodeError, RecursionError) as error:
                    warnings.append(f"R8 metadata could not be read: {error}")
        else:
            warnings.append("No embedded R8 metadata; Play may use other available evidence")

    size = sum(item["bytes"] for item in dex)
    applicable = size >= APP_DEX_THRESHOLD
    checksum_status = "unknown"
    trustworthy = False
    if metadata is not None:
        if not reliable_version(metadata.get("version")):
            warnings.append("R8 statistics version is absent, unsupported, or affected by known overflow")
        else:
            try:
                recorded = recorded_dex(metadata)
                actual = [(item["sha256"], item["bytes"]) for item in dex]
                if recorded and Counter(recorded) == Counter(actual):
                    checksum_status = "exact-match"
                    trustworthy = True
                elif recorded:
                    checksum_status = "mismatch"
                    warnings.append("R8 DEX checksums do not exactly describe the final AAB; scores are unknown")
                else:
                    warnings.append("R8 metadata has no DEX checksums; final-artifact consistency is unknown")
            except ValueError as error:
                warnings.append(str(error))

    scores = {}
    stats = metadata.get("stats", {}) if metadata else {}
    options = metadata.get("options", {}) if metadata else {}
    if not isinstance(stats, dict):
        stats = {}
    if not isinstance(options, dict):
        warnings.append("R8 optimization options are not an object; scores are unknown")
        trustworthy = False
        options = {}
    for name, (field, enabled) in METRICS.items():
        value = stats.get(field)
        percent = None
        if trustworthy:
            if enabled in options and type(options[enabled]) is not bool:
                warnings.append(f"R8 {enabled} is not a boolean; {name} coverage is unknown")
            elif options.get(enabled) is False:
                percent = 0.0
            elif type(value) in (int, float) and 0 <= value <= 100 and math.isfinite(value):
                # Do not round across the enforcement boundary. Presentation may
                # round, but 24.99999% is still below the required coverage.
                percent = 100.0 - value
        status = "unknown" if percent is None else ("pass" if percent >= MINIMUM_PERCENT else "fail")
        scores[name] = {"percent": percent, "status": status}

    if not applicable:
        status = "below-dex-threshold"
    elif any(item["status"] == "fail" for item in scores.values()):
        status = "fail"
    elif all(item["status"] == "pass" for item in scores.values()):
        status = "pass"
    else:
        status = "unknown"
    report = {
        "schemaVersion": 1,
        "artifact": bundle.name,
        "artifactSha256": artifact_hash,
        "uncompressedDexSizeBytes": size,
        "dexThresholdBytes": APP_DEX_THRESHOLD,
        "minimumCoveragePercent": MINIMUM_PERCENT,
        "thresholdApplies": applicable,
        "status": status,
        "metrics": scores,
        "r8Version": metadata.get("version") if metadata else None,
        "r8DexChecksumStatus": checksum_status,
        "resourceOptimization": metadata.get("resourceOptimization") if metadata else None,
        "dexFiles": sorted(dex, key=lambda item: item["path"]),
        "warnings": warnings,
    }
    return report, metadata


def markdown(report: dict) -> str:
    lines = [f"## DEX optimization: {report['artifact']}", "",
             f"Status: **{report['status']}**. Uncompressed DEX: **{report['uncompressedDexSizeBytes']:,} bytes**.",
             f"R8 version: {report['r8Version'] or 'unknown'}. DEX metadata: {report['r8DexChecksumStatus']}.", "",
             "| Metric | Coverage | Result |", "|---|---:|---|"]
    for name, item in report["metrics"].items():
        value = "unknown" if item["percent"] is None else f"{item['percent']:.2f}%"
        lines.append(f"| {name} | {value} | {item['status']} |")
    lines.extend(["", "The 25% app gate applies at the conservative 10,000,000-byte DEX boundary.",
                  "Unavailable or inconsistent metrics remain unknown; this report does not certify runtime memory P90."])
    for warning in report["warnings"]:
        lines.append(f"\n- {warning}")
    return "\n".join(lines) + "\n"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--mapping-dir", type=Path)
    parser.add_argument("--summary", type=Path, help="Append the report before returning a gate failure")
    parser.add_argument("--enforce", action="store_true", help="Fail known applicable scores below 25 percent; unknown is reported")
    args = parser.parse_args(argv)
    report, metadata = analyze(args.bundle)
    args.output_dir.mkdir(parents=True, exist_ok=True)
    (args.output_dir / "dex-report.json").write_text(json.dumps(report, indent=2) + "\n")
    summary = markdown(report)
    (args.output_dir / "dex-report.md").write_text(summary)
    if args.summary is not None:
        with args.summary.open("a") as stream:
            stream.write(summary + "\n")
    if metadata is not None:
        (args.output_dir / "r8.json").write_text(json.dumps(metadata, indent=2) + "\n")
    if args.mapping_dir is not None:
        for name in DIAGNOSTICS:
            source = args.mapping_dir / name
            if source.is_file():
                shutil.copyfile(source, args.output_dir / name)
    print(summary)
    return int(args.enforce and report["status"] == "fail")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, zipfile.BadZipFile) as error:
        print(f"DEX analysis failed: {error}", file=sys.stderr)
        sys.exit(2)
