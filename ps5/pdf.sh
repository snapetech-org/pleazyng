#!/usr/bin/env bash
# Keep wasm3's checked, metered interpreter. No native WASI bindings, JIT,
# signal handlers or virtual address reservations are required on the console.
set -euo pipefail
src=$(realpath "$1/source")
host=$(realpath "$3")
out=$(realpath -m "$2")
mkdir -p "$out"
cd "$out"
objects=()
for unit in bind code compile core deterministic env exec function info module parse snapshot validate xxh64 pdf_host; do
    source="$src/m3_$unit.c"
    if [[ $unit == pdf_host ]]; then source=$host; fi
    "${CC:-cc}" -std=gnu11 -O2 -fno-strict-aliasing -fPIC -ffunction-sections -fdata-sections \
        -Dd_m3HasPosixHost=0 -Dd_m3GuardedMemory=0 -Dd_m3HasSnapshots=0 \
        -Dd_m3MaxNativeStack=393216 -DNDEBUG -I"$src" -c "$source" -o "m3_$unit.o"
    objects+=("m3_$unit.o")
done
"${AR:-ar}" rcs libreader.a "${objects[@]}"
cp "$src/wasm3.h" "$src/wasm3_defs.h" .
