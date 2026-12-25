# Pleazyng on PS5 and PS5 Pro

Record the commit, app version, console model, firmware, controller, display and refresh setting for each hardware run. Keep the build identifier PPSA98637. A successful build proves archive integrity. It cannot establish playback speed, HDMI signalling or successful account approval on a console.

## Account and library checks

1. On a clean profile, open Connectors and select Plex. Enter the four characters shown on the console at [plex.tv/link](https://plex.tv/link). Confirm that the intended Plex account and its servers load. Relaunch and check the same library.
2. Repeat after sign-out. Cancel with Circle while a request is pending. Request a replacement with Triangle. Approving an old code must leave the new session untouched. Test a disconnected console and retry after restoring the connection.
3. Test Jellyfin Quick Connect and password authentication separately. Test Emby using a password, and passwordless sign-in only on an account configured for that. Check failed credentials, server base paths, restart and sign-out.
4. Link Stremio through its code screen. Load a Nuvio manifest, an M3U source and an Xtream account separately. For each source, verify the catalog and start an item. Verify that a rejected Xtream account is reported.
5. On Home, use Options and open Library layout. Move a library with Left or Right, hide it with Cross and reopen the drawer with Square. Expand hidden libraries and confirm that the item remains reachable. Expand and collapse two different servers, restart, then check the order. Disconnect one server and retry from Reconnect libraries.

6. Search for a movie, show, audio track and downloaded book. On a results page, cycle types with L2 and R2, open sort and filter with Options and switch grid and list with Triangle. Use Touchpad for a new search. Options on Search in the drawer opens session history. Remove an entry with Options and check that history clears on exit.

7. From a movie or episode in Search or Explore, select Download. Test Plex with downloads enabled, Jellyfin and Emby over HTTPS. Try a server that denies downloads and one that ignores range requests. Cancel mid-transfer with Circle. Check that only completed files appear in Downloads. Restart without a network, open a saved title and use Options to remove its local copy. Repeat for a podcast under Libraries → Podcasts → Save episodes.
8. Open Libraries → Photos and home videos. Check a local folder, a USB drive and an authenticated server album. Compare the opened photo with the original. Use Options in the grid for a slideshow, Cross to pause, Options while playing to change the interval and Triangle to zoom. Confirm that Circle during a remote load discards the late response. Check a home video opens in the player.

9. In Live TV, check M3U and Xtream separately. On an HTTPS Jellyfin or Emby server with a tuner, browse On now, Sports, Favorites and the channel schedule. Start a channel, add it to Multiview, then promote it. Check a 4K original and a server-generated HLS variant against the server playback dashboard. The client leaves the output width and bitrate to the server.
10. On a test DVR profile, confirm a single program and a series. Verify the dates and padding on the server, play and resume a recorded title, and cancel only the timers created for this test. Check that backing out before confirmation leaves the server unchanged. Repeat with a profile without recording permission.

11. Enable Automatic downloads from a series, the Options menu inside a library or a subscribed podcast. Choose a count and return to browsing. Check Downloads → Automatic downloads → Refresh status. Run the check twice, switch accounts and cancel during a transfer. Verify that existing originals stay intact and that no copy from the replacement account appears. Scheduled checks run hourly while the app is open. Pausing or removing a rule keeps existing files.
12. From Libraries → Watch Together, create a room and join it from another device using the displayed code. Alternatively use the same HTTPS self-hosted relay on both devices. The host searches for a movie or episode and chooses Share with room. The other participant chooses Find this title, then Use this copy. Check that a same-length remake with a different year and a different episode number each prompt for confirmation. Verify that season zero remains a special and that a missing episode number is left blank. Check the prompt for a different duration, room lock, host transfer, controller pause, a scrub seek, a dropped connection and changing to unrelated playback. Verify actual audio timing on both devices. Test a regular-speed title first. The PS5 currently follows other rates through position corrections.
13. The controller suite includes an isolated TLS relay and a simulated player. The relay checks framing, membership, media descriptors, stale revisions, a dropped connection, host restrictions, local source isolation and leaving. Test live interoperability with a Flutter client separately.

14. Under Music, open a folder and choose Play all or Shuffle. Press Options on a track to add it to a playlist. Check the same actions for a server album from its Sort and filter menu. Plex tracks must resolve to the correct server after its resource list changes. Use an account with downloads disabled to confirm denial. Check queue order, repeat, automatic advance, history and playlists after restart. Disconnect a drive and verify unrelated playback does not advance the queue.

In Settings → Appearance try all five poster sizes. Verify that Up and Down follow the visible columns and L1 and R1 move two rows. On a multi-row library or search grid, press R3, select an initial with Up or Down and press Cross. Circle cancels without moving the cursor. In a library, press Right from the last card in a row to enter the strip and Left from the strip to restore the card. Left from the first column opens the sidebar. The jump strip uses the current results and groups titles that do not start with A–Z under #. Check Triangle for list view, reduce motion and transparency, Home clock and watched/favorite labels. Reopen the app to verify persistence. Check that the highest poster density keeps both title and year captions clear of the filters. Movies and shows without a provider year should have only a title. Photo albums keep their own four-column layout.

Never attach a room code, pairing code, password, token, playlist URL or account file to an issue.

The normal controller suite simulates account responses. It exercises the app HTTPS client against a loopback server for Plex pairing, sign-out, DVR HTTP methods and private byte ranges. Set `PLEAZYNG_LIVE_PLEX=1` when running it on a host with libcurl development headers to request a real anonymous Plex code. It checks for four characters, polls once and cancels locally without displaying the code. Use `PLEAZYNG_LIVE_PLEX=native` on a host with direct internet access to exercise the generated provider, app HTTPS worker and packaged certificate bundle together. This mode requires direct HTTPS to plex.tv. The libcurl mode uses the host proxy settings. Console networking, display and account approval still need step 1.

## Playback measurements

Open Settings → Playback → Playback diagnostics after each session, before closing the app. Record the player scanout, the VideoOut reading and the actual TV input information separately. If the console converts SDR to HDR, these readings can differ.

- Compare SDR, HDR10 and a known Profile 7 FEL title. Check the changes in reconstructed and base-layer frame counters. A reconstruction count does not establish Dolby Vision HDMI output. The current renderer has SDR and HDR10 scanout modes.
- With a 3840 × 2160 SDR source at 24 fps, test ANVIL-S and ANVIL-M separately. Confirm that the reported model and input size match. A midpoint exceeding 41.67 ms fails the real-time budget. One fast sample cannot establish sustained performance. Check at least five minutes of motion, audio sync, seek and recovery.
- Start four independent 3840 × 2160 titles, first AVC, then HEVC Main10, then mixed providers. Use a known input frame count. Record the per-pane decoder, resolution and submitted and decoded counts. Compare both with the source and verify wall time, actual display cadence and audio sync. Keep all four panes visible during the count. An intentionally hidden pane continues decoding without being submitted.
- In a separate run, switch audio, mix, reorder, promote, exit and reconnect. Check playback position after promotion, including recovery from a decoder failure. Verify that a game session and a promoted movie can regain the decoder when the grid closes.

Use **Save measurements** to write `pleazyng-playback.json` in the app data folder. Each save replaces the last export. The file contains numerical counters only. It covers the last observed ANVIL segment, the last grid and session-wide FEL counts, which may come from different titles. A decoder reset, resolution change or model change starts a fresh timing segment. Compare `totalUs` with `budgetUs` and inspect `late` and `aborted`. The `frames` count includes all measured ANVIL attempts. `aborted` counts attempts that kept the confidence midpoint after reaching the deadline. Pane `spanMs` and `longestGapMs` start at submission two to exclude initial surface allocation. Compare the span with `sourceSpanMs`, the difference in media timestamps between those same two submissions. Verify picture counts separately. A seek or timestamp discontinuity can invalidate a span comparison. Hidden panes and intentional pauses can affect the result.

In schema 1, `playerMode` is 0 for unobserved, 1 for HDR10, 2 for SDR after an unavailable HDR10 request, 3 for SDR with HDR disabled and 4 for normal SDR. `videoOutRange` is 0 for unknown, 1 for SDR and 2 for HDR. ANVIL `quality` is 1 for S, 2 for M, 3 for S Fast and 4 for M Fast. The `frames` count includes completed and aborted attempts. The separate `skipped` count covers eligible midpoints during recovery. The source dimensions are `width` and `height`. The padded inference dimensions are `graphWidth` and `graphHeight`. Inspect the TV independently for actual input signalling.

Set `PLEAZYNG_UHD_CYCLES=50` on a test host for approximately five minutes of four independent 4K Main10 streams. The suite loops four six-second encodes with different image orientations and tones. Compare against 7,200 input pictures per pane. The test reports unique uploads and the longest interval between uploads after warm-up. Give the host at least 5 GiB of temporary storage. Add `PLEAZYNG_UHD_HTTP=1` to serve those same four files over loopback HTTP with byte ranges. Both modes work with `PLEAZYNG_REQUIRE_NO_DROPS=1`. Set `PLEAZYNG_REQUIRE_REALTIME=1` to additionally require the second-to-final span to be within one source interval of the expected span, and no gap longer than two source intervals. A complete count can still include visible pauses. Check the longest gap and elapsed time as well.

In the TV overlay, open **More** after Downloads to reach unconfigured destinations. A saved pick, a configured Sunshine host or a connected catalog keeps the corresponding shortcut in the main list. Check that collapsing More keeps the active destination highlighted and that Settings stays last. The full launcher and startup preferences keep every original route.

The drawer also includes Files, Audiobooks, Books, Comics, Magazines and Podcasts. Nonempty console shelves and subscribed podcasts appear above Downloads. Empty shelves stay in More. Files supports mixed media in the console Files directory and on USB. Check that browsing nested folders never offers the Downloads removal action.

In Playback → Multiview recordings, **Keep frames** is the default. Visible 4K recordings at 20 fps or higher can queue up to four additional full-size pictures per pane (about 506 MiB total at 3840 × 2160) and hold the corresponding preview audio until publication. A due picture can queue while a visible pane catches up, so the decoder can prepare the next picture during the upload. Visible recorded panes wait up to 1.5 seconds for a texture to retire and retain full-size decoded pictures under CPU load. This can buffer. Live feeds, hidden panes and a stalled compositor never wait indefinitely. **Catch up** retains the previous playback-clock policy. For a seekable title that was on time within the last three seconds, a visible pane can retain its pending picture up to 750 ms late during a temporary stall. The decoder keeps the original clock and catches up as the renderer accepts pictures. The allowance drops to 200 ms under sustained load. If the compositor stops visiting a pane, the decoder waits up to 600 ms for UHD recordings in **Keep frames** mode and 160 ms otherwise. The UHD recovery test also pauses all renderer callbacks for 310 ms. The controller test temporarily refuses uploads for 1,020 ms and checks all 48 source pictures arrive in order. This recovery applies only to recorded files.

The software compositor reuses the scale context for each pane and skips repeated draws of unchanged, nonoverlapping tiles on aligned grids. Focus, audio, geometry and picture changes invalidate the tile. Floating windows repaint over the background. Failed scaling leaves the picture unacknowledged for retry. AGC uses a separate ring of four texture slots per pane.

For UHD RGBA pictures with a matching pitch, the decoder worker can write directly into GPU-mapped memory. Each pane allocates up to ten mappings on demand, shared across the four queued pictures, the current picture, the writer and the four texture slots. At 3840 × 2160 this can reserve up to 320 MiB per pane. A mapping becomes writable again only after every consumer releases it. If a mapping is unavailable or the layout is incompatible, the worker uses the ordinary CPU buffer and upload path.

Compare each pane’s `directTextures` measurement with its submission count. It counts new pictures accepted using a descriptor backed by the worker’s mapping. Repeated draws and refused submissions do not increment it. This measures removal of the RGBA upload copy. Decoder selection, frame timing and physical display output require separate checks.

Multiview converts 8-bit planar 4:2:0 and NV12 directly into the RGBA upload
surface on AVX2 systems for widths divisible by 32 and even heights. It widens
samples in registers and uses the source range and colour matrix. The 8-bit
test compares both layouts at UHD and checks the scalar reference, padded
strides, truncated rows and both colour ranges. Unsupported layouts retain
the existing libswscale path.

The Main10 conversion test compares every RGBA pixel of an aligned 4K surface with ordinary cached writes. It also checks misaligned destinations and both planar and native interleaved input. The AVX2 converter uses streaming stores on cache-line-aligned UHD buffers and fences them before the renderer receives a frame. Contiguous UHD texture uploads use SSE2 streaming stores when the destination and byte count are cache-line aligned. The renderer still flushes the mapping. The allocation test checks every copied byte and both boundaries. Measure the full grid separately.

**ANVIL-S Fast** and **ANVIL-M Fast** use full-resolution motion and apply a lower-resolution correction. A 3840 × 2160 input uses 16 × 16 motion-aligned averages, reflected padding to 240 × 144 and a bilinear correction on all three full-size output planes. Fast retries after one eligible midpoint on the first overrun and doubles the wait on consecutive overruns, up to 24. Measure these modes separately from source-resolution inference.

Set `PLEAZYNG_FAST_FRAMES=7200` when running `ps5/tests/controller.sh` for 7,200 intervals per Fast model using alternating, shifted 4K 10-bit test frames. The host test runs without pacing or decode. It reports applied corrections, deadline stops, late midpoints and the mean time for applied corrections. The skipped count reports recovery midpoints separately. Keep full-rate, real-content console qualification separate.

The original **ANVIL-S** and **ANVIL-M** modes retain all weights and output pixels. Stride-one 3 × 3 stages with matching input and output channel counts of 16, 32, 64 or 96 use float32 Winograd F(2,3) where available. The original kernel handles unsupported shapes, odd final rows and transform allocation failure. The transform changes floating-point summation order. Run the independent ONNX output checks and time full moving sequences separately. Passing the accuracy tests does not imply real-time performance. During playback the interval budget includes the confidence pass. Inference checks the deadline between rows and layers. Allocation, active row work and committing a complete correction can still overrun. A stopped attempt leaves the confidence midpoint intact and waits 24 eligible midpoints before retrying.

The packaging test in `ps5/tests/controller.sh` uses four six-second 4K/24 AVC clips with distinct colours and a changing marker. It also opens a moving 4K/24 HEVC Main10 clip in four independent decoders. A mixed-codec case pairs two AVC decoders with two HEVC Main10 decoders. These cases exercise FFmpeg and the texture upload code with simulated device calls. Set `PLEAZYNG_REQUIRE_NO_DROPS=1` to fail this host test on any missed submission. The slot tests simulate Main10 surfaces, four simultaneous leases, an occupied game or movie decoder, a partially allocated extra slot, startup failure, failure during playback and end-of-stream drain. Neither test measures HDMI flips.


For seekable UHD AVC and HEVC titles, each pane tries to claim a resident decoder or allocate an independent queue at the coded dimensions. The driver can deny these requests. Check the decoder and frame counts for **each** pane after closing the grid. A software pane uses three HEVC or two AVC frame workers where supported. The AGC renderer acknowledges a submission only when its current texture matches that pane, picture version and dimensions. A busy ring retaining an old texture does not increment the count.

### Profile 7 carrier verification

In Playback diagnostics choose **Test Dolby Vision carrier**, then open a Profile 7 FEL title with automatic reconstruction enabled. The next timestamp-matched pair builds a full-size 12-bit opponent image before the separate 10-bit compatibility conversion. Full-width cropped titles are placed at their original pixel size in a 2160p or 1080p raster. Black bars use opponent-domain black, and authored active-area offsets include the added rows. The test packs the picture and its display metadata in memory, reads all three copies of the metadata bits back and releases the temporary buffers. This one-frame test can pause playback briefly. It never saves a picture.

The measurements export includes `dvCarrierState` (0 idle, 1 armed, 2 working, 3 allocation failure, 4 reconstruction failure, 5 unsupported metadata, 6 invalid frame, 7 packed), `dvCarrierWidth`, `dvCarrierHeight`, and `dvCarrierPackets`. The transport rejects missing L1 data, an unsupported signal description and extensions that cannot be reproduced exactly, including variable-length L8 trims on unmodified FFmpeg 7.1.1. A rejected test does not turn off normal FEL processing.

**Packed** confirms only the in-memory carrier. The PS5 SDK in this build exposes no documented Standard DV vendor InfoFrame control. The player must not send packed opponent data through generic HDR10 or SDR scanout. Only an actual compatible output driver and a verified HDMI signal at the sink could establish native Dolby Vision output.

For a full checkout the optional `PLZ_COMPARE_LINUX` test in `ps5/tests/dv_output.cpp` also links `linux/runner/mpv/standard_dv_carrier.cc` and compares every packed word against the Linux implementation.

### HDMI packet inspection

**Connected HDMI display** reads the live sink through the optional VideoOut raw EDID export whenever Playback diagnostics opens or refreshes. Save measurements includes `dvEdidLiveRead` (0 unavailable, 1 read failed, 2 reply received) and `dvEdidLive` (same sink codes as the saved capture). The parser requires a complete base block, the advertised extensions and valid checksums. It accepts the exact `09 FF FF FF FF FF FF 00` base-header quirk documented by the raw VideoOut probe only after validating original checksums, then normalizes it for parsing; saved EDID captures retain strict standard-header validation. A connected sink can advertise Standard Dolby Vision even when VideoOut has no compatible output path.

The call and reply layout are based on the [PS5 React read-only probe by half144 and contributors](https://github.com/0xSojalSec/overdrive-Ps5/blob/main/ps5-react/docs/HARDWARE.md#hdmi-audio-passthrough--2026-10-11). That probe was run from a payload on firmware 13.60. The call from the Pleazyng app still needs qualification on a console. The [PS5 Payload SDK VideoOut stubs](https://github.com/ps5-payload-dev/sdk/blob/master/sce_stubs/libSceVideoOut.c) document the export name but do not provide an application API for sending the Dolby vendor InfoFrame.

An optional binary EDID capture named `hdmi-edid.bin` in the app data folder adds a saved-display row to Playback diagnostics. This is offline analysis. It does not choose a live video mode. The parser validates the base block, each extension checksum, CTA block boundaries, unambiguous Dolby capabilities, RGB quantization selection and explicitly listed timings. An eligible standard tunnel needs a matching full-size raster. With a packed frame, Save measurements includes candidate AVI and Dolby vendor InfoFrames in `dvInfoFrames` for the compatible timings. The export omits the EDID, display serial and picture. The `dvEdidCapture` codes are 0 missing, 1 invalid, 2 no Dolby block, 3 legacy, 4 low-latency only, 5 no selectable RGB range and 6 Standard.

With a connected Standard DV display, the carrier test also rehearses one supported timing in the embedded presentation queue. The queue pairs the reconstructed picture and its metadata at the requested timestamp. It holds up to three decoded pictures and a pending flip. A new timing, changed display EDID, seek or unplug revokes pending work. A replacement display with the same timing also starts a new queue when its EDID differs. Identical EDIDs require a link reset notification. The queue compares normalized EDIDs in memory and omits them from measurement exports. The diagnostic releases its flip as undisplayed. The numerical `dvProbeVic` records the candidate timing, or zero for a carrier-only test. It does not identify the current HDMI mode.

Check `dvTiledVerified` for a full pixel comparison in isolated memory using the player's VideoOut tile map. Check `dvCompatibilityFlip` for a matching picture token, timestamp and completed VideoOut flip on the normal playback path. Neither measurement establishes Dolby HDMI signalling. Seek during a probe and confirm that a late flip cannot acknowledge a replacement picture at the same timestamp.

Compare `videoOutSubmitted` with `videoOutRetired` after the last flip settles. A pending marker holds the old front buffer until VideoOut confirms completion. `videoOutTimeouts` counts overdue flips once each and `videoOutLate` counts their eventual completions. Check `videoOutRejected` for refused GPU or flip submissions and `videoOutFenceTimeouts` for GPU work that missed its deadline before submission.

`dvLiveInfoFrames` contains candidates from a live EDID read, separate from the saved capture in `dvInfoFrames`. Both arrays include `vendorIsland` and `aviIsland`. Each contains 32 nine-bit words before sync insertion and TERC4 encoding. Bit zero is the header lane. Bits 1–4 and 5–8 carry the first and second bits of each of four subpackets. The encoder adds BCH parity to the header and each subpacket. The host test independently divides all five transmitted blocks by the generator polynomial. See [HDMI packet assembly](https://github.com/hdl-util/hdmi/blob/master/src/packet_assembler.sv).

The packets describe RGB 4:4:4 full-range 8-bit transport of the packed 12-bit picture. A physical output backend must verify live sink and timing, submit both InfoFrames and the byte-exact raster together with no static HDR packet, overlays, colour transforms or dithering, and acknowledge the corresponding flip. Invalidate pending state on unplug, seek or mode change. Keep the owned scanout snapshot until the backend has finished reading its raster. Concurrent acknowledgements can consume a ticket only once. Reset and completion serialize changes to the metadata state. A revoked ticket cannot advance metadata, even when a retry or seek reuses its PTS. A saved EDID, packets, or accepted software submission cannot confirm the HDMI signal.

### ANVIL GPU graph and shader artifacts

The compute shader in `ps5/shaders/anvil.comp` runs both complete packed
graphs. It supports the padded 3 × 3 convolutions, stride-two downsampling,
2 × 2 transpose convolutions, residual adds, ReLU and the final 1 × 1
projection. The shared GPU planner assigns aligned
ranges in one feature arena and retains each tensor through its last
convolution or skip consumer. The harness reuploads the fixture before each
timed run because a later layer can reuse the input range. At 3840 × 2160,
the arena uses 1,518.75 MiB for either model, matching the peak simultaneously
live tensor size at 256-byte alignment. This excludes weights, driver
overhead and playback buffers. The shader tiles input and weights in
workgroup memory and uses float32 accumulation. Stride-one convolutions
reuse one input span for all three horizontal taps. Transpose convolutions
load each group of four input channels together and reuse weights across
two adjacent source pixels. All intermediate values and accumulations
remain float32.

Run `bash ps5/tests/anvil_gpu.sh` on a Linux host with a hardware OpenGL 4.3
EGL render node and the EGL, GL and FFmpeg libavutil development headers. Set
`PLZ_ANVIL_RENDER_NODE` to select an exact DRM render node. The test verifies
both pinned graphs against the same ONNX reference as the CPU test at
102 × 94, 1080p and 4K. It times the GPU graph after uploading the model and
input. A separate 102 × 94 playback test runs the motion estimator, packs
the two aligned RGB images into eight floats per padded pixel, executes the
graph and converts the four-float residual back to YUV. Each 8-bit and 10-bit
sample must match CPU playback within one code value for both models.
Graph timing excludes alignment, upload, readback and the final YUV correction. Set `PLZ_ANVIL_PROFILE=1`
to print per-layer GPU timestamps when diagnosing a slow graph. Use the
default run for whole-graph timing comparisons.

The normal PS5 build compiles the gfx1013 shader and validates both models
before packaging. The app and source archive carry the same `anvil.sb`,
`anvil.reflection` and `anvil.sha256` under `assets/pleazyng`. From that
directory, run `sha256sum -c anvil.sha256` to check the code, reflection
and both weight files together. The release verifier compares both copies.

To reproduce the shader checks separately on Linux x86-64, run

```bash
bash ps5/build_anvil_psbc.sh /path/to/build
bash ps5/compile_anvil_agc.sh /path/to/build/openagc-psbc/psbc /path/to/artifacts
bash ps5/tests/anvil_agc.sh /path/to/build/OpenAGC /path/to/artifacts
```

The first command builds the pinned OpenAGC compiler and applies the
included Linux host corrections. It needs Git, GNU Make, C/C++ compilers,
Python 3, Mako and PyYAML. The second command needs glslang and SPIRV-Tools
and writes SPIR-V, the gfx1013 binary, compiler reflection and checksums.
The GPU workgroup is 16 × 4 × 1 with four storage buffers and a 48-byte
parameter block. The pinned compiler CLI uses address window 2. A native
consumer must validate the reflection and its address window against the
active device before dispatch. This artifact is a qualification input.
The third command uses CMake and Clang to build the generic OpenAGC runtime.
It loads the binary and reflection, uploads both models separately and records
all 36 S and 46 M dispatches at 112 × 96 and 3840 × 2160. Five consecutive
frames reuse the same weights, arena, command buffer and fence. It checks the
descriptor ranges, buffer ownership transitions, queue submission, fence
and output readback API. The second frame deliberately has no remaining time.
It must retain its buffers until the fence completes, skip readback and leave
the next frame free to use the same resources. The final pair exercises
the playback callback with an expired deadline after submission and a
subsequent successful frame. The pipeline must reject truncated reflection
data and a mismatched address window before creating a shader.
Generic OpenAGC does not execute shaders. Use the
desktop reference test for pixel accuracy. Console dispatch still requires
a compatible device and queue in the embedded player. PS5 playback continues
to use its deadline-aware CPU path.

The compiler and reflection API come from
[OpenAGC PSBC](https://github.com/OpenAGC/openagc-psbc/tree/7a6974f8d143e6cec561cbc418527604336082d2).
The expected runtime ABI comes from
[OpenAGC](https://github.com/OpenAGC/OpenAGC/tree/3c7e8072f0d7684e930454794fd5c02056946d73).
