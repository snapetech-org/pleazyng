#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Render native music frames with Mesa EGL and compare to the Flutter TV goldens."""
import argparse
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory

from PIL import Image, ImageChops, ImageStat

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from ps5.compare_tv import REFERENCE, compare
from ps5.tv import generate


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("player", type=Path, help="Prepared projects/evoplayer directory")
    parser.add_argument("out", type=Path, help="New host capture directory")
    parser.add_argument("--guide", action="store_true", help="Compare the Live TV program guide")
    parser.add_argument("--panels", action="store_true", help="Also compare settings, album and download panels")
    parser.add_argument("--onboarding", action="store_true", help="Compare welcome, sign-in and profile picker states")
    parser.add_argument("--settings-controller", type=Path, metavar="CONTROLLER",
                        help="Execute the native host controller in a clean directory and compare all TV settings categories")
    parser.add_argument("--review", type=Path, help="Also write a new self-contained HTML comparison")
    args = parser.parse_args()
    player = args.player.resolve()
    ui = player.parents[1] / "third_party/ps5-homebrew-ui"
    args.out.mkdir(parents=True, exist_ok=False)
    with TemporaryDirectory() as temp:
        build = Path(temp)
        headers = build / "pleazyng"
        headers.mkdir()
        for header in (ROOT / "ps5/native").glob("*.h*"):
            (headers / header.name).symlink_to(header)
        generate(headers / "tv_tokens.hpp")
        binary = build / "music-frame"
        qr = build / "qrcodegen.o"
        subprocess.run(["cc", "-std=c11", "-c", player / "ui/src/qrcodegen.c",
                        f"-I{player}/ui/include", "-o", qr], check=True)
        subprocess.run([
            "g++", f"-I{player}/ui/include", qr, "-std=c++20", "-DGL_GLEXT_PROTOTYPES", f"-I{build}", f"-I{ui}/src",
            f"-I{player}/include", ROOT / "ps5/tests/music_frame.cpp",
            *(ui / f"src/gfx/{unit}.cpp" for unit in ("font", "draw_list", "triangulate", "gl_batch", "gl_program")),
            "-lEGL", "-lGL", "-o", binary,
        ], check=True)
        fonts = [ui / f"assets/fonts/inter-{weight}.huifont" for weight in ("regular", "semibold")]
        fonts.append(player / "assets/hui/fonts/inter-bold.huifont")
        fixture = (ROOT / "test/ng/b11/player_test.dart").read_text()
        lines = re.findall(r"LyricLine\(text: '(.*?)', startMs: (\d+)\)", fixture)
        assert len(lines) == 7
        lyrics = build / "fixture.lrc"
        lyrics.write_text("".join("[%d:%02d]%s\n" % (*divmod(int(ms) // 1000, 60), line.replace("\\'", "'"))
                                  for line, ms in lines))
        with Image.open(ROOT / "test/ng/s3c/art/kit-arrival-2016-poster.jpg") as art:
            assert art.size == (200, 300)
            pixels = art.convert("RGBA").tobytes()
        report = {}
        music_glyphs = ["ng_shuffle", "ng_prev", "ng_pause", "ng_play", "ng_next", "ng_repeat",
                        "ng_lyrics", "ng_queue", "ng_more"]
        cases = [("mus-02-now-playing-1200.png", [], music_glyphs),
                 ("mus-03-lyrics-1200.png", [lyrics], music_glyphs)]
        cases.extend([("mus-07-speakers-1200.png", ["speakers"], []), ("mus-09-history-1200.png", ["history"], [])])
        if args.guide:
            cases.append(("liv-01-guide-1200.png", ["guide"], []))
        if args.panels or args.settings_controller:
            source = (ROOT / "ps5/native/settings_draw.hpp").read_text()
            icons = re.findall(r'"(\w+)"', source.split("icons[]={", 1)[1].split("};", 1)[0])
            assert len(icons) == 17
            cases += [
                ("set-01-root-profiles-1200.png", ["profiles"], icons),
                ("mus-05-album-1200.png", ["album"], ["speaker", "ng_play", "ng_shuffle", "ng_download", "ng_more"]),
                ("dl-01-queue-1200.png", ["downloads"], [
                    "kit-coco-2017-poster.jpg", "ted-s2e4.jpg", "ted-s2e4.jpg", "kit-coraline-2009-poster.jpg",
                ]),
            ]
        if args.settings_controller:
            # Only the controller reads the application model. The renderer
            # receives the actual projected rows and the original icon assets.
            subprocess.run([args.settings_controller.resolve(), "settings-panels"], check=True, cwd=build)
            settings = {
                1: "01-root-profiles", 3: "04-playback", 4: "06-audio-subs", 5: "09-home-sidebar",
                "video": "05-playback-video", "sound": "04-sound-output", "style": "07-subtitle-style",
                "theme": "11-theme", "custom": "12-custom-theme", "fit": "13-screen-fit",
                6: "10-appearance", 7: "15-remote-buttons", 8: "16-live-tv", 9: "20-downloads",
                10: "21-services", 11: "25-parental", 12: "14-language", 13: "27-notifications",
                14: "28-system", 15: "31-help", 16: "34-about",
            }
            cases = [case for case in cases if case[1] != ["profiles"]]
            cases.extend((f"set-{label}-1200.png", [f"set-{index}"], icons[0 if index == 1 else 1:] + (["pleazyng_compact"] if index == 16 else [])) for index, label in settings.items())
        if args.onboarding:
            for screen in ("01-welcome", "02-plex-link", "03-plex-link-expired", "04-plex-link-error",
                           "05-finding-servers", "06-server-picker", "08-quick-connect", "10-profiles", "11-pin", "12-pin-wrong"):
                name = "onb-" + screen
                icons = ["pleazyng_compact"] if int(screen[:2]) < 10 else []
                cases.append((name + "-1200.png", [name], icons))
        for name, extra, icons in cases:
            data = bytearray(pixels)
            for icon in icons:
                path = icon if icon.endswith(".jpg") else f"../icons/icon_{icon}.png"
                directory = ROOT / "test/ng/s3c/art" if icon.endswith(".jpg") else player / "assets/icons"
                with Image.open(directory / Path(path).name) as asset:
                    data += struct.pack("=96sii", path.encode(), *asset.size)
                    data += asset.convert("RGBA").tobytes()
            raw = subprocess.check_output([binary, *fonts, *extra], input=data, cwd=build,
                                          env=dict(os.environ, EGL_PLATFORM="surfaceless", LIBGL_ALWAYS_SOFTWARE="1"))
            size = (1920, 1080) if name.startswith(("set-", "onb-")) else (2400, 1350)
            capture = Image.frombytes("RGBA", size, raw)
            path = args.out / name
            capture.save(path)
            result = report[name] = compare(REFERENCE / name, path)
            if result["outcome"] in ("equal", "different"):
                with Image.open(REFERENCE / name) as expected:
                    delta = ImageChops.difference(expected.convert("RGB"), capture.convert("RGB"))
                    result["mean_absolute_rgb_error"] = sum(ImageStat.Stat(delta).mean) / (3 * 255)
                    delta.save(args.out / ("diff-" + name))
        if args.review:
            from ps5.tests.frame_review import write_review
            write_review(REFERENCE, args.out, report, args.review)
        print(json.dumps(report, indent=2))
        return int(any(row["outcome"] != "equal" for row in report.values()))


if __name__ == "__main__":
    sys.exit(main())
