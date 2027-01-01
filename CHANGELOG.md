# Changelog

## [Unreleased]

- PS5 Music services now opens provider searches by QR code using the same 13 music destinations as the Flutter directory. The provider handles sign-in and playback on the phone.

- PS5 Appearance now includes display scale, four-edge screen fitting, per-profile themes, a custom color editor, USB palette import and an opt-in Home artwork screensaver.
- PS5 Playback now includes Dolby Vision in Video and HDR. Advanced picture settings include peak brightness, refresh rate and upscaling. Notifications show when a profile is unavailable.

- PS5 adds opt-in local and Cast video playback reporting to Trakt, Simkl and MDBList and progress updates for matching anime on AniList and MyAnimeList. Switch it on separately for each account under Services and accounts.

- TV music now uses the NG toast host for playback errors, empty results and download feedback, with snackbar fallback outside the app shell.
- Karaoke stage now announces upcoming singer names during the instrumental interlude.
- Hardened native buffer-size arithmetic, limited QA HTTPS fixtures to TLS 1.2+, and rejected unsafe Vega playback fallback URLs.

- PS5 now requests cleanup of foreground library conversions when playback ends or fails to open.
  Internal audio and quality changes keep the same conversion active.
- Switch 2 keeps progress separate across rapid title changes, preserves longer playback session
  identifiers and targets the correct video or audio conversion when stopping.

- Browser, Vega, HarmonyOS, Roku and Xbox now ask the server to release a video conversion when it
  ends or fails to open. Reopening Xbox multiview gives each converted pane a fresh session.
- The Flutter player now releases rejected Jellyfin and Emby Dolby Vision test conversions even
  when the server refuses the playback stop report.

- Browser, Vega, Roku and HarmonyOS now report library playback progress to the server as you play,
  pause and stop. Playback retries keep progress tied to the selected copy.
- Fixed Jellyfin session tracking for mixed-case stream links in the Flutter app, rapid title changes
  on Xbox and special characters in conversion links on PS5.

- Premiumize torrent preparation now recovers interrupted direct-link requests from the saved info hash without creating a stored cloud transfer.

- Google Play reconciliation respects when Fire tablet and Automotive packages first shipped and skips stale releases after a newer Production delivery, preserving immutable release coverage without attempting a Play rollback.

- Karaoke catalog entries preserve media-server disc numbers through profile storage and CSV/XML songbook exports. Search supports disc numbers and a matching filter, and partial media-server search failures no longer discard results from healthy servers.

- Roku music paging now uses library totals consistently, and its test toolchain replaces vulnerable archive and URI-decoding dependencies.

- PS5 uses the Flutter settings glyphs and adds title logos, quality badges and remaining episode counts when servers supply them. The Jellyfin and Emby guide adds direct Watch and Record controls, tabs, search and channel ordering. Help includes a server connection test.

- PS5 supports phone approval for Simkl, MDBList, MyAnimeList and AniList, including a user-selected relay for AniList. Search and edit service watchlists, update Hardcover reading status and optionally remember renewable sign-ins per profile.

- PS5 profiles can choose the best or last played version of a video, pick a version on the title screen and set separate home and away quality for Plex, Jellyfin and Emby.

- Windows checks now provision a pinned GnuPG verifier before downloading Java and checking its signature, with the pinned installer available from additional official HTTPS mirrors when the primary endpoints are blocked.

- OpenSubsonic music now includes playlists, starred artists/albums/tracks and most-played albums in Flutter, Roku and Vega, alongside artist/album browsing and search. Roku and Vega keep the API key in the active connection session.

- Vega and Roku can star or unstar OpenSubsonic tracks, albums and artists. Roku exposes track favorites from listening controls and album or artist favorites from their detail pages. Both send changes in authenticated POST bodies.

- Completed OpenSubsonic music tracks now report play history from the Flutter source player, Roku, Vega and PS5. Reports use authenticated POST bodies and do not delay queue advancement.

- Standalone Cast music handoff now sends queues up to 4,096 tracks in acknowledged 32-item, 48 KiB chunks. Playback starts at the selected occurrence, and Pleazyng keeps the sender playing until the complete receiver queue is confirmed. A large queue that exceeds the local recovery-document limit still transfers; only restart recovery is omitted.

- PS5 Playback now has separate forward and back intervals, automatic next episode and an intro switch that leaves credits unchanged. Choose Advanced for playback diagnostics and Multiview buffering.

- PS5 profiles can prioritize up to 12 subtitle languages from 30 choices. Automatic selection checks the order for embedded, online and sidecar subtitles. Clearing the list restores the player preference.
- PS5 Settings keeps the sidebar open for Video and HDR, Sound output and Subtitle style. The new video controls include the decoder, frame rate, HDR output, motion smoothing and upscaling.

- PS5 now has a Plex server picker with cancel and retry, and separate subtitle, audio and music controls. Night mode reduces peaks in decoded audio.
- PS5 checks new episodes separately for each Plex, Jellyfin and Emby library while Home is open. Alerts wait until earlier episodes are watched. Turn them on in Settings → Notifications for each profile.
- PS5 adds read-only lists for Simkl, AniList, MyAnimeList, MDBList and Hardcover. Select a title to search connected libraries. Sign-in stays in memory unless you choose to save it in the encrypted profile store.

