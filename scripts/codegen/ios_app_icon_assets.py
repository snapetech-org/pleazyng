#!/usr/bin/env python3
"""Generate explicit iOS alternate-icon renditions from approved icon exports.

The 1024-pixel image stays as the App Store marketing rendition. Runtime
renditions are tagged by idiom, point size and scale so actool can select the
appropriate sizes. App Store savings must be measured after compilation and
device thinning; the size of the source PNGs is not the download size.
"""

from __future__ import annotations

import io
import json
from collections.abc import Iterable, Mapping
from pathlib import PurePosixPath

from PIL import Image


# iOS 15.5+ notification, Settings, Spotlight and Home Screen slots. Sharing
# a filename for equal pixel dimensions avoids redundant source images.
IOS_ICON_SLOTS = (
    ("iphone", "20", 2), ("iphone", "20", 3),
    ("iphone", "29", 2), ("iphone", "29", 3),
    ("iphone", "40", 2), ("iphone", "40", 3),
    ("iphone", "60", 2), ("iphone", "60", 3),
    ("ipad", "20", 1), ("ipad", "20", 2),
    ("ipad", "29", 1), ("ipad", "29", 2),
    ("ipad", "40", 1), ("ipad", "40", 2),
    ("ipad", "76", 1), ("ipad", "76", 2),
    ("ipad", "83.5", 2),
)


def ios_app_icon_exports(
    exports: Mapping[str, bytes], themes: Iterable[str],
) -> dict[str, bytes]:
    """Return runtime PNGs and catalogs, keeping the marketing PNG unchanged.

    All output is generated in memory before the caller writes any files, so a
    missing or invalid source cannot leave a partly regenerated icon catalog.
    """
    result: dict[str, bytes] = {}
    seen: set[str] = set()
    for theme in themes:
        if not theme or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-" for c in theme):
            raise ValueError(f"Invalid alternate icon id: {theme!r}")
        if theme in seen:
            raise ValueError(f"Duplicate alternate icon id: {theme}")
        seen.add(theme)
        directory = PurePosixPath("ios/Runner/AlternateAppIcons.xcassets") / f"AppIcon-{theme}.appiconset"
        source_path = str(directory / "icon.png")
        if source_path not in exports:
            raise ValueError(f"Missing approved alternate icon export: {source_path}")
        with Image.open(io.BytesIO(exports[source_path])) as source:
            if source.format != "PNG" or source.size != (1024, 1024):
                raise ValueError(f"Alternate icon must be a 1024×1024 PNG: {source_path}")
            rgba = source.convert("RGBA")
            if rgba.getchannel("A").getextrema() != (255, 255):
                raise ValueError(f"App icon must be opaque: {source_path}")
            image = rgba.convert("RGB")

        records = []
        rendered: set[int] = set()
        for idiom, points, scale in IOS_ICON_SLOTS:
            pixels = round(float(points) * scale)
            filename = f"icon-{pixels}.png"
            if pixels not in rendered:
                rendered.add(pixels)
                buffer = io.BytesIO()
                image.resize((pixels, pixels), Image.Resampling.LANCZOS).save(
                    buffer, format="PNG", compress_level=9, optimize=False,
                )
                result[str(directory / filename)] = buffer.getvalue()
            records.append({
                "filename": filename, "idiom": idiom,
                "size": f"{points}x{points}", "scale": f"{scale}x",
            })
        records.append({
            "filename": "icon.png", "idiom": "ios-marketing",
            "size": "1024x1024", "scale": "1x",
        })
        contents = {"images": records, "info": {"author": "xcode", "version": 1}}
        result[str(directory / "Contents.json")] = (json.dumps(contents, indent=2) + "\n").encode()
    if not seen:
        raise ValueError("Expected at least one alternate icon")
    return result
