# Memory ownership and release qualification

Pleazyng bounds memory according to who still needs it: a visible UI, an active
media session, or a live decoder. These controls apply across the shared Flutter
app and the relevant native backends. They are allocation policies, not measured
resident-memory savings or Google Play compliance results.

## Shared UI artwork

`UiMemoryLifecycle` treats `resumed` and `inactive` as visible. An unfocused
window, permission dialog or visible picture-in-picture must not be mistaken for
a hidden application. `hidden`, `paused` and `detached` suspend browsing artwork.

`VisibilityAwareImage` removes the image subtree, releasing ImageState,
ImageInfo, image-stream listeners and app-owned subtitle image handles. It keeps
the surrounding view state and the image's last layout size, so removal does not
collapse scroll extent. Resume creates a fresh image subtree at the same place.
The shared image widgets and the app's direct Flutter image consumers use this
lifetime. The webOS PGS overlay also disposes its decoded subtitle images.

While hidden, the Flutter image-cache count and byte limits are zero. UI artwork
requests are rejected; queued requests are completed as canceled and active HTTP
transfers receive an abort signal. Library prefetch does not enqueue new work.
One warm-up frame flushes widget disposal even when ordinary frame scheduling is
paused, followed by a generation-guarded cache trim. A quick resume cannot apply
a stale deferred trim.

Active background audio has a separate one-request artwork queue and cache-key
variant. Its internal routing marker never reaches the media server. Library
artwork cancellation therefore cannot interrupt the current lock-screen cover.
Downloads retain their independent transport and ownership.

