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

## Further opportunities

These candidates need additional runtime or native-build work before their
savings can be included in a release estimate:

- **Lossless font packing:** XZ containers with a 4 MiB dictionary restore both
  original TTFs byte-for-byte and reduce their combined compressed payload from
  8,364,340 to approximately 6,609,096 bytes: **1,755,244 bytes gross**. The fonts
  also serve EPUB, karaoke PDFs and Linux UI fallback. Shipping this requires a
  shared background decoder/cache, output-size and hash checks, atomic writes,
  and deliberate Flutter font registration. A standalone Linux AOT test with
  the locked `archive` 4.5.2 decoder took 552 ms and 63 ms for the two fonts,
  with about 40 MB process RSS. These figures exclude hashing, font loading and
  cache writes and do not predict iPhone timing. Decoder code size must be
  included in the net result. The production fonts remain unchanged.
- **A narrower Sherpa framework:** the old IPA contains a 26,191,536-byte
  framework (9,767,495 ZIP bytes) with real TTS and speaker-diarization code.
  Pleazyng's Sherpa consumer uses Moonshine offline recognition and Silero VAD;
  read-aloud uses FlutterTts separately. Upstream v2.0.1's
  `SHERPA_ONNX_ENABLE_TTS=OFF` and
  `SHERPA_ONNX_ENABLE_SPEAKER_DIARIZATION=OFF` preserve the corresponding C API
  stubs, so the existing eager Dart bindings can remain compatible. This needs
  a pinned native build and verified XCFramework replacement, then CoreML and
  forced-CPU transcription checks. The framework's full size is not the saving.
- **Further native compiler work:** Runner's Release `-Osize` does not propagate
  to CocoaPods targets or the independently built DV runtime. Those are
  additional measurement targets. Keep DV/FEL traits and dependencies intact
  and validate playback performance. Blanket LTO is unsuitable: Sherpa's
  upstream build specifically excludes iOS from its automatic LTO path.

The two fonts have intentionally disjoint character coverage. Dropping font
glyphs, switching silently to system fonts, or removing Whisper would change
functionality. FFmpeg code also exists in both MPV and Aether, but the packaged
versions use different ABIs; sharing a single build requires a native migration.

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
or `.app` directory to `.app` directory.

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
