# December 10 stabilization record

This records the source corrections for the December 9 assessment. It is not a
release or device-qualification certificate. The latest published release checked
during this work was 3.0.55; these changes must reach a new complete release before
they fix installed customer copies.

## Findings and disposition

| Assessment finding | Current source behavior | Remaining acceptance |
| --- | --- | --- |
| Android TV Back and release failures | Android 13–15 Back correction retained; release guards, Android instrumentation registration, Windows extraction and Snap setup corrected. Compatible hosted/JIT selection uses current capacity rather than the superseded November policy. | Dispatch and complete the current-source release; test Back in its packaged Android TV build. |
| Independent libraries disappear during a server outage | Libraries remains reachable for independent/downloaded sources; unavailable server sections no longer decide whether those sources can be browsed. Selection survives server availability changes. | Exercise a mixed local/network/server library on packaged clients through disconnect and reconnect. |
| Lifetime access and account recovery | Verified cross-store access uses signed, account/store/installation-bound lifetime grants. Timeouts do not revoke paid access. Recovery codes, passphrase changes and session revocation preserve verified purchases and gifts. | Deploy/enable supported providers and record a real purchase → link → fresh-device restore → recovery → refund flow. Public service probes returned an edge 403, which did not reveal backend health. |
| Motion quality and resolution | Native-size GPU motion-vector work replaces the hidden C6 640×360 reduction. Desktop native-depth UHD processing and cropped SDR Neural fitting are implemented in the matching engine source. Diagnostics distinguish blending, vectors and Neural processing and report generated output. | Rebuild/pin the native artifacts and qualify pans, cuts, subtitles, gradients, audio synchronization and sustained throughput. A successful filter attachment is not a quality result. |
| Native Moonlight limits | A GameStream-specific capability/request contract negotiates quality, codecs, speaker layout and controller seats against the actual native receiver. Transport handles multichannel Opus, feedback and host-requested motion where the platform adapter supports them. | Package and test the host-negotiated result on each receiver. No blanket AV1 HDR, 4:4:4, microphone, controller-sensor or latency claim follows from receiver presence. |
| Platform and distribution differences | One versioned catalog drives platform/channel/backend rules, the in-app edition view, diagnostics and a generated website matrix. The edition view is reachable before sign-in or purchase. | Deploy the website change; retain runtime observations separately from source inclusion and device qualification. |
| Background recording and podcasts | Recording creation declares an app or server owner; confirmed server reservations survive app closure. Explicit per-profile/feed consent permits podcast downloads, notifications and retention in supported OS workers, with shared work leases and cancellation. | Verify the configured DVR server and OS behavior on real devices. App-owned recordings still require an awake app; TV clients without an installed worker retain foreground podcast automation. |
| Apple Music ownership | Playback has a shared owner, persistent mini-player, queue, pause/resume/seek/skip and native-state reconciliation. Theme audio participates in arbitration. Profile teardown invalidates playback immediately and defers only unsafe widget notifications. | Qualify MusicKit authorization, interruptions, audio routes and profile transitions on a signed iOS build. This does not add a macOS MusicKit implementation. |
| OverDrive consumer journey | Approved-library selection, provider-hosted patron sign-in, paged catalog browsing, borrowing, loans, holds, returns and fulfillment replace raw token/reserve-ID entry in the normal flow. Partner tools remain a separate advanced route. | Configure an approved library on the relay and perform live patron/fulfillment acceptance. Arbitrary libraries and provider DRM formats are not automatically supported. |
| Discovery and settings | Games has a discoverable setup route; settings are searchable and advanced playback controls are grouped. First-run Music, Podcasts, Live TV, Games and Files routes use the same profile authorization and navigation boundary. | Device usability/focus review, including the normal remote and screen-reader paths. |
| Localization | Canonical generation validates 37 locales and 5,861 messages. This batch adds 714 individually AI-reviewed account/capability translations and 3,175 reused/shared values with distinct provenance. | 1,590 keys still have explicit English fallback somewhere (55,999 locale/key entries). Native-speaker and device review remain unperformed for this batch. |
| Shared integration boundaries | Source availability, profile teardown, playback ownership, background consent/work leases, entitlement state and edition capabilities have focused contracts and regression tests. | Continue validating cross-feature journeys against release packages; file-size reduction alone is not an architectural acceptance criterion. |
| Size and memory claims | Release assembly emits exact artifact sizes/checksums. The Android release collector binds samples to installed APK bytes and retains process RSS/PSS/swap measurements and scenario metadata. | Apple-processed per-device download sizes, physical-device release memory and production Play P90 evidence remain unmeasured. |

## Internal Dolby Vision output remains open

The Kodi/CB1 launcher, addon and bridge stay removed. Embedded DV/FEL processing
and HDR-first/SDR compatibility recovery remain inside Pleazyng.

**Native Linux Dolby Vision HDMI output is not implemented.** A PQ/BT.2020
surface, ordinary HDR metadata, an EDID capability, or reconstructed FEL pixels
does not establish Dolby Vision HDMI transport. The internal renderer still
needs a supported platform transport for the Dolby output mode and its required
metadata/signaling. It must then be verified through the actual receiver/display
chain. The edition catalog reports this limit instead of converting HDR output
into a Dolby Vision claim.

