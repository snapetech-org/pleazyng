#!/usr/bin/env python3
"""Build a deterministic Roku development archive from this checkout."""

import argparse
from pathlib import Path
import re
from urllib.parse import urlsplit
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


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
    root = Path(__file__).resolve().parent
    paths = [root / "manifest"]
    for name, patterns in {
        "components": ("*.brs", "*.xml"),
        "source": ("*.brs",),
        "images": ("*.png",),
    }.items():
        for pattern in patterns:
            paths.extend((root / name).glob(pattern))
    entries = {}
    for path in sorted(paths):
        if path.is_symlink() or not path.is_file():
            parser.error(f"invalid input {path}")
        entries[path.relative_to(root).as_posix()] = path.read_bytes()
    config = entries["source/config.brs"].decode()
    config = config.replace("https://billing.pleazyng.app", args.billing_origin)
    if args.pay_candidate:
        config = config.replace("return false", "return true")
    entries["source/config.brs"] = config.encode()

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(args.output, "w") as archive:
        for name, contents in sorted(entries.items()):
            info = ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            info.external_attr = 0o100644 << 16
            info.compress_type = ZIP_DEFLATED
            archive.writestr(info, contents)


if __name__ == "__main__":
    main()
