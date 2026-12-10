# Apple app size

Keep the largest reported iOS download variant at or below **195,000,000 bytes** to
leave room beneath the **200,000,000-byte** cellular warning threshold. This is
a download budget, not an IPA upload-size or installed-size limit. Apple can
change its estimates when encrypting and recompressing the app for distribution.
The local and App Store Connect reports deliberately do not claim a confirmed
final distribution size.

Every complete GitHub release assembly now also emits
`release-size-manifest.json`, included in the attested `SHA256SUMS.txt`. It records
the byte size and SHA-256 of each final staged release asset, along with the
verified product source and assembling workflow commits. This closes the
component-to-package accounting loop for those artifacts. IPA/DMG bytes remain
separate from Apple's processed per-device downloads; the existing
`scripts/stores/apple_download_sizes.py` receipt is still required for that
measurement. Neither report supplies runtime memory or production P90 evidence.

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
  Plain literals and safely tokenized parameterized text share inherited typed
  methods and lossless per-locale tables. Complex expressions, formatting and
  plural logic remain generated Dart. Store-only text has separate catalogs
  behind its original compile-time gate.
- Widget localization dispatch retains the official Flutter classes for all
  37 UI locales and every region/script variant of their 32 language codes.
  It no longer roots widget translations for languages the UI cannot select.
  Independent Intl formatting-locale choices and Flutter's date initialization
  remain complete. The pinned generator runs in the canonical codegen pipeline.
- Unicode normalization retains all Unicode 17 data and all four normalization
  forms. A pinned local copy of `unorm_dart` stores its read-only native table
  as constants; web targets keep the exact original table representation.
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
  source with the app's Moonshine recognition, Silero VAD, CoreML/CPU paths,
  supporting APIs and original simulator slices retained. Unused upstream
  implementations are excluded while their C entry points remain available for
  Dart's eager binding lookup. Source, ONNX Runtime and build dependencies have
  exact SHA-256 pins.
  The builder checks all original C exports, eager Dart bindings, struct-layout
  headers, deployment floor, system-only dependencies and signatures. It never
  modifies the pub cache. The complete app consumer and published Dart wrapper
  sources are pinned; new API, model or provider usage requires profile review
  before the build can proceed.
- The static ONNX Runtime within that device framework is built from pinned
  source with unused operator registrations excluded. CPU, CoreML and XNNPACK,
  full ONNX/ORT loading, graph optimizers, exceptions and all types/versions of
  retained operators remain. The iOS 13 deployment floor is explicit and checked
  in every archive member. A separately keyed native cache persists verified
  outputs across normal Apple build runners.
- Release Swift CocoaPod glue and the separate Apple DV runtime use `-Osize`.
  Prebuilt media/DSP libraries keep their existing optimization. No blanket LTO
  is introduced. All playback decoders remain; the separately reviewed registry
  below removes only encoder implementations without an app consumer. iOS
  compiled size and runtime performance of these native changes still require
  the next macOS archive/device run.
- The source-built Whisper pod exposes its complete 31-function Dart bridge
  and four framework identity symbols in Release iPhoneOS builds. Its linker
  can discard implementation entry points without live callers. Pinned source,
  model formats, backend options, simulator and other platform settings remain.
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

### Boundary identified after the third pass

The audited assets now have no raw font/shader/catalog duplicates, unused iOS
player icons or native-irrelevant wake-lock JavaScript. Constant icon references
permit Flutter's existing icon tree shaking; no runtime icon catalog or
`--no-tree-shake-icons` setting was found in the audited paths. Native PNG/icon
sources and source-only models that do not ship are not additional download
savings.

Further material candidates require native migration or measured release
experiments. FFmpeg is present in both MPV and Aether under different ABIs;
sharing one build requires migrating and testing both consumers. Removing
Whisper, font glyphs, locales, alternate icons, playback decoders or active recognition
models would change functionality. Broader compiler/linker changes require
playback/transcription performance evidence. Sherpa upstream excludes iOS from
its automatic LTO route, so blanket LTO remains unsuitable.

These were limits of that audit, not proof of a global minimum binary
size. The next signed build is needed to measure total AOT/native savings and
Apple's processed download variants. The original 212.9 MB warning is not
resolved by resource arithmetic alone.

## Fourth pass: compiled localization and unused native implementations

