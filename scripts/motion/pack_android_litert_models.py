#!/usr/bin/env python3
"""Stage ABI-aware LiteRT packs with pinned on-demand fallbacks.

Each XZ stream concatenates related model files, allowing shared weights to be
compressed once. Optional SoC-specific groups stay in the signed manifest and
use the existing immutable, hash-verified runtime download path.
"""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import lzma
import re
import shutil
import tempfile
from pathlib import Path


ABIS = frozenset({"arm64-v8a", "armeabi-v7a", "x86_64"})
DICTIONARY_BYTES = 16 * 1024 * 1024
MAX_PACK_BYTES = 128 * 1024 * 1024
MAX_MODEL_BYTES = 64 * 1024 * 1024
ARTIFACT_REVISION = "e80ebf0d8d3a0d98d2ab05319548f844d18e0655"
BLOCK_BYTES = 64 * 1024
OPTIONAL_BUNDLED_GROUPS = frozenset({"google-tensor", "npu", "samsung"})


def file_hash(path: Path) -> str:
    with path.open("rb") as source:
        digest = hashlib.sha256()
        for block in iter(lambda: source.read(BLOCK_BYTES), b""):
            digest.update(block)
        return digest.hexdigest()


def model_group(provider: str, record: dict, abis: set[str]) -> str | None:
    if provider == "gpu":
        return "gpu"  # Float32 is also the CPU fallback on every supported ABI.
    if provider == "npu":
        return "npu" if abis & {"arm64-v8a", "x86_64"} else None
    if record.get("backend") in {"google-tensor", "samsung"}:
        return record["backend"] if "arm64-v8a" in abis else None
    raise ValueError(f"No ABI/pack policy for model provider {provider!r}")


