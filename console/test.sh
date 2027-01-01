#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
# Host tests share the measured console capability model and both probe
# logic paths, so CI verifies the platform decisions without the SDKs.
cpp="g++ -std=c++17 -Wall -Wextra -Werror -pedantic"
cc -std=c11 -Wall -Wextra -Werror -pedantic console/tests/encoder_session.c -o "$tmp/encoder-session"
"$tmp/encoder-session"
$cpp -Iconsole/common console/tests/console_caps.cpp console/common/console_caps.cpp -o "$tmp/caps"
"$tmp/caps"
$cpp -Iconsole/common -Iconsole/xbox -Iconsole/switch2 console/tests/probes.cpp \
    console/common/console_caps.cpp -o "$tmp/probes"
"$tmp/probes"
cc -std=c11 -Wall -Wextra -Werror -pedantic -Iconsole/common console/tests/record_hls.c -o "$tmp/hls"
"$tmp/hls"
$cpp -x c++ -Iconsole/common console/tests/record_hls.c -o "$tmp/hls-cpp"
"$tmp/hls-cpp"
cc -std=c11 -Wall -Wextra -Werror -pedantic -Iconsole/common console/tests/switch_record.c -o "$tmp/switch-record"
(cd "$tmp" && ./switch-record)
# Host builds of the two probe programs themselves.
$cpp -Iconsole/common -Iconsole/switch2 console/switch2/switch2_probe.cpp \
    console/common/console_caps.cpp -o "$tmp/switch2-probe"
"$tmp/switch2-probe" >/dev/null
$cpp -Iconsole/common -Iconsole/xbox console/xbox/xbox_probe.cpp \
    console/common/console_caps.cpp -o "$tmp/xbox-probe"
"$tmp/xbox-probe" >/dev/null
# The Switch 2 Makefile's host target must stay intact for a devkit build.
make -n -C console/switch2 host >/dev/null
bash -n console/switch2/build.sh
cc -std=c11 -Wall -Wextra -Werror -pedantic -Iconsole/switch2 console/tests/fel_policy.c -o "$tmp/fel-policy"
"$tmp/fel-policy"
cc -std=c11 -Wall -Wextra -Werror -pedantic -Iconsole/common console/tests/motion_pacing.c -o "$tmp/motion-pacing"
"$tmp/motion-pacing"
cc -std=c11 -Wall -Wextra -Werror -pedantic -Iconsole/switch2 console/tests/pane_budget.c -o "$tmp/pane-budget"
"$tmp/pane-budget"
cc -std=c11 -Wall -Wextra -Werror -pedantic -Iconsole/switch2 console/tests/hdr_policy.c -lm -o "$tmp/hdr-policy"
"$tmp/hdr-policy"
cc -std=c11 -Wall -Wextra -Werror -pedantic console/tests/native_hdr.c -lm -o "$tmp/native-hdr"
(cd "$tmp" && ./native-hdr)
cc -std=c11 -Wall -Wextra -Werror -pedantic console/tests/pane_output.c -o "$tmp/pane-output"
"$tmp/pane-output"
cc -std=c11 -Wall -Wextra -Werror -pedantic console/tests/grid_stats.c -o "$tmp/grid-stats"
"$tmp/grid-stats" > "$tmp/grid.json"
python3 - "$tmp/grid.json" <<'GRID'
import json,sys
with open(sys.argv[1]) as report:
    grid=json.load(report)
assert grid["session"]==12345 and grid["audioPane"]==3 and [p["index"] for p in grid["panes"]]==[0,3]
assert grid["panes"][0]["fel"]==89 and grid["panes"][1]["midpointMisses"]==2
assert grid["hdrGridSwaps"]==120 and grid["hdrGridLongestGapMs"]==42
assert grid["hdrSwaps"]==215 and grid["hdrSwapFailures"]==0
assert grid["panes"][0]["hevcSoftware"]==90 and grid["panes"][0]["nativeHdr"]==89
assert grid["panes"][1]["hevcHardware"]==100 and grid["panes"][1]["hdrFallbacks"]==1
GRID
cc -std=c11 -Wall -Wextra -Werror -pedantic -Iconsole/common console/tests/measure.c -o "$tmp/measure"
"$tmp/measure" > "$tmp/windows.jsonl"
python3 -B - "$tmp/windows.jsonl" <<'WINDOWS'
import json, sys
from scripts.qa import hardware
with open(sys.argv[1]) as reports:
    single, grid, panes, stalled, delayed = map(json.loads, reports)
