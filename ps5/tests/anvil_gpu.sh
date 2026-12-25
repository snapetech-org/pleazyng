#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/include/pleazyng"
python3 -B ps5/anvil.py "$tmp"
read -ra gl <<< "$(pkg-config --cflags --libs egl gl libavutil)"
gcc -O2 -std=c11 -I"$tmp/include/pleazyng" $(pkg-config --cflags libavutil) \
  -c ps5/tests/anvil_playback.c -o "$tmp/playback.o"
c++ -std=c++17 -O2 -Wall -Wextra -Werror -I"$tmp/include/pleazyng" \
  ps5/tests/anvil_gpu.cpp "$tmp/playback.o" "${gl[@]}" -o "$tmp/anvil-gpu"
"$tmp/anvil-gpu" ps5/shaders/anvil.comp "$tmp/assets/pleazyng/anvil-s.bin" "$tmp/assets/pleazyng/anvil-m.bin"
