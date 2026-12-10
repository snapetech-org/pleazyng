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
