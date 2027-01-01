#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
player=$(realpath "$1")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -I"$player/addons/include" \
    ps5/tests/video_choice.cpp -lcrypto -o "$tmp/video-choice"
"$tmp/video-choice"
gcc -std=gnu11 -O2 -pthread -ffunction-sections -fdata-sections -Wl,--gc-sections \
  -I"$player/pp/include" -I"$player/include" -I"$player/media/include" \
  ps5/tests/frame_step.c "$player/pp/src/pp_playback.c" "$player/pp/src/pp_clock.c" -o "$tmp/frame-step"
"$tmp/frame-step"
gcc -std=gnu11 -O2 -Wall -Wextra -Werror -I"$player/include" -I"$player/media/include" \
    ps5/tests/subtitle_order.c "$player/media/src/evo_langpref.c" -o "$tmp/subtitle-order"
"$tmp/subtitle-order"
g++ -std=c++17 -O2 -Wall -Wextra -Werror -I"$player/core/include" \
    ps5/tests/stream_shortcuts.cpp -o "$tmp/stream-shortcuts"
"$tmp/stream-shortcuts"
g++ -std=c++17 -O2 -Wall -Wextra -Werror -pthread -I"$player/addons/include" -Iconsole/common \
    ps5/tests/recording.cpp -lssl -lcrypto -o "$tmp/recording"
python3 ps5/tests/recording.py "$tmp/recording"
read -ra media <<< "$(pkg-config --cflags --libs libxml-2.0 libavformat libavcodec libavutil libswscale libswresample zlib)"
gcc -std=gnu11 -O2 -pthread -ffunction-sections -fdata-sections -Wl,--gc-sections \
    -I"$player/media/include" -I"$player/pp/include" -I"$player/include" \
    ps5/tests/subtitle_loader.c "$player/media/src/evo_subtitle.c" "$player/media/src/evo_charset.c" \
    "${media[@]}" -lm -o "$tmp/subtitle-loader"
"$tmp/subtitle-loader" "$tmp/subtitles.srt"
g++ -std=c++17 -O2 ps5/tests/rgba10.cpp "${media[@]}" -o "$tmp/rgba10"
"$tmp/rgba10"
gcc -std=c11 -O2 -pthread -I"$player/media/include" -I"$player/pp/include" -I"$player/include" \
    -c ps5/tests/pane_decoder.c "${media[@]}" -o "$tmp/pane.o"
g++ -std=c++20 -O2 -pthread -DPLZ_NATIVE_PANE -ffunction-sections -fdata-sections -Wl,--gc-sections \
    -I"$player/../../third_party/ps5-homebrew-ui/src" -I"$player/ui_kit/include" \
    -I"$player/media/include" -I"$player/include" -I"$player/pp/include" \
    ps5/tests/gpu_alloc.cpp "$tmp/pane.o" "$player/ui_kit/src/hui_agc_batch.cpp" "${media[@]}" -o "$tmp/gpu-alloc"
export PLEAZYNG_REQUIRE_NO_DROPS=1
"$tmp/gpu-alloc"
for color in red blue yellow green; do
  ffmpeg -nostdin -v error -f lavfi -i "color=$color:s=3840x2160:r=24" -f lavfi -i "sine=frequency=440:sample_rate=48000" \
    -t 6 -vf "drawbox=x=64:y=64:w=240:h=180:color=white:t=fill:enable=lt(mod(n\,24)\,12)" \
    -c:a aac -c:v libx264 -preset ultrafast -threads 2 -pix_fmt yuv420p "$tmp/uhd-$color.mp4"
done
"$tmp/gpu-alloc" "$tmp"/uhd-{red,blue,yellow,green}.mp4
"$tmp/gpu-alloc" "$tmp/uhd-red.mp4"
# Motion, reordered pictures and Main10 exercise the frame-threaded path.
# Use four separate demuxers, decoders and texture rings.
ffmpeg -nostdin -v error -f lavfi -i 'testsrc2=s=3840x2160:r=24' -f lavfi -i 'sine=frequency=440:sample_rate=48000' \
    -t 6 -c:a aac -c:v libx265 -pix_fmt yuv420p10le -preset veryfast -crf 24 \
    -x265-params 'pools=4:frame-threads=2:log-level=error' "$tmp/moving-main10.mp4"
