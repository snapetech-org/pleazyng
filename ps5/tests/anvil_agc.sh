#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Use the same pinned runtime checkout as the offline shader compiler.
set -euo pipefail
if [[ $# != 2 && $# != 3 ]]; then
    echo "Usage: $0 OPENAGC_SOURCE SHADER_DIRECTORY [VALIDATED_REFLECTION]" >&2
    exit 2
fi
extra=()
if [[ $# == 3 ]]; then
    [[ ! -e "$3" && ! -L "$3" ]]
    extra+=("$(realpath -m "$3")")
fi
runtime=$(realpath "$1")
artifacts=$(realpath "$2")
cd "$(dirname "$0")/../.."
revision=$(awk '$1=="checkout" && $2=="OpenAGC/OpenAGC" {print $3}' ps5/build_anvil_psbc.sh)
[[ -n "$revision" && $(git -C "$runtime" rev-parse HEAD) == "$revision" ]]
git -C "$runtime" diff --quiet HEAD --
(cd "$artifacts" && sha256sum -c SHA256SUMS)
[[ $(sha256sum ps5/shaders/anvil.comp | cut -d' ' -f1) == $(awk '$2=="anvil.comp"{print $1}' "$artifacts/build-inputs.sha256") ]]
tmp=$(mktemp -d)
trap 'rm -r -- "$tmp"' EXIT
cmake -S "$runtime" -B "$tmp/build" -DOPENAGC_PLATFORM=generic -DOPENAGC_BUILD_TESTS=OFF -DCMAKE_BUILD_TYPE=Release
cmake --build "$tmp/build" -j "${PLZ_PSBC_JOBS:-4}"
mkdir -p "$tmp/include/pleazyng"
python3 -B ps5/anvil.py "$tmp"
clang++ -O2 -std=c++17 -I"$runtime/include" -I"$artifacts" -I"$tmp/include/pleazyng" \
    ps5/tests/anvil_agc.cpp "$tmp/build/libopenagc.a" -lm -pthread -o "$tmp/dispatch"
"$tmp/dispatch" "$artifacts/anvil.sb" "$tmp"/assets/pleazyng/anvil-{s,m}.bin "${extra[@]}"
