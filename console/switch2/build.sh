#!/usr/bin/env bash
set -euo pipefail
version=$1
out=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out"
fetch_source() {
  local repo=$1 dir=$2 sha
  sha=$(python3 -c 'import sys,json;print(json.load(open("console/switch2/lock.json"))[sys.argv[1]])' "$dir")
  [[ "$sha" =~ ^[a-f0-9]{40}$ ]]
  git init -q "$work/$dir"
  git -C "$work/$dir" fetch -q --depth=1 "https://github.com/$repo.git" "$sha"
  git -C "$work/$dir" checkout -q --detach "$sha"
  test "$(git -C "$work/$dir" rev-parse HEAD)" = "$sha"
  rm -rf "$work/$dir/.git"
}
fetch_source mizuiroame/kaivideo player
fetch_source ouncebrew/ounce-devkit devkit
fetch_source DaveGamble/cJSON cjson
app=$work/player
python3 -B console/switch2/prepare.py "$app" "$work/cjson"
if pkg-config --exists jansson; then
  bash console/tests/switch_sessions.sh "$app/source"
else
  echo "Switch 2 session fixture skipped (host Jansson headers unavailable)"
fi
if pkg-config --exists libavformat && command -v ffmpeg >/dev/null && ffmpeg -hide_banner -encoders 2>/dev/null | grep -w libx265 >/dev/null; then
  bash console/tests/hevc_service.sh "$app/source"
else
  echo "HEVC startup simulation needs FFmpeg with libx265 and libavformat headers"
fi
cc -std=c11 -Wall -Wextra -Werror -DPLZ_POD_TEST -I"$app/source" console/tests/podcast_test.c \
  "$app/source/xmlread.c" -lcurl -pthread -o "$work/test-podcast"
python3 console/tests/podcast.py "$work/test-podcast"
# Exercise the same protocol, timing and WebSocket implementation over loopback TLS.
# The fixture's custom CA and relay are available only in this host test executable.
cc -c "$app/source/cJSON.c" -o "$work/cjson.o"
g++ -std=c++17 -Wall -Wextra -Werror -fno-rtti -fno-exceptions -DPLZ_RELAY_TEST \
  -I"$app/source" "$app/source/party_port.cpp" console/tests/party.cpp "$work/cjson.o" \
  -pthread -lcurl -lcrypto -o "$work/test-room"
/usr/bin/python3 console/tests/party_relay.py "$work/test-room"
cc -std=c11 -Wall -Wextra -I"$app/source" console/video/test.c -o "$work/fel-test" \
  $(pkg-config --cflags --libs libavcodec libavutil) -lm
"$work/fel-test"
if cc -std=c11 -O1 -g -fsanitize=address,undefined -Wall -Wextra -I"$app/source" \
    console/video/test.c $(pkg-config --cflags --libs libavcodec libavutil) -lm \
    -o "$work/fel-test-sanitize" 2>/dev/null; then
  ASAN_OPTIONS=detect_leaks=0 "$work/fel-test-sanitize"
fi
python3 - "$app/source/gfx_gl.c" "$app/source/hdr_output.c" "$work" <<'PY'
import ast, pathlib, re, sys
source = pathlib.Path(sys.argv[1]).read_text()
literals = source.split('const char *const VIDEO_HDR_FRAGMENT_SHADER =', 1)[1].split('// A video program', 1)[0]
shader = ''.join(ast.literal_eval(line.split('//')[0].strip().rstrip(';')) for line in literals.splitlines() if line.strip().startswith('"'))
out = pathlib.Path(sys.argv[3])
(out / 'hdr.frag').write_text(shader)
native = pathlib.Path(sys.argv[2]).read_text()
def strings_between(start, end):
    part = native.split(start, 1)[1].split(end, 1)[0]
    return ''.join(ast.literal_eval(x) for x in re.findall(r'"(?:\\.|[^"\\])*"', part))
(out / 'hdrout.vert').write_text(strings_between('const char *const HDR_VERTEX_SHADER =', 'static const char *const HDR_FRAGMENT_HEAD'))
(out / 'hdrout.frag').write_text(
    strings_between('const char *const HDR_FRAGMENT_HEAD =', 'static const char *const HDR_FRAGMENT_TAIL') +
    strings_between('const char *const HDR_FRAGMENT_TAIL =', 'typedef struct {'))
PY
glslangValidator "$work/hdr.frag" "$work/hdrout.vert" "$work/hdrout.frag"
if pkg-config --exists egl glesv2; then
  cc -std=c11 -Wall -Wextra -Werror -I"$app/source" console/tests/hdr_gles.c "$app/source/hdr_output.c" \
    $(pkg-config --cflags --libs egl glesv2) -lm -o "$work/test-hdr-gles"
  EGL_PLATFORM=surfaceless LIBGL_ALWAYS_SOFTWARE=1 "$work/test-hdr-gles"
else
  echo "Skipping HDR pixel readback (install EGL and GLES development packages)"