printf '%s\n' 'Moving 4K HEVC Main10, four independent decoders'
"$tmp/gpu-alloc" "$tmp/moving-main10.mp4" "$tmp/moving-main10.mp4" "$tmp/moving-main10.mp4" "$tmp/moving-main10.mp4"
printf '%s\n' 'Mixed 4K AVC and HEVC Main10, four independent decoders'
"$tmp/gpu-alloc" "$tmp/uhd-red.mp4" "$tmp/moving-main10.mp4" "$tmp/uhd-blue.mp4" "$tmp/moving-main10.mp4"
printf '%s\n' 'Four recorded UHD panes, one temporarily blocked upload'
"$tmp/gpu-alloc" "$tmp/uhd-red.mp4" "$tmp/moving-main10.mp4" "$tmp/uhd-blue.mp4" "$tmp/moving-main10.mp4" 1 stall
# Optional longer stress run with four different encodes, tones and files.
if [[ ${PLEAZYNG_UHD_CYCLES:-1} != 1 ]]; then
  cycles=$PLEAZYNG_UHD_CYCLES
  [[ $cycles =~ ^[1-9][0-9]{0,2}$ ]] && ((cycles>=2 && cycles<=310)) || { echo 'Choose 2 to 310 cycles' >&2; exit 2; }
  effects=(null hflip vflip hflip,vflip)
  for i in 0 1 2 3; do
    src="$tmp/moving-main10.mp4"
    if (( i )); then
      src="$tmp/variant-$i.mp4"
      ffmpeg -nostdin -v error -f lavfi -i 'testsrc2=s=3840x2160:r=24' -f lavfi -i "sine=frequency=$((440+110*i)):sample_rate=48000" \
          -t 6 -vf "${effects[i]}" -c:a aac -c:v libx265 -pix_fmt yuv420p10le -preset veryfast -crf 24 \
          -x265-params 'pools=4:frame-threads=2:log-level=error' "$src"
    fi
    # Repeating AAC priming and padding adds a gap at every six-second
    # boundary. Loop only video and encode one continuous tone per pane.
    ffmpeg -nostdin -v error -i "$src" -an -c:v copy "$tmp/video-$i.mp4"
    ffmpeg -nostdin -v error -stream_loop "$((cycles-1))" -i "$tmp/video-$i.mp4" \
      -f lavfi -i "sine=frequency=$((440+110*i)):sample_rate=48000" -t "$((6*cycles))" \
      -c:v copy -c:a aac "$tmp/sustained-$i.mp4"
  done
  if [[ ${PLEAZYNG_UHD_HTTP:-0} == 1 ]]; then
    python3 ps5/tests/uhd_http.py "$tmp/gpu-alloc" "$cycles" "$tmp"/sustained-{0,1,2,3}.mp4
  else
    "$tmp/gpu-alloc" "$tmp"/sustained-{0,1,2,3}.mp4 "$cycles"
  fi
fi
flags=("-I$player/core/include" "-I$player/include" "-I$player/ui/include" "-I$player/ui_rml/include" "-I$player/addons/include")
bash ps5/unarr.sh "$player/../../third_party/unarr" "$tmp/unarr"
media+=(-larchive -lwebp -DPLZ_UNARR_TEST "-I$tmp/unarr" "$tmp/unarr/libunarr.a")
bash ps5/pdf.sh "$player/../../third_party/wasm3" "$tmp/pdf" ps5/pdf_host.c
media+=("-I$tmp/pdf" "$tmp/pdf/libreader.a" "-DPLZ_PDF_MODULE=\"$player/assets/pleazyng/pdfium.wasm\"")
g++ -std=c++17 -pthread ps5/tests/pdf.cpp "${media[@]}" -o "$tmp/pdf-test"
(cd "$tmp" && ./pdf-test)
g++ -std=c++17 ps5/tests/comics.cpp "${media[@]}" -o "$tmp/comics"
(cd "$tmp" && ./comics)
moon="$player/../../third_party/sunshine"
steam="$player/../../third_party/steam"
bash ps5/direct.sh "$moon" "$steam" "$tmp/pc" host ps5 ps5/native
media+=("$tmp/pc/libdirect.a" "$tmp/pc/libmbedtls.a" "$tmp/pc/libmbedx509.a" "$tmp/pc/libmbedcrypto.a" -lcrypto -l:libopus.so.0)
ffmpeg -nostdin -v error -f lavfi -i "color=red:s=3840x2160:r=60" -frames:v 1 -c:v libx264 -preset ultrafast -threads 2 -f h264 "$tmp/direct.h264"
ffmpeg -nostdin -v error -f lavfi -i "color=blue:s=3840x2160:r=60" -frames:v 1 -c:v libx265 -preset ultrafast \
  -x265-params 'bframes=0:rc-lookahead=0:pools=1:frame-threads=1:log-level=error' -f hevc "$tmp/direct.hevc"
