cmake_minimum_required(VERSION 3.15)
project(runner LANGUAGES CXX)

include(${CMAKE_CURRENT_SOURCE_DIR}/flutter/ephemeral/webos_build.cmake)
target_link_libraries(${BINARY_NAME} PRIVATE flutter)

add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../packages/plezy_torrent/src" "${CMAKE_CURRENT_BINARY_DIR}/torrent")
install(TARGETS plezy_torrent LIBRARY DESTINATION lib)

# Older TV kernels use a descriptor-only, default-deny worker.
set(PLEZY_ROMM_DESCRIPTOR_SANDBOX ON CACHE BOOL "Isolate webOS bundled cores" FORCE)
add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../native/games/romm" "${CMAKE_CURRENT_BINARY_DIR}/romm_native")
target_link_libraries(plezy_retro PRIVATE atomic)
target_link_libraries(plezy_retro_worker PRIVATE atomic)
install(TARGETS plezy_retro LIBRARY DESTINATION lib)
install(TARGETS plezy_retro_worker RUNTIME DESTINATION lib)
if(PLEZY_ROMM_BUILD_CORES)
  install(TARGETS gambatte_libretro mgba_libretro fceumm_libretro LIBRARY DESTINATION lib)
  install(DIRECTORY "${ROMM_NOTICES_DIR}/" DESTINATION lib/romm-notices)
endif()

# The app-owned checkout is available when building against a qualified WPE
# 2.54+ webOS sysroot. A paid candidate can require the component explicitly.
find_package(PkgConfig QUIET)
if(PkgConfig_FOUND)
  pkg_check_modules(PLEAZYNG_WPE QUIET IMPORTED_TARGET wpe-webkit-2.0>=2.54 wpe-platform-2.0)
endif()
if(PLEAZYNG_WPE_FOUND)
  add_executable(pleazyng_lg_checkout checkout/main.cc)
  target_compile_features(pleazyng_lg_checkout PRIVATE cxx_std_17)
  target_link_libraries(pleazyng_lg_checkout PRIVATE PkgConfig::PLEAZYNG_WPE)
  set_target_properties(pleazyng_lg_checkout PROPERTIES INSTALL_RPATH "$ORIGIN")
  install(TARGETS pleazyng_lg_checkout RUNTIME DESTINATION lib)
elseif("$ENV{PLEAZYNG_REQUIRE_WEBOS_GIFT_CHECKOUT}" STREQUAL "1")
  message(FATAL_ERROR "The LG gift checkout requires a WPE WebKit 2.54+ Wayland SDK")
endif()

# A webOS build owns its Steam connection, hardware video plane and ALSA output.
find_package(PkgConfig REQUIRED)
pkg_check_modules(GAME_ALSA REQUIRED IMPORTED_TARGET alsa)
set(PLEZY_STEAM_PYROWAVE OFF)
add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../native/games/steam" "${CMAKE_CURRENT_BINARY_DIR}/steam_native")
add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../native/games/moonlight" "${CMAKE_CURRENT_BINARY_DIR}/moonlight_native")
target_sources(${BINARY_NAME} PRIVATE runner/games/game_plane.cc runner/games/gamepads.cc runner/games/steam_receiver.cc)
target_link_libraries(${BINARY_NAME} PRIVATE plezy_moonlight plezy_steam_runtime PkgConfig::GAME_ALSA dl atomic)
