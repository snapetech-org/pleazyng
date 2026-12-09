# Apple app size

Keep the largest reported iOS download variant at or below **195,000,000 bytes** to
leave room beneath the **200,000,000-byte** cellular warning threshold. This is
a download budget, not an IPA upload-size or installed-size limit. Apple can
change its estimates when encrypting and recompressing the app for distribution.
The local and App Store Connect reports deliberately do not claim a confirmed
final distribution size.

## Changes and preserved behavior

- Colored Flutter brand marks share `assets/pleazyng.webp`. The adaptive preview
  shares `assets/pleazyng_adaptive_foreground.webp`. The equivalent source
  exports remain available to native branding generators but are not bundled
  repeatedly. Monochrome and light/dark wordmarks retain their distinct assets.
- Runtime logos, the adaptive preview and both wordmarks use smaller lossless
  WebP exports generated from the same approved artwork. Native PNG exports
  remain byte-for-byte unchanged; every decoded runtime RGBA pixel matches.
- The 3840 × 2560 product illustration uses lossless WebP. Its dimensions,
  alpha and every decoded RGBA pixel match the approved PNG. The PNG remains
  the checksum-pinned source. `generate_brand_assets.py` regenerates and checks
  the runtime WebP and records the helper scripts in the branding manifest.
- Connector marks reference a curated set of constant Simple Icons glyphs
  instead of the entire runtime glyph/color catalogs. Existing provider aliases
  remain, and other providers use the existing Brandfetch or monogram fallback.
- All 37 translation locales retain their typed getters, plural rules and
  regional/English fallbacks. Slang's unused global dynamic lookup maps are
  disabled in `slang.yaml`. RomM's 168 message IDs use a separate generated
  typed lookup, including Slang's sanitized reserved-word getters. The normal
  `scripts/codegen.sh` pipeline regenerates both catalogs and that lookup.
- Both Unicode fonts, all 13 built-in GLSL shaders and the 6,029-profile AutoEq
  catalog ship as XZ resources. The readable originals remain maintenance
  sources. The shared decoder restores every original byte, checks both packed
  and decoded SHA-256/length pins, and bounds its dictionary to 4 MiB and output
  to the known source size. No glyphs, shader coefficients or EQ values change.
- Font extraction is shared by subtitles, EPUB HTTP responses, karaoke PDFs and
  Linux UI fallback. Work runs in background isolates. Cache writes are atomic;
  corrupt, truncated or purged copies are repaired. Concurrent consumers share
  one decode. EPUB/PDF/UI retain verified in-memory bytes if cache storage is
  unavailable. Linux registers the same two fallback families before its first
  localized frame; other platforms load them on demand. The font service does
  not retain large decoded buffers after requests complete.
- External-player icons are scoped to their actual platforms; iOS keeps VLC,
  Infuse and Outplayer. Wakelock's JavaScript fallback is web-only. Android's
  native-only subtitle instrumentation gets the original test font in its test
  APK, without putting a raw duplicate back into the production app.
- iOS CocoaPods prepares a task-owned Sherpa 2.0.1 device framework from pinned
  source with unused TTS and speaker diarization implementations disabled. All
  ASR/VAD code, CoreML/CPU paths, C API stubs and the original simulator slices
  remain. Source, ONNX Runtime and build dependencies have exact SHA-256 pins.
  The builder checks all original C exports, eager Dart bindings, struct-layout
  headers, deployment floor, system-only dependencies and signatures. It never
  modifies the pub cache. New direct consumers of the disabled APIs fail the
  profile check instead of silently acquiring unsupported behavior.
- Release Swift CocoaPod glue and the separate Apple DV runtime use `-Osize`.
  Prebuilt media/DSP libraries keep their existing optimization. No blanket LTO
  or codec removal is introduced. iOS compiled size and runtime performance of
  these native changes still require the next macOS archive/device run.
