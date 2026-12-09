#!/usr/bin/env python3
"""Verify packed Flutter resources against the product checkout being archived.

Read the selected product's generated metadata without executing product code.
Older releases without these manifests keep their original packaging contract.
The workflow checkout's current hashes never qualify a historical artifact.
"""

from __future__ import annotations

import base64
from collections import Counter
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import zipfile

from .optimize_ios_bundle import decode_manifest


METADATA = (
    ("fonts", "lib/utils/bundled_font_manifest.g.dart"),
    ("shaders", "lib/services/packed_shader_assets.g.dart"),
    ("autoeq", "lib/services/music/autoeq_asset.g.dart"),
)
MANIFESTS = ("AssetManifest.bin", "AssetManifest.json", "AssetManifest.bin.json")


class PackedAssetError(ValueError):
    """The packaged resources do not match the selected product's contract."""


@dataclass(frozen=True)
class ExpectedAsset:
    asset: str
    original: str
    length: int
    sha256: str
    packed_length: int
    packed_sha256: str


def _relative_asset(value: str) -> str:
    path = PurePosixPath(value)
    if not value.startswith("assets/") or ".." in path.parts or path.as_posix() != value:
        raise PackedAssetError(f"Invalid packed resource path: {value}")
    return value


def _digest(stream) -> str:
    result = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        result.update(chunk)
    return result.hexdigest()


def _declared_assets(pubspec: str) -> set[str]:
    # Our generated resources use ordinary root asset paths. Parse only the
    # Flutter assets section, not comments, dependencies, or the fonts block.
    flutter = re.search(r"(?ms)^flutter:[ \t]*\n(.*?)(?=^\S|\Z)", pubspec)
    assets = re.search(r"(?ms)^  assets:[ \t]*\n(.*?)(?=^  [^ \t#]|\Z)", flutter[1]) if flutter else None
    if assets is None:
        return set()
    paths = set()
    for match in re.finditer(r"(?m)^    - (?:path: )?([^\r\n]+)", assets[1]):
        value = match[1].split("#", 1)[0].strip().strip("'\"")
        if value:
            paths.add(value)
    return paths


def _declared(asset: str, declarations: set[str]) -> bool:
    # Flutter directory declarations include direct files, not arbitrary
    # nested directories. A broad assets/ cannot silently cover shader data.
    return asset in declarations or str(PurePosixPath(asset).parent) + "/" in declarations


def _managed_packed_asset(path: str) -> bool:
    return (
        path.startswith("assets/shaders/packed/")
        or path == "assets/music/autoeq.json.xz"
        or (path.startswith("assets/go-noto-") and path.endswith(".ttf.xz"))
    )


def expected_packed_assets(source_root: Path) -> list[ExpectedAsset]:
    """Load and validate the selected source's generated resource identities."""
    declarations = _declared_assets((source_root / "pubspec.yaml").read_text())
    expected: list[ExpectedAsset] = []
    for kind, relative in METADATA:
        metadata = source_root / relative
        if not metadata.is_file():
            continue
        text = metadata.read_text()
        pattern = (r"'([^']+)':\s*PackedAsset\((.*?)\n\s*\)" if kind == "shaders"
                   else r"PackedAsset\((.*?)\n\s*\)")
        records = list(re.finditer(pattern, text, re.DOTALL))
        if not records:
            raise PackedAssetError(f"Packed resource metadata has no records: {relative}")
        for record in records:
            body = record[2] if kind == "shaders" else record[1]
            strings = dict(re.findall(r"\b(asset|sha256Digest|packedSha256Digest):\s*'([^']+)'", body))
            numbers = dict(re.findall(r"\b(length|packedLength):\s*([0-9]+)", body))
            if set(strings) != {"asset", "sha256Digest", "packedSha256Digest"} or set(numbers) != {"length", "packedLength"}:
                raise PackedAssetError(f"Incomplete packed resource metadata: {relative}")
            asset = _relative_asset(strings["asset"])
            if not asset.endswith(".xz") or not _managed_packed_asset(asset):
                raise PackedAssetError(f"Unexpected packed resource: {asset}")
            original = _relative_asset("assets/shaders/" + record[1] if kind == "shaders" else asset[:-3])
            item = ExpectedAsset(asset, original, int(numbers["length"]), strings["sha256Digest"],
                                 int(numbers["packedLength"]), strings["packedSha256Digest"])
            if min(item.length, item.packed_length) <= 0 or any(
                re.fullmatch(r"[0-9a-f]{64}", value) is None for value in (item.sha256, item.packed_sha256)
            ):
                raise PackedAssetError(f"Invalid packed resource identity: {asset}")
            if not _declared(asset, declarations):
                raise PackedAssetError(f"Packed resource is absent from the product pubspec: {asset}")
            for name, length, checksum in ((asset, item.packed_length, item.packed_sha256),
                                           (original, item.length, item.sha256)):
                path = source_root / name
                if not path.is_file() or path.stat().st_size != length:
                    raise PackedAssetError(f"Packed resource source is missing or stale: {name}")
                with path.open("rb") as stream:
                    if _digest(stream) != checksum:
                        raise PackedAssetError(f"Packed resource source checksum differs: {name}")
            expected.append(item)
    if len({item.asset for item in expected}) != len(expected):
        raise PackedAssetError("Duplicate packed resource metadata")
    declared_packed = {path for path in declarations if _managed_packed_asset(path)}
    if any(path not in {item.asset for item in expected}
           and not (path.endswith("/") and any(item.asset.startswith(path) for item in expected))
           for path in declared_packed):
        raise PackedAssetError("Product pubspec declares packed resources without generated metadata")
    return expected


