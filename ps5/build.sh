#!/usr/bin/env bash
# Run in a fresh Linux x64 work directory. No console, key or service credential is used.
set -euo pipefail
cd "$(dirname "$0")/.."
export PYTHONDONTWRITEBYTECODE=1
version=$1
out=$(realpath -m "$2")
sha=$(git rev-parse HEAD)
field() { python3 -c 'import json,sys; print(json.load(open("ps5/lock.json"))[sys.argv[1]])' "$1"; }
pdf_field() { python3 -c 'import json,sys; print(json.load(open("ps5/lock.json"))["pdf"][sys.argv[1]])' "$1"; }
python3 -c 'from ps5.prepare import content_version; import sys; content_version(sys.argv[1])' "$version"
for tool in docker git curl convert python3 g++; do command -v "$tool" > /dev/null; done
python3 -B ps5/check_title.py
[[ $(uname -m) == x86_64 && $(uname -s) == Linux ]] || exit 1
mkdir -p "$out"
[[ -z $(ls -A "$out") ]] || { echo 'PS5 output must be empty' >&2; exit 1; }
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
tree="$scratch/player"
git init -q "$tree"
git -C "$tree" fetch --depth=1 --no-tags "$(field engine)" "$(field revision)"
git -C "$tree" checkout -q --detach FETCH_HEAD
[[ $(git -C "$tree" config -f .gitmodules --get submodule.third_party/ps5-homebrew-ui.url) == "$(field ui)" ]]
git -C "$tree" submodule update --init --depth=1 -- third_party/ps5-homebrew-ui
python3 ps5/prepare.py "$tree" "$version"
# Pin both the host fixture decoder and the console decoder to the same tree.
git init -q "$scratch/unarr"
git -C "$scratch/unarr" fetch --depth=1 --no-tags "$(field unarr)" "$(field unarr_revision)"
[[ $(git -C "$scratch/unarr" rev-parse FETCH_HEAD) == "$(field unarr_revision)" ]]
mkdir -p "$tree/third_party/unarr"
git -C "$scratch/unarr" archive FETCH_HEAD -- _7z common rar lzmasdk unarr.h.in AUTHORS COPYING README.md |
  tar -x -C "$tree/third_party/unarr"
# 7z may need an entire solid folder even for a single page. Bound each SDK
# allocation before unpacking. The source bundle includes this modification.
decoder="$tree/third_party/unarr/_7z/_7z.c"
grep -Fq '(void)self; return malloc(size);' "$decoder"
sed -i 's/(void)self; return malloc(size);/(void)self; return size > (128u << 20) ? NULL : malloc(size);/' "$decoder"
cp ps5/unarr.sh "$tree/scripts/pleazyng-unarr.sh"
for notice in COPYING AUTHORS; do
  cp "$tree/third_party/unarr/$notice" "$tree/projects/evoplayer/assets/licenses/pleazyng/unarr-$notice"
