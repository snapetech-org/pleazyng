#!/usr/bin/env bash
# Linux on PS5 only. Use the normal Linux library setup and hardware probing.
set -euo pipefail
dir=$(dirname "$(readlink -f -- "$0")")
if [[ $(uname -s) != Linux || $(uname -m) != x86_64 ]]; then
    echo "Pleazyng for PS5 Linux needs the x86-64 Linux bundle." >&2
    exit 1
fi
if [[ ! -x "$dir/pleazyng.sh" || ! -x "$dir/pleazyng" ]]; then
    echo "Keep pleazyng-ps5.sh inside the extracted Pleazyng Linux x64 folder." >&2
    exit 1
fi
export PLEAZYNG_PS5_LINUX=1
exec "$dir/pleazyng.sh" "$@"