g++ -std=c++17 -pthread -I"$player/media/src" -I"$player/media/include" -I"$player/pp/include" -Ips5/native -I"$moon/src/gamestream" -I"$moon/third_party/moonlight-common-c/src" \
  -I"$moon/third_party/mbedtls/include" -I"$moon/platform/ps5" -I"$moon/third_party/opus/include" \
  -I"$tmp/pc/ihs/include" -I"$steam/src" '-DMBEDTLS_CONFIG_FILE="mbedtls_ps5_config.h"' \
  ps5/tests/direct.cpp "${media[@]}" -o "$tmp/direct-test"
(cd "$tmp" && ./direct-test)
gcc -std=c11 -I"$player/addons/include" -c "$player/addons/src/cJSON.c" -o "$tmp/json.o"
gcc -std=gnu11 -O1 -ffunction-sections -fdata-sections -Wl,--gc-sections "${flags[@]}" \
    ps5/tests/media_capability.c "$player/addons/src/"{addon_emby,evo_provider_mgr}.c "$tmp/json.o" -lm -o "$tmp/media-capability"
"$tmp/media-capability"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -I"$player/addons/include" -I"$player/include" \
  ps5/tests/companion.cpp "$tmp/json.o" -lcrypto -pthread -o "$tmp/companion"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -I"$player/addons/include" -I"$player/include" \
  ps5/tests/cast.cpp "$tmp/json.o" -lssl -lcrypto -pthread -o "$tmp/cast"
python3 -B ps5/tests/cast.py "$tmp/cast"
peer_python=python3
if ! python3 -c 'import cryptography' >/dev/null 2>&1; then peer_python=/usr/bin/python3; fi
"$peer_python" -B ps5/tests/companion.py "$tmp/companion"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -I"$player/addons/include" \
  ps5/tests/playlist_edit.cpp "$tmp/json.o" -o "$tmp/playlist-edit"
"$tmp/playlist-edit"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -I"$player/addons/include" \
  ps5/tests/offline_batch.cpp "$tmp/json.o" -o "$tmp/offline-batch"
mkdir "$tmp/batch"
(cd "$tmp/batch" && ../offline-batch)
g++ -std=c++17 -Wall -Wextra -Werror -Ips5/native -I"$player/include" -I"$player/addons/include" \
  -c ps5/native/profile_credentials.cpp -o "$tmp/profile-credentials-provider.o"
g++ -std=c++17 -Wall -Wextra -Werror -I"$player/include" -I"$player/core/include" -I"$player/addons/include" \
  ps5/tests/private_gateway.cpp "$tmp/json.o" -lcrypto -pthread -o "$tmp/private-gateway"
"$tmp/private-gateway"
g++ -std=c++17 -Wall -Wextra -Werror -Ips5/native -I"$player/include" -I"$player/addons/include" \
  ps5/tests/profile_credentials.cpp ps5/native/profile_credentials.cpp "$tmp/json.o" -lcrypto -pthread \
  -o "$tmp/profile-credentials"
mkdir "$tmp/profile-credentials-data"
(cd "$tmp/profile-credentials-data" && ../profile-credentials)
gcc -std=gnu11 -I"$player/addons/src" "${flags[@]}" -c ps5/tests/plex.c -o "$tmp/plex.o"
g++ "$tmp/plex.o" "$tmp/json.o" "$tmp/profile-credentials-provider.o" -lm -lcrypto -pthread -o "$tmp/plex"
(cd "$tmp" && ./plex)
g++ -std=c++17 -Wall -Wextra -Werror -I"$player/include" -I"$player/addons/include" -I"$player/core/include" \
  -c ps5/tests/encoder_transport.cpp -o "$tmp/encoder-transport.o"
mkdir "$tmp/https"
openssl req -new -x509 -newkey rsa:2048 -nodes -subj /CN=localhost -addext subjectAltName=DNS:localhost \
  -days 1 -keyout "$tmp/https/key.pem" -out "$tmp/https/root.pem" 2>/dev/null
