#!/usr/bin/env python3
"""Pack the original MPV shaders losslessly and pin their runtime metadata.

The readable GLSL files remain the authoritative sources, including notices
and exact neural-network coefficients. Only the XZ copies enter Flutter's
asset bundle; ShaderAssetLoader restores each original before handing it to
MPV. A 4 MiB dictionary bounds the shared decoder's memory requirement.
"""

from __future__ import annotations

import argparse
import hashlib
import lzma
from pathlib import Path
import zlib


ROOT = Path(__file__).resolve().parents[2]
FAMILIES = ("anime4k", "artcnn", "nvscaler")
PACKED = Path("assets/shaders/packed")
METADATA = Path("lib/services/packed_shader_assets.g.dart")


def generate(root: Path) -> tuple[dict[Path, bytes], dict[str, int]]:
    outputs: dict[Path, bytes] = {}
    lines = [
        "// GENERATED CODE - DO NOT MODIFY BY HAND.",
        "// Run python3 scripts/codegen/generate_packed_shaders.py.",
        "",
        "import '../utils/packed_asset.dart';",
        "",
        "const packedShaderAssets = <String, PackedAsset>{",
    ]
    totals = {"shaders": 0, "source_bytes": 0, "packed_bytes": 0,
              "source_deflate_bytes": 0, "packed_deflate_bytes": 0}
    for family in FAMILIES:
        sources = sorted((root / "assets/shaders" / family).glob("*.glsl"))
        if not sources:
            raise ValueError(f"No shaders found for {family}")
        for source in sources:
            original = source.read_bytes()
            # Both modes preserve every byte. Choose the smaller distributed
            # payload deterministically; extreme mode is not always smaller.
            packed = min((
                lzma.compress(
                    original, format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC64,
                    filters=[{"id": lzma.FILTER_LZMA2, "preset": preset,
                              "dict_size": 4 * 1024 * 1024}],
                )
                for preset in (9, 9 | lzma.PRESET_EXTREME)
            ), key=lambda data: len(zlib.compress(data, 6)))
            if lzma.decompress(packed) != original:
                raise ValueError(f"Lossless shader verification failed: {source}")
            target = PACKED / f"{source.name}.xz"
            if target in outputs:
                raise ValueError(f"Duplicate shader basename: {source.name}")
            outputs[target] = packed
            lines.extend([
                f"  '{family}/{source.name}': PackedAsset(",
                f"    asset: '{target.as_posix()}',",
                f"    length: {len(original)},",
                f"    sha256Digest: '{hashlib.sha256(original).hexdigest()}',",
                f"    packedLength: {len(packed)},",
                f"    packedSha256Digest: '{hashlib.sha256(packed).hexdigest()}',",
                "  ),",
            ])
            totals["shaders"] += 1
            totals["source_bytes"] += len(original)
            totals["packed_bytes"] += len(packed)
            # Exclude the two-byte zlib header and four-byte Adler checksum to
            # compare with a ZIP entry's raw DEFLATE payload, at the same level.
            totals["source_deflate_bytes"] += len(zlib.compress(original, 6)) - 6
            totals["packed_deflate_bytes"] += len(zlib.compress(packed, 6)) - 6
    lines.extend(["};", ""])
    outputs[METADATA] = "\n".join(lines).encode()
    return outputs, totals


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    outputs, totals = generate(ROOT)
    stale = []
    for relative, expected in outputs.items():
        target = ROOT / relative
        if target.is_file() and target.read_bytes() == expected:
            continue
        if args.check:
            stale.append(relative.as_posix())
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(expected)
    for target in (ROOT / PACKED).glob("*.xz"):
        if target.relative_to(ROOT) not in outputs:
            if args.check:
                stale.append(target.relative_to(ROOT).as_posix())
            else:
                target.unlink()
    if stale:
        print("Stale packed shaders: " + ", ".join(stale))
        return 1
    saving = totals["source_deflate_bytes"] - totals["packed_deflate_bytes"]
    print(f"Verified {totals['shaders']} exact shader round trips; "
          f"{totals['source_bytes']} -> {totals['packed_bytes']} asset bytes; "
          f"{saving} fewer DEFLATE level-6 bytes before decoder/metadata code")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