- The bundled ANVIL ONNX graph is scoped to Windows and Linux in `pubspec.yaml`,
  matching its only consumer's platform guard. Those platforms keep offline
  Neural playback. Apple's native VideoToolbox route and Android's separate
  LiteRT/QNN model paths do not load this desktop graph.
- All 23 alternate iOS icons keep their identifiers and original 1024-pixel
  marketing art. Explicit iPhone/iPad icon-size slots let asset compilation
  select runtime renditions. The primary Icon Composer asset stays intact.
  `ios_app_icon_assets.py` derives the slots from the approved originals.
- Runner Release uses asset-catalog space optimization and Swift `-Osize`.
  The final signed iOS Release phase strips local/debug symbols from copied
  dynamic frameworks only when they have removable symbols. It verifies
  external symbol records, export tries and Mach-O UUIDs, re-signs each changed
  framework with the build identity, and verifies its signature before
  replacing the original. External dSYMs remain available.
- That phase also removes only the four known Whisper web-only payload files
  (`README.md`, JavaScript loader, worker and WebAssembly) and repairs Flutter
  asset manifests. Native speech and playback libraries remain. Debug,
  simulator and unsigned builds skip this final signed-bundle operation.

Changes are staged outside the app and the original framework remains intact
if stripping, export checks or signing fail. The host app is signed by Xcode
after the phase. Source frameworks and dependency caches are not modified.

## Evidence from the starting package