gcc -std=gnu11 -Werror=implicit-function-declaration -ffunction-sections -fdata-sections -Wl,--gc-sections -DEVO_NET_CA_BUNDLE='"root.pem"' \
  -I"$player/include" -I"$player/addons/src" -I"$player/addons/include" ps5/tests/transport.c \
  ps5/tests/private_gateway_stub.c "$player/addons/src/evo_net.c" "$player/src/evo_error.c" "$tmp/json.o" \
  "$tmp/encoder-transport.o" "$tmp/profile-credentials-provider.o" -lstdc++ -pthread -lssl -lcrypto -lm -o "$tmp/https/transport"
fixture=$(realpath ps5/tests/transport.py)
(cd "$tmp/https" && python3 "$fixture")
if [[ ${PLEAZYNG_LIVE_PLEX:-0} == 1 || ${PLEAZYNG_LIVE_PLEX:-0} == native ]]; then
  mkdir "$tmp/live"
  transport=(-lcurl)
  if [[ $PLEAZYNG_LIVE_PLEX == native ]]; then
    cp "$player/assets/certs/cacert.pem" "$tmp/live/cacert.pem"
    transport=(-DPLZ_LIVE_NATIVE -DEVO_NET_CA_BUNDLE='"cacert.pem"' ps5/tests/private_gateway_stub.c "$player/addons/src/evo_net.c"
      "$player/src/evo_error.c" -lpthread -lssl -lcrypto)
  fi
  gcc -std=gnu11 -ffunction-sections -fdata-sections -Wl,--gc-sections -I"$player/addons/src" "${flags[@]}" \
    ps5/tests/plex_live.c "$tmp/json.o" "$tmp/profile-credentials-provider.o" "${transport[@]}" \
    -lm -lstdc++ -lcrypto -pthread -o "$tmp/live/plex-live"
  # Keep transport debug output, PINs and client identifiers out of build logs.
  (cd "$tmp/live" && ./plex-live >/dev/null 2>&1) || {
    echo "Anonymous Plex check failed using $PLEAZYNG_LIVE_PLEX transport" >&2
    exit 1
  }
  echo "Plex issued a four-character PIN, poll pending, pairing cancelled locally."
fi
gcc -O1 -std=gnu11 -ffunction-sections -fdata-sections -Wl,--gc-sections "${flags[@]}" \
  ps5/tests/connectors.c "$tmp/json.o" "$player/src/evo_error.c" \
  "$player/addons/src/"{evo_provider_mgr,provider_plex,provider_jellyfin,provider_emby,addon_emby,provider_stremio,evo_stremio_account,provider_nuvio,provider_iptv,provider_xtream,xtream_epg}.c \
  "$tmp/profile-credentials-provider.o" -lm -lstdc++ -lcrypto -pthread -o "$tmp/connectors"
(cd "$tmp" && ./connectors)
# Keep the real TLS and bounded socket entry points. Hub fixtures supply
# synthetic responses for all unrelated player HTTP calls.
gcc -std=gnu11 -ffunction-sections -fdata-sections -DEVO_NET_CA_BUNDLE='"root.pem"' \
    -I"$player/include" -I"$player/addons/src" -I"$player/addons/include" -c "$player/addons/src/evo_net.c" -o "$tmp/room-net.o"
objcopy -G evo_net_connect_list -G evo_net_get_ssl_ctx "$tmp/room-net.o"
gcc -std=c11 -I"$player/ui/include" -c "$player/ui/src/qrcodegen.c" -o "$tmp/qrcodegen.o"
# The controller is a source contract test. Compile its Hub against the current
# PS5 overlay, while keeping generated route and token headers from the pinned
# prepared player fixture.
mkdir -p "$tmp/current"
cp -a ps5/native "$tmp/current/pleazyng"
cp console/common/{game_shelf,record_ts,record_hls,record_window,resume_ticks}.h "$tmp/current/pleazyng/"
cp "$player/include/pleazyng/tabs.hpp" "$player/include/pleazyng/tv_tokens.hpp" \
   "$player/include/pleazyng/localization.hpp" "$tmp/current/pleazyng/"
ui_root="$player/../../third_party/ps5-homebrew-ui"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -I"$ui_root/src" -I"$player/include" ps5/tests/text_scale.cpp \
  "$ui_root/src/gfx/font.cpp" -o "$tmp/text-scale"
