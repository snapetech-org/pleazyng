#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build an offline gfx1013 compute artifact for hardware qualification.
set -euo pipefail
if [[ $# != 2 ]]; then
    echo 'Usage: compile_anvil_agc.sh PSBC OUTPUT_DIRECTORY' >&2
    exit 2
fi
compiler=$(realpath "$1")
out=$(realpath -m "$2")
cd "$(dirname "$0")/.."
if [[ -e "$out" ]]; then
    echo 'Choose a new output directory for the matched shader and reflection' >&2
    exit 2
fi
parent=$(dirname "$out")
mkdir -p "$parent"
tmp=$(mktemp -d "$parent/.anvil-agc.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
glslangValidator -V --target-env vulkan1.1 -DPLZ_VULKAN=1 \
    -o "$tmp/anvil.spv" ps5/shaders/anvil.comp
spirv-val --target-env vulkan1.1 "$tmp/anvil.spv"
"$compiler" -f "$tmp/anvil.spv" -s compute -o "$tmp/anvil.sb" \
    --reflection-header "$tmp/anvil_reflection.h" --reflection-symbol pleazyng_anvil_reflection \
    --descriptor-binding 0:0:storage-buffer:1 --descriptor-binding 0:1:storage-buffer:1 \
    --descriptor-binding 0:2:storage-buffer:1 --descriptor-binding 0:3:storage-buffer:1 \
    --push-constant-size 48
test -s "$tmp/anvil.sb"
test -s "$tmp/anvil_reflection.h"
sha256sum ps5/shaders/anvil.comp "$compiler" | awk 'NR==1 {print $1,"anvil.comp"} NR==2 {print $1,"psbc"}' >"$tmp/build-inputs.sha256"
(cd "$tmp" && sha256sum anvil.spv anvil.sb anvil_reflection.h > SHA256SUMS)
mv -T -- "$tmp" "$out"
