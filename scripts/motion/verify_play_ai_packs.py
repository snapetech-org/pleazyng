#!/usr/bin/env python3
"""Verify the final Play bundle contains every staged accelerator model."""

import argparse
import hashlib
import zipfile
from pathlib import Path


def verify(bundle: Path, staged: Path) -> int:
    expected = {}
    for folder in (
        "motion_npu/assets/models",
        "motion_tensor/assets/models#group_tensor_g5",
        "motion_tensor/assets/models#group_tensor_g6",
    ):
        files = list((staged / folder).glob("*.tflite"))
        if not files:
            raise ValueError(f"Missing staged models in {folder}")
        for path in files:
            expected[path.relative_to(staged).as_posix()] = path

    with zipfile.ZipFile(bundle) as archive:
        names = [
            name for name in archive.namelist()
            if name.startswith(("motion_npu/assets/", "motion_tensor/assets/")) and not name.endswith("/")
        ]
        if sorted(names) != sorted(expected):
            raise ValueError("Play AI bundle assets differ from the staged model set")
        for name, source in expected.items():
            if archive.getinfo(name).file_size != source.stat().st_size:
                raise ValueError(f"Incorrect model size in bundle: {name}")
            with archive.open(name) as packaged, source.open("rb") as original:
                if hashlib.file_digest(packaged, "sha256").digest() != hashlib.file_digest(original, "sha256").digest():
                    raise ValueError(f"Incorrect model digest in bundle: {name}")
    return len(expected)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--staged", type=Path, default=Path("build/app/plezy-litert-ai-packs"))
    args = parser.parse_args()
    print(f"Verified {verify(args.bundle, args.staged)} models in the Play AI packs")
