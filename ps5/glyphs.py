# SPDX-License-Identifier: GPL-3.0-or-later
"""Rasterize Pleazyng's Flutter TV glyphs for native texture slots."""
from pathlib import Path
import re
import subprocess
from xml.etree import ElementTree

TV = Path(__file__).resolve().parents[1] / "lib/ng/tv"
MUSIC_ICONS = ("shuffle", "prev", "pause", "play", "next", "repeat", "lyrics", "queue", "more", "download")


def settings_icons():
    source = (TV / "settings/ng_settings.dart").read_text()
    categories = source.split("enum NgSettingsCategory {", 1)[1].split(";", 1)[0]
    names = ["search", *re.findall(r"\w+\('([a-z]+)'\)", categories)]
    if len(names) != 17:
        raise ValueError("Update the native Settings sections for the Flutter category list")
    return names


def commands(markup):
    # ImageMagick's built-in vector renderer supports the paths used in
    # ng_glyph_data.dart. Avoid external SVG delegates in packaging jobs.
    draw = ["scale 8,8", "stroke-linecap round", "stroke-linejoin round"]
    for element in ElementTree.fromstring("<svg>" + markup + "</svg>"):
        attrs = element.attrib
        draw += ["fill " + ("white" if attrs.get("fill") == "currentColor" else "none"),
                 "stroke " + ("none" if attrs.get("stroke") == "none" else "white"),
                 f"stroke-width {float(attrs.get('stroke-width', 1.8))}"]
        if element.tag == "path":
            path = attrs["d"]
            if not re.fullmatch(r"[MmLlZzAaCcVvHhQqSsTt0-9. ,+-]+", path):
                raise ValueError("Unsupported TV glyph path")
            draw.append(f"path '{path}'")
        elif element.tag == "rect":
            x, y, w, h = (float(attrs[k]) for k in ("x", "y", "width", "height"))
            r = float(attrs.get("rx", 0))
            draw.append(f"roundrectangle {x},{y} {x+w},{y+h} {r},{r}")
        elif element.tag == "circle":
            x, y, r = (float(attrs[k]) for k in ("cx", "cy", "r"))
            draw.append(f"circle {x},{y} {x+r},{y}")
        else:
            raise ValueError(f"Unsupported TV glyph shape {element.tag}")
    return " ".join(draw)


def render(tool, folder):
    markup = (TV / "kit/ng_glyph_data.dart").read_text()
    glyphs = dict(re.findall(r"'([\w-]+)':\s*'([^']+)'", markup))
    names = [*settings_icons(), *MUSIC_ICONS]
    if any(name not in glyphs for name in names):
        raise ValueError("A Settings or music glyph is missing from the Flutter TV glyph set")
    for name in names:
        subprocess.run([tool, "-size", "192x192", "xc:none", "-draw", commands(glyphs[name]),
                        "-resize", "64x64", "-strip", "PNG32:" + str(folder / f"icon_ng_{name}.png")],
                       check=True)