"$tmp/text-scale" "$ui_root/assets/fonts/inter-regular.huifont"
g++ -std=c++20 -O1 -g -fsanitize=address -fno-omit-frame-pointer -Wall -Wextra -Werror \
  -I"$tmp/current" -I"$ui_root/src" -I"$player/include" ps5/tests/player_draw.cpp \
  "$ui_root/src/gfx/"{font,draw_list,triangulate}.cpp -o "$tmp/player-draw"
ASAN_OPTIONS=abort_on_error=1:detect_leaks=0 "$tmp/player-draw" \
  "$ui_root/assets/fonts/inter-regular.huifont" "$ui_root/assets/fonts/inter-semibold.huifont"
gcc -std=gnu11 -ffunction-sections -fdata-sections -I"$player/include" \
  -c "$player/src/evo_boot_log.c" -o "$tmp/boot-log.o"
gcc -std=c11 -I"$player/include" -c "$player/src/evo_prev_run.c" -o "$tmp/prev-run.o"
g++ -std=c++17 -pthread -I"$tmp/current" ps5/tests/hub.cpp ps5/native/profile_credentials.cpp \
  "$tmp/json.o" "$tmp/room-net.o" "$tmp/qrcodegen.o" \
  "$tmp/boot-log.o" "$tmp/prev-run.o" -Wl,--gc-sections -lssl -lcrypto "${flags[@]}" "${media[@]}" -o "$tmp/controller"
room_fixture=$(realpath ps5/tests/party.py)
(cd "$tmp/https" && python3 "$room_fixture" "$tmp/controller")
ffmpeg -nostdin -v error -f lavfi -i "color=green:s=320x180:r=1" -frames:v 1 -threads 1 "$tmp/play.jpg"
ffmpeg -nostdin -v error -f lavfi -i "color=blue:s=3840x2160:r=1" -frames:v 1 -threads 1 "$tmp/poster.jpg"
python3 - "$tmp" <<'PYFIX'
from pathlib import Path
import sys, zipfile
d = Path(sys.argv[1])
with zipfile.ZipFile(d / 'illustrated.epub', 'w', zipfile.ZIP_DEFLATED) as z:
    z.writestr('META-INF/container.xml', '<container><rootfile full-path="OPS/book.opf"/></container>')
    z.writestr('OPS/book.opf', '<package><manifest><item id="a" href="one.xhtml"/></manifest><spine><itemref idref="a"/></spine></package>')
    z.writestr('OPS/one.xhtml', '<html><body><p>Begin</p><img src="one.jpg" alt="Map"/><img src="two.jpg" alt="Plate"/><p>End</p></body></html>')
    for name in ('one', 'two'):
        z.write(d / 'play.jpg', f'OPS/{name}.jpg')
PYFIX
(cd "$tmp" && ./controller)
mkdir -p "$tmp/native-settings"
(cd "$tmp/native-settings" && "$tmp/controller" settings-panels)
if [[ -n "${PS5_TV_FRAME_DIR:-}" ]]; then
    python3 -B ps5/tests/music_frames.py "$player" "$PS5_TV_FRAME_DIR" \
        --panels --onboarding --guide --settings-controller "$tmp/controller" --review "$PS5_TV_FRAME_DIR/review.html"
fi
music_peer="$(realpath ps5/tests/companion.py)"
for backend in music-peer emby-peer plex-peer; do
    mkdir -p "$tmp/$backend"
    (cd "$tmp/$backend" && "$peer_python" -B "$music_peer" "$tmp/controller" "$backend")
done
python3 ps5/tests/grid.py "$tmp/controller"
for color in red blue; do
  hz=440
  if [[ $color == blue ]]; then hz=880; fi
  ffmpeg -nostdin -v error -f lavfi -i "color=$color:s=160x90:r=12" -f lavfi -i "sine=frequency=$hz:sample_rate=44100" -t 4 -c:a aac -c:v mpeg4 "$tmp/$color.mp4"
