#!/usr/bin/env python3
"""Verify the native const table patch and byte-identical upstream web table."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import tarfile


ROOT = Path(__file__).resolve().parents[2]
LOCK = ROOT / 'scripts/localization/unorm-vendor.lock.json'


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def load_lock(path: Path = LOCK) -> dict:
    lock = json.loads(path.read_text())
    if lock['schema'] != 1:
        raise ValueError('Unsupported unorm vendor lock schema')
    return lock


def upstream_files(archive: Path, lock: dict) -> dict[str, bytes]:
    if sha256(archive.read_bytes()) != lock['upstream']['archive_sha256']:
        raise ValueError('unorm_dart archive SHA-256 does not match the pinned release')
    files = {}
    with tarfile.open(archive) as source:
        for member in source.getmembers():
            name = PurePosixPath(member.name)
            if name.is_absolute() or '..' in name.parts:
                raise ValueError(f'Unsafe archive member: {member.name}')
            if member.isdir():
                continue
            if not member.isfile() or member.name in files:
                raise ValueError(f'Unexpected archive member: {member.name}')
            files[member.name] = source.extractfile(member).read()
    observed = {name: sha256(data) for name, data in files.items()}
    if observed != lock['upstream']['files']:
        raise ValueError('Pinned archive file inventory does not match the lock')
    return files


def verify(root: Path = ROOT, lock: dict | None = None, archive: Path | None = None) -> dict:
    lock = load_lock() if lock is None else lock
    directory = root / lock['vendor_path']
    expected = set(lock['upstream']['files']) | set(lock['local_files']) | set(lock['derived_files'])
    actual = set()
    for path in directory.rglob('*'):
        if path.is_symlink():
            raise ValueError(f'Unexpected vendored symbolic link: {path.relative_to(directory)}')
        if path.is_file():
            actual.add(path.relative_to(directory).as_posix())
    if actual != expected:
        raise ValueError(f'Vendor file inventory changed: missing={sorted(expected - actual)}, '
                         f'extra={sorted(actual - expected)}')
    patches = {patch['path']: patch for patch in lock['patches']}
    for name, original_hash in lock['upstream']['files'].items():
        data = (directory / name).read_bytes()
        if name in patches:
            patch = patches[name]
            before, after = patch['before'].encode(), patch['after'].encode()
            if not data.startswith(after) or data.count(after) != 1:
                raise ValueError(f'Unexpected native const declaration or platform import: {name}')
            if sha256(data) != patch['patched_sha256']:
                raise ValueError(f'Patched upstream file changed: {name}')
            data = before + data[len(after):]
        if sha256(data) != original_hash:
            raise ValueError(f'Upstream vendor file changed: {name}')
    for name, copied in lock['derived_files'].items():
        expected = lock['upstream']['files'][copied['copy_of']]
        if copied['sha256'] != expected or sha256((directory / name).read_bytes()) != expected:
            raise ValueError(f'The web normalization table must match upstream exactly: {name}')
    if archive is not None:
        upstream_files(archive, lock)
    return {'upstream_files': len(lock['upstream']['files']), 'patched_upstream_files': len(patches),
            'exact_upstream_web_tables': len(lock['derived_files']),
            'archive_sha256': lock['upstream']['archive_sha256'],
            'patched_file_sha256': {name: patch['patched_sha256'] for name, patch in patches.items()}}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--archive', type=Path)
    args = parser.parse_args()
    print(json.dumps(verify(args.root, archive=args.archive), indent=2))


if __name__ == '__main__':
    main()
