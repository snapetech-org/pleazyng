# Android code and resource optimization

Release builds already enable R8 code shrinking, optimization and obfuscation.
The embedded Moonlight library now allows R8 to follow its actual reachability
instead of preserving the entire engine and cryptographic provider packages.
The same release configuration applies to phone, tablet, TV, Fire TV and
Automotive variants. Google Play's DEX report applies to the uploaded Play AABs.

## Preserved streaming contracts

`android/moonlight/consumer-rules.pro` preserves the host's reflected adapters,
the `MoonBridge` JNI entry points and native callbacks, and the constructor for
the stream view inflated from XML. Their bodies remain eligible for optimization.
The optional root input provider keeps its reflected constructor if a supported
source set supplies that class. Android's manifest processing preserves the
remaining activity and service entry points.

The embedded manifest retains `Game`, `HelpActivity` and `UsbDriverService`.
Pleazyng supplies host discovery, browsing, pairing and settings, so the upstream
application shell, its launcher/settings activities and discovery/computer
services are no longer manifest roots. The streaming activity still has its
USB input service and in-app help fallback for TVs without a browser. Preparation
rejects newly introduced upstream activities/services until their reachability
has been reviewed.

`prepare_moonlight.py` selects the platform's RSA, X.509 and SHA256withRSA JCA
implementations instead of constructing a reflective `BouncyCastleProvider`.
RSA keys remain 2048-bit; certificates, PKCS#8 private keys, PEM serialization,
pairing signatures and lightweight AES remain in their existing formats.
Bouncy Castle's directly referenced certificate-building, ASN.1, PEM and AES
code remains available for R8 to analyze. Existing paired identities must load
without regeneration.

The pinned Moonlight 12.2 main source has numeric menu constants and no
resource-dependent switch labels. `android.nonFinalResIds=true` therefore enables
`android.r8.optimizedResourceShrinking=true` without rewriting its dispatch.
Preparation checks future source pins for incompatible case labels, static
resource imports and direct aliases. Java compilation remains the authoritative
check for non-final resource compatibility.

## Final AAB evidence

Run the report against the exact AAB intended for Play:

```sh
python3 scripts/android_dex_report.py pleazyng-android-play.aab \
  --output-dir optimization-reports/play \
  --mapping-dir build/app/outputs/mapping/release \
  --enforce
```

The release workflow runs this once after each Play AAB is built. The Automotive
report is captured before its separate APK build can replace mapping outputs.
The report adds no second build and needs only Python's standard library.

It records the artifact SHA-256 and sums the **uncompressed** DEX bytes in every
bundle module. It excludes native libraries and files stored as ordinary assets.
The raw R8 metadata at `BUNDLE-METADATA/com.android.tools/r8.json` records the
percentage blocked from each transformation in `stats.noShrinkingPercentage`,
`noOptimizationPercentage` and `noObfuscationPercentage`. Coverage is the
complement of each value, separately. A disabled transformation has zero coverage.

Scores are accepted only when the metadata's SHA-256/size records exactly match
the final bundle's DEX files and the R8 version includes the known statistics
overflow correction. Missing fields, inconsistent checksums, unsupported
versions and invalid numbers stay **unknown**. Metadata is limited to 4 MiB
and 64 nested levels; duplicate JSON fields, non-finite constants and malformed
optimization flags cannot establish passing coverage. Optional flags must be
booleans when present. This validates consistency within the artifact, not the
identity or trustworthiness of an arbitrary artifact's producer.

| Report status | Meaning | `--enforce` exit |
|---|---|---:|
| `below-dex-threshold` | Total DEX is below the conservative 10,000,000-byte app boundary | 0 |
| `pass` | Applicable and all three verified coverage metrics are at least 25% | 0 |
| `fail` | Applicable and at least one verified coverage metric is below 25% | 1 |
| `unknown` | Applicable but insufficient final-artifact evidence exists | 0 |

Input/ZIP errors return 2. Unknown evidence requires investigation; it is not a
compliance pass. The conservative boundary includes exactly 10,000,000 bytes
because the announcement and technical page use different boundary wording.

`dex-report.json`, `dex-report.md` and available raw metadata are retained with
`configuration.txt`, `usage.txt`, `seeds.txt`, `mapping.txt` and
`configanalyzer.html` from the same build. The step summary is written before a
failed gate returns, and diagnostics/AAB retention runs even when the gate fails.
Review the configuration analyzer and narrow remaining keep rules using actual
reflection/JNI call sites. Never remove a keep merely to improve a percentage.

## Validation

```sh
python3 -m unittest scripts.checks.test_android_dex_report scripts.games.test_prepare_moonlight
python3 scripts/checks/check_shrinker_rules.py
python3 scripts/checks/check_build_workflow.py
```

The preparation tests cover manifest roots, unexpected components, resource-ID
case detection and fail-closed crypto patch anchors. Report tests cover multiple
DEX modules, compressed versus uncompressed sizes, checksums, unknown evidence,
disabled transformations, all three thresholds and preserving diagnostics when
the gate fails. They run through existing Python test discovery.

`MoonlightCryptoCompatibilityTest` exercises the actual prepared provider,
persistent identity reload and signature verification in the Android JVM suite.
`MoonlightReceiverReachabilityTest` uses string-only lookups in the target app
and initializes the native library to resolve its callback table. Run the latter
against the existing minified test target on a supported device/emulator:

```sh
android/gradlew -p android :app:connectedMinifiedAndroidTest \
  -Pplezy.testBuildType=minified \
  -Pandroid.testInstrumentationRunnerArguments.class=com.edde746.plezy.games.MoonlightReceiverReachabilityTest
```

A debug run alone cannot establish release shrinker correctness. The minified
test variant disables resource shrinking, so the actual release AAB must also
build successfully with optimized resource shrinking enabled. Include a real pairing,
reconnect and stream/input smoke test when qualifying a release.

These reports establish build evidence. Production anonymous RSS plus swap and
bitmap P90 are separate Android vitals metrics and must be checked in Play
Console after rollout. No source-level rule or DEX score establishes those values.

## Sources

- [Pinned Moonlight source](https://github.com/moonlight-stream/moonlight-android/tree/b48494cb96bff23d8886c4775cc4f39a1075495d)
- [Android cryptography provider guidance](https://developer.android.com/privacy-and-security/cryptography)
- [Android code and resource optimization](https://developer.android.com/topic/performance/app-optimization/enable-app-optimization)
- [R8 metadata implementation](https://r8.googlesource.com/r8/+/refs/heads/main/src/main/java/com/android/tools/r8/metadata/impl/)
- [Official Android analyze command](https://developer.android.com/tools/agents/android-cli/commands/analyze)