## Verification recorded

Use each feature's record for exact test scope; counts below are separate runs
and are not summed into a fabricated full-suite total.

- Full server `go test -mod=readonly -race -count=1 ./...` passed all four
  packages, including account security and the OverDrive relay.
- Account/offline-navigation/settings tests passed; the final profile/setup and
  OverDrive account lifecycle run passed 25 tests, including invalid saved
  metadata, refresh rotation, revocation, late callbacks and profile switching.
- Ten additional OverDrive protocol tests passed, and two UI tests exercised
  hosted sign-in through catalog browsing and the separate advanced route at
  a 390 × 844 viewport with 2× text scaling. These used controlled provider
  responses, not a live library account.
- Podcast worker recovery passed 30 focused tests and 16 Apple Store restriction
  tests. Theme/shared-ownership tests passed 51 cases. Apple teardown/client and
  profile navigation passed 27 cases in the isolated fix.
- Capability model/navigation/platform checks passed 39 cases. Edition-view
  remote navigation and large-text tests passed, including reading every row
  without activating the external comparison link.
- CI checks passed 12 capacity/wiring, 73 workflow, 13 security and 100 release
  driver cases. Broker trust/assignment/capacity checks passed 57 cases. Actionlint
  used the existing exclusions for `concurrency.queue` and the custom `xcode-27`
  label; this is not an unqualified stock-actionlint result.
- Release memory collection passed five tests plus artifact-checksum coverage.
  These verify the collector, not a device memory target.
- Tizen's internal filtered HDR10 output passed 81 focused Flutter cases,
  12 Python recipe/cache cases, real-header compilation and deterministic
  UHD pixel/metadata/viewport and output-ownership tests. The output preserves
  10-bit PQ frames outside the SDR texture; this is not Dolby Vision transport.
- Harmony changes passed four rebuilt native test executables plus SDK-header
  object compilation. A full ArkTS/HAP build and physical output remain open.
- The final HLS recording correction passed 21 capture/recovery cases, including
  storage exhaustion, permanent-error termination, temporary outage retry and
  retained playable segments.
- Android host-native tests passed seven DV bridge and four audio-buffer cases.
  The actual Gradle JVM attempt stopped before tests because the locked Gradle
  distribution and Android/JDK prerequisites were unavailable. See the
  [Android checkpoint](android-jvm-check-2026-12-10.md).
- Localization validation passed with unchanged fallback ceilings of 1,593 keys
  and 57,090 entries. Review-record validation and five atomic promotion tests
  passed. Generated draft translations were not automatically promoted.

## Publication and runtime dependencies

The source batches are committed directly to `main` with `[skip ci]` while the
complete current-source release remains a separate execution step. Preserve
concurrent source changes and immutable release/native artifacts.

1. The desktop native changes are published in `snapetech-org/mpv-build` at
   `680d2c046a3651149269905568043dbb5c4e33a4`. Run its `publish.yml` with
   `action_tag=build`, `runner_pool_tag=public`, and `apple_runner_pool=hosted`.
   After the build publishes the verified `artifacts.json`, update Pleazyng's
   native pins using the repository's atomic pin/sync script. The source commit
   alone is not a binary revision.
2. The broker capacity publisher/admission correction is published in
   `snapetech-org/packer` at
   `6ea67a6cb50b8bbd10b7de2e84d35099f59e5336`. It has not been deployed or
   restarted on the runner hosts. Install through the host's normal process when
   the broker owns no running guests, then verify fresh capacity receipts.
3. Use the [complete release procedure](full-release-build.md) for one immutable
   current-source candidate, all required platforms, compatible hosted/JIT
   selection and artifact reuse. Do not rerun an old workflow and describe it
   as validation of the new workflow revision. Do not move an existing tag.
4. The website matrix implementation is published in `snapetech-org/plezyng.app`
   at `0149b75de2e12241c36b4c2834e290b636dd7adc`. Its existing manual deployment
   syncs the canonical app catalog before building. A commit is not a production
   deployment.

The available GitHub connection could publish Git objects but exposed no workflow
dispatch operation. Local CLI credentials were absent; the connected browser
was unavailable and the fallback browser was signed out. Authenticated dispatch
is still required for the native build, release and website deployment. No
privileged workflow trigger was added to bypass that missing authentication.

## Feature records

- [Platform/channel catalog](../product/platform-capabilities.md)
- [Lifetime access and recovery](lifetime-accounts.md)
- [Recording ownership](../plezyng/iptv/RECORDING_OWNERS.md)
- [Podcast consent, downloads and retention](../plezyng/podcasts/CLIENT_CONTRACT.md)
- [Apple Music ownership](../plezyng/music/APPLE_MUSIC.md)
- [OverDrive relay and consumer journey](overdrive.md)
- [Motion processing and qualification](../plezyng/motion-processing.md)
- [Apple processed download sizes](apple-app-size.md)
- [Release memory collection](memory-performance.md)
- [Translation review provenance](../localization/journey-semantic-review-2026-12-10.json)
