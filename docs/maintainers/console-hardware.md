# Pleazyng hardware checks

Use **hardware-test-kit** from [Console release contracts](https://github.com/snapetech-org/pleazyng/actions/workflows/console-packaging.yml).
This archive contains generated patterns, a Python 3.11+ fixture server, device forms and a local media inspector. Install the client separately. Record each package's actual build ID. The kit revision in manifest.json identifies the tests only.

## Install

- **Switch 2** — In the [Switch build](https://github.com/snapetech-org/pleazyng/actions/workflows/build-switch2.yml) unpack switch2-native. On a system already prepared for compatible homebrew, place pleazyng-switch2.nro at `sdmc:/switch/pleazyng/pleazyng-switch2.nro`. Copy media to an SD folder. Test handheld and docked separately.
- **Xbox Series S and Series X** — Unpack xbox-native from the [Xbox build](https://github.com/snapetech-org/pleazyng/actions/workflows/build-xbox.yml). Use Device Portal in Developer Mode with pleazyng-xbox-x64.msixbundle and its matching dependencies from pleazyng-xbox-dependencies.zip. Record deployment errors and the package version. Use separate reports on the two models.
- **Browser** — Extract browser-player from Console release contracts. Serve the inner ZIP contents as a static site on HTTPS or localhost. Open the directory URL ending in a slash and allow its origin on the test server. Save and download /pulse.mp3, take the browser offline, reload and play the copy. Delete the copy after testing. Play sync.mp4 with sync.srt and adjust subtitle delay. Open text.txt and pages.cbz in **Read on this device** and check position after reopening each file.
- **Roku** — Use the channel ZIP inside roku-channel from Console release contracts with the development installer. Record Roku OS version and play via a supported source.
- **PS5 and PS5 Pro** — Use the native image from the [PS5 build](https://github.com/snapetech-org/pleazyng/actions/workflows/build-ps5.yml). Check saved games in two local profiles. The Downloads folder is shared on the device.
- **Other editions** — Use the platform's actual test build. Record store or direct distribution and connected accessories. Use a local file, test library or network source supported by that edition. A report template does not establish that an installer or a particular feature exists.

## Check conversion cleanup

Use a controlled server and a disposable test account. Copy the matching
`encoders/<platform>.json` form from this kit. Enter whole numbers only.
Keep URLs, credentials, job IDs and account details out of the report.
Use separate trials for each release count. Count requests received by the
server, including repeats.

| Field | Measurement |
| --- | --- |
| directReleases | Encoder releases during a direct play and stop |
| failedReleases | Releases for a conversion rejected before its first frame |
| wrongTargetReleases | Requests targeting a different job or missing the session across all trials |
| normalReleases | Releases after stopping a working conversion |
| reopenReleases | PS5 releases during an internal audio track reopen, before final stop |
| audioReleases | Switch 2 releases for a replaced audio conversion while video continues |
| jobsBefore, jobsAfter | Active jobs in the isolation trial immediately before and after allowing the delayed release |
| otherBeforeMs, otherAfterMs | Position of the independent stream before release and again after playback has had time to advance |
| replacementBeforeMs, replacementAfterMs | Position of the replacement stream at the same two observations |

For the isolation trial start an independent conversion and another one you
will stop. Hold that stop at a test proxy until its replacement is playing.
Confirm three jobs before releasing the held request. Two should remain and
both should advance without seeking. A server that retires jobs on its own
before the trial can be measured needs a different fixture. Mark it blocked.

For forms without `normalReleases`, test a rejected Dolby Vision compatibility
probe instead. Use a server that rejects the playback stop report. Hold the
encoder release while a second stream plays. Count two jobs before release
and one after. Check an accepted probe separately. Fill only the fields in
the supplied form.

Run `python3 hardware.py encoders ps5 observations.json` with the matching
platform key. Exit 2 flags a measurement for review. An incomplete or changed
form fails validation. Keep the review with the device report and record the
server version, distribution and build there. The command checks entered
measurements and cannot certify playback or HDMI output.

## Serve the fixtures

Unpack the entire kit. From its directory run `python3 hardware.py serve --bind 192.168.1.20` using the test computer's LAN address. Omit the bind option for loopback only. Use an isolated test LAN. The server uses HTTP on port 8068, verifies media hashes before starting and only serves listed fixtures. No files are uploaded. Stop with Ctrl+C. Use a library server or copy the files locally when a client requires TLS or cannot accept direct URLs.

| Input | What to check |
| --- | --- |
| http://192.168.1.20:8068/sync.mp4 | 12 s of 720p24 AVC. Each second starts with a white flash and short pulse. Check pause, resume and seek. For latency measurements record both signals at the sink. |
| tracks.mkv and sync.srt | First audio track pulses, second is silent. Embedded text appears at 1 and 6 seconds. Test the external subtitle with sync.mp4 separately. |
| motion-h264.mp4 and motion-hevc.mp4 | 4 s of moving 4K24 SDR BT.709 video. Try each decoder separately with smoothing on and off. |
| pq.mp4 | 8 s of 4K24 HEVC Main10. Neutral PQ stripes from left to right at 0, 1, 10, 100, 203, 400, 1000 and 0 nits. Check ordering, black floor, clipping and display mode. SDR tone mapping changes the levels. |
| channels.m3u, channel.ts and sample.m3u8 | Four URL variants of one finite TS source and HLS VOD. Check parsing, focus, audio and clean end of stream. Use an actual sustained broadcast for recording, drift and DVR. |
| feed.xml and pulse.m4a | Relative enclosure URL and standalone audio. Test interruptions and resume. |
| pages.cbz and text.txt | Red, green and blue pages, then long UTF-8 text. Test paging and saved position. |

The URL examples share one base address. The short patterns exercise routing. They cannot measure sustained throughput, identify an enhancement layer or verify Dolby Vision output.

## HTTPS playlists, podcasts and live TV

Use a hostname and a certificate the device trusts. For example, with your own
lab name and PEM files outside the kit, run the following from the kit folder.

```sh
python3 hardware.py serve --bind 192.168.1.20 --port 8068 \
  --origin https://lab.example:8068 --cert /path/chain.pem --key /path/key.pem
```

An existing HTTPS reverse proxy can serve the same endpoints. Use its public
HTTPS origin and omit the certificate and key flags on the loopback server.
The host in generated links comes only from the supplied origin. The kit serves
synthetic media, never device reports. Keep the server on the test network.

Use these HTTPS fixtures for foreground recording on Switch 2, both Xbox models,
PS5, Roku, Vega, HarmonyOS and the browser. Save the playlist as a public video
source. The fixture clock begins with the first GET. Wait 15 seconds from that
request before repeating a case, or use a separate slot per device, such as
`/window-1.m3u8` through `/window-8.m3u8`. Each playlist accepts the same suffixes.

| Playlist | Expected result |
| --- | --- |
| `/window.m3u8` | The three-segment window advances once every two seconds. The saved clip plays all six segments exactly once for 12 seconds. |
| `/gap.m3u8` | The next update skips a sequence number. The player rejects the recording and removes the temporary copy. |
| `/stall.m3u8` | The server pauses six seconds during the third segment. Stop and save during the pause. Only the first four seconds should play. Repeat with discard and verify no copy. |

- On Vega and browser give a book a local name before opening it. Open an RSS feed, filter by title and download an episode using **Download this track**. Stop it halfway through. Disconnect, restart, verify both copies and their positions, then remove them. With multiple short episodes use **Play from here** and check the next item starts only after completion.
- On each console, Roku, Vega, HarmonyOS and the browser, open the public HTTPS feed at `/atom.xml`. Verify one entry named **Atom pulse** plays the MP3. The alternate link points to video and must be ignored.
- On Switch 2 open **Settings → Library → Audio and podcasts**. Press X to load `/feed.xml` over HTTPS, then A to download the relative M4A enclosure. Stop with B halfway through and check the saved position after disconnecting and reopening. Repeat with `/podcast.xml` for MP3. Try a longer episode to test seeking and cancelling a download. Check that cancellation leaves no partial file.
- On Roku choose **Read an HTTPS text file** and open `/text.txt` over HTTPS. Turn pages with Left and Right, scroll with Up and Down, then press Back. Reopen after a restart and check the page number. Only the last eight positions are saved. Try a file larger than 2 MiB and check that you can still navigate the menu.
- On Roku select **Add subtitles to next public video**. Enter the HTTPS address of `/sync.srt`, open the public HTTPS `/sync.mp4` and use the star key to select the external track. Check cues at 1 and 6 seconds. Reopen the video without adding the track and check that it is gone.
- On Roku use **Saved media and playlists**, on Vega use **Saved media, playlists and podcasts** and on HarmonyOS use **Podcasts and saved media**. Save the origin followed by `/public.m3u` and `/podcast.xml`. Test search, favorites, cold start, playback and removal without signing in to a media server. Confirm a link with a query string cannot be saved.
- On HarmonyOS save the HTTPS origin followed by `/live.ts` as **Video** under **Podcasts and saved media**. Select **Record**, wait 10 seconds, then **Stop and save**. Close the app and play the offline copy in airplane mode. Reconnect, repeat with **Discard recording**, then leave the page during a third capture. Confirm that only the first copy exists and that deleting it releases the space. Repeat with `/sample.m3u8`. Set a one-minute delay and leave the page. Verify zero requests, return and schedule again. Verify six segments play once, for 12 seconds in total.
- On Roku save the HTTPS URLs for `/pulse.mp3` and `/sync.mp4` in **Saved media and playlists**. Choose **Download to Roku cache** on each. Remove the sources, disconnect networking and open **Offline copies**. Verify audio, video, seeking and deletion. Cancel a third transfer with Back. Try a file over 8 MiB. Check that missing copies disappear after eviction or a reboot. Cache retention across a reboot is optional.
- On Roku save the HTTPS URL for `/sample.m3u8` and choose **Record HLS clip**. Verify cached TS playback without a network. Repeat with a live media playlist using same-origin, unencrypted TS segments with known sizes. Wait for two segments, then choose **Stop and save**. Check that Back discards a second clip. A master playlist, sequence gap or key tag should leave no copy. Choose **Set HLS recording timer**. Enter 1 for both start and length. Cancel with Back and verify no stream opens. Retry without cancelling and check the start time. Clips share the offline limits and have no time shifting.
- On Roku OS 16 or later select **Watch Together** on Home. Host in the nearest region, enter a display name and agree on a shared title. Open the HTTPS URL for `/sync.mp4`. The video pauses while the room opens. On a second client join the displayed code using exactly the same title and file. Press Play on the host. Check pause, resume, seek, buffering, a scheduled start and Back to leave. Pause to display the code again. Try a wrong title, a copy more than 1.5 seconds longer, connection loss, manual rejoin and an unsupported rate. Check the room leaves on source replacement. Confirm an older Roku can still play the video locally. For host checks run `npm ci --prefix tools/roku-tests --ignore-scripts` and `bash tools/roku-tests/check.sh`.
- In the browser and Vega apps, save the origin followed by `/live.ts` as **Audio or video**. Select **Record selected stream** and **Stop and save** after 10 seconds. Check offline MP4 playback and repeat with **Discard recording**. Set **Start in minutes** to 1, choose the saved HTTPS URL for `/sample.m3u8` and cancel the timer. Check for zero requests. Repeat without cancelling and verify 12 seconds of offline AVC/AAC playback. Try **Watch Together** with the same shared title on two copies of sync.mp4. Check host controls and a mismatched title. For a local relay test run `python3 browser/test_rooms.py SITE_DIR KIT_DIR` with Python Playwright, Chromium and FFmpeg installed.
- On each console delay a recording of `/live.ts` by one minute. Cancel before the countdown ends and verify no request or file. Repeat without cancelling, verify the first request occurs at the scheduled time, then save a sample. Test an expired timer by suspending past its end. A new recording must not start on resume.
- On Switch 2, Xbox and PS5 record the HTTPS URL ending in `/sample.m3u8`. Verify all six segments play once, for 12 seconds in total. Repeat with a live media playlist and overlapping updates. Stop and save, then repeat and discard. Switch 2 uses X to save and Y to discard. A gap, truncated packet, invalid certificate or encrypted playlist must leave no new recording.
- On Switch 2, Xbox and PS5 test a playlist whose last segment would cross the selected duration. Only the preceding whole segments should be present.
- On PS5 open **Live TV → Record a live stream** and select a duration. Enter the origin followed by `/live.ts`. Stop after 25 seconds and replay the recording from Downloads. Repeat with Discard and with a dropped connection. Check that a failed recording leaves no new file. Use server DVR for a paired private connection.
- The live fixture uses FFmpeg to repeat the sync pattern in real time. It allows two concurrent capture clients. The short `/channel.ts` file remains available for fixed-length tests.

## Server recordings

On Roku, HarmonyOS, Vega and the standalone browser player, connect to a test Jellyfin or Emby server with guide data, a tuner and permission to record. Open **TV guide**. Review an airing and go back. Verify on the server that no timer was created. Select another airing, confirm it, then check **Scheduled recordings**. Close the app and verify that the server records it. Test cancellation on a separate future timer. Confirm the other timers survive and that a disconnected session cannot complete an outstanding confirmation. The local fixture server does not provide a tuner.

## Focused checks

1. On Xbox open **Playback capabilities**. Record memory budget and query results. With playback stopped, request each advertised test mode. Check the receiver during the eight-second window and after automatic reset. Repeat with Back. Record an unavailable mode separately from a refused request. A successful mode request does not demonstrate playback.
2. On Switch 2 hold ZL and press Y in a seekable video. Host with A, X or Y, or join with R. Enter the same shared title as the other viewer. Repeat the shortcut to leave. On Xbox choose **Watch Together** from a movie or episode. Use a nonprivate test title, since the relay can see it. Test a duration mismatch greater than 1.5 s and loss of connectivity.
3. Use your own known Profile 5, 7 MEL, 7 FEL, 8.1 and 8.4 media. Run `python3 dv_lab.py --media /path/to/file.mkv` where ffprobe is installed. Confirm layer type independently. Use direct playback and log server transcoding separately. Compare automatic processing to the compatible base at the same timestamps. Profile 5 has no independent base. Reject green or purple frames.
4. On Switch 2, disable Native HDR output, enable HDR to SDR, play `pq.mp4` and run `python3 hardware.py counters last-playback.json --expect hevcSoftware baseTenBit toneMapped`. Repeat with Native HDR output on and use `--expect hevcSoftware baseTenBit nativeHdr`. Repeat with HDR to SDR off to verify Main10 precision. For the 8-bit hardware decoder trial, play `motion-hevc.mp4` separately and check `--expect hevcHardware`. The NV12 trial does not accept Main10. The player counts displayed HEVC frames by decoder. With `displayQueried=1`, `hdrFormats` contains the low two VI2 output capability bits at export. A failed query leaves both fields zero. Verify active HDMI output on the display independently. Check gradients and black and white steps. For the Switch 2 enhanced path run `python3 hardware.py counters last-playback.json --expect fel tenBit`. Check every displayed picture including playback after several seeks. Partial tenBit coverage indicates at least one picture used the narrower route.
5. On Xbox Series S and X, separately test a receiver without HDR and an advertised PQ mode that refuses the request. Use `python3 hardware.py counters last-playback.json --expect fel toneMapped` on a direct nested Profile 7 clip. Look for SDR black and white levels, correct skin tones and stable audio. Repeat with Profile 5 and 8.1 using `--expect rpuOnly toneMapped`. Verify the same resolution and a return to HDR on a compatible display.
6. On Switch 2 press Down during playback and record the selected path. On Xbox return from playback and record source frames, FEL, RPU-only, GPU, neural midpoints, over-budget frames and peak time. Seek repeatedly and inspect motion and color. A single counter does not prove correct reconstruction. For HDMI qualification capture actual signaling during content and correlate it with source, output mode and visible frames.
7. Repeat with representative high-bitrate content for at least 30 minutes, including 4K multiview where available. Log refresh rate, dropped frames, A/V drift, memory and thermal behavior. Exercise controller disconnect, sleep, wake, source loss and recovery. With game streaming test the gateway and record the actual input and output resolutions.

## Check frame counters and captures

- **Switch 2** writes `last-playback.json` in the Pleazyng config folder after stopping video. Copy it before opening another title or switching tracks. Shown, dropped and midpoint counts describe the presenter. Elapsed time includes pauses.
- **Xbox** — After an embedded session open **Playback capabilities → Save last embedded playback report**. Retrieve `LocalState/last-playback.json` from the app data in Device Portal. Save results separately on each console. The report covers the last embedded attempt. A retry can replace it. System playback has no embedded counters. The device decoder and compute shader have separate counters. Source-frame timing measures processing, including possible input waits, before display.
- Run `python3 hardware.py counters last-playback.json --expect fel` for a known full enhancement clip. Add `gpu d3d11va` after `fel` to require both acceleration paths on Xbox. For another trial use `--expect rpuOnly` or `--expect midpoints`. Exit 2 highlights missing or partial processing, errors, buffering, conversion or missed budgets. Review the clip and timestamps before classifying an alert.
- For a real Dolby Vision output trial export a dedicated HDMI vendor InfoFrame CSV with columns `seconds,infoframe_hex` from an independent analyzer. Start at playback time zero, include packet headers and checksums and sample at least twice per second. Run `python3 hardware.py hdmi capture.csv --seconds 1800` using the measured interval. Missing packets, invalid checksums and gaps fail the check. A matching vendor packet does not verify the pixel data or enhancement processing.

### PS5 playback diagnostics

Save **Playback diagnostics** after each separate trial. Keep each export with the source and package version. For the grid use four different UHD files at the same frame rate for at least 30 minutes. For FEL and ANVIL use one title per session. Run the matching command on the test computer with the saved file name.

```sh
python3 hardware.py ps5 pleazyng-playback.json --expect grid --fps 24
python3 hardware.py ps5 pleazyng-playback.json --expect fel
python3 hardware.py ps5 pleazyng-playback.json --expect neural
python3 hardware.py ps5 pleazyng-playback.json --expect neural-fast
```

The PS5 grid check requires at least 30 minutes of overlap across all four
pane upload intervals. Each interval begins at the second upload to exclude
texture allocation. The export gives their intersection in `gridOverlapMs`.
Each pane must have `uhdSubmitted` equal to its submitted and decoded counts.
Estimated, repeated, reversed or widely separated source timestamps flag
`sourceBreaks`. Recheck older captures on a build that exports these counters.

For FEL and ANVIL, use a continuous 31-minute UHD clip and specify its source rate with `--fps` (default 24). The checker requires 30 minutes of foreground decode time and matching source timestamps. Seek and flush start a new interval. A source gap over 250 ms, a resolution change or a cadence mismatch fails the check. FEL requires reconstruction on every original picture. Neural requires full-size ANVIL corrections on at least 95% of adjacent pictures with no reported deadline misses. Use `neural-fast` for a separate trial of the reduced-resolution ANVIL-S or ANVIL-M Fast modes. The same timing and coverage requirements apply. Only `neural` qualifies full-size inference. Application-wide totals include earlier titles and previews. Only foreground pictures count toward the sustained trial. Verify visible cadence, audio sync and HDMI output separately.

## Direct game streaming and sustained playback

Disconnect the gateway for the first pass. In **Game streaming** use the
PC IPv4 address and approve the displayed PIN in Sunshine or Steam Remote
Play. Cancel once, reconnect and exercise video, stereo, both sticks,
triggers and disconnect. On Switch 2 press A for Moonlight or X for Steam.
Restart the app and pair again. Test the gateway separately.

For each direct service try H.264, HEVC and a host restricted to H.264.
On Switch 2 use L for codec, R for controller count and X for resolution.
On Xbox also test AV1 if listed, select 4K60 and compare with 4K30. Record
host codec, resolution, rate and latency independently. Request four seats
and check each stick and trigger, unplug controller two and verify three
and four stay assigned. Reconnect two. On Xbox test both rumble pairs,
stop effects by closing the session and repeat after leaving the foreground.
For each Xbox speaker layout run a channel-identification signal and
verify stereo-only sources keep the extra channels silent. See the
[port guide](https://github.com/snapetech-org/pleazyng/blob/main/docs/maintainers/console-ports.md)
for the controller shortcuts.

On Roku open **Saved games**. On Vega and browser expand **Play a game**.
Save two gateway invitations under the same name on different services.
Check search, favorites, relaunch and removal. After restarting the app or
reloading the tab, confirm that each game needs a new invitation. Check
the saved records for names, service and favorites only.

On Xbox and PS5 open **Saved games**. On Switch 2 press L on the game screen.
Import a Sunshine list, add a Steam ID and title, favorite one item and
restart the app. Verify the saved title after pairing, then check Recent
after the first frame. Rename a Sunshine app without changing its ID and
confirm Pleazyng asks you to choose a current app. Remove the old shortcut
and reimport. A local removal must leave the PC app untouched.

For a repeatable synthetic test run `python3 hardware.py serve --long hevc --bind 192.168.1.20`.
Use the lab host address and open `/soak.mp4`. Replace `hevc` with `h264`
to compare decoder paths. FFmpeg and ffprobe must be on PATH with about
2 GB of temporary space. This remuxes 44,640 moving test frames into a
single 31-minute silent timeline. It exercises SDR cadence only. Use
independent titles for multiview and real layered media for FEL.

For Switch 2 single-player HEVC, turn off neural motion and play the UHD
source directly without seeking. Use `--long hevc` and `/soak.mp4` for the
8-bit hardware trial. For Main10, use `--grid pq` and open only
`/grid-1.mp4` with native HDR enabled. Save both reports after each run in
separate directories. Run the corresponding check in each directory.

```sh
python3 hardware.py single last-playback.json last-soak.json --expect hevc --fps 24 --require hevcHardware
python3 hardware.py single last-playback.json last-soak.json --expect hevc --fps 24 --require hevcSoftware baseTenBit nativeHdr
```

The hardware trial accepts NV12 SDR. The Main10 test checks software decode
and the HDR compositor. Verify HDMI output separately.

For a repeatable multiview run, use the same server command with
`--grid h264`, `--grid hevc` or `--grid pq` in place of `--long hevc`.
The PQ option needs FFmpeg with zscale and a 10-bit libx265 encoder.
It converts the moving pattern to BT.2020 PQ before encoding. Allow about
5 GB of temporary space. Open `/grid-1.mp4` through `/grid-4.mp4` as
separate sources. Each 31-minute 4K24 stream has a different banner,
one to four white bars and a 220, 440, 660 or 880 Hz pulse during the
white flash. Count from the first pane. Move audio focus, check that
only the matching pulse is audible and verify that the other pictures
keep moving. On Switch 2 use ZL + A. On Xbox move the D-pad. Leave
all panes visible and stop the grid together before the clips end.

Save the pane and timing reports from the same playback session, before
opening another title. Switch 2 writes `last-grid.json` on exit from
playback with secondary panes active. On Xbox use **Playback capabilities**
and save both the multiview report and the timed report. Run the combined
check on the lab host.

```sh
python3 hardware.py grid last-grid.json last-soak.json --fps 24
```

For Switch 2 with four PQ feeds, verify the software HEVC path and HDR
presentation together. The grid report counts decoder and color routes per
pane. For `nativeHdr`, the checker also requires a successful four-pane
HDR swap count within two pictures of the expected minimum and a maximum
gap of 250 ms during the common timing window. Swaps before all four
panes start do not count. Older reports can still establish cadence
but lack simultaneous HDR measurements.

```sh
python3 hardware.py grid last-grid.json last-soak.json --fps 24 --require hevcSoftware baseTenBit nativeHdr
```

For the hardware decoder trial use `--grid hevc` and require only
`hevcHardware` on the four SDR feeds. Even one software picture on any pane fails that check. Native
HDR counters cover the compositor. Verify the HDMI signal independently.
To measure concurrent CPU decode on a development host, run
`python3 -m scripts.qa.console_replay . --test grid --codec pq --seconds 60`
from the checkout. This generates its own clips and reports host timing only.

This checks for four UHD sources, decoder or presenter evidence, an
uninterrupted 30-minute run and source counts at the specified cadence.
Start all panes within one minute. The shortest count must match the
shared interval within two sampling windows. Earlier panes get up to one
additional minute for setup. A break anywhere in this run requires review.
An Xbox software retry also requires review, even if it completed before
the first timing sample.
To check a particular decoder, add `--require d3d11va` on Xbox. For four
known FEL files, add `--require fel` or `--require fel gpu d3d11va` on Xbox
to require every named path on every source frame in every pane. The
synthetic streams have no FEL. Exit 2 flags issues for review. A system-only clock,
conversion or a missing pane cannot satisfy the combined check. The checker requires matching playback session identifiers.
The counts cannot verify audio, screen scanout or the HDMI signal.

Run separate sessions with at least 31 minutes of representative material.
Keep all four panes visible during the grid test. Use a known nested
Profile 7 FEL title, then a moving 3840 × 2160 SDR BT.709 clip with
smoothing on, then four independent UHD sources. Switch 2 saves
`last-soak.json` alongside `last-playback.json`. On Xbox choose **Playback
capabilities → Save last timed playback report** and collect
`LocalState/last-soak.json`. Save both files after each trial.

For a single-player test, take both reports from the same uninterrupted
session on one device. Keep each pair in its own folder. Combined checks require matching session identifiers. These catch accidental
mix-ups on one device. Keep reports from different devices separate.
Combined single and grid checks require current timing reports. Each entry
in `sampledPictures` counts original pictures between timing samples for one
pane. The total must match the measured duration within two pictures at
the requested rate. A gap over 250 ms or a clock reversal increments
`pictureStalls` even if the decoder catches up before the next sample.
Switch 2 starts grid timing separately from initial single-player setup.
Removing and re-adding a pane cannot clear a recorded interruption.
Use standalone checks for older reports without these fields or an identifier.

Use the measured source rate, such as 23.976 or 24. Choose the matching command.

~~~sh
python3 hardware.py single last-playback.json last-soak.json --expect fel --fps 23.976 --require tenBit
python3 hardware.py single last-playback.json last-soak.json --expect fel --fps 23.976 --require gpu d3d11va toneMapped
python3 hardware.py single last-playback.json last-soak.json --expect neural --fps 24
~~~

The first command checks the Switch 2 enhanced path. The second checks
Xbox hardware decode, GPU composition and SDR conversion. Remove toneMapped
for a PQ trial. The third checks interpolation on either platform. For Xbox
interpolation of an SDR-converted FEL source add `--require fel toneMapped`.
The combined check flags interruptions, other measured routes, incompatible
frame counts, incomplete processing and missed budgets. It allows up to
two 6.5-second sampling intervals outside the measured span. Interpolation
requires midpoints on at least 95% of adjacent pictures, so use a continuous
motion test without cuts. The separate timing command below can review
the longest matching span even when the rest of the session had problems.

```sh
python3 hardware.py soak last-soak.json --expect fel
python3 hardware.py soak last-soak.json --expect neural
python3 hardware.py soak last-soak.json --expect grid
python3 hardware.py soak last-soak.json --expect grid-clock
python3 hardware.py soak last-soak.json --expect dv-clock
```

Use `grid` for four advancing presenter counts on Switch 2 or four Xbox
embedded decoders with advancing source counts and timelines. Use
`grid-clock` on Xbox when any pane uses the system decoder. Server
conversion disqualifies either grid measurement. Save `last-grid.json`
from Playback capabilities to inspect each Xbox pane's final route and
any embedded counters collected before fallback. Induce a single stream
failure, check the other three panes continue and verify that closing and
reopening the grid resets the counters. Xbox
`dv-clock` measures playback time after an accepted mode request.
Neither clock establishes displayed frame rate or actual HDMI signaling.
Correlate with independent receiver capture and the frame counters above.

The timing check requires one continuous 30-minute interval at 3840 × 2160.
Each 5–6.5 second sample checks position against monotonic time, allowing
250 ms between samples and 500 ms plus 0.5% drift over a run. Measured
frame paths require 19–61 source pictures per second, FEL on every source
picture or neural midpoints on at least 95% of pictures as applicable.
Reported misses, stalls, invalid timing or path changes break the interval.
Combined checks also compare the slowest and fastest measured rates across
all panes against the declared source rate. They allow 0.4 fps for sampling
jitter, equivalent to two pictures in five seconds.
Review breaks even if a later interval passes. A pass only covers that
interval. Verify cadence, heat, colors and audio sync separately.

## Reproduce a host baseline

From a matching source checkout on Linux or macOS, use Python 3.11+, a
C++17 compiler, FFmpeg with libx264 and libx265, and ffprobe. Pass the
unpacked kit directory. This optional CPU test can saturate the host.

```sh
python3 -m scripts.qa.console_replay /path/to/hardware-test-kit --seconds 60
```

Choose `--test motion` or `--test grid` to run one workload or
`--codec h264` or `--codec hevc` for one format. Use a multiple of four
seconds up to 1860. Allow about 5 GB of temporary storage at that maximum.
The motion test sends UHD24 NV12 over an unpaced pipe to the shared
console motion pool. Each adjacent pair has a 41.67 ms budget. Review
interpolation time separately from the combined read and interpolation
time, which includes waiting on FFmpeg and the pipe. The grid test runs
four independent FFmpeg decoders with audio and discards the output.
The report excludes fixture generation from both measurements.

Exit 2 means at least one pair lacked an applied midpoint or missed the
combined budget, a pane dropped or duplicated pictures, or the grid took
longer than the source duration. Decode errors and incorrect frame counts
fail the test. Host results exclude the device renderer, scanout, hardware
decoding, FEL and the PS5 ANVIL model. Keep them separate from device reports.

## Compare editions

Use the prefilled files under `editions/` to test each supported platform
and distribution combination. Each form lists catalog coverage separately
from observed results. A restricted or unavailable feature stays visible in
coverage and is excluded from that edition’s catalog test cases. Common
smoke checks remain. FreeBSD has a separate platform form.

Save completed edition forms in a separate folder and run
`python3 hardware.py matrix results/*.json`. Supply one report per edition
per comparison. The matrix keeps missing editions untested, rejects duplicate
reports and flags failures and blocked checks. An Xbox Series X run cannot
qualify Series S. A recorded result describes only the submitted observations.
Review coverage gaps separately, including features absent from the catalog.

## Record observations

Copy `reports/xboxSeriesS.json`, `reports/xboxSeriesX.json`, `reports/switch2.json` or the appropriate platform file to a separate working file for each device, build and display. Fill every device field. Mark each case **pass**, **failed**, **blocked** or **unsupported** and supply measured evidence or a reason. Keep private server addresses, credentials, pairing codes and personal content out of reports. Record unavailable or converted paths explicitly. A fallback cannot count as success for the feature it replaced.

Run `python3 hardware.py check my-device.json`. Exit 1 means incomplete or invalid input. Exit 2 lists results other than pass, including legitimate platform limitations. Exit 0 means all listed observations were marked pass with evidence text. A human must still review the evidence, particularly HDMI captures and timing traces. No command publishes results or changes the capability catalog.
