# Package-size reduction implementation and qualification

Original baseline (2026-12-15) includes the published `v3.0.55` artifacts inspected independently of the reported “806 MB” Android observation. That observation has no confirmed version, distribution channel or measurement type and is not used as a baseline.

## Status

The package construction changes below are implemented. Fresh native Android, Apple, Windows, Linux, webOS, Tizen, Vega and HarmonyOS release builds and physical-device qualification remain required. Roku's current development ZIP was built locally. No optimized release or new App Store processed-size measurement is claimed by this record.

Confidence is **high** in the measured old-artifact inventories, exact-byte compression round trips and bounded structural checks. Confidence in final optimized installer sizes is **unknown until fresh builds**. Source/linker checks do not establish playback, UI, device or storefront qualification.

## 2026-12-17 follow-up

Use [3.0.60 release artifacts](https://github.com/snapetech-org/pleazyng/actions/runs/50072381028)
as the Android, iOS, tvOS, Linux x64, webOS ARM and Tizen ARM tester reference. Compare one
distribution format at a time. Measurements below isolate individual changes.

- **Flutter** removes the redundant 4,175,136-byte sign-in upscale. Check
  phone, tablet and large-screen layouts against the original illustration.
- **Standalone Android** uses native library compression for release APKs built
  through `scripts/run_android_build.py`. Installation can use more disk space
  because Android extracts shared libraries. Measure clean install and upgrade
  storage separately. Play AAB native packaging is unchanged.
- **Samsung** keeps all 16 libraries offline. In the released Fire TV APK the
  originals occupied 66,807,144 bytes raw or 19,413,043 bytes as ZIP members.
  The new staged assets occupied 10,649,552 bytes including their index. All 15
  XZ streams and the one raw file matched the originals byte for byte after
  recovery. APK and AAB inventory checks validate the packed set and hashes.
  Test a cold launch, warm cache and recovery after cache deletion on Exynos.
- **Linux** recompressing the x64 portable TAR with gzip level 9 changed
  383,901,383 bytes to 382,151,661 bytes. Both decompressed streams had SHA-256
  `72777e7de87e7544b1b8b6744462342a69280dc962a9c8d004c611f06a261d33`.
  The same packaging command applies on ARM64.
- **AppImage** keeps 128 KiB random-read blocks and uses Zstandard level 22.
  The 3.0.60 x64 AppImage was 355,645,944 bytes including its runtime. Repacking
  its 354,701,312-byte padded SquashFS region produced 351,203,328 bytes, saving
  3,497,984 bytes. The extracted trees matched across 1,526 entries by path,
  mode, timestamp, link count, symlink target and SHA-256 of regular files.
  This measures a filesystem repack with squashfs-tools 4.6.1. Recheck the
  release AppImage, sidecar and update path with the pinned packager.
- **Windows** uses ZIP level 9 for ARM64 portable and solid LZMA2 ultra for
  the installer. Verify install and upgrade on both architectures. Allow for
  increased compression time and dictionary memory. Savings are unmeasured.
- **Apple** size targets, link-map accounting and native build changes are in
  [Apple app size](apple-app-size.md). The processed warning remains open.

## Shared source headers and TV downloads

The 3.0.60 webOS ARM IPK measured 79,836,482 bytes and the Tizen ARM tester
TPK measured 73,811,102 bytes. Both sizes exclude surrounding artifact ZIPs
and separate developer handoffs. Those releases, the Fire TV APK and the Linux
x64 portable bundle carried identical libretro and miniaudio headers.

Distributions with the RomM core host now stage both complete headers in
`host/include.tar.xz` beside the notices. Extraction recreates both original
`include/` paths. The pinned headers occupied 4,386,956 bytes before packing
and 519,616 bytes afterward. The Tizen and Fire TV ZIP members previously
occupied 721,067 bytes and the new archive took 519,776 bytes with raw DEFLATE
level 6. That comparison isolates the headers and excludes package metadata.
The restricted iOS build does not carry these headers.

## webOS desktop model exclusion

The Linux Flutter build stages the desktop ANVIL graph on webOS.
`VideoHost.webos` routes video to the system player or `tvmpv`, while
`_configureDesktopPme` requires `mpv` and the desktop provider runtime.
Only the webOS packager removes `anvil-s-540p.onnx` and repairs its Flutter
manifest. It retains the file when the TV MPV library is absent or any
desktop provider manifest, motion engine or ONNX Runtime library is present.
The native TV player, other models and ANVIL license stay intact.

The local repack reproduced the 79,836,482-byte 3.0.60 IPK with its original
SHA-256. Removing the graph and its manifest entry alone yielded 76,668,964
bytes. A size-only trial also applying the host header and sign-in asset
changes measured 72,301,184 bytes. This trial reuses the old
executable, which can still request the previous artwork. Only a fresh build
with the updated Dart code can be used for device testing or distribution.

## Implemented changes

| Platform | Change | Features and delivery retained |
| --- | --- | --- |
| Android phones/tablets | Three directly installable per-ABI APKs; ABI-specific native asset stages; common RomM source storage; bundled XZ motion packs; selected-provider extraction | ARM64, ARMv7, x86_64; existing update archives; all normal video, games, offline models and source notices |
| Fire TV | Physical ARMv7/ARM64 package; separate x86_64 emulator package and provenance; QA resolves the emulator sidecar | Physical TV support; emulator coverage; package, signer and version verification |
| Android Automotive | Dedicated audio entry point and native dependency profile; remove unreachable game, reader, video, visualizer and transcription payloads | Profile/PIN authorization, setup, music, podcasts, audiobooks, source connectors, downloads, Cast and native audio decoding |
| iOS | Shared emulator corresponding sources, existing verified speech profiles and final native bundle optimization | Device compatibility, runtime symbols, source notices and debug artifacts outside the IPA |
| tvOS | One shared source bundle; actual tvOS kernel icon-font subsetting; split Dart debugging information; final native optimization | TV-specific glyphs, native runtime contracts, source notices and external symbols |
| macOS | Pinned Sherpa/ONNX source build with only unconsumed operators removed; private Whisper export boundary; actual plugin selection; verified native optimization; separate ARM64/Intel DMGs | Universal DMG, complete public speech APIs, CPU/CoreML/XNNPACK settings, normal Whisper CPU/Accelerate behavior, signed updates and notarization recovery |
| Linux | Prevent libtorrent development-install leakage; remove build files; hardlink byte-identical loader paths; prune browser-only Whisper assets | Exact shared-library paths, native playback, internal DV resources, corresponding sources and external debug evidence |
| Windows | Prune browser-only Whisper assets; inspect final staged runtimes | Existing `/OPT:REF` and `/OPT:ICF`, MPV/audio codecs and external debugging information |
| webOS | Strip app-owned ELF files while proving allocated sections unchanged; remove static SDK files; prune browser-only Whisper assets | Flutter engine, MPV and separately qualified runtimes; original debug inputs; source/packaging provenance |
| Tizen | Equivalent checked native stripping; smaller exact corresponding-source archives; publish TPK and source separately from tester metadata | Re-signing instructions, exact source checksum, explicit unqualified tester status and external symbols |
| Roku | Deterministic allowlisted ZIP with a canonical profile even for arbitrary output names | Existing channel features; previous output survives failed size gate |
| Vega | Inspect all three actual `.vpkg` outputs before publication | All three target packages; SDK signing; unknown opaque payload sizes remain unknown |
| HarmonyOS | Release-default wrapper; reject stale build outputs; inspect every signed/unsigned HAP before publication | Native dependency preparation and SDK signing; explicit debug mode still available |

## Android model and source layout

All twelve offline models from the 3.0.60 Fire TV APK were decoded and compared
byte for byte with the revised packs. Their 75,987,344 original bytes took
23,551,192 bytes of XZ data in 3.0.60 and **22,053,496 bytes** in the new packs,
saving **1,497,696 additional bytes** before archive overhead. The GPU pack saves
1,102,016 bytes on each ABI. The Google Tensor pack saves 395,680 bytes on
ARM64. The generic NPU pack is unchanged. The new streams use four-byte
literal positioning and store the largest Tensor file first. The existing
manifest still supplies every offset, length and checksum.

The pure-Java XZ decoder has a 17 MiB decoder-memory limit, bounded manifest/file lengths and output sizes, per-model SHA-256 verification, temporary writes and atomic promotion. It expands only the selected model/provider closure and fallback, reuses verified installed native libraries where supported, and removes obsolete cache generations. It does not add vendor-native code downloads or require a network connection for bundled models. First-use cache bytes and latency still require device measurement.

Sources are deduplicated by exact content. The common source tree retains build recipes, license files and ABI-specific receipts. The checks reject cross-ABI metadata and unsafe links. The `v3.0.55` source duplication estimate must not be added directly to the model saving: current main already compressed parts of these source archives before this implementation.

The full ARM64 app retains supported vendor providers. ARMv7/x86_64 APKs omit incompatible ARM64 vendor payloads. Hardware detection chooses a provider at runtime; vendor names alone are not treated as evidence that an NPU implementation works.

## Automotive build contract

The existing Automotive distribution is now a real audio package. The normal app remains the full media app. Both build flags are required together:

```bash
ORG_GRADLE_PROJECT_pleazyngAutomotiveMedia=true \
  flutter build apk --release --target lib/main_automotive.dart \
  --dart-define=PLEAZYNG_AUTOMOTIVE_MEDIA=true
```

The wrapper `scripts/build_automotive_music.sh` supplies the paired native/Dart flags and refuses conflicting overrides. The release workflow supplies the same pair to APK and AAB builds.

Gradle compiles a filtered generated plugin registrant from its build directory without editing Flutter's generated source or the pub cache. Full-app OCR registration has a separate source set. The public AGP merged-assets transform removes only explicitly unused asset families and updates Flutter's asset manifests. The chapter classifier remains because cached audio playback metadata uses it. Missing Flutter assets are permitted only for the existing explicit native-validation Debug path; production output fails.

`android_package_profile.py verify-automotive` and the common package gate scan the **entire final APK/AAB inventory**. Every shipped ABI must retain MPV/player, FFmpeg codec/format/util/resampler and the FFmpeg JNI bridge. Transitive copies of excluded runtimes or assets fail the gate. Compilation, authentication/profile switching, offline playback, background playback and car-host navigation still need the real native build and device tests.

## Mac delivery and native speech

See [macos-package-size.md](macos-package-size.md) for exact pinned source/parser evidence and qualification commands.

New output names are `pleazyng-macos-arm64.dmg` and `pleazyng-macos-x86_64.dmg`; `pleazyng-macos.dmg` stays universal. Each native image must contain the requested slice before thinning begins. The selected slice is copied byte-for-byte; resources, source notices and framework links are retained. Failure leaves no partial architecture pair.

Thinning rebinds Dolby Vision provenance only after proving each retained slice's loaded code/data and export identity equals its universal source. LuaJIT receipts are also updated for unsigned packages and again after nested signing. Original build lineage is retained. The original universal app is not modified by thinning.

All three apps pass through the same nested signing pipeline, notarization input, stapling and package generation. Cold recovery restores the signed universal and both thin apps from one verified submission, rejects incomplete sets, and does not compile a new native runtime. Sherpa's sealed build provenance allows verification without the original native cache or pub cache. Its retained C API and the full Whisper bridge are checked on the delivered architecture set.

The native source build selects Python 3.10+ explicitly in both Mac workflow jobs. Verified ONNX outputs are cached as a complete ARM64/Intel pair, keyed by source, operators and the actual toolchain. Transfer verifies hashes, native architecture/provider contracts and license notices before and after copying. Failed or partial builds cannot publish a cache; completed outputs can survive a later unrelated packaging failure.

The approved historical recovery path has a separate workflow-pinned adapter. It checks the exact original-product/repair approval and both committed checkouts, rejects modern profile markers, executes the original frozen signing recipe, and keeps the historical app universal. Its current size findings remain observations. A missing file or receipt in a modern source build cannot select this exception; modern verification, archiving and packaging require all three apps.

The new Mac app selects a signed update feed using its running process ABI, including an Intel process under Rosetta. Legacy clients keep the universal feed. Both thin enclosures must be present and signed together; size metadata must match the actual archive. A verified legacy recovery can point architecture feeds at the signed universal package. Unsigned archives are never offered by the update feeds.

Actual native compiler/linker output, signing, notarization and speech-model execution are not established by the local unit tests. Do not replace their qualification with command-construction tests.

## Native stripping evidence

The existing released webOS package supplied eight app-owned ARM ELF inputs. Applying the checked strip operation preserved their allocated code/data sections byte-for-byte. Those binaries saved **93,641,532 bytes**; the bundled static libtorrent development library contributed another **97,587,664 bytes**. Together that is **191,229,196 bytes (182.37 MiB)** of raw staged payload. This includes the app AOT ELF, unlike an earlier narrower audit experiment. Do not add the two experiments together or call this a measured new IPK download size.

Pruning the four browser-only Whisper assets from that same native webOS asset tree saved **1,552,081 bytes** and preserved the other 156 manifest entries. Debug inputs and reports live outside the installable payload.

The actual current-source Roku development ZIP is **105,523 archive bytes**, **138,969 payload bytes**, 12 entries, with zero policy violations. Roku was already small; this is verification, not a claimed size reduction.

## Size policy and reports

`scripts/packaging/report_package_size.py` measures ZIP/TAR/IPK/DEB contents without executing them and inspects staged directories without following symlinks. It rejects malformed supported archives, unsafe or duplicate paths, excessive entry counts and bounded-size violations. Opaque DMG/7z/SDK containers retain actual archive bytes and explicitly unknown unpacked payload bytes; native staging inventories supply the separate payload measurement.

The inventory separates runtime payload from AAB upload-only debug/symbol metadata. It checks wrong ABI sets, incompatible vendor assets, duplicate model/source contents, build-only objects/libraries/debug payload and the Automotive audio contract. Corresponding-source archives are separately classified and retain build inputs intentionally.

`scripts/packaging/release_size_policy.json` contains initial ceilings. Updated 3.0.60 profiles permit 3% growth. Other measured 3.0.55 profiles permit 5%. Both use a 1 MiB minimum allowance. The v3.0.62 candidate includes the required Private Connections native component: its Automotive Play AAB measured 352,884,325 bytes against the old 339,164,108-byte ceiling, the Tizen tester TPK measured 78,853,193 bytes against 76,025,436, and the unsigned tvOS IPA measured 101,423,002 bytes against 100,290,986. Only these three profiles now allow the measured feature growth: 8% for Automotive Play and Tizen, and 5% for tvOS. The change retains a regression ceiling while allowing the tested package to pass; other profiles retain their existing allowances. After v3.0.62 qualifies, use its measured schema-2 manifest as the next release baseline so future comparisons return to the standard 3% or 1 MiB rule. The signed iOS payload also has a separate 246,726,066-byte cap. Roku 8 MiB, HarmonyOS 256 MiB and Vega 512 MiB are explicit initial limits, not measured baselines or claimed optimized sizes. Unknown profiles initially use the documented default until a qualified receipt replaces that provisional policy. These permissive first-build limits do not prove the package is small enough.

After a successful native release, adopt its qualified schema-2 manifest and pass `--baseline`; matching artifact/profile/representation pairs then reject growth greater than the larger of 3% or 1 MiB. Do not compare an APK with its wrapping TAR, an AAB upload with a device download, or a universal DMG with a thin one.

```bash
python3 scripts/packaging/release_sizes.py path/to/final-packages/* \
  --output build/package-size.json --enforce
python3 scripts/create_release_checksums.py artifacts \
  --source-sha "$PRODUCT_SOURCE_SHA" --workflow-sha "$WORKFLOW_SOURCE_SHA" \
  --enforce-size-policy --baseline-size-manifest previous-qualified-release-size-manifest.json
```

Fresh release assembly enforces structural and size policy. Verified immutable legacy reuse remains measured and reports historical violations, without silently rewriting old artifacts. Platform packaging checks run on their new outputs. Release checksums also cover architecture appcasts, Fire TV provenance and Tizen source/installer receipts. External diagnostic artifacts retain debug inputs separately; they are not release runtime assets.

## Required completion gates

1. Dispatch an all-platform **build** from the new committed source using compatible available hosted/JIT capacity. Include webOS only on its verified 60 GiB-capable route. Keep ordinary and Apple Store outputs distinct. Do not rerun an old workflow and label it a build of these changes.
2. Inspect exact final APK/AAB/IPA/DMG/Linux/Windows/IPK/TPK outputs and publish their schema-2 size evidence. Compare archive, raw runtime payload and device-installed bytes independently.
3. Run Android full-app and Automotive smoke tests, all three Android ABIs, physical Fire TV plus the x86_64 emulator, and neural provider/model fallback and corruption/recovery tests. Verify first-use cache storage and bounded memory on representative devices.
4. Run Mac ARM64 and Intel app launch, speech, playback/DV fallback, code-signing, notarization, Gatekeeper and update transitions from an existing universal installation. Run iOS/tvOS device and store-profile qualification; retain tvOS font evidence.
5. Install Linux x64/arm64 and Windows x64/arm64 packages; verify native library resolution, playback, torrent functions and updates. Install webOS/Tizen on their target TVs, retaining explicit qualification status. Run the Vega/HarmonyOS SDK builds and installation checks.
6. Obtain App Store Connect's processed download-size report. Local IPA bytes do not prove an iOS sub-200 MB processed result.
7. Promote the measured qualified manifest into the next regression baseline. No optimized release was published by the implementation task.

Example invocation from a runner environment with Actions dispatch access, without creating a release:

```bash
gh workflow run build.yml --repo snapetech-org/pleazyng --ref main \
  -f action=build -f mode=release -f runner_pool=hybrid \
  -F include_webos_build=true -F include_apple_store_build=true \
  -F prepare_homebrew_cask=true
```

The implementation workspace has no Android SDK or Apple/Windows SDK. The available GitHub connector supports code writes, Actions log/artifact inspection and failed-job retries, but exposes no new-workflow dispatch operation. Native qualification remains pending a fresh source build through an environment with that capability. An older release retry does not qualify these changes.

### Apple JIT SDK setup

Connector inspection of [run 378](https://github.com/snapetech-org/pleazyng/actions/runs/49634625532) identified an existing SDK setup failure: the cache helper rejected the launcher's `_work` symlink above `RUNNER_TEMP`. That run used the new workflow with the immutable `v3.0.57` product (`5ef3fc93fb4ef203bc2b1fd3bf2d050e15882998`), and failed before compilation or size checks. It supplies no package-size qualification.

Current source now resolves the launcher-owned job temporary directory before appending the cache's relative path. Symlinks inside the cache, paths outside the job temporary directory, ownership violations and invalid SDK hashes remain rejected. The regression fixture covers the observed launcher alias while retaining the cache protections. This repair applies to fresh source builds; it does not rewrite the frozen product.

## Decisions retained

No new on-demand native payload service was introduced. Bundled offline motion functionality, full-app platform features, exact required corresponding source and notices remain. Codec/renderer consolidation is a separate compatibility-sensitive project and was not used as a packaging shortcut. No feature or runtime compatibility claim is inferred from a smaller file alone.

### Private ELF code and emulator PCM playback

Following the [Android NDK symbol visibility guidance](https://developer.android.com/ndk/guides/symbol-visibility),
optimized ELF builds use target-specific anonymous export maps and section
garbage collection. They preserve Java entry points, library lifecycle hooks,
the LiteRT motion interface, the public emulator proxy and libretro functions.
The worker retains its JNI entry point. Its internal audio functions are linked
inside the worker. The emulator host already receives decoded PCM, so miniaudio
builds the device layer, conversion, resampling and platform backends without
the independent file readers, writers, synthesis and node graph.

Linux x64 paired measurements used GCC 14 Release builds, the header and core
sources from the 3.0.60 Fire package, and identical stripping. The Gambatte
comparison compiled the corresponding target and visibility settings in
isolation. Both libraries loaded and returned the same API versions. All 20
proxy functions and 25 libretro exports remained present.

| Stripped component | Before (bytes) | After (bytes) | Raw DEFLATE level 6 saving (bytes) |
| --- | ---: | ---: | ---: |
| Emulator proxy | 819,712 | 228,392 | 266,999 |
| Gambatte | 3,155,680 | 2,215,416 | 89,752 |

These are component results. The Android symbol inventory of the nine
affected libraries in the prior Fire APK matched 146 public exports per ABI
out of 15,454 definitions on ARM64 and 15,479 on ARMv7. It cannot predict
the final linked APK size. Recheck the packaged symbols, JNI startup,
subtitles, playback, motion, visualizer and game sessions on each target.
The Linux packaged-worker test requires Landlock ABI 3 or later. A failed
probe on a host without Landlock does not qualify emulator playback.
