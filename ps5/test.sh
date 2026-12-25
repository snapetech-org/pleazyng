#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
g++ -std=c++17 -Wall -Wextra -Werror -pedantic ps5/tests/home.cpp -o "$tmp/home"
"$tmp/home"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic ps5/tests/video_textures.cpp -o "$tmp/video-textures"
"$tmp/video-textures"
python3 -B -c 'from pathlib import Path; import sys, ps5.tv; ps5.tv.generate(Path(sys.argv[1]))' "$tmp/tv_tokens.hpp"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -I"$tmp" ps5/tests/card_focus.cpp -o "$tmp/card-focus"
"$tmp/card-focus"
python3 -B -m unittest discover -s ps5/tests -v
bash -n ps5/build.sh
bash ps5/tests/reader.sh
