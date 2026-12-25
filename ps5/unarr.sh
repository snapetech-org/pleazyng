#!/usr/bin/env bash
# Build just the RAR and 7z readers with their bundled portable codecs.
set -euo pipefail
root=$(realpath "$1")
out=$(realpath -m "$2")
mkdir -p "$out"
cd "$root"
sed -e 's/@unarr_VERSION_MAJOR@/1/g' -e 's/@unarr_VERSION_MINOR@/2/g' -e 's/@unarr_VERSION_PATCH@/2/g' \
    -e 's/@unarr_VERSION@/1.2.2/g' unarr.h.in >"$out/unarr.h"
objects=()
for file in common/{conv,crc32,stream,unarr}.c rar/*.c _7z/_7z.c lzmasdk/*.c; do
    obj="$out/$(basename "$file" .c).o"
    "${CC:-cc}" -std=gnu11 -O2 -I"$out" -I. -fPIC -ffunction-sections -fdata-sections \
        -DHAVE_7Z -DZ7_PPMD_SUPPORT -DNDEBUG -c "$file" -o "$obj"
    objects+=("$obj")
done
"${AR:-ar}" rcs "$out/libunarr.a" "${objects[@]}"
