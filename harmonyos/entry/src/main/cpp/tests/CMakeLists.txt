cmake_minimum_required(VERSION 3.22)
project(pleazyng_harmony_contract_tests LANGUAGES CXX)

# Host tests compile against the official API21 header tree. Native calls are
# replaced by deterministic fakes; no Harmony libraries or physical device are
# needed. These tests do not qualify a HAP or its actual decoder/audio output.
set(HARMONY_HEADERS "" CACHE PATH "HarmonyOS API21 native include directory")
if(NOT EXISTS "${HARMONY_HEADERS}/GameControllerKit/game_pad.h" OR
   NOT EXISTS "${HARMONY_HEADERS}/ohaudio/native_audiorenderer.h")
  message(FATAL_ERROR "Set HARMONY_HEADERS to the official HarmonyOS API21 native headers")
endif()
enable_testing()
find_package(Threads REQUIRED)
add_executable(harmony_gamepads_test gamepads_test.cpp ../harmony_gamepads.cpp)
add_executable(harmony_audio_renderer_test audio_renderer_test.cpp ../harmony_audio_renderer.cpp)
foreach(target harmony_gamepads_test harmony_audio_renderer_test)
  target_compile_features(${target} PRIVATE cxx_std_17)
  target_include_directories(${target} PRIVATE "${HARMONY_HEADERS}")
  target_link_libraries(${target} PRIVATE Threads::Threads)
  if(MSVC)
    target_compile_options(${target} PRIVATE /UNDEBUG)
  else()
    target_compile_options(${target} PRIVATE -UNDEBUG -Wall -Wextra -Werror)
  endif()
  add_test(NAME ${target} COMMAND ${target})
endforeach()