- PS5 adds ANVIL-Compact, a source-resolution motion option based on the D-unet-s-nomv capacity-sweep checkpoint. [@NihilDigit](https://github.com/NihilDigit) contributed the [ANVIL source](https://github.com/NihilDigit/anvil/commit/f701fd9b01b9fbb20822637b5d82cac626079e5f) and [model revision](https://huggingface.co/NihilDigit/anvil/commit/fa97e30f6aabe897bd4f6f82d971ad607f5d61fa) to upstream; Pleazyng independently adapted the checkpoint. The PS5 TV settings include Compact alongside the supported motion choices. CPU references, packaging and host command validation cover all three models at 4K. The native compute path preserves Compact's model identity and separate mapped input/output ranges. PS5 4K GPU timing and physical behavior remain unqualified.
- PS5 shows profile tiles and a controller PIN pad at sign-in. Jellyfin Quick Connect shows its code on a dedicated screen. Plex sign-in offers a timed retry after a connection failure.
- PS5 Settings groups language and accessibility controls together, adds a shortcut reset and exposes startup and service actions in their TV categories.

- Roku and Vega browse and play music from Plex, Jellyfin and Emby, with track controls and automatic playback within each page.
- Spotify Connect is available in Connectors on shared mobile, desktop and TV clients. Choose a player, search tracks and control playback for the current session.
- PS5 can pause the automatic download queue after the current request and retry failed sources. Album pages mark the playing track and show guest artists, the year and audio format when available.

- PS5 music collections now use Play, Shuffle, Download and More actions. Album facts wrap across two lines like the Flutter TV reference, and the playing track uses the matching volume marker. Download saves supported original tracks in order; More keeps queue and playlist actions.

- PS5 History uses the TV music and action icons, with updated tab spacing and clearer play counts. The Play on picker follows the TV typography.
- PS5 Settings adds search and a live category preview. Album and playlist pages show cover art and track lengths, and Downloads shows file sizes and transfer artwork. Longer Spotify access tokens fit the masked keyboard, and Cast retries failed resume saves.

- PS5 Music adds Apple Music through a paired iPhone and Spotify Connect through a session access token. Search and control playback from the console while the selected device plays the audio.

- PS5 adds Play on during server video playback, timed text subtitles, server-side casting conversion and encrypted receiver recovery from Libraries or Music.
- PS5 Now Playing shows the playlist or album under Up next. Cover backdrops, playback times and synced lyrics more closely follow the TV layout.

- PS5 can discover Cast receivers directly. Press Square on the Now Playing controls for the paired phone picker. Queue and history rows now show individual covers, and OpenSubsonic adds an artist index and alphabetical album browsing.
- Send a PS5 music queue to Cast through a paired Android phone or iPhone. Now Playing follows the TV layout more closely, and group followers no longer record a duplicate listen.

- PS5 ANVIL motion smoothing uses fewer shared GPU resources. Switch 2 fixes video texture binding in the native HDR trial and reports HDR swaps separately from SDR conversion.
- Screen readers can identify the seek direction when you swipe through a video on mobile.
- Steam and Moonlight web players can send a disconnect request again when you leave a game.
- PS5 adds Neural Pixel motion smoothing. It adjusts the blend at source resolution around moving edges and reports its timing separately from ANVIL.

- PS5 motion smoothing distributes work more evenly across CPU cores. Dolby Vision playback reuses memory for per-frame mapping tables.
- Switch 2 accelerates ten-bit HEVC frame conversion and reports the decoder, HDR conversion and connected display capabilities separately.

- RomM games now stream from a compatible server. Choose an exact copy and resume with a server save.

- Switch 2 keeps ten-bit colour through HDR-to-SDR tone mapping for software-decoded Main10 video when memory allows.

- PS5 neural motion smoothing now processes four input channels together to reduce GPU work.

- PS5 Multiview now reports how long all four panes played together. Hardware checks flag non-UHD frames, missing source timing and Xbox decoder retries.

- Switch 2 motion smoothing now tolerates early display refreshes and discards in-flight midpoints when seeking.

- PS5 playback diagnostics now show how many ANVIL corrections ran on GPU or CPU and how often neither provider was available.

- PS5 motion smoothing now reuses the active model when changing resolution and preserves the previous buffers if a resize fails.

- On PS5, ANVIL Fast retries a smaller model input immediately after an inference overrun and waits for sustained spare time before increasing resolution.

- Route platform qualification through native private JIT runners only, including Intel macOS, iOS, and desktop Linux/Windows UI checks; run interactive qualification from main.
- Match Xbox HDMI refresh rates to playback when the display supports it. Briefly pause motion smoothing after repeated late frames and retry a failed hardware decoder in the affected Multiview pane.
- Keep whole HLS segments within recording timers even when playlists specify fractions of a millisecond.
- Show foreground FEL and neural processing counts and timing in PS5 playback diagnostics. Switch 2 and Xbox reports now link each playback session to its timing measurements.

- Replace Pleazyng’s app icons, launcher previews and browser favicons with the violet and cyan Lumen / Drift ribbon. Existing alternate icon selections are preserved.
- Add a [Switch 2 homebrew player](docs/maintainers/console-ports.md) based on [KaiVideo by @mizuiroame](https://github.com/mizuiroame/kaivideo/commit/e68c4e016a50e3eb0ca37251271dced4f11440ec). It includes Plex, Jellyfin, Emby, IPTV, offline media, HDR-to-SDR tone mapping and experimental Profile 7 FEL processing.
- Add a native Xbox Series S/X Developer Mode player with Plex and Jellyfin code pairing, Emby, direct streams, library browsing, resume, server conversion and HDMI mode requests. Both console families still need physical playback tests. Native Dolby Vision output remains unverified.

- Support both 13.60 and 14.22 firmware on the measured PS5 `/dev/hdmi` ioctl surface. The base 13.60 kernel text contains the same `hdmi_data`, timing, ALLM and content-type cases as 14.22, with an identical gate structure before the shared 30-byte timing handler; only the unused link-config case is 14.22-only. The Sony OS diagnostics and ALLM experiment now report `known` on both lines.

- PS5 playback diagnostics now distinguish a readable HDMI display, an available Dolby Vision controller and an accepted packet. The player keeps compatible playback when no transmitter driver is available. The separate game-mode test remains optional.
- Keep PS5 recent searches with the active local profile across restarts, with add, repeat, remove and clear actions. Report when profile storage cannot save the current changes.
- Correct the offline PS5 HDMI inventory using [@ZigZagBoi1’s 14.22 display research](https://github.com/ZigZagBoi1/V14.00-v14.23-Research/tree/e19f11a96b68455773ddaad1f6eb6a9827a22cee/details/kernel-decomp/decomp_ioctl). The inventory now reports its source versions and missing inputs.

- Keep the TV Explore remote on rating, fact and crew rows before it reaches later actions.
- Keep collapsed desktop and TV navigation destinations available to screen readers and assistive controls.
- Keep command-driven Android HDR and desktop HDMI capture checks in their artifact-aware workflows, and format the current native sources.
- Add source-backed PS5 ICC framing tests and enforce the VideoOut HDR10 title flag (`param.json` `attribute & 0x20000000`) required for PQ buffer registration. Pleazyng independently adapts the VideoOut capability check from [@enricobuehler](https://github.com/punktfunk/client-ps5/commit/2ebd13213a4bcd545244e2a6b2849d7298eb58d9) and HDR10 scanout evidence from [@KrisEnigma](https://github.com/punktfunk/client-ps5/commit/2a5663084f6ecb909b55237b8e3e392eb396ceed). Sony OS access to a Dolby packet sender remains unbound.
- Keep PS5 OpenAGC on the CPU ANVIL path when the game app is denied `/dev/gc`, without payload credential calls. Add host-only 24-frame Profile 7 decode-to-sequence checks and document [@Portablelle's OpenNOW-PS5 VideoOut research](https://github.com/OpenCloudGaming/OpenNOW-PS5/commit/c8707174eaf5c30b6abd54fc552d92c0d4b3e52c); PS5 GPU and HDMI qualification remain separate.
- Keep the Android Dolby Vision helper signatures within native Detekt line limits while preserving Kotlin formatter compliance.

- Keep the desktop HDMI capture smoke test in its artifact-driven workflow, guard HDR10+ test buffer sizes against overflow, and avoid platform-directory lookups when there are no staged subtitles to clean up.
- Replace the previous saved private connection when its address is edited, and stop its old route.
- Keep the LiteRT motion exporter and vendor AOT profiles on compatible runtime and quantizer versions.
- Regenerate the webOS DRM video-player bindings for Pigeon 31.1.0.
- Regenerate the wakelock_plus platform bindings and record their Pigeon 31.1.0 provenance.
- Let a TV profile choose what its sidebar shows besides the libraries: Settings, Home and sidebar, Other sidebar items has a switch for Search, Watchlist, Music, Live TV, Explore, Find your next, Requests, Downloads and the entries under More. A hidden entry only leaves the sidebar; its page stays, and Home and Settings are always shown.
- Keep the TV focus ring around a focused provider control while its shelf scrolls.
- Draw the TV Watchlist in the TV design: one stop per poster, with the list, kind, order and search choices as buttons above. Hold OK on a poster to remove it from its list.
- Say which watchlist a TV button changes when both the device list and a connected account's list are available.
- Let the remote walk the cast row of an Explore title that is not in a library, and bring the title back into view when focus returns to its buttons.
- Give the TV Explore and Shuffle buttons their icons, leave the bare Libraries chevron out of the resting sidebar strip, hide empty filter chips on TV actor pages, and ask for a second letter when a one-letter TV search finds nothing.
- Fill in and correct interface text that was still English or wrong in many of the app languages. The new translations are machine-drafted.

- Fix PS5 ANVIL game-app linking while preserving serialized memory operations. The app leaves launch credentials unchanged, checks direct GPU access at `/dev/gc`, and falls back to CPU inference when that access is unavailable.
- Add an experimental PS5 onboard Dolby Vision request path with managed ICC transactions, receiver-managed metadata and first-scanout priming. It remains unbound until a Sony OS adapter installs the display arbiter; native HDMI output is unqualified.

- Preserve Dolby Vision and P010 playback behavior while bringing the native Kotlin sources within formatting and static-analysis limits.
- Add PS5 local profile selection with optional four-digit PINs, separate saved picks and Watchlists, profile-scoped Find Next filters and decision history, and profile-scoped portable Hub and embedded-player preferences, including startup and Home layout. Find Next migrates legacy discovery state on first launch and rolls back failed history mutations.
- Keep PS5 Plex, Jellyfin and Emby server configuration and sign-in tokens with the active local profile using console-local AES-GCM records. Migrate each legacy provider file to the first profile that loads it, discard pending sign-ins on profile changes, and remove a profile's encrypted server records when that profile is deleted. Each profile currently supports one connection per provider; Plex Home member switching and multiple same-provider connections remain open.
- Add native PS5 parental controls with a persisted PIN, age limit, unrated-video handling, per-channel IPTV/Xtream/Jellyfin/Emby locks and protected playback across local, server, Live TV, saved picks, Watch Together and Multiview routes.
- Add a confirmed PS5 settings reset across the native Hub and embedded player while preserving sign-ins, parental controls and personal media data. Pleazyng independently adapted the settings-reset workflow contributed upstream to Plezy by [@edde746](https://github.com/edde746) in [commit `19ab6a21b9b9`](https://github.com/edde746/plezy/commit/19ab6a21b9b92b4c0d866a0e88c35277bf46df7f).
- Add portable PS5 Hub and embedded-player settings export and restore on USB. The versioned backup validates settings before applying them, preserves compatibility with earlier Hub-only backups and excludes credentials, parental controls, network/service configuration and personal media data.
- Add persisted native PS5 language selection from the existing 37 app catalogs to Hub, embedded-player UI and settings labels, and matching static RML page text. Missing or ambiguous translations fall back to English; dynamic media and provider text stays unchanged.
- Wire Normal and Fast ANVIL to a lazy, player-owned OpenAGC compute queue with fenced buffer lifetime, per-decoder frame spans and CPU fallback when native compute is unavailable. Pleazyng's PS5 integration serializes OpenAGC's memory and Prospero-driver operations with a process-wide pthread mutex because the selected public payload SDK does not export its VM lock symbols. [@bizkut](https://github.com/bizkut) contributed the runtime API and direct Prospero backend to upstream [OpenAGC](https://github.com/OpenAGC/OpenAGC/commit/3c7e8072f0d7684e930454794fd5c02056946d73); Pleazyng independently integrated and adapted them. PS5 shader output and sustained console timing remain unqualified.
- Improve generated HDR10+ luminance on Android and TV. Add experimental Linux HDR10+ output on compatible leased HDMI displays. Pleazyng independently adapted the [driver interface](https://github.com/hadesdevls/LibreELEC-Hades/commit/a62e1de519dbd1c9524428f6413e69947413f653) by [@hadesdevls](https://github.com/hadesdevls) and addressed the [distribution issue](https://github.com/hadesdevls/LibreELEC-Hades/issues/10) reported by [@cinema-ONE](https://github.com/cinema-ONE) in LibreELEC-Hades.
- Widen Linux HDR chroma-plane offset arithmetic before multiplication to avoid signed overflow.
- Add experimental player-led Linux Dolby Vision output in the embedded player, with display mapping and connector-state readback. Physical HDMI output remains unqualified. [@hadesdevls](https://github.com/hadesdevls) contributed an upstream Hades report on player-led Dolby Vision and rendering performance ([commit `b1ebf10`](https://github.com/hadesdevls/LibreELEC-Hades/commit/b1ebf1043c057ebb3871b1a677d1c36816b64aec0)); Pleazyng independently implemented its embedded path.
- Add experimental Windows TV-led Dolby Vision output on compatible NVIDIA HDMI paths, with rollback to the normal route. Physical output still requires hardware verification.
- Match title-copy action icons to the app's rounded icon style.
- Keep the Linux desktop Movie Details Back label visible and native-accessible inside its AppBar slot.
- Keep the Back action and its focus wrapper in one labeled semantics node.
- Keep the unused desktop JNI runtime from making Windows startup depend on a system JVM.
- Use the JNI target's existing plain CMake link signature for its delay import library.
- Bundle the Windows Steam receiver's Opus runtime so startup does not fail when `opus.dll` is absent from the system.
- Normalize Windows QA runtime manifest paths before CMake installs the debug bundle.
- Keep collapsed navigation destinations actionable for screen readers while preserving touch-to-expand behavior.
- Add Windows x64 and ARM64 desktop interaction qualification for first-run, local files, settings, themes and downloads.
- Route TV Right-arrow focus from the Logs back button into its action bar while preserving shifted text selection.
- Prevent player teardown from stalling when no temporary subtitle files are retained.
- Sort Plex video libraries by the last time you played an item, even when the server omits that choice. Active filters and the selected sort stand out, and direction controls have translated labels. [@edde746](https://github.com/edde746) contributed the upstream Plezy implementations for [Date Played](https://github.com/edde746/plezy/commit/3fa6deb0b5fdea4493d2582fe51a9439233336bd), [active filters](https://github.com/edde746/plezy/commit/dd0c1dce68ee5ad59633b471e454cc5d92f90075) and [sort direction](https://github.com/edde746/plezy/commit/a353419e81444389f590929c188f84eaf0b90671). Pleazyng independently adapted these changes for Flutter.
- Keep a late server response from marking a newer login offline. Pleazyng independently adapted the [probe ordering](https://github.com/edde746/plezy/commit/5718fc8bc911abfd379e36749f65d2dc0a9e011a) and [client replacement](https://github.com/edde746/plezy/commit/88bc7250200882cb3b36db3b2cd1c700da3c91fd) fixes that [@edde746](https://github.com/edde746) contributed to upstream Plezy.
- Respect the volume ceiling mpv accepts, including a lower custom limit. On Android, redraw resized video and release mpv's display rate when clearing playback. Pleazyng independently adapted the upstream implementations for [mpv volume limits](https://github.com/edde746/plezy/commit/1defa421c89e16bb82ca8ac709fff6b78d949b91), [surface redraw](https://github.com/edde746/plezy/commit/9410fa48e4ae8eaa1ca1b72d5429db5f8403f2f4) and [frame-rate reset](https://github.com/edde746/plezy/commit/6937f31d39666ee7b7a688cda4d9f7e358d67c79) contributed by [@edde746](https://github.com/edde746) to Plezy.
- Hold the picture while desktop audio output recovers. Restore a lost audio track on supported native players and keep compatible TV receivers active during passthrough pauses.
- Guard local watchlist updates when their detail page is disposed or the active profile changes.
- Add Watchlist above Libraries on PS5. Console bookmarks have their own search, title sorting, playback and undo, separate from Saved Picks.
- Restore a permanent Watchlist above Libraries and a one-press movie and show bookmark. Browse profile-specific device saves offline, search and filter connected lists, and remove titles from a chosen source.
- Add mouse paging arrows to horizontal lists throughout the app and let viewers scroll down to see the year and other details under posters.
- Show the server that owns each streaming copy on Play buttons, in version comparisons and in playback and download pickers.
- Fill available space on TV actor pages with more rows of credits, add paging arrows and mouse wheel support, and let viewers open and scroll the full biography.
- Require zero dropped frames in the PS5 four-pane host qualification cases.
- Add a persisted PS5 accessibility setting for a thicker focus outline on posters.
- Add persisted system, 12-hour and 24-hour clock formats to native PS5 appearance settings.
- Add a local activity log viewer that redacts older entries again, plus packaged privacy, license and project-notice pages in native PS5 Help and About.
- Add native PS5 problem reports with same-network phone links and local current or previous-run report saves.
- Add persisted PS5 Default/Large/Larger accessibility text size across native Hub and embedded-player menus.
- Adapt PS5 ANVIL Fast inference size after deadline misses while keeping motion search at source resolution, then restore quality after timely playback.
- Add read-only PS5 connection checks for configured catalog sources, with retry, sign-in guidance and stale-response protection.
- Copy PS5 streaming dependency sources without requiring NFS permission or extended-attribute preservation.
- Scope Android Gradle cache keys to Android build inputs so unrelated repository files cannot time out the cache post-step.
- Route Apple billing simulator sandbox runs through the explicit private Apple JIT claim so the broker can start them when verified capacity is available.
- Fill the remaining untranslated interface text in every language. The new translations are machine-drafted and include the Trakt attribution, Apple trial disclosure and IPTV store source notice.
- Recognize Pleazyng's exact unpublished PS5 title reservation while continuing to reject conflicting catalog entries.
- Mark the Android Automotive microphone feature as optional so Amazon device filtering can include compatible vehicles.
- Build the Windows Steam codec retry test before CTest runs it, and guard the native reliability target list against this omission.
- Synchronize the Cloudflare OAuth long-poll regression test with waiter registration so the duplicate-poll assertion is deterministic.
- Reject oversized integer capacity receipts cleanly during runner selection.
- Remove stored OverDrive patron credentials from every profile during database upgrade; the lending integration remains intentionally removed.
- Decode Dart string escapes while checking Tizen PDF imports so unsupported PDFium dependencies fail preflight before native builds.
- Keep gPodder URL alias matching bounded per sync pass and retry deferred progress uploads across scan cycles.
- Keep Linux HDR configuration logs quiet as presentation counters advance while retaining meaningful state changes.
- Bind reused iOS simulator checkpoints to the exact source SHA selected for qualification.
- Pin the complete Sherpa iOS plugin tree to its locked pub archive and reject unreviewed CocoaPods or simulator framework changes.
- Prevent repeated remote context-menu key events from firing duplicate long-press actions, fence queued music session writes during profile cleanup, and allow consented podcast background work for PIN-protected and Plex Home profiles, restore source and subtitle-capture work after same-ID profile reactivation, and limit legacy metadata refresh to unlocked local profiles.
- Keep TV caption, podcast setup focus and app-toast placement correct across content and route changes, and localize unnamed player chapters.
- Correlate online and offline copy-watch writes so late completions do not undo newer marks, and bound the inline OPDS cover cache across catalog pages.
- Keep private playback and subtitle requests on the required private transport, preserve same-origin Jellyfin authentication, and fail closed after route removal.
- Keep AV1 available after an HEVC HDR output retry fails, and request parental approval before replacing active playback with a source video.
- Defer Harmony PDF document cleanup until asynchronous parsing settles.
- Rebuild Vega's optional HD detail pipeline when switching between motion smoothing and detail so its decode size and processing mode follow the selected option.
- Keep Apple Store companion remote music and device commands available while restricting game controls.
- Normalize origin-only Steam invites before opening the native desktop player, and restore the connector grid when profile changes remove its selected category.
- Validate playlist occurrence identity across every page, reject overlapping or changed windows, and cap retained membership data.
- Preserve HDR10+ fallback labels, tolerate Apple TV source trees without the configurable destinations file, and keep stale copy watch-sync completions from overriding newer marks.
- Fail Steam authorization before sending when ticket encryption fails, and erase temporary authorization secrets.
- Reject incoming music handoffs as soon as host shutdown begins, and discard commit results that finish after endpoint reset.
- Retry native Dolby Vision lease activation when Wayland DRM offers become available after the first render.
- Write and restore Apple Store asset manifests atomically so failed writes preserve the current file.
- Keep webOS and Tizen audio codec labels unreported when native rows cannot be tied to the source stream.
- Bound PGS subtitle rasterization by the visible crop and cumulative bitmap decode work.
- Cache captured transcript searches and avoid rescanning visible cues on each playhead update.
- Skip Android display-rate requests from decoder opens that have been superseded.
- Validate local ZIP subtitle records and remove abandoned or unused staged subtitle files after player use; isolate same-name shared and dropped files.
- Keep release dispatch names compatible with shared JIT admission when Apple builds use hosted runners.
- Refresh MSYS2 signing trust before installing the Windows ARM64 release compiler.
- Require approved runner-group metadata and a retained selection receipt before resuming private hybrid release jobs.
- Keep full release runner-acquisition retries on the canonical broker-admitted release title, ignore only their verified failed source attempt, and preserve exact frozen-candidate checks.
- Let the release controller ignore an exact failed candidate preflight only when all build and release-assembly jobs stayed skipped.
- Refresh Seerr request availability after permission changes so stale in-flight responses cannot leave outdated request controls.
- Require the installed Homebrew app version to match the release being qualified.
- Route BookOrbit audio from its declared format rather than its display filename.
- Keep Apple Store build candidates and retries distinct by version and build identity.
- Wait for aerynOS accessibility QA socket readiness before sending UI requests.
- Bound downloads in the optional Whisper host qualification probe before hash verification.
- Ignore malformed non-string trailer classification fields from media providers.
- Independently adapt TV list-tile long-press from D-pad hold-select behavior contributed to upstream Plezy by [@adamsparsons](https://github.com/adamsparsons) in [commit `0ef47f2711ec`](https://github.com/edde746/plezy/commit/0ef47f2711ecb5ff30089831410b6f29b580cdcb).
- Keep private Apple Xcode intermediates on the shared NFS scratch volume while retaining source and signed app products on local APFS for Gatekeeper validation.
- Keep private Apple Flutter SDK download and extraction on each job's verified NFS scratch directory.
- Require the session capability for every loopback private media proxy request, including absolute-form and CONNECT tunnels.
- Keep PS5 archives in x64 Linux artifacts while allowing arm64 release uploads to complete.
- Recreate virtual source adapters when a retained source changes configuration, and quietly discard scans cancelled during that replacement.
- Restore theme picker focus when selecting a previously focused theme again.
- Lock temporary parental-control unlocks when the active profile changes, and deny restricted access if parental controls have no PIN configured.
- Keep the published release notes lookup enabled for automatic Apple Store updates submitted for review.
- Revoke the frozen Apple packaging repair that could follow a symlinked build parent and remove external files.
- Revoke the frozen Samsung packaging repair whose installer does not support the published AAB layout.
- Require owner-managed SSH target and host-key configuration for private Apple signing probes and launchers.
- Preserve selected language, forced and hearing-impaired metadata when uploading subtitles to Plex.
- Restore automatic secret-free public pull-request checks for the review suite and specialist Android, Apple, native lint, and native patch workflows.
- Localize the MPV fallback shown while a neural playback provider initializes.
- Bundle compatible neural model packs in normal Android video releases, with SoC-specific exclusions for Amazon Fire profiles and Play on-demand packs in the same AAB.
- Refuse Apple Store asset cleanup when the generated `build` parent is symlinked, and keep its removal confined to the source tree.
- Clarify that empty Ed25519 key configuration disables only schema-v1 visualizer catalogs; the pinned canonical schema-v2 Sigstore route still supports signed remote updates.
- Expose the profile picker with an accessible name and submit new profiles with D-pad navigation on Android TV.
- Keep the Discover profile switch button as a separate, correctly bounded accessibility target after changing profiles.
- Resolve the Windows app working directory from its executable so the Flutter data bundle loads from any launcher.
- Add owner-scoped, nonpublishing QA routes for public platforms, Linux Snap, Tizen tester packages, and private high-storage webOS; provision Go for same-source Automotive interaction APKs; and align profile flow coverage with current wizard controls.
- Wait for the source database before the navigation shell reads configured destinations on the first Files and books launch.
- Credit the upstream genres feature request and implementation: [@D0NF4l3](https://github.com/D0NF4l3) proposed [Plezy issue #2871](https://github.com/edde746/plezy/issues/2871), and [@edde746](https://github.com/edde746) contributed the [Genres tab implementation](https://github.com/edde746/plezy/commit/ffe7d792d865750880e6fc3369c7ec2ff08b37dc) to upstream Plezy. Pleazyng independently adapted and integrated the genre tab and single-genre Browse behavior.
- Keep subtitle PCM capture attached to the outgoing playback when MPV rejects a replacement before `start-file`, and prevent a failed older open from rolling back state owned by a newer session.
- Keep Windows Neural inference on the RX 7900 XT when present; do not fall through to a generic GPU after its adapter-specific DirectML route fails.
- Show Shuffle only for MediaBrowser library types the sequential launcher supports.
- Validate SMB endpoints before persisting individual or batch source saves.
- Independently adapt [@edde746's upstream Plezy Theme & Icon Pack naming change](https://github.com/edde746/plezy/commit/f993f9a145158950e5a6ab67a22570a277c9520d) across localized settings and purchase copy without changing product IDs or purchase logic.

- Verify the ANVIL weight bytes inside PS5 source and folder archives against their locked digests before packaging.
- Initialize both right-halo pixels in stride-one PS5 ANVIL tiles and compare the small GPU feature tensor against full CPU output.
- Accept the exact checksummed VideoOut EDID header quirk documented by the console probe while keeping saved EDID validation strict.
- Pin SSDP description requests to the verified responder address while preserving the advertised hostname for HTTP and TLS identity.
- Force a full release retry when a required non-Apple platform output was canceled alongside Apple runner acquisition.
- Fold every eligible server's short Next Up row into its matching Continue Watching row.
- Remove machine-specific simulator status and capacity measurements from the billing README.
- Animate focused TV title captions back from their full-text position instead of snapping to the ellipsis.
- Keep Apple billing module docs focused on durable broker policy and StoreKit qualification, with live runner and CI status in the owner runbook.
- Keep direct Plex tokens on the configured server origin by rejecting cross-origin probe redirects and bounding same-origin hops.
- Harden GitHub Actions Java provisioning by switching all `setup-java` jobs to signature-verified Microsoft OpenJDK downloads and rejecting cached or unsigned JDKs.

- Isolate billing sandbox lifetime-account credentials from production credentials on Windows and tvOS.
- Authenticate Steam gateway WebSocket sessions before admission and preserve redaction of credentialed download failures.
- Improve TV library consistency, playback resume, and media labels.
- Use shared streaming labels for Steam and Moonlight, keep the relay editor alive through dismissal, and clarify podcast filters.
- Expand independent Android and desktop interaction checks and retain all Automotive validation outputs.
- Preserve typed search terms by disabling keyboard autocorrection and suggestions. Update profile and downloads checks for touch and TV layouts.
- Keep PS5 card focus visible and correct FEL rendering at high resolutions.
- Fix a PS5 build failure when the FEL decoder and motion processing compile together.

- Read connected HDMI display capabilities from PS5 Playback diagnostics when VideoOut provides the live EDID.
- Add a manual private-JIT Apple billing simulator build with task-scoped scratch cleanup, rejecting redirected pass checks, validating Apple certificate chains, and removing temporary signing credentials. Record that local StoreKit Testing on iOS Simulator does not qualify App Store server transactions; keep that sandbox gate outstanding.
- Record merged Packer PR #104 and local policy validation. Document stale, invalid Aftermortal workflow refs as the current group-8 blocker and keep Simulator StoreKit separate from App Store Sandbox server verification.
- Add Apple StoreKit LOCALTEST coverage for all three tip products and drive Pleazyng's actual trial and tip UI in an iOS Simulator. The UI flow displays all three offers and buys one small tip locally; its local transaction remains unverified. Keep App Store Sandbox and successful Worker verification as separate gates.

- Show the release year beneath titles in PS5 library and search grids when the provider supplies it.

- Require GitHub's hosted-runner failure annotation before recovering a frozen release, accept unstarted jobs left queued by root cancellation only as retry work, and rerun the full matrix whenever another Apple qualification gate was incomplete.
- Recover the full frozen release matrix after a hosted Apple job is canceled before runner assignment, carrying the exact failed-run identity through both controller passes with source-bound proof and a distinct retry identity. Ignore a failed release-tag preflight only when the selector is the sole successful job and every build lane stayed skipped.
- Restrict Apple source qualification to the workflow-selected commit so manual dispatch cannot supply an arbitrary commit SHA to privileged cached builds.
- Keep native Caldera private-LAN connections on the selected peer when an app-level HTTP proxy is configured.
- Set the Vega private-network TurboModule CMake policy floor required by pinned SDK policies CMP0095 and CMP0099.
- Avoid calling setState during Wi-Fi transfer cleanup when the screen is being disposed.
- Use Pillow's upstream ImageMath overflow fix for the branding build dependency.
- Allow slow server-side HLS transcodes 90 seconds to produce their first segment.
- Read podcast policies from persisted subscriptions during source-list refreshes and accept RSS catalogs up to a bounded 24 MiB.
- Keep RomM and external-access text fields alive through dialog teardown, clear stale source-form validation when switching kinds, and show a required-password message for new BookOrbit sources.
- Clear stale Open Media errors when the mode or address changes and distinguish an empty podcast library from a search with no matches.
- Keep the source-player seek input alive through dialog dismissal after applying a valid time.
- Align the interactive codec-track waits with the 90-second startup budget for slow HLS transcodes.
- Restore TV back navigation for auto-download and onboarding pages, keep profile providers in TV side drawers, and refresh Stremio catalogs when add-ons change.
- Skip unchanged locale effects during bulk settings updates and disable Open Media actions until an address is entered.
- Serve private proxy responses with fixed media types, `nosniff`, and a sandbox content policy, and expose diagnostic logs as `nosniff` octet-stream attachments.
- Find unconfigured destinations under More in the TV sidebar. Configured shelves, Podcasts, Games and Connectors move into the main list. Saved picks appears there when you save a title. More remembers whether you left it open.
- On the TV Podcasts page, Left from the first card opens the sidebar, and an empty page offers Discover, Add feed, Audiobookshelf and Import OPML as named tiles.
- Keep playback controls on TV title pages and move Download, Watchlist, Add to, Request and Extras into More. Unwatched counts on posters are off by default on TV, with a switch in Settings > Appearance. Short Next Up rows can join Continue Watching while keeping their own episode actions.
- Show the newest movies beside the TV search keyboard before anything is typed, and slide a long title under the highlighted poster so look-alike names can be told apart.
- Keep search and category filters on the new TV Connectors page, update Explore title pages, name the Games header buttons, and fix small player labels (chapter names, subtitle formats, the next-episode switch on films). TV messages now sit at the bottom of the page and move up only over player controls.
- Fix the TV Music page ignoring the remote the first time it opened from another page, and the Games header buttons being out of the remote's reach.
- On phones and tablets, fill the Home and title-page toolbar once the page scrolls under it, hide the carousel arrows without a mouse, and start on the dark theme unless you already chose a theme. System continues to follow your device.

- Add more sources or import files from populated reading shelves. Scan new connections and refresh compatible sources across the shelf while keeping cached publications available.

- Open Podcasts from More in the TV sidebar before setup. Add individual feeds, import subscriptions in bulk, and combine episodes from RSS and multiple Audiobookshelf servers in one library.

- Keep Settings open when changing number/date formatting or metadata language.
- Disambiguate duplicate metadata-language names with their language codes.

- Show source setup choices at the top of empty reading shelves and preselect the shelf in the connection form.

- Open Ebooks, Audiobooks, Comics, and Magazines from More in the redesigned sidebar before connecting a source, even with Libraries collapsed.

- Record the current-source billing Worker retest: 23 tests pass, sandbox health returns 204, and production capabilities and tip routes remain closed.
- Record current Play, Cloudflare and Apple billing qualification status, including the outstanding local Apple simulator and store-verification gates.
- Refresh billing qualification status with 25 Worker tests and 26 Python Apple harness/build-safety tests passing; keep Play purchase/restore and Apple LOCALTEST qualification pending while the Agent VM and Mac runner are unavailable.
- Pass 62 focused supporter UI and service tests for lifetime offers, restore, tip gating and Apple trial disclosure; keep these separate from live App Store sandbox qualification.
- Route Android billing sandbox compilation and packaging through the capacity-selected local JIT runner, and fail closed when private capacity is unavailable.
- Record the successful 2026-12-24 KSPLD0 local JIT Play AAB build and clarify that its release-mode artifact does not qualify sandbox purchases.
- Record the Apple sandbox tester and NFS-backed Mac capacity; document the Packer admission PR and GitHub Actions billing gate blocking the private simulator workflow.
- Build the Apple billing simulator candidate with sources, Flutter cache, temporary files, and Xcode DerivedData on the KSPLS0 LVM NFS share, reducing the local APFS floor to 4 GiB.
- Specify the two-simulator Apple sandbox lifetime restore and three-tip qualification flow without TestFlight or tester groups.
- Bound the Play billing qualification bundle to arm64 and x64 so its AOT compilers fit the local JIT memory envelope.
- Bootstrap the pinned Rust launcher for Android MilkRust staging and align sandbox native ABIs with the arm64/x64 qualification bundle.

- Use an available PS5 hardware decoder for a seekable UHD AVC or HEVC pane. Recover through FFmpeg from the last playback position on decoder failure. Keep other panes at their source size and report the decoder used.

- Automatically save original media from selected Plex, Jellyfin and Emby folders and new episodes from subscribed podcasts while Pleazyng is open. Bind each rule to its account, keep saved files when a rule is paused or cancelled, and check enabled sources hourly.

- Add Watch Together rooms on PS5 with TLS-protected relays, reconnect and synchronized playback. Each participant plays an authorized local copy; the relay receives the display names, room controls and shared title.

- Add PS5 library ordering, hidden library access, collapsible servers and reconnection from the navigation menu.
- Prepare full-size Multiview surfaces before starting seekable UHD video and pace independent uploads. Report decoded and submitted pictures for each pane, ANVIL processing time, scanout mode and VideoOut status in Playback diagnostics.
- Distribute full-resolution ANVIL rows across available workers and run a four-stream 4K playback and upload check during PS5 packaging.

- Add direct PS5 connector sign-in with four-character Plex codes, code replacement, polling and retry. Prevent cancelled Plex, Jellyfin, Emby and Stremio requests from completing in a later session. Test all seven native providers in the packaged player.

- Resume seekable titles in PS5 Multiview and carry the selected position into the regular player. Prepare frames ahead of presentation, use contiguous full-width texture uploads and drain delayed pictures at the end of a video.

- Evaluate each ANVIL layer once per row on PS5. Preserve full-width 4K corrections while reducing repeated computation and memory use for both desktop models.

- Add Find Your Next, pick history, filters, comparisons and private group voting to native PS5. Bind new Plex picks and Multiview panes to the original server across discovery order changes.

- Bring connected Home shelves, spotlight rotation, library shortcuts and configurable row order to native PS5. Search across Plex servers, open related titles, update watch status and choose among direct-play editions. Request source artwork for Jellyfin and Emby.

- Add separate-client Private Connections to Vega and HarmonyOS using the shared Go WireGuard, Tailscale/Headscale and Tailcat engine. Import WireGuard QR images, pair Tailcat from a one-time phone QR, and approve Tailscale over HTTPS. Vega seals profiles with its app-private keystore; HarmonyOS seals them with a HUKS AES-GCM key. Harmony API requests use an exact-origin local CONNECT proxy, and AVPlayer uses a loopback media route. Pair Roku and PS5 to an active phone route with a one-use QR and compare the short code on both screens; both clients route the saved HTTP or HTTPS server origin through the authenticated local gateway and keep the phone's VPN credentials on the phone. Roku uses device-scoped crypto and SceneGraph certificate/header fields; PS5 uses AES-GCM app-private storage and its source-patched HTTP/MPV request path. Vega playback, Harmony SDK/device behavior, and Roku/PS5 device playback remain unqualified.
- Qualify Google Play lifetime account claim and emulator-to-emulator restore, and repeat no-charge sandbox coverage for all three developer tips.
- Use App Store sandbox transactions on a development-signed iOS Simulator build to qualify Apple server verification; keep local StoreKit tests separate.
- Expose provider title pages on PS5 with cast and watch actions, and align native library shelves with Flutter TV spacing.
- Preserve source dimensions through 4096 × 2160 in native PS5 multiview. Prefer the highest-resolution compatible direct rendition and draw each video at its final pane size. Use dedicated GPU mappings for large textures so the interface retains room for text and controls.
- Open mixed text and illustrated EPUB chapters in reading order on PS5. Preserve consecutive images, bookmarks and manga navigation. Render PDFs with a 3840-pixel long edge.
- Mix two sources in PS5 multiview, adjust volume per pane, swap side-by-side panes and toggle fullscreen without disconnecting the other streams. Saved layouts retain provider references, pane order and audio levels while excluding stream URLs and credentials.
- Extend the PS5 reader with RAR5 and WebP pages, image-based EPUB chapters, chapter-wide search, bookmarks, zoomed-page navigation, manga controls and explicit Komga progress actions. Align the native theme, startup destinations and sidebar with TV navigation.
- Pair separately tagged Profile 7 enhancement tracks only when stream identity and timestamps match, preserving base-layer fallback on invalid or missing pairs. Real-disc compatibility, sustained frame rate and Dolby Vision HDMI signalling remain unqualified.
- Decode paired Steam and Moonlight H.264 gateway streams inside the PS5 player and preserve JPEG compatibility for Roku.
- Run optional ANVIL-S and ANVIL-M refinement at source resolution on SDR video in PS5 neural motion smoothing. Verify both graphs and packed weights against reference samples. Full-model CPU inference can take seconds per frame. HDR uses the motion confidence network. [@NihilDigit](https://github.com/NihilDigit) contributed the upstream [ANVIL source](https://github.com/NihilDigit/anvil/commit/f701fd9b01b9fbb20822637b5d82cac626079e5f) and [pinned model revision](https://huggingface.co/NihilDigit/anvil/commit/fa97e30f6aabe897bd4f6f82d971ad607f5d61fa). Pleazyng independently adapted and integrated both models. PS5 device performance remains unqualified.
- Add an experimental [native PS5 and PS5 Pro client](docs/maintainers/ps5.md), independently adapted from the [EVO Player v0.14.5 release commit](https://github.com/sainsaji/EVO-PLAYER-PS5/commit/3d7804bf9cd7b08857f9b75057950193ef70df48) by [@enigmaticrex](https://github.com/enigmaticrex) in [@sainsaji's project](https://github.com/sainsaji/EVO-PLAYER-PS5). Open Plex, Jellyfin, Emby, M3U or Xtream directly from Home; use Triangle to switch to the library. Releases include an image, folder ZIP, corresponding source and a build record.
- Add a native PS5 controller menu with multiview and selected-pane audio, Seerr search and requests, public RSS and Atom subscriptions, local music and audiobooks, EPUB, TXT and CBZ reading, and Pleazyng sign-in and lifetime status. Pleazyng independently integrated the streaming libraries from [ProsperoLight 1.000.380 by @BlackBearRevived](https://github.com/BlackBearRevived/ProsperoLight/commit/2264c2279f58a78533b785382e526e35c774e01f) and [Steam Link PS5 v1.2.0 by @jmelovich](https://github.com/jmelovich/Steam-Link-PS5/commit/731424c62377493dfa7fed24c94b69d3247a05fb) for direct playback and multiview while retaining both standalone clients. New setups request 2160p at 60 fps. The host determines the negotiated stream. Both direct clients try the native PS5 decoder first and recover through FFmpeg at the same resolution. The overlay shows the active decoder and picture size.
- Extend the native PS5 and PS5 Pro client with BookOrbit, Jellyfin publication shelves, OPDS 2 catalogs, CBR and CB7 comics, in-player Steam and Moonlight gateway sessions, and faster Profile 7 FEL playback with negotiated 720p game streams. See the [PS5 implementation notes](docs/maintainers/ps5.md) and [upstream source credits](UPSTREAM_ATTRIBUTION.md).
- Run Linux ThreadSanitizer on a compatible hosted runner and fail before compilation if its ASLR entropy cannot be qualified.
- Package the full Linux app for PS5 as `pleazyng-ps5-linux-x64.tar.xz`. Launch `pleazyng-ps5.sh` for controller navigation and fullscreen TV Home. The console package preserves shared libraries and leaves out four hardware-specific Intel and NVIDIA plugins.
- Keep the saved game catalog available when a network blocks multicast discovery.
- Install the Rust launcher on Linux build workers that need it for the bundled music visualizer.
- Run browser checks on hosted Ubuntu where Chromium can install its required system libraries.
- Install Ruby and the archive tools needed to check Apple plugin selection and package contents on Linux runners.
- Install the Go version required by Private Connections before Linux and Android builds and TV acceptance tests.
- Keep each private Apple job’s Flutter SDK cache on internal storage and install Chromium’s required libraries for reader tests.
- Document the current Google Play billing sandbox qualification state.
- Fix Android test builds on private runners by using their network proxy for FFmpeg, Android SDK, Gradle and Robolectric downloads.
- Allow the MacBook Air to run all three Apple test suites and build unsigned release packages with the matching Xcode SDKs.
- Select compatible hosted or private hybrid runners from fresh capacity and the reported hosted allowance, keeping native hosted fallback when private capacity is missing or stale.
- Fix the private connection library build for LG webOS and check that the ARM library ships in the TV package.
- Serialize hosted Apple qualification, compatibility checks and packages through one per-run Xcode queue.
- Give the Podcasts page the TV design: covers for what you are listening to, new episodes and your subscriptions, with filters and full episode lists.
- Add a source on TV in two steps: choose where your files are, then fill in a short form with the rarely used settings folded away. The SMB domain is now saved.
- Label the Podcasts filter "All" instead of "All books", and keep the startup diagnostics when Android starts the app only for its background music service.
- On TV, keep the highlighted Home card on screen after playback, open the menu with Left from Games and book pages, show the last menu entry in full, keep the Games buttons clear of the clock and keep source icons visible on the highlighted row.
- Skip the launch-screen theme when Android starts the app only for its background music service, instead of logging an error.
- Open TV libraries faster: keep recently used library tabs, prepare the top libraries after start and show saved rows on a cold start. Keep each profile's library rows and watched marks separate, and expire old snapshots from the bounded cache.
- On TV, load and select downloaded subtitles in the player, add next episodes to Continue Watching, and keep the saved sort when a library opens grouped or on a genre.
- On TV, stop redrawing hidden player controls, keep only used searches under Recent searches, count merged libraries once, line up person-page posters, fit long cast names on their cards and show the year of a show's newest episode.
- Read Jellyfin books and audiobooks directly from read-only book libraries, and surface explicitly tagged spoken-word audio from music libraries in the existing publication shelves.
- Recover failed tvOS and Tizen release packages from the captured source run, preserve successful platform artifacts, and tie temporary size thresholds to measured packages.
- Lock the iOS camera plugin Pod so deployment-mode installs include the committed plugin set.
- Stage both on-demand motion model packs before Google Play packaging and verify the NPU and Tensor models in the finished bundle.
- Keep Nix package metadata current when a release reuses Android packages from a verified build or assembly retry.
- Keep karaoke analysis pins compatible with Python 3.11, 3.12 and 3.13, and align Android motion export with LiteRT Torch 0.11.1 and the Google Tensor SDK 2.6 nightly.
- Update the server WebRTC transport and verified CI and test tooling pins.
- Build the private-network runtime with the pinned Go toolchain on Apple platforms, Tizen, webOS and both Windows architectures. On ARM64, select MinGW Clang for Go during tests and packaging while Flutter plugins keep MSVC.
- Refresh the Android Gradle plugin, Gradle, Media3 and XZ dependencies, add the JUnit Platform launcher, and keep Android model-pack tests within the decoder's memory budget.
- Wait for replacement video to load before switching audio or subtitle sources again. Allow more startup time for slow HLS transcodes and keep the track selector steady while chapter data loads.
- Clear an exact Settings page title after opening its search result, so the page shows all controls. Keep TV music drawers in the active profile and give two-line captions room to fit.
- Keep each source shelf focused on its media type, handle inline OPDS covers, and clarify when S3 and Podcast Index credentials are needed.
- Explain invalid game links and public library addresses. Prevent saving a channel group with a blank name.
- Fix Moonlight and Steam compilation on older Tizen toolchains and select the correct Android visualizer toolchain on macOS.
- Set up a private server before sign-in with WireGuard, Tailscale, Headscale or Tailcat. Save connections on this device, scan a QR code or send a WireGuard setup to a TV. The browser streaming gateway is a service endpoint; this repository has no standalone browser media client. See the [setup guide](docs/plezyng/private-connections.md) for platform availability.
- Make desktop search use a native text field, add sidebar and profile-panel close controls, and show clear back buttons on detail and Find your next screens. Keep Music inside the expandable Libraries group and improve desktop sign-in readability.
- Put desktop sign-in choices on a solid surface so their labels stay readable over the welcome artwork.
- Show Jellyfin and Emby separately alongside Plex on TV, Roku and HarmonyOS. Vega now supports server sign-in, the public Jellyfin demo and direct video playback from a library.
- Let Vega's remote Back key reach the native exit action from the home WebView.
- Gate native developer tips on the matching Cloudflare store capability, load products when enabled, and verify and consume Play tips without granting lifetime access. Enable lifetime purchases and tips in the isolated billing sandbox while preserving explicit disables and the closed production rollout; cover lifetime restore across separate account sessions.
- Qualify Play lifetime unlock, sandbox account claim, cross-device restore, and all three consumable tips with no-charge orders on visible emulators. Keep Apple App Store sandbox transactions outstanding; leave alpha tester groups, tracks and production rollout unchanged.

## [3.0.55] - 2026-12-04

### Highlights

- Improved Dolby Vision playback across platforms. Pleazyng prefers the supported Dolby Vision route, then compatible HDR output, with verified SDR as the last fallback. Device and renderer support vary.
- Added Discover hero navigation and redesigned Connectors with provider icons, search, setup requirements and direct links to integrations.
- Improved video playback and game streaming, including picture-in-picture episode completion, Watch Together end-credit handling and recovery when a Windows hardware decoder stalls.
- Fixed EPUB spine and local cover handling, iOS Siri media resolution, and Tizen ARM packaging.
- Store builds now offer a 31-day trial. Optional lifetime purchase linking and gifting depend on the storefront and deployment.

### Detailed changes

- Attempt Dolby Vision Profile 7 through LG's native NDL plane; if it fails, request verified server HDR before final SDR.
- Gate Apple Profile 7 MPV playback on the bundled FEL runtime and recover runtime failures through the shared HDR-first path.
- Document platform-specific Dolby Vision routes and the shared verified-HDR-before-SDR fallback across all versioned targets.
- Build new Apple review drafts from the latest live version even when a newer version was rejected.
- Disclose that iOS/macOS offline saves are limited to sources that explicitly permit them, while IPTV stays stream-only.
- Disclose Apple trial and lifetime-purchase terms in each listing and review notes.
- Validate Apple listing and reviewer-note disclosures for source permissions, IPTV limits, offline saves and purchase restoration.
- Keep Apple public descriptions focused on included features while listing excluded integrations in reviewer notes.
- Replace expired or invalid tvOS App Store provisioning profiles through the Apple API before signing, with validated per-target profile receipts.
- Load Apple profile bootstrap code from the pinned workflow commit while keeping the signed tvOS product checkout immutable.
- Match Apple Store AOT exclusions against feature implementation identifiers so retained empty translation keys do not masquerade as hidden feature code.
- Match the Moonlight invite implementation symbol instead of its similarly named localized key in Apple Store AOT scans.
- Allow verified focused Apple builds to upload from a private draft tag release without publishing the broader GitHub release.
- Verify focused Apple build attestations directly so private candidate uploads do not depend on GitHub draft release lookup.
- Prepare and inspect App Store drafts from the exact processed build without requiring the candidate GitHub release to be public.
- Run tvOS App Store archive and payload verification tools from the pinned workflow source against the immutable product checkout.

- Require both signed IPAs before a requested Store build can succeed.
- Remove remote debrid service identifiers from Apple Store runtime registries while preserving the integrations in unsigned builds.
- Guard Apple Store remote streaming APIs, background recovery, and settings/detail-screen routes so excluded Stremio, debrid, and torrent actions cannot be restored or launched; preserve full unsigned-build behavior.
- Report adjacent printable AOT strings when the Apple Store feature scanner finds a prohibited marker, keeping the package check strict while making retained references traceable.
- Remove App Store AOT false positives from generic BitTorrent MIME strings and gate debrid lease recovery, Steam OAuth data, and game-provider branding and license notices behind the unsigned build profile.
- Remove excluded Stremio and Premiumize logo aliases from the Apple Store profile and scan for exact provider endpoints, client classes and game routes instead of generic brand words that can occur in unrelated localized or third-party strings.

- Test the Linux Dolby Vision renderer pairing and HDR-first/SDR recovery order.
- Remove Stremio catalog IDs and source bindings from Apple Store runtime lists while preserving the full integration in unsigned builds.
- Prefer each platform's Dolby Vision route, then compatible HDR10/HLG output, with verified SDR last; gate Linux P7 FEL on the active paired engine and `opengl-next`, and preserve the local HDR base-layer retry when only audio was transcoded.
- Import the Dolby Vision output target in the playback source resolver and declare its local negotiation callback as a function; retain the tested SDR-route compatibility wrapper.
- Make the hosted AppleDouble cleanup test tolerate a Git object-prefix directory already created by its fixture commit.
- Apply the repository's pinned Dart formatting to Plex library and playlist conversion calls.
- Detect enabled HDR mirrors in KDE Wayland at launch so playback uses the HDR path when the virtual desktop source reports SDR; preserve explicit output overrides and HDR fallback when native DV output is unavailable.
- Add translucent arrows to the Discover hero so featured items can be cycled manually.
- Wrap Discover hero arrow navigation from the first and last featured items.
- Fall back from a stalled Windows game-streaming hardware decoder when it returns input credits but produces no video frames.
- Use Ubuntu APT by-hash indexes in build and Snap lanes to avoid mirror-sync checksum mismatches.

- Refresh iOS and macOS CocoaPods lockfile checksums after adding the signed App Store-only plugin exclusion helper.
- Preserve tvOS App Store version/build overrides through Xcode's final bundle metadata sync.
- Block Stremio/debrid/torrent provider entry points, restored IPTV recording schedules, and direct IPTV recording services in Apple Store builds while leaving unsigned Apple builds unchanged.
- Compile excluded Stremio/debrid/torrent, Steam/Moonlight and RomM labels out of Apple Store localization bundles, omit matching libtorrent/Steam/Moonlight notices from Store assets and the license page, and preserve them in ordinary builds.
- Prune excluded Apple Store translations and provider marks only during Store archives, block restored debrid/cloud leases and companion game protocols, and reject Store IPA/macOS Flutter AOT binaries containing excluded feature markers.
- Fix Tizen ARM package builds and localize OverDrive and file-source controls.
- Include the versioned candidate tag in Android Moonlight source receipts before a release tag exists.
- Fix iOS Siri media resolution and macOS Steam plugin teardown for current Apple SDKs.
- Update fastlane's Addressable dependency to 2.10.0 to fix GHSA-fccw-gx6q-mh6c.
- Filter Xcode's Apple-only VFS stat-cache hint from Clang-Tidy's compilation database.
- Invalidate the incomplete hosted Linux APT cache and prepare FluidSynth's alternative directory before package restoration.
- Skip unnecessary Ubuntu translation indexes during packaging to avoid mirror-sync size mismatches.
- Keep release workflow run names within GitHub expression parser limits.
- Reject direct Moonlight game discovery results after the requesting profile is retired.

- Prepare restricted Apple App Store builds: make the restricted profile opt-in so unsigned Apple builds retain full features; remove Stremio/debrid/torrent and game/emulator access and native packages, plus the public IPTV playlist preset, from Store builds; retain user-authorized IPTV and personal media-server playback; disable IPTV recording and local time shift; verify Store binaries exclude the preset; and align Apple listing copy and screenshots with the shipped features. Keep the source release identity separate from an App Store-only version/build override, and verify that identity before uploading to App Store Connect without submitting for review.

- Fix the local publication cover null check and clear current Dart analyzer and native macOS/tvOS lint violations.
- Fix EPUB spine item lookup, guard HDR10+ capability access on Android 10+, refresh Apple pod locks, and keep workspace qualification aligned with the native launch helpers.
- Keep SwiftLint validation within hosted runner argument limits and correct current unbaselined Swift findings.

- Allow the Timeways billing ingress checker to probe Roku account capability alongside the other supported storefronts.

- Report the HTTP status when a requested billing-store capability is unavailable, and align Timeways, lifetime-account and Paymentwall handoffs with the deployed test-only sandbox and disabled production/account routes.

- Add an isolated Paymentwall sandbox checkout that records signed test delivery without granting production lifetime access, using the merchant's catalog SKU and correctly encoded SDK parameters while preserving the cross-platform grant ID.

- Replace the LG system-browser gift handoff with a Pleazyng-owned WPE checkout window on compatible packages. Add a Roku SceneGraph development channel with media playback, on-device Pleazyng account access, and gated Roku Pay gifting.

- Add review-gated gift-by-email purchases through Amazon Appstore and Samsung Checkout, plus app-initiated Paymentwall checkout on LG webOS and Stripe checkout on Windows.

- Add native gift-by-email checkout to qualified Apple App Store and Google Play builds, with store payment verification and purchase recovery.
- Keep picture-in-picture playback at the current episode when auto-play next is disabled, and let Watch Together room completion and end-credit skipping follow the shared media state. Adapted from upstream contributions by [@edde746](https://github.com/edde746) in [#3150](https://github.com/edde746/plezy/issues/3150) and [#3147](https://github.com/edde746/plezy/issues/3147); see [upstream attribution](UPSTREAM_ATTRIBUTION.md).

- Add an optional gift-by-email checkout with verified payment, a single-use claim link and refunds that revoke the gifted seat. Store availability is configured per deployment.

- Browse Connectors in a responsive grid with provider icons, search, category filters, setup requirements, and direct routes to each integration.
- Give every connector card reusable Pleazyng artwork and use unmodified provider marks where their published terms cover the placement.

- Keep the connector drawer focused on in-app integrations. Open Apple Music there on supported iPhones and iPads with standard Apple Music permission.

- Repair storefront and streaming links, show destinations for the selected country, and use browse pages when no title is supplied.
- Show tracker and cloud sign-in setup requirements, test a user-hosted relay from Services, and verify a file source before replacing its saved connection.
- Prepare configured public provider registrations in release builds. Keep title links usable without Watchmode.

- Link verified Microsoft Store durable purchases to the optional Pleazyng account and renew their Collections keys on the billing service.
- Isolate shared-host billing behind a Unix socket, a restricted filesystem and a dedicated service identity. Keep gifting on a private operator socket.
- Add a hardened Nginx ingress template and path-specific Cloudflare Tunnel guidance for deploying account coordination beside existing billing routes.

- Extend the full-app trial to 31 days for store builds, measured from the original trial start.
- Link eligible lifetime purchases to an optional Pleazyng account on enabled storefronts. Support access on other devices, independent store restore and account deletion.

- Update the pinned apt package cache action used by release builds.

- Keep known-compatible P8.1, P8.2 and P8.4 HEVC base layers on local Linux playback, and confirm P8.1 RPU effects plus automatic synthetic P7 FEL pairing through the locked embedded renderer. Reference color accuracy, Profile 8.2/8.4 RPU reshaping and physical HDR output remain unqualified.

- Detect Dolby Vision in sparse Plex, Jellyfin and Emby metadata, keep Profile 5 on supported local mpv renderers, and reject SDR fallback playlists that still advertise Dolby Vision.
- Match tvOS output to the display's available HDR modes, and return to the desktop when an owned Linux HDMI handoff cannot play.
- Keep Dolby Vision and BT.2020 out of Vega's SDR smoothing stage. Retry rejected HarmonyOS HLS opens once with the SDR preference.
- Keep eligible Dolby Vision Profile 5, 8.1 and 8.4 titles on Apple's AVPlayer path. On Apple TV, match the HDMI display mode to the current title when Match Content is enabled.
- Accept valid untagged SDR-only HLS masters for Dolby Vision compatibility playback, check normal and I-frame variant range signaling, and report rejected mixed or non-SDR output accurately.
- Add Linux native Dolby Vision playback through a configured CB1 direct-display session, with TV-led and supported player-led modes. Includes the Pleazyng bridge, connector-state verification, resume on fallback and credit to [@CroqueMr](https://github.com/CroqueMr) for [CB1](https://github.com/CroqueMr/libreelec-CB1) and [@snrgarb](https://github.com/snrgarb) for the [CachyOS session port](https://github.com/snrgarb/kodi-standalone-dv-patch).
- Retry a compatible local Dolby Vision base layer after a confirmed video failure, with a verified server SDR rendition where available. Handle HDR10, HLG and SDR base layers, including offline playback through supported local engines.
- Retry Linux Profile 7 playback with a native base-layer-only graph and HDR10-compatible rendering when full enhancement-layer pairing fails.

- Parse valid payment histories from Paymentwall's legacy endpoint so LG billing can verify purchases when the provider labels a JSON response as HTML.

- Keep Windows installer and Chocolatey packaging running after optional release-gate skips, and recover those packages from the verified source x64 checkpoint without recompiling the app.

- Add reusable Homebrew recovery for exact successful macOS release checkpoints and verified platform assemblies, while preserving the v3.0.51 recovery proof.

- Requalify an interrupted Apple release on hosted Macs and reuse the original verified packages across every platform. If the original tvOS package is cancelled before hosted runner acquisition, rebuild only that unsigned package from the same source.

- Continue a qualified release from its verified unsigned tvOS and Windows package outputs after artifact validation stops before publication, preserving exact source and provenance checks.

## [3.0.52] - 2026-11-25

- Update release packaging to version 3.0.52 on all supported platforms.

- Recover the v3.0.51 Homebrew Cask from the exact published macOS app, adding a notarized and attested supplemental DMG while preserving the original release assets and enabling digest-checked upload recovery.

- Cancel pending Steam relay connections when permission ends and retry relay hosts that connect but never acknowledge readiness.
- Keep Steam datagrams moving over the relay when the UDP route expires or a direct send cannot queue the packet. Try other IPv4 addresses for a Steam computer before deciding its local route is unavailable.

- Retry remote-stream journal writes when another engine holds SQLite's writer lock. A preparation that expires while waiting cannot renew its lease or save another checkpoint.
- Restore the remote-stream settings reset for unreadable journals, preserve settings another engine already repaired, and let the worker process healthy profiles after a damaged one.

- Let the last IPTV recording write finish before closing the file when Stop is pressed or a recording reaches its deadline.
- Play 4K Dolby Vision Profile 8.1 titles on players that can use their HDR10 base layer, without requiring a server SDR conversion.

- Preserve playable parts when a stacked download loses a file. Retry fetches the missing parts and marks the item complete once the whole stack is available. Completed downloads show 100% after reopening the app.
- Refresh orphan-download reviews when download ownership changes, omit files that disappeared or changed while a review was paused, and honor cancellation through the end of the scan.

- Keep complete playlists in offline sync and native music playback when Plex, Jellyfin, or Emby omits the total count. Malformed replies preserve the existing offline playlist, and batch removal stops before deleting entries if the listing is incomplete or inconsistent.

- Requalify an interrupted Apple release on hosted Macs and reuse the original verified packages across every platform.

- Keep authenticated artwork requests separate in the disk cache and store opaque identifiers for artwork URLs and explicit cache keys. Existing account-specific posters remain available offline.
- Share one seek-preview memory budget across the files of a stacked Plex title, prioritize the playing file, and release preview archives independently of cached thumbnail images. Plex and Emby now discard stale loads and invalid thumbnail indexes.
- Recognize explicit multi-episode filename ranges, ignore chapter labels for other seasons, and preserve overlapping edits to manual episode start times.

- Include offline reading and listening edits in recovery backups. Restoring a backup preserves conflicting local edits and restores publication and Discovery data together, including larger combined backups.
- Tie WebDAV progress updates to the file revision each reader saw and keep oversized annotation updates from making remote state unreadable.
- Keep a disconnected podcast account disconnected after a delayed login, run podcast sync for the newly selected profile, and retain feeds that were resubscribed to during playback.

- Compile and stage the iOS simulator’s Dolby Vision runtime before the native test build and reclaim dependency build scratch so hosted Macs have room to finish qualification.

- Build and verify the universal MilkRust runtime before macOS app compilation so its logs and timeout are independent of Xcode.

- Preserve explicit word-to-cue links when caching generated subtitles. Keep cached transcripts within their profile and protect concurrent saves.
- Keep karaoke preparation moving after a job-state write fails, allow a removed job ID to be used again, and recover healthy jobs when another snapshot is damaged.
- Honor Steam Cloud and Steam Families authorization deadlines during requests, require a fresh review if a family change expires during refresh, and stop stale save downloads at the listed size.
- Confirm Steam Cloud setting changes on a Decky host only when the final observed setting matches the request.

- Keep named Linux and Windows settings files separate, preserve simultaneous settings changes, and report failed saves. Linux now gives only the owner access to newly written preferences and credential recovery files.
- Replay watch changes queued during an existing sync, wait for active replay during shutdown, and retry when the first server actually connects.
- Release the Extras helper’s SQLite lock when its daily request budget is exhausted and rebuild damaged cached discovery results.

- Allow remote navigation between source-setup fields on Android TV without reopening the keyboard.

- Pass the required virtual-collection type when browsing RomM libraries.

- Keep IPTV watch positions separate for same-named profiles. Plex Home users sync across devices after a rename. The new settings start from each device’s saved positions because older cloud entries identify profiles only by display name.
- Preserve progress for IPTV providers configured on another device, keep overlapping sync requests, and stop pending syncs when the profile changes or sharing turns off.
- Preserve Home layout preferences added by newer clients and pause uploads when the account uses an unsupported layout version.
- Keep the last readable karaoke session backup after recovery and serialize saves from overlapping sessions.

- Make relay log and poster uploads recover from storage lookup failures. Publish uploads from private temporary files, verify file type and size on download, and apply the poster upload size limit when restoring the cache.

- Use Ubuntu’s patched libssh libraries in the Linux Snap and check both runtime copies before Store publication. [USN-9187-1](https://ubuntu.com/security/notices/USN-9187-1)

- Update release packaging to version 3.0.51 on all supported platforms.

- Build signed iOS and tvOS App Store packages directly in focused Store runs, saving the developer builds for GitHub release runs.

- Keep Samsung TV playback from retrying the player's default volume at startup and initialize the mpv fallback with the required numeric locale.
- Fill the bars around video with black when the TV mpv fallback renders to a texture.

- Keep WebDAV backup credentials private to their configured profile. Older device-wide destinations must be entered again. Serialize settings restores and apply the same 4 MiB limit to local and cloud settings files.
- Stream artwork, playlists, reading lists, podcast subscriptions, source recovery files, certificates, subtitles, media extension manifests and game saves within their import size limits. Metadata artwork now shares the 10 MiB playlist artwork upload limit.
- Keep opaque server and media identifiers inside their offline download directories and preserve sidecar lookup for extensionless videos in dotted folders.
- Prevent interrupted IPTV recovery from finalizing another recording’s playlists and stage recording writes in private temporary directories.

- Honor smaller music prefetch quotas on cache hits and resume same-track prefetch after clearing the cache.
- Limit relay room snapshot reads to 4 MiB and save reconnect state with owner-only file permissions.
- Make interrupted macOS notarization restores retryable and stream archive verification to bound memory use.

- Bound metadata responses while downloading them, validate sign-in destinations, and update the relay WebSocket dependency for GO-2026-6278.
- Fix macOS compilation recovery when another platform overrides shared build flags and verify the complete multiline Mac flags.

- Offer MPV smoothing only on MPV backends and label Neural smoothing by the available GPU and NPU hardware.

- Apply playback motion smoothing changes before closing the settings sheet and log renderer acceptance, deferral, and failure. Honor explicit desktop MPV smoothing at even frame-to-refresh ratios.

- Bundle both verified 1080p Neural models in the desktop build inputs so a model host outage cannot interrupt packaging.

- Update GitHub release packaging to version 3.0.50 on all supported platforms.

- Update the vendored wakelock package’s Linux D-Bus development lock to 0.8.1.

- Regenerate the wakelock platform bindings with Pigeon 30.0.4.

- Update Ruby setup to 1.342.0 for Store and Play qualification workflows.

- Update the GitHub Actions Java setup to 6.3.0 and keep the Windows native JDK check aligned with the pinned action.

- Update the optional karaoke audio analysis environment to librosa 1.0.1.

- Update the Google Tensor LiteRT AOT compiler nightly to its November 17 build.

- Update the GitHub Actions Go setup used by CI to 7.1.0.

- Raise the Android model exporter to NumPy 2.4.6 while retaining compatibility with its Python 3.11 Torch wheel.

- Update the reader integration test browser tooling to Playwright 1.65.1.

- Update GitHub Actions artifact downloads to 8.0.2 for release assembly, foldable Android checks, and the macOS Store build.

- Remove the unused browser sign-in label from the translation catalogs.

- Open the music mini-player’s Play on device picker inside the active profile.

- Save desktop motion smoothing choices when the current renderer cannot switch live, clarify MPV and Neural options, and reduce desktop MPV blending.

- Keep Plex sign-in on TVs in the QR flow and show the same QR code when browser launch fails on other devices.

- Add a Stop button beside the video playback controls by default. Hide it under Playback settings → Behavior.

- Automatically try Plex conversion once when Original playback fails to start with HTTP 500. Pleazyng adapted the fallback from [Plezy PR #2911](https://github.com/edde746/plezy/pull/2911), contributed upstream by [@yellowleadarr](https://github.com/yellowleadarr) with the uncapped request refined by [@edde746](https://github.com/edde746).

- Report playback HTTP 500 as a server error without attributing it to a bandwidth or transcoding limit.

- Check iOS and tvOS App Store upload readiness independently.

- Prefer Google's Maven Central mirror in Android emulator integration checks to avoid transient CI failures when Maven Central rate-limits requests.

## [3.0.49] - 2026-11-22

- Fix TV MPV patch ordering so the source tree exists before shared subtitle and webOS NDL patches run, install ImageMagick for Flatpak icon generation, and keep iOS Simulator motion playback tests off the simulator's crashing MoltenVK shared-memory path.

- Stage the checksum-pinned Android mpv AAR through the authenticated GitHub asset API and verify it before Gradle consumes it, avoiding the public release redirect that returned HTTP 403 in the automotive bundle job.

- Provision the pinned Flutter SDK and dependencies in the isolated reader browser job, use the hosted Chrome binary for plugin browser tests, and correct ComicInfo indexes and scan dimensions in the real reader fixture.

- Keep the 40 GiB APFS scratch requirement for private Apple runners while using the existing 20 GiB Apple CI floor on GitHub-hosted Apple runners, so the Xcode 27 lane can start with its actual available workspace capacity.

- Protect the persistent macOS App Store signing keychain with PBKDF2 instead of a fast, unsalted password hash.

- Repair CI and Apple compile failures after integration: refresh the SwiftLint baseline and localization coverage counts, match concurrency checks to current cancellation policy, and remove duplicate podcast imports and test declarations.

- Update the Android Gradle wrapper and split Apple motion tests to keep native validation passing while reducing the Swift lint baseline.

- Avoid duplicate mpv display refresh-rate writes when concurrent display notifications report the same mode, and update the Android test-only Robolectric dependency to 4.18.1.

- Fix a player-controls startup assertion when reading the active display and hinge before Flutter finishes mounting the controls.

- Preserve the saved per-show audio and subtitle choices when their stored data is unreadable. Playback continues and reports the unsuccessful preference write.

- Use consistent app-symbol icons across IPTV, sports and recording controls.

- Remove obsolete podcast import and motion smoothing localization messages.

- Defer playback window-size lookup until Flutter attaches inherited view data, preventing video controls from failing during initialization.

- Apple MPV playback now tries GPU and software frame mixing if the VideoToolbox capability check is unavailable. The Dolby Vision runtime reports its motion support separately. On the iPhone simulator, MPV uses software mixing when the simulated Metal driver cannot copy interpolated frames for display.

- Xtream connections can use the provider’s live-only catalog, including category names and correctly escaped stream paths. Pleazyng tries the other provider endpoint when the selected API or playlist is unavailable. Inspired by the [M3U Web Picker provider loader](https://github.com/zschmook/m3u-web-picker/blob/8822e68538ac91ab25bf805a74fa6bacdc2b7897/src/core.py) from [Zachary Schmook](https://github.com/zschmook) and contributors.
- Import provider playlists up to 96 MiB and 50,000 stations and local files up to 50 MiB. Large playlists parse off the UI isolate. Relative guide and stream links follow a provider’s final playlist URL after redirects. These limits follow the [v49 provider settings](https://github.com/zschmook/m3u-web-picker/blob/8822e68538ac91ab25bf805a74fa6bacdc2b7897/src/settings.py) from [Zachary Schmook](https://github.com/zschmook) and the M3U Web Picker contributors.
- Schedule recurring IPTV programmes on this device from the native guide and manage the rules in Recordings. The scheduler matches guide updates, avoids duplicate episodes and preserves one-off or active captures when a rule is removed. Independently implemented from the [M3U Web Picker DVR](https://github.com/zschmook/m3u-web-picker/blob/8822e68538ac91ab25bf805a74fa6bacdc2b7897/src/dvr.py) behavior by [Zachary Schmook](https://github.com/zschmook) and contributors.

- Browse upcoming guide-listed sports fixtures, choose among simultaneous feeds and follow teams per profile. Organize stations into overlapping custom groups, filter by provider group or low bandwidth, and export matching unlocked channels. Choose ordered backup sources for live playback. Recovery matches station IDs or compatible full names and opens each backup with its own playback headers. Inspired by [M3U Web Picker v49](https://github.com/zschmook/m3u-web-picker/tree/8822e68538ac91ab25bf805a74fa6bacdc2b7897) by [Zachary Schmook](https://github.com/zschmook) and contributors.
- Import or paste local M3U playlists, curate filtered channel sets, reorder the lineup independently of favorites, and export visible, unlocked channels as M3U and XMLTV. Higher-priority XMLTV sources own the full airing window. Independently implemented in Pleazyng, inspired by [M3U Web Picker](https://github.com/zschmook/m3u-web-picker/tree/8822e68538ac91ab25bf805a74fa6bacdc2b7897) by [Zachary Schmook (@zschmook)](https://github.com/zschmook) and contributors.
- Restore the active live channel, pause intent and available broadcast time after mobile process loss. Reconnect the original Watch Together member using the authenticated room protocol from [@edde746’s upstream OpenWatchParty SDK](https://github.com/edde746/openwatchparty/tree/main/sdk/dart).
- Adapt Android PiP transitions and HDR decisions to the active pane, keep iPhone external playback on its own screen, and recognize embedded Windows display panels. A Windows playback setting lets owners identify a continuous folding panel’s hinge direction.
- Add a native HarmonyOS NEXT player for local files, direct media URLs and direct-play Plex, Jellyfin and Emby libraries. It supports fold and tri-fold layouts and system picture in picture.

- Try the next available OpenCL device when a TV motion kernel fails during playback, then use software if the remaining devices fail.
- Provision the matching Samsung SDK for x64 emulator tester builds and link host build tools with the host compiler.
- Restore an interrupted mobile movie or episode from OS-saved state, including its position, edition and pause intent, after checking access for the active profile. A normal Back or replacement discards the old playback task.

- Keep Watch Together invitations in the initiating profile, honor Stop during a pending selection, and close the guest player when reconnecting to a room the host cleared.
- Preserve completed plays and explicit watch choices across reconnects.
- Respect library and server visibility in saved Home collections, assign Jellyfin collections to their members’ libraries, and show music pins from every eligible account.
- Honor Pause during phone interruptions, show playable downloads on Android Auto, and clear stale Linux track artwork and metadata. Restore cached cloud folders, open videos in large Premiumize folders and honor ComicInfo page order and deletion flags.
- Keep WebVTT word timestamps and adjacent cues aligned through subtitle corrections. Apply LRC offsets throughout the song and let users approve individual HTTP podcast subscriptions during OPML restore.
- Cancel settings imports when their initiating profile changes, relocate Linux image loaders with a portable installation, and show skipped releases when checking for updates manually.

- Allow a manual iPhone-only motion test and prefetch its checksum-pinned SQLite simulator library.
- Add an iPhone simulator regression test for changing motion presets and turning smoothing off during AVFoundation playback.

- Fix Linux Neural falling back to CPU on systems where the bundled WebGPU provider can run the model.

- Protect shared episode downloads when deleting media or signing out of Plex. Retain failed cleanup for retry, remove cancelled multipart downloads, and release local HLS archives when a profile is removed.
- Preserve existing anime tracker entries when toggling watchlists, merge independent Jellyfin metadata edits, and keep video bookmarks with their editions. Older bookmarks can be assigned to a version explicitly.
- Preserve manually grouped audiobooks through rescans. Sync reading progress, EPUB completion and WebDAV bookmark changes without letting a single invalid progress record block other titles.
- Keep the previous TV guide after an unusable refresh, honor schedule corrections and recording windows, and check recording duration before accepting a timer.
- Route mixes, radio and sleep timers to the selected music receiver, count listening once, and keep a paused queue paused when removing its current song. Restore Jellyfin audio playlist removal and collection pagination on capped servers.
- Preserve non-ASCII settings in WebDAV restores, overlapping TV subtitles and delayed Samsung captions. Discard cancelled virtual-keyboard edits and retain selected lyrics when importing MIDI karaoke.
- Enable motion processing during eligible playback on Android and Fire OS, desktop MPV, and LG and Samsung TV MPV. Change TV mixer strength while watching. On LG, the original hardware plane keeps playing while the filtered texture prepares.

- Add an experimental direct-URL motion player for Amazon Vega OS with WebGL and CPU blending. Vega device playback still needs verification.
- Apply decoder motion-vector settings before switching decoders when changing Neural during Android or desktop playback.
- Include FFmpeg motion-compensated interpolation in the bundled Linux, Android and Apple playback engines for eligible motion presets.
- Apply MPV smoothing toggles and Motion clarity preset changes during eligible Linux and Windows playback, including titles started with smoothing off.
- Adapt video, music, Steam streaming, browsing and reading to separating folds and physical hinges. Keep the active player and detail view during live window resizing. Add compact cover controls and a Samsung Flex Window music widget.
- Build iPhone releases with the Duo SDK and validate the SDK inside the IPA. A second iOS app window can browse the active audio catalog and send playback to the existing session.

- Open individual Plex and Jellyfin photos full-screen and browse nested photo albums with pagination. The viewer bounds decoded images and uses the profile navigator’s Back handling. [jmtagarro](https://github.com/jmtagarro) proposed [Plezy PR #3020](https://github.com/edde746/plezy/pull/3020).

- Allow the finish clock next to remaining time to be hidden independently on desktop, touch and remote controls. Existing users keep their visible finish clock. [jtlopezdev](https://github.com/jtlopezdev) proposed [Plezy PR #3070](https://github.com/edde746/plezy/pull/3070).

- Give long TV summaries the available width while keeping titles, metadata, actions and the fork’s directional layout in their existing columns. [smee2018](https://github.com/smee2018) proposed [Plezy PR #3087](https://github.com/edde746/plezy/pull/3087).

- Reconcile the macOS video layer with actual window visibility after PiP closes. Preserve explicitly hidden, sleeping and occluded states and restore playback activity only for visible playing video. [wthueb](https://github.com/wthueb) proposed [Plezy PR #3008](https://github.com/edde746/plezy/pull/3008).

- Allow users to withdraw their own pending film or TV request. The client rechecks the request, owner, title and edition before deleting the request record. Library files remain under the server administrator’s control. [wetpas](https://github.com/wetpas) proposed [Plezy PR #3111](https://github.com/edde746/plezy/pull/3111).

- Desktop users can select or reset the screenshot folder. macOS remembers the user-approved folder with a security-scoped bookmark, and mpv retains its Pictures default. [NoahBK](https://github.com/NoahBK) proposed [Plezy PR #3095](https://github.com/edde746/plezy/pull/3095).

- Prefer exact regional audio and subtitle matches before language-only and cross-region fallback, and carry regional preferences through Plex account settings and subtitle search with localized language names. [strata-scribe](https://github.com/strata-scribe) proposed [Plezy PR #3005](https://github.com/edde746/plezy/pull/3005).

- Allow authorized Plex owners to refresh one item. Cache invalidation and detail updates check the selected server, session and settled item ID. [denizt](https://github.com/denizt) proposed [Plezy PR #3118](https://github.com/edde746/plezy/pull/3118).

- Apple TV users can choose static Top Shelf artwork for every profile. The extension and publisher honor the device setting alongside existing PIN and profile restrictions. [veresvit](https://github.com/veresvit) proposed [Plezy PR #3092](https://github.com/edde746/plezy/pull/3092).

- Show a profile-scoped reconnect notice for permanently invalidated tracker sessions. Keep the encrypted vault and ordered credential writes, and clear the warning on sign-in or intentional disconnect. [NoahBK](https://github.com/NoahBK) proposed [Plezy PR #3058](https://github.com/edde746/plezy/pull/3058).

- Play ordered or shuffled video playlists from fork links while retaining server and active profile ownership and the existing music routes. [davidmarcantonio](https://github.com/davidmarcantonio) proposed [Plezy PR #3130](https://github.com/edde746/plezy/pull/3130).

- Applied upstream sentence casing to imported shortcuts and grouped all language variants in the existing fork picker. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/b5144834d19b695cb5e0334e3dfdfb820269b9cd) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Integrated 1,901 applicable European Portuguese translations and CLDR regional routing while preserving fork translations and the separate Brazilian catalog. [luismiguelopes](https://github.com/luismiguelopes) contributed [the original change](https://github.com/edde746/plezy/commit/88bd8467ff4051be3a25794ff95ccb31c8b27a01) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Build hosted iOS release IPAs on the Xcode 27 image and check the effective iOS SDK on both hosted and selected signing runners. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/36f9ae3e31f580c642640dc67e7686215fd054ae) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Use volume-specific reclaimable capacity near the storage floor on iOS and macOS, with bounded sampling and the existing guarded write and staging paths. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/18a6637ce2cf978dff30422252d524dd2c2fda4f) to upstream Plezy. Pleazyng integrated the behavior for this fork. The vendored implementation also adapts [edde746’s downloader commit](https://github.com/edde746/background_downloader/commit/4f361e91f3cb79b7e48486b6397e43974b6e0452).

- Read Plex’s live deletion capability from the server root and reject confirmation when the active authentication session changes during the request. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/ad4518e66efd2609ce2272811af624039d127f84) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Rearm a storage-stopped queue only once per explicit download request, skip blocked sync-rule passes, and keep in-flight retries from clearing the storage error. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/54f135fe46f1aed4edc36a04241152fc9cac7bf5) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Constrain long multi-server subtitles inside the compact library picker while preserving full library choices. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/e0a2a8e9f34872920d8a60394cc1bca9827f75d7) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Use a nonthrowing version resolver for room identity and wire metadata, preserving the Pleazyng client name and existing Jellyfin onboarding fallback. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/d78b6d806e3ebf60881999564def7cad969722b5) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Rasterize the Discover backdrop gradient while retaining the fork’s responsive artwork and theme stops. [a-j-jones](https://github.com/a-j-jones) contributed [the original change](https://github.com/edde746/plezy/commit/77f11b86f06a3cd7ec73072dfc9c60bb6c985eb5) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Avoid starting unused built-in mpv scripts on Android while keeping explicit video-core configuration overrides. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/4c3c25b8233bb887d7224b3844f3763a88b720c5) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Batch demuxer refills only for uncached app-owned downloads, respecting custom mpv options and resetting the property on subsequent opens. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/3bf8c2752739a83cb5038fef9287bd6aac7d1e19) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Prefer precise 50/59.94/60 Hz modes for matching 25/29.97/30 fps video while preserving the existing frame-rate setting and motion-generated output path. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/e883c3ca5e170c2d5810c98d68803c586a97a270) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Register the video-only external display scene on supported iOS 27 SDKs and preserve the older scene-delegate path. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/23778fade45fc046cdd77d274d501dd0a0643e07) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Keep the TV profile menu, Retry and sidebar reachable when Home has no server rows, including the fork’s cloud-only rail. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/8310991fa14f0cbac9c71cfb494d028d4314c7ff) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Prompt on resume when a TV hosts the companion remote, while allowing its connected or reconnecting controller to resume normally. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/5d5f03c00c82da91c86e900dbe931516262b23f9) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Reuse the registered Plex client when a server returns with the same authentication and profile scope, so active playback keeps reporting progress. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/b179440450941150da98623e3a4fe3d2aebe900e) to upstream Plezy. Pleazyng integrated the behavior for this fork.

- Retry sleeping Plex servers after profile binding and resume with bounded, profile-aware backoff. [edde746](https://github.com/edde746) contributed [the original change](https://github.com/edde746/plezy/commit/4640404ce3c79d3a73271392cc6d5d18ca8ebedc) to upstream Plezy. Pleazyng integrated the behavior for this fork.
- Fix a webOS MPV crash when the Flutter renderer requests a retired video texture. Apply the OLED motion preset to eligible TV MPV sources and retry playback without smoothing if the first filtered frame fails.

- Add hardware-probed motion blending to the LG webOS and Samsung Tizen MPV players, with software fallback and provider diagnostics. Add a libplacebo GPU route for Apple MPV smoothing and for devices without VideoToolbox interpolation support. Try software neural inference after eligible hardware providers on Android, Fire OS, Windows and Linux.
- Keep Home layouts, pending watch actions and tracker updates with the account that made them when profiles switch or storage goes offline.
- Preserve the selected edition, part, subtitles and resume position across downloads, Cast handoffs and external playback. Only offer audio sync on playback engines that apply the adjustment.
- Recover interrupted network downloads safely, cancel remote Plex conversions, and improve access to FTP libraries, Google Drive shortcuts, S3 folders and previously indexed podcasts.
- Preserve audiobook and reading progress on unavailable files. Restore IPTV recording and tuning for affected profiles, label TV keyboard actions for screen readers, and show the actual results of local and network settings restores.

- Keep manual app-store review submissions tracked separately from successful artifact uploads.
- Reuse completed Apple, Android, Windows and Linux jobs across release retries. Package formats, relay architectures and independent store deliveries can proceed in parallel.
- Remove unused download and music helpers and restore a clean analyzer run. Behaviour is unchanged.

## [3.0.47] - 2026-11-21

- Keep landscape-oriented Steam streaming optional for app installation so Google Play does not filter devices without landscape hardware.
- Retry truncated GitHub API responses in the Apple JIT queue controller so transient JSON failures do not strand release jobs.
- Revalidate macOS packaging recovery receipts against live source runs and artifact inventories when refreshing published release facts.
- Recover a failed Tizen package by rebuilding only that artifact from verified current source while reusing the other platform outputs.
- Fetch pinned Tizen Linux V4L2 headers through a checksum-verified mirror when GitHub raw content is rate-limited, and retain passing platform outputs during packaging recovery.
- Retry transient Discord release dispatch failures so a published core release is announced without cutting another version.

## [3.0.45] - 2026-11-21

- Revalidate macOS packaging recovery receipts against live source runs and artifact inventories when refreshing published release facts.
- Align the pinned x64 and ARM64 WebKit helper packages with Ubuntu 24.04's current updates archive, keeping Linux release artifacts and package-channel repackaging byte-matched.
- Complete the explicit fresh-install onboarding choice in native aerynOS release qualification before connecting its Jellyfin fixture.
- Retry truncated Jellyfin startup responses and support shallow core checkout ancestry in the aerynOS source pipeline.
- Match Apple native test dependency-cache paths to the normalized platform slugs on all runner types.
- Keep the unsigned iOS developer IPA build available when the separate Store signing preflight fails.
- Recognize the split Apple native CI job when cleaning its task-owned source workspace.
- Keep the complete unsigned Apple core release moving when Store signing preflight or packaging fails, and report the blocked Apple Store channel separately.
- Scope release concurrency to the immutable candidate so a superseded run cannot hold newer release work behind its queue, and correct platform recovery identities and artifact preservation.
- Reuse verified Android artifacts during platform recovery, give macOS recovery and assembly runs distinct identities, accept documentation-only guidance updates when validating reusable artifacts, and assemble from a verified fresh macOS rebuild when the original checkpoint could not be uploaded.

## [3.0.44] - 2026-11-20

- Split Apple native qualification into independently rerunnable iOS, macOS, and tvOS jobs; preflight signing and reusable artifact provenance, build captured candidates alongside qualification, resume from verified attempt history, and checkpoint macOS/tvOS artifacts and notarization state.
- Rebuild amd64 and arm64 Snap packages from refreshed Ubuntu 24.04 packages to address USN-9152-1.

## [3.0.43] - 2026-11-20

- Keep a verified WebOS IPK in recovery release assembly while skipping its rebuild.
- Convert the reused unsigned iOS artifact run identity into the verifier's exact run-ID option during release assembly.
- Put the checksum-pinned webOS Ninja first on PATH during IPK packaging so FreeType's CMake build cannot select the incompatible depot_tools Ninja.
- Run exact-source Apple native release qualification on the private Apple Silicon JIT when signed App Store builds are explicitly requested; keep unsigned and standalone CI on hosted Macs.
- Install and exercise the signed Amazon APK in an Android TV emulator before allowing store upload.
- Archive the pinned MilkRust source before native compilation so Apple packaging cannot trigger a late lazy fetch from a failed GitHub connection.
- Add a checksum-verified LibreOffice mirror fallback for FreeType so webOS builds continue when runner egress blocks SourceForge.
- Prepare the Apple release scratch environment before source staging so iOS and macOS builds receive the hosted local APFS workspace paths.
- Allow the Apple staging helper through both immutable-tag recovery guards.
- Accept the hosted Apple source subtree in the sidecar cleanup guard.
- Keep hosted Apple source checkouts under canonical `/private/tmp` so native-asset install-name updates fit the bundled macOS dylib headers.
- Bound the pinned macOS Flutter SDK download and report slow range progress so hosted Apple setup cannot hang indefinitely on a slow byte stream.
- Fetch the checksum-pinned webOS libpng source from the LibreOffice mirror when the restricted runner proxy blocks SourceForge.
- Fetch webOS's checksum-pinned libxml2 source from the verified MacPorts mirror when GNOME downloads return HTTP 403.
- Stage the checksum-pinned webOS dav1d archive from a hosted runner so restricted JIT egress cannot block the build.
- Route WebOS-only recovery through its explicit build/reuse input while preserving every other platform artifact.
- Allow the signed-release recovery regression check alongside the immutable release tag's infrastructure changes.
- Keep that recovery regression test in the verified platform-reuse allowlist as well.
- Carry the explicit WebOS rebuild choice through local release orchestration into workflow dispatch.
- Run WebOS recovery after intentionally skipped candidate jobs and retain the canonical title the JIT broker recognizes.
- Allow verified release recovery to reuse tagged platform artifacts after infrastructure-only Apple and webOS fixes.
- Reuse an attested unsigned iOS IPA from a successful recovery run while rebuilding only the failed release platform.
- Resolve release qualification issues found during the 3.0.42 build.

## [3.0.39] - 2026-11-18

- Fetch webOS's checksum-pinned bzip2 source from the verified GStreamer mirror when sourceware.org blocks the build runner.
- Prevent Android App Bundle packaging from exhausting Gradle heap by limiting ZIP compression parallelism and allocating a larger CI heap.
- Keep unsigned Apple CI qualification on hosted Macs when signed App Store builds select private Apple JIT.
- Fetch private iOS and macOS release sources by exact commit to local APFS so builds do not traverse the source checkout over NFS.
- Check required iOS App Store provisioning entitlements before compiling the signed store artifact, so stale profiles fail at setup instead of during archive creation.
- Route explicitly selected Apple release qualification through the private ARM64 JIT runner with run-bound admission and isolated scratch cleanup; standalone CI remains on hosted Macs.
- Use the supported `job.status` context for cleanup in the composite Apple action so its runner manifest loads successfully.

- Fix phone karaoke take metadata and localize Dispatcharr recording status and actions.

- Use the rounded group and copy icons for music passenger requests and playback diagnostics.

- CarPlay skips profile-specific station and download lookups when the profile is unavailable and discards stale browse results after disconnecting.
- Preserve the unsupported-favorites error for music servers without favorites support.

- Show the CUE export filename in its tooltip and a translated error when saving an episode boundary fails.

- Keep App Icon directly below Theme and allow playback reloads when no profile is available for restoring external audio.

- Use the app’s rounded icons for rewind, source relocation, and track controls.

- Normalize translation catalog order so the 3.0.38 release checks pass.

- Fetch the pinned Linux ONNX Runtime SDK and runtime from Microsoft’s NuGet package.

- Fix the native source formatting check that blocked the 3.0.38 release build.
- Preserve interrupted manual IPTV captures and offer recording from the retained live buffer on mpv.
- Map individual episodes inside a combined file to their own playback clocks and watched credit.
- Reconnect moved local folders while retaining reading history, bookmarks and reading-list matches.
- Attach an alternate soundtrack or mix commentary with independent volume and persistent cut-specific alignment.
- Queue tracks from local and SMB CUE albums, download the shared audio file once, and export per-song listens from individual tracks or uninterrupted album playback.
- Read authored ACBF comic panels in order, with full-page overview and page/panel resume.
- The buffer interaction draws on TiVo’s viewer guide; the audio use cases draw on Jellyfin and RiffTrax documentation, CUE behavior on Kodi’s guide, and authored panels on the ACBF specification. See [feature details and source credits](docs/features/media-file-tools.md) for capability and native-build qualification.

- Prefer compatible hardware video decoders on every platform. ExoPlayer and GStreamer keep software fallback available, and playback statistics report the decoder observed for the stream.
- HDR subtitle brightness draws on the OLED viewing problem addressed by [barnebyte’s PlexOledSubtitles](https://github.com/barnebyte/PlexOledSubtitles). Pleazyng adjusts playback rendering and keeps the subtitle file intact.
- Series rotation draws on [raykwonx’s next-unwatched shuffle request](https://forums.plex.tv/t/shuffle-play-my-shows-but-only-play-the-next-unwatched-episode-of-that-show/936507).
- Stereo channel selection addresses the [bilingual soundtrack use case reported by Plex viewers](https://www.reddit.com/r/PleX/comments/oqu872/).
- Cross-library reading lists draw on [Kavita’s CBL importer](https://wiki.kavitareader.com/guides/features/cbl-import/) and the [Komga reading-order discussion](https://github.com/gotson/komga/issues/1803).

- Choose a video engine in Playback settings. Android offers mpv, Media3 ExoPlayer and Android MediaPlayer. Apple platforms offer AVPlayer, Windows offers Media Foundation, and Linux offers GStreamer alongside mpv.
- Add mpv to the LG and Samsung TV builds. LG mpv can feed the TV video plane directly. TV mpv can also try V4L2 hardware decoding. Samsung original-quality sources can reach the native decoder at UHD resolution. See [video engines and device qualification](docs/plezyng/video-engines.md).

- Render embedded subtitles in TV mpv, including over the LG hardware video plane. Windows Media Foundation now exposes audio and subtitle track selection.
- Keep authenticated live HLS and DASH playback working across playlist refreshes and record each sequenced HLS segment once when signed URLs change.
- Preserve Continue Watching downloads when the server returns a partial shelf, keep offline watch changes with their originating profile, and keep the reader open when saving completion fails.

- Extending an active sports recording draws on [gingie’s Channels DVR request](https://community.getchannels.com/t/extend-live-recordings/1789).
- Prefer original dialogue from server metadata and embedded track flags in direct files. Original dialogue selection draws on [@Altarentys’s Plezy request #3019](https://github.com/edde746/plezy/issues/3019).
- Per-issue comic spread correction draws on the pairing problem reported by [@fatherpanda in Kavita #4903](https://github.com/Kareadita/Kavita/issues/4903).
- Synchronized personal audio description takes inspiration from [GRETA by Greta & Starks Apps GmbH](https://apps.apple.com/ca/app/greta/id793892423). Pleazyng uses the listener’s own server file and embedded tracks.

- Remove retired library integrations and their in-app borrowing flows. Public catalogue search and library website links remain available.

- Translate the living-room controls and guest jukebox across all 37 supported locales, including regional inheritance.

- Start or resume a focused video with the hardware Play key. Pleazyng independently adapted requests from [Plezy #1510](https://github.com/edde746/plezy/issues/1510) by [@enchained](https://github.com/enchained) and [Plezy #3038](https://github.com/edde746/plezy/issues/3038) by [@fillilutten](https://github.com/fillilutten).
- Pause before jumping over a missing numbered episode and offer a matching copy when available. Independently adapted from [Jellyfin Android TV #4566](https://github.com/jellyfin/jellyfin-androidtv/issues/4566) by [@hufforguk](https://github.com/hufforguk).
- Request Dolby Digital 5.1 audio for an older receiver while retaining compatible video. Independently adapted from [Plezy #3054](https://github.com/edde746/plezy/issues/3054) by [@abaginski](https://github.com/abaginski).
- Open a local, append-only guest jukebox from Music Now Playing. Room Mode in [MusicLounge Jukebox](https://forums.plex.tv/t/new-app-musiclounge-jukebox/942146) by [Earthmonkey](https://forums.plex.tv/u/Earthmonkey) inspired this implementation.
- Fit the app and player inside a four-edge projector viewport. Independently adapted from [Plezy #863](https://github.com/edde746/plezy/issues/863) by [@thehomerepot](https://github.com/thehomerepot).

- Retry failed HLS media segments during server transcoding and direct HTTP playlist playback. Report unsupported disc types before opening them when mpv has reported its protocol inventory.

- Discover JPEG XL files and request server audio conversion when the active mpv build lacks the selected AC-4 or MPEG-H decoder.

- Fix a macOS multiview startup crash by restoring Flutter's merged platform/UI task runner.
- Match direct-play negotiation to the active playback engine, check Android native stream limits, and discover APV and additional legacy containers.

- Synchronize the Flutter and webOS release identities at 3.0.38+197.

## [3.0.38] - 2026-11-17

- Reconcile historical worktree changes: retain newer main implementations, recover saved subtitle capture clock offsets and dropped-audio gap fencing, and localize saved-capture list metadata. Five list labels use explicit English fallback pending translation review.
- Build manual Samsung LiteRT adapters from the audited source commit in an isolated worktree, with both required FlatBuffers dependency patches and patch hashes in the build receipt.

- Start the macOS Flutter engine before attaching its first multiview window, and register view-dependent plugins after the window is available.
- Bind desktop drop, file picker and window manager to the attached primary macOS window in multiview mode, while preserving engine-managed plugin registration.
- Bind the macOS app root to the primary controller's actual Flutter view ID in multiview mode; keep standard `runApp` startup on other platforms and the web build.

- Update privacy notices for optional local subtitle recovery, LG Paymentwall license verification and the current authorization relay boundaries.

- Add optional device-local subtitle capture recovery with bounded text checkpoints, explicit same-item restore, profile/playback fencing and crash-file cleanup; audio is never stored or resumed. Recovered text is hidden when its playback or profile context ends.

- Keep audio-only player contract checks aligned with its shared native codec inventory.

- Update Nix release metadata to published Pleazyng 3.0.36 with authenticated Linux x64 and ARM64 checksums.
- Configure iOS Debug, Profile and Release signing with the Keychain Sharing entitlement required by `flutter_secure_storage`, preserving optional Music NFC and widget entitlement merging.
- Add a disabled-by-default, isolated Paymentwall billing backend for the fixed USD 2.99 LG webOS lifetime unlock, with server-verified ownership, recovery credentials, and refund-aware restore.
- Enable the seven-day LG webOS trial, verified USD 2.99 lifetime checkout, accountless recovery and paid-build provenance checks for LG submissions.
- Serialize LG identity and grant mutations so delayed status responses cannot overwrite a newer refund or publish against a switched recovery identity.
- Fence in-flight LG status reconciliations by persisted reference generations, refresh refund barriers on every verified negative callback, and require existing-identity authentication during recovery.
- Remove verified static MPVKit framework wrappers from Apple app bundles while preserving pinned codec notices and the SpatialAudioBridge license in platform-appropriate bundle resource locations.
- Embed and code-sign the dynamically linked AMSMB2 framework in the tvOS app bundle.

- Preserve Swift package link and embed entries during tvOS plugin rewiring, and verify every packaged strong Mach-O dependency before attestation and upload.
- Validate Apple Mac App Store provisioning profiles against their signed macOS platform identifier and preserve source-bound StoreKit capture evidence.

- Bundle pinned EVC, 8-bit AVS2, AVS3 and LCEVC implementations in normal mpv packages for Android, Linux, Windows and Apple, consuming verified published artifacts across all four platform groups. End users do not install decoder SDKs.
- Detect LCEVC enhancement before hardware submission and replay through software when hardware would present only the base layer. Ordinary H.264 retains hardware decoding.

- Include required version metadata in the bundled Apple torrent framework and reject malformed embedded bundles before store upload.

- Verify new Apple Store uploads against their core release manifest while keeping recovered uploads bound to their separate checksum and provenance sidecars.

- Build authentic Apple Store screenshots with current Flutter, preserve reusable app bundles, and verify their source and capture provenance.
- Offer Apple customers an explicitly accepted free seven-day StoreKit trial, restore its verified original purchase date, and disclose the localized one-time lifetime price with no subscription or automatic charge. The three new Apple trial labels currently use English fallback pending translation review.
- Add signed macOS App Store packaging and upload with source, storage, certificate and processing validation.
- Skip Git metadata during Apple network-storage source cleanup.
- Include the original EVC/AVS decoder notices and the complete upstream LCEVC notice tree in the app Licenses screen, with one SDK entry.
- Reject native SDK pin updates when the app's bundled decoder license notices are stale or altered, preserving all platform pins on failure.
- Consolidate saved karaoke discovery and preferred-version controls, TTML singer/timing import and export, and profile-owned offline music continuation. Preserve offline queue mode across session restoration and keep its playback local.
- Give automatic subtitle retrieval distinct progress and failure messages, and save subtitle calibration history before applying settings or exporting an archive. The 18 newly integrated labels use explicit English fallback pending translation review.

- Codec fallback keeps the current audio track and resume position; Android ExoPlayer-to-mpv switches now update measured codec capabilities. Jellyfin/Emby audio negotiation uses enumerated decoders when available.

- Cover the complete reviewed FFmpeg naming catalogue (282 video, 225 audio and 27 subtitle identities) when classifying runtime decoder evidence, including obscure legacy formats. Recognize EVC and AV2 source extensions without claiming an installed decoder.

- Keep Original Plex video unchanged on Samsung TV when the source fits the native MP4/H.264 and stereo AAC/MP3 profile, rather than forcing every file through a video encode.
- Enumerate the loaded mpv decoder/demuxer inventory, expand source recognition and direct-play negotiation to measured modern, professional and legacy formats, and include capability evidence in exported diagnostics. Keep native TV and ExoPlayer capabilities separate.
- Honor required Jellyfin/Emby conversion at Original quality, preserve retry positions, and prevent Plex compatibility negotiation from reopening a source whose decoder is absent. Ordinary codec conversion no longer implicitly requests Dolby Vision-to-SDR output.

- Refresh webOS native video source rectangles when stream dimensions change without a viewport resize, and stop exported-window callbacks after disposal.

- Preserve the source aspect ratio on Samsung TV's native video plane and report hardware-decoder details as unavailable when native TV players do not expose them.

- Replace the Amazon Fire TV listing icon artwork with the approved mark-only dark plate.

- Keep release recovery tooling, product inputs and immutable-tag checks aligned to their verified source identities; preserve independently signed runtime catalog updates outside platform artifacts.
- Append recovered signed Apple Store packages to an existing release with separate checksum and provenance sidecars, preserving the release's original assets and manifests.

## [3.0.36] - 2026-11-16

### Cumulative updates through this release

- Hide Continue Watching from TV launcher shelves for PIN-protected profiles while startup requires profile selection, independently adapting [Plezy commit 02eeba6972](https://github.com/edde746/plezy/commit/02eeba69723b33f28e6b8ae9dab2ce1c02a1c3cd) by [@edde746](https://github.com/edde746); see [upstream source credit](UPSTREAM_ATTRIBUTION.md#credited-plezy-commits).

- Keep TV remote input working when an in-place player reload removes the focused control, independently adapting [Plezy commit 408da1ab83](https://github.com/edde746/plezy/commit/408da1ab83b552e8b155aef7dd5f3e4d6892d91b) by [@edde746](https://github.com/edde746) for [issue #3022](https://github.com/edde746/plezy/issues/3022); see [upstream source credit](UPSTREAM_ATTRIBUTION.md#credited-plezy-commits).

- Report subtitle-sync anchor residuals and refuse uncertain global fits before applying a single timing correction.

- Reject repeated subtitle text as a sync anchor when multiple references imply materially different offsets.
- Include the Sparkle appcast in release checksums and build-provenance attestations.
- Allow the secret-free pull-request validation workflow to be run manually on its hosted runner.

- Stop paginated loaders at an empty page and trim cached entries beyond the final available item, adapting [upstream commit `8916000299`](https://github.com/edde746/plezy/commit/8916000299dc0106614deede5ca7476d714984c7); see [upstream source credit](UPSTREAM_ATTRIBUTION.md#credited-plezy-commits).

- Recheck Live TV access when the Plex Home profile changes without reconnecting, adapting [upstream commit `10bcdf38f3`](https://github.com/edde746/plezy/commit/10bcdf38f327ecbdaef4896b96916ac846a0db64) for [issue #3014](https://github.com/edde746/plezy/issues/3014); see [upstream source credit](UPSTREAM_ATTRIBUTION.md#credited-plezy-commits).

- Defer iOS PiP start until its controller has settled and arm auto-PiP when Live TV starts, adapting [upstream commits `8cda18705d`](https://github.com/edde746/plezy/commit/8cda18705d99ea3b394f883600aa19ce4d1522c7) and [`ca916ebb24`](https://github.com/edde746/plezy/commit/ca916ebb2470166f4e0d2bc884e424af698e38f4) for [issue #3016](https://github.com/edde746/plezy/issues/3016); see [upstream source credit](UPSTREAM_ATTRIBUTION.md#credited-plezy-commits).

- Strip Samsung HDR10+ application-4 SEI messages across oriented-code and version variants before the Android Dolby Vision decoder, while preserving unrelated and truncated SEI data. Pleazyng independently adapted the fix contributed upstream by [@edde746](https://github.com/edde746) in [commit `a4f1b4f313`](https://github.com/edde746/plezy/commit/a4f1b4f313ee166afa0e0339ff7c1ebab7dc1bd6) for [issue #3062](https://github.com/edde746/plezy/issues/3062); see [upstream source credit](UPSTREAM_ATTRIBUTION.md#credited-plezy-commits).

- Rank an artist's album matches above unrelated titles that merely contain the artist name; adapted independently from [upstream Plezy commit `a597bcbe`](https://github.com/edde746/plezy/commit/a597bcbee228e1f519b5f2a527bc239981fd0672).

- Fit the native webOS video plane to the source display ratio, centering non-matching frames with black bars in the player viewport.

- Allow trusted-main webOS-only validation builds through the hybrid runner profile so private C6 test packages can be built.

- Bound preferred-language subtitle retrieval during startup, let viewers skip it, and expose status with an explicit provider-search retry.
- Calibrate selected main-library subtitle sidecars from up to 12 cue anchors, with scoped native preview/save, exact-byte local history, and separate cut-aware SRT/WebVTT exports that preserve the original. Cues removed before playback require confirmation; see [native sidecar calibration](docs/plezyng/subtitles/NATIVE-CALIBRATION.md) for identity and server-buffer limits.
- Add an explicit subtitle encoding preview for sync and repair inputs; malformed text fails strictly and the original subtitle bytes remain unchanged.

- Report the configured neural model pack separately from provider readiness and generated output.

- Stop subtitle capture and reject stale AI subtitle results when the active profile or playback session changes.

- Recover Android ANVIL provider failures with QNN-to-LiteRT retry and MPV smoothing fallback, using a pause-aware source-progress timeout.

- Harden QAIRT context generation on hardened Linux hosts by clearing and verifying executable-stack requests on generated host wrappers.

- Fail early when the authorized Google Tensor AOT SDK package has no compiler shared library.

- Refresh the Google Tensor LiteRT AOT SDK pin to 2.4.0.dev20261112.

- Regenerate vendored wakelock_plus host bindings with Pigeon 30.0.2 and refresh the generator provenance.

- Restore localized subtitle provider-placement and live-capture model/session guidance.
- Refresh pinned MPV and FFmpeg artifacts to the verified public native build.

- Route compatible CI, release and package jobs to public GitHub-hosted runners by default; reserve private JIT for requested Apple signing and the verified webOS storage overflow, and fail hosted allocation without an automatic private reroute.
- Recover verified native platform artifacts after interrupted builds, rebuild only missing groups from current `main`, and keep release dispatch within GitHub's 25-input limit.
- Render fixed-layout EPUB search results and saved note highlights, and preserve text selection and page identity across two-page spreads.
- Keep merged server-library indexing bounded with SQL scan-generation reconciliation and a capped metadata cache.
- Sort large local source directories through bounded runs before writing reusable page snapshots.
- Page publication sync catalog scans and load only entries referenced by local progress, annotations, or remote sync records.
- Keep an offline book edition available while its reader is open, and block removal until that reader closes.
- Move the MAL OAuth broker to a code-only handoff, restore configured-relay polling sessions, and require users to configure their own HTTPS relay for relay-backed integrations. See the [relay endpoint inventory](docs/maintainers/pleazyng-relay-endpoints.md) and [security review](server/cloudflare-oauth/security-review-20261113.md).
- Add indexed audiobook playback through the existing Android Auto and CarPlay controls. See the [car integration guide](docs/plezyng/music/CAR_INTEGRATION.md).
- Require normal Android, Linux, and Windows packages to carry a checksum-bound Dolby Vision FEL engine receipt.
- Reset the AUR package release number when publishing a new Pleazyng version while preserving same-version maintainer revisions.
- Keep the theme preview’s illustrative save/cancel controls out of pointer, keyboard-focus, and accessibility interaction until they have real actions.
- Keep the download-queue source formatted with the repository Dart formatter so the release CI formatting gate passes.
- Keep Android and dart:io system-only TLS trust scoped to the exact first-party OAuth broker host, preserve owner-installed CA trust for user-selected relay hosts, and retain MAL OAuth callback validation.
- Add a user-driven saved-link converter that previews supported legacy Pleazyng links and copies canonical links only after explicit confirmation; upstream `plezy://` stays outside protocol registration and dispatch.
- Declare Moonlight surface-recovery state before its timeout callback so Android Java compilation succeeds.
- Validate explicitly selected legacy desktop databases on a staged copy before migration, retain the source, and stop adopting a database automatically by filename.
- Offer a first-run desktop database import with an explicit file picker, staged preview, separate confirmation, and credential/download-path warnings; existing Pleazyng data is never replaced.
- Add assistant-generated draft translations for the practice-metronome title and guidance across all 32 non-English base locales; no native-speaker review is claimed.
- Allow native aerynOS qualification to run from the trusted downstream main workflow and resolve its QA tooling from canonical main, with source and tooling ancestry checks.
- Rebind the active Moonlight decoder to a recreated workspace surface, suspend input during surface loss, and stop cleanly when the target cannot be restored. The receiver API was contributed upstream by [@cgutman](https://github.com/cgutman) in [Moonlight Android commit `b48494cb`](https://github.com/moonlight-stream/moonlight-android/commit/b48494cb96bff23d8886c4775cc4f39a1075495d); Pleazyng independently adapted it. See [UPSTREAM_ATTRIBUTION.md](UPSTREAM_ATTRIBUTION.md#credited-moonlight-android-source).
- Add a persisted practice-loop metronome that follows playback position and BPM, pauses during microphone capture, and keeps count-in available when capture is idle.
- Exercise KaraokeAudio capture lifecycle through an injectable backend, covering permission denial, startup cancellation, route format changes, and recording finalization.
- Generate, attest and attach a matching corresponding-source archive for Android releases that bundle the pinned Moonlight receiver and Pleazyng's retained-view adapter. The receiver revision was contributed upstream by [@cgutman](https://github.com/cgutman) in [Moonlight Android commit `b48494cb`](https://github.com/moonlight-stream/moonlight-android/commit/b48494cb96bff23d8886c4775cc4f39a1075495d); Pleazyng independently adapts and packages it. See [UPSTREAM_ATTRIBUTION.md](UPSTREAM_ATTRIBUTION.md#credited-moonlight-android-source).
- Reject a Saved-pick save atomically when another update fills the final slot, keeping the current discovery card in place.
- Keep Saved-pick sync conflicts and status scoped to the profile that owns the sync operation.
- Restore prior Multiview audio ownership after a failed handoff, keep initial music and video focus state consistent, stop canceled publication downloads before transfer setup, align older-schema migration fixtures with the current schema, and bound Apple simulator reliability checks.
- Report ABI v2 for native MilkRust capability responses on Linux and Windows.
- Correct podcast implementation notes to reflect completed gPodder-compatible synchronization and the 10,000-episode RSS parsing limit.
- Keep Find your next live-TV picks bound to the selected DVR lineup and exact airing, and make Watch live tune at the live edge without offering a recording-history restart.
- Preserve Stremio add-on checkbox choices when a checked manifest default is turned off, including across reconfiguration.
- Restrict Stremio add-on requests and redirect hops to validated public Internet addresses by default, pin native sockets to the checked DNS result, and refuse browser requests where that validation cannot be enforced. Manual trusted-network consent grants only the entered add-on origin.
- Reject private and reserved Stremio IP literals before opening a socket unless that exact manually entered origin has the saved LAN grant; account imports receive no private-network grant.
- Preserve completed offline media when a native download finishes during a pause request.
- Keep shared music queue edits atomic when a disk-backed scratch-index write fails, restoring the prior order, occurrences, cursor, and shuffle state.
- Let screen readers activate a Multiview pane to focus it, including transferring the input lease to an interactive game pane.
- Match gapless music transitions to queue occurrence IDs so repeated tracks remain distinct after reordering.
- Bind standalone and recovery release CI checks to the required-job manifest at the exact release source SHA, so later workflow metadata cannot redefine historical qualification.
- Add a one-touch karaoke venue emergency pause that preserves the session and queue while stopping local and paired-phone microphone capture; external mixer controls remain separate.
- Preserve live-subtitle source timing across missing PCM by resetting inference windows when forward PTS gaps exceed the silence-padding range.
- Enforce the four-request NFS READ limit across read-ahead, metadata, and cover reads.
- Prevent stale store-history responses from overriding a newer purchase or revocation event.
- Require an active profile for both WebDAV settings directions, cap uploads at the restore limit, and abort owner-bound requests when the profile changes.
- Keep discovery Undo history intact when a restored pick would exceed the saved-pick limit.
- Retry cleanup of old publication and Saved-pick sync generations on unchanged syncs, and stop publishing before retained state exceeds the bounded provider listing capacity.
- Keep older downloaded publication editions in the quota ledger while readers may still use them, and provide a removable list in Files & books.
- Reject malformed IPTV XMLTV calendar, clock, and numeric timezone fields instead of normalizing them into shifted guide times.
- Apply XMLTV programmes to every playlist channel sharing a guide ID, and let earlier guide feeds win overlapping channel/start slots.
- Scope Live TV channel-picker selection and recent history by source, DVR and channel so equal backend keys remain distinct and IPTV recents appear correctly.
- Ignore IPTV refresh failures from an older source revision or lineup generation so they cannot overwrite the current source status.
- Add per-session Multiview gain controls without changing saved player volume, plus an explicit two-session decoded MPV mix on matching non-exclusive desktop output routes where runtime capabilities allow it. Other backends keep single-session audio; physical-device qualification remains open.
- Keep the latest Multiview audio selection when an older native audio callback finishes or fails late.
- Pause hidden Multiview video sessions through their current owner when panes are parked or another pane is promoted; preserve manual pauses and explicit background-audio ownership.
- Fix cross-platform builds for Multiview's optional per-session audio capabilities while retaining single-session fallback on unsupported backends.
- Gate Homebrew Cask handoff on an attested candidate and publisher credentials; record missing-candidate skips, preserve the core Sparkle appcast, and clarify automatic post-release lanes in GitHub-only help.
- Add a profile-scoped daily audiobook bedtime with a ten-second fade, independently adapting the certain-hours sleep-timer idea suggested upstream by [@GeorgeHahn](https://github.com/GeorgeHahn) in [Audiobookshelf app issue #260](https://github.com/advplyr/audiobookshelf-app/issues/260).
- Add shared HTTP and WebSocket rate limits with escalating, persisted bans for repeated relay abuse.
- Record relay deployment verification and Cloudflare regional access while retaining the edge rate ceiling and loopback-only origin.
- Preserve existing token redaction markers across repeated diagnostic upload sanitization.
- Reject untrusted browser origins at anonymous relay and upload endpoints, preserve redaction markers when diagnostic uploads are sanitized again at the egress boundary, and restrict relay container filesystem access, privileges and resources.
- Update locked Addressable to 2.9.1 to resolve three moderate dependency advisories in the Fastlane toolchain.
- Add a documentation index, document webOS secure-storage behavior, and correct stale release guidance and broken repository links.
- Reconcile the localization capability ledger with its generated 37-locale coverage report and enforce count consistency.
- Include pinned Balanced and Quality Neural ONNX models in standard Windows/Linux bundles, bundle Android LiteRT models by default, and show the ANVIL MIT notice in the app license list.
- Require Android's loaded paired-FEL engine identity as well as enhancement-layer filter acceptance before selecting the Profile 7 FEL graph; otherwise keep the native or compatible base-layer route and report the active engine.
- Require the loaded paired FEL engine identity as well as enhancement-layer filter acceptance before selecting the Windows Profile 7 FEL route; otherwise preserve the existing native or compatible base-layer path and report the fallback.
- Correct Linux channel readiness claims and remove stale IPTV handoff/requirement-map references; distinguish the IPTV roadmap from current source evidence.
- Add a manual macOS App Store candidate workflow that creates an unsigned Xcode archive and `productbuild` package with a truthful qualification receipt; keep the direct DMG path unchanged.
- Clarify Chocolatey upstream and fork attribution, and validate that package descriptions distinguish the Plezy author from the Pleazyng maintainer.
- Honor the shared media-controls artwork-byte precedence on Linux and display byte-backed artwork in Windows system media controls.
- Document both Kavita OPDS Auth Key setup options and how the credential is kept out of saved URLs and entry identifiers.
- Localize karaoke microphone/performance feedback and explain unavailable TV capture with phone-companion and external-mixer options.
- Localize the LAN karaoke guest songbook, queue, stage, host actions and accessibility labels in English, German, Spanish and French, with English fallback elsewhere.
- Localize phone-companion microphone controls, capture errors, HTTPS guidance and its accessible level label.
- Localize live-subtitle capture controls and inference-provider placement notices through the canonical translation catalog.
- Stop local karaoke capture if a device renegotiates a different PCM rate or channel count, preserving valid scoring and take files; document the current recorder boundary for separate audio buses.
- Reuse a bounded, profile-scoped WAV source transcript across local subtitle translations to different target languages.
- Disclose that locally generated source subtitle text and timing metadata can remain in the profile-scoped WAV transcript cache.
- Remove abandoned subtitle transcript cache writes before saving and stop new cache writes if cleanup fails, preserving the storage bound.
- Bind cached subtitle transcripts to the exact temporary WAV snapshot consumed by inference, including when the selected file changes during processing.
- Clean up WAV files staged by the subtitle picker after transcription, synchronization, cancellation, or sheet disposal.
- Reconcile stale file-source entries in bounded pages and load offline-download fingerprints only for the current page.
- Add an optional persisted system click to each beat of the A–B practice-loop count-in.
- Open password-protected CBZ, CBR and CB7 archives with a bounded, non-persistent password prompt.
- Reject Unix special-file types in ZIP-based publication archives instead of extracting them as regular files.
- Include Comics in the default shelves for book-capable sources, making local CBZ, CBR and CB7 archives discoverable without manually enabling the shelf.
- Use the source-kind shelf defaults when editing legacy sources that have no saved shelf selection.
- Verify Chocolatey release checksum provenance and attest moderation-correction packages.
- Allow the Dart formatter to target changed files or directories without reformatting unrelated source.

- Allow a pinned-source release to run exact-source CI and create its stable tag through the authenticated release controller when the organization blocks Actions tag creation.
- Route an explicit private Apple selection to macOS as well as iOS and tvOS, and bound the macOS compile and package job to 100 and 150 minutes.
- Split Apple release routing so iOS/tvOS can build concurrently on hosted Macs while macOS uses the private Apple runner.

- Export multi-page PDF karaoke songbooks with embedded Unicode fonts, alongside CSV/XML catalogs and print-ready HTML.

- Fail manual Snap, Launchpad PPA, COPR and AUR publication jobs when channel credentials or settings are missing, instead of reporting a successful skipped publish.
- Gate the optional Microsoft Store build on all required identity values, and require/report its MSIX bundle when the release is configured for Partner Center handoff.

- Report live-subtitle PCM provenance from the active Android, Tizen or MPV player instead of always labeling it Android ExoPlayer.
- Prevent subtitle AI results and revision restores from attaching after playback changes, and remove staged SRTs when track attachment fails.

- Give subtitle cues stable identities through editing, translation, synchronization, podcast transcript caches and revision history; migrate positional word timing references into revision schema v3.

- Refresh webOS C6, rebrand link and aerynOS readiness records with current package evidence, preserving unresolved measurement, migration and official-acceptance gates.

- Add per-rendition intro/outro trim markers, playhead editing, trimmed-range preview and a persisted host override for automatic trim and marked long-instrumental skips. Instrumental sections under eight seconds are preserved.

- Pause and restart queued karaoke companion work around active music playback, and prioritize preparation for the track most recently selected by the host.

- Add a TV-first karaoke layout with a scaled D-pad navigation rail, couch-readable song rows, stage-first performance view, queue routing after requests, and no file-picker actions on TV.

- Create and select a persistent singer identity from the active Pleazyng profile; keep paired LAN guest singers separate.

- Make paired host handover exclusive: a newly paired one-use host link revokes the previous host grant, and expired pairing receipts are removed so reconnects cannot reuse stale credentials.

- Save profile-local karaoke show templates with exact rendition references and safe venue-setting/setlist replacement that never starts playback or changes singers or requests.

- Match Windows and macOS refresh rates to the active motion-compensated output cadence, retaining source-rate matching when MCI is not effective.

- Save karaoke A–B practice loops per rendition and restore them with the profile session.

- Compare a private karaoke take with its matching guide vocal or original audio at the recorded rendition position, key and tempo where supported.

- Add an optional persisted visual four-beat count-in to A–B practice-loop restarts, timed from saved BPM analysis and the current playback rate. No audible metronome is included.

- Add host-stage corrections for preparation key, tempo and chord timeline estimates, and retain them across re-analysis and session restore without treating them as scored note charts.

- Avoid repeated `media-title` expansion in each iOS and tvOS mpv context while preserving macOS window titles. The source is upstream Plezy commit [`847842c3d0`](https://github.com/edde746/plezy/commit/847842c3d075b56d686409850e12fa1cca0b19d9), contributed there by [@edde746](https://github.com/edde746); Pleazyng independently adapted it. See [UPSTREAM_ATTRIBUTION.md](UPSTREAM_ATTRIBUTION.md#credited-plezy-commits).

- Move a playing or paused movie or episode to Google Cast from the video player's **Play on** control. The phone follows the receiver's current playback and keeps play, pause, seek and stop controls.

- Show music output selection in Now Playing and the mini-player during an open session, with localized receiver setup guidance in Settings.
- Keep the Android Automotive hardware feature in the dedicated AAOS manifest and enforce Google Play delivery version code 189 or higher after the v3.0.33+188 bundle was rejected for declaring Android Auto projection metadata and the automotive hardware feature together.

- Accept expiring OPDS acquisition URLs while keeping credentialed source and catalogue URLs rejected, and keep signed credentials out of saved entry identity.

- Open saved Multiview sessions on demand from Settings, with localized guidance for managing active sessions, so app startup goes straight to the normal browsing and resume flow.

- Pass the configured Pleazyng relay and owned Discord application ID into every official release build, including Microsoft Store payloads, enabling optional provider routes without upstream-service fallbacks.

- Make `plezyctl --open` use the registered `pleazyng://open-media` scheme so selected results open in Pleazyng.

- Fix Launchpad PPA binary uploads rejected for 1970 timestamps on bundled Dolby Vision tools, and allow re-uploading an existing release with a new PPA revision using the PPA's existing source tarball and current packaging fixes.

- Keep paged local folder listings in a deterministic order when filenames differ only by letter case.

- Read local CBR and CB7 comics through bounded RAR and 7z extraction, including source classification, BookOrbit/OPDS file metadata and codec notices in the app's Licenses screen.

- Support secure Kavita OPDS onboarding from a copied Auth Key URL or a separate key field, migrate existing copied URLs into encrypted credentials, and keep the key out of saved source endpoints and entry identifiers.

- Correct current aerynOS release guidance to reflect the qualified 3.0.33-5 downstream package; retain the v3.0.7 playback failure as historical evidence.

- Compile the Android GameStream/Moonlight integration with the app for arm64, ARMv7, x86 and x86_64.

- Reconcile the MilkDrop capability record with the published sample-only schema-v2 keyless catalog, promoted ordered PCM mpv artifacts and `.milk2` source implementation; keep schema-v1 Ed25519 trust closed and broader content, runtime, rights, rendering and device qualification gates explicit.

- Add Android GameStream to app-owned Multiview through a retained Moonlight surface with session-owned connection, audio/input leases and teardown; enforce Moonlight's one-active-connection limit. Independently adapted from the pinned [Moonlight Android receiver revision](https://github.com/moonlight-stream/moonlight-android/commit/b48494cb96bff23d8886c4775cc4f39a1075495d), authored upstream by [@cgutman](https://github.com/cgutman); see [UPSTREAM_ATTRIBUTION.md](UPSTREAM_ATTRIBUTION.md#credited-moonlight-android-source).

- Localize the karaoke stage's instrumental interlude label in the existing English, German, Spanish and French feature strings.

- Expand Multiview's isolated native video capacity to four sessions across Apple TV, Android, desktop and TV controller backends; reject a fifth open before player construction.

- Let users set Stremio add-on priority, persist it per profile, and preserve local order and enabled state when importing the account again.

- Preserve the selected duplicate playlist occurrence when starting playback on a transferred device, including cloned rows and shuffled queues.
- Check enabled Stremio add-on manifests daily while a profile is active, show pending updates in settings, and require review before applying them.

- Extend reproducible native gapless qualification to ALAC, AAC and Opus, and fix JSON receipts while recording encoder versions and measured error tolerances.

- Use the current Google Cast Swift queue-update method when rearming repeat playback on iOS.

- Keep native car and voice catalogs bound to their original server, library, backend and album. Carry library constraints through paged Jellyfin/Emby browsing and playback without losing artist credits or accepting foreign rows and stale pages.

- Add reproducible native gapless file-output qualification for WAV, FLAC, MP3 encoder padding and mixed lossless joins, pinned by the tested library checksum.

- Expose Plex server radio and personalized mixes in Music home and native car Recommended browsing, with server family labels, scoped voice lookup, shuffle/repeat and finite enqueue actions.

- Use the current Swift Cast request-abort callback so acknowledged queue rearming compiles against the iOS SDK.

- Store large music queue occurrence IDs and metadata offsets in a bounded, block-cached disk index; immutable snapshots lease the index instead of copying per-track handles.

- Use the same bounded queue storage for temporary remote-device transfers and release their mutable owners after capturing the immutable transfer state.

- Play Plex server radio through the shared music session, retain manual exclusions during rolling refills, and persist credential-free recipes that require fresh library authorization after restart.

- Read Plex server-authored radio catalogs and open only account-authorized station keys through the audio PlayQueue API; reject foreign or malformed catalog and queue windows.

- Preserve incremental music queue saves with bounded order storage: write only moved positions, changed metadata and new or retired occurrences.

- Add optional rolling playback for saved filtered music stations, with exact-preview adoption, persisted rules, whole-album exclusions and native car controls. Keep downloads and offline playback finite and reject snapshots from another station source.

- Add saved Album Radio recipes that play complete ordered albums, refill from authorized sonic neighbors, preserve queue edits and account ownership, and support finite download previews and native car playback.

- Save Sonic Adventure track counts and maximum sonic distance, forward them to each Plex path request, and reject paths that omit a waypoint or exceed their budget. Retire discovery editors and related results with their original profile/account.
- Keep canonical music order implicit, spill large shuffled and album-shuffle orders to bounded scratch storage, avoid decoding album labels again during merge output, persist order in pages, and clear shuffled tails without per-item arrays or retaining discarded metadata in the active spool.
- Credit SnapeTech and upstream author edde746 in Chocolatey package authors, retain `slskdn` as owner/author, identify Pleazyng as a fork of Plezy, and validate the fork and source metadata in the generated package.

- Connect TorBox through its device authorization flow, verify the returned token against the account endpoint, and retain API-key setup as a fallback.

- Support Stremio `manifest.config` fields during add-on installation and reconfiguration, with bounded schema validation and profile-encrypted settings.

- Require the complete acknowledged Cast occurrence order before returning playback locally, and recheck it during preparation and receiver pause so receiver edits cannot be overwritten by a stale queue.

- Support repeat-one and repeat-all for bounded standalone Cast queue transfers, with acknowledged native item rearming, restart recovery and receiver repeat settings preserved on return. Keep local playback intact if preparation or ownership checks fail.

- Manage pending Plex item-sharing invitations from Shared playlists, with explicit whole-invitation confirmation, original-account preflight and single-attempt acceptance or decline. Refresh accepted browsing after decisions and retire stale confirmations with their profile.

- Keep native car/voice and music-link queue admission paged and account-bound. Preserve duplicate playlist entries, reject foreign/incomplete batches, and prevent metadata fetched before an account change from becoming a catalog entry owned by the replacement account.
- Route iOS and tvOS packages through compatible GitHub-hosted macOS by default, with a verified private-JIT retry when hosted tvOS is canceled before runner assignment; keep nonpublishing builds from blocking versioned releases.
- Gate verified private Apple retries on run-scoped Mac availability and live APFS/NFS capacity, and keep Apple release checks on the same runner route as iOS/tvOS packaging.

- Admit album and artist playback in bounded metadata pages, preserving Plex child/grandchild routes and MediaBrowser music credits. Recheck the original account and play intent between pages and reject malformed or unauthorized pages before replacing the queue.
- Start the bundled offline MilkRust sample automatically for a new music visualizer profile when native audio is available; keep saved engine and original-scene choices.
- Keep MilkDrop pointer input on the visualization canvas so preset-control clicks do not trigger shader mouse events.

- Correct the optional live audio spectrum filter so FFmpeg accepts its centroid and flatness measurements during music visualization.
- Keep large music queues lazy through car status updates and karaoke snapshots; reject stale native queue references after identical duplicate tracks are reordered.

- Remove an obsolete music-playback warning from translations so release code analysis recognizes the working music player.
- Add optional per-span pronunciation readings to karaoke lyric packages and render them as ruby annotations on the Flutter and browser stages, with line-level pronunciation retained as a fallback.
- Preserve simple WebVTT ruby readings through import and export as timed per-span pronunciations. Refuse LRC/WebVTT exports when the format cannot preserve other lyric metadata or timing, and close WebVTT speaker tags correctly.
- Preserve syllable units and optional source confidence in karaoke lyric editor revisions; unknown confidence remains unknown.
- Keep existing line end times, word/syllable spans and pronunciation when tap-timing a karaoke lyric line.
- Reject unknown lyric span units and invalid confidence metadata instead of silently converting them to word timings.
- Update the karaoke qualification ledger to reflect current source checks and runner routing.
- Include span-level singer assignments in karaoke duet choices, stage labels, and part colors.
- Ignore empty karaoke singer-part IDs in duet choices and stage coloring.
- Reject karaoke lyric packages whose timed spans do not reconstruct their parent lyric text.
- Bound karaoke package sections, tags, singer labels, readings, and rendition metadata.
- Add a dedicated karaoke word/syllable timing editor with exact-text split/merge and explicit timing boundaries.
- Page large music playlists directly into the bounded metadata window, validate each page against its original account and library, and keep the audible queue intact if preparing replacement metadata fails. Validate owned offline playlist batches without repeatedly scanning every download.

- Flush the TrueHD decoder's stream state through FFmpeg on reset instead of recreating its native context, and align the Android decoder ABI check with the pinned FFmpeg 9 libraries. Independently adapted from [upstream 54a002f](https://github.com/edde746/plezy/commit/54a002f9b7271603d6eecba16079990dd1f83d28), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Use the existing translations for the preferred subtitle languages setting in Playback settings.
- Fix bundled visualizer presets failing to install when the extraction isolate captured unsendable catalog and cancellation state.
- Verify that Windows release bundles contain the MilkRust renderer, visualizer helper, starter presets and corresponding source, and that their libmpv matches the checksum-pinned build input.
- Choose peak, bass or treble filter types for each native music group equalizer band.

- Reject Linux visualizer packages whose bundled libmpv lacks the required music PCM tap or whose MilkRust runtime, helper, notices, source, or offline sample pack is missing.
- Label per-show podcast automatic downloads and finished-episode retention by their actual behavior, including an explicit Off choice.

- Skip an orphaned download file during cleanup if its size or modification time changed after the review scan.

- Make orphaned-download review discoverable in Download settings, using the same guarded scan and confirmation as the Downloads toolbar.
- Prefer the available MilkRust renderer for new visualizer profiles, falling back to projectM when necessary while preserving each user's saved engine choice. Clarify how to open presets from Now Playing; native release qualification remains in progress.

- Preserve video aspect ratio on window resize. Retire Stretch fit and interpret saved Stretch choices as Contain; the player now cycles between Contain and Cover.
- Added an owner-authorized Plex music playlist access dialog with explicit recipient confirmation, fresh playlist preflight and account retirement guards.
- Edit the native music group equalizer from its group screen, with saved enable, gain and per-band controls scoped to the active profile. Correct the native availability switch description.

- Retry the published release's PPA, Snap, and WinGet deliveries with the tools and complete manifest set required by their selected runners.
- Edit collection titles, sort titles, summaries, posters and backgrounds with account-bound decisions, square music artwork and correct Plex collection writes; refresh the collection view after artwork or metadata changes.

- Create and populate Plex artist and album collections from music menus with correct member types, subtype/library checks, immutable seeds and account guards across metadata URI discovery.

- Add the Plex playlist access-grant transport with validated credential-free playlist URIs, bounded recipients, account-retirement checks, explicit acknowledgements and no automatic mutation retries.

- Read actual owned and accepted received Plex playlist grants; revalidate recipient, source and item identity before revoking one item grant, without canceling unrelated sharing. Show the current recipients in the playlist access dialog with explicit revocation confirmation and account-bound decisions. Remove the unused Stretch label after retiring that video fit mode.

- Page accepted incoming Plex audio playlists through the authorized server, bound metadata reads, retire stale account/catalog results and recheck exact access before opening. Browse shared playlists from Music home with paging and read-only detail, retain shared-session playback, and bind one-time downloads to their original source across dialogs.

- Bind track-to-album playback to the original profile, account, server and visible library. Preserve owned offline playback from Downloads without fetching a live album, and reject stale or foreign album rows.

- Stop playlist pagination and artist/album expansion when their account, profile, library visibility or play request changes. Validate queue rows against the original source and keep offline playlist occurrences limited to owned files.

- Clear large shuffled queue tails in place without per-item keep/remap arrays or stale active-spool records while preserving canonical duplicate occurrences. Reuse immutable queue snapshots across cursor and status updates so the queue sheet can skip unchanged row reconciliation.

- Spool large live music metadata into a bounded decoded window while preserving immutable occurrence snapshots, shuffle, edits and asynchronous saves. Restore SQLite queue rows through that window, keep queue rendering lazy, and trim decoded metadata on memory pressure.

- Assemble the complete frozen release from independently signed iOS and tvOS sibling runs, verifying both IPA attestations and original platform artifact identities before publication.
- Keep shared libraries read-only for collection changes and bind collection confirmations to their original authorized account.

- Add server-authored recommendation previews to customizable Music home. Preserve native family titles, bound parallel loading and preview sizes, reject foreign rows, and recheck profile, library and account ownership before opening or starting an album queue.

- Choose selected Bluetooth music outputs for profile-owned automatic driving view entry. Respect the foreground, profile/PIN result and master preference; retire automatic routes with their owner and preserve manual routes and shared playback on disconnect.

- Observe Android 13+ selected media routes through the public audio-attribute API, with stable Bluetooth identities, foreground subscription cleanup and explicit unknown measurements. Available or communication devices and masked addresses cannot arm driving entry.

- Persist explicitly selected Bluetooth driving-route identities per profile, with bounded storage, serialized changes and retirement guards. Reuse one foreground-only OS-route observer for Apple diagnostics and driving integration.

- Choose Apple music output through the native audio-session route picker and inspect the selected route. Route notifications refresh diagnostics, stale inspections cannot overwrite newer routes, and observation stops in the background without activating audio or autoplaying.

- Inspect the audible music renderer, including the independent native group source speaker, and recover to the system default output without replacing the queue, playhead, pause state or general DSP. Account-retired or failed inspections cannot show a stale report.

- Manage advertised Sonic and loudness tasks from track details with verified-owner checks, server-wide confirmation and live individual server activities. Retired accounts, routes and background panels cannot send late actions.

- Isolate native music socket fixtures across parallel test processes and inject the independent source-speaker decoder in output EQ tests.

- Hold the music play/pause control to stop the shared session from Now Playing, the mini-player or driving view. Keep taps and keyboard selection on play/pause, suppress accidental card actions, and announce the hold action to screen readers.

- Serialize native music group joins, replacements and departures so a new source waits for the retiring speaker, capture lease and Companion listener. Rejoining during a slow output close no longer collides with the old port or disables the replacement capture.

- Browse played music occurrences with Back To and upcoming occurrences with Up Next. Preserve full queue access, map filtered edits to the correct occurrence, retire stale callbacks and duplicate swipe widgets, and fit queue controls and track text at larger accessibility sizes.

- Keep native source-speaker volume and mute local to that speaker. Preserve remote PCM and shared fade/headroom envelopes when changing or muting the source, and restore direct local output correctly on departure.

- Reuse the existing Apple ARM runner-pool input for iOS and tvOS recovery so the release workflow stays within GitHub's 25-input limit.

- Freeze official Apple authentication podspec metadata so unchanged AppAuth and Google Sign-In versions pass locked native dependency installation after CDN metadata edits.

- Verify a signed tvOS-only recovery as a sibling source for the focused iOS rebuild only when its release assembly stopped before publication.

- Recover the signed iOS package on the private Apple Silicon runner after the hosted archive reached its job limit, reusing the same qualified product and successful platform outputs.

- Keep the source speaker audible in native music groups through an independent clocked PCM renderer. Apply its output and per-speaker EQ locally, mute buffered audio immediately during workspace handoff, and await speaker teardown when stopping.

- Register a third audio-only music core for the clocked native-group source speaker, independent of both fade decoders on every native platform.

- Share bounded native group PCM rendering across output roles and retire late accepted decoder opens after their owner has closed.

- Let an approved tvOS-only release repair build on the private Mac while the original iOS release job continues; keep other core release runs serialized.

- Promote verified native music DSP artifacts across Apple, Android, Linux and Windows together, including the rebuilt EQ filters, ordered PCM hooks and matching package verification receipts.

- Reject playlist artwork with corrupt pixel data before upload and preserve the original upload bytes across asynchronous playlist identity checks.

- Show bounded, account-scoped artwork in CarPlay music lists, including owned offline artwork. Discard stale browse/image replies and keep image requests, decoding and presentation caches bounded.

- Edit playlist artwork from the detail screen: select a current server image, upload a bounded image or restore default artwork. Retire picker results and accepted writes when the owning account changes.

- Add guarded Plex playlist artwork listing, selection, bounded image upload and default restoration, with fresh identity checks and propagated permission failures.

- Retire playlist deletion confirmations and single-entry write acknowledgements after an account or route change. Refresh browse callers after accepted moves/removals and keep uncertain stale writes from reloading a different account.

- Use bounded Plex track and album loudness analysis when file ReplayGain tags are absent. Carry independent, peak-limited gain through offline, cached, gapless and overlapping playback, and refresh current/armed modes when leveling or shuffle changes.

- Select and remove multiple music playlist entries with pointer or D-pad controls. Preserve repeated occurrences, recheck the owning account and server entries, and reload partial or uncertain batches before an explicit retry.

- Edit Plex playlist titles and summaries from playlist detail, keep unsaved drafts on failure, retire stale account forms and refresh browse lists after accepted changes.

- Add guarded Plex playlist title and summary updates, preserving entries and smart rules, rejecting observed edit conflicts and reloading accepted server state.

- Persist only changed music queue rows in bounded transactional batches, safely stage cyclic shuffle/reorder updates and fence retired profile stores.

- Show pinned music on Music Home with removal and drag ordering. Pin artists, albums and tracks from music actions, and reopen current authorized detail routes through the shared session.

- Store bounded Music Home artist, album and track pins for the active profile and account. Refresh authorized metadata before saving or opening, and retire stale account, library and profile operations.

- Keep local headphone/output correction out of native group source PCM. Apply the general music curve while transmitting and restore the latest local output preset on departure without replacing the shared queue.

- Apply speaker edits to the current local native music source without promoting a remote player. Keep native source/receiver Stop controls available when discovery loses the selected peer.

- Negotiate native speaker channel preferences and send synchronized stereo, 5.1 and 7.1 PCM without exceeding the UDP MTU. Preserve/reorder known surround capture layouts, downmix other supported layouts, and retire changed or invalid peer formats independently.

- Apply native per-player parametric EQ relays through the shared music session, persist bounded profile settings and publish accepted state. Preserve other speakers' PCM while transmitting, roll back rejected changes and keep ordinary playback available when a restored preset lacks decoder support.

- Add finite, bounded parametric EQ to the native audio-state reconciler, preserving independent ten-band/effect state and rolling back rejected graphs. Require executable native DSP verification before qualifying the dependency; the previous Linux/Android filter lists omitted EQ.

- Accept native per-player volume relays on hosted, source and receiver mesh connections. Serialize bounded commands, recheck account/connection ownership and publish accepted state without reopening audio or forwarding receiver gain to the source.

- Retire stalled or disconnected native metadata streams through their socket deadline, avoiding synchronous close errors during pending HTTP flushes. Apply the same safe teardown to the live PCM bridge.

- Keep native music capture and its source clock running while speakers join or leave. Gate new PCM on acknowledgement, preserve existing output on failed/cancelled additions and let one peer depart without stopping its siblings.

- Add explicit native Caldera / Plexamp availability, multicast discovery, mesh hosting and incoming source/sink membership through the shared music session. Bound peer controls and replaceable group setup, accept native additional-sink relays, and retire availability with the active profile/account.

- Open native group WAV audio without multi-second format probing and cap priming silence while the audible clock warms up. Verify scheduled pulse timing against the actual pinned Linux decoder with a timed null output.

- Match native music gain to the pinned decoder's cubic volume curve and ReplayGain, preserving equal-power fades and EQ headroom. Update queued group PCM gain at render time and discard late gain reads from retired decoders; keep synthetic native receive tracks out of session persistence.

- Schedule native receive PCM on the renderer's audible audio clock, including driver delay, and resample continuously between independent source/output clocks. Bound drift, phase correction, priming and stale-clock lifetime while preserving shared-player ownership.

- Follow native group source metadata in Now Playing and shared media controls, forwarding transport and seek to the verified Companion playback identity. Preserve paused group membership and feed silence until resumed audio establishes a fresh frame clock; retire subscriptions on source or account changes.

- Fold known surround and height speaker layouts into native group stereo output while retaining original multichannel PCM for visualizations. Reject unknown, duplicate or non-finite capture data before transmission.

- Serve bounded native-source metadata and target-qualified, replay-protected transport controls to selected group peers through the shared music session. Correct stale documentation: the current dependency lock already includes the ordered PCM ABI.

- Follow native music-source hardware drift with bounded transmit-clock feedback and monotonic descriptor timestamps; prevent rejected receive timing outliers from changing frame unwrapping. Accept the empty HTTP 200 command acknowledgements emitted by current native Companion players.

- Send the shared music queue to explicitly selected native Caldera / Plexamp speakers after acknowledged membership, with bounded PCM mixing, resampling, clocked UDP output and account-scoped cleanup. Keep queue occurrences and local transport authoritative, and restore prior local muting on departure.

- Expose ordered, bounded music PCM capture on Android, Apple, Linux and Windows, sharing the native tap with presentation-timed visualizations and releasing capture on player teardown.

- Receive a selected Caldera / Plexamp source through the shared music player using bounded Xita framing, clock mapping, packet reordering and loss concealment. Retire the stream on account, profile or playback ownership changes; send the native Hello handshake for manual connections. Physical synchronization remains unmeasured.

- Enter and verify native Open Media qualification fields through the real keyboard on Wayland before accepting HTTP consent or starting playback.

- Wake aerynOS source tracking after canonical main updates and automated release-metadata reconciliation using a dedicated repository-scoped credential, retaining scheduled catch-up and independent native qualification before package publication.

## [3.0.33] - 2026-11-11

- Pin Apple authentication dependency metadata to its immutable official specification and normalized sandbox checksum, preserving the same code and dependency versions when CocoaPods CDN metadata changes.

- Provision and verify the Tizen Rust launcher before native compilation, keeping the pinned MilkRust compiler isolated without modifying the host launcher.

- Keep Nix package versions and hashes synchronized with complete, authenticated releases, retrying concurrent metadata updates without rebuilding the application.

- Allow bounded GitHub tag propagation after freezing a qualified source, without recreating tags or accepting mismatched references.

- Keep OpenMedia app links inside the active profile navigator, and allow standalone playback without a multiview workspace. Preserve the existing profile-owned mini-player while preventing route-construction failures that left audio playing behind a black screen.

- Isolate the relay store write queue between widget test clocks, retaining ordered account teardown, download preservation and same-account re-login coverage.

- Align Apple native qualification and tvOS AOT with the Apple Silicon macOS 26 / Xcode 26.5 release toolchain, preserving the layered icon, pinned native Swift features and SDK-matched native tests.

- Build the relay and its health check with Go 1.27.4 to address the standard-library HTTP server race in [GO-2026-6859](https://pkg.go.dev/vuln/GO-2026-6859), including the matching immutable multi-platform container builder.

- Require native qualification to show moving video and audio on the untouched Open Media route as well as the standard server player; seeking or reattaching cannot stand in for initial-frame readiness.

- Reveal native video when playback renders its first frame before the view mounts or a playing surface is reattached. The shared widget reads current frame readiness across player backends while preserving explicit loading and display-negotiation holds.

- Include XKB keyboard data in the Nix runtime so GTK can initialize and accept keyboard input inside the package environment.

- Prepare the unchanged pinned iOS Steam sources before Xcode with bounded retries, so dependency-network failures stop before expensive compilation and the Xcode phase reuses the verified source recipe.

- Keep cold offline Jellyfin/Emby rating intents in the exact saved client namespace so they can reconcile after discovery.

- Control existing Caldera/Plexamp groups from music synchronization: discover native speakers or connect manually, select a source and additional speakers, and send native group, transport and volume commands. Native audio-node interoperability and physical synchronization remain unqualified. Independently implemented using [anatosun’s protocol research](https://github.com/anatosun/caldera-snapjack).

- Restore detached Chromecast music controls after restart only for the acknowledged receiver queue and the same profile accounts, without saving stream URLs or reloading the receiver.

- Record music ratings during a cold offline start using the saved profile account, and review remote conflicts before replaying them after reconnection.

- Keep Apple workflow ownership separate from the approved source checkout when cleaning build workspaces. Reuse a separately verified signed tvOS repair output when only iOS still needs building, preserving the same qualified product source and native dependencies.

- Preserve the explicitly selected tvOS runner pool when recovering signed Apple packages, without adding a candidate source reference.
- Browse personal Plex music history with managed and shared user tokens. Owner queries stay filtered to the owner, and non-owner pages reject mixed users and pin the returned server account for further pages.

- Refresh music rating conflicts when another device changes the server value during resolution. Choices from the older conflict cannot overwrite or discard the updated decision.

- Release a returned or stopped Chromecast queue as soon as the same receiver acknowledges its stop, so another queue can be transferred immediately.

- Keep album titles out of track performer credits. Music details distinguish explicit release editions from audio versions and show the versions' audio codecs and channel layouts.

- Evaluate release build jobs after intentionally skipped capture/CI ancestors, while requiring successful source validation. Permit retrying an audited validation-only recovery run that produced no build, artifact or publication side effects.

- Return a standalone Chromecast music queue to this device from Now Playing. Playback resumes at the receiver's current occurrence and position, keeping shuffle order and duplicate tracks.

- Bind a detached Chromecast queue to its acknowledged media session and exact receiver occurrence before preparing a return to local playback.

- Start a saved music station from shuffled tracks, shuffled albums, least played tracks, or oldest releases. The filter editor follows the station's track or album mode, and an invalid album block is skipped in full.

- Keep rolling mixes bound to their original server account across refills and restart. A replaced authentication session cannot append a late batch.

- Repair Apple release packaging without changing the qualified application source: pin iOS device archives to the bundled arm64 ABI and make copied native frameworks writable before re-signing. Reuse successful platform artifacts with an exact reviewed packaging revision and publicly attested source identities. Include the complete upstream people/source ledger in public release notes.

- Check Plex loudness data from Music details and request server analysis of a track when the current account owns a supported Plex server.

- Distinguish missing Plex loudness data from failed or refused reads, and validate track provenance and server ownership before accepting a manual analysis request.

- Keep mix and Sonic Adventure previews tied to their original source accounts and visible libraries. Playback, queueing, downloads and playlist saves reject a revoked preview.

- Keep sequential albums gapless even when queued from a playlist. Sweet Fades follows edits to the actual queue and stays available for shuffled and mixed queues.

- Transfer an eligible music queue to Chromecast from Now Playing. The receiver can advance the prepared queue after the sender disconnects, and the phone retains its queue paused after an acknowledged handoff.

- Prepare bounded standalone Cast music queues in playback order, with separately identified repeats, paused receiver acknowledgement, and authorization checks on every source.

- Browse paged Plex server playback history from Recently Played for music libraries owned by the active Plex account. Keep provider plays separate from local listening charts and paired imports.

- Add bounded Plex music-history requests that validate each event against the verified server owner and requested library.

- Use the app's rounded transport and speaker icons in listening history and synchronized groups.

- Scan authorized music NFC links from Music home on Android. Cancelling or replacing a scan invalidates its tag callback without consuming the next scan.

- Keep loaded listening history pages visible while local playback and paired-device imports refresh the list. Coalesce database notifications and rebuild the current window with cursor pages from one snapshot.

- Edit native Plex smart-playlist directory rules without losing repeated clauses, exact operators, relative dates, source types, grouping, sort or limits. Track, album and artist rules keep their server query semantics during preview and save.

- Bind Cast ownership to both the receiver connection and media session, prepare loads paused before authorized playback, and time out stalled native acknowledgements. A failed local return after receiver revocation keeps the selected occurrence without advancing or autoplaying.

- Add an iOS music widget with expiring Now Playing metadata and profile/queue-checked transport on iOS 17+. The widget never restores playback from stale data and is embedded in signed archives when its separate App Group provisioning profile is configured.

- Read and write credential-free music NFC links on supported iPhones from Music home and Music details. NFC-capable signed builds use the existing profile authorization path; builds without the reader capability keep NFC controls hidden.

- Manage independently paired music receivers from Now Playing's Sync screen, with discovery, secure pairing, per-endpoint removal and profile-bound teardown without replacing the existing companion control peer.

- Add independently negotiated music group endpoints with per-device clocks, departure and authorization guards, so one receiver can leave without pausing the leader or disconnecting other receivers.

- Import paired-device listening history through bounded cursor pages, portable account matching and cumulative occurrence-ID reconciliation. Legacy unscoped events stay private, replay cannot add plays, and imported events never send server scrobbles.

- Bind newly recorded listening occurrences to portable account identities, keep legacy unscoped history private, and reject conflicting occurrence IDs before cross-device reconciliation.

- Route Chromecast music through the existing shared queue and controls, with receiver-only stream resolution, paused load acknowledgement, repeat/shuffle/duplicate preservation, and receiver-takeover fallback without local DSP claims.

- Add acknowledged remote music output switching inside the shared queue, preserving playback occurrences and playhead while rejecting stale preparation and returning locally paused after receiver revocation.

- Add an idempotent COPR EPEL10 target bootstrap for x86_64 and ARM64 that preserves existing Fedora targets. Native Red Hat family installation and playback qualification remain required before advertising support.

- Dispatch Cast media loads before awaiting receiver acknowledgement, retaining synchronous status events and cleaning up failed or timed-out handshakes.

- Qualify Apple simulator startup on fresh, SDK-matched job-owned devices. Preserve existing simulator saves and real tvOS database recovery checks, and retain ownership receipts for cleanup.

- Preserve local listening/report ownership when a paired music group fails source preflight, and correct smart-playlist integration lints found by the whole-repository analyzer.

- Harden group departure against replayed invitations/acknowledgements and transport failures; prevent delayed Cast status/report callbacks from retiring or reporting a replacement receiver session.

- Await real Linux music-decoder destruction before checking survivor progress and completing native sanitizer qualification. Preserve asynchronous application teardown and leak detection. Allow release operators to skip manual Discord dispatch while package and store delivery continues.

- Add an explicitly negotiated two-device music synchronization group over authenticated companion pairing: receiver preflight, monotonic clock-offset sampling, sequenced playhead anchors, drift correction, heartbeat expiry, and lease-bound teardown. Queue/mode replacement ends the group; arbitrary multi-endpoint grouping and acoustic latency qualification remain separate.

- Bind Cast loads to profile/authentication and matching receiver media-session acknowledgements, serialize competing loads, and retire progress/control ownership when another sender replaces the media.

- Write durable music links to writable Android NFC tags from music details, with explicit scanning/cancellation, tag-capacity checks, optional hardware support, and credential-free NDEF records resolved through normal profile authorization when scanned.

- Add an Android home-screen music widget with live metadata and localized transport accessibility labels. Controls use the shared profile-scoped session, reject stale widget intents, and never persist stream credentials; internal app installation is required.

- Preserve server ownership when refreshing playlist metadata and bind existing smart-playlist editor loads to the profile that requested them.

- Detect server-side rating/favorite changes before replaying offline music edits, retain conflicting decisions for explicit resolution, and recognize writes already acknowledged by another device.

- Create, preview, edit and copy Plex music smart playlists with ordered nested expressions, sorting and limits. Filter-form additions preserve existing expressions and writes retain server-side rules rather than fixed track lists.

- Expose music performers, writers, producers and available composer/contributor credits alongside exact edition and media-variant details, with account-bound metadata loading rather than title-based recording merges.

- Build the registered Linux dual-decoder test before CTest and always execute native reliability tests, including when kernel ThreadSanitizer entropy tuning is unavailable. Explicitly requested sanitizer instrumentation must be available; compilation alone does not establish runtime qualification.

- Browse live, profile-owned music listening occurrences through bounded cursor pages, preserving repeated plays and deterministic ordering without loading all history.

- Revalidate station previews before both Play and individual track selection. Reject account, hidden-library and download-ownership changes; play owned offline previews without an online fallback.

- Keep station storage-budget units and the unlimited marker inside the translated label on every base locale.

- Exercise independent concurrent music decoders against real Linux libmpv with generated PCM and null output, including separate gain and outgoing-core teardown. This is not acoustic or physical-device qualification.

- Restart the paired Linux music endpoint when reinstalling its service, preserve service files if stopping fails, and expose failed service status to diagnostic callers.

- Add a customizable Favorites music shelf and large driving shortcuts for favorites and owned downloads. Revalidate source visibility and download ownership before explicit playback in the shared session.

- Apply separate cellular and remote music streaming-quality overrides, with cellular taking precedence and unchanged original-quality offline downloads.

- Add estimated per-station download storage budgets with whole-album preservation, retry validation, and accounting for already linked download bytes during scheduled refreshes.

- Remember the last 20 explicitly submitted searches per profile, with one-tap replay, individual removal, and clearing. Typing alone does not save partial queries.

- Keep failed station download batches separate from bounded offline snapshots. Migrate older retries without losing their candidates, prune only snapshot metadata, and reject saved tracks from a different library or account.

- Use revision-checked downloaded loudness analysis for offline fades and overlapping playback. Start repeated playlist tracks at the selected occurrence instead of the first matching song.

- Reject Chocolatey installer and package payloads larger than 190,000,000 bytes before submission, preventing scanner-size regressions without removing playback components.

- Add Friendgänger Guest DJ mixing across currently accessible friend-shared music libraries, preserving queue order and rejecting hidden, revoked, or account-switched sources.

- Correct maintained Dart, Kotlin import and Linux native formatting in the newly integrated music hosts. Include acknowledged paired music-queue transfer and stable Plex Home write scopes across token rotation.

- Capture one main workflow for exact-source reusable CI and every platform build. Create the stable tag only after all required CI jobs pass, so failed preflight candidates do not consume release versions. Preserve main-only private-runner access, use private ARM hardware when hosted capacity is insufficient, and select the intended simulator SDK runtime. Keep all native and artifact gates and delivery tooling separate from frozen product source.

- Deliver aerynOS packages automatically from complete published Pleazyng releases, retaining the original Linux artifacts and requiring native qualification before feed promotion. Wake delivery directly after core publication, with retries separate from core success. Retire the separate unreleased-source build lane and repair Search navigation in its native playback harness.

- Keep queued music ratings and station retries bound to the correct account. Older pending rating records remain stored but no longer replay automatically.

- Support explicit iOS recovery builds.

- Run tvOS release AOT compilation on a compatible ARM host and support verified tvOS-only recovery while retaining successful immutable artifacts from every other platform.

- Keep the main run loop available during real Apple H.264 pixel qualification, distinguish pause event-queue recovery from immediate intent updates, and retain failed native test results for diagnosis. Use a consistent bounded completion budget for Apple native callbacks and scheduler barriers while preserving playback timing and PiP timeout assertions.

- Make tvOS native qualification await the real Dart database startup and verify its SQLite version against the embedded source receipt before the XCTest host exits.

- Distinguish bridge-owned Objective-C exports from system classes.

- Include genuine tvOS builds of the Dart Objective-C bridge and process-wide PDFium gate alongside SQLite; verify their locked source recipes, native exports and platform metadata before embedding. Use the current SDK's optional Boolean Siri resume/shuffle properties directly.

- Build and embed SQLite from checksum-pinned source for the actual tvOS device/simulator SDK, preserving the locked Dart package's compile options and FFI exports. Verify a real Dart database open and SQLite version during native qualification. Correct the iOS intent-handler override for the current Flutter SDK and allow Apple test queue barriers to tolerate startup work.

- Keep the release controller alive across bounded retries of transient GitHub inventory failures.

- Automatically deliver every complete fresh release to the configured Google Play testing track, verify the committed bundle, preserve interrupted uploads for retry, and serialize release builds and app-wide Play edits. Retire the old v3.0.7 store-repack workflows.

- Support task-owned GitHub-hosted Apple source workspaces in AppleDouble cleanup while retaining exact run/source checks and the private NFS ownership fence.

- Fix Tizen ARM sandbox compilation by declaring the ELF architecture constants required by its older audit headers; retain the existing fail-closed syscall policy.

- Prepare 3.0.31+190 as a fresh all-platform release from current source, including the shared native-video aperture clear and expired-trial review navigation repair. Supersede the v3.0.7 channel bootstrap for usable publication; preserve its original artifacts and failure evidence.

- Fix store-review access after trial expiry: retain dialog navigation on the locked screen, dismiss the review dialog with Back, and restore normal application navigation after a valid grant.

- Correct iOS local pod checksums using CocoaPods canonical metadata.
- Fix macOS LuaJIT architecture verification with current Xcode tools so native builds can validate the bundled runtime.
- Integrate all three previously deferred native playback changes into normal packages: [Amlogic Dolby Vision letterboxing](https://github.com/edde746/plezy/commit/63f8cd5a054e2ecc5c28dd30fe8066f4356a10c4), [Apple GLSL presets and ambient lighting](https://github.com/edde746/plezy/commit/2e1654b316150f59cbc4774602ed4f02a3515527), and [Amlogic/MediaTek TV subtitle timing](https://github.com/edde746/plezy/commit/6cc283a7da3d75ed90ec232dd7f5da1f25681b4f). Independently adapted from changes contributed upstream by [@edde746](https://github.com/edde746), including the supporting [every-frame subtitle-plane mpv-build pin](https://github.com/edde746/plezy/commit/f9eef589ad5fbbf4f65d37fb68aadb9dd9fb0952), while preserving Pleazyng's FEL/HDR/neural components and Android ExoPlayer Lanczos support. See [behavior and qualification](docs/pleazyng/playback-compositor.md) and [source credit](UPSTREAM_ATTRIBUTION.md#native-compatibility-integration--packaged-and-verified).
- Fix an embedded macOS startup deadlock found by real headless playback: skip PCM-tap teardown for temporary Cocoa clients that never owned a tap. Verify shader implementations in every packaged Apple architecture and retain a real GPU playback regression probe.
- Fix Windows workspace-window compilation with the supported Windows SDK target while retaining monitor-aware sizing.
- Prepare v3.0.24 from the corrected desktop workspace integration and current main, retaining the upstream source credits and Apple runtime compatibility backport.
- Build and relocate the bundled GTK input-method cache in Linux bundles and aerynOS packages so fresh password entry uses the matching shipped modules. Preserve locale-capable input methods and gate snapshots on ordinary fresh sign-in.

- Add the ordinary Linux snapshot builder and fresh native aerynOS VM harness for continuous channel qualification; automatic feed promotion is being integrated separately.

- Preserve selected source files when copying recovery entries, allowing offline recovery validation to compile and verify edition changes.
- Localize the new music audio and headphone controls across supported languages.
- Complete translations for the new Seerr request actions and source setup guidance.
- Backport the Swift 6.2 compatibility fix from [AetherEngine commit fa8cc48b](https://github.com/superuser404notfound/AetherEngine/commit/fa8cc48b93a5b9c83367bf4fb3d731fb3862a177), contributed upstream by [@superuser404notfound](https://github.com/superuser404notfound). This credits the upstream contribution, not a direct contribution to Pleazyng.
- Qualify and publish an independent aerynOS preview from source 3.0.22+181: native install, visible video, automatic Profile 7 routing and renderer-startup fallback pass in the VM. Keep physical HDR/FEL accuracy unqualified and preserve the immutable v3.0.7 failure record.

- Prepare aerynOS recipes independently from x64 checksums, and restore aerynOS as a downstream publication target subject to native qualification.
- Record the complete review of 64 upstream commits through Plezy 2.26, with originating commit and contributor links, retained fork behavior and packaged native integrations. Pleazyng keeps its name, logo, native components and GPL license file; the upstream trademark policy is excluded. See the [review and source credits](docs/maintainers/upstream-sync-2026-11-09.md).

- Run post-publication catalog verification through a read-only reusable workflow, preserving automatic validation while removing the privileged workflow-run trigger rejected by repository policy.

- AppImage update metadata and verified zsync sidecars: build x64 AppImages with fork-specific update information, verify control-file names, blocks and digests, checksum and attest both artifacts, and preserve immutable legacy images without update metadata. Independently adapted from [upstream d832b421](https://github.com/edde746/plezy/commit/d832b4212ceabc68bfee6785177f40bd2a724723), contributed upstream by [@nataloko](https://github.com/nataloko); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).
- Restore interrupted source audio, books and readers from the media-session tray using current profile authorization and the exact saved edition. Keep source URLs out of workspace snapshots, preserve background audio checkpoints, and prevent delayed resume requests from replacing a newer player.
- Prepare the Flutter 3.47.8 security engine while retaining the Windows presentation fixes independently adapted from [@edde746's upstream patch series](https://github.com/edde746/flutter-plezy/commit/06654fe6ff3fff67fdaa74e2a7c41ecbbc90bee2). Build validation and release SDK migration are pending; see [source credit](UPSTREAM_ATTRIBUTION.md).

- Restore downstream aerynOS recipe preparation and isolated native qualification under the owner’s subsequent explicit restore-and-continue instruction. Public availability remains conditional on qualified artifacts; no official repository entry is implied.

- Enable automatic Dolby Vision/Profile 7 FEL routing and compatibility fallback by default. Preserve explicit Off and manual conversion choices, try implemented local Android/Apple/desktop paths before server conversion, and retain ordinary Apple playback when the bundled DV runtime cannot initialize. Keep qualification and actual layer use explicit; neural motion smoothing remains separately opt-in.

- Add a quota-bounded, authorization-scoped music prefetch cache with Wi-Fi policy and partial-file cleanup. Separate the AAOS host-rendered media build from parked video restrictions, retain one player session, and make headphone search usable with large text and a keyboard.

- Add full-library album anniversaries, per-output music EQ assignments, and 6,029 offline-searchable headphone profiles derived from [AutoEq](https://github.com/jaakkopasanen/AutoEq) by Jaakko Pasanen and contributors under the MIT license. Explicitly identify ten-band approximations, retain source provenance and display the license in-app. Preserve station sort direction and clarify sort labels.
- Integrate a configurable Music home, device-local listening history/charts, six Guest DJ modes, saved filter-based stations with scheduled downloads, opt-in prompt playlists, music ReplayGain/EQ/preamp/output controls and named presets. Reuse existing profiles, library filters, playlists, downloads and Now Playing; protect pending work across account changes.
- Retain authorized lyrics and bounded seek-print analysis with downloaded music, add per-track lyric timing, durable music links and queued rating/favorite edits. Keep offline station playback limited to the active profile's completed downloads.
- Add shared iOS phone/CarPlay engine startup, Siri media intents, Android headless device/restriction handling and background profile-frame scheduling; expand native playlist browsing and prevent pagination from consuming CarPlay navigation levels. Native signing/build/device qualification and remaining parity code are tracked in `docs/plezyng/music/STATUS.md`.
- More reliable iOS speed-change qualification: test the immediate position jump and the steady rate after output restarts, retaining the fork’s simulator limitation and deterministic flush-order coverage. Independently adapted from [upstream 48926474](https://github.com/edde746/plezy/commit/48926474e863b8079558e41cb1d4776439ed1555), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Translate the seven new Seerr request and availability-alert messages across all supported locales, removing their temporary English fallbacks and reducing the fallback budget to its prior ceiling.

- Actionable tvOS trailers and external links: play library trailers internally, offer YouTube handoff only when its app is installed, hide unsupported browser links and report failed handoffs; preserve Seerr actions and block unsafe provider URI schemes. Independently adapted from [upstream 16d5b404](https://github.com/edde746/plezy/commit/16d5b404cb14163a776b701265e55b6f66cdfc34), contributed upstream by [@moust4ki](https://github.com/moust4ki); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Sheet safe areas beside a vertical system bar: remove the opposite status-bar inset and align hosted and modal sheets with the mobile content edge while retaining keyboard insets and back handling. Independently adapted from [upstream 04ec8506](https://github.com/edde746/plezy/commit/04ec8506c78dc29b4dfc18f751943fb6ecb89eec), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Adaptive fold and vertical-bar mobile layout: place navigation in the system bar, keep hosted sheets on one side of a fold and retain player ownership across route replacement; preserve the fork’s scrollable navigation and system-bar styling. Independently adapted from [upstream b4192d6f](https://github.com/edde746/plezy/commit/b4192d6f355921aa9dbdd89b000012e7c4496fa7), contributed upstream by [@v-vincere](https://github.com/v-vincere); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).
- Publish and natively qualify Pleazyng v3.0.7 channel repacks on AUR, Fedora COPR and the maintained Nix flake; submit the Nixpkgs package for review. Publish and install the signed Homebrew Cask, and activate the Google Play lifetime product while retaining the remaining store-review qualification gates. Replace pending installation text with the verified Pleazyng channel commands.

- Switch Android mpv display mode before decoder creation: hold VOD decoding at demux preload while display matching settles, bound and cancel stale holds, reject predecessor-player tokens, and retain first-frame Live TV matching, Dolby/FEL routing and motion-processing output targets. Independently adapted from [upstream c577edda](https://github.com/edde746/plezy/commit/c577edda5cdf4b0a0c3d5dd0d543e432c5bed0d8), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).
- Translate the new Seerr availability-alert copy across all 32 base locales (with regional inheritance), and keep unexpected quick-request failures localized instead of exposing raw exception text.

- System certificate authorities for GitHub asset redirects: retain system-only certificate trust through githubusercontent.com redirects on Android and dart:io, without enabling the upstream anime-feed migration. Independently adapted from [upstream cbd9205f](https://github.com/edde746/plezy/commit/cbd9205f2cef71973dd7cadf568477c448cb3787), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Stable package publication metadata guard: reject GitHub pre-releases even when their tags look like stable versions, retaining manual publication and the fork publisher. Independently adapted from [upstream 1dd75b3e](https://github.com/edde746/plezy/commit/1dd75b3e5e95913cdaa5b8c22911490e72dfb7c5), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Windows pending-resize engine correction: pin the checksum-verified +2 engine for the existing Flutter ABI, retaining DirectComposition and x64/arm64 cache layouts; native Windows qualification remains separate. Independently adapted from [upstream 90b7ccca](https://github.com/edde746/plezy/commit/90b7ccca68cffcfe51fc8994c3463fcbf769ec18), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Hold playback beneath the resume profile picker: pause the covered player and refuse native, media-session, Watch Together and Play Next resume intents until profile selection finishes, preserving Automotive restrictions and active PiP. Independently adapted from [upstream 9fe138ab](https://github.com/edde746/plezy/commit/9fe138aba39414e38099cc17cfd4296f47059778), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Add optional title, library and global persistence for custom video zoom, retaining session-only defaults and bounded values. Independently adapted from [upstream e90973fb](https://github.com/edde746/plezy/commit/e90973fba999838fbeb9d14b8aa8226130918be8), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Allow trusted immutable version tags to run the same hosted hybrid CI and release matrix as `main`, so exact release-source validation and publication cannot race concurrent main-branch work.

- Repair AUR, COPR and Nix repacks of v3.0.7 with byte-matched WebKit helper processes, required sandbox tools and regenerated GTK image-loader caches. Qualify Nix WebView rendering and JavaScript with the WebKit process sandbox enabled. Existing GitHub release assets remain immutable.

- Pin hosted Apple jobs to the installed Xcode 26.5 toolchain and retry the exact locked nested Dolby Vision build once after Xcode's package-model abort, retaining verified task-owned checkouts while discarding partial build products.

- Keep focus visible on light surfaces, remove gray scrim bands and declare transparent status-bar styling for pages without app bars. Independently adapted from upstream commits [4eabc30c](https://github.com/edde746/plezy/commit/4eabc30c804c9e6869a8c48fa1d6d174f7d36fbb), [13426a00](https://github.com/edde746/plezy/commit/13426a00c034097b2301967f281adbfd58381598), [c7f86ab8](https://github.com/edde746/plezy/commit/c7f86ab85fbc2c3497676744b6b5b0b6907887d7), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Debounce artwork resize requests and retain resolution on shrink, keep Watch Together guests synchronized after version changes, and select Skia on Android devices without Vulkan 1.1. Independently integrated upstream contributions by [@strata-scribe](https://github.com/strata-scribe) ([38c48f14](https://github.com/edde746/plezy/commit/38c48f14ac4107cc94b2ab2f41444f0448d64da0)) and [@edde746](https://github.com/edde746) ([6c87210c](https://github.com/edde746/plezy/commit/6c87210c6162ecaf5e9a77560353a7948e1e93bd), [d2424018](https://github.com/edde746/plezy/commit/d2424018297a00fe1f8bc97ef2bb207f6a515499)); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Retain newly-online Continue Watching copies, reconcile artwork through the authoritative on-deck fetch, and undo display switches that finish after fullscreen playback has ended. Independently adapted from upstream commits [119ce59d](https://github.com/edde746/plezy/commit/119ce59def9eacef8ac70e2b8c0d7fdfe771e0a4), [f2985a7b](https://github.com/edde746/plezy/commit/f2985a7b06b1190507946cde824779880d7d2af8), [ddcfda3c](https://github.com/edde746/plezy/commit/ddcfda3c4e349ec315f1c5496a5a0e95128b6997), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Preserve companion-remote controls across reconnect, restore TV focus to newly opened pages and avoid a flaky diagnostic counter-order assertion. Independently adapted from upstream commits [e871d095](https://github.com/edde746/plezy/commit/e871d095171855914d8f0634b3507a80e67bedce), [5076836a](https://github.com/edde746/plezy/commit/5076836a5dbb2f54b8316fdcb9d94330c1ddbf01) and [55ef954e](https://github.com/edde746/plezy/commit/55ef954e23bbcb6fac81b15a84ff7442c87c6d58), contributed upstream by [@edde746](https://github.com/edde746); see [source credit](UPSTREAM_ATTRIBUTION.md#reviewed-upstream-synchronization--2026-11-09).

- Apply the repository's native Kotlin and Swift formatters to the integrated Android isolation, car adapter, and iOS application changes before release validation.

- Verify the retained-home playback fix through the production player route and scaffold for Linux, Windows, shared Apple/mpv, and Android/ExoPlayer. Cover background artwork updates, the first-frame cover during source reloads, preserved controls, and returning home.

- Generate AUR metadata with native makepkg so its public package index receives the package stanza, checksum the local recipe sources, and preserve native provider binaries when creating Fedora RPMs without synthetic debug packages.

- Build the nested Dolby Vision package graph directly from its verified `Package.resolved` pins, removing a redundant Xcode 26 resolve-only action that aborted consistently on hosted Apple Silicon.

- Retire the mutable updater-feed branch in favor of published release assets, preserve an immutable legacy updater bridge, and continuously audit/test the Decky build dependency graph.

- Verify the signed, ticket-stapled app inside the existing macOS disk image before publishing Homebrew, rather than requiring a second ticket on the outer image. Add a locked downstream Nix flake for the existing v3.0.7 Linux release.

- Remove the vulnerable deepmerge build dependency from the Steam Cloud Decky extension, preserve its host React/UI and ESM entry contract with an esbuild runtime regression, and integrate the reviewed UI, TypeScript, React types and tslib dependency updates.
- Repair existing-release Linux channel packaging: preserve binary payloads and root ownership in AUR packages, normalize bundled ELF search paths and GTK caches in COPR repacks, and add native x64/ARM64 Nix and macOS signature qualification without rebuilding application artifacts.

- Retry the nested Dolby Vision Swift package resolution once from clean task-owned state when Xcode 26 aborts inside its package-graph model; ordinary resolver failures still fail immediately.

- Keep mixed-library search expectations aligned with the supported Jellyfin/Emby book and audiobook item types.

- Install XcodeGen and Git LFS in Apple native CI before exercising generated Dolby Vision projects, matching the release jobs on both Intel and Apple-Silicon hosted Macs.

- Correct Pleazyng's Flatpak app-data path, sandbox wording, package filenames and Play test identity. Replace upstream installation directions with Pleazyng Pacman/RPM downloads and explicit pending channel status; add checksum-pinned Nix recipe preparation and a release qualification guide without claiming unpublished packages are available.

- Add a minimal native Requests destination for movies, TV seasons, ebooks and audiobooks with profile-owned status, discovery/search and basic details. SeerrNG book requests retain format-specific availability; the minimal flow keeps destination, approval and administrative controls in the server interface. Requested downstream by [@Tatsu941](https://github.com/Tatsu941) in [#267](https://github.com/snapetech-org/pleazyng/issues/267).

- Include Book and AudioBook items in Jellyfin/Emby All browsing and library searches, fixing ebook libraries that appeared empty until switching to Folders ([#266](https://github.com/snapetech-org/pleazyng/issues/266)).

- Separate comparison statuses from their explanations: put scope notes on a new line in italic parentheses in the README and website.

- Publish a responsive website feature comparison and link it from About and the repository. Use neutral capability names, concise comparison cells and linked evidence; preserve the current logo.
- Automatically migrate untouched legacy webOS credentials to authenticated storage during startup, preserving concurrent changes and recoverability after interrupted writes.

- Run arm64-only tvOS simulator qualification on the documented Apple Silicon hosted runner, preserving Intel hosted lanes for compatible iOS/macOS checks. An Intel simulator host cannot execute the required tvOS arm64 destination.

- Include copyright metadata and a commit-pinned Pleazyng app icon in future Chocolatey packages.

- Integrate multi-seed music mixes, saved recipes, Plex sonic similarity and waypoint paths into artist, album and Now Playing screens; reuse playlist saving and downloads. Preserve full large queues in paged storage, add guarded radio continuation, album shuffle/skip, analysis seek prints, applied music EQ/normalization, signal-path information and a large-control driving view.
- Add native Android music browsing and CarPlay templates over the profile-owned music session. Native signing/device qualification and remaining Plexamp parity are tracked explicitly in `docs/plezyng/music/STATUS.md`. The existing [media-controls dependency](https://github.com/edde746/media_controls/tree/a27208e641790029ac54d825b97508575caee1a7), maintained by [@edde746](https://github.com/edde746), is vendored at its existing pin to extend its single Android media session; see [source attribution](UPSTREAM_ATTRIBUTION.md#music-media-session-integration).

- Package the embedded Android Moonlight and Steam receiver modules in ordinary app builds, including their native libraries and activity/stream implementations. Previously Gradle configured the modules without linking them into the application.

- Scroll Settings QA assertions into view on smaller phones before checking them, then restore the top of the list for deeper navigation checks.

- Prevent Android API 36 Back from navigating twice after keyboard use. While Flutter’s system Back callback is registered, let it own navigation instead of also forwarding synthesized raw Back keys; preserve predictive gestures, IME dismissal, and legacy/root Back handling.

- Retry Apple SwiftPM resolution once from a fresh run-scoped checkout after Xcode 26's internal package-graph insertion crash, while continuing to fail ordinary dependency errors without retrying.

- Make the fresh-install authentication QA flow use the setup screen’s Back control, avoiding a second navigation pop when Maestro hides an already absent keyboard.

- Remove obsolete karaoke translation entries after the room security changes, restoring strict translation hygiene checks.

- Use the verified `macos-26-intel` hosted image for Apple CI, signing preflight, and release builds after generic `macos-26` jobs were cancelled before receiving a public runner. Prepare the checksum-verified pinned Flutter SDK for either x64 hosted Macs or ARM64 private JIT, retaining the latter only for explicitly constrained execution.

- Fix native video being hidden behind media-detail artwork on Windows and other retained desktop surfaces. Clear only the video aperture after its first frame, preserving controls, surrounding workspace content, and the black startup cover ([#292](https://github.com/snapetech-org/pleazyng/issues/292)).

- Give hosted Apple validation and release jobs short, task-owned local scratch paths with bounded free-space checks and exact cleanup, while preserving the private NFS path for explicitly constrained Apple JIT runs.

- Route protected release-channel publication for containers, AUR, COPR, PPA, Snap, Chocolatey, and WinGet through compatible GitHub-hosted runners, removing the superseded private-JIT-only dispatch contract and container proxy requirement.

- Correct release-workflow guidance to match the hybrid profile: compatible Apple jobs use GitHub-hosted macOS runners, while storage-heavy webOS work retains its private JIT route.

- Add feature-documentation source footers with verified upstream PR/issue/commit links and author credits, turn the README's historical ticket numbers into links, and preserve the distinction between a source proposal and delivered behavior.

- Harden HTTP response memory limits, request cancellation, authenticated metadata origins, nested crash-report redaction, companion TLS admission, and provider request budgets. Local PINs use random-salt PBKDF2 verifiers with durable attempt limits and upgrade on successful activation; new webOS credential envelopes authenticate ciphertext and its logical key. Preserve HLS tail playback and renew active sharing leases. LAN sharing offers HTTPS and requires explicit consent for plaintext compatibility. Add automatic security regressions, enforced dependency locks, and weekly multi-ecosystem dependency maintenance. See `docs/security/audit-remediation-2026-11-09.md` for validation and remaining deployment, isolation and qualification work.

- Route trusted-main Apple validation and release builds through compatible GitHub-hosted macOS runners in the hybrid profile, retaining private Apple JIT only as an explicit fallback.

- Add a documented Plex/Plezy/Pleazyng feature comparison, distinguish inherited features from fork additions and Plex-only gaps, and correct media-link examples to `pleazyng://`. Pleazyng independently verified the upstream inventory at [commit `738e18fdc5`](https://github.com/edde746/plezy/commit/738e18fdc552ace910dedabf6e689ab74e1dae58), authored upstream by [@edde746](https://github.com/edde746); see the [source credit](UPSTREAM_ATTRIBUTION.md#feature-inventory-reference).

- Publicly credit 89 Plezy pull requests, issues, commits, and the pinned upstream inventory whose code, reports, or ideas informed implemented behavior or maintained plans in Pleazyng. The [source ledger](UPSTREAM_ATTRIBUTION.md) separates shipped adaptations, related feature context, and planned work and makes clear that those people contributed to Plezy, not directly to this fork.

- Reuse already verified Android SDK packages and retry failed SDK Manager requests before failing, preserving toolchain pins and avoiding unnecessary hosted-tool updates.

- Rebuild canceled or timed-out Android jobs during verified platform recovery while continuing to reject their artifacts for reuse.

- Disable duplicate Gradle file-system watches in ephemeral Android CI, retain dependency caches, and provide verbose build progress with bounded JVM diagnostics without stopping builds for system load.

- Include all transitive Python helpers in the release assembly checkout, check imports in isolation, and reuse verified webOS packages during an assembly-only retry.

- Link the webOS navigation channel to the existing pinned Flutter common runtime, verify that ARM link before SDK builds, and retain verified Linux/Mac repair artifacts across a webOS-only retry.

- Start independent recovery builds while source Android is still running; require its completed successful job and verified artifact before final release assembly.

- Verify the original PDFium CocoaPods XCFramework download through the asset API and allow a fresh qualified Mac build during artifact recovery without repeating successful platform builds.

- Keep download diagnostics out of CMake path output and support explicitly rebuilding Linux during verified artifact recovery, retaining required Mac notarization and Gatekeeper qualification.

- Supply the pinned Python installer loader path and support completing Apple builds for verified recovery after another platform fails; preserve immutable application CI and reject changed native download pins.

- Prefetch and install the exact webOS Python 3.14.8 archive before setup-python, retaining existing tool caches and the upstream installer completion checks.

- Prefetch the pinned SMB hook, Apple torrent CMake sources and Linux native archives through the same verified API path, preserving their original shared-cache layouts and native hashes.

- Stage pinned PDFium, Gradle, CMake sources, Windows tools and webOS toolchains through verified GitHub API downloads when release-page transport fails, preserving source pins and isolated native ABI outputs.

- Accept canonical pleazyng build provenance in TV packages and prefetch checksum-pinned SQLite, libdovi and AppImage runtime assets with verified retries. Reuse immutable application CI only after checking that subsequent changes are confined to release infrastructure.

- Set Flutter and webOS versions together, and validate package metadata in commit/CI guards and before the release driver starts CI or creates a tag.

- Preserve pointer entry and text-field focus while giving submenu Back handlers their own focus scope; retain staged filter edits until their parent editor closes.

- Keep native TV exit disabled while a dialog or another focus scope covers the home sidebar, including dialogs above the profile navigator.

- Unwind remote and system Back through playback submenus, options and paused controls before leaving the player; reserve native TV exit for the home landing page.

- Keep the canonical GitHub update feed on system certificate authorities in Android and Dart.

- Rename the GitHub repository and local checkout to pleazyng, update canonical links and runner routing, and preserve historical release verification through the original repository identity. Refresh Apple podspec metadata checksums, check them before native compilation, and recognize renamed workspaces during scoped build cleanup.

- Apply source-aware audio diagnostics to Samsung Tizen, retain native channel/rate/bitrate data, and reject contradictory source hints. Refresh spotlight and queue artwork on server changes across layouts, and cancel unfinished redirect bodies in the shared native TV proxy.

- Keep live-program and audio-format header subscriptions independently keyed, and avoid resolving an artwork URL when an item has no picture.

- Fill LG's unknown direct-play audio labels from matched original-source metadata with explicit diagnostic provenance, and stop unsupported desktop media-control calls on native TVs.

- Keep bounded redacted diagnostics in native TV app storage, including active webOS audio format changes, so playback and artwork failures can be inspected without switching the TV input.

- Recover home artwork after server reconnects and endpoint changes, keep image requests on their owning server, and use available fallback pictures for wide preview cards without remembering transient failures indefinitely.

- Show the active audio format and channel layout in playback controls, and supply native webOS codec, sample-rate, channel and bitrate diagnostics to the performance overlay.

- Keep client-only subtitle selections from burning an unrelated server-selected track, and bound redirected webOS subtitle downloads without consuming redirect bodies.

- Render local and HTTP-delivered Blu-ray PGS subtitle images over native webOS video, preserving authored positioning, transparency and timing without subtitle burn-in.

- Stream macOS release build output in verbose mode to bypass Flutter's quadratic filter on long native linker commands.

- Resolve the macOS app to its local APFS path before Gatekeeper assessment, avoiding permission failures through protected NFS source workspaces after successful signing and notarization.

- Keep Apple process observation running when a system process query is delayed under Xcode load; retry the query instead of turning successful native tests into a cleanup failure.

- Detect LG native playback silently dropping all audio tracks from an audio-bearing source, then perform the bounded audio-only compatibility retry; preserve supported passthrough and genuinely silent videos.

- Remove duplicate webOS evidence JSONs from public downloads while retaining them in the verified submission ZIP; keep macOS recovery reports in CI and preserve package provenance and Discord delivery deduplication.

- Preserve native webOS direct play and receiver passthrough on the first attempt; retry audio conversion only after explicit native audio-format rejection, retaining compatible HEVC/HDR video copying.

- Stop only the completed Apple build’s recorded orphaned Interface Builder services before scratch cleanup, preserving active compilers and unrelated processes.

- Wait for both the Apple job and workflow to finish cancellation before draining their recorded build processes, preserving the terminal-state checks during GitHub's transition.

- Refresh public release availability automatically after publication, distinguish GitHub's branch target from the immutable build tag, and preserve historical absence evidence without blocking CI on stale facts.

- Prepare the complete Pleazyng 3.0.4 corrective release with package build 163, including all current-main fixes and every required platform.

- Recover the unfinished Apple runner process observer, retain cancelled-job scratch before cleanup, and drain only captured build descendants after verified cancellation while preserving other jobs.

- Separate webOS video slots from UI audio, propagate native load failures before disposal, release failed controller creation for retries, and preserve HLS/DASH transport hints behind authenticated proxy URLs.

- Update device acceptance for search submission, single-Back playback exit, compact download menus and scrolling service pages; retain all Maestro artifacts in the requested directory and document the full headless qualification procedure.

- Route offline playback acceptance through its dedicated CI control proxy, and reject direct attempts without that proxy before building or installing.

- Consume Android's duplicate system Back callback while the app owns a held Back key, preventing a single press after text input from closing two profile or settings screens while preserving gestures and app exit.

- Give the media-detail overflow button a localized accessible name so phone users can discover actions such as Download after the toolbar compacts.

- Update device acceptance flows for the local HTTP consent dialog, current profile labels and keyboard dismissal, and allow installing test-only Android APKs in the headless runner.

- Keep native instrumentation facade APIs and callbacks in the test-only Android variant, and pass complete MPV arguments so release optimization does not remove test entry points.

- Finish source database initialization before opening another connection, preventing first-launch SQLite migration races that can interrupt profile teardown and logout.

- Package matching release Flutter engine and Dart artifacts in Android's minified validation build, and boot its activity during instrumentation to catch VM startup failures.

- Keep the library picker visible on phones by placing toolbar actions in an accessible overflow menu and truncating long library titles within the available width; Pleazyng independently adapted [upstream Plezy issue #3021](https://github.com/edde746/plezy/issues/3021), reported by [@Altarentys](https://github.com/Altarentys) and fixed by [@edde746](https://github.com/edde746) in [commit 06598fe](https://github.com/edde746/plezy/commit/06598fe202259c70311f65a43fe76eac8c5f1e90). See [UPSTREAM_ATTRIBUTION.md](UPSTREAM_ATTRIBUTION.md#narrow-phone-libraries-toolbar-fix-2026-11-18).

- Make the compressed-subtitle boundary fixtures use explicit best compression so their original size and compression-ratio assertions remain valid with newer JDK zlib versions.

- Preserve ML Kit's manifest-discovered registrar constructors during Android shrinking so on-device translation can initialize, and exercise them in the minified instrumentation suite.

- Point every Maestro end-to-end flow at the current Pleazyng application ID and guard it against Android identity drift.

- Include the safe HTTP helper in the Jellyfin test fixture image, make its seeded configuration writable by the non-root server, and supply translations to the TV games acceptance harness.

- Fix the Steam timer teardown call after adapting queue callback signatures, restoring native builds with strict C pointer checks.

- Document clean rooted-TV deployment of the published webOS IPK, and keep SSH input open while observing native install/remove completion without requiring the ares CLI.

- Skip nonexistent log downloads for skipped Apple jobs during artifact-only release recovery, avoiding misleading warnings and repeated delays after successful assembly.

- Verify an existing immutable release tag immediately before draft creation, and use the default branch API permission target so release-only recovery works with the normal GitHub token.

- Remove validated interrupted-signing temporary files and NFS AppleDouble metadata from the owned macOS signing copy, and canonicalize identical entitlement keys without changing effective permissions before sealing nested bundles.

- Retain a verified APFS compilation snapshot automatically before Mac signing, preserve it after packaging failures, and remove only that snapshot after successful DMG upload.

- Assemble the complete release from verified original platform artifacts and a fully qualified Mac packaging recovery, preserving exact-source CI, native inputs, all platform requirements and signed provenance.

- Allow signed macOS-only validation and compilation recovery with the hybrid runner profile, retaining main-ref and CPU baseline checks.

- Recover a completed same-version Mac compilation for signing-only validation with explicit source, job, tree-hash and compiler-setting evidence; signing, notarization, Gatekeeper and package checks remain mandatory.

- Make copied read-only macOS frameworks writable inside the owned app bundle before re-signing, preserving shared caches and rejecting external bundle symlinks.

- Validate macOS Developer ID signing, timestamp access and notarization credentials before compilation, using a checksum-pinned job-local intermediate without duplicate imports and restoring the original keychain search list.

- Drain active jobs after a release platform fails, preserve their artifacts and diagnostics, and stop obsolete queued Apple builds automatically.

- Resolve webOS audio visualization namespaces, retain textures for the legacy SDK lifetime, and compile-check every audio plugin source before building the engine.

- Restore the Tizen visualization helper execute permission after SDK packaging without changing signed file contents, and retain failed package diagnostics.

- Make scheduled HLS completion tests independent of machine speed while preserving complete-segment AES decryption checks.

- Isolate RomM manual PDF rendering behind the TV platform adapter, preserving supported PDF viewers and detecting unsupported Tizen imports before native builds.

- Prepare the complete Pleazyng 3.0.3 corrective release with package build 162, preserving the earlier immutable tags.

- Publish QAIRT context manifests atomically and reject previously published output directories, preserving valid package metadata after interrupted builds.
- Identify native Tizen video output in playback diagnostics when the player reports no output property.
- Keep Google Tensor export filenames and provider keys consistent with runtime model packs, accepting compiler-suffixed output names without selecting other targets.

- Keep local and CI build validation independent of SDK analytics requests while retaining every diagnostic and check.

- Retain Windows visualization helper debug symbols in the build artifacts directory rather than shipping them in the application bundle.

- Build the Tizen visualization helper with the bundled Khronos EGL headers and include those headers and notices in its corresponding source archive.
- Prepare Apple release sources from the exact Git revision without copying ignored caches or filesystem provenance metadata over NFS.

- Stage the executable Pleazyng launcher consistently across Linux release bundles, CI, Snap and COPR packaging.
- Check localization source-review snapshots and generated native resources before committing, matching the release CI checks.
- Derive tvOS framework deployment metadata from every selected Mach-O slice, correcting read-only build copies while preserving shared caches and genuine higher runtime requirements.
- Accept canonical and legacy Pleazyng deep links in the shared Apple handler, with native alias tests and registration consistency checks.
- Harden edge OAuth against oversized-body stalls, cross-site session creation and single-client daily quota exhaustion; apply consistent browser security headers.
- Preserve successful GitHub releases when later notifications or store/package publication fail, and support targeted channel retries against immutable release artifacts.
- Keep WinGet and Chocolatey metadata preparation independent of required platform artifacts and checksums.

- Keep edge-hosted provider authorization redirects in the browser instead of following them inside the relay.

- Host MyAnimeList and AniList sign-in on a bounded Cloudflare OAuth service while preserving existing callback URLs and local Trakt and Steam authentication.

- Pin all native playback platforms to the current verified fork revision and reject stale native dependencies before release builds.
- Add Trakt browser sign-in with S256 PKCE through the owned HTTPS relay while retaining TV device-code sign-in; include Trakt attribution and privacy/disconnect information.

- Sign macOS helpers and nested code before sealing their containers, preserve helper entitlements, and refresh runtime receipt hashes after final signing.

- Preserve macOS exception handling across the bundled Rust, LuaJIT, Objective-C and C++ runtimes by packaging the pinned LuaJIT archive as a separate signed dynamic library.
- Update the iOS native tests to import the renamed Pleazyng application module.
- Keep the native tvOS Steam HDR plane compatible with the tvOS SDK while preserving its 10-bit PQ presentation path.
- Run the two Linux sanitizer jobs concurrently on hosted runners while preserving private-runner serialization.
- Configure hosted Ubuntu mirror-list files as well as classic and Deb822 package sources, so CI and release downloads use the official HTTPS archive with bounded network retries.

- Use the macOS SDK's OpenGL 4.1 profile constant in both visualization hosts so the bundled runtime compiles on current Xcode versions.

- Isolate Apple Dolby Vision runtime subbuilds from the enclosing app's Xcode settings, preserving unique framework outputs, pinned dependencies and the older API deployment floor.

- Select Rust compiler tools from the isolated pinned toolchain so Apple visualization builds do not depend on global Rust shims.
- Keep validated Steam relay ports explicitly typed as 16-bit values in Windows builds.
- Use Ubuntu's main HTTPS archive for hosted Linux sanitizer dependencies, with download retries and timeouts while preserving private-runner package sources.

- Respect disabled audio in controller-only Steam sessions and keep codec negotiation tests explicit about video and input capabilities.
- Match Steam worker, timer and queue callback signatures to the APIs that call them.
- Accept Xcode-created empty visualization output directories while retaining artifact verification.
- Keep Windows visualization paths and ABI comparisons compatible with strict C++20 builds, and use the existing Flutter monitor-DPI helper for detached playback windows.

- Build the renamed application target in both Linux native reliability jobs, with one shared check for Linux and Windows target names.
- Correct Apple local pod checksums using CocoaPods' installed JSON specs, preserving dependency versions and deployment locking.

- Accept registered `pleazyng://` links in the Android native handler while retaining legacy aliases, and check native acceptance alongside platform registrations.
- Keep Apple CocoaPods lockfiles aligned with recording plugins while preserving existing dependency pins.
- Declare OpenGL/GLX and Wayland server libraries found in the complete Linux bundle across the Debian, RPM, PPA, COPR and Snap recipes.
- Run independent Android, Linux native and server CI jobs in parallel while preserving all required release checks.
- Build the Windows streaming helpers with the conforming preprocessor, macro-safe controller argument names and warning-clean audio/video code.
- Correct scalar affine matrix transposition and preserve translation in ARM64 streaming transforms.

- Keep Windows native CI aligned with the renamed application target and check out only the runtime's corresponding source when building MilkRust, avoiding unrelated overlong preset paths.
- Restore the truncated Linux gamepad input/hotplug handlers from the checksum-verified upstream package, preserving local effects support, and include the standard exception header used by playback.
- Keep the private Mac awake automatically for each ephemeral runner's lifetime, releasing the idle-sleep assertion when that runner exits.

- Prepare the pinned visualization runtime before desktop CI configuration and refresh Apple packages before Flutter configuration.
- Validate documented release absence against authenticated GitHub metadata without treating authentication or server failures as an absent release.

- Preserve UTF-8 extension bytes when selecting visualizer texture decoders under C++20.

- Allow explicit signed Apple archive and notarized Homebrew Cask qualification during GitHub-only releases, validating requested steps and assets without enabling store uploads.

- Bundle the pinned native Vulkan loader alongside libmpv and shaderc, preserving its symlink chain and rejecting stale native archives without it.

- Require compiled PME Vulkan evidence in every Linux and Windows native package before promoting application pins.

- Build and bundle the Samsung neural provider automatically in ordinary Android builds, retaining vendor licensing and checksum-bound source receipts.

- Include implemented neural/NPU experiments in normal compatible builds with the persisted Motion smoothing → Neural opt-in, and bundle Intel NPU and Vulkan GPU providers together on Linux x64.
- Reject CRLF header injection in the Apple experimental playback bridge, including headers supplied through MPV change-list commands.
- Declare the Vulkan loader and other shared-bundle runtime dependencies consistently in PPA, COPR and Snap packages, and verify alternate recipes against the canonical Linux package lists.
- Repair Apple Distribution PKCS12 import and certificate-chain resolution, validate new-bundle profiles, and archive iOS/tvOS with separate app/extension signing bindings.

- Curated title extras with strict identity and publisher checks, bounded previews, profile-specific exclusions, and optional evidence-backed AI search.
- Isolate Steam relay regression tests from a running desktop Steam client and model server deletion permission before validating shared-file deletion.
- Add Microsoft Store lifetime billing with verified online licence ownership and separate trial/IAP MSIX payloads; preserve free direct Windows downloads.

- Refuse incomplete native engine pin promotions and retain checksum-bound package receipts for every required architecture and implemented neural path.

- Keep Homebrew release checks aligned with verified repository downloads and versioned Cask publication.

- Size Apple Flutter SDK disk preflights from verified archive metadata with a 4 GiB local reserve and 12 GiB runner admission floor; recover NFS mounts through the stable VPN route without depending on a hung app command.
- Complete privacy translation fallbacks and stabilize local artwork regression checks by waiting for actual asynchronous file resolution.
- Resolve the Apple runner's GitHub API repository from the checkout independently of product rebranding.

- Target Amazon API uploads by the console App ID and preserve listing metadata, artwork and review state during binary updates.

- Fix Android Clang compilation of the visualization GPU drain callback while preserving the graphics loader ABI.

- Fix malformed Steam input-only and Granite patch headers that blocked fresh Android/Fire TV builds, and expose native source preparation errors before compilation.
- Keep service endpoint regression tests and store-preview tooling aligned with the current Pleazyng integration.

- Require a signed Amazon Fire TV / Stick APK and verification receipt in release assets, with an Android-only validation build and the renamed Amazon lifetime unlock SKU.
- Translate all caption and speech-processing status messages across 37 locales, verify generated locale resolution, and record the completed audit regression checks and remaining delivery gaps.
- Batch Android download capacity checks with bounded byte/time budgets, retain disk-full handling through flush/close, and keep restored downloads with missing managed media available for retry.
- Exclude replaceable Android/macOS offline media from backup, recheck Jellyfin/Emby deletion permissions, prevent repeated remote context actions, and record consistent HDR configuration diagnostics across platforms.

- Keep configured service endpoints on system certificate trust, validate storefront brokers, repair rebrand-sensitive regression fixtures, and verify native torrent reads beyond 4 GiB.
- Record current release availability separately from historical publication evidence when the recorded release is no longer returned by GitHub.

- Share a Dart source formatter that preserves canonical generated files, preventing formatting and generation from repeatedly invalidating each other.

- Run the full Flutter application regression suite once in the required Unit Tests job, preserving browser and vendor coverage without repeating the suite during code analysis.

- Repair integrated Games, RomM, karaoke, visualizer, localization and native runtime build failures. Keep optional fork services from breaking local Games and companion remote sessions when no relay is configured, and preserve results and filters during progressive search.

- Include webOS and Tizen in every complete versioned release, verify actual package source and checksums, and build the release matrix once after exact-source CI. Keep physical-device qualification separate from feature availability.
- Isolate offline converter workers from app and Python loader overrides so bundled runtimes also work on newer Linux distributions with a different system shell.
- Prepare 3.0.1 with matching webOS metadata and a shared Linux client SDK that resolves without the producer's private Lua and Wayland protocol build dependencies.
- Open bundled offline HDR10/SDR exports from Playback settings when Dolby Vision experiments are enabled; select synchronized layer files and save a new local MKV without replacing source files.
- Package a self-contained Linux FEL-derived HDR10/SDR converter with its Python runtime, decoder, compositor and encoders; verify actual exports without network access or system tools. Keep Apple experimental video below Flutter controls and make incremental runtime packaging repeatable.
- Bundle experimental Dolby Vision/FEL playback in normal compatible builds and use a persisted, default-off Settings switch. Add an in-app Apple runtime for macOS 15 and iOS/tvOS 18 while retaining the normal app deployment floors; device output remains unqualified.
- Keep Android FEL reconstruction controlled by the runtime experimental setting when a FEL-capable engine is bundled.
- Build the pinned MilkRust runtime with its corrected dependency lock and compiler fixes, keep isolated rustup installs independent, and verify bundled presets through actual GL/GLES rendering.
- Correct the v2 torrent transfer fixture and update remote playback reporting and P2P storage documentation.

- Preserve search results on cancellation and filters during partial responses, and keep optional relay absence from crashing settings.

- Preserve typography sizes when applying theme packages, reject encoded RomM path traversal before URL normalization, trim karaoke VTT terminators and distinguish damaged recording data from I/O failures.
- Register the selected Plex version and stacked part before direct play; keep stream identity across external-player and Cast progress reports, and recheck server deletion permissions before removal.
- Add held-select context actions to focusable list rows, a per-launch Linux HDR output override, and iOS backup exclusions for managed downloads and artwork.

- Keep automatic download rules stopped after storage exhaustion until an explicit download or retry; batch desktop capacity checks within a bounded write budget and count reclaimable iOS storage.

- Fix karaoke file-picker/TV APIs, nullable media titles and optional player interfaces; register desktop microphone capture plugins.
- Patch Steam Cloud plugin build matching and cleanup dependencies while preserving the Decky Rollup preset.

- Restore truncated Games screen actions and repair malformed visualizer validation.
- Rebrand the app and generated platform artwork as Pleazyng by SnapeTech, migrate public package identities and media/OAuth links, and align future release and package recipes while retaining the current repository name.

- Declare the RomM WebKit runtime in Linux packages and keep release-recovery checks aligned with mandatory webOS delivery.
- Patch the karaoke separation runtime, constrain local model checkpoint loading, and verify CPU stem generation with the current audio backend.
- Fix the black screen after sign-in when a profile binds before the file-source database finishes opening, and retain bounded webOS widget-error diagnostics.
- Resolve webOS dependencies once with the enforced lockfile, keep its package version at 3.0.0, and reject stale package metadata before starting a build.
- Announce published stable releases to Discord automatically, including GitHub-only releases, and retain per-message delivery receipts for safe retries.
- Share Android CI/release caches and apply the Maven Central mirror before Flutter's included Gradle build resolves plugins.
- Keep Apple JIT queue discovery active before platform jobs appear and retry failed launches while their jobs remain queued.
- Keep Swift package resolution inside each Apple job's DerivedData directory so completed JIT jobs reclaim that output.
- Reclaim default Xcode DerivedData belonging to a completed Apple JIT job after retaining its logs and failed build products.
- Set the Apple JIT APFS admission floor to 37 GiB, matching the pinned Flutter installer’s 30 GiB reserve plus 7 GiB install headroom.
- Automate serial Apple JIT job handling in release runs and preserve per-job diagnostics.
- Pin the validated WebOS engine archive produced by the release builder and keep GitHub-only macOS artifacts unsigned unless notarized Homebrew preparation is requested.
- Bound the Flutter Chrome CI browser test and per-test timeout so stalled runs terminate.
- Verify the WebOS objcopy tool with the same install-root-normalized hash used by the pinned NDK environment check.
- Keep 3.0.0 iOS and tvOS developer artifacts available for GitHub-only releases, with signed App Store IPAs behind an explicit opt-in.
- Normalize LG NDK tool and environment-fragment hashes across per-run installation paths so the WebOS candidate verifier accepts the checksum-pinned SDK.
- Fix tvOS release framework selection, Windows app-local runtime installation, Android R8 compatibility, WebOS SDK setup, and trusted-main hosted Linux Snap packaging.
- Keep the Windows CMake install prefix concrete while routing runtime files, libraries, and notices to the executable directory.
- Build macOS release candidates with Flutter's Xcode signing overrides before optional Developer ID signing and notarization.
- Cache and verify the pinned FFmpeg header archive for Android private JIT CI and release builds.
- Use direct FFmpeg downloads only on the trusted public hybrid lane, run native formatting on hosted Intel macOS, and keep Flutter Windows plugins on MSVC while building the ARM64 Whisper dependency with Clang.
- Retry transient TLS resets in Windows Flutter setup and wait for slow iOS simulator decode callbacks.
- Fix WebOS release candidate setup when the verified LG NDK installer is downloaded without executable permissions.
- Give the LG NDK installer system Python and core utilities while isolating setup-python's library path.
- Source the LG NDK environment without setup-python's inherited loader path, then restore libpython for the Python 3.14 engine tools.
- Restore GGML import-library dependencies to the Windows ARM64 Whisper plugin link interface.
- Fetch full Windows source history so the pinned Opus CMake version probe can resolve tags.
- Mount Apple JIT source workspaces under writable `/Volumes` so the Mac can provide the short NFS path without changing its sealed root volume.
- Remove AppleDouble files created while preparing pinned Steam sources so Xcode does not compile Finder metadata as C source.
- Use a short Apple NFS workspace path for Dart native-asset install names, and include EGL headers absent from the pinned Tizen SDK rootstrap.
- Select one Git executable when patching the pinned Flutter tool on Windows ARM64.
- Fix the hybrid Linux release runner expression so release jobs parse and dispatch.
- Run compatible native formatting on standard macOS runners in the 3.0.0 hybrid CI profile.
- Delete AppleDouble sidecars directly from per-run NFS source workspaces before iOS and macOS Xcode builds.
- Give Android release builds more memory on private JIT guests and install the pinned Python dependencies required by the webOS engine bootstrap.
- Exercise multi-frame Windows Steam decoding in native CI and report dropped frames.
- Require a successful exact-main all-platform release-mode candidate before creating the version tag.
- Build the bundled Mbed TLS Everest crypto helper as a static library when the parent enables shared libraries, fixing Windows native links.
- Fix the Windows build-guard test fixture to include the Steam CMake file that verifies the static Mbed TLS configuration.
- Keep Apple SwiftPM checkouts, Flutter build output, Xcode DerivedData, result bundles, and signing archives on local APFS while using NFS for scoped source workspaces and SMB for verified retained archives.
- Fix MSVC Windows builds by giving controller axis values distinct local names.
- Build native Windows ARM64 with MSVC plugins and the pinned Clang-built Whisper backend on the standard `windows-11-vs2026-arm` runner in the 3.0.0 hybrid profile.
- Keep Windows native sample interpolation explicit about its float output precision so MSVC does not promote conversion warnings to errors.
- Fix Windows C++20 builds that treated deprecated UTF-8 path APIs and HDR SDK shim warnings as errors.
- Preserve Android API 25 compatibility when matching Google Tensor LiteRT device models.
- Fix Steam video decoding on Apple by supplying monotonic VideoToolbox presentation timestamps.
- Restart the Gradle daemon before Android API compatibility lint to avoid carrying memory from JVM tests.
- Bundle the locked Sherpa ONNX Linux runtime pair and verify it resolves before packaging.
- Route Android Gradle and Robolectric runtime downloads through Google's Maven Central mirror to avoid shared private JIT egress 429 throttling.
- Check Android fallback event ordering on the fallback event stream and upload Gradle JVM test reports after CI failures.
- Keep Android MPV fallback CI tests aligned with video-surface resume behavior and native open-event ordering.
- Drain download manager callbacks before closing the application database, and keep desktop exit bounded when work does not settle.
- Keep the pinned tvOS Flutter framework in native test products after Flutter asset generation.
- Localize subtitle, external-access and music visualizer controls.
- Keep the iOS CocoaPods lockfile checksum aligned with the current Podfile.
- Update iOS and tvOS native test doubles for the shared MPV video-rect method.
- Build the Tizen torrent bridge with libtorrent session parameters to avoid a duplicate link symbol.

- Make release run names show the action, runner pool and tag; route platform matrices by explicit targets.
- Verify the imported macOS signing identity is a Developer ID certificate before signing and notarization.
- Align Dolby workflow route checks with the private Windows x64 and macOS ARM64 JIT labels.
- Load the Google ML Kit simulator helper after Flutter creates CocoaPods plugin symlinks.
- Fix native Kotlin formatting in the Android LiteRT model validation message.
- Keep recently added playback and subtitle messages on the approved English fallback until translations are reviewed.
- Guard iOS-only Flutter callback headers so the pinned tvOS engine builds with Xcode 27.
- Verify Apple Steam archive architectures one at a time for Xcode 27.
- Offer a server transcode after an eligible Plex HTTP 500 file refusal; Pleazyng adapted the behavior from [Plezy PR #2911](https://github.com/edde746/plezy/pull/2911), with full source credit in [UPSTREAM_ATTRIBUTION.md](UPSTREAM_ATTRIBUTION.md#credited-plezy-commits).
- Preserve health status after a transient timeout when the current server endpoint is still reachable; independently integrated [upstream commit 41c8aa0768e9](https://github.com/edde746/plezy/commit/41c8aa0768e9e21a1ad2b37a170daf149bf13ffe) by [@edde746](https://github.com/edde746).
- Keep TV focus on the visible route and avoid no-op nested scrolling that can collapse the library header, adapting [upstream commits e68af60f58ef](https://github.com/edde746/plezy/commit/e68af60f58ef6d14a1d7c55c4d163a7da4c94652) and [63f8cd84c78d](https://github.com/edde746/plezy/commit/63f8cd84c78d684b6ed2d19cf989ec61dade8417) by [@edde746](https://github.com/edde746).
- Explain when a downloaded subtitle fails to appear in the player, independently adapting [Plezy PR #2874](https://github.com/edde746/plezy/pull/2874), contributed upstream by [@jucor](https://github.com/jucor).
- Wait for a queued active-profile rebind cycle to settle before returning to its caller.
- Add the repository root to Python guard-test imports so nested CI checks resolve project modules.
- Find the Linux `gio-launch-desktop` helper in `/usr/lib` when packaging the app bundle.
- Retry transient FFmpeg source download failures without weakening signature verification.
- Declare VDPAU and Vulkan loader packages required by Linux bundles.
- Include the pinned Vulkan-backed WebGPU provider in Linux app builds by default for Neural motion processing.
- Prefer the RX 7900 XT for Linux PME inference and Vulkan filter compute while keeping display rendering independent.
- Show Neural model-pack download progress in playback diagnostics while the current smoothing fallback remains active.
- Select the RX 7900 XT for Linux MIGraphX inference by HIP adapter identity, while honoring explicit ROCm device visibility.
- Select the RX 7900 XT for Windows DirectML inference when available, leaving the independently selected output adapter free for presentation.
- Promote the RX 7900 XT-bound Windows DirectML route ahead of generic GPU providers and prevent silent compute fallback to another adapter.
- Keep Neural interpolation SDR-only while resolving desktop HDR/Dolby Vision requests to active MPV smoothing with an explicit reason.
- Retain source Dolby Vision capability in live playback reports when the active player omits its profile.
- Report the PME inference adapter separately from its Vulkan preprocessing and warping GPU.
- Carry selected-stream scan type into live motion capability reports, disable smoothing for interlaced sources, and format its stats parser with Flutter 3.47.1.
- Confirm desktop neural interpolation against 24 consecutive decoded PTS intervals and report measured cadence in playback diagnostics.
- Prefer the named RX 7900 XT Vulkan adapter for PME compute when present, independently of MPV's output adapter.
- Resolve scan type from MPV's active FFmpeg video track after in-session track changes, and report unknown when the demuxer index space cannot be matched safely.
- Keep motion processing disabled until the next media open after an interlaced or unclassifiable track switch.
- Allow model packs to be omitted from optimized bundles and downloaded after Neural is selected, while preserving bundled fallbacks by default.
- Include verified Google Tensor G5/G6 AOT motion models in the default Android LiteRT pack and preserve them across ordinary exports.
- Remove stale CocoaPods aggregate framework links from the iOS simulator test project.
- Enable the pinned Google ML Kit helper for Apple Silicon iOS simulator builds.
- Patch the pinned tvOS Flutter engine headers for Xcode 27 availability checks.
- Patch the pinned tvOS AMSMB2 manifest safely when SwiftPM marks its checkout read-only.
- Preserve punctuation when converting podcast descriptions with inline HTML to plain text.
- Use the explicit English fallback for new podcast and version-selection labels until localized copy is reviewed.
- Clear current Dart analysis diagnostics in library playback, Jellyfin shuffle, and shader list construction.
- Accept the pinned Windows MPV archive from the PlezyNG mpv-build fork while keeping its repository and checksum locked.
- Keep the Linux MIGraphX runtime mapped through PME teardown to avoid unloading provider state early.

- Fix the pinned Opus CMake package config for Windows builds with a relative install prefix.

- Fall back to packaged LiteRT providers when Qualcomm HTP context preparation fails.
- Normalize modifier scan codes on remote Android keys when they obscure the actual key, adapting [Plezy issue #2883](https://github.com/edde746/plezy/issues/2883) reported by [@josephelunt](https://github.com/josephelunt) and [upstream commit ff2a02b7936e](https://github.com/edde746/plezy/commit/ff2a02b7936ecc68f9d4444b3e83459825af0a8d) by [@edde746](https://github.com/edde746).
- Mark rejected Plex account tokens as needing sign-in again and retry profile binding after the next sign-in; adapt [Plezy issue #2904](https://github.com/edde746/plezy/issues/2904), reported by [@Technifocal](https://github.com/Technifocal), with the fix from [upstream commit 0a9ad36e27bf](https://github.com/edde746/plezy/commit/0a9ad36e27bfff7e45d4eb9dd363a4ad7d47b47a) by [@edde746](https://github.com/edde746).
- Keep the explicitly selected Jellyfin subtitle when same-language files tie on metadata, independently adapting [Plezy PR #2880](https://github.com/edde746/plezy/pull/2880), contributed upstream by [@jucor](https://github.com/jucor).
- Match the active display's refresh rate during fullscreen playback on macOS without changing its resolution or scaling, adapting [upstream commit 9829d247f5fc](https://github.com/edde746/plezy/commit/9829d247f5fc142aeefe7bce09bf712d24e48e1a) by [@edde746](https://github.com/edde746).
- Ask which library or server copy to play when Continue Watching merges several copies of a title, adapting [upstream commit caf76b9589ba](https://github.com/edde746/plezy/commit/caf76b9589ba67e26e6f1820603c20ef8a5a9cb1) by [@edde746](https://github.com/edde746).
- Shuffle full Plex video-library sections through server queues and route MediaBrowser libraries through the existing complete paged queue, adapting [upstream commit b5bae49493fe](https://github.com/edde746/plezy/commit/b5bae49493fe4a28bd19f209a7331e134f928f87) by [@edde746](https://github.com/edde746).
- Log specific Watch Together relay connection failures while keeping existing user-facing error notices, adapting [upstream commit d8e991d30d66](https://github.com/edde746/plezy/commit/d8e991d30d66ca0e1c7b4f098bf4915c3e23d1f8) by [@edde746](https://github.com/edde746).
- Add a Podcasts hub with Apple Podcasts discovery, optional Podcast Index search/trending, private RSS setup, OPML portability, episode filters and existing-player/offline integration.
- Support Audiobookshelf podcast shows and episodes with episode-scoped resume/progress, and add RSS dates, video enclosures, explicit/season metadata and Podcasting 2.0/Podlove chapters.
- Refresh pinned MPV and FFmpeg artifacts to the verified private native build, with the inherited Plezy MPV pin updates identified in [October 2026 Plezy source credits](UPSTREAM_ATTRIBUTION.md#october-2026-plezy-source-credits).
- Refresh all Apple, Android, Linux, and Windows MPV pins to the verified current artifact manifest; see the upstream pin source records in [October 2026 Plezy source credits](UPSTREAM_ATTRIBUTION.md#october-2026-plezy-source-credits).
- Preserve macOS title-bar controls after fullscreen exit, adapt PiP seeks and host-clock playback on Apple devices, keep Android MPV playback on its pinned helper path, expose player volume feedback and revealable screen-lock controls, and retain the profile, library, Explore startup and genre navigation behavior. These upstream changes and their authors are recorded in [October 2026 Plezy source credits](UPSTREAM_ATTRIBUTION.md#october-2026-plezy-source-credits).
- Make Watch Together participant counts actionable and preserve dense-grid poster sizing; the upstream issue reporters and implementation authors are credited in [October 2026 Plezy source credits](UPSTREAM_ATTRIBUTION.md#october-2026-plezy-source-credits).
- Add the upstream Genres tab, deferred Jellyfin recently-added paging, intro/credits chapter classifier, Android loudness handling, and pre-release package-update guard, with source commit and author details in [October 2026 Plezy source credits](UPSTREAM_ATTRIBUTION.md#october-2026-plezy-source-credits).
- Keep automatic package updates off pre-release versions, adapting [upstream commit 1dd75b3e5e95](https://github.com/edde746/plezy/commit/1dd75b3e5e95913cdaa5b8c22911490e72dfb7c5) by [@edde746](https://github.com/edde746); see [source details](UPSTREAM_ATTRIBUTION.md#october-2026-plezy-source-credits).

- Fix iOS Sherpa ONNX CocoaPods staging, isolate Apple Pub caches, and remove the unsupported warning flag from pinned tvOS AMSMB2.

- Refresh the iOS CocoaPods checksum for `plezy_torrent` so deployment installs match the current podspec.
- Refresh the macOS CocoaPods checksum for `plezy_torrent` so deployment installs match the current platform podspec.
- Refresh the tvOS CocoaPods checksum for `plezy_torrent_tvos` so deployment installs match the current platform podspec.

- Install the GStreamer runtime plugins required to build Linux release bundles with Steam decoder support.
- Provision native Temurin JDK 21 on private Windows CI and release runners so CMake can
  resolve JNI.
- Prefetch and checksum-verify the pinned WinSparkle source through Schannel curl before Windows CMake configuration.
- Prefetch checksum-locked Boost and libtorrent sources through verified Schannel curl before Windows CMake configuration.
- Restore Android CI coverage for MPV Dolby Vision preference routing and fallback playback stats after Activity detachment.
- Route the checksum-pinned simdutf CMake archive through verified Schannel curl on Windows private JIT runners while retaining FetchContent hash verification.
- Ensure the vendored iOS, tvOS, and macOS torrent XCFrameworks have concrete CocoaPods targets, and inspect the generated iOS Pods project in CI diagnostics.
- Fetch checksum-locked Windows native archives through verified Schannel curl on private JIT builds.
- Materialize tvOS CocoaPods plugin symlinks from Flutter's resolved metadata so private runners use stable lockfile paths.
- Create the Windows Vulkan runtime output directory before downloading the checksum-pinned runtime through verified Schannel curl.
- Stabilize Android and Windows validation on private CI runners, retry the pinned FFmpeg header download, and bypass the proxy for loopback tests.
- Fix Android Kotlin compilation by correcting a duplicate visibility modifier and implementing the shared video-surface method.
- Restore Apple CI by quoting simulator-only Xcode project settings and keeping the macOS test plugin current with its shared protocol.
- Fix Android debug compilation under AGP 9 by aligning Android plugin Java and Kotlin targets at JVM 17 for the live preset-switch path.
- Replace MPV GLSL enhancement chains in one update, keep ambient lighting last, and share path-list escaping with subtitle loading.
- Stage LiteRT runtime libraries under their Android ABI paths and verify required native libraries and SDK headers before packaging.
- Preserve fractional display cadence in motion clarity, accept 48×1000/1001 Hz, and report MPV's active PME phase budget alongside its display-sync timing source.
- Align desktop PME source eligibility with the filter's supported 720p and 1080p inputs; validate Tensor AOT output interfaces after compilation.
- Default Tensor AOT export to the verified 720p shape while retaining 720p and 1080p GPU exports, allow explicit Tensor shape selection, and prune stale models after successful export.
- Allow serialized live Performance/Balanced/Quality preset switching in already-active desktop and Android Neural sessions, with prior-preset restoration on setup failure and MPV fallback where available.
- Bound Android Gradle and Kotlin daemon memory so private CI runners can complete Android tests and release builds.
- Fix Android private-JIT builds for the sharing plugin and pinned LiteRT OpenVINO runtime downloads.
- Keep Apple native tests on the simulator's native architecture and preserve the 30 GiB Mac JIT disk floor during Flutter setup.
- Fix the Linux native runner build with Flutter's mutable `FlValue` accessors.
- Quote the Windows Flutter cache key so GitHub can parse and dispatch CI workflows.
- Prepare the checksum-verified Flutter SDK in each Mac JIT job's temporary APFS workspace with resumable parallel downloads.
- Retry transient Flutter SDK setup failures on Windows x64 JIT runners.
- Stabilize player startup assertions, install FFmpeg for unit tests, and retry transient Android Gradle fetch failures.
- Fix Apple native configuration to use Boost headers from CMake's extracted source root.
- Install GStreamer development packages for Linux native CI and set Git identity in codegen test clones.
- Set the Linux bundle install prefix before configuring plugins so libtorrent's generated pkg-config install stays inside the bundle.
- Fix Tizen subtitle PCM capture compilation by importing the base64 decoder.
- Fix household issue-report build errors and use the shared app icon in the playback failure shortcut.
- Align shared Apple Steam test wiring and native localization generation, normalize untranslated catalogs without claiming language review, and document receiver test evidence and outstanding implementation gates.
- Repair combined application compilation across visualizer and subtitle archive extraction, IPTV, catalog search, motion and player settings. Preserve bounded archive writes, stale-operation guards and subtitle timing, use shared icon styling, and explicitly track untranslated messages as English fallbacks.
- Add an optional Brandfetch hotlink fallback for official connector logos, with curated provider domains and approval gates for AllDebrid and TorBox.
- Add attributed Amazon and Xbox marks to their matching external destinations.
- Show the Discord brand mark on its rich-presence integration switch.
- Add attribution-backed marks to additional service and file-source connection flows.
- Apply the CI native formatting toolchain to C/C++/Objective-C and Kotlin sources; no behavior change.
- Resolve newly added Apple plugins into the iOS, macOS and tvOS CocoaPods locks so deployment-mode installs succeed in release builds.
- Omit Watchmode availability rows whose links are all unsafe or invalid, so the Links screen never shows a provider it cannot open.
- Add a player-neutral bounded PCM capture contract and capability-gated Linux, Windows, Apple, and Android MPV live-caption bridges alongside Android ExoPlayer; patched MPV runtimes and target-device qualification remain required, and accelerator placement remains explicitly unverified per operation.
- Add opt-in experimental motion processing across MPV, Apple VideoToolbox, Android LiteRT/QNN, and desktop PME, with capability reporting and platform qualification limits documented separately.
- Make Android LiteRT calibration reproducible with atomic, hash-checked samples, explicit calibration/holdout grids, and refreshed W8A8 provenance plus CPU holdout evidence.
- Retarget the active current-display motion-compensation filter when mpv reports a display-rate change.
- Place desktop PME phases on matched MPV display-sync slots, include A/V-corrected slot counts, and expose the timing source in playback diagnostics.
- Serialize motion-processing configuration and health-monitor fallback changes so stale MPV updates cannot overwrite newer settings.
- Serialize per-player motion-provider transitions, power and thermal fallbacks, and teardown so stale async work cannot override newer requests.
- Fix the pinned Windows ML 2.4.89 package SHA-256 so Windows runtime downloads pass integrity verification.
- Keep CPU-only motion providers out of real-time Neural readiness until playback timing is qualified.
- Add an optional pinned OpenVINO Plugin EP runtime for Linux Intel GPUs/NPUs, and allow Qualcomm HTP context preparation to select SoC/model subsets, record QAIRT/calibration provenance, and package only checksum-verified contexts built with the matching QAIRT SDK; partial target sets remain an explicit opt-in.
- Add experimental native MilkRust visualization hosts across Linux, Windows, Apple and Android, with same-player PCM routing, profile-scoped engine selection, and optional SHA-256-checked desktop runtime/source packaging with notices; compiled engines are not in current releases and platform behavior remains unqualified.

- Add profile-scoped Real-Debrid, AllDebrid, Premiumize and TorBox connections, Stremio add-on imports, cloud/server canonical libraries, renewable shared playback, scheduled preparation, and optional native libtorrent streaming; live-provider and packaged-device qualification remains open.

- Add a Watchmode title-availability adapter behind server-side credentials and an explicit commercial-approval gate, plus an iOS-only Apple MusicKit catalog/playback pilot behind a build flag; provider, account and device qualification remains open.

- Clear Watchmode availability rows and loading state when the title Links screen changes profiles.

- Bound Steam startup and first-frame waits; retry unsupported HEVC with H.264, normalize Android/Linux codec framing, and wait for decoder shutdown before reconnecting. Serialize native source preparation and include transitive crypto archives in Apple builds.

- Add an experimental Windows Steam receiver with Credential Manager pairing, cancellable DNS, Media Foundation video, bounded XAudio2 surround audio, retained workspace textures and shared input controls. Windows SDK and device qualification remain required; missing Media Feature Pack support keeps library browsing available.

- Clarify the experimental Steam receiver coverage in Games help and give touch controls descriptive screen-reader labels; preserve existing theme, icon and controller geometry conventions.

- Add themed multi-touch controls to Apple/Linux Steam surfaces, including dual sticks, independent buttons and triggers, compact landscape layout and player-one assistance that preserves physical controller seats.

- Add opt-in Apple Metal Pyrowave source integration with direct GPU conversion, bounded 4:2:0/4:4:4 SDR textures, observed-chroma diagnostics and conventional-codec fallback; retain explicit HDR rejection pending a qualified HDR surface.
- Route normal Linux and Apple Steam launches into the retained workspace receiver as well as supporting the window action.

- Add Apple Steam receiver source and Xcode integration using VideoToolbox pixel-buffer textures, Keychain pairing, bounded multichannel Core Audio and acknowledged teardown. SDK builds and device playback remain qualification gates.
- Route desktop/Apple Steam pointer, scroll and full keyboard input through workspace ownership; release held controls on focus changes and provide Shift+Escape to return to workspace menus.

- Add capability-negotiated Steam Input and game-properties actions on paired computers, plus confirmed Cloud files and Families destinations in the existing adaptive Steam menu.

- Add an embedded Linux Steam receiver with OS-keyring pairing, dedicated H.264/HEVC and PCM decoding, retained Flutter textures, controller seats, connection details and acknowledged reconnect; bundle its fixed GStreamer plugins with Linux releases.

- Export Whisper token timestamps as cue-linked word/token timing records in reviewed subtitle JSON; unsupported accelerators clearly return cue timing without word records.

- Sync and repair subtitle timing across languages by locally translating target cue text for matching while preserving the target wording and applying only the matched timings.

- Keep a bounded, device-local revision history of reviewed subtitles per profile and server library item. Restore, export, or delete prior results; word/token timing records are retained where available.

- Add a desktop/TV connector hub for servers, file sources and categorized provider hand-offs, using provider marks while preserving the existing setup flows.

- Import bounded gzip-compressed TAR subtitle archives (`.tar.gz` and `.tgz`) through the picker, desktop drop, and Android share flows.

- Browse captured Android ExoPlayer transcripts with search, cue-level seeking, and an optional hide-future-dialogue filter.

- Save reviewed subtitle results as standalone SRT or versioned cue JSON files without attaching them to playback or modifying the source.

- Show SDH/closed-caption role markers in playback track labels and identify AI-generated, translated, and synchronized local tracks.

- Explain when burned-in captions remain part of the video image and when the active player cannot receive generated SRT subtitles.

- Automatic preferred subtitle downloads now check the first three ordered languages concurrently and use the highest-priority language with an eligible provider result.

- Show language/script, format, provider, and forced/SDH metadata in server and standalone subtitle search results.

- Remember rejected server and standalone subtitle revisions for 180 days; hide or restore them in search and skip rejected server results during automatic preferred-language downloads.

- Add opt-in subtitle-on-mute for library playback, retrying after the native track catalog arrives and restoring a temporary Off override on unmute unless the viewer changes tracks or the item changes.
- Extend opt-in subtitle-on-mute to standalone source video playback with guarded restoration of the prior track on unmute.
- Add a configurable shortcut to reset subtitle timing to zero through the selected persistence scope and show the applied value.

- Carry selected SDH/closed-caption subtitle intent across library episode changes and saved show preferences, infer the role from older title-only preferences, and preserve the existing server fallback when the matching caption class is unavailable.

- Read BOM-marked UTF-16LE/BE subtitle text for cue inspection and corrected export while preserving source encoding and line endings.

- Add current subtitle cue copy, previous/next cue navigation, and replay with an adjustable preroll for persistent standalone MPV text subtitles.

- Fix clean tvOS CocoaPods setup, Android 17 preview SDK provisioning, and short-path Apple native-asset builds on private JIT runners.
- Fix the macOS native reliability target to import the `PlezyNG` app module.
- Require Android host native-test tools to be provisioned on the private runner before CI starts.

- Add an MPV subtitle-drift preview that applies calibration temporarily and restores prior timing on cancel; saving commits the read-back values.
- Add one-step undo for the most recent applied MPV subtitle drift calibration or reset, including its prior scoped rate and delay.
- Retain downloaded OpenSubtitles text subtitles for standalone MPV VOD, bound to profile, source item, edition and file fingerprint; verify content hashes when restoring and enforce per-file asset limits. Preserve session-only cleanup for transient and live playback.
- Roll back native sync timing when saving an offset fails, keeping player state, confirmation state and persisted settings consistent.
- Export affine-corrected SRT/WebVTT and simple ASS/SSA copies for standalone MPV VOD subtitles; preserve source metadata and cue payload, confirm before removing cues wholly before playback starts, and refuse ASS/SSA karaoke/animation or Effect timing the exporter cannot safely preserve.
- Align a selected SRT/WebVTT cue to the current standalone MPV playback position and persist the one-anchor correction for the active subtitle and audio stream.
- Preview actual cue times and text before applying direct OpenSubtitles SRT, WebVTT, ASS, and SSA downloads on standalone file playback.
- Add subtitle sync controls to standalone MPV VOD OpenSubtitles assets. Persist delay and drift rate by the current audio descriptor, reapply only matching audio calibration after a track switch, and restore corrections only when edition, source file, and subtitle digest still match.
- Search OpenSubtitles by moviehash when a local or cached file is available and its byte size matches the source record; rank reported hash matches ahead of title-only results.
- Add bounded two-anchor subtitle drift calibration for MPV text tracks. Capture matching playback positions, fit one timestamp multiplier plus delay, persist both in the existing scope, and exclude unsupported players and known bitmap subtitle codecs.
- Add exact millisecond audio/subtitle sync entry and backend-aware local subtitle import: MPV keeps its existing formats, Android ExoPlayer accepts SRT/ASS/SSA/VTT on VOD, and Tizen/webOS add SRT/VTT overlays.
- Add a separately persisted sync offset for MPV's secondary subtitle track, using the existing scoped timing controls.
- Import backend-supported subtitle files from bounded ZIP or plain TAR archives; validate safe entry paths, reject links and unsupported TAR extensions, and materialize only the selected subtitle or paired IDX/SUB files into a temporary app cache.
- Add previous/next subtitle cue alignment on MPV, persisting the player-reported offset through the existing scoped controls.
- Expand in-player subtitle readability controls with text color, weight, outline, and background adjustments on MPV and ExoPlayer; hide the style action on unsupported backends. Add a one-tap reset to stored style defaults.
- Add normalized provider, evidence, and licensed-offer contracts with bounded, no-cache availability lookup; keep offers non-actionable until approval and exclude generic OPDS purchase links from local-file access.
- Make a single tap or click toggle playback by default across platforms, with a preference to show the playback controls instead.
- Add signed visualizer catalog support with release-pinned Ed25519 keys, quorum verification, explicit refresh, revocation and rollback protection, and durable install receipts. Remote updates remain disabled until release keys are configured.

- Verify the pinned Windows installer compiler by running its version probe, supporting Inno Setup's zeroed executable version metadata without weakening signature or payload checks.

- Verify publication tools supplied by the private runner bootstrap without requiring administrator access in restricted metadata jobs.

- Publish checksum-verified Snap packages with the same pinned container toolchain used for packaging, preserving private proxy routing and keeping store credentials out of command arguments.

- Prepare release-channel jobs for fresh private runners: explicit GitHub repository context before checkout, native Ruby extension prerequisites, and proxy routing for both BuildKit and container build downloads.

- Provision checksum- and publisher-verified NuGet and Inno Setup before Windows builds, and route ARM64 jobs through the existing PC runner pool.

- Initialize webOS engine dependencies from Flutter's pinned checkout template, and build Snap packages in a digest-pinned Ubuntu 24.04 container on each native private runner architecture.

- Preserve localized error messages from Companion Remote pairing fallbacks.

- Hide URL credentials, query strings, and fragments in HTTP consent prompts.

- Provision Android toolchains from every module's Gradle pins and configure both Java and Gradle downloads for the private runner proxy before SDK setup.
- Improve TV detail announcements with spaced episode labels and keep the download-location settings row compact.

- Retain checksum-verified webOS candidates and their exact source/run receipts in private storage after ephemeral runners exit, so device qualification can use the built package.

- Keep encrypted cloud sync confined to generated state files in dedicated provider locations; reject unsafe WebDAV roots and encoded traversal before any request.
- Add profile-scoped stereo, quad and 5.1 Steam audio requests with bounded Opus multistream decoding, explicit speaker mapping and a stereo compatibility retry for unsupported layouts or outputs.

- Preserve TV navigation-remote assistance for player one without consuming a Steam gamepad seat; release both input paths when a composite device disconnects.

- Add opt-in Companion Remote controls for active PlezyNG game streams: inspect titles, choose audio, mute, fullscreen and confirm disconnect, using temporary session handles that expire on reconnection or replacement.
- Prevent a timed-out Steam host inventory check from launching later, using monotonic deadlines and explicit operation retirement.

- Add live Steam connection details from native receiver counters and host adaptation messages, including actual codec, frame rate, received video payload, queue depth and input reliability; opening details releases game input and keeps measurements local.

- Add one-to-four independent Android Steam controller seats, with a profile setting, stable HID identities, shared native/Flutter device mapping and per-device disconnect cleanup; preserve the single-controller default.

- Add on-demand Steam achievements, news and optional friends-playing context to game details, with identity-bound server requests, spoiler protection and confirmed Steam destinations.
- Add separately permissioned Companion Remote requests to launch installed Steam games, request installation, and open Steam/downloads on the authenticated computer; reject replayed or arbitrary commands and preserve Steam's authority over launch/install results.
- Unify Steam games across computers and library drives with one poster grid, shared favorites, computer filters, timestamped installation snapshots and optional encrypted Companion Remote inventory sharing.
- Refresh linked Steam catalogs with encrypted, revocable, identity-scoped credentials while retaining compatibility with older relays and saved game libraries.
- Add profile-scoped Android Steam quality and codec preferences, first-frame connection state, accessible reconnect controls and teardown acknowledgement before retrying a stream. Other embedded receiver platforms remain in development.

- Apply the coral ribbon identity across native launchers, store artwork and in-app branding, with light/dark marks, matching wordmarks and simplified small-size icons.

- Add metadata-backed mood and familiarity filters, explicit local genre taste controls with hide/restore/reset, private co-present shortlist voting, optional bounded AI reranking, Open Library catalog-only candidates to Find your next.
- Add capped, disposable OPDS sample previews, exact-ID adaptation matching, side-by-side Saved-pick comparison, and opt-in encrypted Saved-pick sync with exact-identity re-resolution.
- Add a searchable, region-aware directory of official video, rental, book, audiobook, comics, music and game storefronts to Services and title details; add Google Books catalog search with country-specific sale metadata and official purchase handoff.
- Add a previewed Trakt movie-history CSV export for manual Letterboxd import, preserving rewatches and splitting oversized exports into safe files.
- Surface free/ad-supported video services first and add the Samsung TV Plus official handoff; keep title-level availability disabled until a supplier is approved.
- Fix NFS source setup so mount, identity, and RPC-with-TLS controls appear without showing username or password fields.
- Add OpenSubsonic music-server browsing and playback, plus RSS/Atom podcast subscriptions with encrypted feed URLs and OPML import/export in the existing Files and books experience.
- Normalize punctuation around inline markup in podcast episode descriptions.
- Keep file-source activation profile-scoped through download and shelf reconciliation, and stop cloud settings backup or restore when the initiating profile session changes.
- Require every release-critical CI job, including each native platform matrix row, to pass for the exact release commit; keep implementation and qualification claims in a source-linked capability ledger.
- Add household readiness checks and a QR support flow that drafts a privacy-safe GitHub issue, with optional redacted log upload.
- Add profile-local Find your next review history with localized timestamps and safe detail revalidation.
- Add exact genre filtering across server, catalog, and publication picks within the existing filter sheet.
- Filter Find your next by its displayed source within the existing filter sheet.
- Search Saved picks by title, source, type, or subtitle; Shuffle uses the matching shortlist.
- Add a Home shortcut that opens Saved picks without loading the discovery deck.
- Let people shuffle a saved pick back onto the deck for a deliberate action, without auto-starting playback.
- Clear all active Find your next filters directly from a no-match result.
- Link the QR GitHub issue draft directly from Household setup for faster problem reporting.
- Fix compile errors in discovery, source details and issue reporting by using existing translations and framework symbols; localize the Steam source badge.
- Offer the same QR report flow from the startup failure screen, alongside copy and log upload.
- Include the startup phase and exception type in its reviewed GitHub issue draft while excluding the raw message and stack trace from the QR payload.
- Search the full Find your next source and genre option lists from the existing filter sheet when the quick chips are insufficient.
- Retry an individual Find your next history pick into the deck without changing its Saved picks membership or launching playback.
- Keep Files search accessible during server outages and index identified video titles as well as original filenames, with a bounded migration of existing search data.
- Rank library copies by verified offline access, reachability, complete parts, device codec acceptance and local/remote/cellular quality limits before resolution, updating the existing copy list when connectivity changes.
- Preserve the last reliable Files playback position across native stream failures and expose Retry in the existing player without advancing editions or marking failed playback finished.
- Verify downloaded representations on disk before showing offline availability, require all audiobook/video parts, and reject server versions with a known missing part.
- Include indexed Files and books in main Search with shared relevance, media-kind filters, TV focus, partial-failure results and profile-switch invalidation.
- Accept branded `plezyng://` links across Android, Apple, Linux and Windows while preserving both existing aliases; correct PlezyNG Flatpak launch instructions.
- Bind release builds and configured publication workflows to the exact main commit, and resolve pinned Apple packages before native CI tests.
- Attach the validated ARM Tizen tester handoff to versioned releases and fail closed if its package, checksum, provenance or toolchain files are missing.
- Retain previous server results when a new search is cancelled, while preserving indexed Files and Seerr results.
- Route Windows x64 native CI through the private Packer JIT workflow allowlist.
- Lock iOS, macOS and tvOS CocoaPods dependencies for CI, and retain root dependency overrides when resolving tvOS packages.
- Fix clean tvOS CocoaPods setup, Android 17 preview SDK provisioning, and short-path Apple native-asset builds on private JIT runners.
- Fix the macOS native reliability target to import the `PlezyNG` app module.
- Require Android host native-test tools to be provisioned on the private runner before CI starts.
- Include the Steam audio labels in the explicit English fallback manifest used by strict localization checks.
- Set ThreadSanitizer ASLR entropy through the disposable runner's authorized sysctl.
- Prepare an ephemeral default keychain for the optional Xcode cloud-signing path for iOS App Store builds.

### Localization

- Keep the new Steam audio setting labels available through an explicit English fallback until reviewed translations are available.

### Release automation

- Validate all platform assets before publishing and dispatch configured release channels from one private-JIT orchestrator.
- Retry transient Flathub disconnects while preparing the Linux release runtime and SDK.

### Platform integration

- Keep argument-aware deep-link startup compatible with the webOS entrypoint and format Windows link forwarding for the native toolchain.

### VLC feature parity

- Expand the VLC feature comparison with safe local playlist references, more conversion formats, MPV audio effects, device-local playback bookmarks and temporary A/B loops in existing playback controls.
- Add bounded desktop folder queues and named device-local bookmarks for seekable Open media audio while preserving existing bookmark data.
- Add direct source-queue browsing, upcoming-file shuffle, repeat modes, and item selection in the existing adaptive player sheet; keep audiobook/server order and current-item progress intact.
- Save eligible same-folder desktop file queues as reopenable M3U playlists, and select alternate video tracks through existing MPV playback controls.
- Show direct-input MPV file details in the shared File Info sheet, and expose edition/disc-title switching only when multiple choices are available.
- Preview discovered desktop camera and display inputs in the existing MPV player from Media tools → Capture; keep preview session-only and video-only.
- Use optional MPV audio-analysis metadata in the existing visualizer when Plex loudness data is unavailable, and show conversion profiles only when the installed FFmpeg build supports them.
- Fix the MPV edition selector so it refreshes when a new file loads, without passing an asynchronous value through Flutter's state update callback.
- Keep temporary HLS sharing within its startup window for long-GOP sources by forcing keyframes at the segment cadence; verify that playlist and media segments remain token-scoped and the listener closes cleanly.
- Translate the added video-track, playlist, edition, and capture-preview cues across supported locales, and use the converter's concise help on the existing Open media tile.

## [3.0.7] - 2026-11-09

- Fix remote and system Back in Audio Output and other playback options: return to the parent menu, then close options, hide paused controls, and leave the player on subsequent presses.
- Claim the webOS Back key while inside the app and allow the TV's native exit handling only at the home landing page. Preserve tvOS root Menu behavior and Android duplicate-Back protection.
- Keep pointer-opened submenus in the Back focus chain and let explicit Back dismiss paused controls without waiting for auto-hide holds or the fade animation.
- Include all current-main changes, canonical Pleazyng repository/update links, and every supported release platform.
- Synchronize webOS package metadata with Flutter version 3.0.7+166 and catch mismatches before CI and tagging.

## [3.0.5] - 2026-11-08

- Extend audio diagnostics to Samsung Tizen, preserve native channel/rate/bitrate values, refresh remaining hero/spotlight/queue artwork after server changes, and cancel unfinished native-TV media redirects.

- Keep live-program and audio-format header subscriptions independently keyed, and skip artwork URL resolution for missing pictures.

- Identify original-file audio when LG reports an unknown codec without mislabeling converted streams, retain metadata provenance, and stop unsupported desktop media-control calls on native TVs.

- Retain bounded, redacted native TV diagnostics in app-private storage and check webOS native sources with the same strict Clang frontend used by release builds.

- Recover home-screen cards and hero artwork after server reconnects, endpoint and profile changes; use available fallback images for missing episode screenshots and wide previews.
- Show the active audio codec and channel layout in playback controls, and forward native webOS audio/video metadata to the performance overlay and sanitized native logs.
- Render standalone local and authenticated HTTP PGS subtitle images over native webOS video with authored timing, positioning and transparency.
- Keep client-only subtitle selections independent from Plex subtitle burn-in and bound redirected subtitle downloads.
- Retain all current-main branding, native components and runtime experiments across the complete platform matrix.

## [3.0.4] - 2026-11-07

- Fix LG native video/UI-audio player-slot collisions and native failures that stranded playback initialization and retries.
- Preserve authenticated HLS/DASH playback hints and sanitized native error diagnostics on webOS.
- Include current-main Android navigation, database-startup, shrinking and native playback fixes qualified by the headless acceptance suites.
- Recover Apple cancellation process tracking and retain cancelled build evidence without disturbing other jobs.
- Ship Android, Fire TV, Linux x64/arm64, Windows x64/arm64, universal macOS, iOS, tvOS, Tizen and webOS, with implemented runtime experiments included.

## [3.0.1] - 2026-11-06

- Adopt the Pleazyng name, artwork and package identities. Ship ordered native PCM capture for the new visualization and playback transcription features, and repair integrated Games, RomM, karaoke and offline conversion paths.

- Include Android, Linux x64/ARM64, Windows x64/ARM64, universal macOS, iOS, tvOS, Tizen and webOS in the complete release; verify package provenance and checksums before publication.
- Fix the black screen after Plex sign-in when a profile attaches before its file-source database opens.
- Bundle implemented experimental Dolby Vision/FEL paths in normal compatible packages with a persisted, default-off Playback settings switch. Include the Apple runtime and Linux offline HDR10/SDR exporter; physical output qualification remains device-specific.
- Integrate retained desktop multiview surfaces, MilkRust visualizer runtimes, karaoke preparation and capture, Steam/RomM workflows, podcast synchronization, native themes, and recording recovery improvements.
- Ship ABI-matched Android FFmpeg headers and a Linux shared client SDK that resolves without the native producer's private build dependencies.
- Automate Apple job sequencing and cleanup, reuse checksum-verified native components, and build the complete application matrix once after exact-source CI.
- Announce stable releases to Discord automatically with resumable per-message delivery receipts.

## [3.0.0] - 2026-10-27

This release gathers PlezyNG’s feature work since the fork, platform expansion, and security updates. Experimental playback and platform paths remain identified as experimental below.

### Added

#### Release automation

- Add one-command native dependency refresh and all-platform release orchestration with private JIT and standard-runner profiles.
- Reuse complete, checksum-verified native platform groups after another platform fails, while requiring the full artifact set before updating app dependencies.
- Bind release builds and configured publication workflows to the exact main commit, and resolve pinned Apple packages before native CI tests.
- Validate all platform assets before publishing and dispatch configured release channels through the private-JIT orchestrator.
- Use standard public runners for compatible 3.0.0 Linux, Android, Windows, and Tizen jobs; keep Apple and storage-heavy WebOS on private JIT, and add a GitHub-only publication mode.
- Include ARM webOS and Tizen tester builds in versioned releases, with pinned SDK and host-tool setup for Android, webOS and Tizen.
- Provision pinned Android SDK packages and install hash-verified Python/Ninja plus host prerequisites for Android and webOS private JIT builds; bootstrap the pinned Tizen toolchain on hosted Ubuntu for trusted-main hybrid releases.

#### Localization

- Complete translated labels for deep links and playback screen-lock controls across supported locales.

#### Universal media tools

- Add one Open media workspace for direct streams, playlists, local files and desktop discs, plus desktop conversion, live-stream recording, Wi-Fi transfer, and MPV picture tools. Preserve live `#EXTINF` entries with playlist metadata, and keep favorites and nested launchers in the existing focus-aware Files and books rows.
- Add integrated VLC-inspired media capture, private-LAN HLS sharing, consent-based search extensions and the `plezyctl` helper, with accessible cues, deep links, platform registrations and setup documentation.

#### Playback and downloads

- Add a PlezyNG mpv playback backend, direct Plex server sign-in without plex.tv, and external-player return with playback progress sync.
- Add a pre-play audio/subtitle picker; per-show audio and subtitle preferences; device-language subtitle selection and server subtitle downloads; local subtitle loading in mpv; subtitle size, position, live preview and RGB styling; subtitle-delay shortcuts; and player buffer controls.
- Add touch swipe-to-seek, frame-by-frame stepping while paused, reliable video-playlist repeat, and background video audio on handheld Android and iOS.
- Add video shuffle across Plex, Jellyfin and Emby, a preferred-server setting, remote-streaming quality limits, and separate Continue Watching and Next Up rows.
- Add Plex server-side converted downloads, Jellyfin/Emby converted-download quality, and per-rule quality presets.
- Add per-server Continue Watching downloads, Sync now, random episode selection with custom counts, download storage and per-item sizes, and explicit removal of failed or paused downloads.
- Add selectable local movie prerolls, Plex server prerolls, Jellyfin/Emby cinema intros and theme songs on media detail pages.
- Add program-aware Plex Live TV timeshift, Google Cast playback handoff, and Android playback automation links.
- Add configurable Plex commercial-marker skipping, six animated music visualizers and optional loudness-aware music fades.

#### Libraries and discovery

- Add Plex watchlist filtering and sorting, Seerr requests for titles missing from the server, custom MDBList shelves, director credits with person pages, library item counts, bulk watch-state updates and a version picker that remembers choices across episodes.
- Add plezy://watch links, random movie selection, estimated finish times and profile-scoped new-episode alerts.
- Add local profile PIN gates for Settings, Explore and download deletion, per-profile Explore visibility, and optional hiding of empty libraries.
- Add Find your next, a profile-local cross-media discovery deck for libraries, live TV, file sources and completed downloads, with filters, saved picks, Undo and normal playback routes.
- Add a content screensaver that rotates artwork from selected connected libraries.

#### Sources and cross-device sync

- Add read-only SMB 2/3, FTP/FTPES/FTPS, pinned-host-key SFTP and NFSv3 sources, including optional NFS RPC-with-TLS, custom trust certificates and client identities; add DLNA discovery with manual server entry.
- Add standalone-video matching through Trakt, OpenSubtitles search and downloads, and Kodi/Jellyfin NFO sidecar metadata and posters.
- Add encrypted WebDAV state sync for file-source playback progress and notes, plus HTTPS WebDAV settings backup and restore.
- Add explicit cross-provider item and edition pairing so shared progress, bookmarks and notes can be mapped between sources.

#### Books, comics and accessibility

- Add ebooks, comics and multipart audiobooks with reading preferences, zoom, bookmarks, notes, offline editions and chapter-aware controls; connect local files, OPDS, Audiobookshelf, Google Drive, OneDrive, Dropbox, WebDAV and S3-compatible storage.
- Add Komga comic sources, ComicInfo metadata, streamed comic pages, spreads, continuous scrolling, thumbnails, touch zoom and per-comic display settings.
- Add encrypted cross-device audiobook progress, bookmarks and notes, with public-library discovery.
- Add app-wide accessibility preferences for text size, bold text, contrast, reduced motion and larger controls, along with expanded language, regional-format and metadata-language choices.

#### Games, workspace and Dolby Vision

- Add a Games category with LAN discovery, profile libraries, pairing and Android Moonlight streaming; add experimental Android Steam account catalog and streaming support and experimental Pyrowave support.
- Add a retained Multiview workspace for video, music, sources and publications, with floating/split layouts, shared audio and input ownership, two simultaneous video sessions, and an Android Steam game surface.
- Add profile-aware Dolby Vision routing and server-transcode compatibility checks. Add experimental P7 FEL implementations for Android, Windows and Apple, plus a Linux gpu-next option and offline HDR/SDR tools. Availability is controlled at runtime; qualification describes tested device output.

#### Platforms and release channels

- Add experimental LG webOS TV playback with OLED sign-in, OS-backed credentials and app-private artwork caching, plus ARM package build tooling; keep its IPK out of public artifacts until redistribution and exact-device qualification are approved.
- Add experimental Samsung Tizen TV playback, signed TPK packaging and a disabled Apps2Samsung catalog recipe.
- Add PlezyNG-branded cross-platform release packaging, versioned private-JIT builds, checksums and credential-gated submissions for mobile, desktop and TV stores, plus Linux packages, Windows package-manager submissions and multi-architecture relay images.
- Attach a downloadable ARM Samsung Tizen tester handoff with its checksum, source and toolchain evidence; label it as development-signed and requiring TV re-signing.
- Add a seven-day full-app trial followed by a one-time lifetime unlock, a public privacy notice and PlezyNG branding across app icons, launchers, TV and store artwork.

### Security

- Upgrade Cronet to 500.1.0 for CVE-2026-11215.
- Upgrade Mbed TLS to 3.6.7 for the affected 3.6.x security advisories.
- Encrypt cross-device audiobook progress, bookmarks and notes with AES-256-GCM; cloud providers store only encrypted state generations.
- Upgrade the branding asset generator to Pillow 13.0.0 to include upstream security fixes.
- Clarify that the branding verifier parses only the checked-in Android launcher manifest.
- Clarify that the publication reader's local WebSocket bridge is restricted to loopback and a per-session capability.
- Restrict OAuth authorization redirects to configured provider hosts, preserve relay error status for log downloads, and remove the bundled Trakt client secret.
- Update the relay to Go 1.27.3 for GO-2026-6809 and refresh its immutable container pin.

- Require a random, revocable pairing code for companion remotes and bound unauthenticated WebSocket traffic before fragmented messages can accumulate. Update both devices and pair once.
- Verify playback TLS certificates, provide trust roots for OpenSSL players, prefer HTTPS server discovery, and require explicit consent for HTTP sign-in. Keep authenticated failover on HTTPS except for the exact Direct Plex or Jellyfin endpoint the user approved.
- Move credential keys to OS secure storage and migrate tracker tokens and Seerr cookies without signing users out. Preserve old credentials when the keychain is temporarily unavailable.
- Use 130-bit log retrieval codes; existing shared links keep their original expiry.
- Require a fork-owned updater public key and verify it matches the signing seed. Builds without a configured key retain GitHub release notifications and manual downloads.

### Changed

- Complete locale catalogs, record explicit fallbacks for new Steam account copy, fix release validation, and configure Gradle to use the private JIT runner's HTTPS proxy.
- Keep argument-aware deep-link startup compatible with the webOS entrypoint and format Windows deep-link forwarding for the native toolchain.
- Keep settings import and reset feedback visible when root rebuilds for locale or TV-mode changes.
- Route Windows release packaging through PlezyNG's private Windows runner.
- Use shared focus controls for Home row dialogs, subtitle styling and video equalizer sliders, with TV text input for Home row names.
- Use Plezy's shared Material Symbols icons for file-source, source-detail, player and standalone subtitle-search actions.
- Keep library/publication-reader search, page entry and bookmark notes on shared focus-aware fields and scoped dialog actions.
- Keep comic page images resident during pinch gestures; apply zoom once when the gesture ends.
- Route public-library forms and email dialogs through shared focus-aware fields and dialog actions for keyboard and TV navigation.
- Show source, audiobook sync and lending search errors with the same live, theme-colored feedback.
- Report failed sync rules and unavailable-server retries, and give orphan review one safe initial focus target.
- Align audiobook sync conflicts, playback input dialogs and source menus with shared Mono rows, focus and compact overflow patterns.
- Validate Seerr sign-in fields before asking users to allow an unencrypted HTTP connection.
- Keep Games entry points limited to supported Android handheld and TV builds; style Steam stream controls and dialogs with Mono surfaces, focus states and localized touch accessibility text.
- Refresh the sign-in background with current plezyng.app artwork, including WebP and high-resolution assets for 4K screens, responsive login choices and QR sizing.
- Keep SMB setup copy localized and show the Videos shelf by default only for local and SMB sources.
- Polish catalog, source, TV and cross-media discovery surfaces with Plezy's Mono focus and icon styles, RTL-aware navigation, accessible controls, responsive layouts, and localized error handling.
- Complete localization coverage across settings, playback, downloads and accessibility labels; improve right-to-left focus navigation, numeric input, localized units and native permission prompts, and correct regional wording in source setup and Find your next controls.
- Mirror navigation affordances and tree controls for right-to-left reading order.
- Keep Steam touch-control hit areas at least 48dp, resolve overlapping targets by nearest control, and expose the localized controller label to Android accessibility.
- Route reader, source-setup, audiobook-sync and player text entry and dialog actions through Plezy's shared focus controls for keyboard and TV navigation.
- Route the Google Drive source label through localization.
- Keep both iOS SwiftPM lockfiles pinned to the same Google Cast SDK revision.
- Explain the default behavior on the screensaver library selection page.
- Format the download and screensaver library views with Flutter's configured Dart formatter.
- Check iOS audio-output ordering while allowing the Spatial Audio driver on iOS 26.
- Build Android app and plugin modules with SDK 37 and generate BuildConfig for current Android dependencies.
- Brand default and alternate app icons, splash art, and TV launch graphics with the PlezyNG badge.
- Keep the webOS TV package icon generated from the approved NG-badged logo.
- Refresh package and store descriptions to explain PlezyNG's Plex client features.
- Refresh the release-channel guide with configured publishers and remaining credential requirements.
- Record the current Google Play foreground-service demo links and release-run results in the channel guide.
- Declare Bash explicitly when naming the Snap release artifact.
- Update remaining app and OAuth messages to PlezyNG and make donation copy provider-neutral.
- Keep Android signing material until all signed store builds finish, and clean it up afterward.
- Fix music fade gain handling across track transitions and avoid visualizer profile requests before the active track is ready.

- Require explicit action and private-pool selections for build, scan, package and release dispatches; release builds use an exact version tag and validate the release commit on private JIT runners.
- Prepare Android SDK, pinned CocoaPods and webOS build prerequisites on private runners; preserve the JIT proxy for package tooling and accept Ubuntu’s canonical os-release link in webOS preflight.
### Fixed

- Restore TV remote focus to the Retry action while Plex sign-in is waiting.
- Stop Games host setup when saving fails, and show a retry state when the game library cannot load.
- Respect reduced motion in Supporter sheet scrolling, expose mobile profile PIN entry to screen readers, and retain D-pad focus on the locked-settings action; let PIN controls wrap at large text sizes.
- Restore visible keyboard and remote focus in workspace controls and Games forms; show full pane titles in pointer tooltips and isolate game and host metadata in right-to-left labels.
- Re-check a protected local profile PIN before every explicit download deletion, keep cancelled-download dismissal safe, and use explicit button actions for keyboard and remote Find Next controls.
- Keep compact Find Next artwork retries in the focus order and isolate recommendation summaries for mixed-direction text.
- Use shared focus-aware fields and viewport-sized dialogs for cloud backup, custom players, MDBList shelf editing, searchable settings, and Home Layout.
- Keep Games search scoped to the active profile, size pairing dialogs and QR codes for the available viewport, and report when the Sunshine PIN page cannot be opened.
- Restore navigator-managed Back handling in the companion remote dialog, use valid directional insets in RTL trees, and resolve the Flutter/intl `TextDirection` import collision.
- Make Multiview music visualizer presets change the scene, isolate track labels in mixed-direction text, and give music/source playback controls the shared keyboard and remote focus treatment.
- Keep playback controls and elapsed/total times in their familiar left-to-right order in RTL layouts, and isolate source titles and chapter names from surrounding text.
- Complete discovery, source-setup and subtitle-search translations; fix reviewed library and audiobook wording, add Arabic and Asian subtitle-language choices, and preserve regional numerals, mixed-direction titles and large-text layouts.
- Use the localized sort and filter labels in the audiobook library menu.
- Use CocoaPods for iOS and macOS builds until the pinned WebView plugin compiles with Xcode 26’s Swift Package Manager integration.
- Let Xcode choose signing identities for iOS and tvOS archives instead of forcing one across all targets.
- Keep raw companion remote transport exceptions out of discovery and session messages.
- Preserve existing TV and keyboard toolbar focus order when adding Find your next discovery actions.
- Localize standalone source setup and subtitle search, use shared icons and TV-aware text fields, and report when Trakt finds no metadata matches.
- Show NFS mount, identity, and RPC-with-TLS controls in its source setup, persist OPDS stream-only file flags, and handle standalone metadata arrays and missing DLNA totals.
- Fix FTP/SFTP stream typing and the SMB license text constructor for current Dart/Flutter APIs.
- Observe failures from shared online metadata lookups during cleanup.
- Keep entitlement-controlled themes and icons locked when store access is disabled in the build.
- Remove stale SVG imports after switching the setup and app-icon previews back to raster artwork.
- Localize the About screen privacy-policy link.
- Cover AVFoundation speed flush ordering deterministically when simulator audio is unavailable.
- Keep unsigned macOS release builds available when only the shared mobile Apple team ID is configured.

### Removed

- Remove unused upstream website, legacy app-store and Sentry upload automation, and funding links.
