cmake_minimum_required(VERSION 3.22)
project(pleazyng_harmony_games LANGUAGES C CXX)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_C_VISIBILITY_PRESET hidden)
set(PLEZY_STEAM_PYROWAVE ON)
set(PLEZY_STEAM_MOONLIGHT ON)
get_filename_component(ROOT "../../../../../" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
add_subdirectory("${ROOT}/native/games/steam" steam EXCLUDE_FROM_ALL)
target_compile_definitions(plezy_steam_runtime PRIVATE PLEZY_STEAM_OHOS_SURFACE=1)
set(SHARED "${ROOT}/native/games/moonlight/embedded")
include("${SHARED}/control.cmake")

add_library(pleazyng_games SHARED moonlight_addon.cpp harmony_sink.cpp harmony_audio_renderer.cpp harmony_gamepads.cpp steam_host.cpp steam_microphone_capture.cpp)
target_compile_features(pleazyng_games PRIVATE cxx_std_17)
target_link_libraries(pleazyng_games PRIVATE pleazy_moonlight_control plezy_steam_runtime
  libace_napi.z.so libnative_window.so libnative_media_vdec.so libnative_media_core.so
  libnative_media_codecbase.so libohaudio.so libohgame_controller.z.so)
target_link_options(pleazyng_games PRIVATE "-Wl,--exclude-libs,ALL")

# Keep private-network routing in a separate N-API module so the HarmonyOS
# media server requests and AVPlayer sources can share the same Go route used
# by the other application clients.
find_program(PLEAZYNG_GO_TOOL go REQUIRED)
set(PLEAZYNG_PRIVATE_NETWORK_ROOT "${ROOT}/native/private_network")
file(GLOB_RECURSE PLEAZYNG_PRIVATE_NETWORK_SOURCE_FILES CONFIGURE_DEPENDS
  "${PLEAZYNG_PRIVATE_NETWORK_ROOT}/*.go"
  "${PLEAZYNG_PRIVATE_NETWORK_ROOT}/go.mod"
  "${PLEAZYNG_PRIVATE_NETWORK_ROOT}/go.sum")
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64)$")
  set(PLEAZYNG_GO_ARCH arm64)
  set(PLEAZYNG_GOARM "")
elseif(CMAKE_SYSTEM_PROCESSOR MATCHES "^(armv7|arm)$")
  set(PLEAZYNG_GO_ARCH arm)
  set(PLEAZYNG_GOARM 7)
else()
  message(FATAL_ERROR "Unsupported HarmonyOS private-network architecture: ${CMAKE_SYSTEM_PROCESSOR}")
endif()
string(REPLACE "\"" "" PLEAZYNG_CGO_CFLAGS "${CMAKE_C_FLAGS}")
set(PLEAZYNG_NETWORK_LIBRARY "${CMAKE_CURRENT_BINARY_DIR}/libpleazyng_network.so")
add_custom_command(OUTPUT "${PLEAZYNG_NETWORK_LIBRARY}"
  COMMAND ${CMAKE_COMMAND} -E env
    "CC=${CMAKE_C_COMPILER}"
    "CGO_CFLAGS=${PLEAZYNG_CGO_CFLAGS}"
    "CGO_LDFLAGS=${PLEAZYNG_CGO_CFLAGS}"
    "GOOS=linux" "GOARCH=${PLEAZYNG_GO_ARCH}" "GOARM=${PLEAZYNG_GOARM}" "CGO_ENABLED=1"
    "${PLEAZYNG_GO_TOOL}" build -trimpath -mod=readonly -tags=ts_omit_logtail -buildmode=c-shared
    -o "${PLEAZYNG_NETWORK_LIBRARY}" .
  DEPENDS ${PLEAZYNG_PRIVATE_NETWORK_SOURCE_FILES}
  WORKING_DIRECTORY "${PLEAZYNG_PRIVATE_NETWORK_ROOT}"
  VERBATIM)
add_custom_target(pleazyng_private_network_native DEPENDS "${PLEAZYNG_NETWORK_LIBRARY}")

add_library(pleazyng_private_network SHARED private_network_addon.cpp)
target_compile_features(pleazyng_private_network PRIVATE cxx_std_17)
target_link_libraries(pleazyng_private_network PRIVATE libace_napi.z.so "${PLEAZYNG_NETWORK_LIBRARY}")
target_link_options(pleazyng_private_network PRIVATE "-Wl,-rpath,$ORIGIN")
set_target_properties(pleazyng_private_network PROPERTIES BUILD_RPATH "$ORIGIN" INSTALL_RPATH "$ORIGIN")
add_dependencies(pleazyng_private_network pleazyng_private_network_native)
install(FILES "${PLEAZYNG_NETWORK_LIBRARY}" DESTINATION lib)
