# Native PS5 parity with the Flutter client

**Status: in progress.** The native homebrew app and the PS5 Linux package are
separate clients. PS5 Linux already runs the Flutter app. This ledger tracks
parity work for the native app. The 30 December 2026 source audit used
Flutter TV at `f8bbe8ca40744b671e19ba60c2775db592fc6f71` as its reference.

The [106 acceptance cases](ps5-parity-cases.md) define the screen and flow checks behind the audit IDs below.

## Controller and screen checks

The native UI kit now draws settings categories, list and action panels and
the Search keyboard in the same stage as Home, posters and detail screens.
Settings opens on Profiles and household. The 16 categories use the Flutter
column positions and share the same row builders with the preview pane.
Highlight a category to preview its current values. Right or Cross enters it.
Left restores category focus. Search above Profiles matches category, row and
description text and takes focus to the original control. Some categories
still open the embedded player or a native activity list. Submitting on the TV keyboard keeps the editor and results together.
Left returns to typing. Right from the results opens the preferred poster
or list view. Triangle opens the system keyboard. Options from results
exposes filters and retry after a source error. A title can compare copies
from loaded catalogs and Home shelves using matching movie or show title
and year, or series and episode coordinates. This is a manual choice.
Watched and favorite updates only propagate to matching provider IDs and
opaque item IDs. No cross-server identity or pixel match is assumed. Onboarding and connection approval can lead directly to the
provider catalog. Check provider discovery, account selection, playback and
Back with real accounts.

The controller fixture in `ps5/tests/hub.cpp` exercises translated Home
reordering, per-profile state, canceled and stale sign-in responses, the
settings focus path, typed searches, retry after an unavailable server, independent resume positions for different copies, held Cross, and standard and 4K Seerr
season payloads. Confirm the full engine with `ps5/tests/controller.sh` on
a prepared build host. A simulated controller run cannot measure input lag,
verify live pairing, prove HDR output or qualify frame pacing.

Settings → Remote and buttons → Change what a button does → Companion remote enables one LAN controller
for the active profile. The native receiver implements Companion v2 discovery,
manual pairing, navigation, search and playback control. Its encrypted pairing
record is separate from provider credentials. Switching accounts replaces the
pairing. Stopping the listener preserves it. The host tests use an independent
Python peer with the cryptography package and a loopback-only test build.
Check actual Flutter phone pairing and reconnection using the matrix in
`ps5/QUALIFICATION.md`. Music Connect v1 accepts an authenticated phone's
queue and lets it pull or control the active PS5 queue. The receiver checks
audio metadata on the console's own servers before issuing a 45-second
ticket. It acknowledges the commit only after observing the selected source
and transport. Server IDs and item keys are portable. Credentials, stream
URLs and local paths stay on the device. A duplicate commit reads a receipt
for the current receiver session, including across a socket reconnect.
Acting as a phone, relay routing and simultaneous controllers are separate flows.

With an authenticated group-capable peer, Triangle on the Now Playing
controls starts or ends group playback. A phone can also invite the PS5.
The follower verifies the catalog, opens paused and estimates the clock
offset before accepting anchors. It corrects drift over 250 ms and leaves
after five seconds without alignment. The group protocol uses a single
frame. A queue too large for that frame can still use Music Connect.
The encrypted Plex, Jellyfin and Emby loopback tests cover both leadership directions, stale
anchors, retired sessions and a changed queue. These tests do not measure speaker
latency or provide sample-accurate synchronization.

Music → Play on and Now Playing → More → Speakers share the TV output
sheet. Cast v2 discovers private IPv4 receivers with DNS-SD or accepts a
manual address. The user confirms the selected endpoint and its TLS
certificate fingerprint on each connection. This is manual trust, without
Google device attestation. The sender launches the Default Media Receiver.
It serves one selected track or video at a time over a temporary LAN HTTP endpoint
restricted to the receiver address and an unpredictable URL. Provider
credentials remain on the PS5. The source must support authenticated HTTPS
byte ranges, a known length and a format the receiver can play directly.
The console must remain running.

Movie and episode details → Play on uses the same picker for direct-play
MP4 and WebM from Plex, Jellyfin and Emby. The selected item keeps the
server's resume point. The parental gate runs before selecting a receiver.
A changed account, profile or parental lock invalidates the selection.
The PS5 sends best-effort progress to the item's Plex timeline or a separate
Jellyfin/Emby playback session. This TV reopens the item at the receiver's
playhead. During playback, L3 → Play on prepares the receiver paused,
then freezes the current source, seeks the receiver and preserves pause
intent. Leaving the picker before approval cancels the connection. The
selected text cues, including external subtitle corrections, are exported
as WebVTT in memory. Bitmap subtitles cannot use the text route.

Automatic quality requests server transcoding for video without a usable
direct file. Choose Transcode on the server when a receiver cannot decode
a direct stream. Plex and Jellyfin/Emby must permit the transcode. The
local relay supports muxed HLS with MPEG-TS segments, with no keys, alternate
renditions or byte-range playlists. Only the selected server's approved path
can supply a segment. Each request is bounded and the playlist is rewritten
to use temporary receiver-only URLs.

Libraries or Music → Resume casting restores the last receiver, position
and pause state after interruption or restart. The encrypted profile record
is checkpointed every 15 seconds during playback. Reconnect checks the
certificate and refreshes server metadata. Reopening the original queue
depends on the current saved queue matching the item at its saved index.
A deliberate stop clears the record. The app does not resume a speaker
without a user action, persist subtitle text or preserve its old LAN URL.

The output sheet reads its width, inset, focus color, row gap and corner
radius from Flutter at integration time. The controller suite runs a local TLS receiver with synthetic bytes. It
exercises audio and video resume, fragmented replies, app launch, buffering, seek, transport and
range requests. The draw-list fixture checks the 530-unit sheet, 44-unit
two-line focus row, text bounds and selected state at three sizes against
the geometry of `mus-07-speakers-1200.png`. Geometry checks do not certify
pixel identity.

For a frame comparison install Pillow and run
`python3 ps5/compare_tv.py /path/to/captures --screen onb-01-welcome-1200.png`.
Use the same filename, pixel dimensions, focus, media fixture, theme, language
and idle animation point as the corresponding Flutter reference. A filename
suffix describes the test case and may differ from the actual PNG dimensions.
Use `--references` for a reference set captured at the target viewport.
Omit `--screen` to check all supplied references. Missing, unreadable,
different-sized or changed frames return a failure and a JSON report.
This compares pixel values only. Preserve capture provenance and run the
controller path separately. The default reference set also contains component
fixtures that need a matching test harness.

Album and playlist rows mark the playing item using the provider account
and item reference. The queue also checks the index for duplicate tracks.
OpenSubsonic album pages include the year, guest artists and a format line
when the playable tracks report a common format.

In Downloads → Download queue, Pause queue lets the current request finish
and stops before dispatching the next one. Resume queue keeps the pending
items and counts. Retry failed reruns the failed sources, applying their
normal limits and checking the provider identity again. It keeps saved copies.
Select a failed source to edit its rule. Changing the rules or leaving the
profile clears the run, including the paused state and retry selection.
A paused queue is held in memory. Unfinished downloads handles interrupted
files independently.