def _manifest_paths(value: object, label: str) -> dict[str, list[str]]:
    if not isinstance(value, dict):
        raise PackedAssetError(f"Invalid asset manifest: {label}")
    result = {}
    for key, variants in value.items():
        if not isinstance(key, str) or not isinstance(variants, list):
            raise PackedAssetError(f"Invalid asset manifest entry: {label}")
        paths = [variant if isinstance(variant, str) else variant.get("asset")
                 if isinstance(variant, dict) else None for variant in variants]
        if not all(isinstance(path, str) for path in paths):
            raise PackedAssetError(f"Invalid asset manifest variant: {label}")
        result[key] = paths
    return result


def _strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, list):
        for child in value:
            yield from _strings(child)
    elif isinstance(value, dict):
        for key, child in value.items():
            yield key
            yield from _strings(child)


def verify_packed_assets(archive: zipfile.ZipFile, *, source_root: Path, app_root: str) -> dict:
    expected = expected_packed_assets(source_root)
    if not expected:
        return {"required": False, "verified": False, "asset_count": 0}
    names = [entry.filename for entry in archive.infolist() if not entry.is_dir()]
    roots = {name.split("/flutter_assets/", 1)[0] + "/flutter_assets/" for name in names
             if name.startswith(app_root + "/") and "/flutter_assets/" in name
             and "/PlugIns/" not in name}
    if len(roots) != 1:
        raise PackedAssetError("Expected exactly one main-app Flutter asset bundle for packed resources")
    root, = roots
    payload = {name[len(root):]: name for name in names if name.startswith(root)}
    duplicates = [name for name, count in Counter(names).items() if count > 1 and name.startswith(root)]
    if duplicates:
        raise PackedAssetError("Duplicate ZIP members in the Flutter asset bundle")
    originals = {item.original for item in expected}
    expected_paths = {item.asset for item in expected}
    if originals & payload.keys():
        raise PackedAssetError("Packed resources retain unpacked duplicates in the IPA")
    if any(_managed_packed_asset(path) and path not in expected_paths for path in payload):
        raise PackedAssetError("IPA contains a stale packed resource")
    for item in expected:
        member = payload.get(item.asset)
        if member is None:
            raise PackedAssetError(f"IPA is missing packed resource: {item.asset}")
        if archive.getinfo(member).file_size != item.packed_length:
            raise PackedAssetError(f"IPA packed resource length differs: {item.asset}")
        with archive.open(member) as stream:
            if _digest(stream) != item.packed_sha256:
                raise PackedAssetError(f"IPA packed resource checksum differs: {item.asset}")
    manifests = [name for name in MANIFESTS if name in payload]
    if not any(name in manifests for name in ("AssetManifest.bin", "AssetManifest.json")):
        raise PackedAssetError("IPA packed resources have no supported asset manifest")
    for name in manifests:
        data = archive.read(payload[name])
        try:
            value = (json.loads(data) if name == "AssetManifest.json"
                     else decode_manifest(base64.b64decode(json.loads(data), validate=True))
                     if name.endswith(".json") else decode_manifest(data))
            manifest = _manifest_paths(value, name)
        except (ValueError, TypeError) as error:
            raise PackedAssetError(f"Invalid packed-resource asset manifest: {name}") from error
        paths = set(manifest) | {path for variants in manifest.values() for path in variants}
        if originals & paths:
            raise PackedAssetError("Asset manifest has stale unpacked resource entries")
        if any(_managed_packed_asset(path) and path not in expected_paths for path in paths):
            raise PackedAssetError("Asset manifest has a stale packed resource entry")
        for item in expected:
            if item.asset not in manifest or item.asset not in manifest[item.asset]:
                raise PackedAssetError(f"Asset manifest does not resolve packed resource: {item.asset}")
    if "FontManifest.json" in payload:
        try:
            font_paths = set(_strings(json.loads(archive.read(payload["FontManifest.json"]))))
        except ValueError as error:
            raise PackedAssetError("Invalid Flutter font manifest") from error
        if font_paths & (originals | expected_paths):
            raise PackedAssetError("Font manifest bypasses packed font registration")
    return {
        "required": True, "verified": True, "asset_count": len(expected),
        "packed_bytes": sum(item.packed_length for item in expected),
        "original_bytes": sum(item.length for item in expected),
        "assets": [{"asset": item.asset, "sha256": item.packed_sha256} for item in expected],
    }
