#!/usr/bin/env python3
"""Prepare Moonlight Common C at the same revision as the Android receiver."""
from pathlib import Path
import hashlib
import json
import shutil
import tempfile

from prepare_steam import checkout, preparation_lock, ROOT


def main():
    android = json.loads((ROOT / "games-native.lock.json").read_text())["moonlightAndroid"]
    specification = {
        "repository": "https://github.com/moonlight-stream/moonlight-common-c.git",
        "revision": android["commonRevision"],
    }
    destination = ROOT / ".dart_tool/games/moonlight-common"
    marker = ".plezy-recipe"
    recipe = hashlib.sha256(Path(__file__).read_bytes() + repr(specification).encode()).hexdigest()
    with preparation_lock(destination):
        if (destination / marker).is_file() and (destination / marker).read_text() == recipe:
            return
        if destination.exists():
            previous = destination.with_name(f"{destination.name}-previous")
            if previous.exists():
                raise SystemExit(f"Review and remove the old Moonlight source tree at {previous}")
            destination.rename(previous)
        with tempfile.TemporaryDirectory(dir=destination.parent) as directory:
            source = Path(directory) / "source"
            checkout(source, specification)
            (source / marker).write_text(recipe)
            shutil.move(str(source), destination)


if __name__ == "__main__":
    main()
