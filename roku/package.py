#!/usr/bin/env python3
"""Build a deterministic Roku development archive from this checkout."""

import argparse
import json
import os
from pathlib import Path
import re
import sys
import tempfile
from urllib.parse import urlsplit
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT.parent / "scripts"))
sys.path.insert(0, str(ROOT.parent / "scripts" / "packaging"))
from pubspec_version import parse_pubspec_version
from release_sizes import measure_release


def build_package(root: Path, output: Path, *, pay_candidate: bool = False,
                  billing_origin: str = "https://billing.pleazyng.app") -> dict:
    """Publish the allowlisted channel only after its final ZIP passes policy.

    A canonical staging name deliberately selects the Roku policy even when a
    developer names the output something like ``candidate.zip``. Reports stay
    beside the archive and are never added to the installed channel.
    """
    receipt = output.with_name(output.name + ".size.json")
    for destination in (output, receipt):
        if destination.is_symlink() or (destination.exists() and not destination.is_file()):
            raise ValueError(f"invalid output {destination}")
    paths = [root / "manifest", root / "THIRD_PARTY_NOTICES.md"]
    for name, patterns in {
        "components": ("**/*.brs", "**/*.xml"),
        "source": ("**/*.brs",),
        "images": ("*.png",),
        "licenses": ("*.txt", "*.md"),
    }.items():
        for pattern in patterns:
            paths.extend((root / name).rglob(pattern))
    entries = {}
    for path in sorted(paths):
        if path.is_symlink() or not path.is_file():
            raise ValueError(f"invalid input {path}")
        entries[path.relative_to(root).as_posix()] = path.read_bytes()
    version, _ = parse_pubspec_version((root.parent / "pubspec.yaml").read_text(encoding="utf-8"))
    manifest = entries["manifest"].decode()
    for field, value in zip(("major_version", "minor_version", "build_version"), version.split("+", 1)[0].split(".")):
        manifest, count = re.subn(rf"(?m)^{field}=[^\n]*", f"{field}={value}", manifest)
        if count != 1:
            raise ValueError(f"Expected exactly one {field} in the Roku manifest")
    entries["manifest"] = manifest.encode()
    config = entries["source/config.brs"].decode()
    config = config.replace("https://billing.pleazyng.app", billing_origin)
    if pay_candidate:
        config = config.replace("return false", "return true")
    entries["source/config.brs"] = config.encode()

    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".pleazyng-roku-", dir=output.parent) as scratch:
        staged = Path(scratch) / "pleazyng-roku.zip"
        with ZipFile(staged, "w") as archive:
            for name, contents in sorted(entries.items()):
                info = ZipInfo(name, (1980, 1, 1, 0, 0, 0))
                info.external_attr = 0o100644 << 16
                info.compress_type = ZIP_DEFLATED
                archive.writestr(info, contents)
        reports, errors = measure_release([staged])
        if reports[0]["profile"] != "roku-channel":
            raise ValueError("release size policy is missing the Roku channel profile")
        if errors:
            raise ValueError("Roku package size policy failed: " + "; ".join(errors))
        reports[0]["artifact"] = output.name
        result = {"schema_version": 2, "package_sizes": reports, "violations": []}
        report = Path(scratch) / "package-size.json"
        report.write_text(json.dumps(result, indent=2) + "\n")
        os.replace(staged, output)
        os.replace(report, receipt)
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--pay-candidate", action="store_true")
    parser.add_argument("--billing-origin", default="https://billing.pleazyng.app")
    args = parser.parse_args()
    origin = urlsplit(args.billing_origin)
    if (
        origin.scheme != "https"
        or origin.path
        or origin.query
        or origin.fragment
        or not re.fullmatch(r"[a-z0-9.-]+", origin.netloc)
    ):
        parser.error("billing origin must be a bare HTTPS host")
    if args.pay_candidate and args.billing_origin == "https://billing.pleazyng.app":
        parser.error("pre-certification payment builds require an isolated staging host")
    try:
        build_package(ROOT, args.output, pay_candidate=args.pay_candidate,
                      billing_origin=args.billing_origin)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
