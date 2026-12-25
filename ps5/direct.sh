#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build the two protocol libraries from the exact source distributed with
# Pleazyng. Use the media engine's BSD sockets and allocator throughout.
set -euo pipefail
moon=$(realpath "$1")
steam=$(realpath "$2")
out=$(realpath -m "$3")
mkdir -p "$out/obj"
cc=${CC:-cc}
ar=${AR:-ar}
jobs=4
common="$moon/third_party/moonlight-common-c"
mbed="$moon/third_party/mbedtls"
platform="$moon/platform/ps5"
ihs="$out/ihs"
proto="$steam/third_party/protobuf-c"
mkdir -p "$ihs"
if [[ ! -f $ihs/.patched ]]; then
    cp -a "$steam/third_party/ihslib/"{src,include} "$ihs/"
    for diff in "$steam"/patches/ihslib/*.patch; do
        patch -s -d "$ihs" -p1 < "$diff"
    done
    touch "$ihs/.patched"
fi
if [[ ! -f "$out/libmbedtls.a" ]]; then
    cp -a "$mbed" "$out/mbedtls"
    make -s -j"$jobs" -C "$out/mbedtls" lib CC="$cc" AR="$ar" WARNING_CFLAGS=-w \
        CFLAGS="-O2 -fPIC -ffunction-sections -fdata-sections -DMBEDTLS_CONFIG_FILE=\\\"mbedtls_ps5_config.h\\\" -I$platform"
    cp "$out"/mbedtls/library/libmbed{crypto,x509,tls}.a "$out/"
fi
includes=("-I$common/src" "-I$common/enet/include" "-I$common/nanors" "-I$common/nanors/deps"
          "-I$common/nanors/deps/obl" "-I$mbed/include" "-I$platform" "-I$moon/src/gamestream"
          "-I$ihs/include" "-I$ihs/src" "-I$proto")
flags=(-std=gnu11 -O2 -fPIC -ffunction-sections -fdata-sections -DNDEBUG -DHAS_SOCKLEN_T
       -DNO_MSGAPI -DUSE_PSA_CRYPTO -DPROSPEROLIGHT_FEC_SIMD=0 '-DMBEDTLS_CONFIG_FILE="mbedtls_ps5_config.h"')
mapfile -t ihs_units < <(find "$ihs/src" -type f -name '*.c' ! -path '*/hid/sdl/*' ! -name '*_sdl.c' ! -name impl_openssl.c | sort)
units=("$common"/src/*.c "$common"/enet/*.c "$common/nanors/rs.c"
       "$common"/nanors/deps/obl/oblas_{common,lite}.c "$moon"/src/gamestream/*.c
       "$steam/platform/ps5/ihs_thread_posix.c" "$proto/protobuf-c/protobuf-c.c" "${ihs_units[@]}")
if [[ $4 == ps5 ]]; then
    # The SDK defines __FreeBSD__ but lacks the thread-name extension.
    # Do not rename new Moonlight threads. Keep EVO's BSD socket descriptors.
    cat > "$out/port.h" <<'PORT'
#include <pthread.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <poll.h>
#include <sys/select.h>
#define pthread_setname_np(thread,name) ((void)0)
PORT
    flags+=(-include "$out/port.h" -fno-stack-protector -fno-plt)
fi
objects=()
pids=()
for unit in "${units[@]}"; do
    obj="$out/obj/${#objects[@]}-$(basename "$unit").o"
    objects+=("$obj")
    extra=()
    if [[ $unit == *oblas_lite.c && ${4:-} == ps5 ]]; then
        extra=(-D__AVX512F__ -D__AVX512BW__ -D__AVX512DQ__ -D__AVX512VL__ -D__GFNI__)
    fi
    if [[ $unit == "$common"/* && ${4:-} == ps5 ]]; then
        extra+=(-include "$platform/ps5_fec_cpu.h")
    fi
    "$cc" "${flags[@]}" "${includes[@]}" "${extra[@]}" -c "$unit" -o "$obj" &
    pids+=($!)
    if (( ${#pids[@]}==jobs )); then
        for pid in "${pids[@]}"; do wait "$pid"; done
        pids=()
    fi
done
for pid in "${pids[@]}"; do wait "$pid"; done
"$ar" rcs "$out/libdirect.a" "${objects[@]}"
src=$(realpath "$5")
native=$(realpath "$6")
cxx=${CXX:-c++}
cxxflags=(-std=c++17 -O2 -fPIC -ffunction-sections -fdata-sections -I"$native" -I"$moon/include" -I"$steam/src" -I"$moon/third_party/opus/include")
if [[ $4 == ps5 ]]; then
    cxxflags+=(-DPLZ_PC_NATIVE -I"$native/../../media/src" -I"$native/../../media/include" -I"$native/../../pp/include" -fno-stack-protector -fno-plt -fno-exceptions -fno-rtti -I"$7/include")
    # Use the same Opus release as the console Moonlight sources.
    cmake -S "$moon/third_party/opus" -B "$out/opus" -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_COMPILER="$(command -v "$cc")" -DCMAKE_AR="$(command -v "$ar")" \
        -DCMAKE_RANLIB="$(command -v llvm-ranlib)" -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
        -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG -ffunction-sections -fdata-sections" \
        -DOPUS_BUILD_SHARED_LIBRARY=OFF -DOPUS_BUILD_TESTING=OFF -DOPUS_BUILD_PROGRAMS=OFF \
        -DOPUS_DISABLE_INTRINSICS=ON -DOPUS_X86_MAY_HAVE_AVX2=OFF -DOPUS_X86_PRESUME_AVX2=OFF \
        -DOPUS_X86_PRESUME_SSE4_1=OFF -DOPUS_STACK_PROTECTOR=OFF -DOPUS_FORTIFY_SOURCE=OFF
    cmake --build "$out/opus" --target opus --parallel "$jobs" >/dev/null
    cp "$out/opus/libopus.a" "$out/"
fi
for unit in "$src/direct.cpp" "$src/direct_pad.cpp" "$moon/src/moonlight_wol.cpp"; do
    obj="$out/obj/$(basename "$unit").o"
    "$cxx" "${cxxflags[@]}" "${includes[@]}" '-DMBEDTLS_CONFIG_FILE="mbedtls_ps5_config.h"' -c "$unit" -o "$obj"
    "$ar" rcs "$out/libdirect.a" "$obj"
done
