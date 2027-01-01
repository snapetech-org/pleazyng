# Pleazyng on PS5 and PS5 Pro

The [PS5 Linux HDMI driver and host emulator](hdmi/README.md) exercise
the internal FLAVA3 and VERDE vendor packet slot. The Sony OS VideoOut
path in PPSA98637 continues to use its compatible output. Keep the two
platforms separate in device reports.

Record the commit, app version, console model, firmware, controller, display and refresh setting for each hardware run. Keep the build identifier PPSA98637. A successful build proves archive integrity. It cannot establish playback speed, HDMI signalling or successful account approval on a console.

## Account and library checks

1. On first run check the Welcome choices and instructions, Right to Privacy policy, Left to return and the last scrollable choice. Connect to Plex by HTTPS address, test both server access modes, cancel during the library check, restart and switch profiles. Confirm a direct server token is never used for Plex account services. Sign out. On a clean profile, open Connectors and select Plex. Scan the QR code and approve on a signed-in phone. Repeat with a fresh code using the four characters at [plex.tv/link](https://plex.tv/link). Test Left, Right and Cross, expiry during a poll, cancellation, replacement and retry after losing the network. Check that neither code appears in history or logs. Confirm that the intended Plex account and its servers load. Relaunch and check the same library.
2. Open Connectors → Test configured sources. Check an authenticated media server and a configured IPTV/catalog source. Confirm sign-in guidance for a signed-out source, success and failure details, retry, and that leaving a pending check ignores its late response.
3. Repeat after sign-out. Cancel with Circle while a request is pending. Request a replacement with Triangle. Approving an old code must leave the new session untouched. Test a disconnected console and retry after restoring the connection.
4. Test Jellyfin Quick Connect and password authentication separately. Test Emby using a password, and passwordless sign-in only on an account configured for that. Check failed credentials, server base paths, restart and sign-out.
5. Link Stremio through its code screen. Load a Nuvio manifest, an M3U source and an Xtream account separately. For each source, verify the catalog and start an item. Verify that a rejected Xtream account is reported.
6. On Home, use Options and open Library layout. Move a library with Left or Right, hide it with Cross and reopen the drawer with Square. Expand hidden libraries and confirm that the item remains reachable. Expand and collapse two different servers, restart, then check the order. Disconnect one server and retry from Reconnect libraries.

With two local profiles, set different Find Next type and familiarity filters, then make skipped and hidden decisions in each. Switch between profiles and relaunch; verify each deck restores only its own filters and history. Reopen Find Next and press Circle; the most recent skipped title must return to rotation and leave skip history. Existing installs migrate legacy discovery state to the profile active on first launch after the update.

7. Search for a movie, show, audio track and downloaded book. On a results page, cycle types with L2 and R2, open sort and filter with Options and switch grid and list with Triangle. Use Touchpad for a new search. Options on Search in the drawer opens session history. Remove an entry with Options and check that history clears on exit.

8. From a movie or episode in Search or Explore, select Download. Test Plex with downloads enabled, Jellyfin and Emby over HTTPS. Try a server that denies downloads and one that ignores range requests. Cancel mid-transfer with Circle. Check that only completed files appear in Downloads. Restart without a network, open a saved title and use Options to remove its local copy. Repeat for a podcast under Libraries → Podcasts → Save episodes.
9. Open Libraries → Photos and home videos. Check a local folder, a USB drive and an authenticated server album. Compare the opened photo with the original. Use Options in the grid for a slideshow, Cross to pause, Options while playing to change the interval and Triangle to zoom. Confirm that Circle during a remote load discards the late response. Check a home video opens in the player.

10. In Live TV, check M3U and Xtream separately. On an HTTPS Jellyfin or Emby server with a tuner, browse On now, Sports, Favorites and the channel schedule. Start a channel, add it to Multiview, then promote it. Check a 4K original and a server-generated HLS variant against the server playback dashboard. The client leaves the output width and bitrate to the server.
11. On a test DVR profile, confirm a single program and a series. Verify the dates and padding on the server, play and resume a recorded title, and cancel only the timers created for this test. Check that backing out before confirmation leaves the server unchanged. Repeat with a profile without recording permission.

12. Enable Automatic downloads from a series, the Options menu inside a library or a subscribed podcast. Choose a count and return to browsing. Check Downloads → Automatic downloads → Refresh status. Run the check twice, switch accounts and cancel during a transfer. Verify that existing originals stay intact and that no copy from the replacement account appears. Scheduled checks run hourly while the app is open. Pausing or removing a rule keeps existing files.
13. From Libraries → Watch Together, create a room and join it from another device using the displayed code. Alternatively use the same HTTPS self-hosted relay on both devices. The host searches for a movie or episode and chooses Share with room. The other participant chooses Find this title, then Use this copy. Check that a same-length remake with a different year and a different episode number each prompt for confirmation. Verify that season zero remains a special and that a missing episode number is left blank. Check the prompt for a different duration, room lock, host transfer, controller pause, a scrub seek, a dropped connection and changing to unrelated playback. Verify actual audio timing on both devices. Test a regular-speed title first. The PS5 currently follows other rates through position corrections.
14. The controller suite includes an isolated TLS relay and a simulated player. The relay checks framing, membership, media descriptors, stale revisions, a dropped connection, host restrictions, local source isolation and leaving. Test live interoperability with a Flutter client separately.

15. Under Music, open a folder and choose Play, Shuffle, Download or More. Download saves each supported original track in order and keeps the current queue active; cancel after at least one completed file and confirm saved files remain. More exposes Queue all and Save as playlist. Press Options on a track to add it to a playlist. Check the same actions for a server album from its Sort and filter menu. Verify original-file downloads from Plex, Jellyfin, Emby and OpenSubsonic, including denied accounts. Plex tracks must resolve to the correct server after its resource list changes. Check queue order, repeat, automatic advance, history and playlists after restart. Disconnect a drive and verify unrelated playback does not advance the queue.

16. Open Watchlist sources on an account with a known Plex Discover list. Search, add, reopen and remove a movie. Repeat with a Trakt device code and a show. Test the client ID supplied at build time and the manual fallback. Verify polling waits for the supplied interval and backs off after HTTP 429. Check a saved show and an unsaved movie with the same numeric ID in search. Cancel pairing, let one code expire and try a revoked session. Verify that the console list and server favorites remain separate after each change. Remember Trakt, restart and renew an expired access token. Leave during renewal and verify that a rotated token survives without replaying a canceled command. Switch profiles and disconnect.

17. Add two occurrences of the same track to a server playlist. Move and remove only the second entry. Check the server order from a second client, moving across positions 96 and 97 on Jellyfin and Emby and 128 and 129 on Plex. Change a neighboring entry from another client before confirming an edit and check that PS5 refuses it. Refresh and move to the beginning. Deny write access, then change the active account before confirming an edit. Neither case should silently change the new account’s list.

18. Download a new episode using the default profile and then a second profile. Play part of one copy without network access, stop, restart and open Downloads → Sync playback. Start a batch with two or more pending positions. Resolve one conflict and verify the next item begins. Skip one item and check it remains pending. Disconnect mid-send, check the pending position, reconnect as the wrong user and then as the original user. Verify the accepted position from a separate client. Keep another position local and check that no request reaches the server. Test the same sequence with an automatic download. Move the server position between approval and the final check. The new position must trigger another review. Choose Keep server position and start the download again to check resume. Interrupt a large original after several complete blocks. Relaunch and resume via Unfinished downloads. Check that the server receives a first-block recheck followed by the saved offset. Replace the file with a same-sized copy under a new ETag and verify rejection. Discard the partial and verify that no completed media is touched.

19. Press L3 during video playback. Check the More drawer, focus order and return to playback. Save a bookmark, restart and recall it. Loop between two points, reset the end and check that playback continues. Switch titles and verify the loop is gone. Check the timer, autoplay, aspect ratio, sync offsets and decoded boost. Repeat in bitstream mode and Watch Together. Test 0.5× through 7×, seek at a fractional speed and measure lip sync with 2, 6 and 8 channels. Apply a 1 kHz cut, compare each channel, reset, save and change profiles. Check that a seek clears filter tails and bitstream playback bypasses all filters. Compare normal, reduced and magnified video while checking that controls retain their size. Export a two-point timing correction to USB, reload it on another player and compare both anchors. Verify which adjustments the player actually applies.

20. In Music → OpenSubsonic, connect with a test API key, then repeat with a username and password. Verify fresh salts, encrypted opt-in persistence, forgetting and the wrong-password path. Search for an artist and play a full album, a station and a playlist. Rename and share a playlist, verify visibility from a second account and make it private again. Modify the list from another device before removing a duplicate. The console must decline the stale edit. With Jellyfin and Emby, transfer playback to another audio client. Verify that a disconnected receiver, replacement session or wrong item never pauses the PS5. Remember OpenSubsonic, restart and verify automatic reconnection on this profile only. Forget the key, restart again and check that sign-in is required. Confirm that logs, recent items, profile exports and saved queues omit the API key. Reconnect as a different account and check that saved songs cannot open under that account.

21. Verify Steam and Sunshine at the same resolution and two requested bitrates. Record the actual negotiated output and controller latency. Test disabled and remapped buttons, swapped triggers, adjustable vibration and suppression of light-bar changes. Verify Touchpad shortcuts with L3 remapped. Check button swap, stick inversion, dead zone, touch and motion. While holding a button, press Touchpad + L3 and check that the host receives a release. Resume input. In Multiview, edit floating panes with Touchpad + L3 and suspend with Touchpad + R3. Release Touchpad before a held trigger and verify no input reaches the host until the trigger is released and pressed again. Repeat with the reverse release order. Switch profiles and check that pairing directories remain separate. Repeat applicable controls through the gateway.

In Settings → Appearance try all five poster sizes. Verify that Up and Down follow the visible columns and L1 and R1 move two rows. On a multi-row library or search grid, press R3, select an initial with Up or Down and press Cross. Circle cancels without moving the cursor. In a library, press Right from the last card in a row to enter the strip and Left from the strip to restore the card. Left from the first column opens the sidebar. The jump strip uses the current results and groups titles that do not start with A–Z under #. Check Triangle for list view, reduce motion and transparency, Home clock and watched/favorite labels. Reopen the app to verify persistence. Check that the highest poster density keeps both title and year captions clear of the filters. Movies and shows without a provider year should have only a title. Photo albums keep their own four-column layout.

In Settings → Accessibility choose Default, Large and Larger text. Verify each step changes text in Hub screens and embedded-player menus, remains readable without overlapping neighboring rows, and persists after closing and reopening the app. Return to Default and confirm the standard text size.

In Settings → Language choose Français. Check Hub and embedded-player home, settings, options and diagnostics labels. Confirm media titles, server names and provider descriptions remain unchanged, then restore English. Static strings without one exact catalog match may remain in English.

In Settings → Settings backup export `pleazyng-settings.json` to USB. Change Hub display, Home and stream settings plus embedded-player theme, playback, audio and subtitle preferences. Restore the file and confirm both groups return. Restore a Hub-only backup from an earlier build and confirm embedded-player preferences stay unchanged. Malformed, oversized, unsupported-version and symbolic-link files must be rejected before either group changes. Account credentials, parental controls, player service/listener setup, history, subscriptions and saved media must remain on this console.

Never attach a room code, pairing code, password, token, playlist URL or account file to an issue.

For Help → Report a problem, verify the phone link on the same network while Pleazyng remains open. Save the current report and, after one relaunch, the previous-run report. Confirm the files land on the USB stick when mounted or in Pleazyng storage otherwise, contain credential-redacted logs, and exclude network-share passwords. Disable the phone link by disconnecting the network or making the log server unavailable; the local save actions must remain visible. The phone page may draft a public issue, but it must not submit or attach a report without an explicit user action.

The normal controller suite simulates account responses. It exercises the app HTTPS client against a loopback server for Plex pairing, sign-out, DVR HTTP methods and private byte ranges. Set `PLEAZYNG_LIVE_PLEX=1` when running it on a host with libcurl development headers to request a real anonymous Plex code. It checks for four characters, polls once and cancels locally without displaying the code. Use `PLEAZYNG_LIVE_PLEX=native` on a host with direct internet access to exercise the generated provider, app HTTPS worker and packaged certificate bundle together. This mode requires direct HTTPS to plex.tv. The libcurl mode uses the host proxy settings. Console networking, display and account approval still need step 1.

## Music on the TV

1. Play an album and a local folder. Check cover crop, metadata, codec, sample rate, bit depth when reported, time, focus and the four upcoming tracks. Compare the Now Playing and Lyrics screens with the matching Flutter TV captures at the same viewport. Include a missing cover, long titles, large text and a second language.
2. Press Up from the transport to seek. Move down into Up next and start a later track. Open Queue, use L1 and R1 to reorder, Square to remove a different track and Cross to jump. Try a disconnected source. Shuffle and unshuffle a queue containing duplicate titles. Verify that the exact current occurrence keeps playing. Cycle repeat through queue, track and off. Check order and repeat after restart.
3. Test lyrics with a matching .lrc or .txt beside a local audio file, a Plex track with a lyrics stream, a Jellyfin track and an Emby track. Verify that the Emby track makes no lyrics request. Leave a pending request and start another song. Check highlighting, D-pad line selection, Cross to seek, Triangle then Cross to follow, L1 and R1 for 100 ms adjustments, Square to reset, and isolation after switching profiles.
4. From Now Playing → More → Visualizer, use Left and Right for all six scenes. Cross opens options. Check preset lock, shuffle, interval, playback details and profile persistence. Square toggles pause. Test mute, restored volume and reduced motion. Confirm that bitstream playback does not report a decoded signal and that leaving the view stops measurement. Check the meter and drawing cost during sustained playback.

5. Play a track twice with repeat-one. Open Music → Listening history and check both entries, times and the play count. Press Up, select Most played and verify a single row. Check Options and held Cross, play all, local paging, cancel and confirm clearing. Verify the queue is unchanged and the history stays cleared after relaunch. Compare the layout at all three text sizes with the Flutter TV History page.
6. Open Listening history from an owned Plex music library. Select Everywhere. Compare a second page and a repeated track with Plex history, then switch libraries. Test another account and a non-owner. Check that an old response cannot populate the new view, that an unavailable song fails safely and that clearing local history leaves the server unchanged.

7. Open Sleep timer in Now Playing and check Off, 15 minutes, 30 minutes, 60 minutes and End of track. Start a timed sleep, advance automatically and jump with both the controller and phone. Check that the deadline survives without restarting. Test End of track with repeat enabled. Stop and play an unrelated video or switch profiles and confirm the sleep setting does not follow.

8. From a server track, open Play on. Repeat from Now Playing → More → Speakers. Find a receiver on the LAN, then try a manual address. Cancel at fingerprint confirmation. Check that the TV still plays. Confirm a known receiver. Verify buffering does not pause the TV before a PLAYING acknowledgement for that same track. Seek, pause, resume, advance across two tracks, return to This TV and stop. Repeat with another app taking the output and with a provider sign-out. Old track URLs and requests from other addresses must fail. Do not save media URLs, pairing codes, server tokens or passwords in the evidence.

9. Start a station from Plex, Jellyfin or Emby. On Plex, also open Stations from a music library and Sonically similar on a track. Compare station titles, order and membership with the provider. Test a server without analysis, an empty station, and an account change before the result arrives. Confirm Play all, Shuffle, Add to queue, Refresh and Save as playlist. Scroll through a queue spanning multiple albums while art requests are in flight. Stale responses must not replace another row's thumbnail.

## Companion remote

1. In Settings → Remote and buttons → Change what a button does → Companion remote, choose the same account as the phone. Use a private IPv4 network. Test Plex Home, direct Plex, Jellyfin and Emby separately. Check discovery and manual connection to the displayed address and port. Enter the eight groups of four hexadecimal digits. Confirm that connecting hides the code, Circle hides it early and it disappears after two minutes. The pairing itself lasts until forgotten or replaced.
2. Check arrows, Select, Back, context actions, section changes and a text search. The console keyboard, PIN entry, connector approval, pairing controls and game input remain local. Try a second phone while the first controls the console. Confirm that only one controller can connect.
3. Check play, pause, seek limits, intro and credits markers, track menus, stream quality, previous and next songs, volume, mute and stop. Verify that a live source ignores seeks, room controls respect the host policy and bitstream audio remains untouched.
4. Stop receiving and enable the same source. Confirm the remembered phone reconnects. Forget the pairing and confirm the old phone needs a new code. Switch profiles, sign out and restart separately. Confirm the listener closes, no code appears in saved history or logs, and the receiver stays off on cold launch. Check Wi-Fi loss, recovery and a LAN with broadcast blocked.

5. Choose the PS5 in the phone's music output picker. Send a paused, shuffled playlist with duplicates and a nonzero position. Check that the console starts the right occurrence, preserves pause and does not display a resume prompt. Repeat while playing. Test the same item on a different server and an unavailable item. A failed preparation must leave the original queue untouched.
6. On the phone, move an occurrence across the current track, remove it, add tracks next and at the end, clear upcoming, change repeat and toggle shuffle. Confirm the PS5 queue and displayed position update. Test pause, resume, seek, sleep, volume and stop. Try an edit on the console while the phone has a stale revision. Verify the phone refreshes.
7. Pull playback from the PS5. Check source pause, destination position and resumption on failed delivery. Drop the LAN after commit and reconnect without restarting the receiver. Check that the same transaction cannot start a second track. Test account switching, expired tickets and delayed metadata replies. Confirm that local files, mixed backends and video IDs cannot be transferred.

8. Pair with the same Jellyfin or Emby user. Play at least nine songs across the two devices, including a repeat. Use History → More → Sync with the phone, then pull history on the phone. Repeat both operations. Check the occurrence counts, listened times and completed tracks after relaunch. Change accounts and interrupt a second page. No partial import, foreign listens, local files or credentials should appear. Repeat with the same signed-in Plex Home UUID across two music servers. Verify account separation by switching to another member. Direct Plex and a peer without history support should not offer the action.
9. Start group playback from Triangle on the Now Playing controls and repeat from the phone. Test paused starts, duplicate tracks, automatic advance, seeks, interruption, stale anchors, account changes and leave. Confirm the leader keeps playing on disconnect. Measure actual output skew separately. The follower must not add a second history entry for the same listen.
10. From a paired Android phone or iPhone, open the remote playback tab and choose Play on. Repeat using Square on the PS5 Now Playing controls with the mobile remote open. Verify that a backgrounded phone never starts a transfer. Select the Cast option for the paired PS5. Cancel once before choosing a receiver. Confirm the console continues on cancel and pauses on successful transfer. Check playhead, order, shuffle, repeat and receiver loss.

11. Play across albums on Plex, Jellyfin, Emby and OpenSubsonic. Check queue and history covers while scrolling, after switching profiles and after a slow response. Missing artwork must never show an unrelated album. Check OpenSubsonic artist and alphabetical album page boundaries.

12. For Music → Play on, open the native receiver list, test manual address entry and reject a fingerprint. Confirm the source keeps playing. Approve the correct receiver, then test seek, pause, repeat, automatic advance and This TV. Check that the previous range URL closes on each new track.
13. From Plex, Jellyfin and Emby movie and episode details, select Play on. Check that a blocked title still requires the PIN. Cast an MP4 with a saved resume position. Seek, pause and return to This TV. Verify the server position against the remote playhead. Repeat with WebM. Switch profiles or relock parental controls during setup and verify that the receiver loses access. Test an incompatible file and check that it never replaces the local queue.

14. While playing a server video, open L3 → Play on. Start with a paused source, then with one playing. Confirm that opening the picker leaves the source alone. Test a seek during receiver setup, cancellation, a blocked provider and a receiver timeout. Turn on an adjusted external text subtitle. Check the offset, disable it and return to This TV.
15. Repeat using server transcoding and a file without a direct-play container. Inspect the receiver requests for a rewritten master, media playlist, MPEG-TS segments and no server credentials. Interrupt playback, reopen Libraries → Resume casting and check position, pause intent and certificate mismatch behavior. Stop and verify the record is gone.
16. Enable Apple Music on a paired iPhone and allow MusicKit access. Search twice from Music on PS5, try a stale selection and start a current result. Check pause, previous, next and stop on the handset. Replace the queue locally and verify that remote controls lose ownership. Reconnect and confirm a fresh opt-in is needed.
17. In Music → Spotify Connect enter a temporary Premium user access token, select an available player and search. Verify playback on that device. Check expired credentials, unavailable devices, restrictions and rate limits. Disconnect and switch profiles. Confirm the token is absent from saved state and logs.

## TV settings and services

1. In Settings → Services and accounts, open Simkl, AniList, MyAnimeList,
   MDBList and Hardcover. Use a service access token. For Simkl first enter
   the matching client ID. Choose a title to search, return to the same page
   and check pagination. Verify that Back during a request cannot replace the
   new screen. Repeat from Watchlist sources. Check expiry, profile changes,
   opt-in saved sign-in, forgetting the saved copy and disconnecting.
   Repeat with device codes for Simkl and MDBList, the MyAnimeList phone
   handoff and a user-provided AniList relay. Cancel during polling and
   confirm the code never reappears. Check that renewal after Back stores
   the new token only for the original profile. Search and add a test title.
   Change its status on another client before removing it from PS5. Verify
   the Simkl, MyAnimeList and AniList guards keep changed entries. Test
   reading status and removal with a disposable Hardcover book entry.
2. Turn on new episode alerts in Settings → Notifications. Open Home, let
   it finish loading and verify a quiet first scan. Add a new episode of a
   previously seen show with all earlier episodes watched. Select Check now,
   return to Home and look for a single notice. Repeat with an unchanged
   list, an earlier unwatched episode, another library, another account and
   after disabling and re-enabling. Each should stay quiet. Interrupt a
   multi-page history request for a different new episode, then check again.
   Only the completed check should announce it. Test Plex, Jellyfin and Emby.
3. Toggle Night mode on decoded audio, change profile, then return. Check
   that audio passthrough cannot be enabled in this menu at the same time.
   Back up the settings and check restoration. The compressor uses the same
   gain for all decoded channels and resets after seeking.
4. Open Plex after sign-in. Cancel discovery, retry a failed lookup, choose
   a server and use Back to return to it. Check a direct HTTPS connection
   and the option to start a new sign-in.

5. Under Audio and subtitles → Subtitle languages, in order, add two
   languages and move the second to the top. Verify a title with both,
   another with only the second choice and a sidecar with an alternate
   language code. Switch profiles, restore the first profile and clear the
   list. Audio track preferences must be unchanged.
6. In Playback → Video and HDR, change motion smoothing. In Sound output
   change the channel preference. In Audio and subtitles → Subtitle style
   change size. Confirm each choice survives a restart and that Left
   returns focus to the originating control.

7. In Playback select 45 s forward and 15 s back. Check the preview
   with Right and Left in a seekable video. Live TV must ignore both.
   Enable automatic intros with credits on Ask. Let playback enter an
   intro, then credits. Only the intro should skip automatically. Seek
   directly into an intro and check that it stays on screen. Change the
   combined preference in Advanced → Playback behavior and verify that
   both markers now follow it. Restore a saved profile and check both
   intervals and intro behaviour.

## Music frame comparison without a console

On Linux with Mesa software OpenGL 4.5, EGL development headers, g++ and
Pillow, run the following from the checkout. Supply a prepared EVO player and
a new output directory.

```sh
python3 -B ps5/tests/music_frames.py "$player" "$out" >music-frame-report.json
```

The fixture renders Now Playing, Lyrics, Play on and History using the native draw list, font
atlases and OpenGL batch renderer at the Flutter reference size of 2400×1350.
It reads the same cover and timed text as the Flutter test. The report counts
changed pixels across RGBA and measures the mean absolute RGB channel error
as a fraction of full scale. Each capture has a separate RGB difference image.
For coverage of the profile settings, album and queued download renderers,
pass `--panels`. This also needs the deployed icons in the prepared player.
Use `--guide` to render the Live TV lineup with the Flutter test clock and schedule.
Pass `--onboarding` to include Welcome, three Plex sign-in states,
server discovery and selection, Jellyfin
Quick Connect, profile selection and two PIN states. The QR data and codes
come from the Flutter test. No live account is used. To also navigate and
project each comparable Settings category with the native controller, run

```sh
PS5_TV_FRAME_DIR="$out" bash ps5/tests/controller.sh "$player"
```

Use a fresh output directory. The controller runs in a temporary profile.
This covers 38 states, including Video and HDR, Sound output, Subtitle
style, Theme, Custom theme and Fit the picture to this screen. Theme uses
the unlocked fixture and Notifications uses the no-profile fixture. The renderer reads deployed assets and test inputs. Reference images
are opened only after rendering for comparison and review. Open the generated
`review.html` to inspect side-by-side frames, a draggable overlay, RGB
differences and actual pixels. The standalone command also accepts
`--review path/to/new-file.html`. Settings and onboarding render at 1920×1080
and music and downloads at 2400×1350.

Any pixel difference returns a nonzero status. Keep host results separate
from unmodified console captures. The host test cannot measure HDMI output,
hardware timing, controller latency or receiver interoperability.

## Playback measurements

Open Settings → Playback → Advanced → Playback diagnostics after each session, before closing the app. Record the player scanout, the VideoOut reading and the actual TV input information separately. If the console converts SDR to HDR, these readings can differ.

Open **Onboard HDMI** to inspect access, then choose **Save measurements**.
Use `python3 -B ps5/hdmi/vendor_path.py readiness pleazyng-playback.json`
to check the snapshot. On Sony OS with no packet provider, expect
`dvControllerStatus=no-transport`, `dvControllerBound=false` and
`dvControllerReady=false`. The live VIC and normalized EDID byte count are
available independently. The export contains no EDID contents. A successful
ALLM test cannot qualify a Dolby packet.

With a display owner, require an offer that matches the live EDID and
stable VideoOut mode before arming. Check the actual 4K SDR RGB8 output,
exclusive claim, packet submission and handback on hardware. Use the
[onboard capture check](hdmi/vendor-path.md#platform-integration-boundary)
for reception. A rehearsal can exercise all five transactions in memory.

- Compare SDR, HDR10 and a known Profile 7 FEL title. Check the changes in reconstructed and base-layer frame counters. A reconstruction count does not establish Dolby Vision HDMI output. Record the native Sony OS driver and transport state separately from the SDR or HDR10 compatibility scanout. Match the active playback interval to the HDMI capture.
- With a 3840 × 2160 SDR source at 24 fps, test ANVIL-S, ANVIL-M and ANVIL-Compact separately. Confirm that the reported model and input size match. A midpoint exceeding 41.67 ms fails the real-time budget. One fast sample cannot establish sustained performance. Check at least five minutes of motion, audio sync, seek and recovery.
- Start four independent 3840 × 2160 titles, first AVC, then HEVC Main10, then mixed providers. Use a known input frame count. Record the per-pane decoder, resolution and submitted and decoded counts. Compare both with the source and verify wall time, actual display cadence and audio sync. Keep all four panes visible during the count. An intentionally hidden pane continues decoding without being submitted.
- In a separate run, switch audio, mix, reorder, promote, exit and reconnect. Check playback position after promotion, including recovery from a decoder failure. Verify that a game session and a promoted movie can regain the decoder when the grid closes.

Use **Save measurements** to write `pleazyng-playback.json` in the app data folder. Each save replaces the last export. The file contains numerical counters only. It covers the last observed ANVIL segment, the last grid, and foreground playback Profile 7 counts. FEL counts reset when a new foreground decoder session starts and increment only after the matching VideoOut flip completes; they report app-side presentation completion, not HDMI packets or the display's received signal. A decoder reset, resolution change or model change starts a fresh timing segment. Compare `totalUs` with `budgetUs` and inspect `late` and `aborted`. The `frames` count includes all measured ANVIL attempts. `aborted` counts attempts that kept the confidence midpoint after reaching the deadline. Pane `spanMs` and `longestGapMs` start at submission two to exclude initial surface allocation. Compare the span with `sourceSpanMs`, the difference in media timestamps between those same two submissions. Verify picture counts separately. A seek or timestamp discontinuity can invalidate a span comparison. Hidden panes and intentional pauses can affect the result.

The foreground decoder and each grid pane report `cadenceWindows`,
`minMilliFps` and `maxMilliFps`. Each window ends at the first original
picture at least five seconds after its start. Grid timing starts at the
second successful upload to exclude initial texture allocation. A 24 fps
run alternating between 20 and 28 fps fails even when the total is exact.
The checker allows 0.401 fps variation per window and requires enough
windows to cover the measured span, allowing a final partial window.
Older exports without window timing require a new measurement for this check.
These counters measure decoder progress or uploads. They cannot verify scanout.

In schema 1, `playerMode` is 0 for unobserved, 1 for HDR10, 2 for SDR after an unavailable HDR10 request, 3 for SDR with HDR disabled and 4 for normal SDR. `videoOutRange` is 0 for unknown, 1 for SDR and 2 for HDR. ANVIL `quality` is 1 for S, 2 for M, 3 for S Fast, 4 for M Fast and 6 for Compact; quality 5 is Neural Pixel. The `frames` count includes completed and aborted attempts. The separate `skipped` count covers eligible midpoints during recovery. The source dimensions are `width` and `height`. The padded inference dimensions are `graphWidth` and `graphHeight`. Inspect the TV independently for actual input signalling.

The ANVIL provider counts record completed corrections. `gpuApplied` and
`cpuApplied` sum to `frames - aborted`. A rejected GPU dispatch followed by
successful CPU inference counts once under CPU. The separate `unavailable`
count covers eligible attempts where neither provider could apply a correction
and the deadline had not expired. For a sustained GPU run, use
`python3 scripts/qa/hardware.py ps5 pleazyng-playback.json --expect neural --provider gpu`.
Use `--expect neural-fast` for Fast or `--provider cpu` to check CPU operation.
Older exports without these counters can still be checked for cadence.
Provider-specific checks require the new counters.

The grid export records the overlap between the four upload intervals in
`gridOverlapMs`. Check for at least 1,800,000 ms, zero `sourceBreaks` and
a matching `uhdSubmitted` count for every pane. Run the host stress fixture
with `PLEAZYNG_UHD_CYCLES=310` for 31 minutes of material and a 30-minute
minimum overlap. Use task storage with room for four looped 4K files.
Host uploads exercise the renderer with simulated hardware entry points.

Set `PLEAZYNG_UHD_CYCLES=50` on a test host for approximately five minutes of four independent 4K Main10 streams. The suite loops four six-second encodes with different image orientations and tones. Compare against 7,200 input pictures per pane. The test reports unique uploads and the longest interval between uploads after warm-up. Give the host at least 5 GiB of temporary storage. Add `PLEAZYNG_UHD_HTTP=1` to serve those same four files over loopback HTTP with byte ranges. Both modes work with `PLEAZYNG_REQUIRE_NO_DROPS=1`. Set `PLEAZYNG_REQUIRE_REALTIME=1` to additionally require the second-to-final span to be within one source interval of the expected span, and no gap longer than two source intervals. A complete count can still include visible pauses. Check the longest gap and elapsed time as well.

In the TV overlay, open **More** after Downloads to reach unconfigured destinations. A saved pick, a configured Sunshine host or a connected catalog keeps the corresponding shortcut in the main list. Check that collapsing More keeps the active destination highlighted and that Settings stays last. The full launcher and startup preferences keep every original route.

The drawer also includes Files, Audiobooks, Books, Comics, Magazines and Podcasts. Nonempty console shelves and subscribed podcasts appear above Downloads. Empty shelves stay in More. Files supports mixed media in the console Files directory and on USB. Check that browsing nested folders never offers the Downloads removal action.

In Playback → Advanced → Multiview recordings, **Keep frames** is the default. Visible 4K recordings at 20 fps or higher can queue up to four additional full-size pictures per pane (about 506 MiB total at 3840 × 2160) and hold the corresponding preview audio until publication. A due picture can queue while a visible pane catches up, so the decoder can prepare the next picture during the upload. Visible recorded panes wait up to 1.5 seconds for a texture to retire and retain full-size decoded pictures under CPU load. This can buffer. Live feeds, hidden panes and a stalled compositor never wait indefinitely. **Catch up** retains the previous playback-clock policy. For a seekable title that was on time within the last three seconds, a visible pane can retain its pending picture up to 750 ms late during a temporary stall. The decoder keeps the original clock and catches up as the renderer accepts pictures. The allowance drops to 200 ms under sustained load. If the compositor stops visiting a pane, the decoder waits up to 600 ms for UHD recordings in **Keep frames** mode and 160 ms otherwise. The UHD recovery test also pauses all renderer callbacks for 310 ms. The controller test temporarily refuses uploads for 1,020 ms and checks all 48 source pictures arrive in order. This recovery applies only to recorded files.

The software compositor reuses the scale context for each pane and skips repeated draws of unchanged fullscreen pictures and nonoverlapping tiles on aligned grids. Focus, audio, geometry and picture changes invalidate the tile. Returning from fullscreen invalidates the entire grid. Floating windows repaint over the background. When the picture fills the pane, the compositor writes it without a preliminary black fill. Otherwise it clears the exposed bars. Failed scaling blanks the affected pane and leaves the picture unacknowledged for retry. AGC uses a separate ring of four texture slots per pane.

For UHD RGBA pictures with a matching pitch, the decoder worker can write directly into GPU-mapped memory. Each pane allocates up to ten mappings on demand, shared across the four queued pictures, the current picture, the writer and the four texture slots. At 3840 × 2160 this can reserve up to 320 MiB per pane. A mapping becomes writable again only after every consumer releases it. If a mapping is unavailable or the layout is incompatible, the worker uses the ordinary CPU buffer and upload path.

Compare each pane’s `directTextures` measurement with its submission count. It counts new pictures accepted using a descriptor backed by the worker’s mapping. Repeated draws and refused submissions do not increment it. This measures removal of the RGBA upload copy. Decoder selection, frame timing and physical display output require separate checks.

Multiview converts 8-bit planar 4:2:0 and NV12 directly into the RGBA upload
surface on AVX2 systems for widths divisible by 32 and even heights. It widens
samples in registers and uses the source range and colour matrix. The 8-bit
test compares both layouts at UHD and checks the scalar reference, padded
strides, truncated rows and both colour ranges. Unsupported layouts retain
the existing libswscale path.

The Main10 conversion test compares every RGBA pixel of an aligned 4K surface with ordinary cached writes. It also checks misaligned destinations and both planar and native interleaved input. The AVX2 converter uses streaming stores on cache-line-aligned UHD buffers and fences them before the renderer receives a frame. Contiguous UHD texture uploads use SSE2 streaming stores when the destination and byte count are cache-line aligned. The renderer still flushes the mapping. The allocation test checks every copied byte and both boundaries. Measure the full grid separately.

**Neural Pixel** is a separate CPU option under Motion smoothing. It uses
the original luma and chroma planes at their decoded sizes. Each moving
sample combines two predictions using a two-unit ReLU network. Inputs are
the tile confidence and the absolute differences between the two stationary
and two motion-aligned samples. Identical predictions need only an average.
Ten-bit samples retain their low bits in the final blend. No ANVIL weights,
resized input, separate GPU dispatch or reduced-resolution retry are involved.
Off remains the default. Existing Neural and ANVIL selections keep their IDs.

For the host benchmark set `PLEAZYNG_PIXEL_FRAMES=7200` with
`ps5/tests/controller.sh`. The alternating UHD frames are synthetic. Timing
includes motion search and blending, excludes decode and HDMI, and counts
late frames even if their blend was applied. The model is generated by
`OPENBLAS_NUM_THREADS=1 python3 ps5/train_pixel.py` with NumPy and
scikit-learn 1.10.0. Compare moving edges, occlusions, cuts, gradients,
seek recovery and audio sync on the console before qualification.

On PS5, select Neural Pixel and play a continuous 4K24 title for at least
30 minutes. Save measurements and run
`python3 scripts/qa/hardware.py ps5 pleazyng-playback.json --expect neural-pixel --provider cpu`.
The `pixel` object uses quality 5 and the exact source dimensions. The
`anvil` object and existing ANVIL checks remain separate.

**ANVIL-S Fast** and **ANVIL-M Fast** use full-resolution motion and apply a lower-resolution correction. A 3840 × 2160 input starts with 16 × 16 motion-aligned averages, reflected padding to 240 × 144 and a bilinear correction on all three full-size output planes. A deadline miss halves both inference dimensions, up to two steps (128 × 80, then 64 × 48 after padding), while leaving full-resolution motion search intact. Fast tries the smaller graph on the next pair and keeps the active model weights in memory. If motion alone exhausts the budget or the smallest graph still misses, it backs off for up to 24 eligible midpoints. Restoring one resolution step requires 120 consecutive corrections using at most three quarters of the interval. Read the reported graph size and measure cadence, ANVIL use and playback recovery on PS5 and PS5 Pro.

**ANVIL-Compact** is a separate full-resolution model choice backed by the upstream D-unet-s-nomv capacity-sweep checkpoint (129K parameters). Select it in PS5 Settings → Video and HDR → Motion smoothing. It keeps source dimensions for inference and does not use the Fast downscaling path. Its checkpoint uses the upstream basic prealignment training path, while the existing S/M models use smoothed prealignment, so equivalent output quality is not claimed. The ONNX graph, packed weights, CPU reference samples and GPU layouts are source checked. Its 4K 41.67 ms target and physical console behavior remain unqualified; the upstream mobile 1080p latency is not PS5 or 4K evidence.

The motion search divides pictures into 24 bands. At heights of 480 or
more, decoder surface copies and NV12 unpacking use the same workers
before motion search. A decoder starts with four workers or six at UHD.
Once the decoder has eight ANVIL workers, the next snapshot or motion
search releases the initial pool and uses the ANVIL pool for all 24
bands. At heights of 480 or more, full-resolution packed GPU input
and correction also use 24 bands. The correction reads each plane in
order and checks every band's status before swapping frames. An invalid
sample leaves the confidence midpoint intact. A model reset can drop the pool. The next motion stage then
creates ordinary workers again. Each worker owns
complete pairs of luma rows with their chroma row. The copy finishes
before the decoder can reuse the source surface. Smaller frames and
worker creation failures use the serial path. AVX2 compares eight horizontal candidates for two
sample positions at once. It computes the ninth candidate from four
samples per row in two overlapping windows. SSSE3 handles one position
per vector and keeps the ninth candidate scalar. Neither path requires
decoder padding. The
motion test checks the costs against SSE2 and scalar results at both bit
depths. On AVX2 hosts, `PLEAZYNG_UPLOAD_PAIRS=32` also compares all three
10-bit YUV planes and times motion search and blending without inference.

Set `PLEAZYNG_FEL_FRAMES=7200` when running `ps5/tests/controller.sh` to
exercise five minutes of 24 fps timestamps without pacing. Each iteration
keeps a decoder reference alive and pans across padded, textured 3840 × 2160
base and 1920 × 1080 enhancement views. The 33 positions repeat. The mock
sink checks 176 packed 12-bit luma values per frame against scalar reconstruction,
including odd and even columns and both picture edges. The test reports
mean, p95, peak and frames over 1/24 second. Timing includes reconstruction,
packing and simulated scanout with sample checks. It excludes pattern generation,
HEVC decoding and physical HDMI. Earlier flat-field timings exercised repeated
blocks and are unsuitable for direct comparison. The test checks storage
reuse, then flushes before seeking back to the single-layer fixtures.

Set `PLEAZYNG_FAST_FRAMES=7200` when running `ps5/tests/controller.sh` for 7,200 intervals per Fast model using alternating, shifted 4K 10-bit test frames. The host test runs without pacing or decode. It reports applied corrections, deadline stops, late midpoints and the mean time for applied corrections. The skipped count reports recovery midpoints separately. Keep full-rate, real-content console qualification separate.

The 2026-12-28 host run applied 6,658/7,200 S Fast corrections at 20.65 ms mean, with 83 deadline stops, 459 recovery skips and 112 late midpoints. M Fast applied 6,934/7,200 at 19.30 ms, with 22 stops, 244 skips and 35 late midpoints. These are unpaced host measurements without decode; they do not establish PS5 or PS5 Pro playback cadence.

The original **ANVIL-S** and **ANVIL-M** modes retain all weights and output pixels. Stride-one 3 × 3 stages with matching input and output channel counts of 16, 32, 64 or 96 use float32 Winograd F(2,3) where available. The original kernel handles unsupported shapes, odd final rows and transform allocation failure. The transform changes floating-point summation order. Run the independent ONNX output checks and time full moving sequences separately. Passing the accuracy tests does not imply real-time performance. During playback the interval budget includes the confidence pass. Inference checks the deadline between rows and layers. Allocation, active row work and committing a complete correction can still overrun. A stopped full-size attempt leaves the confidence midpoint intact and waits 24 eligible midpoints before retrying. An unavailable provider also waits 24 eligible midpoints. During recovery, the CPU applies Neural Pixel at the source dimensions on eligible pairs. The counters `pixelRecovery` and `pixelRecoveryLate` track those blends and deadline misses separately. They contribute to foreground corrections and remain skipped ANVIL attempts. They never qualify as full-size ANVIL inference.

The OpenAGC game-app package regression injects `EACCES` for the direct `/dev/gc` open and confirms initialization returns unavailable without calling payload credential helpers. The PS5 host suite also retains CPU ANVIL fallback coverage. This is a stubbed host check, not a PS5 permission or shader qualification.

The packaging test in `ps5/tests/controller.sh` uses four six-second 4K/24 AVC clips with distinct colours and a changing marker. It also opens a moving 4K/24 HEVC Main10 clip in four independent decoders. A mixed-codec case pairs two AVC decoders with two HEVC Main10 decoders. These cases exercise FFmpeg and the texture upload code with simulated device calls, and now fail on any missed submission. The slot tests simulate Main10 surfaces, four simultaneous leases, an occupied game or movie decoder, a partially allocated extra slot, startup failure, failure during playback and end-of-stream drain. Neither test measures HDMI flips.


For seekable UHD AVC and HEVC titles, each pane tries to claim a resident decoder or allocate an independent queue at the coded dimensions. The driver can deny these requests. Check the decoder and frame counts for **each** pane after closing the grid. A software pane uses three HEVC or two AVC frame workers where supported. The AGC renderer acknowledges a submission only when its current texture matches that pane, picture version and dimensions. A busy ring retaining an old texture does not increment the count.

### Dolby Vision carrier verification

In Playback diagnostics choose **Test Dolby Vision carrier**, then open a Profile 5, Profile 7 FEL, Profile 7 MEL or Profile 8 title with automatic reconstruction enabled. The next matched FEL pair or timestamped single-layer picture with valid reshaping metadata builds a full-size 12-bit opponent image before the separate 10-bit compatibility conversion. Full-width cropped titles are placed at their original pixel size in a 2160p or 1080p raster. Black bars use opponent-domain black, and authored active-area offsets include the added rows. The test packs the picture and its display metadata in memory, reads all three copies of the metadata bits back and releases the temporary buffers. This one-frame test can pause playback briefly. It never saves a picture.

For Profile 5, verify neutral greys across a seek and include a missing or malformed RPU. The compatibility renderer keeps the picture in the full-range IPT colour system with nominal Profile 5 coefficients and identity reshaping when the authored transform is unavailable. It cannot recover missing grading decisions. Only matching valid metadata may generate a carrier. Check that a missing RPU never reuses a previous shot's peak or probe token.

The package build runs `ps5/tests/dv_pinned.sh` using the verified FFmpeg archive and the generated player tree. This host pass applies the console display metadata length patch, compiles the integrated software decoder and tests the RPU parser, 4K layer reconstruction, transport, packed metadata, tiling and seek recovery. Console timing and live HDMI checks remain separate.

The optional host sequence smoke test in [`tools/dv-engine/README.md`](../tools/dv-engine/README.md#feed-a-marked-mp4-through-the-native-ps5-fel-code) feeds a synthetic 24-frame Profile 7 MP4 with three B-frames through the current nested HEVC extraction, enhancement decoder, timestamp pairing, reconstruction, packet builder and sequence recorder. On 2026-12-29, the positive fixture (`e01577a60b5ca7e9c692bc51a61193e71d32ba7953efe0837f01ccad34b8692d`) matched all base and enhancement IDs, rational presentation timestamps, FEL compositions and 24 virtual flips; the unmarked negative fixture (`dfca33f2357826162e865878ba4783696575a4895b322a16c8db871f958ced05`) was rejected at frame 1. This verifies the host decode-to-sequence path only; it does not exercise Sony VideoOut, physical HDMI output, console GPU execution or sustained playback timing.

The measurements export includes `dvCarrierState` (0 idle, 1 armed, 2 working, 3 allocation failure, 4 reconstruction failure, 5 unsupported metadata, 6 invalid frame, 7 packed), `dvCarrierWidth`, `dvCarrierHeight`, and `dvCarrierPackets`. The transport rejects missing L1 data, an unsupported signal description and extensions that cannot be reproduced exactly, including variable-length L8 trims on unmodified FFmpeg 7.1.1. A rejected test does not turn off normal FEL processing.

**Packed** confirms only the in-memory carrier. The PS5 SDK in this build exposes no documented Standard DV vendor InfoFrame control. On firmware 13.60 and the SDK's 14.00/14.10/14.20/14.22 family the app carries separate ICC helper payloads (`ps5/native/dv_sony_driver.hpp` and `ps5/dv-helper/`), which register as a display owner and submit framed service-0x10 type-0 commands only for an acknowledged 4K SDR Standard DV offer. The helper gates the kernel ICC availability check and waits for the kernel mutex, busy byte and mailbox registers to be idle around each transaction, with a file lock serializing Pleazyng helpers; kernel slow-path senders that already passed the availability check remain a narrow race because no caller-reachable service-0x10 type-0 ioctl exists for true in-kernel arbitration; 14.xx support is statically mapped from the 14.22 kernel and still needs its own hardware qualification. The controller accepted VIC 97 enable/disable programs and the operator saw the TV enter Dolby Vision during the carrier trial; after the app played the synthetic Profile 7 FEL clip, the operator also reported seeing the test pattern with the TV in Dolby Vision. A fresh captured `dvControllerReady:true` with matching helper query rows is still required to call the in-app automatic route formally qualified (see [Sony OS ICC helper transport](hdmi/vendor-path.md#sony-os-icc-helper-transport)). Without the helper/loader or on other firmware, normal playback keeps the compatibility picture. 14.xx packet acceptance and display ownership are pending hardware qualification. The separate [HDMI analyzer test](hdmi/vendor-path.md#test-a-single-carrier-on-sony-os) remains useful to measure RGB preservation on the wire.

A separate firmware-scoped research report by [@Andrea-StartIt](https://github.com/Andrea-StartIt) records a PS5 Pro FW 13.60 investigation and found no known ordinary-app path for sending the required Dolby vendor signaling. The report also distinguishes the licensed Dolby display-management code from decoding the stream's RPU. This is useful context for the current blocker, not an implementation or a universal conclusion about later firmware. See the full source in [`UPSTREAM_ATTRIBUTION.md`](../UPSTREAM_ATTRIBUTION.md).

For a full checkout the optional `PLZ_COMPARE_LINUX` test in `ps5/tests/dv_output.cpp` also links `linux/runner/mpv/standard_dv_carrier.cc` and compares every packed word against the Linux implementation.

### Sony OS VideoOut checks

The normal PPSA98637 build reads the HDMI mode separately from the buffer
format chosen by the renderer. Open **Playback diagnostics** after playing
a Profile 5, 7 or 8 clip. **Main HDMI output** shows the reported timing.
**Test Dolby Vision carrier** arms a single in-memory probe. Resume playback,
then **Save measurements**. No display serial, raw EDID, pixels or stream
addresses are included. Read the following fields in `videoOutLink`.

| Field | Interpretation |
| --- | --- |
| `active` | Fresh main output, port and capabilities at export time |
| `configureRc`, `requestedRefresh` | The last ConfigureOutput result and requested refresh token. Zero refresh selects the system default |
| `postConfigure`, `flips`, `rateStatus` | Samples after completed flips 1, 2, 8 and 32. Only the latest sample is retained. A successful request can still end at a different rate |
| `beforeFlip`, `afterFlip`, `compatibilityMarker` | Reads around the matching compatibility frame. A stale probe, rejected flip or wrong marker gets no credit |
| `analyzerStatus`, `carrierMarker` | Only a matching completed analyzer flip with a stable live sink and mode gets a carrier marker. The marker is a decimal string. It identifies one submission, which may span several refreshes |
| `referenceTimingMatches` | Checks connected EDID and timing around the flip. A compatibility probe additionally requires the current active timing. An analyzer capture can be checked after returning to the UI |
| `dolbyVsifSubmitted` | Zero on the Sony OS implementation. SDR or HDR compatibility playback continues |

The optional calls share one module lookup. No second VideoOut port is opened.
The ABI sources are [PS5 React on 13.60](https://github.com/JVK3R/ps5-react/blob/c1572f622ad97a3eadc3af045e90827a83495b8f/native/ps5/video_output.cpp),
[client-ps5 on 14.42](https://github.com/punktfunk/client-ps5/blob/e8eb58ae19e1fe00b50d76614b15a8fb9a9a78f0/docs/NOTES.md)
and [EVO's rate observations](https://github.com/sainsaji/EVO-PLAYER-PS5/blob/3d7804bf9cd7b08857f9b75057950193ef70df48/docs/hardware/refresh-rate-modes.md).

| Entry point | Arguments and evidence |
| --- | --- |
| `sceVideoOutGetCurrentOutputMode_` · `W0iQAbGaTBg` | Main output `0x7000`, zeroed destination. Require returned size 32. Preserve four colour bytes as raw tokens. Refresh and resolution are 64-bit values at offsets 8 and 16 |
| `sceVideoOutGetDeviceCapabilityInfo_` · `kGVLc3htQE8` | Player port, capability word, length 8. Bit `0x80` follows BT.2020 PQ availability. It says nothing about Dolby signalling |
| `sceVideoOutGetOutputStatus` | Player port, 48-byte record. Dynamic range 1 means SDR and 2 means HDR |
| `sceVideoOutGetResolutionStatus` | Player port and resolution record. Cross-check the main bus before identifying a progressive CTA timing |

Status 0 means a successful query. Local codes 1, 2 and 3 denote an absent
export, unexpected record size and closed port. Driver errors are preserved.
The 64-bit fields are decimal strings. Raw encoding, range, colorimetry and
depth values are tokens. Interpreting a depth token as bits per component
would need a validated mapping. The [SDK export list](https://github.com/ps5-payload-dev/sdk/blob/4eb701204fc3f8d31e84cf8ca272974e2be9c867/sce_stubs/libSceVideoOut.c)
and [OpenNOW investigation](https://github.com/OpenCloudGaming/OpenNOW-PS5/blob/bd865ec559f7ef1870e5a9d8aacddb7363d71f3b/docs/CLASSIC_STREAMER.md)
do not establish a vendor packet writer. Neither gamut metadata nor static
HDR metadata is a substitute for a Dolby vendor packet.

The host test `bash ps5/tests/videoout_wire.sh PLAYER FFMPEG` takes the
prepared player and configured FFmpeg tree. It is part of the pinned decoder
suite. It runs the prepared C renderer against simulated VideoOut functions,
injects a timing mismatch and a declined flip, reads both tiled buffers back,
then models an ideal full-range RGB8 transmitter. The independent analyzer
checks 60 synthetic refreshes at 60000/1001 Hz for 24 UHD pictures at
24000/1001 fps. It checks the compatibility of the data islands, the exported
reference, the embedded packet copies, CRCs and metadata sequence. Time is
simulated. This cannot measure console throughput, electrical output or display
behaviour. A physical test must independently capture the actual AVI, Dolby
VSIF, absence of static HDR and unmodified raster together.

### Decoded carrier sampling and reconstruction throughput

Use the [24-picture analyzer procedure](hdmi/vendor-path.md#capture-24-decoded-pictures-on-sony-os)
to compare decoded samples with HDMI RGB captures. A completed
`dvSequence` with `simulation=false` records actual VideoOut submissions
when run on the console. It still reports `dolbyVsifSubmitted=false`.
The host fixture exercises the same code with a simulated port.

With `PS5_DV_KIT` set, the test also repacks each FFmpeg picture into
a padded Main10 decoder slot with independent Y and UV strides. It feeds
the native surface consumer and compares each packed RGB checksum with
the planar reference for FEL, MEL, PQ, SDR and both HLG fixtures. This
checks the layout and composition code. The test does not invoke the
console HEVC decoder or measure its speed. Single-layer playback uses
each worker's row scratch instead of a second 23.7 MiB UHD surface.
FEL retains its writable display frame and the stream's chroma location.

On December 29, 2026 the x86 AVX2 host run used 2,880 marked Main10 base
pictures from a cache, decoded 1080p enhancement data and modeled flips.
The worker reconstructed 4K at 35.374 fps alone and 34.964 fps with a
second software decoder running. All IDs and timestamps matched on each
run. Excluding eight startup pictures, 403 and 436 of 2,872 pictures
respectively exceeded the 41.71 ms budget for 24000/1001 fps. The second
decoder finished at 0.942× speed. These unpaced runs measure available
processing throughput. Console playback under sustained load remains
unverified.

### HDMI packet inspection

On a compatible live display, use **Carrier test refresh rate** to cycle
through the available nominal rates before arming the test. Auto uses
the active progressive timing when the main bus reports it. A read that
shows a conflicting or unsupported timing permits only a packing test.
If the mode query is unavailable, Auto rehearses the first supported
timing for the decoded raster. An explicit rate must match the raster. Otherwise only the in-memory packing
result is available. This selection never switches the console output.
Use the matching capture rate and VIC when checking a saved reference.
The [analyzer reader](../docs/maintainers/hdmi-capture.md) can now compare
the packet islands and validate all three metadata repetitions in a
captured RGB24 picture.

**Connected HDMI display** reads the live sink through the optional VideoOut raw EDID export whenever Playback diagnostics opens or refreshes. Save measurements includes `dvEdidLiveRead` (0 unavailable, 1 read failed, 2 reply received) and `dvEdidLive` (same sink codes as the saved capture). The parser requires a complete base block, the advertised extensions and valid checksums. It accepts the exact `09 FF FF FF FF FF FF 00` base-header quirk documented by the raw VideoOut probe only after validating original checksums, then normalizes it for parsing; saved EDID captures retain strict standard-header validation. A connected sink can advertise Standard Dolby Vision even when VideoOut has no compatible output path.

The call and reply layout are based on the [PS5 React read-only probe by half144 and contributors](https://github.com/0xSojalSec/overdrive-Ps5/blob/main/ps5-react/docs/HARDWARE.md#hdmi-audio-passthrough--2026-10-11). That probe was run from a payload on firmware 13.60. The call from the Pleazyng app still needs qualification on a console. The [PS5 Payload SDK VideoOut stubs](https://github.com/ps5-payload-dev/sdk/blob/master/sce_stubs/libSceVideoOut.c) document the export name but do not provide an application API for sending the Dolby vendor InfoFrame.

An optional binary EDID capture named `hdmi-edid.bin` in the app data folder adds a saved-display row to Playback diagnostics. This is offline analysis. It does not choose a live video mode. The parser validates the base block, each extension checksum, CTA block boundaries, unambiguous Dolby capabilities, RGB quantization selection and explicitly listed timings. An eligible standard tunnel needs a matching full-size raster. With a packed frame, Save measurements includes candidate AVI and Dolby vendor InfoFrames in `dvInfoFrames` for the compatible timings. The export omits the EDID, display serial and picture. The `dvEdidCapture` codes are 0 missing, 1 invalid, 2 no Dolby block, 3 legacy, 4 low-latency only, 5 no selectable RGB range and 6 Standard.

With a connected Standard DV display, the carrier test also rehearses one supported timing in the embedded presentation queue. The queue pairs the reconstructed picture and its metadata at the requested timestamp. It holds up to three decoded pictures and a pending flip. A new timing, changed display EDID, seek or unplug revokes pending work. A replacement display with the same timing also starts a new queue when its EDID differs. Identical EDIDs require a link reset notification. The queue compares normalized EDIDs in memory and omits them from measurement exports. The diagnostic releases its flip as undisplayed. The numerical `dvProbeVic` records the candidate timing, or zero for a carrier-only test. It does not identify the current HDMI mode.

Check `dvTiledVerified` for a full pixel comparison in isolated memory using the player's VideoOut tile map. Check `dvCompatibilityFlip` for a matching picture token, timestamp and completed VideoOut flip on the normal playback path. Neither measurement establishes Dolby HDMI signalling. Seek during a probe and confirm that a late flip cannot acknowledge a replacement picture at the same timestamp.

Compare `videoOutSubmitted` with `videoOutRetired` after the last flip settles. A pending marker holds the old front buffer until VideoOut confirms completion. `videoOutTimeouts` counts overdue flips once each and `videoOutLate` counts their eventual completions. Check `videoOutRejected` for refused GPU or flip submissions and `videoOutFenceTimeouts` for GPU work that missed its deadline before submission.

`dvLiveInfoFrames` contains candidates from a live EDID read, separate from the saved capture in `dvInfoFrames`. Both arrays include `vendorIsland` and `aviIsland`. The corresponding `aviTerc4` and `vendorTerc4` fields contain 32 reference channel triples each, with sync held low for the simulation. Each contains 32 nine-bit words before sync insertion and TERC4 encoding. Bit zero is the header lane. Bits 1–4 and 5–8 carry the first and second bits of each of four subpackets. The encoder adds BCH parity to the header and each subpacket. The host test independently divides all five transmitted blocks by the generator polynomial. See [HDMI packet assembly](https://github.com/hdl-util/hdmi/blob/master/src/packet_assembler.sv).

Save measurements records a reference PTS as a decimal string, the candidate
VIC and a CRC-32/ISO-HDLC of active RGB24 in raster order. These fields are
present only when the packed probe still matches the normalized live EDID.
They exclude tile padding and alpha. A changed EDID invalidates the match.
No capture is produced by the console. See
[checking HDMI analyzer traces](../docs/maintainers/hdmi-capture.md).

The [onboard HDMI experiment](hdmi/vendor-path.md#direct-sony-os-experiment)
checks access on the console. Firmware 13.60 and 14.22 support the opt-in off/on/off
ALLM test. The results distinguish a driver acknowledgement from a captured
Forum vendor packet. Neither enables Dolby output.

Use [the two controller rehearsals](hdmi/vendor-path.md#rehearse-the-controller-with-normal-video)
for the first on-console comparison without an HDMI accessory. Both keep the
ordinary picture on screen. Save each run before starting another. Compare
the reported source and elapsed times, held and skipped frames, registration
result and number of frames packed directly. A clean simulated enable,
reveal and restore leaves `dvBridgeConsoleVsif` false. Check packed pixel
presentation separately with an analyzer.

The [onboard controller](hdmi/vendor-path.md#onboard-dolby-controller)
rehearses all five framed mailbox requests. Expect five replies, one polled
completion, last ID 2 and no remote errors. A missing platform resource
grant leaves direct signalling unavailable. A rehearsal always leaves
`dvBridgeConsoleVsif` false, even when a real driver is registered.

For an installed display driver with a live mode grant, play the clip
from **Dolby Vision → Auto** without manually arming a test. Check
`dvBridgeAutomatic` and `dvBridgeOnboard`, then test Off on a new open.
Reconnect the same TV before the first flip and verify that a stale
request submits zero commands. Qualify the new generation separately.

Use the [offline vendor packet comparison](hdmi/vendor-path.md) to check
a stable live reference against independent measurements and distinguish
AVI content type from HDMI Forum ALLM. The Linux FLAVA3 implementation
uses a separate driver path. Its slot enable cannot be inferred from a
successful Sony OS flip.

The packets describe RGB 4:4:4 full-range 8-bit transport of the packed 12-bit picture. A physical output backend must verify live sink and timing, submit both InfoFrames and the byte-exact raster together with no static HDR packet, overlays, colour transforms or dithering, and acknowledge the corresponding flip. Invalidate pending state on unplug, seek or mode change. Keep the owned scanout snapshot until the backend has finished reading its raster. Concurrent acknowledgements can consume a ticket only once. Reset and completion serialize changes to the metadata state. A revoked ticket cannot advance metadata, even when a retry or seek reuses its PTS. A saved EDID, packets, or accepted software submission cannot confirm the HDMI signal.

### ANVIL GPU graph and shader artifacts

The compute shader in `ps5/shaders/anvil.comp` runs all three complete packed
graphs. It supports the padded 3 × 3 convolutions, stride-two downsampling,
2 × 2 transpose convolutions, residual adds, ReLU and the final 1 × 1
projection. The shared GPU planner assigns aligned
ranges in one feature arena and retains each tensor through its last
convolution or skip consumer. The harness reuploads the fixture before each
timed run because a later layer can reuse the input range. At 3840 × 2160,
the S/M arena uses 1,518.75 MiB, matching the peak simultaneously
live tensor size at 256-byte alignment. This excludes weights, driver
overhead and playback buffers. The shader shares input tiles in workgroup
memory. Interior stride-one 3 × 3 layers use Winograd F(2 × 2, 3 × 3).
The loader transforms each filter once per model with G g Gᵀ. This
expands nine coefficients to sixteen in the GPU buffer and leaves the
bundled models and CPU fallback unchanged. Each 4 × 4 input patch needs
sixteen products per input and output channel instead of thirty-six.
Each lane processes one transform column for four tiles and four output
channels. The low two lane bits select the first tile and the high two
select the output channel group. Tiles are four positions apart, so
each weight vector feeds four accumulators before the next load.
After the vertical inverse transform the lanes exchange columns through
shared memory, reconstruct two pixels per row and apply bias, skip and
activation. All threads take
part in that exchange even when a partial tile masks a whole output row.
The 16 × 16 fixture checks this against the CPU with a 1 × 1 bottleneck.
The six-channel input and final convolution retain direct filtering,
including when RGB projection is fused. Stride-two convolutions
share the right tap of each pixel with the left tap of the next, staging
129 samples instead of 192 per 64-pixel span for each row and channel.
Intermediate rows store each group of four channels contiguously across
the width. RGB inputs and outputs remain available for comparison and fallback.
Transpose convolutions
load each group of four input channels together and reuse weights across
two adjacent source pixels. All intermediate values and accumulations
remain float32.

Run `bash ps5/tests/anvil_gpu.sh` on a Linux host with a hardware OpenGL 4.3
EGL render node and the EGL, GL and FFmpeg libavutil development headers.
With multiple render nodes the script requires bubblewrap and an explicit
`PLZ_ANVIL_RENDER_NODE`. Prefer the intended card’s stable PCI symlink in
`/dev/dri/by-path/` ending in `-render`. The script resolves the symlink and
exposes only that device to EGL. A missing selection on a multi-GPU host
or an invalid device stops the test before compilation. The test verifies
all three pinned graphs against the same ONNX reference as the CPU test at
102 × 94, the 240 × 144 Fast inference size, 1080p and 4K. It compares every
Fast-size feature value against the CPU graph and reports that graph's timing.
It times the GPU graph after uploading the model and
input. A playback test at widths 102, 104 and 112 and height 94 runs the motion estimator, packs
the two aligned RGB images into six floats per padded pixel, executes the
graph and converts the planar RGB residual back to YUV. A 112 × 96
case checks compact input and packed output across a partial tile.
Each 8-bit and 10-bit
sample must match CPU playback within one code value for all models.
Graph timing excludes alignment, upload, readback and the final YUV correction. Set `PLZ_ANVIL_PROFILE=1`
to print per-layer GPU timestamps when diagnosing a slow graph. Use the
default run for whole-graph timing comparisons. Set `PLZ_ANVIL_4K_RUNS=30`
to report median, 95th percentile and over-budget count for each model after
one warmup. The benchmark repeats the same input. The graph and playback
reports also give the longest consecutive run within budget and the index
of the last missed deadline. Index 1 is the first measured frame. Zero
means no misses. Startup misses remain in every statistic.

Set `PLZ_ANVIL_4K_MODEL=S`, `M` or `L` to repeat only that graph. All models
still run the numerical checks. This setting also selects the model for
paired comparisons. Ordinary playback timing covers each model. Omit it to
repeat all three graphs.

Both GPU backends combine
the last 16-channel convolution and RGB projection into one dispatch, giving
35 dispatches for S, 45 for M and 16 for Compact. They share intermediate values within each
workgroup, avoiding a 506.25 MiB write and read at 3840 × 2160.

For a second diagnostic, add `PLZ_ANVIL_RESIDENT_INPUT=1` to a repeated
4K run. This binds a separate immutable copy of the input on the GPU,
requiring another 189.844 MiB. It removes the repeated host upload between
samples and can change clock behavior. Keep these measurements separate
from the default host upload results. Neither timing includes the rest of
playback or establishes the console frame rate.

Set `PLZ_ANVIL_PLAYBACK_PAIRS=12` (1–7200) to time complete host midpoints
on an alternating pair of moving 3840 × 2160 10-bit frames at 24 fps.
After one warmup, wall time includes motion search, alignment, upload,
GPU dispatch, readback and YUV reconstruction. It excludes decoding and
presentation. This test always uploads fresh inputs, even if the separate
graph diagnostic uses resident input. Deadline backoff is disabled for
measurement only. Each midpoint must use the requested full-resolution
GPU model. Compare the median, p95 and late count with the 41.67 ms budget.
The host transfers differ from the console's mapped arena.

To check a motion regression, set `PLZ_ANVIL_COMPARE_REF` to a trusted
local Git revision with a compatible `ps5/native/motion.hpp`. The fixture
compiles that header alongside the checkout version. Both use the current
dependencies, model, GPU program and buffers. This isolates changes in the
header. To compare shaders instead, set `PLZ_ANVIL_COMPARE_SHADER_REF`
to a trusted local revision that uses the same weight layout, format
flags and dispatch geometry. Use separate builds for backend or layout
changes. The script rejects selecting both comparisons at once.

```sh
PLZ_ANVIL_COMPARE_REF=825910270 PLZ_ANVIL_4K_MODEL=M \
  PLZ_ANVIL_PLAYBACK_PAIRS=180 PLZ_ANVIL_MAPPED_PLAYBACK=1 \
  bash ps5/tests/anvil_gpu.sh
```

Use a multiple of four pairs from 4 to 7200. The comparison excludes ten
warmups for each version. It reverses the order every two pairs so each
motion direction runs equally often in each order. It checks every YUV
sample in the first two midpoints and the last one for exact agreement.
Negative paired changes mean the checkout took less time on the same
input. The median of individual differences can differ from the difference
of the medians. Dispatch includes transfers and GPU synchronization.
The time outside dispatch includes CPU search, packing and reconstruction.
The comparison also reports the median and p95 for each stage in each
version. Compare those separately. The slowest dispatch and the slowest
CPU work can occur on different frames, so adding their p95 times does
not give the p95 for a complete midpoint.

On the RX 7900 XT, comparing the shared worker pool and fused blend
against `825910270` on 180 mapped 4K pairs per model gave the following
results. Each cell with two times shows reference and checkout in ms.

| Model | Median | p95 | Median paired change | Checkout faster |
| --- | --- | --- | --- | --- |
| S | 71.99 / 68.87 | 77.15 / 74.08 | −3.47 | 173/180 |
| M | 92.17 / 87.13 | 96.43 / 91.99 | −5.91 | 170/180 |

Against `d628c5062`, which already had the fused blend, sharing workers
alone improved the median paired M time by 1.54 ms. The M p95 increased
from 93.52 to 94.07 ms in that run. Every timed midpoint in these
comparisons exceeded the 41.67 ms budget. The tests exclude decode and
display and cannot measure the console's OpenAGC backend.

The next comparison used 240 mapped pairs per model against `78440bacc`
on the RX 7900 XT. It isolated the change from eight to 24 bands for
packed input and correction, including sequential reads of each plane.
Times in ms show reference / checkout.

| Model | Median | p95 | Outside dispatch p95 | Checkout faster |
| --- | --- | --- | --- | --- |
| S | 69.72 / 69.01 | 74.31 / 73.24 | 16.59 / 15.64 | 147/240 |
| M | 80.93 / 80.39 | 136.20 / 135.37 | 43.35 / 40.74 | 132/240 |

M dispatch p95 rose from 92.85 to 92.91 ms. Both versions had longer
tails than in the earlier tests. All 240 midpoints per model and version
missed the deadline. With input already resident, the unchanged graph
alone took 38.12 ms median and 39.02 ms p95 for S (0/96 late), and
61.37 ms median and 62.04 ms p95 for M (96/96 late).

With ordinary upload and readback on 180 additional M pairs, the median
was effectively unchanged (102.27 / 102.26 ms). The p95 was 133.55 /
130.02 ms. The checkout was faster on 97 pairs. Both versions missed
every deadline. These tests show a modest reduction in CPU work and
substantial variation between runs. They do not establish sustained
24 fps playback.

### Comparing full-resolution shader revisions

On a host with more than one GPU, set `PLZ_ANVIL_RENDER_NODE` to the
verified render node for the intended adapter first. The test isolates it
with bubblewrap and prints the actual renderer. For example, to compare
the interior Winograd loads against the previous boundary checks, run

```sh
PLZ_ANVIL_COMPARE_SHADER_REF=41e980d0b PLZ_ANVIL_4K_RUNS=180 \
  PLZ_ANVIL_RESIDENT_INPUT=1 PLZ_ANVIL_PLAYBACK_PAIRS=240 \
  PLZ_ANVIL_MAPPED_PLAYBACK=1 bash ps5/tests/anvil_gpu.sh
```

The reference and checkout programs share the same device, model,
buffers and motion implementation. The graph test alternates execution
order after one warmup per shader. It compares all 24,883,200 floating
point results from the reference warmup and final checkout run for
exact numerical equality. The moving test uses the same alternating
order and YUV checks as the motion comparison. Omit the playback pair
count for a graph-only comparison or omit the graph run count for
playback only. Use an even graph run count for balanced order.

Each Winograd group writes 32 × 2 pixels and reads a 34 × 4 rectangle.
If the whole rectangle is inside the input, all lanes can read directly
for every four-channel block. Groups touching a border or extending
beyond the last column retain zero padding and masked stores.

The command above on the RX 7900 XT produced the following paired
results in ms (reference / checkout). Both 4K tensors matched exactly.

| Model and measurement | Median | p95 | Checkout faster | Checkout late |
| --- | --- | --- | --- | --- |
| S resident graph | 38.31 / 37.49 | 39.08 / 38.23 | 170/180 | 0/180 |
| M resident graph | 61.28 / 60.01 | 62.02 / 61.04 | 170/180 | 180/180 |
| S mapped midpoint | 58.70 / 57.48 | 70.44 / 68.81 | 172/240 | 240/240 |
| M mapped midpoint | 80.17 / 79.70 | 91.41 / 91.41 | 123/240 | 240/240 |

The median paired change for M was −0.66 ms in dispatch and −0.11 ms
for the complete midpoint. M was faster in 72/120 pairs when run first
and 51/120 when run second. The graph gain was consistent, but the
playback difference was small and sensitive to execution order. The
reference itself had a much lower p95 than in the earlier CPU comparison.
Do not attribute that difference between runs to the shader.

### Transfer modes

For an OpenGL 4.4 host comparison, add `PLZ_ANVIL_MAPPED_PLAYBACK=1`.
The first pass reads the CPU's persistent coherent buffer directly.
The final pass writes to a separate coherent buffer that the CPU reads
after completion. Before timing, the fixture checks all 24,883,200
output values against the ordinary path. With AVX2 it also compares
the first moving pair against the RGB input path within 0.0002 per
output value. The fixture then checks every corrected YUV sample
against both the RGB and compact-input runs using CPU correction.
Set `PLZ_ANVIL_RGB_INPUT=1` to time RGB input
with the same graph and transfer method.
This still transfers fresh data every frame and requires about 285 MiB
of additional buffer space. The default benchmark uses OpenGL 4.3.

The GPU grid uses X and Z for 32 × 2 Winograd and packed correction
tiles or 64 × 1 direct RGB tiles. Y selects blocks of 16 output channels. Build the shader and the
dispatch code from the same revision. Flag 8 selects transformed weights
and changes the dispatch geometry. Check numerical
agreement against the ONNX and CPU references after any change to this
order. For timing comparisons, alternate revisions on the same GPU to
reduce the influence of changing clocks.

At 3840 × 2160 on an RX 7900 XT, two 32-run comparisons against
`d9cef8d53` used resident inputs and reversed the order on the second
comparison. Times are milliseconds. Late counts combine both comparisons.

| Model | Direct medians | Winograd medians | Winograd p95 | Late before → after (of 64) |
| --- | --- | --- | --- | --- |
| S | 48.55 / 49.08 | 44.81 / 44.96 | 45.89 / 45.98 | 58 → 55 |
| M | 80.45 / 81.20 | 76.65 / 76.50 | 77.87 / 77.92 | 64 → 64 |

Neither model sustained the 41.67 ms deadline. With fresh mapped input
and host processing, eight 10-bit pairs measured 133.10 ms median for S
and 167.35 ms for M. Both mapped outputs matched all 24,883,200 values
of their ordinary GPU paths. These host results do not qualify PS5 playback.

A follow-up RX 7900 XT comparison against `529c35c0e` measured sharing
each transformed column across 16 outputs. Both versions ran 64 times
with resident 3840 × 2160 input in each order. The offline compiler
build overlapped part of this test. Compare the paired measurements
within this run because host load and clock speeds vary between runs.

| Model | Previous medians (ms) | Shared column medians (ms) | Shared column p95 (ms) | Late before → after (of 128) |
| --- | --- | --- | --- | --- |
| S | 46.54 / 48.10 | 44.79 / 45.21 | 45.66 / 46.04 | 120 → 116 |
| M | 78.08 / 78.81 | 73.61 / 74.07 | 76.19 / 76.65 | 128 → 128 |

The graph ran faster in both orders but missed the sustained deadline.
Mapped 10-bit playback matched all 24,883,200 reference values for
each model. All eight fresh pairs per model missed the deadline, with
median host times of 138.72 ms for S and 169.95 ms for M.

With four tiles per lane on the RX 7900 XT at 3840 × 2160, the
180-run resident-input diagnostic (per-layer timestamps on the first
measured frame) gave the following graph timings. The preceding shader
from `b80c68c45` measured 44.08 ms for S and 72.88 ms for M in a separate
64-run baseline without per-layer timestamps.

| Model | Median (ms) | p95 (ms) | Late out of 180 |
| --- | --- | --- | --- |
| S | 38.05 | 38.69 | 0 |
| M | 60.65 | 61.40 | 180 |

In a separate 7,200-run resident-input test without per-layer timestamps,
S had a median of 40.41 ms and p95 of 41.91 ms. It missed 712 deadlines,
including frame 7,199. The longest on-time streak was 3,257 frames.
The offline compiler build and CPU tests overlapped part of this run.
The shorter result did not hold for the full test.

With fresh 10-bit input, mapped host playback took 127.56 ms median for
S and 135.31 ms for M. All eight pairs per model missed the deadline.
Each mapped output matched all 24,883,200 values of its ordinary GPU path.
These results cover host inference and playback only.

The following RX 7900 XT measurements used 24 fresh 10-bit 4K pairs per
model in each order. The baseline was `7d30f4a68`. The new host path
combined compact inputs with direct binding of the mapped input buffer.

| Model | Baseline medians (ms) | Compact medians (ms) | Compact p95 (ms) |
| --- | --- | --- | --- |
| S | 104.48 / 126.85 | 91.18 / 85.83 | 103.30 / 89.04 |
| M | 146.95 / 126.83 | 109.10 / 108.82 | 115.25 / 114.11 |

Every playback pair exceeded 41.67 ms. The host transfer improvement
does not predict console latency. The PS5 runtime already borrows its
input range directly when the mapped arena is available.

For unpadded full-resolution GPU playback on AVX2, the CPU preserves
the integer motion blend before normalization. Each word in the Y, U
and V planes holds the low 16 bits from both frames, earlier frame
first. For 10-bit video an additional word per 2 × 2 cell carries six
nibbles in raster luma order followed by U and V, least significant
first. Each nibble holds the upper two bits of each blend. This keeps
all 18 bits through upload. The first convolution reconstructs and
clips both RGB triplets once per shared tile using BT.601 (flag 16)
or BT.709 (flag 32), range and bit depth. RGB fallback capacity stays
unchanged. Changing input format invalidates recorded commands.

For ANVIL-S, ANVIL-M and ANVIL-Compact, once the provider advertises packed YUV support,
the AVX2 packer also builds the confidence midpoint from the two
weighted samples. It adds the predictions before rounding. This saves
one pass over the source planes. An expired motion search or unavailable
GPU input range reuses the stored vectors to finish the confidence
picture. A timeout during packing still completes every row of that
picture before skipping inference. A late dispatch leaves it intact.

The motion fixture compares the separate and fused paths byte for byte
at 8 and 10 bits. Set `PLEAZYNG_UPLOAD_PAIRS` to include the moving
3840 × 2160 case. Its zero correction isolates CPU work from GPU latency.
Two RX 7900 XT comparisons with 48 mapped 10-bit pairs per model against
`825910270` reversed the order on the second run. Times are milliseconds.

| Model | Separate medians | Fused medians | Fused p95 |
| --- | --- | --- | --- |
| S | 58.05 / 57.36 | 56.94 / 57.30 | 67.69 / 66.65 |
| M | 78.66 / 80.73 | 80.35 / 73.02 | 91.94 / 80.12 |

The M results varied with run order. All measured moving pairs missed
41.67 ms. Neither graph-only timing nor zero-correction timing measures
complete playback on a console.

At 4K, the input upload or mapped cache flush now covers 47.46 MiB
for 8-bit and 55.37 MiB for 10-bit instead of 94.92 MiB for the
previous compact FP32 input. The RX 7900 XT host comparison against
`bb2abcde0` ran 24 fresh mapped 4K 10-bit pairs per model in each
order. Times are milliseconds.

| Model | FP32 input medians | Integer input medians | Integer input p95 |
| --- | --- | --- | --- |
| S | 76.97 / 76.19 | 64.20 / 58.89 | 71.26 / 68.42 |
| M | 100.27 / 97.68 | 90.70 / 89.67 | 96.67 / 96.07 |

All moving pairs missed 41.67 ms. In the separate 32-run resident
graph checks, S missed zero deadlines and M missed all 32 in each
order. On the first moving pair, GPU output conversion matched CPU
conversion for all 12,441,600 samples per model given the same input.
Against RGB staging, 85 samples for S and 3 for M differed by one
code. These host checks exclude decoding and display.

Reflected edges, reduced resolution, CPUs without AVX2 and backends
without compact input support keep the six-channel RGB layout.
Each pair of adjacent pixels occupies three FP32 vectors.
For unpadded AVX2 playback with a spare correction frame, the final
convolution and projection cover two adjacent rows. After projection
the shader converts the FP32 residuals to luma and chroma. It sums all
four chroma contributions in each 2 × 2 block before scaling, clipping
and rounding to the nearest even integer. Flag 64 selects packed output,
128 selects full range and 256 selects 10-bit scaling. The shader returns
one signed byte per Y, U and V sample in planar order. The maximum
correction magnitude is 64, leaving -128 to signal invalid data.
A failed validation or missed deadline discards the scratch frame.
The 4K output readback or mapped invalidation shrinks from 94.92 MiB
to 11.87 MiB. Allocation sizes stay unchanged for RGB fallback.

Before integer input packing, two RX 7900 XT comparisons with 24 fresh 10-bit 4K pairs per
model and mapped buffers reversed the order against `942364334`.
Both versions used compact FP32 inputs. Times are milliseconds.

| Model | CPU conversion medians | GPU conversion medians | GPU conversion p95 |
| --- | --- | --- | --- |
| S | 88.54 / 87.47 | 72.08 / 70.89 | 76.22 / 74.57 |
| M | 114.04 / 108.66 | 93.36 / 92.51 | 98.41 / 97.67 |

For the first moving pair all 12,441,600 corrected YUV samples matched
CPU output conversion exactly for each model. Against the separate RGB
input reference, 91 samples for S and 8 for M differed by one code.
Every timed playback pair exceeded the 41.67 ms budget. These measurements
exclude decoding and display and do not qualify console performance.

The RGB fallback projection writes three FP32 values per pixel. Each row holds
the red, green and blue spans for even columns, then the same spans for
odd columns. This saves 31.64 MiB of output per 4K midpoint and lets the
CPU load one position across adjacent chroma blocks without transposing
the RGB data. The GPU fixture checks both fused and standalone projection
against the complete CPU output at 102 × 94, including reflected padding.
Build the shader and playback code together because both layouts changed.

AVX2 processes eight input pixels at a time for widths divisible
by eight. A 16 × 2 tile shares eight pairs of U and V samples. AVX2
aligns them once per source. Integer input workers round slice
boundaries up to even rows so one worker owns every shared word.
RGB fallback can handle a single row when a tile crosses its assigned
slice or reaches reflected padding. Aligned, unpadded rows at least 1920 pixels wide use streaming
stores and each worker fences its writes before returning. Residual
conversion handles eight 2 × 2 chroma blocks at a time. Narrow edges and
CPUs without AVX2 use the SSE2 or scalar paths. AVX2 input workers check
the deadline before each group of one or two rows. The correction pass
checks every eight rows and again before committing the frame.

With full-resolution GPU inference, AVX2 workers can apply residuals
directly to a spare YUV frame when the width is divisible by 16. At
3840 × 2160 this avoids writing and rereading 23.73 MiB of signed
deltas. A completed frame replaces the motion midpoint only after every
worker finishes, all results are finite and the deadline check passes.
A failed correction leaves the original midpoint available. Other widths,
subsampled inference and CPU inference retain the separate delta pass.

The motion tests cover tight 8-bit and 10-bit rows, reflected edges, both
color ranges, clipping and BT.601/BT.709. The controller fixture runs 4K
comparisons on AVX2 hosts. Set `PLEAZYNG_UPLOAD_PAIRS=32` when running
the motion test binary directly for a longer comparison. It alternates
execution order, excludes a warmup and checks the complete input and
YUV correction buffers. The staged and fused paths must match on every
active sample of each corrected frame.

In a 48-pair CPU comparison with synthetic full-size residuals, mean
correction time fell from 4.45 to 3.48 ms at 8 bits and from 5.90 to
5.49 ms at 10 bits. This measures only the final conversion and correction.
It excludes inference and does not establish real-time playback.

At 512 × 512 input pixels or more, the PS5 runtime tries a mapped
OpenAGC arena. A decoder borrows the input and output ranges from
preparation through CPU correction. It flushes the input before submission
and invalidates the output after the fence. A timeout keeps the arena
unavailable until the previous submission retires. During timed playback,
a decoder that finds the shared GPU runtime busy keeps its motion midpoint
instead of waiting behind another decoder. The runtime polls outstanding
work before aligning a new pair. If creating a session succeeds after
the deadline, the player counts a miss and keeps the motion midpoint.
It retries the same model and resolution once on the next eligible pair.
A second setup miss, a busy session or an inference timeout follows the
usual backoff policy. Fast resets its recovery streak on every miss. If a fence signals after the deadline,
the runtime resets it and skips output readback or cache invalidation.
A deadline reached during readback also discards the correction.
The ordinary copy path remains available on
smaller graphs and when mapping or placement fails. At UHD the two
avoided staging buffers total 284.77 MiB. The arena itself is unchanged.
The generic OpenAGC test checks mapped lifetime and synchronization.
Use console measurements to evaluate bandwidth and cadence.

The direct final convolution stages aligned 64-pixel spans directly from
the input. The first two lanes load the left and right neighbours into
slots 0 and 65. Only a partial span needs bounds checks for its centre
pixels. The 128 × 64 fixture compares every output against the CPU across
an internal tile seam and at an exact stride-two tile boundary. The
102 × 94 fixture covers partial tiles.

On an RX 9070 XT, two 180-run comparisons at 3840 × 2160 used resident
input and reversed the shader order for the second comparison. The
baseline was c3736929f. Each pair of values below follows run order.

| Model | Baseline median (ms) | Aligned median (ms) | Aligned p95 (ms) | Late before → after (of 360) |
| --- | --- | --- | --- | --- |
| ANVIL-S | 41.06 / 41.15 | 40.73 / 40.61 | 41.16 / 40.94 | 16 → 16 |
| ANVIL-M | 72.98 / 72.87 | 71.91 / 71.84 | 72.15 / 72.07 | 360 → 360 |

In both comparisons S missed the first eight measured deadlines and then
met the next 172. M missed every deadline.

A longer resident-input run of S missed the first eight deadlines and
met the next 7,192 consecutively. Across all 7,200 measured graphs the
median was 40.79 ms and p95 was 40.95 ms. To repeat on an authorized host, export
`PLZ_ANVIL_RENDER_NODE` for the selected adapter first, then run from
the repository root

```sh
PLZ_ANVIL_RESIDENT_INPUT=1 \
  PLZ_ANVIL_4K_MODEL=S PLZ_ANVIL_4K_RUNS=7200 bash ps5/tests/anvil_gpu.sh
```

With fresh inputs, two comparisons of 24 complete 10-bit midpoints per
model reversed the order of the two transfer methods. All midpoints
exceeded 41.67 ms. Console timing remains unverified.

| Model | Ordinary transfers, median (ms) | Mapped playback, median (ms) |
| --- | --- | --- |
| ANVIL-S | 128.10 / 120.80 | 94.61 / 94.91 |
| ANVIL-M | 182.28 / 177.74 | 100.20 / 103.10 |

A separate RX 7900 XT run at 3840 × 2160 measured median resident graph
times of 48.61 ms for S and 80.49 ms for M. Of 32 measured frames per
model, 29 and 32 respectively exceeded budget. All eight mapped host
midpoints per model were late. This host fixture uses planar frames and
does not measure the native decoder surface copy.

The normal PS5 build compiles the gfx1013 shader and validates all three models
before packaging. The app and source archive carry the same `anvil.sb`,
`anvil.reflection` and `anvil.sha256` under `assets/pleazyng`. From that
directory, run `sha256sum -c anvil.sha256` to check the code, reflection
and all three weight files together. The release verifier compares both copies.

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
The third command uses CMake and Clang to build the generic OpenAGC runtime and
compiles the same player runtime adapter into its host test. It checks lazy
attach and detach without opening a device, then verifies command submission
through the test's explicit generic pipeline.
It loads the binary and reflection, uploads all three models separately and records
35 S, 45 M and 16 Compact dispatches at 112 × 96 and 3840 × 2160. The first submission
acquires the arena and model. The second records the transitions needed
between frames. Subsequent submissions reuse those commands only after the
fence retires and while the model, buffers and dimensions stay fixed.
When only the resolution changes, the runtime retires the old fence and
rebuilds the arena and commands while retaining the GPU model. It frees
the packed CPU weights immediately after upload. The first completed
submission establishes compute ownership of the weights. Preparing a
session without submitting work does not establish ownership.

The host test counts one 17,997,904-byte ANVIL-M upload and one model
acquisition across 128 × 80, 64 × 48 and 240 × 144 dispatches. A model
switch must upload new weights. The fixture injects a failed upload and
requires a fresh attempt on retry. The last decoder detaching releases
the model once its fence retires.

The test checks descriptor ranges, ownership transitions, submission, fence
and output readback API. The second frame deliberately has no remaining time.
It must retain its buffers until the fence completes, skip readback and leave
the next frame free to use the same resources. A deadline that expires
during input upload must leave the queue idle. A deadline that expires
after submission must drain before the next successful frame. The pipeline
must reject truncated reflection data and a mismatched address window
before creating a shader.
Generic OpenAGC does not execute shaders. Use the desktop reference test for
pixel accuracy. Its runtime test also covers 4K mapped-arena borrow and
release for S, M and Compact. The graph carries the explicit model quality
key, so Compact is not inferred from S/M layer counts. The layout reserves a
separate final RGB range when graph liveness would otherwise place it over the
decoder input range; the command validator requires separate ownership
transitions for those ranges. The embedded player lazily binds each decoder to a
process-owned OpenAGC device and direct Prospero compute queue. It creates the
matching S, M or Compact graph, model buffer, arena, command buffer and fence on demand,
dispatches both Normal and Fast modes, and keeps CPU ANVIL as the fallback when
the runtime, capability, allocation or dispatch is unavailable. The queue and
all buffers remain owned until a submitted fence is retired. The packaged game
app does not call payload-CRT kernel credential helpers or alter process
credentials. Its `/dev/gc` open is the runtime capability check; inaccessible
GPU access returns to CPU ANVIL. The unqualified payload-only VideoOut patch
path is not linked into the app. This integration has passed host regressions,
and the PS5 and PS5 Pro Linux cross-build and staged package verification
passed in [private build run 53051477910](https://github.com/snapetech-org/pleazyng/actions/runs/53051477910).
Physical PS5 shader output and hardware timing remain unqualified.

The compiler and reflection API come from
[OpenAGC PSBC](https://github.com/OpenAGC/openagc-psbc/tree/7a6974f8d143e6cec561cbc418527604336082d2).
The expected runtime ABI comes from
[OpenAGC](https://github.com/OpenAGC/OpenAGC/tree/3c7e8072f0d7684e930454794fd5c02056946d73).

## Upstream sources

[@bizkut](https://github.com/bizkut) authored the pinned [OpenAGC runtime
revision](https://github.com/OpenAGC/OpenAGC/commit/3c7e8072f0d7684e930454794fd5c02056946d73),
which supplies the AGC runtime and direct Prospero backend used by the player.
Pleazyng independently integrated that API for ANVIL model dispatch and keeps
its own deadline, buffer and CPU-fallback policy. This source does not establish
PS5 hardware qualification or imply direct contribution to or endorsement of
Pleazyng. See [`UPSTREAM_ATTRIBUTION.md`](../UPSTREAM_ATTRIBUTION.md).

[@Andrea-StartIt's research report](https://github.com/sainsaji/EVO-PLAYER-PS5/commit/e2d7e7f97d41188d4a4232a61b854751c7470215) in [@sainsaji's EVO Player project](https://github.com/sainsaji/EVO-PLAYER-PS5) discusses Standard Dolby Vision output on PS5 Pro firmware 13.60. It informs the unresolved HDMI investigation and does not establish a shipped implementation, output signal, or conclusion for future firmware. See [`UPSTREAM_ATTRIBUTION.md`](../UPSTREAM_ATTRIBUTION.md).

[@NihilDigit](https://github.com/NihilDigit) authored the pinned [ANVIL source](https://github.com/NihilDigit/anvil/commit/f701fd9b01b9fbb20822637b5d82cac626079e5f) and [model revision](https://huggingface.co/NihilDigit/anvil/commit/fa97e30f6aabe897bd4f6f82d971ad607f5d61fa), including the D-unet-s-nomv capacity-sweep checkpoint used for ANVIL-Compact. Pleazyng independently adapted and integrated that checkpoint; this attribution does not claim quality equivalence or device performance. See [`UPSTREAM_ATTRIBUTION.md`](../UPSTREAM_ATTRIBUTION.md).
