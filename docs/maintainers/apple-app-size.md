# Apple app size

Keep the largest reported iOS download variant at or below **195,000,000 bytes** to
leave room beneath the **200,000,000-byte** cellular warning threshold. This is
a download budget, not an IPA upload-size or installed-size limit. Apple can
change its estimates when encrypting and recompressing the app for distribution.
The local and App Store Connect reports deliberately do not claim a confirmed
final distribution size.

## Changes and preserved behavior

- Colored Flutter brand marks share `assets/pleazyng.png`. The adaptive preview
  shares `assets/pleazyng_adaptive_foreground.png`. The equivalent source
  exports remain available to native branding generators but are not bundled
  repeatedly. Monochrome and light/dark wordmarks retain their distinct assets.
- The 3840 × 2560 product illustration uses lossless WebP. Its dimensions,
  alpha and every decoded RGBA pixel match the approved PNG. The PNG remains
  the checksum-pinned source. `generate_brand_assets.py` regenerates and checks
  the runtime WebP and records the helper scripts in the branding manifest.
- Connector marks reference a curated set of constant Simple Icons glyphs
  instead of the entire runtime glyph/color catalogs. Existing provider aliases
  remain, and other providers use the existing Brandfetch or monogram fallback.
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