## Host frame differences

PS5 Appearance stores scale, color choices, idle artwork and edge adjustment
per profile and includes them in portable settings backups. Screen fitting
shrinks the TV interface uniformly within the four margins. Video keeps its
normal aspect ratio. Select an edge with the D-pad, press Cross to edit,
use Left or Right for 0.2% steps and press Cross again to finish. Start over
clears all four edges. Circle returns to Appearance.

System uses the default dark console interface. Light, Dark and OLED are
available without an account. Ember, Glacier, Forest, Plum, Paper and Custom
use the current Pleazyng account's lifetime status. Switching profiles or
signing out clears that status. To import a Flutter theme's six colors,
put a schema 1 package named `pleazyng-theme.json` at the root of a USB
drive. Review the palette before saving it. The console keeps its own
typography, navigation and geometry. Custom colors support HSV, opacity
and six- or eight-digit RGB or ARGB hex input.

The artwork screensaver runs only on idle Home, skips hidden libraries
and is suppressed when parental controls are enabled. It rotates recent
library backdrops every 15 seconds. A button press dismisses the image
without opening the title underneath. The connected-profile test exercises
episode alerts. The set-27 render exercises the disabled, unbound state.

On January 1, 2027, the [Mesa comparison](../../ps5/QUALIFICATION.md#music-frame-comparison-without-a-console)
used the native PS5 draw functions and the checked-in Flutter references.
Settings uses a clean controller session, with the TV clock fixed for the test.
Music, download and sign-in fixtures use test data. The displayed Plex QR
uses the Flutter test URL. Production pairing uses the server sign-in session.
Settings and onboarding use 1920×1080. Music, the guide and downloads use 2400×1350.
The guide uses the channels and local clock in the Flutter Live TV test.

The initial strict comparison found **0 exact matches out of 35 tested**. The
remaining 215 reference images, including component and layout variants,
have no corresponding frame in this run. A changed pixel differs in at
least one RGBA channel. Mean absolute RGB error is a fraction of full scale.
The average can conceal missing actions, different content and focus changes.
Companion transitions and authentication flows have separate controller tests.

| Flutter reference | Changed pixels | Mean absolute RGB error |
| --- | ---: | ---: |
| dl-01-queue | 223,818 / 3,240,000 | 0.01046 |
| liv-01-guide | 950,472 / 3,240,000 | 0.01237 |
| mus-02-now-playing | 2,266,661 / 3,240,000 | 0.00699 |
| mus-03-lyrics | 205,053 / 3,240,000 | 0.00415 |
| mus-05-album | 2,309,945 / 3,240,000 | 0.00874 |
| mus-07-speakers | 212,526 / 3,240,000 | 0.00172 |
| mus-09-history | 107,115 / 3,240,000 | 0.00421 |
| onb-01-welcome | 226,029 / 2,073,600 | 0.01058 |
| onb-02-plex-link | 138,139 / 2,073,600 | 0.01574 |
| onb-03-plex-link-expired | 295,426 / 2,073,600 | 0.01254 |
| onb-04-plex-link-error | 76,356 / 2,073,600 | 0.00934 |
| onb-05-finding-servers | 257,419 / 2,073,600 | 0.00983 |
| onb-06-server-picker | 184,868 / 2,073,600 | 0.01634 |
| onb-08-quick-connect | 127,796 / 2,073,600 | 0.00906 |
| onb-10-profiles | 75,308 / 2,073,600 | 0.00908 |
| onb-11-pin | 594,404 / 2,073,600 | 0.00689 |
| onb-12-pin-wrong | 595,247 / 2,073,600 | 0.00730 |
| set-01-root-profiles | 90,209 / 2,073,600 | 0.01221 |
| set-04-playback | 137,604 / 2,073,600 | 0.01340 |
| set-04-sound-output | 103,336 / 2,073,600 | 0.01387 |
| set-05-playback-video | 596,256 / 2,073,600 | 0.03767 |
| set-06-audio-subs | 199,527 / 2,073,600 | 0.01524 |
| set-07-subtitle-style | 399,121 / 2,073,600 | 0.02438 |
| set-09-home-sidebar | 198,874 / 2,073,600 | 0.02008 |
| set-10-appearance | 148,137 / 2,073,600 | 0.01826 |
| set-14-language | 147,457 / 2,073,600 | 0.01432 |
| set-15-remote-buttons | 74,821 / 2,073,600 | 0.00972 |
| set-16-live-tv | 240,794 / 2,073,600 | 0.01278 |
| set-20-downloads | 281,750 / 2,073,600 | 0.02117 |
| set-21-services | 205,467 / 2,073,600 | 0.01538 |
| set-25-parental | 338,993 / 2,073,600 | 0.01851 |
| set-27-notifications | 149,048 / 2,073,600 | 0.04356 |
| set-28-system | 269,143 / 2,073,600 | 0.01736 |
| set-31-help | 279,469 / 2,073,600 | 0.02633 |
| set-34-about | 377,462 / 2,073,600 | 0.02528 |

A January 1 focused rerender used the pinned Inter Bold face for heavy product
headings and PNGs rasterized from Pleazyng's existing Ng music glyph paths for
the Now Playing and album controls. The native host harness compiled and
rendered seven selected frames; **0 of 7 matched exactly**. The table below
records the changed frames and keeps this subset separate from the initial
35-state results above.

| Flutter reference | Changed pixels | Mean absolute RGB error |
| --- | ---: | ---: |
| mus-02-now-playing | 2,266,416 / 3,240,000 | 0.00633 |
| mus-03-lyrics | 205,195 / 3,240,000 | 0.00416 |
| mus-05-album | 2,306,575 / 3,240,000 | 0.00861 |

The focused pass reduced the Now Playing error from 0.00699 to 0.00633 and the
album error from 0.00874 to 0.00861. Lyrics changed from 0.00415 to 0.00416.
These results are automated Mesa host renders, not PS5 console captures.

A subsequent January 1 run added three Appearance fixtures. The strict
result is **0 of 38 exact**, with 212 of 250 references still unpaired.
Mean RGB error across the original 35 cases, weighted equally by screen,
went from 0.01469 to 0.01299 on the same host. The native editor opens
from Appearance. The Flutter custom editor fixture highlights Servers and
connections. Video and HDR keeps the actual decoder preference and offers
advanced settings in place of automatic display resolution switching.
The Notifications comparison uses the profile-unavailable state in both
apps. The earlier run used an active PS5 profile.

| Flutter reference | Changed pixels | Mean absolute RGB error |
| --- | ---: | ---: |
| set-05-playback-video | 120,484 / 2,073,600 | 0.01655 |
| set-10-appearance | 132,891 / 2,073,600 | 0.01379 |
| set-11-theme | 220,352 / 2,073,600 | 0.01976 |
| set-12-custom-theme | 369,265 / 2,073,600 | 0.02090 |
| set-13-screen-fit | 400,257 / 2,073,600 | 0.00727 |
| set-27-notifications | 80,705 / 2,073,600 | 0.01065 |

The settings sidebar now uses the same 17 glyphs as Flutter. In matched
host runs the playback frame's mean RGB error fell from 0.02349 to
0.01340, Remote and buttons from 0.02825 to 0.00972, and Appearance from
0.02565 to 0.01826. The first guide comparison measured 0.07769, including
the missing toolbar, program controls and different grid origin. The same
fixture now measures 0.01237. These figures use the entire frame, including
the large dark background.

### Differences visible in the current frames

| Screen group | What still differs |
| --- | --- |
| Sign-in | Plex account captions and the server summary omit library counts and connection state when the provider returns only a name. QR alignment, text and focus outlines differ. |
| Profile picker | Avatar lettering, lock badges, PIN feedback and the profile subtitle use the local profile model. The reference includes server roles. |
| Playback, video and HDR | Playback opens on the same ten rows. Version selection is scoped to editions returned by the current provider. Other servers still require Compare sources. Decoder, HDR and motion choices depend on the player. |
| Audio and subtitles | PS5 has a separate Advanced row. The sample uses the controller font atlas, horizontal gradients and preset sizes. Flutter has additional outline, background, sizing and position controls. |
| Appearance, Home and remote | The number and order of poster, navigation, display and shortcut controls differ. Button assignment currently covers the four Home commands. |
| Services and accounts | Hardcover accepts a token and opens its own menu. Flutter’s disconnected test state has a dimmed row. |
| Live TV, Downloads and parental controls | The guide has the TV toolbar, watch and recording actions. Program text and clipped tiles still differ. Channel management, queue controls and rating locks use different groups and defaults. |
| Language and notifications | Show clock is under Advanced. The active PS5 profile can enable episode checks. The unbound Flutter notification fixture shows a disabled switch. |
| System, Help and About | Backup, troubleshooting, license and platform diagnostics have additional rows and different text. |
| Music and transfers | The album backdrop, glyphs, action buttons and transfer filters still differ. |

The strict exit code is useful for acceptance. The HTML review keeps the
unscaled inputs so a reviewer can distinguish layout changes from font,
test-state and artwork differences. Dynamic playback and live service
behaviour must be checked independently of these static states.

## Regression coverage for the December audit

| Audit IDs | Implemented path | Remaining acceptance work |
| --- | --- | --- |
| F01–F10, X05 | Hub panels, controller tap and hold, language-independent route dispatch, Flutter category check, exact frame comparison | Match the complete set of screens and state transitions, including overlays, under device input. Compare typography, spacing and motion with equivalent frames. |
| F04–F06 | Sidebar selection follows the active library or its collapsed server group. Reselect a nested destination to reopen its root. Cancelling Search restores the previous section. Library tabs remember the selected provider ID and fall back to a nearby position. | Verify real controller repeat and release timing, hidden-library changes, mixed-language labels and profile switching during refresh. |
| A01, A06 | The native Welcome screen uses the TV list, focus-dependent next steps and privacy link. Files, music, podcasts, Live TV, games and private connections are available from first run. Direct Plex connections validate a server ID and check access before saving. | Compare physical captures, focus timing, LAN discovery and household selection. The PS5 flow supports one direct HTTPS Plex origin per profile. |
| A07 | The Plex sign-in page follows the TV code and QR layout. The current provider PIN and client ID form one approval URL. The controller test checks the QR modules and cancellation, focus, retry and expiry. | Scan from a phone, verify approval with a real account and compare console captures. Network settings and full server discovery remain open. |
| A01–A07, S01, S11 | Startup profile chooser, PIN checks, profile-scoped data and recovery, sign-in cancellation | Test real household switching and different accounts of the same provider. Check legacy downloads and reconcile recent history. |
| B01–B06, H02–H03, T02, V04 | Search, recent queries, manual copy choice, focused Home actions, bulk watched updates, loaded episode browser | Check larger catalogs, interruptions, partial permissions, conflicting records, cross-device progress and unavailable episodes. Metadata matches only suggest copies. |
| B04, B07 | Video library tabs, independent recent and rating shelves, scoped search, genres, collection contents and playlist order for Plex, Jellyfin and Emby. Playlists on Jellyfin and Emby use the user’s server-wide list. | Verify mixed sections, very large lists and restricted accounts on real servers. Personalized recommendation hubs, sharing and folder-wide playback remain separate work. |
| H04, H08 | Separate poster grids, long-press removal with cancel and undo, search, known year sorting and comparison or voting via Options. | Verify against service memberships, richer ballot layouts and cold starts before poster metadata loads. |
| T05 | Account-scoped Seerr inbox, name and artwork lookup, paged status and format filtering, book discovery and requests, owner-checked withdrawal. | Exercise live server variants, denied permissions, expired sessions, book format availability and matching an available title to a connected library by identifier. |
| T06 | Standard and 4K requests with season and destination selection | Verify actual server response, denied permission, pending duplicates, approval and later availability. |
| S00, S03–S05, S07 | Settings categories, player-backed audio, subtitle and playback options, profile-specific sidebar and Home shortcuts | Verify live player defaults, stream-specific overrides, accessibility, firmware behavior and recovery. |
| H04, D01–D02, G01 | Watchlist type and known watch state, download folder filters, pending automatic transfer snapshot, recent and favorite remote games | Compare service watchlists, offline reconciliation, interrupted transfers, quality and on-device streaming controls. |
| L01, L02, L04 | Two-hour Jellyfin and Emby guide with channel paging, program selection, schedule search, favorites and day navigation. Single and series recording rules include padding, episode, time, channel and retention options. | Verify time zones, conflicts and changing listings against real tuners. Check separate IPTV and Xtream guide, replay and timeshift flows. |
| M05, M06 | Podcast directory search and lookup, subscription previews, OPML import and export, profile-scoped show names, episode search, notes, paging and playback from a resume point. | Test on a console with a USB drive and live directory. Authenticated feeds, archive traversal beyond the returned feed, transcript synchronization and cross-service episode progress remain open. |
| M04 | The full-screen visualizer reads peak and RMS levels from decoded PCM after equalization and software volume. Six built-in scenes support manual selection, lock, shuffle, interval, reduced motion and profile preferences. Track map uses recent measured levels. | External preset packs, the full-track loudness profile, scene-by-scene frame comparisons and sustained playback cost are still open. |
| M02 | Music playback uses the TV art and lyric layouts, with a seek bar, transport, queue editing, reversible shuffle, repeat and per-track lyric timing. Music sleep choices match the TV player and timed sleep follows queue transitions. Local text and LRC, Plex lyric streams and Jellyfin timed lines are supported. | Compare both music frames, per-track queue artwork, focus transitions and gaps between songs on a console. Check album art and metadata coverage with live servers. |
| M02, M03 | TV History records separate listens, including repeat-one. It supports date captions, play counts, Most played, replay, queue and playlist actions, local clear confirmation, and paged Everywhere history for verified Plex server owners. The local log retains 1,500 entries per profile. | Compare dates and art with the reference device. Qualify the Plex Home owner with live data. Check artwork fallback on missing covers. Non-owner Plex server history remains open. |
| M02, M03, G05 | Companion history exchange v1 with the paired Jellyfin, Emby or verified Plex Home user. The signed-in Plex UUID must match the authenticated peer. Each known music server has a separate scope. Direct Plex has no cloud identity. History → More pulls time-ordered pages of up to eight listens. The phone can independently pull the PS5 log. A repeated occurrence keeps the greater listened time and completion flag. The PS5 validates audio IDs before applying a pull. | Check both directions with real phones, time changes, missing tracks, server timeouts and profile changes. Legacy entries without occurrence IDs stay local. Verify timing around very short seeks. |
| M02, M03, G05 | Music Connect over the paired LAN channel. Queue state, prepare, commit, cancel, freeze, resume, queue edits, playback, sleep and decoded volume controls. Up to 4,096 occurrences and 4 MiB over the wire. Host tests exercise a 4,096-track encrypted transfer and lost sessions. | Test real phone push and pull, console seeks, latency and queue transitions. Transfers require the paired Jellyfin, Emby or Plex account. Local files, OpenSubsonic, radio continuation, mixed backends, cloud relay and PS5-initiated connections are outside this receiver. |
| G05 | Profile-scoped Companion v2 LAN receiver, remote navigation and media controls. | Test discovery and pairing with real phones, permission changes, lost connections and the separate deep-link journey. |
| H04, B07, M01–M03 | Plex Discover and Trakt watchlists with optional encrypted profile sign-in and token renewal, automatic device polling and Trakt search membership checks, explicit service search from title pages, separate server favorites, Plex and Jellyfin-family playlist creation, additions, cross-page moves and removals by entry ID after rechecking the server order, music sections, album queues and local playlist management. | Check live service pairing, catalog variants, paging during concurrent edits, token expiry, remote permissions and provider-specific artist data. Third-party streaming music subscriptions and complete cross-service matching remain open. |
| D01–D03 | Per-profile download roots, file-linked progress for new server downloads, resumable original files with a strong server validator, server snapshot comparison, sequential batch sync that resumes after conflict review, retry or skipping an item, revalidation before overwrite, account matching, retry and concurrent playback protection. | Verify Plex timeline and Jellyfin-family stop reports on live services. Existing files lack a reliable source link. Servers can still change between the last check and the write. Cross-device download management, downloads without a strong validator and non-library enclosure resume remain open. |
| G01–G02 | Per-profile host pairing directory and controller settings, bitrate requests wired to both direct clients, separate suspension and floating-pane editing shortcuts, neutral input and held-button suppression, per-button mapping, stick and trigger exchange, dead zones, camera sensitivity and direct feedback controls. | Measure negotiated rate and latency with real hosts. Exercise motion, touch, reconnects, rumble, trigger effects and host-side input profiles. |
| V02, V07, V09 | L3 OSD, paused timestamp-based frame stepping, profile bookmarks, A/B loop, playback position, sleep timer, audio and subtitle offsets, decoded volume boost, per-profile ten-band PCM equalizer with preamp and headroom compensation, a separate 32-band parametric editor with peak and shelf filters and profile backups, pitch-preserving PCM speed control, renderer zoom, dialogue navigation, two-point external subtitle correction, cue text and timing edits, undo/redo, version history, USB SRT export and attachment of saved versions to Plex, Jellyfin and Emby. | Test A/V sync, decoder throughput at high rates, exports and the HDMI receiver on hardware. Check reverse seeks across long GOPs and audio resumption on hardware. Speech translation, group audio correction and shader workflows remain open. |
| F04, B04, M03 | Library tabs follow the Flutter settle interval, type size, padding and selected indicator. The music client handles OpenSubsonic API keys and salted username/password sign-in, library and radio queries, playlist editing and server-wide visibility. Jellyfin and Emby support session discovery, play, queue and current-track transfer with playback confirmation. Plex music supports received playlists, whole-invitation decisions and owner-verified individual grants and revocation. | Check rapid focus movement on real controllers, verify direct OpenSubsonic playback against authenticated servers and compare actual reference frames. Verify sharing with a real Plex Home administrator, restricted member and second server. Validate phone pairing on hardware. Verify group audio alignment across real outputs. Check both direct LAN Cast and transfer through the paired phone. |
| F01, D01, M02, V09 | Download actions above a full-width list, live queue progress, separate local playlist actions and track list, full-height More drawer with automatic advance and aspect controls. The drawer reads its width, fill and dimming from Flutter. It uses the TV grouping, switch, glyphs and choice lists, a 250 ms entry with reduced motion support, conditional speed and next-episode rows, and a scrolling Advanced list with track, chapter, information and statistics actions. The host draw-list test checks focus and glyph bounds in English, French and German at all three text sizes. | Compare to the matching Flutter states with identical assets, including artwork, fonts, focus transitions and service-specific choices. The layouts and control sets still differ. |
| V10, L07, X06 | Host-side checks only in this change set | Collect console captures, HDMI observations, input latency, sustained frame pacing and simultaneous stream measurements. |

The table identifies changed paths. It does not certify an audit ID as complete.
The journeys below also cover remaining work outside those paths.

## Completion rule

A native route is not complete just because it appears in the controller
sidebar. Each shared Flutter workflow needs equivalent user actions, state and
persistence, supported provider behavior, useful failure and cancellation
handling, privacy boundaries, and automated coverage. Hardware-dependent
output, throughput, and controller claims also need console evidence. Keep
platform-specific features out of the shared parity target when the Flutter
feature depends on a service that cannot run on PS5; document the reason and
the nearest supported workflow.

## Current evidence and known gaps

The Flutter target areas come from the current feature list in
[`README.md`](../../README.md#features), TV rail in
[`ng_rail_entries.dart`](../../lib/ng/tv/shell/ng_rail_entries.dart), and
navigation in [`navigation_tabs.dart`](../../lib/navigation/navigation_tabs.dart).
Native behavior is described in [PS5 guidance](ps5.md),
[controller qualification](../../ps5/QUALIFICATION.md), and implemented under
[`ps5/native`](../../ps5/native). Existing route coverage is broad; the feature
set has not been audited end to end against Flutter behavior.

| Flutter workflow | Native PS5 evidence | Parity state |
| --- | --- | --- |
| Interface language | The native Hub and the embedded player's shared TV UI, settings rows and static RML page text use the same 37 locale catalogs for exact, unambiguous strings. The persisted language selector uses locale endonyms; dynamic media titles and provider-supplied text remain unchanged. Missing and ambiguous translations fall back to English. | Static native UI is covered where the catalogs contain one matching translation. Catalog-missing or ambiguous phrases and device-level language acceptance remain open. |
| Home, navigation, profiles, startup and reconnect | Native rail, shelves, focus, saved layout and startup routes are documented in [PS5 guidance](ps5.md). Local profile names, optional PINs, active-profile persistence, separate saved picks and Watchlists, profile-scoped Find Next filters and decision history, portable Hub and embedded-player preferences, and Plex/Jellyfin/Emby connection snapshots are implemented. Provider records use console-local AES-GCM storage; legacy files are claimed by the first profile that loads them, provider state rebinds on profile changes, pending sign-ins are cancelled during rebind, and deleting a profile purges its encrypted records. Existing installations migrate portable preferences and legacy Find Next state to the active profile; new profiles start with native, player and discovery defaults. Skip undo survives profile switches, restart and reopening Find Next. | One connection per provider is supported for each profile. Plex Home member switching, multiple connections to the same provider, notifications outside Home, ownership of shared media files, broader reconnect behavior, and device acceptance remain open. |
| Libraries, details, search, filters, collections and playlists | Native browse, detail, library and discovery modules are present. Recent searches are trimmed, validated, limited to 20 entries and 256 UTF-16 code units per query, and stored with the active local profile across restart; add, repeat, remove and clear paths have host regression coverage. | Options supports a filtered selection of loaded videos, serial watched writes, partial failure retry, and season groups for a single show folder. Next-page and retry actions preserve sort and filters. Selection across pages, unloaded seasons, full library tabs, cross-source identity and server-side filtering remain open. |
| Find your next, saved picks and Explore | Native deck, picks, catalog and Seerr routes exist. Saved picks, Watchlist, discovery filters and decision history are stored per local profile. A one-time migration moves legacy discovery state to the active profile. Skip undo is reconstructed from saved decisions after profile switches and restart, and remains available when Find Next is reopened. Failed history restore, skip undo, filter changes and clearing skipped titles roll back in-memory state. | Full Flutter workflow, provider actions and offline recovery comparison remain open. |
| Media sources, books, comics, magazines, photos and downloads | Native local/USB, remote catalog, reader, gallery, manual download and automatic download modules exist. | The current guide documents reader limits and unsupported encrypted/large archive cases. Compare every Flutter source, format, sync and conversion workflow. |
| Video playback, subtitles, Dolby Vision/FEL and motion | The EVO player has native settings, FEL reconstruction, ANVIL modes and playback diagnostics. Its subtitle picker handles embedded, downloaded and sidecar tracks, manual delay and scale, and audio-activity Auto-Sync for local files. | Continue comparing track actions, external subtitle workflows and correction persistence. Local speech recognition, translation and generated transcript review remain open. Verify subtitle attachment permissions and server refresh behavior on live servers. The external-transmitter bench route is separate. The native Sony OS driver binds the onboard HDMI path on supported firmware. Physical signal qualification remains open. |
| Music and podcasts | Native music queues, playlists, local/server albums and podcast feeds are present. | Compare the Flutter music services, discovery, metadata, effects, sharing, queue and offline workflows. |
| Live TV, IPTV, DVR and watch together | Native provider, guide, recording and room workflows are present. Per-channel PIN locks are persisted for IPTV, Xtream, Jellyfin and Emby; the provider player gates direct channel activation and Hub routes gate Multiview, saved picks and Watch Together. | Compare remaining feature behavior, provider coverage and recovery; qualify audio timing and console playback. |
| Games and remote play | Native Steam and Sunshine clients and embedded Multiview are present. | Compare the Flutter game library, ROMM, Steam, input, configuration and diagnostics workflows; record platform-specific exclusions. |
| Settings, integrations, accessibility, localization and account | Native appearance, playback, startup, per-channel parental locks, connectors, account, Help/About, persisted Default/Large/Larger text size across native Hub and embedded-player menus, motion/contrast controls, stronger poster focus outline, system/12-hour/24-hour clock formats, read-only connection checks for configured catalog sources, local activity log and current/previous-run problem reports are present. A confirmed reset restores native Hub and embedded-player preferences while preserving sign-ins, parental controls and personal media data. Versioned USB backup/restore now includes portable Hub and embedded-player presentation, playback, subtitle and audio preferences, validates the full file before applying it, and preserves compatibility with older Hub-only backups. | App localization and cloud sync for embedded-player preferences remain open. Player server/listener setup stays local to the console. The TV remote editor is in scope. Native remapping currently covers four Home commands. Player, game and general shortcuts are separate. Parental playback and channel locks still need console acceptance. |

This matrix records known evidence, not a parity pass. Replace a row's open
status only after comparing its Flutter implementation, native behavior and
tests. Keep device-only qualifications in the console acceptance section of
[`ps5.md`](ps5.md) and the playback measurements in
[`QUALIFICATION.md`](../../ps5/QUALIFICATION.md).

### Confirmed gaps from the first source audit

- **Profiles:** The native Hub has a console-local profile registry with
  optional four-digit PIN verification, private storage, and per-profile saved
  picks, Watchlists, portable Hub preferences, embedded-player preferences and
  one Plex, Jellyfin and Emby connection snapshot each. Provider tokens and
  server settings are stored in console-local AES-GCM records. Legacy provider
  files are claimed by the first profile that loads them and migrated; switching
  profiles rebinds the provider registry and invalidates pending sign-ins;
  deleting a profile removes its encrypted provider records and any claimed
  legacy file. Parental controls remain console-wide. Multiple connections per
  provider, Plex Home member switching and ownership
  of downloaded files and player recents are still open. PIN-protected active
  profiles require selection on startup. Other profiles can opt into the
  chooser through the Profiles screen.

- **Settings:** Flutter TV has 16 settings categories in
  [`ng_settings.dart`](../../lib/ng/tv/settings/ng_settings.dart). The native
  menu follows that order. Search and previews project only category rows.
  They discard row callbacks and avoid starting the Home feed. Navigation
  tests check all 16 previews for changes to the generation and history.
  Home and sidebar controls include placement under
  More. Audio and subtitles and Playback behavior edit the active embedded
  player preferences through the validated settings interface.
  Playback uses the TV skip intervals from 5 through 120 seconds. The
  initial video steps are 30 seconds ahead and 10 seconds back. Live
  streams keep their seek guard. Music keeps its original interval.
  The intro switch changes only intro markers. Choosing Intros and credits
  under Advanced → Playback behavior resets both to the combined preference.
  Accessibility exposes persisted Default/Large/Larger text size, reduce-motion,
  contrast and stronger focus outline controls. Text size is applied through the
  embedded player's shared UI text primitives. Appearance exposes persisted
  system, 12-hour and 24-hour clock formats. Settings backup exports and restores
  a versioned set of portable native Hub and embedded-player presentation,
  playback, subtitle and audio preferences on USB, validating all fields before
  changing settings and excluding credentials, parental controls, network
  listeners, history, subscriptions and saved media. Older Hub-only backups
  remain readable and leave embedded-player preferences unchanged. Cloud sync
  remains open. The same 37 catalogs now cover matching native Hub, embedded
  player UI-kit, settings-row labels and static RML page copy. Dynamic media
  titles and provider text bypass translation; catalog-missing or ambiguous
  strings remain open. Home can show a profile-specific episode notice after a
  successful baseline. Every 30 minutes while Home is active, the console
  checks up to 100 recent episodes in each discovered TV or mixed library
  on Plex, Jellyfin and Emby. Each profile, account and library gets a quiet
  first scan. Later scans fetch paged watch history for previously known
  series with new episodes. Home queues an alert only if a new episode is
  the earliest unwatched one in season and episode order. Ambiguous ties
  are suppressed. A failed history request, an account change or an incomplete
  scan leaves that library's prior snapshot intact. The vault stores opaque
  series and episode keys. Checks run on Home, with limits of 256 library
  sources, 256 pages per series and 100 queued notices.
  Home button swaps and resets are available from Remote
  and buttons. Shortcuts outside Home still need comparison. The native Help
  pages cover controller basics, playback diagnostics, recent local activity
  and problem reports. The activity viewer reapplies the embedded player's
  credential redactor to older log lines. Problem reports can be reviewed from
  a same-network phone page or saved locally for the current or previous run;
  report sharing stays user-directed.
  Connectors can issue a read-only first-page catalog request for each
  configured source and report a bounded available/unavailable result. Back
  navigation fences late responses, and retry starts a fresh check. About
  provides the packaged privacy policy, licenses and project notices along
  with application/player identity, diagnostic privacy and the Dolby Vision
  limitation. Settings reset restores Hub and embedded-player preferences behind
  an explicit confirmation while preserving sign-ins, personal media data and
  parental controls.
- **File and book sources:** Flutter lists SMB, NFS, FTP, SFTP, WebDAV,
  Nextcloud, S3-compatible and Google Drive/OneDrive/Dropbox sources plus public
  library integrations. Native guidance covers console/USB files and remote
  Jellyfin, Komga, BookOrbit, OPDS and Audiobookshelf libraries; no native
  adapters for the other source families were found.
- **Subtitle tools:** Flutter exposes local speech recognition, translation,
  cue synchronization, review, revision history and supported server
  attachment. The native player already has embedded, downloaded and sidecar
  track selection, dialogue navigation, two-point timing correction, USB
  export of corrected external cues and local-file Auto-Sync that
  compares subtitle timing with audio-derived speech activity. Auto-Sync does
  not recognize or translate speech. L3 → Advanced → Subtitle editor lets
  you change the text and timing of an external cue, undo or redo up to 100
  changes and save up to 20 corrected SRT versions per profile and title.
  Left and Right choose a line or version, or adjust timing by 0.1 s. Press
  Cross twice to restore or delete a version. Restoring applies the saved
  timing once. The editor never writes back to the original source file.
  The loader rejects files over 8 MiB or 8,192 cues. On a supported server
  video, select a version and choose Attach saved version to server. Check
  language, forced and hearing-impaired flags before confirming. The upload
  uses the selected saved copy, so unsaved changes stay on the console. A
  permission failure preserves the local version. A missing response does
  not trigger an automatic retry. Review of generated transcripts and
  translation are still open.
- **Games:** Flutter TV includes the Games library and its settings. The native
  entry exposes Steam and Sunshine streaming. The RomM catalog and server sessions remain outstanding.
- **Saved picks:** native picks and Watchlist are separate per-profile lists.
  Discovery family, familiarity and decision history also follow the active
  profile, with a one-time migration from the legacy library file. The Circle
  skip-undo stack is reconstructed from saved decisions after profile switches
  and restart, and remains available when Find Next is reopened. Storage-failure
  tests confirm that failed pick saves restore the old list and do not leave a
  partial profile-scoped mutation. Find Next history restore, skip undo, filter
  changes and clearing skipped titles roll back their in-memory state when
  persistence fails. Provider action, offline recovery and Flutter workflow
  comparisons remain open.
- **Music:** native PS5 supports local/server albums, playlists, queues and
  playback. OpenSubsonic supports an API key or username/password with optional encrypted profile storage, artist and album search,
  a paged artist index, alphabetical and recent albums, songs, editable playlists, server-wide sharing, favorites
  and similar-song stations. Jellyfin and Emby can generate Instant Mix
  from a track. Plex supports track stations, server-authored stations and
  sonically similar tracks. Preview the result before appending, playing,
  shuffling or saving it. Station requests recheck account ownership and
  reject cross-library Plex responses. Jellyfin and Emby support current-track handoff
  to a controllable session for the same user. Plex music libraries support
  accepted playlists, account invitations and owner-managed grants. Verify
  Plex Home roles and actual delivery against live accounts. Verify OpenSubsonic password sign-in on older servers.
  On a paired Android phone or iPhone, open the remote playback tab, choose
  Play on or press Square on the PS5 Now Playing controls while the paired
  mobile remote is in the foreground. Select the Cast entry for the paired device. The phone chooses
  the receiver and takes the PS5 queue through Music Connect before selecting
  Cast. Canceling the chooser leaves the source alone. A failed Cast switch
  after handoff can leave the queue on the phone. The PS5 also has its own Cast v2 sender for direct LAN playback without a phone.
  The PS5 renderer reads the Flutter music layout constants during integration.
  Host draw tests check cover art, independent queue thumbnails, play
  button and seek geometry. Visible queue and history rows request small
  provider images and release them when scrolled out of view. A same-album
  fallback requires matching artist and album. Check live artwork coverage
  and compare equivalent frames before claiming a pixel match.
  The [offscreen music test](../../ps5/QUALIFICATION.md#music-frame-comparison-without-a-console)
  compares Now Playing, Lyrics, Play on and History against the Flutter reference images.
  Add `--guide` for Live TV. Pass `--panels` to include the profile settings, album and download queue
  fixtures. Add `--onboarding` for ten welcome, sign-in, server and profile states.
  Use `--settings-controller` with the host controller for the other Settings categories.
  Album and folder actions now follow the shared Play, Shuffle, Download and
  More layout; queue and playlist actions live under More. The pinned host
  comparison renders these controls but still reports pixel differences in
  typography, cover processing, gradients and other screen details. This is
  automated host-renderer evidence, not physical-console qualification.
  The comparison returns a failure on any pixel difference.
- **Service lists** in Settings and Watchlist sources include Simkl, AniList,
  MyAnimeList, MDBList and Hardcover. Simkl and MDBList support device authorization.
  MyAnimeList uses the first-party code broker with a device-generated PKCE
  verifier. AniList uses a user-selected HTTPS relay. The manual token path
  remains available for all five. Renewable tokens rotate in the profile
  vault only after Remember sign-in. List reads retry once after renewal.
  Mutations are never automatically replayed. The four video services offer
  title search, add and remove. Simkl, AniList and MyAnimeList support
  viewing status updates. Hardcover loads reading statuses from the account
  and can change or delete an entry. Search shows up to 30 matches.
- **Playback reporting** is opt-in for each linked service. Trakt, Simkl and
  MDBList receive start, pause, resume and stop events for matched Plex,
  Jellyfin and Emby videos. The player reads external IDs from the HTTPS
  server, using series metadata for episodes. Live, music, local and
  no-history playback are excluded. AniList and MyAnimeList check existing
  progress before updating explicitly identified films or first-season
  episodes at 90% completion. Later anime seasons need mapping data. No
  title-only matches or durable retries. Disconnecting, switching profiles
  or changing server accounts invalidates outstanding work. Tests use
  simulated responses. A confirmed Cast move keeps the reporting session
  and starts sampling the receiver position. A separate receiver playback
  and a different local movie can have independent playheads. Private
  transfers skip reporting and resume checkpoints. Automatic mapping,
  queued retries and offline reporting still differ from the Flutter app.
- **Audio and subtitles** separates language, style, channel, passthrough and
  music preferences. Night mode uses linked gain across the 48 kHz PCM mix
  and skips the bitstream path. Each profile can order up to 12 of the 30 languages
  understood by the player. The list is portable and applies to language
  ranking for embedded, online and sidecar subtitles. Existing manual
  selections and loaded sidecars retain priority. Clearing the list restores
  the embedded player's default language handling.
- **Subscription playback** uses the authorized player's audio output. Under
  Music → Apple Music, pair an iPhone through the companion remote and enable
  the music button on that phone. Access ends on disconnect. The phone searches
  MusicKit and accepts only a selection from the latest result set. Controls
  belong to the queue started through that session. Music → Spotify Connect
  accepts a temporary Spotify Premium user access token with
  `user-read-playback-state` and `user-modify-playback-state`. Select an
  available player, search and play, pause, resume or skip tracks. The token
  stays in memory until expiry, disconnect, profile change or exit. Neither
  path downloads subscription tracks or decodes them on PS5.
- **Music → Music services** uses the same 13 catalog entries as
  `lib/services/external_access_directory.dart`. Select a service to browse or
  enter an artist, album or track before choosing the service. The generated
  QR contains only the HTTPS provider URL and the search. The region defaults
  to CA for this visit. Changing it adjusts the Apple Music and Amazon Music
  destinations. Scan on a phone to sign in, browse or play with the provider.
  This directory is separate from Spotify Connect and the paired iPhone player.
- **Collections and transfers** use separate layouts. OpenSubsonic albums,
  playlists and stations use a two-column action grid and a scrollable track
  list. The play queue keeps single-column controls. The cover request is
  profile-scoped. A missing image leaves a music glyph. Duration totals require
  timing for every track. The transfer list uses available server covers,
  active progress and queue position. The Downloads browser totals the
  recognized files in the open folder and shows the size of each file.
- **Media conversion:** Flutter's local conversion/remux workflow is described
  as desktop-only in the README, so it is recorded as a platform exclusion
  until a PS5-native use case and output contract are defined.

These findings describe the source review. The embedded player may expose
additional behavior. Before implementing a row, inspect the generated EVO
player UI and the native provider surface, then add a behavioral regression
case. Keep platform exclusions explicit instead of calling a different route
equivalent.

### Carry-over from the PS5 build report

| Area | Current evidence | Exit condition |
| --- | --- | --- |
| ANVIL Fast | The 4K CPU path keeps full-resolution motion search. It starts with a 240 × 144 padded model input, halves both inference dimensions after an overrun (down to 64 × 48 after padding), and restores one step after 120 timely corrections. In a host run of 7,200 intervals per model, S applied 6,658 corrections at 20.65 ms mean (83 deadline stops, 459 recovery skips, 112 late midpoints); M applied 6,934 at 19.30 ms mean (22 stops, 244 skips, 35 late). The Linux OpenGL test now checks every 240 × 144 GPU feature against the CPU graph: on 2026-12-29, RX 9070 XT measured S 1.65 ms and M 4.18 ms; RX 7900 XT measured S 1.44 ms and M 2.74 ms. These host results do not qualify console cadence or PS5 OpenAGC execution. | Measure adaptive model size, deadline misses, applied corrections and playback cadence on PS5 and PS5 Pro under sustained load. |
| ANVIL full resolution | The embedded player attaches per-decoder descriptors to a process-owned OpenAGC runtime and direct Prospero compute queue. Normal and Fast modes lazily allocate matching model and graph storage, dispatch through a fenced command buffer, and retain the CPU path when runtime support, allocation or dispatch is unavailable. Pleazyng's pinned-source build installs one process-wide pthread compatibility mutex for OpenAGC's memory and Prospero-driver VM calls. The packaged game app excludes payload-only kernel credential helpers and the unqualified VideoOut patch path, leaves launch credentials unchanged, and uses `/dev/gc` access as the runtime GPU check. The exact-source cross-build passed. Generic OpenAGC still does not execute shaders, and no PS5 shader output has been captured. On 2026-12-29, host OpenGL 4K graph checks measured S/M at 93.34/166.30 ms on RX 9070 XT and 83.79/128.82 ms on RX 7900 XT. | Compare device output against the CPU reference and qualify memory use, decoder concurrency and sustained frame deadlines on both consoles. |
| Four-pane multiview | The latest rebased controller run submitted 144/144 pictures in each pane for 4K AVC, HEVC Main10 and mixed-format cases, with zero drops. Several ordinary HEVC Main10 and one mixed-format pane missed the six-second span target under host load. The deliberate blocked-upload case retained all 144 pictures per pane and reported the injected long gaps as timing misses. A previous 28,800-frame run also had no drops and two slow panes. | Extend the real-time run to sustained playback and confirm decoder choice, cadence and audio sync on PS5 and PS5 Pro. |
| Profile 7 FEL | All six reconstruction fixtures passed in the report. The current host decode-to-sequence harness matched all 24 synthetic base/enhancement frame IDs, timestamps, FEL compositions and virtual flips; an unmarked negative fixture was rejected. The downloaded package provenance still says `cross-build only` and `console_tested: false`. | Play and recover Profile 7 FEL on PS5 and PS5 Pro, with layer-use and output diagnostics recorded. |
| Dolby Vision HDMI | The embedded player includes a Sony OS display owner, ICC transport, generation fencing, receiver-managed TV-led metadata and first-scanout priming. Driver binding, transport availability and frame presentation are separate states. | Verify the active mode, captured HDMI signal and sink response during playback and compatibility recovery on PS5 and PS5 Pro. |
| Native-client parity | The route inventory above is not a behavioral parity pass. Shared settings, providers, subtitle tools, game catalog and save workflows, and other feature areas remain open. | Complete the workflow matrix against the same Flutter revision, with behavior and persistence tests for each shared workflow and explicit platform exclusions. |

The package retrieved from the successful PS5 workflow is retained as a local
deliverable, but its provenance is cross-build-only. Do not use package
integrity, host shader results, or a passing no-drop test as evidence for any
console-only exit condition in this table.

### Native Dolby Vision HDMI implementation and hardware qualification

The [Hub](../../ps5/native/hub.hpp) installs the [Sony OS driver](../../ps5/native/dv_sony_driver.hpp).
It binds a VideoOut display owner and starts the ICC transport worker on eligible
systems. The [decoder](../../ps5/native/fel.hpp) requests automatic output when
the driver and tile map are ready. The [playback bridge](../../ps5/native/dv_bridge.hpp)
checks the active mode, sink and display generation before accepting a session.
A bound owner can still be waiting for transport or a compatible display.

The [firmware 13.60 trial](../../ps5/QUALIFICATION.md) records an operator
seeing the TV enter Dolby Vision and display the synthetic Profile 7 FEL
pattern in that mode. Formal qualification of automatic playback still
needs a fresh `dvControllerReady: true` snapshot and matching helper queries.

For a physical run, save Playback diagnostics and record the firmware, display,
active mode and a matching HDMI capture. Check that a display change returns
playback to compatible output. A successful bind, submitted packet or reconstructed
FEL picture alone cannot establish the signal received by the TV.

A firmware 13.60 PS5 Pro research report by [@Andrea-StartIt](https://github.com/Andrea-StartIt)
found no known ordinary-app route in its test setup. That observation concerns
the documented VideoOut interface. Pleazyng uses a separate ICC transport.
See [upstream attribution](../../UPSTREAM_ATTRIBUTION.md).

## Milestones

1. Build a source-backed workflow inventory from Flutter routes, settings,
   provider capabilities and user-facing feature guides. Record platform-only
   exclusions and the evidence required for each row.
2. Close shared navigation, profile, search, browse, library and title-action
   gaps, including persisted settings and provider failure cases.
3. Close sources, books, photos, downloads, music, podcasts, Live TV, requests,
   watch-together and game workflow gaps.
4. Close playback, subtitle, accessibility, localization, account and
   diagnostics gaps; include the native ANVIL controls in the same parity
   review.
5. Run the PS5 host suite and package checks for each milestone. Complete
   physical PS5 and PS5 Pro acceptance separately, including decoder choice,
   4K multiview cadence, audio sync, output signaling and recovery.

## Upstream sources

The native media-client baseline and reusable PS5 UI components were
independently adapted from the projects credited in
[`ps5.md`](ps5.md#upstream-sources). Their source authors contributed to those
upstream projects and are not represented as contributors to or endorsers of
Pleazyng. The ANVIL implementation and pinned model source are recorded in
[`UPSTREAM_ATTRIBUTION.md`](../../UPSTREAM_ATTRIBUTION.md). The problem-report
page surfaces the pinned player's redacted report writer, previous-run snapshot
and local phone endpoint described in the same source-credit section. The
embedded ANVIL compute adapter independently integrates the runtime API and
direct Prospero backend contributed to upstream OpenAGC by
[@bizkut](https://github.com/bizkut) in the pinned
[runtime commit](https://github.com/OpenAGC/OpenAGC/commit/3c7e8072f0d7684e930454794fd5c02056946d73),
as recorded in [`UPSTREAM_ATTRIBUTION.md`](../../UPSTREAM_ATTRIBUTION.md). The
confirmed settings reset independently adapts [@edde746's upstream Plezy
settings page](https://github.com/edde746/plezy/commit/19ab6a21b9b92b4c0d866a0e88c35277bf46df7f);
the source record is in [`UPSTREAM_ATTRIBUTION.md`](../../UPSTREAM_ATTRIBUTION.md).


## Console acceptance journeys

These are acceptance targets. Some steps need further implementation.
Record the commit, provider versions, display mode, input sequence, observed
result and paired frame filenames for each run. Use disposable accounts and
test media for destructive actions. Record a blocked step as a failure and
keep the preceding evidence.

| Run | Controller path | What to verify | Audit IDs |
| --- | --- | --- | --- |
| 01 · Install and recover | Fresh install → Welcome → Plex link → let code expire → regenerate → authorize → choose server → protected profile → Home. Repeat with Jellyfin password, Quick Connect, Emby and local-only setup. | Slow, cancel, invalid PIN and offline each reach the matching recovery page. Verify the real code on the display and the correct bound profile. | A01 A05 A06 A07 A08 |
| 02 · Switch profiles safely | A removes a pick, unlocks a channel and starts a download → switch to B → open Saved picks, Settings, Watchlist, Explore, Requests, the channel and delete prompt → return to A. | B cannot recover A’s pick, history or permissions. Cancel leaves state untouched. Inject a save failure and restart. | A02 A03 A04 S11 D03 |
| 03 · Rail and Back | Home → rail → More → shelf → subfolder → item → options → nested choice → Back repeatedly. Repeat from an already-open tab and after the current library is hidden. | One layer closes per press. Compare exact focus key, scroll offset, More highlight, Home and final PS5 exit decision. | F03 F04 F05 F06 F07 |
| 04 · Search to resume | Search → type → results → person → movie → compare two copies → select tracks → resume → pause → Back to results. Repeat with one offline provider. | Query, selected card, copy, audio, watched state and time agree. No stale selection after changing accounts. | B01 B02 T03 H03 V01 V04 |
| 05 · Library with many items | Library → Recommended → Browse → filter and sort → A–Z → next page → hold/select → mark watched → partial failure → retry → Back. | Server-qualified selection survives paging. Only failed writes retry. Correct count and warning before reset. | B03 B04 B05 B06 |
| 06 · Episode marathon | Show → season 24 → special → episode → skip → subtitles → seek → next episode → cancel → missing episode → back to show. | No double starts or false completion. Check series, season, episode, next-up and Home badges after playback. | T02 V02 V03 V06 V07 |
| 07 · Discover and request | Explore → catalog → Find your next → skip and undo → save → compare/vote → Watchlist → request one missing season → status. | Local and service memberships remain separate. Check actual request payload, duplicate rejection and access expiry. | H04 H05 H06 H08 T05 T06 |
| 08 · Offline ownership | Download → interrupt → restore queue → airplane mode → offline detail → play → reconnect → reconcile → locked cleanup. | No partial media is visible. Source and watch position survive. Cleanup is scoped to the owning profile. | D01 D02 D03 A02 |
| 09 · Live and DVR | Two lineups → time grid → program → record → cancel one occurrence → favorites → locked channel → timeshift → signal loss → recordings. | Time, channel, live offset and focus recover. Verify recording target, file integrity and final status. | L01 L02 L03 L04 |
| 10 · Room and multiview | Host → guest with different copy → match → pause → reconnect → transfer → leave. Add four different panes → pin audio → promote → restore. | Only authorized controls apply. No dropped ownership, lingering audio or stale content on return. Measure each pane under load. | L05 L06 L07 |
| 11 · Read and listen | Add a source → series → EPUB, PDF and manga → annotate → offline → audiobook → conflicting progress → switch profile. | Restore correct edition, chapter, page and direction. Refused edits and expired leases have recovery paths. | D04 D07 D08 D09 D10 |
| 12 · Music, feeds and singing | Artist → album → queue → lyrics → output switch → EQ → history. Import feeds → offline episode → transcript. Start a karaoke rotation. | Check transport continuity, current audio owner, handoff rollback, retained episode and canceled singer turn. | M01 M02 M03 M04 M05 M06 M07 |
| 13 · Games and control | Pair Sunshine and Steam → launch → enter text → move input to another pane → host lost → reconnect. Check remote-only game access. | Keep gameplay separate from shell commands. Verify actual stream mode, game ownership and session recovery. | G01 G02 G03 G05 |
| 14 · Settings and localization | Visit all visible categories → remap a button → change language → reorder Home → change text and theme → backup → reset → restore → report preview. | Compare all 37 locale mappings. Check English, French, Arabic and CJK device captures, overscan and reduced motion. No automatic submission. | S00 S05 S06 S07 S12 S14 S15 F08 |
| 15 · Output and suspension | SDR → HDR10 → available dynamic HDR → incompatible display → resume after suspend. Repeat with motion Off and Neural and independent four-pane load. | Save app telemetry and time-aligned display observations. Assess visual and interaction parity independently of decoder qualification. | V05 V10 L07 X06 |