This replaces the previous RSS-triggered background cache clearing. Clearing
Flutter's live-image tracking alone does not dispose image handles held by
widgets; [Flutter's ImageCache documentation](https://api.flutter.dev/flutter/painting/ImageCache/clearLiveImages.html)
explains that distinction. The process RSS watchdog remains a separate pressure
heuristic and is not treated as Android's anonymous-RSS-plus-swap metric.

## Media-control artwork

| Backend | Ownership and bound |
|---|---|
| Android | Bounds-first decode, longest-edge sampling, aspect-preserving output at most 512 pixels, encoded input at most 8 MiB; obsolete downloads/work are canceled. Published notification bitmaps are not recycled while the OS may still use them. |
| iOS, tvOS, macOS | ImageIO thumbnail decode at 512 pixels. URL input streams to a temporary file with an 8 MiB bound. Raw data has one serial worker and one replaceable pending item. Generations reject stale completion. |
| Windows | Shared Dart thumbnail decode supplies bounded encoded pixels; the native queue keeps one replaceable metadata snapshot. Clear is an ordered barrier and releases the old artwork stream. |
| Linux | Shared Dart thumbnail decode supplies bounded encoded pixels. Native file publication checks the encoded bound and keeps authenticated server URLs out of MPRIS metadata. |

Server thumbnail requests are 512 by 512 without cropping. Desktop decoding
preserves aspect ratio and does not upscale a smaller original. Metadata changes
coalesce into the current request and latest pending request instead of retaining
every intermediate cover. Clear, suspend and disposal invalidate pending work.

## Active player packet buffers

`PlayerBufferBudgets` registers actual MPV and ExoPlayer sessions, including
music/overlap players and workspace video slots. Constructing a plugin does not
reserve memory. Matching end events, stop and disposal release the registration.
Native system players without a controllable packet allocator opt out.

The shared normal allowance is one eighth of detected physical memory, clamped
to 128–512 MiB. Unknown-memory defaults are 512 MiB on desktop and 256 MiB on other
Flutter platforms. Physical memory is read from the existing Android channel,
Apple/Windows device information, or Linux `/proc/meminfo`; unavailable values use
the bounded fallback.

These are **soft process allowances**, with playback-preserving rules:

- A single foreground player retains its requested cache limits.
- Forward read-ahead takes priority over backward seek history.
- Explicit forward-buffer settings remain the user's floor.
- Unknown MPV bitrate retains requested read-ahead. Once known, its floor is at
  least 32 MiB or six seconds of observed data, up to the requested limit.
- Necessary stream floors may exceed the shared allowance.
- Hidden sessions discard optional backward history. A single background
  audio/PiP session keeps its forward read-ahead on visibility changes alone.
- Memory pressure reduces the soft allowance and removes optional history.
- ExoPlayer's byte cap retains ten seconds of playout headroom, adjusted for
  playback speed, and stops optional preloading at its shared target.
- Capacity is redistributed when another session closes or the app resumes.

Temporary budget writes are serialized with explicit options and source changes.
They never become the user's steady restore target. File-local Live TV/DVR cache
options restore the following file's original request. Gradual bitrate increases
refresh the read-ahead floor.

On Android, `ExoPlayerPlugin` separately registers application
`ComponentCallbacks2` for its MPV fallback. A fallback now receives pressure even
when its activity is stopped or being recreated. Shared MPV caps intersect the
existing native pressure cap; releasing a share cannot undo a real pressure
reduction. Memory-budget channel calls include the native instance identifier.

Decoder surfaces are released only after their producer has stopped. A driver
whose close remains wedged may retain live surfaces; forcibly freeing those
buffers could leave a decoder writing into released memory. This work does not
claim to resolve that device-driver failure.

## Platform scope

The Flutter visibility and applicable MPV policies cover Android phones/tablets,
Android TV/Fire TV/Automotive, iOS/tvOS, macOS, Windows, Linux and the Flutter TV
embedders. Actual backend support determines whether packet limits participate.
The Android shrinker changes are specific to DEX; see
[Android code and resource optimization](android-code-optimization.md). Existing
Apple dead-code stripping and Windows release link optimization remain enabled.

Embedded/browser publication views have their own DOM image owners. Comic views
drop decoded image nodes while keeping page figures, pan position, panel choice
and strip geometry. EPUB views suspend image/picture/SVG sources and CSS image
properties in place, keeping the live DOM, CFI, annotations and settings. Resume
restores the original attributes and inline-style priorities. Obsolete callbacks
cannot remove a newer restore's listeners. Navigation that advances while hidden
publishes the current reading location when the reader becomes visible again.

The Flutter reader supplies both application and retained-route/workspace
visibility to embedded WebViews. An external Linux browser follows its own page
visibility. Closing a thumbnail dialog releases its images; hiding it preserves
its form contents. Eight Chromium visibility scenarios, eleven comic-layout
tests and the existing guided-panel browser regression exercise these paths.

Vega's optional smoothing input has an 8 MiB URL cache and a two-canvas source
pool. Pause, seek, hidden/frozen pages, page-cache transitions and native video
PiP dispose that input before returning its iterator. Cleanup releases decoded
canvases, CPU pixel caches and GPU drawing buffers; late results cannot replace a
new session. Visible playback restarts at the native video's current position
with the selected strength. The controller does not pause or seek native media.
Its 13 Node regression tests and the pinned Mediabunny production bundle pass.

The inspected HarmonyOS playback path uses AVPlayer/XComponent and already
serializes player release with source-generation checks. Roku uses SceneGraph
Video/Poster, retires previous frame files and clears the Poster URI at stop; its
game gateway already bounds JPEG frames to 640 by 360 and 512 KiB. These paths do
not have Vega's duplicate application-owned smoothing decoder. No equivalent
canvas change is required for them; device memory measurement remains separate.

## Regression coverage

Focused tests cover ownership and behavior rather than claiming an RSS result:

- `test/services/ui_memory_lifecycle_test.dart`: hidden subtree disposal,
  retained form state/scroll extent, focus loss and quick resume.
- `test/services/image_cache_service_test.dart`: queued and active cancellation,
  permit recovery, hidden media artwork, timeouts and credential-safe caching.
- `test/services/device_performance_test.dart`: zero hidden cache budget and
  restoration of device/display-specific limits.
- `test/services/media_controls_artwork_test.dart` and
  `media_controls_manager_test.dart`: actual image decoding, aspect ratio,
  encoded bounds, rapid track changes and stale completion.
- `test/mpv/player_buffer_budget_test.dart`: simultaneous sessions, lifecycle,
  source identity, custom/file-local budgets and observed bitrate changes.
- `test/mpv/webos_pgs_overlay_test.dart`: actual bitmap disposal while hidden and
  correct subtitle repaint after resume.
- Existing image, logo, backdrop, avatar, connector, photo-viewer and extras
  suites exercise unchanged visible layouts, navigation and fallback behavior.
- Native Android artwork policy and player tests cover decode bounds, fallback
  pressure delivery, shared/native cap interaction and ExoPlayer headroom.

The Android native workflow now includes `:os_media_controls:testDebugUnitTest`
and retains its XML results alongside the existing app/plugin reports. Running
shared Dart tests does not replace Android device tests or Apple/Windows builds.

## Release evidence still required

`scripts/perf/release_memory.py` now records the installed Android release
artifact and all of its app/worker processes during each requested scenario.
It verifies the supplied APK's SHA-256 against the installed APK, requires AOT
code and non-debuggable package flags, records device RAM/backend/channel and
keeps raw PSS/RSS/swap-PSS observations. It does not install, launch, stop or
alter the application. Perform the named scenario while it records:

```sh
python3 scripts/perf/release_memory.py \
  --apk path/to/pleazyng-amazon-firetv.apk --serial DEVICE_SERIAL \
  --source-sha FULL_PRODUCT_COMMIT --channel firetv --backend mpv \
  --device-kind physical --scenario hide-resume --seconds 300 \
  --output evidence/firetv-hide-resume-memory.json
```

Use the exact product commit from the release attestation. The collector binds
installed bytes to the supplied APK; its source SHA remains operator-declared
and must be checked against that attestation. Standalone APKs are supported;
Play split installations require separate package-set qualification. Declare
emulator runs as `--device-kind emulator`; the collector rejects known emulator
properties when physical evidence was requested.

Record cold start, artwork browsing, hide/resume, background audio, UHD and live
playback, concurrent players, reader suspension, picture-in-picture and
low-memory recovery separately. A killed or missing process is an explicit gap,
not a zero-byte sample. PSS is summed across app processes; per-process RSS is
preserved because summing shared RSS would overstate unique memory. The report
contains peak, last-ten-sample settled median and empirical sample P90 PSS.
Its `production_p90_compliance` stays `not_measured`: lab samples do not replace
Play's production dataset. Report interruptions atomically retain prior samples.

Use the exact release binary, record device RAM and backend, and compare the same
scenarios before and after the change: a long artwork browse, repeated hide/resume,
audio track changes in the background, large local covers, UHD playback, live TV,
multiple workspace players, reader suspension and picture-in-picture.

Record peak and settled memory, image/canvas ownership, decoder count and
rebuffering. Do not compare debug-JIT memory with a release-AOT baseline. Include
low-memory devices and real Apple/Windows builds when qualifying those backends.

For Google Play, inspect the uploaded AAB's DEX report and Play Console's actual
daily P90 anonymous-RSS-plus-swap and bitmap metrics by device RAM and process
state. Check the current [Product Requirements](https://support.google.com/googleplay/android-developer/answer/18852573)
for the applicable thresholds and observation window. The source changes,
unit tests, packet ceilings and a passing DEX report cannot establish production
P90 memory compliance.