done
# Use the same local-only PDFium module in host tests and on console.
assets="$tree/projects/evoplayer/assets"
# Compile in isolation from the app's SDK. Keep the offline compiler and
# generic command validator out of the executable and the install image.
(
    trap 'rm -rf -- "$scratch/compiler" "$scratch/gfx1013"' EXIT
    export PLZ_PSBC_JOBS="${PLZ_PSBC_JOBS:-4}"
    bash ps5/build_anvil_psbc.sh "$scratch/compiler"
    bash ps5/compile_anvil_agc.sh "$scratch/compiler/openagc-psbc/psbc" "$scratch/gfx1013"
    bash ps5/tests/anvil_agc.sh "$scratch/compiler/OpenAGC" "$scratch/gfx1013" "$scratch/gfx1013/anvil.reflection"
    cp "$scratch/gfx1013"/{anvil.sb,anvil.reflection} "$assets/pleazyng/"
    cp "$scratch/compiler/OpenAGC/LICENSE" "$assets/licenses/pleazyng/OpenAGC-LICENSE"
    (cd "$assets/pleazyng" && sha256sum anvil.sb anvil.reflection anvil-s.bin anvil-m.bin > anvil.sha256)
)
git init -q "$scratch/wasm3"
git -C "$scratch/wasm3" fetch --depth=1 --no-tags "$(pdf_field engine)" "$(pdf_field revision)"
[[ $(git -C "$scratch/wasm3" rev-parse FETCH_HEAD) == "$(pdf_field revision)" ]]
mkdir -p "$tree/third_party/wasm3"
git -C "$scratch/wasm3" archive FETCH_HEAD -- source LICENSE | tar -x -C "$tree/third_party/wasm3"
git init -q "$scratch/pdfium"
git -C "$scratch/pdfium" fetch --depth=1 --no-tags "$(pdf_field module)" "$(pdf_field module_revision)"
[[ $(git -C "$scratch/pdfium" rev-parse FETCH_HEAD) == "$(pdf_field module_revision)" ]]
git -C "$scratch/pdfium" show FETCH_HEAD:src/vendor/pdfium.wasm > "$assets/pleazyng/pdfium.wasm"
echo "$(pdf_field sha256)  $assets/pleazyng/pdfium.wasm" | sha256sum --check -
for file in LICENSE.md THIRD_PARTY_NOTICES.md; do
  git -C "$scratch/pdfium" show "FETCH_HEAD:$file" > "$assets/licenses/pleazyng/pdfium-$file"
done
cp "$tree/third_party/wasm3/LICENSE" "$assets/licenses/pleazyng/wasm3-LICENSE"
cp ps5/pdf.sh "$tree/scripts/pleazyng-pdf.sh"
cp ps5/pdf_host.c "$tree/scripts/pleazyng-pdf-host.c"
mkdir -p "$tree/scripts/pleazyng-direct"
cp ps5/{direct.sh,direct.cpp,direct_pad.cpp,steam.inc} "$tree/scripts/pleazyng-direct/"
python3 -B ps5/streaming.py "$tree"
bash ps5/tests/controller.sh "$tree/projects/evoplayer"
grep -Fxq "ARG PS5_SDK_VERSION=$(field sdk)" "$tree/Dockerfile"
grep -Fxq "ARG PACBREW_VERSION=$(field pacbrew)" "$tree/Dockerfile"
grep -Fq "$(field mkpfs)" "$tree/scripts/setup-pfs-tool.sh"
ffmpeg="ffmpeg-$(field ffmpeg).tar.xz"
mkdir -p "$tree/third_party/ffmpeg"
curl -fsSL --retry 4 --proto '=https' "https://ffmpeg.org/releases/$ffmpeg" -o "$tree/third_party/ffmpeg/$ffmpeg"
python3 ps5/release.py source "$out" "$version" "$sha" --tree "$tree"
image="pleazyng-ps5:$(field revision)"
docker build --tag "$image" --build-arg USER_UID="$(id -u)" --build-arg USER_GID="$(id -g)" "$tree"
docker run --rm -v "$tree:/workspace" -w /workspace -e TITLE_ID="$(field title)" "$image" bash -lc '
  set -euo pipefail
  ./scripts/build-ffmpeg.sh --profile minimal --install
  ./scripts/package-app.sh --ffpfsc --zip 2>&1 | tee output-ps5.log
  grep -Fq "ffpfsc: " output-ps5.log
  test -s "output/app/$TITLE_ID.ffpfsc"
  test -s "output/app/$TITLE_ID.zip"
  file output/app/.build/eboot.elf | grep "ELF 64-bit LSB.*x86-64"
  llvm-readelf -l output/app/.build/eboot.elf > program-headers.txt
  if grep -q /lib64/ld-linux program-headers.txt; then exit 1; fi
  output/app/.build/host/ps5-native-tool self --inspect --file "output/app/$TITLE_ID/eboot.bin" | grep "integrity: valid"
'
python3 ps5/release.py collect "$out" "$version" "$sha" --tree "$tree"