The larger audit compares the signed **3.0.52 (214)** baseline with the unsigned
**3.0.57 (216)** artifact from [run 48199659727](https://github.com/snapetech-org/pleazyng/actions/runs/48199659727).
The latter has SHA-256
`98a0b6a929b3622883afd06f3dd57e4ee5ea12f3fec072d57e8d49aa6b392e7d`.
These are different product profiles: the unsigned ordinary product includes
features and corresponding-source resources already excluded from the Store
profile. Their total sizes are **not** a before/after optimization comparison.
The [machine-readable audit](apple-size-audit-2026-12-09.json) records their
identities, native sections, framework groups and resource experiments.

### Plain translation text, shared typed getters

Slang remains the canonical generator. A following generation step packs only
plain text getters whose semantics are safe across the complete locale graph.
English literals remain an immediate fallback. The inherited typed getter
reads its class's locale table, avoiding a separate implementation of that
getter in every locale. At this pass, parameterized messages, plural
expressions, number formatting, linked expressions and Apple Store gates kept
their generated Dart implementations; the fifth pass below extends safe
sharing to simple parameters and separately gated text.

The tables are lossless XZ encoded inside the corresponding deferred Dart
libraries. They are decoded lazily and cached once per locale. This keeps
all 37 languages offline and preserves synchronous constructors, `buildSync`,
`$copyWith`, regional fallback and ordinary asynchronous locale selection.
The generated class determines the language; supplying different metadata does
not unexpectedly change its text. This is executable/data deduplication,
without dropping locales or replacing the typed translation API.

A standalone Linux AOT program deliberately accessed the complete translation
surface, including otherwise unused keys. It measured:

| Full-access localization probe | Canonical classes | Packed plain getters | Difference |
| --- | ---: | ---: | ---: |
| Normal AOT executable | 44,074,864 | 19,843,736 | **24,231,128 fewer bytes** |
| Store AOT executable | 43,003,864 | 18,741,144 | **24,262,720 fewer bytes** |
| Normal raw DEFLATE level 6 | 12,493,917 | 6,953,104 | **5,540,813 fewer bytes** |
| Store raw DEFLATE level 6 | 12,192,846 | 6,630,232 | **5,562,614 fewer bytes** |

Each profile compared **1,662,003 returned values** with identical output,
or **3,324,006 values** across both profiles. The comparison includes all 37
locales, all 5,224 getters, 543 parameterized/plural methods across eight counts
and three formatting locales, custom plural resolvers, direct constructors,
asynchronous/synchronous locale building, and copies with ordinary or deliberately
mismatched locale metadata. Both sides retain the same production decoder,
which fonts and shaders already require. The full-access probe retains keys
that the actual app may already tree-shake. **These are not measured iOS
application or App Store savings.** The Apple AOT result must come from the
next archive. The [compact comparison receipt](packed-translations-audit-2026-12-09.json)
records the compiler, inputs, executable hashes, output hashes and timings.

To reproduce both comparisons from a resolved checkout without changing it:

```sh
python3 scripts/localization/measure_packed_translations.py \
  --output /absolute/scratch/packed-translations-comparison
```

The harness regenerates canonical Slang 4.18.0 output, applies the Store
postprocessor and packing recipe, and first requires byte equality with the
checked-in generated files. The normal code-generation check and DV platform
workflow use the same complete canonical pipeline.

The 36 non-English sparse catalogs contain 5,577,009 uncompressed JSON bytes.
XZ packs them into 1,265,084 bytes before base64 encoding. Fresh-process first
getter calls had a median of approximately **6.0 ms**, a maximum of **9.2 ms**
for Bengali, and **7.6 ms** for the two-table French-Canadian fallback. The
largest measured first-getter RSS increase was about **1.70 MB** (Portuguese). Warm getter
calls were below the microsecond timer's resolution. These are Linux host
measurements, not iPhone latency or full-app memory figures. Gzip was also
tested in the initial feasibility probe; XZ was smaller without a measured
decode-speed disadvantage. The app already retains the bounded XZ decoder for
fonts and shaders.

### Remove native SDKs with no iOS consumer

The iOS CocoaPods graph now follows the existing product code paths:

- Amazon billing uses `flutter_inapp_purchase` only on Android. iOS retains
  `in_app_purchase_storekit`; its second StoreKit implementation, OpenIAP, and
  the Amazon bridge are omitted. An accidentally supplied Amazon build define
  cannot divert iOS purchases into the Android-only provider.
- Sentry's native SDK and bridge are included when `ENABLE_SENTRY=true`.
  Ordinary builds already disable Sentry. Their native dependency and plugin
  registration now match that setting. Changing the setting requires matching
  Pods; the build detects a stale profile before compilation.
- The `webview_flutter` implementation is used only by the Tizen surface.
  iOS keeps its actual `flutter_inappwebview_ios` implementation and drops the
  unused second WebView bridge.
- ML Kit translation keeps its model manager, translation engine, language
  runtime and model download/delete/status paths. A private copy of the pinned
  Commons plugin excludes only its unused image adapter and Vision/MLImage
  dependency. The original model-manager implementation is unchanged.
- InAppWebView keeps every source file and its `OrderedSet` implementation.
  Its CocoaPods dependency selects `OrderedCollections` instead of the entire
  Collections umbrella. The upstream module name remains `Collections`.

Prepared plugins live under the build directory, never in the shared pub
cache. Exact package/source pins and consumer checks reject unreviewed graph
changes. Flutter's regenerated Objective-C registrant is guarded before each
compile, and the final embedded bundle is checked for excluded dependencies.
Source-only CocoaPods analysis remains available to CodeQL; compiled builds
require the complete selected profile.

The signed baseline contained the following framework payloads:

| Unused default-iOS group | Raw framework files | Original IPA ZIP bytes | `__TEXT` segment bytes |
| --- | ---: | ---: | ---: |
| Sentry + Flutter bridge | 4,728,170 | 1,312,646 | 1,851,392 |
| OpenIAP + Amazon purchase bridge | 4,858,671 | 1,160,807 | 1,687,552 |
| Second WebView bridge | 1,130,020 | 239,832 | 360,448 |
| **Total** | **10,716,861** | **2,713,285** | **3,899,392** |

These are observed historical payload sizes. The raw/ZIP columns include
symbols already addressed by the earlier stripping pass and must not be
claimed as wholly additional savings. The `__TEXT` column excludes that
symbol-table overlap. Compiled savings from the ML Kit/Collections dependency
changes require an Apple link.

### Narrow Sherpa to the app's complete recognition path

The fourth pass also removes unused upstream recognition implementations that
remain reachable through exported C functions even when Dart never calls them.
The reviewed patch changes only the C API implementation and offline recognizer
factory. Moonshine V1/V2 model code, Silero VAD, FST normalization, homophone
handling, session/provider code, C header layouts and ONNX Runtime remain
unchanged. Multilingual transcription through the separate Whisper engine is
unaffected.

All **182 C exports** remain, including all **130 eagerly resolved Dart
bindings**. The app profile retains 57 implemented supporting entry points;
125 unused entry points report an unsupported operation. The builder pins the
complete sole app consumer, all 58 published Dart library files, patch bytes,
and exact before/after source hashes. A changed consumer, model/provider
configuration, new import or changed wrapper fails preparation and cache
validation pending review of the profile. An early Xcode phase checks the same
source, wrappers and selected prepared framework on every build, including
incremental builds that do not rerun CocoaPods. The selected-source archive
receipt checks that identity against the built framework again.

A Linux experiment used the same GCC 14.2 compiler, `-O3`, dependency archives
and unchanged dynamic ONNX Runtime for both builds:

| Sherpa Linux feasibility probe | Previous narrower profile | App profile | Difference |
| --- | ---: | ---: | ---: |
| Stripped library | 4,895,784 | 2,031,120 | **2,864,664 fewer bytes (58.5%)** |
| Raw DEFLATE level 9 | 2,040,268 | 771,300 | **1,268,968 fewer bytes** |

The actual published Dart wrappers produced byte-identical full result JSON
for normal speech, silence and repeated streams at both 512- and 4,096-sample
chunk sizes. Text, all 19 returned tokens, the upstream empty token-timestamp
lists, VAD boundaries and repeated/free lifecycle behavior matched. The
[qualification receipt](sherpa-app-profile-audit-2026-12-09.json) records binary,
model and output identities. **This excludes ONNX Runtime from the compared
library and is not an iOS percentage or byte estimate.** Device CoreML/CPU
execution and the actual Apple framework size remain unmeasured.

### Give the DV linker its actual implementation boundary

The separate DV implementation exported **5,924 dyld symbols**, although the
host resolves only `PlezyNGCreateDVBackend` and `PlezyNGDVRuntimeVersion`.
Every inspected host/framework imports zero implementation symbols directly;
the returned backend uses the separate shared API framework.

The build now privately links the implementation into a target-owned dynamic
framework, keeps those two C entry points as explicit linker roots, and applies
an export list only to that framework. This permits dead stripping of unused
public Aether/Rust APIs without propagating linker restrictions into the shared
API or media dependencies. All codecs, the `DualLayerDolbyVision` trait,
callbacks, metadata, resources and pinned playback patches remain.

The build receipt records actual exports, code/data section hashes and sizes.
Both staged products and the exported IPA verify the two-entry-point contract,
linked consumers and signing-stable section identity. **The new Apple framework
has not been linked in this Linux environment, so no byte saving is assigned
to this change.**

Release embed copies also omit compile-time `Headers`, `PrivateHeaders` and
`Modules`. In copies of the nine signed Aether frameworks, 145 such files used
**1,360,540 raw / 409,534 original ZIP bytes**. All 27 remaining files matched
byte-for-byte. The production path re-signs the copies after cleanup; original
build products and license notices remain.

### Corresponding source stays complete, with better compression

Ordinary products that include the RomM native cores also include their exact
corresponding source. Those three source tar streams now use XZ with an 8 MiB
dictionary and CRC64. Every decompressed tar byte is preserved, including
licenses, build inputs and tests. Receipts retain hashes of the packaged
archives, and a verified migration removes obsolete gzip copies after the new
archives are written. Unverified old outputs fail validation.

On the 3.0.57 source archives, the change saves **4,581,786 raw resource bytes**,
or **4,383,622 bytes** when both sides use raw DEFLATE level 6. These resources
are absent from the audited App Store profile, so this reduction is **not**
counted toward its 200 MB limit. No runtime decoder or first-use download is
needed for these source archives.

### Findings that do not justify removing functionality

- Neither inspected IPA contains extra architecture slices, simulator slices,
  embedded static archives, DWARF segments or bitcode segments in the app.
  The signed baseline does contain 15 single-architecture FAT containers;
  these do not contain a second architecture to remove. The reporter's
  `universal_files` count means files with more than one architecture slice.
- The signed main executable already has essentially no removable local/debug
  symbols. Its `__TEXT` segment is 76,627,968 bytes. The unsigned executable's
  much larger symbol table is not additional shipped-code waste to claim.
- Swift reflection names total about 145 KB across each app. Disabling them
  cannot explain a material multi-megabyte reduction and could alter runtime
  behavior.
- The Apple GLSL filter route uses libplacebo and MoltenVK for NVScaler,
  ArtCNN, Anime4K and custom shaders. Vulkan/shader compiler removal would lose
  current behavior. The SPIRV-Cross symbol inventory shows one implementation,
  and the static link already shares SPIRV-Tools.
- MPV and Aether use different FFmpeg revisions and playback patches. Aether's
  entire framework group is 12.80 MB raw / 5.24 MB ZIP in the signed baseline.
  A shared build requires a real API/patch migration and playback verification;
  deleting one version or changing its install names is not equivalent.

The size reporter now records segment/section sizes, symbol tables, declared
versus active encryption, build platforms, static archives and identical
instruction sections. These measurements overlap and are not additive. It
makes the next archive auditable without presenting plaintext ZIP compression
as Apple's processed download size.

### Fourth-pass validation

- **224 focused Python tests passed with zero skips**, covering native plugin
  selection and incremental-build checks, Sherpa source/cache/receipt handling,
  Mach-O measurements, exported-IPA verification, DV linkage contracts, exact
  corresponding-source archives, code-generation isolation and localization
  packing/Store gates.
- **18 Flutter localization test executions passed**: nine tests each in normal
  and restricted Store configurations. They use the real generated catalogs,
  pinned Slang/Slang Flutter and production decoder. An isolated harness stubs
  only the unrelated settings-backed formatting-locale getter to English; the
  standalone AOT comparison separately exercises three formatting locales.
- **Four purchase-route Flutter test executions passed**, covering ordinary
  builds and `AMAZON_STORE=true`, with iOS retaining its Apple purchase route.
- The production localization comparison matched **3,324,006 returned values**
  across both profiles and reproduced canonical generated files exactly.
  Packing checks, all 38 files' Store gates and the 168-message RomM lookup pass.
- The unchanged published Sherpa Dart wrappers produce identical full JSON in
  six CPU speech/silence/repeated-stream scenarios for both native builds.
  Independent review mapped all 30 FFI fields used by the offline/VAD wrappers
  to retained implementations; active API bodies and conversion helpers remain
  byte-for-byte identical to upstream.
- CocoaPods core 1.17.0 confirms the local podspec checksums in all three Apple
  lockfiles. Maintained Dart formatting and whitespace checks pass.

This is component runtime, compiled-proxy and packaging validation. A complete
Flutter app, Apple native link, signed iOS archive and device CoreML/playback
run have not been performed in this Linux environment. No CI run was dispatched.

## Fifth pass: further compiled sharing and redundant dependencies

This pass starts from `e45a926`, which already contains the fourth-pass work.
The measurements below are additional to that baseline. They continue to
separate standalone Linux AOT comparisons, historical native payload evidence,
and the still-unmeasured Apple application result.

### Remove unused inference-runtime operator implementations

The full static ONNX Runtime carried operator implementations for model families
the app never loads. The new iOS source recipe removes **54 standard and 47
nonstandard operator families** from the registration tables while retaining
the complete closure needed by the pinned Moonshine and Silero models and
their optimizers/providers. Examples of unused families include classical tree
and SVM classifiers, mixture-of-experts implementations and other architectures'
beam-search/sampling kernels. The separate Whisper engine remains unchanged.

The audit recursively inspected all **five model graphs and 2,646 nodes**,
including both branches of the merged decoder. It also reviewed generated
operator names, function expansion and provider fusions. The selected profile
retains **201 operator families**, with every registered tensor type and
version: an independent comparison found exactly **1,116 CPU and 94 contrib
registration variants**, with no missing or additional variants. Full ONNX/ORT
loading, graph optimization, exceptions, RTTI and optional/sparse/string/float
types remain enabled. CPU, CoreML and XNNPACK remain in the iOS recipe.

The paired Linux experiment used identical upstream source, toolchain, compiler
flags, unchanged object files and final link command. Only the upstream-generated
CPU/contrib registry objects were rebuilt; their type-override file stayed
byte-identical. It measured:

| Stripped ONNX Runtime library | Full registry | Reviewed app profile | Additional reduction |
| --- | ---: | ---: | ---: |
| Raw library bytes | 25,094,552 | 20,416,240 | **4,678,312 bytes** |
| Raw DEFLATE level 6 | 9,450,564 | 7,714,449 | **1,736,115 bytes** |

This measures ONNX Runtime alone, so it excludes the previous Sherpa-wrapper
reduction. It is a **Linux CPU comparison**, not an iOS byte or percentage
estimate. A more conservative intermediate profile saved 1,208,416 raw bytes;
the final profile's additional exclusions passed independent source review and
the same runtime comparisons.

The actual Sherpa API produced byte-identical JSON in **13 scenarios at each of
four optimization levels**, covering speech, silence, repeat/free lifecycles,
tokens, timestamps, VAD boundaries and varied direct-input lengths. Each
subprocess verified the loaded runtime's exact path/version. All **52 scenarios**
matched the full runtime. The
[operator-profile receipt](onnxruntime-app-profile-audit-2026-12-09.json) records
source/model identities, registry preservation, binary measurements and runtime
qualification.

The production recipe pins the ORT source, 20 dependency archives and its small
pure-Python FlatBuffers build tool. A fresh configure from the production-filtered
source and localized archives passed, with no undeclared Python dependencies.
The app and published Sherpa wrapper guards still run before each build. New
model, API or provider usage requires updating the reviewed profile; it cannot
silently reach a removed implementation.

The builder preserves **iOS 13**, accepts only a static arm64 iOS archive, checks
every member's deployment metadata and requires the CPU/CoreML/XNNPACK factories
and public ORT API. The surrounding Sherpa framework still passes its original
182-export/130-eager-binding contract. Original simulator slices remain intact.
The final receipt binds source/profile/dependency inputs, compiler/toolchain
identity and output hashes to the selected framework and exported IPA.

Actual iOS binary sizes and device CoreML/XNNPACK/CPU execution remain unmeasured.
The next Apple build records its native sizes and checks those binary contracts;
the Linux result above is not substituted for that evidence.

### Reuse the compiled native runtime across Apple builds

The expensive ORT build has its own content/toolchain key. It includes source
and dependency pins, operator configuration, providers, deployment target,
builder code, Python, CMake, Xcode, SDK and compiler identity. Routine UI text
does not affect that key, while the enclosing Sherpa profile continues to check
the complete current consumer. Whole-plugin cache reuse also checks the child
runtime identity, including Python/compiler changes.

The existing unsigned Release and signed Store archive job now restores and
saves the verified runtime through a stable relative Actions cache path. A
per-run APFS path would prevent cache reuse. Only the framework, notices and
receipt are transported, and the native verifier checks both restoration and
publication. Completed native work is saved before scratch cleanup even when
later packaging/signing fails. Cache access uses exact keys on trusted canonical
`main` dispatches; historical sources without the builder keep their original
dependency path. No workflow was dispatched to test live cache reuse here.

### Share simple parameterized messages and separately gated text

The canonical generator now shares **516 simple parameterized methods**
(484 ordinary and 32 Store-gated) and **654 Store-gated literal getters**.
This removes 12,599 repeated parameter-method overrides and 10,985 repeated
gated-getter overrides across the locale classes. The typed signatures and
existing regional/English fallback graph remain intact. Plurals, formatting
functions, linked expressions and other complex bodies stay canonical Dart.

Templates store literal strings and integer parameter positions. Rendering
follows each original locale's placeholder order, calls `toString()` separately
for repeated occurrences, leaves omitted parameters untouched and stops at the
same throwing conversion. User text resembling placeholder syntax remains
literal. Store-gated catalogs are separate and guarded by the original
compile-time flag before any formatting or decoding. All **68** such catalog
payloads occur in the ordinary probe and **zero** occur in the restricted Store
probe.

The size program retains the fourth pass's exact full-access call graph. The
additional adversarial conversion checks run in a separate program so their
polymorphic objects do not inflate the measured size reduction.

| Full-access localization probe | Previous plain-getter packing | Additional sharing | Additional reduction |
| --- | ---: | ---: | ---: |
| Normal AOT executable | 19,843,752 | 16,422,376 | **3,421,376 bytes** |
| Store AOT executable | 18,741,160 | 15,846,912 | **2,894,248 bytes** |
| Normal raw DEFLATE level 6 | 6,952,805 | 6,285,262 | **667,543 bytes** |
| Store raw DEFLATE level 6 | 6,630,572 | 5,994,869 | **635,703 bytes** |

Each profile matches **1,662,003 nominal returned values** and **60,273 separate
conversion/error cases**. The latter exercise every parameter method in every
locale with stateful and throwing objects, checking both result/error and
conversion order. These remain Linux compiled proxies rather than measured
iOS or App Store savings. Source and generated-output validation remain part
of the normal canonical pipeline. The
[incremental comparison receipt](packed-translation-templates-audit-2026-12-09.json)
records the baseline, inputs, executable/output hashes, gate checks and timings.
Reproduce this incremental comparison with the pinned baseline recipe:

```sh
python3 scripts/localization/measure_packed_translations.py \
  --baseline-ref e45a926917fb55eb3c5e1767e89664f05227eb81 \
  --output /absolute/scratch/additional-translation-comparison
```

The added template table has a measured first-use cost. Interleaved fresh host
processes observed a median **1.138 ms**, maximum **1.962 ms**, versus near-zero
work for the original direct method. After initialization, 10,000 two-argument
renders took a median **3.913 ms** versus **2.682 ms** (approximately 0.39 versus
0.27 microseconds per call). This is a small host-observed runtime cost for the
compiled reduction; iPhone timing remains unmeasured.

### Pack complete CLDR display catalogs

All language, territory and script display names, unit plural patterns and
unit-list patterns now share a lossless catalog for each locale. Every one of
the **20,939 string values**, the 37 supported locales and every nested map's
insertion order match the original committed constant maps. The language
picker's endonyms remain immediate constants. Listing supported keys, checking
membership and reading an unknown key do not decode any catalog.

The first real read decodes only that locale, using the existing bounded
SHA-verified XZ decoder and a 64 KiB dictionary. Typed maps and lists remain
deeply immutable, including no-op mutations, and repeated reads return the same
cached values. Temporary JSON maps are released after conversion. No network
download or new decoder dependency is introduced. The readable Unicode data
and its CLDR/ICU provenance remain in `scripts/codegen/data/locale_display_data.json`;
ordinary generation repacks those exact inputs without consulting host ICU.
The explicit ICU refresh and quantities generators use that same source.

| Complete CLDR AOT probe | Equivalent original constant maps | Packed catalogs | Additional reduction |
| --- | ---: | ---: | ---: |
| Executable | 7,462,432 | 7,067,944 | **394,488 bytes** |
| Raw DEFLATE level 6 | 3,111,450 | 2,987,876 | **123,574 bytes** |

Both sides retain the production decoder already used by the app. Their
485,430-byte serialized output is identical to a separate execution of the
actual old committed maps. An independent source parser also matched all
values and key orders. First access in a fresh host process per locale took
a median **1.124 ms** and maximum **1.440 ms**; the largest observed RSS increase
was **389,120 bytes**. These are component measurements, not iPhone timing,
full-application savings or Apple-processed download bytes. The
[comparison receipt](packed-locale-data-audit-2026-12-09.json) records exact
source, compiler, harness, binary and output identities.

```sh
python3 scripts/codegen/pack_locale_display_data.py --check
python3 scripts/codegen/measure_locale_display_data.py \
  --output /absolute/scratch/locale-display-comparison
```

### Remove the unused second Protobuf runtime

The pinned `flutter_chrome_cast` plugin adds a standalone Protobuf pod even
though its static Google Cast SDK already supplies its own namespaced protobuf
implementation. The prepared plugin now removes that one pod dependency and
pins the reviewed Cast SDK exactly to 4.8.4. All **22 native source/header
files** and the SDK's resources remain unchanged.

Each of the three inspected SDK slices has 624 object members, 612 explicitly
namespaced protobuf definitions and no unresolved external protobuf dependency.
Across all **65 native images** in the signed baseline, none of the **17,449
undefined external symbols** imports from the standalone Protobuf framework.
The main executable contains only an unused load command for it. The
[audit receipt](cast-protobuf-audit-2026-12-09.json) records archive hashes,
per-image symbol/import results and reproduced CocoaPods checksums.

The old standalone framework contained **855,724 raw / 202,608 original ZIP
bytes**, but those whole-framework totals overlap the earlier symbol cleanup.
Its **327,680-byte `__TEXT` segment**, independently compressed to **100,628
bytes** with raw DEFLATE level 6, establishes removable code beyond that symbol
overlap. These are historical observations; the new Apple link remains
unmeasured.

The build checks the SDK version, podspec checksum and both static archive
hashes before compiling. The final bundle rejects a returned Protobuf framework
or load reference. Native consumer validation also runs on every incremental
build, so new Dart-only use cannot silently rely on an excluded native plugin
when CocoaPods is reused.

### Remaining release-linker findings

The actual signed main executable has only **176 dyld exports**. It does not
retain broad MPV, FFmpeg or Vulkan C API exports. Release already enables dead
stripping, whole-module Swift compilation and size optimization. The pinned
MPV package does not add a whole-archive or force-load setting; its native
dependencies use optimized release builds. No additional multi-megabyte
duplicate framework or shipped test/source payload was identified.

PDFium has 611 exports and about **5.34 MB of `__TEXT`**; the resolved reader
stack makes 64 direct API uses. Whisper's framework has 31 `fw_` entry points
plus approximately 1,244 implementation exports, but its entire `__TEXT` is
only **1.15 MB**. These gross sizes bound future source-link experiments. They
are not measured removable bytes, and changing an already-linked framework's
export table does not discard its code. The PDF/Whisper implementations remain
intact; no rendering, OCR, text extraction, language or recognition feature is
removed on that evidence alone.

### Fifth-pass component validation

- **330 focused Python tests passed with zero skips**, covering packaging,
  native input/cache/receipt contracts, Mach-O/exported-bundle verification,
  canonical generation, translation token parsing and Store gates. This
  includes nine new ORT build/receipt tests, five executed cache-transport tests
  and 73 existing release-workflow guard tests.
- The pinned Flutter 3.47.8 engine passed **36 component test executions**:
  14 localization tests and four CLDR tests in each of the normal and Store
  configurations. The isolated harness uses actual generated app source and
  the exact app-lock versions of all 36 resolved dependencies; its unrelated
  settings-backed formatting-locale getter is stubbed to English. The separate
  AOT comparison continues to exercise three formatting locales.
- Full translation outputs, stateful/throwing parameter conversions, gated
  payload elimination and all CLDR values/orders match their paired baselines.
- Canonical packing checks, all 38 files' Store gates and the 168-message RomM
  lookup pass. The quantities generator changes zero translation catalogs.
- CocoaPods core 1.17.0 reproduces the local podspec checksums in all three
  Apple lockfiles. Maintained Dart formatting and whitespace checks pass.

The complete app, native Apple link, signed archive and device execution have
not run in this Linux environment. No hosted CI build was dispatched.

## Sixth pass: stop unused encoder registrations retaining native code

The pinned FFmpeg registry has 719 entries: **530 decoders and 189 encoders**.
Every registration is a native linker root, so ordinary dead stripping cannot
discard an implementation while the registry still points to it. The app needs
all of those playback decoders, but it has no consumer for 181 of the encoder
registrations. The Release iOS profile now retains **538 entries**, in their
original relative order: all 530 decoders and these eight encoder implementations:

| Retained encoder implementations | Preserved consumer |
| --- | --- |
| `mjpeg`, `png` | MPV image output and screenshots |
| `libjxl_anim`, `libjxl`, `av1_vulkan` | The pinned screenshot formats and their codec-ID selection |
| `ac3`, `ac3_fixed`, `eac3` | MPV's AC-3 encoding/filter route |

The policy also retains the WebP codec ID, but this particular native SDK has
no registered WebP encoder. The reduction does not create that missing encoder
or claim an existing WebP screenshot capability. Likewise, x264, x265, SVT-AV1
and libaom encoders were already absent; none is counted as newly removed code.

### Establish the app's actual encoding consumers

The review follows the initialized MPV instance, command/property routes,
screenshots, audio filters, recording and platform export paths. The app creates
MPV with configuration-file loading disabled. Its custom properties are applied
after initialization, while MPV's general-purpose encoding context is created
only during initialization. Those later properties cannot activate an otherwise
uninitialized general-purpose encoder. The image writer has a bounded format
choice; stream recording remuxes packets. The separate offline DV export route
is Linux-only and uses its own runtime.

The native audit inspected the actual 221-object MPV archive, the 106-object
filter archive, and all 82 applied common/Apple MPV patches and 39 FFmpeg patches.
The only MPV encoder-lookup callers are its image writer, AC-3 filter and initial
encoding-context implementation. Neither of the two upstream encoder-dependent
video filters (`mcdeint` and `uspp`) is built into the pinned filter archive.
The app's capability inventory reads MPV's decoder list, which explicitly
filters for decoders; that complete list remains available.

Source-region and native-API inventory checks guard these assumptions on every
profiled Release iOS build. Changing an initialization route, adding an encoder
consumer or changing a pinned native package requires reviewing the profile. The
[registry audit](ffmpeg-codec-registry-audit-2026-12-09.json) records the exact
sources, archives, consumer evidence and qualification scope.

### Recompile the registry, preserve the codec implementations

The original Apple compiler baked the 719-entry count into all five registry
functions. Shortening only the original object's data would therefore be
incorrect. The production builder instead compiles the exact pinned, patched
`allcodecs.c`, its unchanged private header, the packaged public/configuration
headers and a generated 538-entry table with the real Xcode SDK. A separate
compiled data probe verifies the original private structure sizes, field
offsets and bitfield layout. The object retains the native dependency's iOS 14
deployment floor.

The build passes that one object explicitly to the linker before the untouched
vendor static archives. It does not rebuild or alter any codec implementation,
shared dependency, simulator slice or other platform's package. Release iOS
arm64 builds use the profile; Debug, Profile and simulator builds retain their
existing inputs.

The post-link check binds all five registry functions and the table to that
explicit object in the actual link map. It rejects extraction of the vendor's
original registry. It also reads the linked image's actual pointer fixups,
metadata and callbacks to verify the complete ordered 538-entry table. The final
IPA repeats the native-byte check using the selected product source's profile,
rather than trusting an embedded receipt. Historical product sources without
the new profile retain their original checks.

### Qualification and measurement boundaries

The combined regression suite passes **358 focused Python tests with zero
skips**. This includes the prior packaging, native-runtime, localization and
workflow contracts plus the new registry builder, linked-image parser and
selected-source IPA checks. Registry fixtures exercise the complete 538-entry
profile across multiple fixup pages, both supported pointer formats, malformed
metadata/callbacks, map ownership and inactive build configurations.
The supplemental packaging checks also exposed an existing phase-order
mismatch: static-wrapper pruning now precedes bundle optimization, matching
the maintained contract. All 35 affected registry/IPA/optimizer tests passed
after that final ordering change, as did the 33-test Apple archive suite.
These counts overlap the combined suite. The OpenStep project syntax parses
successfully with Nanaimo 0.4.0.

The maintained source harness matches **1,749 name/codec-ID lookup pairs**,
complete iteration order and null/end/unknown behavior between the original
and retained registries. It tests registry semantics, not codec execution.
The production input preflight also passes against the exact SwiftPM checkout,
all four pinned native archives and 137 public/configuration headers.

Separately, the native-image checker accepts the actual signed baseline's full
719-entry registry, including all 530 decoders, and correctly rejects that same
image as a 538-entry candidate. This exercises real Apple chained pointers and
callback metadata. It does not substitute for linking the new registry with
Apple's toolchain.

A paired ARM64 Mach-O component experiment uses the real vendor objects and
keeps all 174 public `av*`/`avpriv*` API roots. Its special measurement object
preserves the original machine code and 719 slots, aliasing the excluded roots
to a retained entry solely to measure linker reachability. **That duplicate-entry
object and the unresolved-external component binaries must never ship.** The
production builder above uses the source-compiled table instead. Both links
retain every public API root and all 530 decoder metadata roots:

| ARM64 component reachability measurement | Original roots | Retained roots | Difference |
| --- | ---: | ---: | ---: |
| Raw linked bytes | 19,745,456 | 18,111,296 | **1,634,160 bytes** |
| Raw DEFLATE level 6 | 9,421,550 | 8,564,302 | **857,248 bytes** |

These are reproducible component measurements, not app or App Store download
savings. They also are not a runtime qualification of the measurement proxy.

Reproduce the source and reachability checks with:

```sh
python3 scripts/apple/qualify_ffmpeg_codec_registry.py \
  --codec-archive /path/to/pinned-Libavcodec.xcframework.zip \
  --util-archive /path/to/pinned-Libavutil.xcframework.zip \
  --output /path/to/registry-lookup-proof.json
python3 scripts/apple/measure_ffmpeg_codec_registry.py \
  --artifact /path/to/pinned-Libavcodec.xcframework.zip \
  --linker /path/to/ld64.lld \
  --output /path/to/new-scratch-directory
```

The complete Apple link, signed candidate, playback/screenshot/filter device
execution and App Store processing remain unmeasured. No CI build was
dispatched for this work.

### Native constant-data placement experiment

The signed baseline's main executable contains **12,093,059 bytes** of general
constant data and **3,257,121 bytes** of C strings inside `__TEXT`. Their separate
raw DEFLATE level-6 sizes are 5,977,958 and 863,950 bytes. Those are observations
of the old plaintext sections, not removable bytes or App Store savings.

A separate experiment used the original complete FFmpeg registry and the same
174 public API roots. The documented linker option
`-rename_section __TEXT __const __DATA_CONST __roconst` moved 3,135,813 bytes of
constant data without changing any of those bytes or the defined/undefined
symbol-name sets. The code-section length stayed identical. The linked
component retained executable/readable `__TEXT` and a non-executable
`__DATA_CONST` segment with `SG_READ_ONLY`. The declared encryption range
became smaller; the file itself changed only by alignment and link metadata.

**This layout is not enabled in production.** The experiment used Mach-O LLD
with unresolved external dependencies. It does not establish Apple linker,
loader, section-discovery, memory/performance or device behavior for all the
other libraries in the complete app. It also does not measure how Apple would
process the result. A paired complete Apple build and device qualification
must establish those facts before a global layout flag is justified. The
[investigation receipt](native-constant-layout-investigation-2026-12-09.json)
preserves the exact data, output identities and limits of the experiment.

## Seventh pass: generated initialization and complete native boundaries

The next pass examines compiled initialization code and the remaining native
exports. It introduces three qualified changes. These are **paired host
component measurements**, each with its own harness and identical settings on
both sides. They are not measurements of a complete app or Apple download, and
must not be added to resource savings as a claimed final package reduction.

| Enabled source change | Raw component reduction | Raw DEFLATE level-6 reduction |
| --- | ---: | ---: |
| Native constant Unicode-normalization table | **1,185,856 bytes** | **82,892 bytes** |
| Widget localization dispatch for all app UI languages | **540,672 bytes** | **210,329 bytes** |
| Source-linked complete Whisper bridge | **712,384 bytes** | **273,478 bytes** |

### Preserve Unicode behavior without a large runtime initializer

The published `unorm_dart` 0.3.2 package builds its generated read-only table as
a mutable map. The native patch changes that declaration from `final` to
`const`, avoiding its large initializer and sharing immutable entries. The NFC,
NFD, NFKC and NFKD algorithms, Unicode data, Hangul handling and mutable runtime
caches remain unchanged. Search, device identity and settings search keep their
existing normalizers.

The complete published package, license and tests are retained under
`packages/unorm_dart`. The exact archive and every original file have hash pins.
Only the declaration and a conditional import differ from upstream. The
canonical codegen pipeline verifies that pinned inventory. The web-only table
is an exact upstream copy: the const representation made
JavaScript larger in the initial probe, so web keeps its existing representation
and excludes the native copy. The final nominal JavaScript outputs are
**byte-identical**, at 343,712 raw bytes and 61,122 raw-DEFLATE6 bytes.

The native differential test performs **4,883,812 normalization calls per
variant**, including every Unicode scalar, every lone surrogate, all 20,034
Unicode 17 conformance rows and mixed/reordered/cache cases. Both variants
produce identical 68,652,990-byte UTF-16 transcripts; all **400,680 conformance
checks pass**. The web differential test performs **4,481,080 calls per variant**
and also matches exactly. The original table remains unchanged after the tests.

Across 21 fresh Linux AOT processes, the cold first-call median changed from
3,818 to 80 microseconds. Warm 40,000-call medians were 325,628 and 319,934
microseconds, with run-to-run variability recorded. These are host observations,
not device startup or throughput promises. The [normalization receipt](unorm-const-audit-2026-12-09.json)
contains source hashes, transcripts, timing ranges and reproduction commands.
The app's direct path dependency and lock entry were checked with Dart's actual
Pub resolver; no unrelated dependency was upgraded.

### Keep every supported widget language and formatting preference

Flutter's general delegates dispatch across more languages than the app's UI
can select. Both production `MaterialApp` instances now use generated delegates
whose language dispatch matches the 37 app catalogs. The generator retains
**all 67 official Material and all 67 official Cupertino classes** covering
their 32 language codes, including every upstream regional/script branch.
It reuses the original SDK classes and preserves the pinned load methods,
synchronous cache, date initialization, fallback logic and Widgets RTL delegate.

The separate formatting-locale selector still has its complete Intl catalog.
Its choices do not set a widget locale. Date/time pickers inherit the UI locale;
the SDK license-page override to `en_US` remains supported. Flutter's own date
initializer is retained because its locale data is not identical to Intl's
complete formatting catalog.

The maintained differential tests compare original class identities, all 164
public getters, formatting and plural methods, and **1,536 region/script
fallback combinations**. They also exercise RTL controls, synchronous reload
behavior and the English license-page fallback. SDK source hashes and negative
generator tests reject unsupported source changes or missing language cases.
See the [widget-localization receipt](widget-localizations-audit-2026-12-09.json)
for the exact Flutter pin, size probe and qualification boundary.
The custom tvOS SDK remains on Flutter 3.47.1: all six locked generator
inputs and both base localization interfaces are byte-identical to 3.47.8, and
the generated-output check passes against that exact older source revision.
No tvOS SDK, engine or workflow change is needed.

### Let the existing Whisper source link discard private entry points

The pinned `flutter_whisper_ggml` CocoaPod already builds from source. Its Release
iPhoneOS linker now exports exactly **31 `fw_` bridge APIs and four framework
identity symbols**. Every original native source, Dart binding, model format,
CPU/Accelerate option, resource and privacy manifest remains. Debug, Profile,
simulator, macOS and other platform settings are unchanged. This is a linker
input, not a rewrite of an already-linked framework's exports.

The pod hook verifies the complete pinned sources and public bridge before
configuration. Its always-running device-release check verifies those inputs
again, the resolved Xcode settings and the actual linked framework before
signing. Final IPA validation independently checks the export trie and incoming
native imports, using the selected product checkout's policy. Historical
sources without the policy retain their original checks.

The paired host qualification links the **same complete CPU objects**, applying
the same stripping and dead-code settings to both variants. Real Q5_1 `tiny.en`
inference on JFK PCM, with greedy, beam-search and CPU flash-attention settings,
produces identical **7,009-byte JSON output** covering three segments and 27
token records. Bridge error/null/device contracts, language, timestamps and
probabilities match; runtime timing values are checked for validity rather than
numerical equality. A separate scan of all **65 signed-baseline native images**
finds no imports of Whisper implementation exports. The [Whisper receipt](whisper-exports-audit-2026-12-09.json)
records the preserved branches and finite runtime corpus.

The old Apple framework occupies only 619,934 ZIP bytes. Its local/debug-symbol
cleanup overlaps an earlier pass and is not counted again here. The new host
comparison isolates additional source-link reachability, with **unknown** new
Apple framework and processed-download savings.

### Further candidates measured and left unchanged

| Candidate | Host raw / DEFLATE6 reduction | Decision |
| --- | ---: | --- |
| PDFium's complete 64-call Dart API export boundary | 411,624 / 158,914 bytes | Preserve current packaging; this result does not justify a complete Chromium source-build and Apple cache pipeline. |
| SQLite's complete applicable Dart API export boundary | 41,952 / 17,407 bytes | Preserve the bundled engine and its version/configuration guarantees. Its extension API table keeps most API bodies reachable. |
| Reuse SDK widgets inside `pdfrx` | 376,832 / 109,485 bytes | Leave unchanged: the substitution changes theme, localization and selection-toolbar resolution, so the compile result does not establish behavioral equivalence. |
| Const Intl number-symbol data with writable registries | 50,040 / 5,326 bytes | Preserve the upstream package; this is a small initializer saving, with no locale removal. |

The [PDFium investigation](pdfium-export-investigation-2026-12-09.json) rebuilt
the exact pinned source and reused 1,172 identical objects for its export-only
comparison. The vendor library, reproduced full build and narrowed candidate
produced identical results for **27 PDFs, 49 page inspections and 177 renders**,
including text/search, forms/annotations, encryption, links/bookmarks,
editing/import/save and errors. The bounded saving is real but small.

That investigation also checked the original iOS dylib's deployment metadata
against the packaged signed framework. Both contain the same 165 strong imports;
neither dynamically loads system libc++. No concrete required-symbol
incompatibility with the app's iOS 15.5 floor was found. Confidence is high in
the import inventory and moderate in the compatibility conclusion without a
device run. The metadata rewrite alone is not evidence of a broken runtime.

The [SQLite receipt](sqlite-export-investigation-2026-12-09.json) pins the exact
source ID found in the signed framework and explains the retaining extension
table. The [PDF-widget receipt](pdf-widget-consolidation-investigation-2026-12-09.json)
records all 13 import substitutions and the concrete behavioral differences.
None of these investigation-only candidates changes production packaging.

The [Intl initializer receipt](intl-initializer-investigation-2026-12-09.json)
likewise retains all 119 number/compact locales and tests formatting, parsing,
iteration order and writable top-level registries. Its 32,844 rows produce the
same complete transcript, including 1,428 unchanged `UnsupportedError` outcomes
for compact non-finite values. A roughly 5 KB compressed saving does not justify
maintaining another package fork.

### Seventh-pass validation and execution limits

The combined focused Python suite passes **103 tests with zero skips**, covering
the new source/generator guards, device-only pod hook, selected-source native
IPA checks, canonical codegen behavior and Apple archive/IPA regressions.
The five maintained widget-localization differential tests pass and have been
independently rerun. An additional **15 existing Flutter tests pass** against
the unchanged production `lib` tree, including real locale preferences/settings,
all supported locale widgets, RTL focus/sliders and Arabic subtitle search.
Their scratch project uses exact test/configuration copies and pinned dependency
sources with `--no-pub --no-test-assets`; unrelated plugin asset bundling is
excluded, and no production implementation is stubbed.
The full Unicode native/web and real-model Whisper probes
provide separate execution evidence described above. Canonical formatting,
generated-output checks and whitespace checks pass.

The full app release build, Apple source link, device execution and App Store
processing have not run for this pass. The exact combined Apple download
reduction remains unknown. These investigations bound the current candidates;
they are not proof that every possible future binary reduction is exhausted.

Publication uses `[skip ci]` for ordinary push workflows and does not dispatch
an app build. **GitHub default CodeQL analysis is separate:** it can run under
the `dynamic` event despite `[skip ci]`. For example, commit `eb915a7` has
[CodeQL run 48409763406](https://github.com/snapetech-org/pleazyng/actions/runs/48409763406)
with six analysis jobs. Verification must inspect all events for the published
head, not only `event=push`; no blanket claim that no CI ran is warranted.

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

## Validation of the third reduction pass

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
- [Apple: Reducing your app's size](https://developer.apple.com/documentation/xcode/reducing-your-app-s-size)
- [Apple linker: Section placement options](https://github.com/apple-oss-distributions/ld64/blob/main/doc/man/man1/ld-classic.1)
- [Apple: Xcode 11 linker and read-only data notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-11-release-notes)
- [Flutter: Measuring app size](https://docs.flutter.dev/perf/app-size)
- [Flutter: Platform-specific assets](https://docs.flutter.dev/ui/assets/assets-and-images#platform-specific-assets)
- [Slang 4.18.0 configuration](https://pub.dev/packages/slang/versions/4.18.0)
- [Archive 4.5.2](https://pub.dev/packages/archive/versions/4.5.2)
- [Sherpa v2.0.1 iOS shared-framework build](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/build-ios-shared-sherpa-with-static-onnxruntime.sh)