The audited signed iOS artifact was marketing version **3.0.52**, build **214**,
with SHA-256
`feab3b148ead7290ae9a09db33b1bdd4960284d5dd6fe4bcff6d25c5066a0d48`.
It came from [build run 47285860486](https://github.com/snapetech-org/pleazyng/actions/runs/47285860486).
The warning email did not include a build number, so this artifact is not
proven to be the exact upload behind the 212.9 MB warning.

| Item | Measurement | Meaning |
| --- | ---: | --- |
| Redundant Flutter logo copies | 2,474,892 ZIP bytes | Removable copies inside this IPA's app payload |
| Whisper web-only assets | 517,005 ZIP bytes | Removable native-irrelevant resources |
| Original 4K PNG | 6,239,858 bytes | Source artwork size |
| Lossless 4K WebP | 4,175,136 bytes | 2,064,722 fewer raw resource bytes, identical decoded pixels |
| Existing Simple Icons font | 932,852 ZIP bytes | Current payload before constant-glyph subsetting |

Do not add unlike measurements and call the result an App Store saving. The
native asset catalog contained both device families, and the IPA included
external symbols. Device thinning and external-symbol removal are not
additional guaranteed download savings. Icon catalog, font, native code and
Apple processing results must be measured on the next signed build.

## Additional measured reductions

The second pass builds on the first asset/icon/symbol changes. These are
additional changes relative to commit `6b6cecf`, not a recount of that work.

| Change | Measured reduction | Scope of the measurement |
| --- | ---: | --- |
| Omit desktop ANVIL graph from iOS | 3,431,923 raw bytes; 3,172,177 ZIP bytes in the audited IPA | The model remains bundled on Windows/Linux, its only consuming platforms |
| Five lossless runtime logo exports | 410,745 raw bytes; 395,743 compressed resource bytes | Old IPA entries compared with new raw DEFLATE level-6 streams; pixels and dimensions are identical |
| Remove generated Slang dynamic maps | 12,923,058 generated source bytes | 28,604,240 → 15,681,182 bytes across the same 38 generated files/37 locales; compiled AOT savings require a build |

The two resource changes account for approximately **3.57 MB** of additional
compressed resource reduction under that comparison. Translation source bytes
are not download bytes and are excluded from that total.

The exact locked Slang 4.18.0 generator reproduced the baseline catalogs
byte-for-byte before changing `flat_map`. After regeneration, removing only the
old map extensions, constructor registration, dynamic operator and its comments
from the baseline yields the same remaining generated source. Typed locale
bodies, inheritance, plural handling and Apple Store gates are preserved.

For iOS archives whose product pubspec declares the desktop-only model, the
IPA verifier rejects both the model payload and a stale manifest entry referring
to it. This check is separate from the first release's Whisper cleanup check;
new workflow tools derive both requirements from the selected product source,
so historical releases retain their original checks. Platform asset tests
ensure that Windows/Linux retain the checksum-pinned graph and its license.

## Third reduction pass: lossless resources and native build integration

This pass is additional to the two earlier rounds above. The source baseline
is `b3a5ddf` (3.0.57), which already contains `1b8ebb2`. Resource comparisons use
raw DEFLATE level 6 on each old/new asset; they exclude ZIP record overhead,
metadata/AOT code and Apple's processing. Decimal MB are used below.

| Change | Before | After | Additional compressed resource reduction |
| --- | ---: | ---: | ---: |
| Both complete Unicode fonts | 8,364,340 bytes | 6,609,104 bytes | 1,755,236 bytes |
| All 13 built-in shaders | 1,151,787 bytes | 948,953 bytes | 202,834 bytes |
| Full AutoEq catalog | 226,801 bytes | 185,356 bytes | 41,445 bytes |
| iOS-irrelevant player icons and wake-lock JavaScript | 75,361 bytes | 0 bytes | 75,361 bytes |
| **Total resources** | | | **2,074,876 bytes (2.075 MB)** |

The font/shader/catalog source files total 20,877,354 bytes; their packed
resources total 7,741,008 bytes. This is a **13,136,346-byte bundle-resource
reduction before code/metadata**, not a net installed-size claim: original
fonts and requested shaders are restored into app cache when needed. Cache
materialization already existed for MPV fonts/shaders, and the same files now
also serve EPUB/PDF/UI consumers.

Normal LZMA2 preset 9 measured smaller than extreme preset 9 for both fonts
with the same 4 MiB dictionary. Shader generation chooses the smaller of those
two encodings per file; AutoEq uses preset 9. CRC64 is retained, with independent
SHA-256 verification. The normal codegen pipeline regenerates all packed assets
and metadata; its isolated stale-output check now includes binary outputs.

The shared production decoder was also compiled in a **standalone Linux x64
AOT probe**, using the locked archive 4.5.2 and crypto 3.0.7 packages. Against a
file/SHA baseline, the probe added 106,672 raw executable bytes / 49,647
DEFLATE bytes. Decoding and both checksum checks took approximately 614 ms for
the primary font and 63 ms for the Hangul font, with about 39.3 MB process RSS.
These are host observations, not iPhone timing, a full app AOT delta or a net
App Store saving. The real app already uses archive decoding elsewhere, so
some decoder code can already be retained; only an actual app build can settle
the incremental cost.

### Native framework qualification

`scripts/apple/build_sherpa_ios.py` integrates the narrower device framework
into the next normal CocoaPods preparation. It builds only the device arm64
slice and copies upstream simulator slices unchanged. Its cache key includes
source/dependency inputs, compiler/SDK identity, original plugin files and the
Dart binding file. Cached outputs are checked against the recorded hashes.

The source configuration compiled successfully on Linux with Sherpa 2.0.1 /
ONNX Runtime 1.28.2. All 130 eager Dart C-API lookups resolved, and the used
checksum-pinned Moonshine tiny and Silero VAD models initialized and produced
a speech segment on the CPU path. Compared with the exact locked official
full Linux package, the narrowed build produced identical transcript and
segment boundaries. This validates that configuration on Linux, not CoreML
or iOS execution. The iOS
builder additionally requires equality with the stock framework's 182 Sherpa
exports, retained CoreML linkage, the iOS 13 deployment floor and unchanged
C header layouts. Device binary size and DEFLATE measurements are recorded in
`build/ios-sherpa-native/<key>/build-receipt.json` when the macOS build runs.
The builder labels runtime qualification separately from these binary checks.
The signed-archive report includes that receipt only after its source/output
hashes and the exported IPA's runtime-section/ABI fingerprint agree; the
fingerprint permits re-signing and local-symbol stripping.

**No iOS native-framework saving is counted in the resource table.** The iOS
build, device CoreML/CPU transcription and playback/performance qualification
remain unexecuted here. No hosted CI build was dispatched for this pass.

### Remaining size boundary

The audited assets now have no raw font/shader/catalog duplicates, unused iOS
player icons or native-irrelevant wake-lock JavaScript. Constant icon references
permit Flutter's existing icon tree shaking; no runtime icon catalog or
`--no-tree-shake-icons` setting was found in the audited paths. Native PNG/icon
sources and source-only models that do not ship are not additional download
savings.

Further material candidates require native migration or measured release
experiments. FFmpeg is present in both MPV and Aether under different ABIs;
sharing one build requires migrating and testing both consumers. Removing
Whisper, font glyphs, locales, alternate icons, codecs or active recognition
models would change functionality. Broader compiler/linker changes require
playback/transcription performance evidence. Sherpa upstream excludes iOS from
its automatic LTO route, so blanket LTO remains unsuitable.

These are limits of the completed audit, not proof of a global minimum binary
size. The next signed build is needed to measure total AOT/native savings and
Apple's processed download variants. The original 212.9 MB warning is not
resolved by resource arithmetic alone.

## Local package report

`build_apple_store_archive.py` writes `pleazyng-ios-size-report.json` beside the
IPA; tvOS gets the corresponding report when the reporter is available. The
existing signing-report artifacts retain these sidecars. The iOS signing report
also embeds the cleanup receipt, whose app identity must match the exported IPA.
New iOS sources containing the optimization phase must pass the final IPA check
for both remaining web resources and stale manifest entries. Historical
immutable sources that predate the phase remain inspectable.

To inventory or compare packages without running a build:

```sh
python3 scripts/apple/report_app_size.py \
  --input previous.ipa --output previous-size.json
python3 scripts/apple/report_app_size.py \
  --input candidate.ipa --output candidate-size.json \
  --baseline previous-size.json
```

The report separates app payload, external files, framework code, fonts,
catalogs, other assets and exact duplicates. Compare like formats: IPA to IPA,
or `.app` directory to `.app` directory. Packed TTFs remain in the report's
font category.

The archive verifier reads packed-resource expectations from the selected
product source, validates all 16 resources and asset manifests, and rejects
raw duplicates, missing/corrupt/stale packed data or a FontManifest that bypasses
the loader. Historical sources without packing retain their original contract.

If Xcode produced an App Thinning Size Report, qualify its largest estimated
compressed variant explicitly:

```sh
python3 scripts/apple/report_app_size.py \
  --input candidate.ipa --output candidate-size.json \
  --app-thinning-report '/path/to/App Thinning Size Report.txt' \
  --max-download-bytes 195000000
```

This exits 2 when the estimate exceeds the budget. A budget without a thinning
report is rejected; raw IPA bytes cannot silently pass a download-size gate.

## App Store Connect qualification

After normal iOS delivery verifies the exact build as `VALID`, Fastlane calls
`scripts/stores/apple_download_sizes.py`. It appends
`download_size_qualification` to the existing archived processing receipt.
It verifies app ID, bundle ID, platform, marketing version, build number and
ASC build ID before reading main-app per-device metrics. It uses GET requests
only and never uploads, withdraws a build or changes review state.

The receipt records each device/OS variant, the largest reported download and
install sizes, `within_target`, `within_cellular_limit`, and
`metrics_complete`. Empty, pending, incomplete or unavailable metrics cannot
qualify. A known oversized variant fails qualification even if another variant
is pending. A successful upload remains successful when size metrics are not
yet available; this condition is recorded as unknown. No automatic re-upload or
polling loop follows.

Rerun against the exact processing receipt with the normal Apple API environment
variables (`APPLE_API_ISSUER_ID`, `APPLE_API_KEY_ID`, `APPLE_API_PRIVATE_KEY`):

```sh
python3 scripts/stores/apple_download_sizes.py \
  --processing-receipt /path/to/apple-processing-receipt.json --strict
```

`--strict` exits 2 unless all reported variants meet the 195 MB target. Omit
`--strict` to record results without a failing status. Results still have
`final_distribution_size_confirmed: false`, reflecting Apple's published
estimate caveat. Missing data is a reason to check the processed build again,
not evidence that a smaller upload has solved the cellular warning.

## Validation of this reduction pass

41 focused tests passed on the repository-pinned Flutter 3.47.8 engine. They
used the actual app source/assets in an isolated dependency harness, excluding
unrelated global secure-storage test initialization; this is component runtime
validation, not a full app build. Coverage included:

- byte-for-byte restoration of both fonts and shader sources;
- packed corruption, checksum, dictionary-size and decoded-output bounds;
- font cache corruption, truncation, purging, concurrency and retry;
- Linux UI font registration, with every rendered RGBA pixel compared against
  the original fonts for Latin, Cyrillic, Japanese, Arabic, Hindi and Hangul;
- multilingual PDF creation with the original Hangul fallback;
- actual EPUB HTTP GET/HEAD font routes, lengths, MIME types and SHA-256;
- subtitle font family metadata and cache recovery before a later player opens.

The normal focused test command in a resolved checkout is:

```sh
flutter test \
  test/utils/packed_asset_test.dart \
  test/services/bundled_fonts_test.dart \
  test/mpv/font_loader_test.dart \
  test/services/shader_asset_loader_test.dart \
  test/sources/bundled_reader_fonts_test.dart
python3 scripts/codegen/pack_bundled_fonts.py --check
python3 scripts/codegen/generate_packed_shaders.py --check
python3 scripts/codegen/pack_autoeq.py --check
```

The same production decoder separately restored all 13 shaders and the full
AutoEq catalog exactly. The final combined Python run passed 110 focused tests
covering package reports, IPA verification, archive integration, code generation,
platform model assets, Sherpa build/cache/receipt checks and DV build settings.
Native-source compilation, symbol lookup and real CPU recognition/VAD provide
additional evidence; iOS and CoreML runtime validation remain separate.

## Validation before the next release

Regenerate branding with the pinned Pillow version, run its source/export
checker and the focused Python tests, and run the affected Flutter widget tests
where the Flutter toolchain is available. On macOS, the next signed archive
must complete the real stripping/signing checks and produce the receipts.
Confirm the default and alternate home-screen icons, authentication artwork,
provider marks, native speech and playback on a device. Use the normal release
build and delivery flow to obtain processed per-device measurements.

## Primary references

- [Apple: View builds and metadata](https://developer.apple.com/help/app-store-connect/manage-builds/view-builds-and-metadata/)
- [Apple: Read build information](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-builds-_id_)
- [Apple: List build bundle file sizes](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-buildbundles-_id_-buildbundlefilesizes)
- [Apple: Configure an app icon](https://developer.apple.com/documentation/xcode/configuring-your-app-icon)
- [Flutter: Measuring app size](https://docs.flutter.dev/perf/app-size)
- [Flutter: Platform-specific assets](https://docs.flutter.dev/ui/assets/assets-and-images#platform-specific-assets)
- [Slang 4.18.0 configuration](https://pub.dev/packages/slang/versions/4.18.0)
- [Archive 4.5.2](https://pub.dev/packages/archive/versions/4.5.2)
- [Sherpa v2.0.1 iOS shared-framework build](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/build-ios-shared-sherpa-with-static-onnxruntime.sh)
