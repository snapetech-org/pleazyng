# SPDX-License-Identifier: GPL-3.0-or-later
"""Keep authored Dolby DM block lengths in the private PS5 FFmpeg build."""
from pathlib import Path
import sys


def apply(root):
    # Re-running the build can reuse the same extracted FFmpeg tree.
    for file, anchor, addition in (
        ("libavutil/dovi_meta.h", "    uint8_t level; /* [1, 255] */",
         "\n#define PLZ_DOVI_EXT_LENGTH 1\n    uint8_t encoded_length; /* zero if not representable */"),
        ("libavcodec/dovi_rpudec.c", "        dm->level = level;",
         "\n        dm->encoded_length = ext_block_length > 0 && ext_block_length <= 255 ? ext_block_length : 0;"),
    ):
        path = root / file
        data = path.read_text()
        if data.count(anchor) != 1:
            raise ValueError(f"Unexpected Dolby metadata layout in {file}")
        if anchor + addition not in data:
            path.write_text(data.replace(anchor, anchor + addition))


if __name__ == "__main__":
    apply(Path(sys.argv[1]))