done
g++ -std=c++17 -pthread ps5/tests/multiview.cpp "${media[@]}" -o "$tmp/multiview"
ffmpeg -nostdin -v error -f lavfi -i "sine=frequency=660:sample_rate=44100" -t 4 -c:a aac "$tmp/music.m4a"
ffmpeg -nostdin -v error -f lavfi -i "color=white:s=160x90:r=24,fade=in:0:48,drawbox=color=red:t=fill:enable=gte(n\\,47)" -t 2 -c:v mpeg4 -bf 2 "$tmp/moving.mp4"
"$tmp/multiview" "$tmp/uhd-red.mp4"
"$tmp/multiview" "$tmp/red.mp4" "$tmp/blue.mp4" "$tmp/music.m4a" "$tmp/moving.mp4"
ffmpeg -nostdin -v error -f lavfi -i "color=gray:s=64x64:r=24" -frames:v 1 -c:v libx265 \
  -x265-params 'pools=1:frame-threads=1:log-level=error' -f hevc "$tmp/el.hevc"
g++ -std=c++17 -O2 -pthread ps5/tests/dv_output.cpp "${media[@]}" -o "$tmp/dv-output"
"$tmp/dv-output"
gcc -std=c11 -O2 -Wall -Wextra -Werror -I"$player" ps5/tests/videoout.c -o "$tmp/videoout"
"$tmp/videoout"
gcc -std=gnu11 -O2 -ffunction-sections -fdata-sections -Wl,--gc-sections \
    -I"$tmp/current" -I"$player" -I"$player/include" -I"$player/media/include" -I"$player/pp/include" \
    -I"$player/shaders/agc" ps5/tests/videoout_runtime.c -lm -o "$tmp/videoout-runtime"
"$tmp/videoout-runtime"
g++ -std=c++17 -O2 -I"$player" -c ps5/tests/dv_transport.cpp "${media[@]}" -o "$tmp/dv-transport.o"
gcc -O2 -std=c11 -I"$player/pp/include" ps5/tests/fel.c "$tmp/dv-transport.o" "${media[@]}" -lstdc++ -lm -o "$tmp/fel"
"$tmp/fel" "$tmp/el.hevc"
g++ -O2 -std=c++17 -Wall -Wextra -Werror -I"$player/include/pleazyng" \
    ps5/tests/anvil_gpu_layout.cpp -o "$tmp/anvil-gpu-layout"
"$tmp/anvil-gpu-layout"
gcc -O2 -std=c11 -I"$player/include/pleazyng" ps5/tests/anvil.c "${media[@]}" -lm -o "$tmp/anvil"
"$tmp/anvil" "$player/assets/pleazyng/anvil-s.bin" "$player/assets/pleazyng/anvil-m.bin" "$player/assets/pleazyng/anvil-l.bin"
gcc -O2 -std=c11 -I"$player/include/pleazyng" ps5/tests/motion.c "${media[@]}" -lm -o "$tmp/motion"
PLEAZYNG_UPLOAD_PAIRS=2 "$tmp/motion" "$player/assets/pleazyng/anvil-s.bin" "$player/assets/pleazyng/anvil-m.bin" "$player/assets/pleazyng/anvil-l.bin"
# Exercise adaptation under a real deadline as well as cold model correctness.
PLEAZYNG_FAST_FRAMES=48 "$tmp/motion" "$player/assets/pleazyng/anvil-s.bin" "$player/assets/pleazyng/anvil-m.bin" "$player/assets/pleazyng/anvil-l.bin"
gcc -O2 -std=c11 -I"$player/include/pleazyng" -I"$player/pp/include" -I"$player/media/include" ps5/tests/postprocess.c "${media[@]}" -lm -o "$tmp/postprocess"
"$tmp/postprocess" "$player/assets/pleazyng/anvil-s.bin"
# Fake RPU payload for transport only. The FEL tests exercise reconstruction.
cp "$tmp/el.hevc" "$tmp/layer.hevc"
printf '\000\000\000\001\174\001\031\200' >> "$tmp/layer.hevc"
ffmpeg -nostdin -v error -f lavfi -i "color=gray:s=128x128:r=24" -frames:v 1 -c:v libx265 \
  -x265-params 'pools=1:frame-threads=1:log-level=error' -f hevc "$tmp/base.hevc"
ffmpeg -nostdin -v error -r 24 -i "$tmp/base.hevc" -r 24 -i "$tmp/layer.hevc" -map 0:v -map 1:v -c copy "$tmp/dual.mp4"
gcc -O2 -std=c11 ps5/tests/dual.c "${media[@]}" -lm -o "$tmp/dual"
"$tmp/dual" "$tmp/dual.mp4"
