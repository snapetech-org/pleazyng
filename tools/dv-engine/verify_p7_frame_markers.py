#!/usr/bin/env python3
"""Decode authored BL and EL frame IDs from ordered renderer readbacks."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from verify_synthetic_render import read_ppm


def _mean_luma(pixels: bytes, width: int, height: int,
               rect: tuple[float, float, float, float]) -> float:
    x, y, rect_width, rect_height = rect
    x0 = max(0, round(x + rect_width * 0.25))
    x1 = min(width, round(x + rect_width * 0.75))
    y0 = max(0, round(y + rect_height * 0.25))
    y1 = min(height, round(y + rect_height * 0.75))
    if x1 <= x0 or y1 <= y0:
        raise ValueError("marker sample region is outside the rendered frame")
    total = 0.0
    count = 0
    for row in range(y0, y1):
        for column in range(x0, x1):
            offset = (row * width + column) * 3
            red, green, blue = pixels[offset:offset + 3]
            total += 0.2126 * red + 0.7152 * green + 0.0722 * blue
            count += 1
    return total / count


def _decode_layer(samples: list[list[float]], *, expected_frames: int,
                  layer: str) -> tuple[list[int], list[dict]]:
    if len(samples) != expected_frames or any(len(frame) != 6 for frame in samples):
        raise ValueError(f"{layer} marker input must contain six samples for every frame")
    thresholds = []
    for bit in range(6):
        values = [frame[bit] for frame in samples]
        low, high = min(values), max(values)
        if high - low < 3.0:
            raise RuntimeError(
                f"{layer} marker bit {bit} has insufficient rendered contrast: {high - low:.3f}"
            )
        thresholds.append((low + high) / 2)
    decoded = [
        sum((1 << bit) for bit, threshold in enumerate(thresholds)
            if frame[bit] >= threshold)
        for frame in samples
    ]
    details = [{"bit": bit, "threshold_luma": threshold}
               for bit, threshold in enumerate(thresholds)]
    return decoded, details


def verify(input_dir: Path, *, expected_frames: int, base_layer_only: bool = False) -> dict:
    manifest_path = input_dir / "manifest.json"
    manifest = json.loads(manifest_path.read_text())
    if manifest.get("frame_markers", {}).get("enabled") is not True:
        raise ValueError("fixture manifest does not enable frame markers")
    if manifest.get("frame_count") != expected_frames:
        raise ValueError("expected frame count does not match the fixture manifest")
    paths = sorted(input_dir.glob("frame-*.ppm"))
    if len(paths) != expected_frames:
        raise ValueError(f"expected {expected_frames} ordered frame readbacks, found {len(paths)}")

    base_samples: list[list[float]] = []
    enhancement_samples: list[list[float]] = []
    dimensions = None
    for path in paths:
        frame_index = int(path.stem.removeprefix("frame-"))
        width, height, pixels = read_ppm(path)
        if dimensions is None:
            dimensions = (width, height)
        elif dimensions != (width, height):
            raise ValueError("renderer readback dimensions differ between frames")
        base_scale_x, base_scale_y = width / 3840, height / 2160
        el_scale_x, el_scale_y = width / 1920, height / 1080
        base_samples.append([
            _mean_luma(pixels, width, height,
                       ((64 + bit * 96) * base_scale_x,
                        64 * base_scale_y,
                        48 * base_scale_x,
                        64 * base_scale_y))
            for bit in range(6)
        ])
        if not base_layer_only:
            enhancement_samples.append([
                _mean_luma(pixels, width, height,
                           ((1920 // 4 + 16 + bit * 40) * el_scale_x,
                            (1080 // 2 - 16) * el_scale_y,
                            20 * el_scale_x,
                            32 * el_scale_y))
                for bit in range(6)
            ])
        if frame_index != len(base_samples) - 1:
            raise ValueError("frame readback filenames must be contiguous from frame-000.ppm")

    base_ids, base_thresholds = _decode_layer(
        base_samples, expected_frames=expected_frames, layer="base"
    )
    el_ids, el_thresholds = ([], []) if base_layer_only else _decode_layer(
        enhancement_samples, expected_frames=expected_frames, layer="enhancement"
    )
    expected_ids = list(range(expected_frames))
    base_matches = base_ids == expected_ids
    enhancement_matches = None if base_layer_only else el_ids == expected_ids
    return {
        "schema_version": 1,
        "frame_count": expected_frames,
        "readback_dimensions": list(dimensions or ()),
        "base_layer_frame_ids": base_ids,
        "enhancement_layer_frame_ids": el_ids,
        "base_layer_thresholds": base_thresholds,
        "enhancement_layer_thresholds": el_thresholds,
        "base_layer_identity_matches_presentation_order": base_matches,
        "enhancement_layer_identity_matches_presentation_order": enhancement_matches,
        "base_enhancement_pairing_matches": None if base_layer_only else base_ids == el_ids == expected_ids,
        "scope": (
            "authored BL marker identity in ordered base-layer-only readbacks; no EL pairing, Dolby reference-pixel, or physical HDR qualification"
            if base_layer_only else
            "authored marker identity in ordered rendered readbacks; no Dolby reference-pixel or physical HDR qualification"
        ),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input-dir", type=Path, required=True,
                        help="marked fixture directory with manifest.json and frame-NNN.ppm readbacks")
    parser.add_argument("--expected-frames", type=int, default=48)
    parser.add_argument("--base-layer-only", action="store_true",
                        help="verify only the BL marker; no enhancement frames are expected")
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    report = verify(args.input_dir, expected_frames=args.expected_frames,
                    base_layer_only=args.base_layer_only)
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))
    if not report["base_layer_identity_matches_presentation_order"]:
        raise SystemExit("rendered base-layer marker IDs do not match presentation order")
    if not args.base_layer_only and not report["base_enhancement_pairing_matches"]:
        raise SystemExit("rendered base/enhancement marker IDs do not match presentation order")


if __name__ == "__main__":
    main()
