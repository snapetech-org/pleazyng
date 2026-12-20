# Moonlight Android corresponding source

Android releases include a separate source archive for the embedded Moonlight
receiver and Pleazyng's Android adapter. The archive is generated from the
same application commit as the release and includes the prepared source after
the repository's pinned patches, the Moonlight common submodule, the lock and
preparation recipe, adapter sources, and license notices. A receipt records
the upstream revisions and a digest of the prepared source tree.

## Rebuild the bundled receiver

Use the Pleazyng source checkout at the `applicationCommit` recorded in
`SOURCE-RECEIPT.json`. Extract this archive and copy its `upstream` directory
to `.dart_tool/games/moonlight-android` in that checkout, preserving hidden
files such as `.plezy-recipe`. Then run the normal Android build from the
checkout:

```sh
flutter pub get --enforce-lockfile
cd android
./gradlew :moonlight:assembleRelease :app:assembleRelease
```

The matching repository source supplies the Flutter app, Android host project,
and release configuration. The prepared source marker is checked against the
repository's `games-native.lock.json` and `scripts/games/prepare_moonlight.py`;
the archive contains both so the generated engine can be audited and rebuilt
without fetching a replacement revision. Standard Android SDK, NDK, JDK,
Gradle, and Maven dependencies are required.

The archive is a corresponding-source handoff, not device or decoder
qualification. Its source revision and contents do not certify stream
latency, SurfaceView recovery, controller behavior, audio routing, HDR output,
or support on a particular Android device.

## Upstream sources

The receiver is based on [Moonlight Android commit
`b48494cb`](https://github.com/moonlight-stream/moonlight-android/commit/b48494cb96bff23d8886c4775cc4f39a1075495d),
authored upstream by [@cgutman](https://github.com/cgutman). The author
contributed the receiver implementation to Moonlight; Pleazyng independently
adapted the connection, decoder, audio-renderer and input lifecycle for its
retained Android workspace surface. See
[UPSTREAM_ATTRIBUTION.md](../../UPSTREAM_ATTRIBUTION.md#credited-moonlight-android-source).

## Direct receivers

Linux, Windows, iOS, macOS, tvOS, webOS, Tizen and HarmonyOS NEXT build [Moonlight Common C](https://github.com/moonlight-stream/moonlight-common-c/tree/874ac9548f1bd6f095ef2b435c42cdde460e7821)
at the same revision as the Android source lock. Run
`python3 scripts/games/prepare_moonlight_common.py` to prepare that source
and its pinned ENet and nanors submodules. Normal platform builds run this
step as part of their native receiver preparation. For the HarmonyOS NEXT
Stage project, follow the [build instructions](../../harmonyos/README.md).
The Samsung Tizen x64 package compiles with its pinned GCC 9.2 toolchain and
adds `native/games/moonlight/embedded/tizen_gcc9_compat.h` to the Moonlight C
target only, providing the AVX2 `_mm256_loadu2_m128i` intrinsic that this
compiler version lacks. Keeping the option target-scoped leaves CMake's
compiler probe unchanged.
ARM Tizen and newer GCC or Clang builds do not use this compatibility header.
The portable adapter is under `native/games/moonlight`. Host control follows the PIN challenge used by
[Moonlight iOS](https://github.com/moonlight-stream/moonlight-ios/tree/02dc9780496eeeac6d01c8bbdccb8b6fe71ef28a/Limelight/Network).

| Platform | In-app media and input |
| --- | --- |
| Android | Existing Moonlight Android receiver |
| Linux | GStreamer and the Games workspace input lease |
| Windows | Media Foundation, XAudio2 and the Games workspace input lease |
| iOS, macOS and tvOS | VideoToolbox, Core Audio and the Games workspace input lease |
| webOS | LG DirectMedia video plane, ALSA and SDL game controllers |
| Tizen | Native mpv texture and the Games workspace input lease |
| HarmonyOS NEXT | AVCodec XComponent surface, OHAudio and on-screen gamepad |
| Browser | MoonlightWeb invitation playback |

The new native adapters negotiate H.264 SDR and stereo at up to 1080p60.
They pair using a new per-host client identity, verify the PIN proof, and
pin the resulting host certificate before catalog and launch requests.
Application controls and host traffic stay inside the Games workspace.
Tizen and HarmonyOS NEXT still need on-device qualification for decoder and
audio output, controls, and recovery with a live host.

Steam on webOS, Tizen and HarmonyOS NEXT reuses the same playback backends
with the native Steam Remote Play transport. These platforms negotiate H.264
SDR with stereo at up to 1080p60 and need live host and device qualification.
See [Games architecture](ARCHITECTURE.md#conventional-steam-hdr-and-av1).