fi
grep -Fq -- '-Wl,--wrap=gsvCreateImage' "$app/Makefile"
grep -Fq -- '-Wl,--wrap=vi2PresentLayer' "$app/Makefile"
convert assets/branding/pleazyng-approved.png -background '#101218' -alpha remove -alpha off \
  -resize '256x256!' -strip -interlace none -quality 94 "$app/icon.jpg"
convert assets/branding/pleazyng-approved.png -resize '144x144!' -strip "PNG32:$app/data/about_icon.png"
mkdir -p "$work/pleazyng/ps5/native"
cp LICENSE "$work/pleazyng/"
mkdir -p "$work/pleazyng/console"
cp -r console/{common,direct,switch2,video,tests} "$work/pleazyng/console/"
cp ps5/native/{dv_base.h,encoder_session.h,fel.hpp,motion_weights.hpp,party.hpp,party_socket.hpp} "$work/pleazyng/ps5/native/"
mkdir -p "$work/pleazyng/native/games" "$work/pleazyng/scripts/games"
cp -r native/games/{moonlight,steam} "$work/pleazyng/native/games/"
mkdir -p "$work/pleazyng/native/video"
cp native/video/video_viewport.h "$work/pleazyng/native/video/"
cp -r scripts/games/{patches,prepare_steam.py} "$work/pleazyng/scripts/games/"
cp games-native.lock.json "$work/pleazyng/"
python3 console/direct/prepare.py "$work/direct-deps"
# libounce owns network initialization and has no POSIX sigaction. Use
# Moonlight's already-initialized path on this target only.
sockets="$work/direct-deps/moonlight-common/src/PlatformSockets.c"
grep -Fq 'return 0; // already initialized' "$sockets"
sed -i '/^#elif defined(__vita__) || defined(__WIIU__) || defined(__3DS__)$/s/$/ || defined(__SWITCH2__)/' "$sockets"
grep -Fq 'defined(__3DS__) || defined(__SWITCH2__)' "$sockets"
cp console/direct/client.h "$app/source/direct_client.h"
sed -i '0,/^LIBS[[:space:]]*:=/s//LIBS := $(TOPDIR)\/libdirect.a /' "$app/Makefile"
cp console/switch2/NOTICE "$app/NOTICE.pleazyng"
# Include the exact modified player, attribution, build recipes, toolchain
# references and the source of every Pleazyng component linked into the NRO.
sed -i -E 's/^TARGET[[:space:]]*:=.*/TARGET := pleazyng-switch2/;s/^APP_TITLE[[:space:]]*:=.*/APP_TITLE := Pleazyng/;s/^APP_AUTHOR[[:space:]]*:=.*/APP_AUTHOR := Snape Technologies/;s/^APP_VERSION[[:space:]]*:=.*/APP_VERSION := '"$version"'/' "$app/Makefile"
sed -i 's/glslang-tools curl ca-certificates/glslang-tools curl ca-certificates cmake python3/' "$work/devkit/Dockerfile"
# The pinned base image already contains devkitA64 r29.2 (GCC 15.2) and every
# devkitPro dependency of the [ounce] packages. Do not sync pkg.devkitpro.org
# during the build: it is unnecessary and makes an otherwise reproducible
# build depend on that service being reachable.
python3 - "$work/devkit/Dockerfile" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
text = path.read_text()
old = """RUN dkp-pacman -Sy --noconfirm devkitA64 && \\
    /opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcc --version | head -n 1
"""
new = """RUN set -eu; \\
    gccver=$(/opt/devkitpro/devkitA64/bin/aarch64-none-elf-gcc -dumpfullversion); \\
    echo "devkitA64 GCC $gccver"; \\
    awk -F. -v v="$gccver" 'BEGIN { split(v,p,"."); exit !(p[1]+0>15 || (p[1]+0==15 && p[2]+0>=2)) }'; \\
    sed -i -E -e 's@^(Server = https://pkg\\.devkitpro\\.org.*)@# disabled for the pinned image: \\1@' \\
        -e '/^\\[dkp-libs\\]/d' -e '/^\\[dkp-linux\\]/d' /opt/devkitpro/pacman/etc/pacman.conf; \\
    ! grep -Eq '^(Server = https://pkg\\.devkitpro\\.org|\\[dkp-)' /opt/devkitpro/pacman/etc/pacman.conf
"""
if old not in text:
    raise SystemExit("pinned devkit Dockerfile changed; review the toolchain update step")
path.write_text(text.replace(old, new, 1))
PY
tar -C "$work" -czf "$out/pleazyng-switch2-source.tar.gz" player devkit pleazyng direct-deps
docker build -t ounce-devkit:latest "$work/devkit"
docker run --rm --user "$(id -u):$(id -g)" --network none -v "$work:/work" -w /work/pleazyng \
  ounce-devkit:latest bash console/switch2/direct-build.sh
docker build -t kaivideo-devkit:before-smb "$app/ffmpeg"
docker build -t pleazyng-switch2:build "$app/smb"
docker run --rm --user "$(id -u):$(id -g)" --network none -v "$app:/build/kaivideo" -w /build/kaivideo \
  pleazyng-switch2:build make -j2
install -m644 "$app/pleazyng-switch2.nro" "$out/"
