#!/usr/bin/env python3
"""Write SHA256SUMS.txt for the release assets staged for a GitHub release."""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re

import sys

sys.path.insert(0, str(Path(__file__).resolve().parent / "packaging"))
from release_sizes import measure_release


ASSET_SUFFIXES = (
    ".ffpfsc",
    ".hap",
    ".vpk",
    ".vpkg",
    ".aab",
    ".apk",
    ".appimage",
    ".deb",
    ".dmg",
    ".exe",
    ".flatpak",
    ".ipa",
    ".ipk",
    ".msixbundle",
    ".nupkg",
    ".rpm",
    ".snap",
    ".tar.gz",
    ".tar.xz",
    ".tpk",
    ".7z",
    ".zip",
    ".zst",
    ".zsync",
)


def is_release_asset(path: Path) -> bool:
    name = path.name.lower()
    return name != "sha256sums.txt" and (
        (name == "appcast.xml" or (name.startswith("appcast-macos-") and name.endswith(".xml")))
        or name.endswith(("-provenance.json", ".tpk.json", ".tpk.sha256", "-runtime-size.json"))
        or any(name.endswith(suffix) for suffix in ASSET_SUFFIXES)
    )


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("assets", type=Path, help="directory containing the release assets")
    parser.add_argument("--source-sha", help="verified product source commit")
    parser.add_argument("--workflow-sha", help="workflow commit which assembled the assets")
    parser.add_argument("--enforce-size-policy", action="store_true", help="Fail fresh releases on structural or size regressions")
    parser.add_argument("--baseline-size-manifest", type=Path, help="Prior qualified schema 2 manifest, same artifacts/profiles")
    args = parser.parse_args()

    for name in ("source_sha", "workflow_sha"):
        value = getattr(args, name)
        if value is not None and re.fullmatch(r"[0-9a-f]{40}", value) is None:
            parser.error(f"--{name.replace('_', '-')} must be a complete commit SHA")

    if not args.assets.is_dir():
        parser.error(f"asset directory does not exist: {args.assets}")

    paths = sorted(
        (path for path in args.assets.rglob("*") if path.is_file() and is_release_asset(path)),
        key=lambda path: path.name,
    )
    names = [path.name for path in paths]
    if len(names) != len(set(names)):
        parser.error("release assets contain duplicate basenames; GitHub release assets must be unique")
    if not paths:
        parser.error("no release assets found")

    output = args.assets / "SHA256SUMS.txt"
    assets = [{"name": path.name, "bytes": path.stat().st_size, "sha256": sha256(path)} for path in paths]
    package_sizes, violations = measure_release(paths, baseline=(
        json.loads(args.baseline_size_manifest.read_text()) if args.baseline_size_manifest else None))
    measurement = args.assets / "release-size-manifest.json"
    measurement.write_text(json.dumps({
        "schema_version": 2,
        "measurement": "final_staged_github_release_asset_bytes",
        "measured_at": datetime.now(timezone.utc).isoformat(),
        "source_sha": args.source_sha,
        "workflow_sha": args.workflow_sha,
        "assets": assets,
        "package_sizes": package_sizes,
        "size_policy_enforced": args.enforce_size_policy,
        "size_policy_violations": violations,
        "apple_processed_download_size": "requires_app_store_connect_receipt",
        "runtime_memory": "requires_release_device_observation",
        "production_p90_compliance": "not_measured",
    }, indent=2) + "\n", encoding="utf-8")
    lines = [f"{asset['sha256']}  {asset['name']}" for asset in assets]
    lines.append(f"{sha256(measurement)}  {measurement.name}")
    output.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Wrote {output} for {len(paths)} release asset(s).")
    if violations:
        print("\n".join(violations))
    return 1 if args.enforce_size_policy and violations else 0


if __name__ == "__main__":
    raise SystemExit(main())
