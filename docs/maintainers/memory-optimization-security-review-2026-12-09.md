# Security assessment: memory and DEX optimization changes

Date: **2026-12-09**. Repository: **snapetech-org/pleazyng**.

## Result

**Two findings were confirmed and corrected:** a conditional server-credential
exposure in media-control artwork URL construction, and low-severity robustness
and integrity defects in the new DEX report parser. No confirmed high or critical
vulnerability, remote code execution, or privilege escalation was found in the
reviewed changes. Confidence in the overall assessment is **moderate**, reflecting
the native runtime and release-build limits below. This is an assessment of the
listed changes and their immediate security boundaries, not a full-repository
penetration test or a certification of platform decoders.

The fixes accompany this report. The new regression tests exercise the specific
credential boundary, malformed artifact metadata, and the production reader's
server and browser security controls. There are no remaining confirmed findings
from this change review awaiting a code fix.

## Exact scope

The audit covers the union of **90 unique changed files** in these five commits,
inspected at `9bc9dbbc75fe677206b6815c439435b43f057f33`. Each change was compared with
its own parent so that interleaved work was not attributed to this implementation.
The complete file inventory appears at the end of this report.

| Commit | Assessed change |
|---|---|
| [`8abdae7`](https://github.com/snapetech-org/pleazyng/commit/8abdae7721cceab9288b02aec01bae57d22a1091) | Android receiver reachability, crypto-provider selection, R8/resource shrinking and final-AAB reporting |
| [`39a43ed`](https://github.com/snapetech-org/pleazyng/commit/39a43ed74cebf1c0483e9e134bbfdbebc80cf39a) | Shared UI image lifecycle, artwork request cancellation and native media-control artwork bounds |
| [`8ddbe3a`](https://github.com/snapetech-org/pleazyng/commit/8ddbe3a817869564f1f5dd056504864b8a920c5f) | Shared player buffer budgets and Android fallback memory-pressure forwarding |
| [`9b3bc02`](https://github.com/snapetech-org/pleazyng/commit/9b3bc023a40956bb826f34d2dd014cd69b9d4077) | Vega smoothing resource lifetime and visibility handling |
| [`9bc9dbb`](https://github.com/snapetech-org/pleazyng/commit/9bc9dbbc75fe677206b6815c439435b43f057f33) | EPUB/comic image suspension and restoration |

The separate app-size change `190dd5f` is outside this audit, even though it is
present in the inspected history. Documentation and test files are included in
the 90-file inventory; that number does not imply 90 security-sensitive modules.

### Trust boundaries considered

- Media metadata, image bytes, publications and streaming responses can be
  untrusted. URL construction, credential forwarding, decoding bounds,
  cancellation, DOM restoration and archive/server access were reviewed with
  that assumption.
- Flutter method channels and player budget requests are process-local APIs.
  A network party was not assumed to possess arbitrary app-code execution or
  direct access to these channels.
- The DEX workflow analyzes its own built AAB. Crafted AABs were used to test
  malformed input, but no new path from an arbitrary network user to a trusted
  release artifact or signing credential was found.
- Changing or cancelling a media source can race asynchronous callbacks. Session
  ownership, generations, late completions and disposal were therefore treated
  as security-relevant resource and state-integrity boundaries.

## Findings and fixes

### SEC-MEM-01: server tokens could enter external artwork targets

**Severity: medium, conditional credential exposure. Confidence: high in the URL
construction defect and its correction; normal remote-metadata exploitability
remains unknown. Status: fixed.**

The new shared media-controls path selected external artwork with case-sensitive
`startsWith('http://')` / `startsWith('https://')` checks. Mixed-case schemes such
as `HTTPS://` and network-path references such as `//external.invalid/art.jpg`
therefore entered `thumbnailUrl`, which is intended to authenticate server
thumbnail paths.

For Plex, the newly sized-thumbnail path could put `X-Plex-Token` **inside the
external URL passed to the server's image-transcode proxy**. This behavior was
introduced by the assessed path: the former unsized call did not construct that
external authenticated proxy target. The app still authenticated the outer
request to its configured Plex server; the defect was the extra token in the
inner target. If a server fetched that target, it could disclose the token to
the external image service.

For Jellyfin, mixed-case absolute URLs could receive the connection's `api_key`
directly. That weakness existed in the earlier manager path and remained exposed
by the case-sensitive dispatch. Normal Jellyfin mapping synthesizes `/Items/...`
artwork paths; this review did not demonstrate that an ordinary remote metadata
response can force an arbitrary absolute `thumbPath` into this manager.

The regression tests reproduced the unsafe URI construction without contacting
external services. They do not establish end-to-end exploitation against a real
Plex proxy, or attacker control of all the required metadata. Those distinctions
are why the result is recorded as conditional credential exposure.

**Correction:** parse the value as a URI, recognize its scheme and authority, and
route HTTP(S) and network-path external references through `externalImageUrl`.
Unsupported schemes do not enter the authenticated thumbnail path. Relative
server thumbnails retain authentication and the 512-pixel size request. The
existing external-image implementation remains responsible for whether it
returns a direct URL or a configured-server proxy URL.

Four new tests cover mixed-case HTTP schemes, network-path references, an
authority containing user information, unsupported schemes, and preservation of
relative Jellyfin authentication and dimensions. Existing relative Plex behavior
also remains covered. They verify that the server token stays on the configured
Plex request and never appears in its external proxy target, and that external
Jellyfin artwork receives no server token.

Files: [`media_controls_manager.dart`](../../lib/services/media_controls_manager.dart)
and [`media_controls_manager_test.dart`](../../test/services/media_controls_manager_test.dart).

### SEC-MEM-02: malformed R8 metadata could crash or misstate a report

**Severity: low. Confidence: high. Status: fixed.**

The new final-AAB report accepted JSON structures beyond the shapes produced by
R8. Local crafted bundles demonstrated three concrete failures:

1. A 401-digit percentage integer reached `math.isfinite` and raised an uncaught
   `OverflowError`.
2. Deeply nested metadata raised `RecursionError` during JSON processing or
   recursive metadata traversal.
3. A string-valued `isOptimizationsEnabled: "false"` was not the boolean `False`
   and could accompany a passing optimization score.

These affected the build report's availability or integrity. They were not an
app-runtime exploit, and no signing, artifact-provenance or publication bypass
was demonstrated. Checksum agreement proves consistency with the DEX entries
inside the same artifact; it cannot authenticate an arbitrary artifact producer.

**Correction:** bounded iterative metadata traversal, a 64-level depth limit,
strict boolean types for present optional flags, rejection of duplicate JSON
fields and non-finite constants, a bounded version string, and range checking
before floating-point conversion. The existing 4 MiB metadata-size limit remains.
Invalid evidence stays **unknown** instead of crashing or establishing a passing
score. Tests also exercise duplicate fields and excessive version strings.

The documented gate policy is unchanged: `unknown` is explicitly not a compliance
pass, but `--enforce` exits nonzero only for known applicable coverage failures.
This correction does not silently turn unknown metadata into a new release gate.

Files: [`android_dex_report.py`](../../scripts/android_dex_report.py),
[`test_android_dex_report.py`](../../scripts/checks/test_android_dex_report.py), and
[`android-code-optimization.md`](android-code-optimization.md).

## Other assessed boundaries

| Surface | Evidence and conclusion | Confidence |
|---|---|---|
| Artwork cache and redirects | Account/header variants remain separated by opaque cache keys; token-bearing source URLs remain out of persistent cache metadata. The shared transport retains same-origin authentication, strips credential headers across origins and ports, rejects HTTPS downgrade and does not restore credentials after a redirect back. Existing tests, including real loopback TLS redirects, passed. | High for the tested paths |
| Hidden UI and request cancellation | Hidden-state cancellation terminates queued requests and aborts active transport ownership without releasing permits before cancellation completes. Background media artwork uses its own bounded queue; its private marker is removed before network transmission. Stale post-frame trimming cannot clear a newly resumed UI. No new permission, endpoint or external control channel was introduced. | High for tested lifecycle behavior |
| Flutter image call sites | Reviewed the changed callers and retained source selection, restricted/offline checks, account resolution and local-file authority. Wrappers dispose image subtrees while preserving parent state. A local publication cover uses the same previously resolved file path with bounded decoding. | High for the assessed diff |
| Native artwork decoding | Encoded input is bounded to 8 MiB and output artwork to 512 pixels per edge. Android samples using the longest edge; Apple uses ImageIO thumbnail decoding; desktop art is bounded before handoff. Reviewed cancellation, coalescing, generations and object lifetime. No new use-after-free or cross-thread ownership defect was confirmed. These limits do not prove that platform codecs are free of malformed-image bugs. | Moderate overall; high for tested Dart/Kotlin policy |
| Shared player budgets | Stream metadata can change the forward-buffer floor but cannot raise it above the existing requested forward ceiling. Hidden state reclaims optional history first. Serial writes and session epochs prevent old sessions from re-registering or overwriting successors. Android native instance checks remain. Tests cover stale events and in-flight changes. | High for tested Dart behavior; moderate for native integrations |
| Extreme bitrate metadata | Tiny positive duration values can cause a numeric conversion failure, which the refresh path catches. Extremely large rates may distort floor arithmetic but cannot enlarge the requested ceiling. No concrete remote allocation amplification was found. Very large locally configured buffer requests are not equivalent to remote control of the native request budget. | Moderate; source analysis |
| Android shrinking and crypto | RSA-2048, SHA256withRSA, secure randomness, certificate/private-key formats, pinning paths and existing private manifest component boundaries remain. Patch preparation fails when expected crypto anchors or component assumptions change. The optimized JVM compatibility harness passed with new and legacy identities. Full Android-provider and minified-device qualification remains outstanding. | Moderate |
| Workflow changes | Reviewed the exact report and native-test integration, permissions and runner trust boundaries. No added secret forwarding, arbitrary shell interpolation from metadata, untrusted privileged trigger or disabled security scanner was found. Static guards and 86 workflow contract/security tests passed. | High for inspected configuration |
| EPUB/comic restoration | The helper restores fixed image attributes and fixed CSS properties into the already sanitized document. No publisher-controlled HTML or executable source is constructed. A hostile EPUB exercised three actual hide/restore cycles: scripts, event handlers and a JavaScript URL stayed sanitized; benign artwork reloaded; external image attempts triggered CSP and the separate capture origin received zero requests. | High in Chromium |
| Publication server and bridge | The new module is one literal allowlist entry. Live HTTP tests confirmed the capability, Host, Origin and revoked-session checks still reject access, and unknown modules remain unavailable. Existing archive traversal tests passed. Native bridge restrictions and session validity checks were unchanged. | High for server tests; moderate for native bridge inspection |
| Reader resource lifetime | Reviewed listener removal, generation checks, weak ownership, dialog closure and image restoration. Browser tests cover stale callbacks, close/reopen and hidden-reader behavior. No new unbounded listener or bitmap retention path was confirmed. | High for tested behavior |
| Vega smoothing | Existing HTTPS-only, no-userinfo media URL validation remains. Session identity is rechecked after asynchronous work; cancelled late frames cannot replace a new session. The actual pinned CanvasSink implementation reuses the requested two canvases, bounding the observed-canvas set. Lifecycle tests and the production bundle passed. | High for tested lifecycle; moderate for device runtime |

### Inherited behavior considered without inventing a new finding

The Linux media-controls plugin uses predictable artwork filenames and a
prefix-based cleanup check in its per-user runtime/cache location. These predate
the assessed changes. No new cross-user or remote write/delete capability was
established; the investigated misuse required same-user filesystem manipulation
or direct internal-channel input. No claim of privilege escalation or remote
arbitrary deletion is supported by this review, and no unrelated filesystem
redesign is included in the fix.

Publication archive-size policy and the platform codecs remain separate resource
and parser boundaries. Their existence is not evidence that the new image
residency helper introduces a vulnerability.

## Executed validation

All results below are from this assessment, not inferred from the earlier
implementation report. Counts are listed by distinct test group rather than as
an inflated all-platform qualification total.

| Validation | Result | What it establishes |
|---|---:|---|
| Shared cache, UI lifecycle, device budget, player budget, PGS, safe redirect and optimized-image Flutter suites | 82 passed | Host-executed ownership, cancellation, credential-cache separation and budget behavior; includes loopback TLS redirect tests |
| Media-control manager and artwork Flutter suites | 18 passed | Four new credential-boundary regression tests plus existing artwork/state tests |
| Media-controls package API/serialization Flutter suite | 6 passed | Platform-channel serialization and oversized artwork omission |
| Recompiled Android artwork policy Kotlin/JUnit suite | 3 passed | Longest-edge sampling, response-byte bounds and cancellation |
| Reader production-server security tests | 2 passed | Capability/Host/Origin/revocation boundary and actual malicious EPUB restoration |
| Existing reader browser integration and archive tests | 8 passed | Four real-browser integration and four archive tests |
| Reader image visibility/residency browser tests | 8 passed | Lifecycle, stale callback and restoration behavior |
| Comic layout browser tests | 11 passed | Layout and reader lifecycle compatibility |
| Vega smoothing and mixer tests | 13 passed | Cancellation, late results, pause/visibility/PiP and resource cleanup |
| Vega production bundle with pinned Mediabunny | Passed | The real dependency and production bundler accept the changes |
| DEX report and Moonlight preparation Python suites | 22 passed | Crafted metadata handling, coverage consistency and preparation contracts |
| Build-workflow and workflow-security Python suites | 86 passed | 73 build-workflow and 13 workflow-security contract tests |
| Shrinker, build-workflow and workflow-security static guards | Passed | Existing guard policies still hold |
| Previously R8-optimized JVM crypto harness rerun | Passed | New identity creation/reload, signature verification and legacy BC X.509/PKCS8 identity loading/signing |
| Targeted Flutter analyzer, Dart formatting and diff whitespace checks | Passed | The changed Dart source and new tests pass maintained static/style checks |

The browser environment was explicitly configured with Chromium and Playwright;
the conditional security/browser tests executed instead of skipping. Host
Flutter results do not mean that platform-specific device branches executed on
their target operating systems. Test analytics were suppressed. No external
capture or exploitation service was used; adversarial HTTP/TLS fixtures were
local and test-owned.

Useful commands for repeat runs (use the repository's pinned toolchains):

```sh
FLUTTER_SUPPRESS_ANALYTICS=true flutter --suppress-analytics test --no-pub \
  test/services/image_cache_service_test.dart \
  test/services/ui_memory_lifecycle_test.dart \
  test/services/device_performance_test.dart \
  test/mpv/player_buffer_budget_test.dart \
  test/mpv/webos_pgs_overlay_test.dart \
  test/utils/media_server_http_client_redirects_test.dart \
  test/widgets/optimized_media_image_test.dart

FLUTTER_SUPPRESS_ANALYTICS=true flutter --suppress-analytics test --no-pub \
  test/services/media_controls_manager_test.dart \
  test/services/media_controls_artwork_test.dart

# Set PLEZY_CHROME_PATH and PLEZY_PLAYWRIGHT_PATH to installed test runtimes.
FLUTTER_SUPPRESS_ANALYTICS=true flutter --suppress-analytics test --no-pub \
  test/sources/publication_residency_security_test.dart

python3 -m unittest scripts.checks.test_android_dex_report scripts.games.test_prepare_moonlight
PYTHONPATH=scripts/checks python3 -m unittest \
  scripts.checks.test_check_build_workflow scripts.checks.test_check_workflow_security
node --test vega/test/*.test.mjs
```

## Remaining qualification limits

- **Native runtime security: unknown beyond the inspected code and executed
  subsets.** This review did not run full Android Media3/Robolectric/native-plugin
  suites, minified on-device receiver reachability, Apple WebKit/ImageIO devices,
  Windows SMTC, or the Vega television runtime. Android/API-specific provider
  behavior, real pairing/reconnect/input and final release-AAB shrinking still
  require their documented release qualification.
- **Decoder exploit resistance: unknown.** Bounds and ownership improvements
  reduce resource exposure; they do not replace native codec fuzzing or a full
  sanitizer-assisted native test campaign. No such campaign is claimed here.
- **Live server exploitability for SEC-MEM-01: unknown.** URI construction is
  proven and corrected. The review did not submit malicious artwork to a live
  media server or establish arbitrary `thumbPath` control in normal remote
  metadata.
- **Fresh CodeQL results: not produced by this review.** CodeQL remains enabled;
  no scan configuration was disabled. Publication uses `[skip ci]` and does not
  dispatch a new hosted/native build or scanner run.
- **Production memory and Play compliance: not measured by this audit.** The
  security review does not establish Android vitals P90, processed store size,
  or a passing DEX score for a future release artifact.

## Complete changed-file inventory

The following inventory is the union of the five scoped commits. “Build,”
“Artwork,” “Shared runtime,” “Reader/Vega,” and “Documentation” identify the
review workstream. Tests were inspected for the behavior they actually exercise;
native tests not executed in this environment are covered by the limits above.

| File | Workstream | Scoped commit(s) |
|---|---|---|
| `.github/workflows/android-native-checks.yml` | Build | `39a43ed` |
| `.github/workflows/build.yml` | Build | `8abdae7` |
| `CHANGELOG.md` | Documentation | `39a43ed`, `8ddbe3a`, `9b3bc02`, `9bc9dbb` |
| `android/app/src/androidTest/java/com/edde746/plezy/games/MoonlightReceiverReachabilityTest.java` | Build | `8abdae7` |
| `android/app/src/main/kotlin/com/edde746/plezy/exoplayer/ExoPlayerCore.kt` | Build | `8ddbe3a` |
| `android/app/src/main/kotlin/com/edde746/plezy/exoplayer/ExoPlayerPlugin.kt` | Build | `8ddbe3a` |
| `android/app/src/main/kotlin/com/edde746/plezy/exoplayer/ObservingLoadControl.kt` | Build | `8ddbe3a` |
| `android/app/src/main/kotlin/com/edde746/plezy/mpv/MpvPlayerCore.kt` | Build | `8ddbe3a` |
| `android/app/src/main/kotlin/com/edde746/plezy/mpv/MpvPlayerPlugin.kt` | Build | `8ddbe3a` |
| `android/app/src/test/java/com/edde746/plezy/games/MoonlightCryptoCompatibilityTest.java` | Build | `8abdae7` |
| `android/app/src/test/kotlin/com/edde746/plezy/exoplayer/ExoPlayerPluginTest.kt` | Build | `8ddbe3a` |
| `android/app/src/test/kotlin/com/edde746/plezy/exoplayer/ObservingLoadControlTest.kt` | Build | `8ddbe3a` |
| `android/app/src/test/kotlin/com/edde746/plezy/mpv/MpvPlayerPluginTest.kt` | Build | `8ddbe3a` |
| `android/gradle.properties` | Build | `8abdae7` |
| `android/moonlight/consumer-rules.pro` | Build | `8abdae7` |
| `assets/reader/browser.js` | Reader/Vega | `9bc9dbb` |
| `assets/reader/comic-reader.js` | Reader/Vega | `9bc9dbb` |
| `assets/reader/image-residency.js` | Reader/Vega | `9bc9dbb` |
| `assets/reader/reader.js` | Reader/Vega | `9bc9dbb` |
| `docs/maintainers/android-code-optimization.md` | Build | `8abdae7` |
| `docs/maintainers/memory-performance.md` | Documentation | `8ddbe3a`, `9b3bc02`, `9bc9dbb` |
| `lib/extras/extras_widgets.dart` | Shared runtime | `39a43ed` |
| `lib/main.dart` | Shared runtime | `39a43ed` |
| `lib/mpv/player/platform/player_android.dart` | Shared runtime | `8ddbe3a` |
| `lib/mpv/player/platform/webos_pgs_overlay.dart` | Shared runtime | `39a43ed` |
| `lib/mpv/player/player_base.dart` | Shared runtime | `8ddbe3a` |
| `lib/mpv/player/player_buffer_budget.dart` | Shared runtime | `8ddbe3a` |
| `lib/mpv/player/player_native.dart` | Shared runtime | `8ddbe3a` |
| `lib/profiles/profile_avatar.dart` | Shared runtime | `39a43ed` |
| `lib/screens/downloads/downloads_screen.dart` | Shared runtime | `39a43ed` |
| `lib/screens/games/game_cover.dart` | Shared runtime | `39a43ed` |
| `lib/screens/games/romm_detail_screen.dart` | Shared runtime | `39a43ed` |
| `lib/screens/lending/public_libraries_screen.dart` | Shared runtime | `39a43ed` |
| `lib/screens/libraries/tabs/library_browse_tab.dart` | Shared runtime | `39a43ed` |
| `lib/screens/livetv/program_details_sheet.dart` | Shared runtime | `39a43ed` |
| `lib/screens/media_detail_screen.dart` | Shared runtime | `39a43ed` |
| `lib/screens/photo_viewer_screen.dart` | Shared runtime | `39a43ed` |
| `lib/screens/sources/living_room_publication_screen.dart` | Shared runtime | `39a43ed` |
| `lib/screens/sources/publication_reader_screen.dart` | Reader/Vega | `9bc9dbb` |
| `lib/screens/sources/source_widgets.dart` | Shared runtime | `39a43ed` |
| `lib/services/artwork_cache.dart` | Shared runtime | `39a43ed` |
| `lib/services/device_performance.dart` | Shared runtime | `39a43ed` |
| `lib/services/image_cache_service.dart` | Shared runtime | `39a43ed` |
| `lib/services/media_controls_artwork.dart` | Artwork | `39a43ed` |
| `lib/services/media_controls_manager.dart` | Artwork | `39a43ed` |
| `lib/services/ui_memory_lifecycle.dart` | Shared runtime | `39a43ed` |
| `lib/sources/publication_archive.dart` | Reader/Vega | `9bc9dbb` |
| `lib/widgets/connector_brand_mark.dart` | Shared runtime | `39a43ed` |
| `lib/widgets/cycling_media_backdrop.dart` | Shared runtime | `39a43ed` |
| `lib/widgets/music/visualizer_preset_browser.dart` | Shared runtime | `39a43ed` |
| `lib/widgets/optimized_media_image.dart` | Shared runtime | `39a43ed` |
| `lib/widgets/tv_spotlight_background.dart` | Shared runtime | `39a43ed` |
| `lib/widgets/video_controls/widgets/timeline_slider.dart` | Shared runtime | `39a43ed` |
| `lib/widgets/visibility_aware_image.dart` | Shared runtime | `39a43ed` |
| `packages/os_media_controls/CHANGELOG.md` | Artwork | `39a43ed` |
| `packages/os_media_controls/README.md` | Artwork | `39a43ed` |
| `packages/os_media_controls/android/src/main/kotlin/com/edde746/os_media_controls/ArtworkDecodePolicy.kt` | Artwork | `39a43ed` |
| `packages/os_media_controls/android/src/main/kotlin/com/edde746/os_media_controls/OsMediaControlsPlugin.kt` | Artwork | `39a43ed` |
| `packages/os_media_controls/android/src/test/kotlin/com/edde746/os_media_controls/ArtworkDecodePolicyTest.kt` | Artwork | `39a43ed` |
| `packages/os_media_controls/ios/os_media_controls/Sources/os_media_controls/MediaArtworkLoader.swift` | Artwork | `39a43ed` |
| `packages/os_media_controls/ios/os_media_controls/Sources/os_media_controls/OsMediaControlsPlugin.swift` | Artwork | `39a43ed` |
| `packages/os_media_controls/lib/src/media_metadata.dart` | Artwork | `39a43ed` |
| `packages/os_media_controls/linux/os_media_controls_plugin.cpp` | Artwork | `39a43ed` |
| `packages/os_media_controls/macos/os_media_controls/Sources/os_media_controls/MediaArtworkLoader.swift` | Artwork | `39a43ed` |
| `packages/os_media_controls/macos/os_media_controls/Sources/os_media_controls/OsMediaControlsPlugin.swift` | Artwork | `39a43ed` |
| `packages/os_media_controls/test/os_media_controls_test.dart` | Artwork | `39a43ed` |
| `packages/os_media_controls/windows/include/os_media_controls/os_media_controls_plugin.h` | Artwork | `39a43ed` |
| `packages/os_media_controls/windows/os_media_controls_plugin.cpp` | Artwork | `39a43ed` |
| `scripts/android_dex_report.py` | Build | `8abdae7` |
| `scripts/checks/check_build_workflow.py` | Build | `8abdae7` |
| `scripts/checks/test_android_dex_report.py` | Build | `8abdae7` |
| `scripts/games/prepare_moonlight.py` | Build | `8abdae7` |
| `scripts/games/test_prepare_moonlight.py` | Build | `8abdae7` |
| `test/mpv/player_buffer_budget_test.dart` | Shared runtime | `8ddbe3a` |
| `test/mpv/webos_pgs_overlay_test.dart` | Shared runtime | `39a43ed` |
| `test/services/device_performance_test.dart` | Shared runtime | `39a43ed` |
| `test/services/image_cache_service_test.dart` | Shared runtime | `39a43ed` |
| `test/services/media_controls_artwork_test.dart` | Artwork | `39a43ed` |
| `test/services/media_controls_manager_test.dart` | Artwork | `39a43ed` |
| `test/services/ui_memory_lifecycle_test.dart` | Shared runtime | `39a43ed` |
| `test/sources/fixtures/reader_visibility_browser.cjs` | Reader/Vega | `9bc9dbb` |
| `test/widgets/connector_brand_mark_test.dart` | Shared runtime | `39a43ed` |
| `tools/reader-tests/run.cjs` | Reader/Vega | `9bc9dbb` |
| `vega/README.md` | Reader/Vega | `9b3bc02` |
| `vega/package.json` | Reader/Vega | `9b3bc02` |
| `vega/test/mixer.test.mjs` | Reader/Vega | `9b3bc02` |
| `vega/test/smoothing.test.mjs` | Reader/Vega | `9b3bc02` |
| `vega/web/mixer.js` | Reader/Vega | `9b3bc02` |
| `vega/web/player.js` | Reader/Vega | `9b3bc02` |
| `vega/web/smoothing.js` | Reader/Vega | `9b3bc02` |
