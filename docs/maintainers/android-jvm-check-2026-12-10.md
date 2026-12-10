# Android JVM lane checkpoint — 2026-12-10

## Result

The Android JVM lane is **not qualified by this checkpoint**. Its actual Gradle
test command was attempted, but the wrapper could not obtain its pinned Gradle
distribution. No JVM test suite started and no JUnit result was produced.

The two host-native test executables from the same CI job were compiled and run
directly with the available GCC 14.2 C++ compiler. All seven Dolby Vision bridge
cases and four FFmpeg audio-buffer cases passed. This checks their current native
logic; it does not replace Gradle, Android lint, embedded receiver builds, an
Android package test, or a physical Android TV Back-button check.

## Original failure and current source

The [December 9 Android job](https://github.com/snapetech-org/pleazyng/actions/runs/48323255244/job/148371846169)
failed while configuring `android/app/build.gradle.kts`, before executing JVM
tests. AGP rejected a `Provider` passed to the legacy Android SourceSet API.
Current source resolves the test-assets directory with
`assets.srcDir(subtitleGeometryTestAssetsDir.get().asFile)` and retains the
explicit dependency on its producer. It does not disable AGP's provider check.

The root source checkpoint inspected here is
`b93d8d5b8051876948b23477bb4b7e286b427e60`. Its `android`, `packages/saf_util`,
`pubspec.yaml` and `pubspec.lock` contents match the isolated CI checkout used for
this attempt. The original configuration defect is corrected in source;
successful execution of the current JVM lane still needs a prepared runner.

## Actual JVM command and blockers

The workflow's test task is:

```sh
cd android
./gradlew :app:testDebugUnitTest :saf_util:testDebugUnitTest :libass:testDebugUnitTest \
  -x :app:compileFlutterBuildDebug --continue --console=plain \
  -Dorg.gradle.internal.http.connectionTimeout=60000 \
  -Dorg.gradle.internal.http.socketTimeout=120000
```

The local attempt used these same tasks, added `--offline --no-daemon`, isolated
`GRADLE_USER_HOME`, and set `CI=true`, `FLUTTER_SUPPRESS_ANALYTICS=true` and
`DART_SUPPRESS_ANALYTICS=true`. The wrapper still needs its distribution before
Gradle can interpret `--offline`. It tried the locked
`https://services.gradle.org/distributions/gradle-9.9.3-all.zip` and terminated
with `java.net.SocketException: Network is unreachable`. No distribution was
installed, and no full Android packaging was requested.

The inspected environment also lacks prerequisites that would remain after
that first failure:

- The installed OpenJDK 21.0.13.1 is a runtime, with no `javac` executable.
- There is no Android SDK, `sdkmanager`, platform JAR, NDK, or SDK package cache.
- There is no existing Gradle distribution or dependency cache.
- CMake is absent, so the exact host-native CMake/CTest wrapper cannot run here.

The workflow provisions a Temurin 21 JDK, the checksum-locked Gradle wrapper,
and the packages reported by `python3 scripts/prepare_android_sdk.py list`:

```text
build-tools;36.1.0
cmake;3.22.1
cmake;4.1.2
ndk;29.0.14206865
platform-tools
platforms;android-34
platforms;android-35
platforms;android-36
platforms;android-37.0
```

Use the existing workflow's pinned SDK preparation and shared Maven repository
configuration on a compatible runner, then execute the actual task above. Keep
the generated JUnit XML and HTML reports. Python workflow/source guards cannot
serve as JVM test evidence.

## Host-native execution

The CMake file declares exactly these C++17 executables and the fake-header
include path. With CMake unavailable, the equivalent compilation and execution
used for this checkpoint were:

```sh
mkdir -p build/android-host-checkpoint
c++ -std=c++17 -g -O0 -I android/app/src/test/cpp/fakes \
  android/app/src/test/cpp/dovi_bridge_test.cpp \
  -o build/android-host-checkpoint/dovi_bridge_test
c++ -std=c++17 -g -O0 android/app/src/test/cpp/ffmpeg_audio_buffer_test.cpp \
  -o build/android-host-checkpoint/ffmpeg_audio_buffer_test
build/android-host-checkpoint/dovi_bridge_test
build/android-host-checkpoint/ffmpeg_audio_buffer_test
```

Results were `Passed 7 dovi_bridge tests` and
`Passed 4 ffmpeg_audio_buffer tests`. Their fake JNI/libdovi interfaces qualify
buffer, error and cleanup behavior; they do not measure HDMI output or decoder
performance.
