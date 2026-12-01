"""Build the Tizen Steam HEVC decoder against the bundled libavcodec."""
from pathlib import Path
import shutil
import sys

tree = Path(sys.argv[1])
source = Path(__file__).parent
for filename in ("steam_hevc_hdr.c", "steam_hevc_hdr.h"):
    shutil.copyfile(source / filename, tree / "video/out" / filename)
meson = tree / "meson.build"
text = meson.read_text()
anchor = "'video/out/vo_null.c',"
if text.count(anchor) != 1:
    raise ValueError("unexpected pinned mpv source list")
meson.write_text(text.replace(anchor, anchor + "\n    'video/out/steam_hevc_hdr.c',"))
