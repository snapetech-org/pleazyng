#!/usr/bin/env bash
set -euo pipefail
src=$(realpath "$1")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cc -std=gnu11 -O1 -Wall -Wextra -ffunction-sections -fdata-sections -Wl,--gc-sections \
  -I"$src" "$(dirname "$0")/switch_sessions.c" "$src/jellyfin.c" -ljansson -lm -pthread -o "$tmp/sessions"
"$tmp/sessions"