def pack_models(
    source: Path,
    output: Path,
    abis: set[str],
    *,
    bundle: bool = True,
    exclude_bundled_groups: set[str] | None = None,
    play_ai_pack_output: Path | None = None,
) -> dict:
    excluded_groups = set(exclude_bundled_groups or ())
    unknown_groups = excluded_groups - OPTIONAL_BUNDLED_GROUPS
    if unknown_groups:
        raise ValueError(f"Unsupported optional model groups: {sorted(unknown_groups)}")
    if not abis or not abis <= ABIS:
        raise ValueError(f"ABIs must be a nonempty subset of {sorted(ABIS)}")
    source = source.resolve(strict=True)
    output = output.resolve()
    if output == source or source in output.parents or output in source.parents:
        raise ValueError("Model source and staged output must be separate trees")
    if play_ai_pack_output is not None:
        play_ai_pack_output = play_ai_pack_output.resolve()
        if (
            not bundle
            or not {"npu", "google-tensor"} <= excluded_groups
            or play_ai_pack_output in {source, output}
            or source in play_ai_pack_output.parents
            or play_ai_pack_output in source.parents
            or output in play_ai_pack_output.parents
            or play_ai_pack_output in output.parents
        ):
            raise ValueError("Play AI packs need a separate output and the unbundled NPU/Tensor model groups")
    manifest = json.loads((source / "manifest.json").read_text())
    staged = copy.deepcopy(manifest)
    models = staged.get("models")
    if not isinstance(models, dict) or not models:
        raise ValueError("LiteRT model manifest has no models")
    groups: dict[str, dict[str, dict]] = {}
    records: dict[str, list[dict]] = {}
    unbundled_groups: set[str] = set()
    play_ai_files: dict[str, dict[str, tuple[Path, int, str]]] = {}
    play_ai_records: list[tuple[dict, str, str]] = []
    for model in models.values():
        variants = model.get("variants")
        if not isinstance(variants, dict) or not variants:
            raise ValueError("LiteRT model has no variants")
        for providers in variants.values():
            if not isinstance(providers, dict) or "gpu" not in providers:
                raise ValueError("Every resolution needs its GPU/CPU fallback")
            for provider, record in list(providers.items()):
                group = model_group(provider, record, abis)
                if group is None:
                    del providers[provider]
                    continue
                filename = record.get("file", "")
                size = record.get("bytes")
                checksum = record.get("sha256", "")
                if not re.fullmatch(r"[A-Za-z0-9._-]+\.tflite", filename):
                    raise ValueError(f"Unsafe model filename: {filename!r}")
                if type(size) is not int or not 0 < size <= MAX_MODEL_BYTES:
                    raise ValueError(f"Invalid model size: {filename}")
                if not re.fullmatch(r"[a-fA-F0-9]{64}", checksum):
                    raise ValueError(f"Invalid model hash: {filename}")
                path = source / filename
                if not path.is_file() or path.is_symlink() or path.stat().st_size != size:
                    raise ValueError(f"Missing or incorrectly sized model: {filename}")
                if file_hash(path) != checksum.lower():
                    raise ValueError(f"Model SHA-256 mismatch: {filename}")
                if play_ai_pack_output is not None and group in {"npu", "google-tensor"}:
                    if group == "npu":
                        pack_name = "motion_npu"
                        asset_path = f"models/{filename}"
                    else:
                        device_group = {
                            "Tensor_G5": "tensor_g5",
                            "Tensor_G6": "tensor_g6",
                        }.get(record.get("soc_model"))
                        if device_group is None:
                            raise ValueError(f"Tensor model has no supported Play device group: {filename}")
                        pack_name = "motion_tensor"
                        asset_path = f"models#group_{device_group}/{filename}"
                    pack_files = play_ai_files.setdefault(pack_name, {})
                    previous = pack_files.get(asset_path)
                    if previous is not None and (previous[1], previous[2]) != (size, checksum.lower()):
                        raise ValueError(f"Conflicting Play AI pack model: {filename}")
                    pack_files[asset_path] = (path, size, checksum.lower())
                    play_ai_records.append((record, group, pack_name))
                elif play_ai_pack_output is not None and group == "samsung":
                    raise ValueError("Samsung LiteRT models need a reviewed Play AI pack before Play bundling")
                record.pop("packed", None)
                if not bundle or group in excluded_groups:
                    expected_url = (
                        "https://raw.githubusercontent.com/snapetech-org/pleazyng/"
                        f"{ARTIFACT_REVISION}/assets/motion_models/litert/{filename}"
                    )
                    if record.get("url") != expected_url:
                        raise ValueError(f"Unbundled model needs its immutable approved URL: {filename}")
                    unbundled_groups.add(group)
                    continue
                previous = groups.setdefault(group, {}).setdefault(filename, record)
                if (previous["bytes"], previous["sha256"]) != (size, checksum):
                    raise ValueError(f"Conflicting model metadata: {filename}")
                records.setdefault(filename, []).append(record)

    play_ai_summaries: dict[str, dict[str, int]] = {}
    if play_ai_pack_output is not None:
        if set(play_ai_files) != {"motion_npu", "motion_tensor"}:
            raise ValueError("Play AI pack input must include both generic NPU and Tensor models")
        pack_totals = {
            pack_name: sum(size for _, size, _ in files.values())
            for pack_name, files in play_ai_files.items()
        }
        for record, _, pack_name in play_ai_records:
            record["android_play_ai_pack"] = pack_name
            record["android_play_ai_pack_bytes"] = pack_totals[pack_name]
        play_ai_summaries = {
            pack_name: {"model_bytes": total}
            for pack_name, total in sorted(pack_totals.items())
        }

    output.parent.mkdir(parents=True, exist_ok=True)
    if play_ai_pack_output is not None:
        play_ai_pack_output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=f".{output.name}-", dir=output.parent) as temporary:
        staging = Path(temporary) / "assets"
        staging.mkdir()
        play_staging = Path(temporary) / "play-ai-packs" if play_ai_pack_output is not None else None
        if play_staging is not None:
            for pack_name, files in sorted(play_ai_files.items()):
                for asset_path, (source_path, expected_size, expected_sha256) in sorted(files.items()):
                    target = play_staging / pack_name / "assets" / asset_path
                    target.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(source_path, target)
                    if target.stat().st_size != expected_size or file_hash(target) != expected_sha256:
                        raise ValueError(f"Play AI pack model copy failed integrity validation: {asset_path}")
        packed_sizes = {}
        if bundle:
            for group, files in sorted(groups.items()):
                total = sum(record["bytes"] for record in files.values())
                if not 0 < total <= MAX_PACK_BYTES:
                    raise ValueError(f"Model pack exceeds the runtime size limit: {group}")
                pack = staging / f"{group}.xz"
                # Model offsets are manifest-driven. Put the one Tensor file
                # larger than the dictionary first, so it cannot evict the
                # shared weights between its smaller siblings.
                ordered = sorted(files.items(), key=lambda pair: (
                    group == "google-tensor" and pair[1]["bytes"] <= DICTIONARY_BYTES, pair[0]
                ))
                # Use the byte's position in a four-byte word as part of
                # LZMA's literal context. No data transform or decoder change.
                options = {"id": lzma.FILTER_LZMA2, "preset": 6, "dict_size": DICTIONARY_BYTES}
                if group in {"gpu", "google-tensor"}:
                    options.update(lc=2, lp=2, pb=2)
                offsets = {}
                offset = 0
                with lzma.open(
                    pack, "wb", format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC64,
                    filters=[options],
                ) as compressed:
                    for filename, record in ordered:
                        offsets[filename] = offset
                        with (source / filename).open("rb") as original:
                            shutil.copyfileobj(original, compressed, BLOCK_BYTES)
                        offset += record["bytes"]
                packed_bytes = pack.stat().st_size
                if not 0 < packed_bytes <= MAX_PACK_BYTES:
                    raise ValueError(f"Compressed model pack exceeds the runtime limit: {group}")
                checksum = file_hash(pack)
                # Verify the exact serialized stream, including its footer,
                # before any build can put it in a signed release.
                with lzma.open(pack, "rb") as restored:
                    for filename, record in ordered:
                        digest = hashlib.sha256()
                        remaining = record["bytes"]
                        while remaining:
                            block = restored.read(min(remaining, BLOCK_BYTES))
                            if not block:
                                raise ValueError(f"Truncated model pack: {group}")
                            digest.update(block)
                            remaining -= len(block)
                        if digest.hexdigest() != record["sha256"].lower():
                            raise ValueError(f"Model pack round-trip mismatch: {filename}")
                    if restored.read(1):
                        raise ValueError(f"Trailing model pack data: {group}")
                for filename in files:
                    for record in records[filename]:
                        record["packed"] = {
                            "format": 1,
                            "file": pack.name,
                            "bytes": packed_bytes,
                            "sha256": checksum,
                            "unpacked_bytes": total,
                            "offset": offsets[filename],
                        }
                packed_sizes[group] = {"bytes": packed_bytes, "unpacked_bytes": total, "sha256": checksum}
        staged["android_package"] = {
            "format": 1,
            "abis": sorted(abis),
            "bundled": bundle,
            "bundled_groups": sorted(groups),
            "unbundled_groups": sorted(unbundled_groups),
            "dictionary_bytes": DICTIONARY_BYTES if groups else 0,
        }
        if play_ai_pack_output is not None:
            staged["android_package"]["play_ai_packs"] = play_ai_summaries
        (staging / "manifest.json").write_text(json.dumps(staged, sort_keys=True, indent=2) + "\n")
        # Gradle owns this generated output. Replace it to remove stale packs
        # after switching from arm64 to armv7 or a deliberately unbundled build.
        if output.exists():
            shutil.rmtree(output)
        staging.rename(output)
        if play_ai_pack_output is not None:
            if play_ai_pack_output.exists():
                shutil.rmtree(play_ai_pack_output)
            assert play_staging is not None
            play_staging.rename(play_ai_pack_output)
    return {
        "abis": sorted(abis), "bundled": bundle, "packs": packed_sizes,
        "raw_bytes": sum(item["unpacked_bytes"] for item in packed_sizes.values()),
        "packed_bytes": sum(item["bytes"] for item in packed_sizes.values()),
        "unbundled_groups": sorted(unbundled_groups),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--abis", required=True)
    parser.add_argument("--unbundled", action="store_true")
    parser.add_argument("--play-ai-pack-output", type=Path)
    parser.add_argument(
        "--exclude-bundled-group",
        action="append",
        choices=sorted(OPTIONAL_BUNDLED_GROUPS),
        default=[],
        help="Keep this accelerator model group in the manifest for verified on-demand download",
    )
    args = parser.parse_args()
    print(
        json.dumps(
            pack_models(
                args.input,
                args.output,
                set(args.abis.split(",")),
                bundle=not args.unbundled,
                exclude_bundled_groups=set(args.exclude_bundled_group),
                play_ai_pack_output=args.play_ai_pack_output,
            ),
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