assert not hardware.soak(single, "hevc")
assert single["sampledPictures"] == [43440, 0, 0, 0]
assert not hardware.check_grid(panes, grid, require=["hevcHardware"])
assert grid["sampledPictures"] == stalled["sampledPictures"] == [43200]*4
assert stalled["pictureStalls"] == [0, 0, 1, 0]
assert any("pane 3 source picture gap" in issue for issue in hardware.check_grid(delayed, stalled))
print("Simulated 30-minute HEVC and grid reports passed. Pane 3 catch-up stall detected.")
WINDOWS
bash -n console/release.sh
g++ -std=c++20 -Wall -Wextra -Werror -c console/xbox/test.cpp -o "$tmp/xbox-routes.o"
$cpp -pthread console/tests/picture_stats.cpp -o "$tmp/picture-stats"
"$tmp/picture-stats"
$cpp -pthread console/xbox/soak_test.cpp -o "$tmp/xbox-soak"
"$tmp/xbox-soak" > "$tmp/xbox.jsonl"
python3 -B - "$tmp/xbox.jsonl" <<'XBOX'
import json, sys
from scripts.qa import hardware
with open(sys.argv[1]) as reports:
    fel, neural, grid, stalled, clock, dv = map(json.loads, reports)
for report, route in zip((fel, neural, grid, clock, dv), ("fel", "neural", "grid", "grid-clock", "dv-clock")):
    assert not hardware.soak(report, route) and not report["breaks"]
assert grid["sampledPictures"] == stalled["sampledPictures"] == [43200]*4
assert stalled["pictureStalls"] == [0, 0, 0, 1] and hardware.soak(stalled, "grid")
assert not any(clock["sampledPictures"] + dv["sampledPictures"])
print("Xbox embedded cadence, stall, system grid and Dolby Vision clock checks passed")
XBOX
echo "console capability probes passed host checks"
python3 - "$tmp" <<'PY'
import pathlib,sys,zipfile
root=pathlib.Path(sys.argv[1])
with zipfile.ZipFile(root/"test.epub","w",zipfile.ZIP_DEFLATED) as z:
    z.writestr("OPS/a.xhtml","Second")
    z.writestr("OPS/b.xhtml","<head><title>Hidden</title></head><p>One &amp; two</p>")
    z.writestr("OPS/content.opf",'<manifest><item id="a" href="a.xhtml"/><item href="b.xhtml" id="b"/></manifest><spine><itemref idref="b"/><itemref idref="a"/></spine>')
with zipfile.ZipFile(root/"test.cbz","w") as z:
    z.writestr("10.jpg","page10")
    z.writestr("2.png","page2")
PY
cc -std=c11 -O2 -pedantic -Wall -Wextra -Werror -Iconsole/common -Ips5/native console/tests/clients.c -lz -o "$tmp/clients"
"$tmp/clients" "$tmp/test.epub" "$tmp/test.cbz"
cc -std=c11 -O2 -Wall -Wextra -Werror -pedantic -Iconsole/common console/tests/game_shelf.c -o "$tmp/shelf"
"$tmp/shelf" "$tmp/saved.games"
g++ -x c++ -std=c++17 -O2 -Wall -Wextra -Werror -pedantic -Iconsole/common console/tests/game_shelf.c -o "$tmp/shelf-cpp"
"$tmp/shelf-cpp" "$tmp/cpp.games"
# Compile the reference separately to compare the dispatched C and C++ paths.
midpoint=(-O3 -Wall -Wextra -Werror -pedantic -Iconsole/common -Ips5/native console/tests/midpoint.c)
cc -std=c11 "${midpoint[@]}" -DPLZ_MIDPOINT_SCALAR -c -o "$tmp/reference.o"
cc -std=c11 "${midpoint[@]}" "$tmp/reference.o" -o "$tmp/midpoint"
"$tmp/midpoint"
g++ -x c++ -std=c++17 "${midpoint[@]}" -x none "$tmp/reference.o" -o "$tmp/midpoint-cpp"
"$tmp/midpoint-cpp"

# Exercise the native Xbox worker implementation and the no-exceptions
# pthread adapter linked by the Switch 2 edition.
pool=(-std=c++17 -O3 -Wall -Wextra -Werror -pedantic -Iconsole/common -Ips5/native -pthread console/tests/motion_pool.cpp)
g++ "${pool[@]}" -o "$tmp/workers"
"$tmp/workers" "$@"
g++ "${pool[@]}" -fno-exceptions -fno-rtti -DPLZ_POSIX_MOTION console/switch2/motion_pool.cpp -o "$tmp/workers-posix"
"$tmp/workers-posix"
