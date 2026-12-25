# Games: embedded streaming implementation and rollout

Current receiver source update: [Vulkan native video](VULKAN_RECEIVER.md) adds
Android/Wayland direct GPU Pyrowave and gated HDR10 negotiation/presentation.
The sections below retain earlier platform milestones; they are not evidence of
hardware HDR qualification. See that document for current limits and test gates.

Status: source checkpoint, 2026-10-28; follow-up PR #81. **No stream launches another app.**

## What this change implements

The optional Games category follows PlezyNG's profile preference, navigation rail, poster-card grid, monochrome themes, shared menus and dialogs. The grid shares the media browser’s density, spacing, corner tokens and poster-only TV focus outline, matching the direction discussed in the plezyng.app repository. Recent games, favorites and the full library use the same cards; computer management remains below the library. Authenticated host cover requests use a bounded memory cache and a themed missing-art fallback. It remains accessible when a media server is offline. Games never routes through the movie player. Android Automotive does not expose this category, matching the app's existing interaction restrictions.

The library stores selected computers, host application IDs, favorites and recent launches in the existing profile-scoped repository. It discovers GameStream hosts over mDNS and Steam hosts over bounded UDP discovery. Discovered advertisements are suggestions: selecting one is required before persistence or pairing. Manual addresses cover VPNs and networks without multicast; the current Steam adapter resolves IPv4, while the GameStream address model also accepts IPv6. Steam identification uses the UDP source port, not the separately advertised TCP connect port. Wake-on-LAN is an explicit action and needs a supplied MAC address.

Android builds include a **source-built Moonlight engine in PlezyNG's APK**. The adapter calls its actual pairing implementation, pins the resulting host certificate and retrieves the authorized application list. Full-screen and Multiview playback use a retained native surface with its own connection, MediaCodec decoder, audio level, controller/input lease and teardown. The pinned Moonlight native bridge is process-wide, so Multiview permits one live GameStream session at a time while allowing it to run beside other media. Both paths use the pinned receiver source and remain inside PlezyNG; no APK, external package, URL scheme or streaming subprocess is launched.

Android also includes an experimental **source-built Steam engine** using pinned ihslib, Mbed TLS, protobuf-C and Opus. It implements local PIN pairing, encrypted host-specific device trust, direct game-ID or Big Picture launch, H.264/HEVC video, selectable stereo/quad/5.1 Opus, one to four physical controller seats, touch assistance and bounded decoder queues. Pyrowave beta support is off by default for every profile. After a profile opts in, Android advertises the codec only if its local Vulkan decoder probe succeeds. Its native Vulkan surface path decodes 4:2:0/4:4:4 up to 3840×2160 without CPU pixel readback, gates HDR10 on decoder/display/swapchain capabilities, and reconnects using a conventional codec if decoding fails. The older readback path remains a limited compatibility implementation; it never presents HDR. Valve's [beta announcement](https://steamcommunity.com/groups/homestream/discussions/0/564794422009744473/) warns that Pyrowave can use 5–10× the bandwidth of other codecs and recommends gigabit Ethernet; the setting explains this before enabling. The path is experimental and its latency, power use and compatibility have not been device-qualified. The player is a private activity inside PlezyNG. Account linking now uses the server-side Steam OpenID flow; a server-owned Web API key can import visible owned-game metadata into a profile-scoped reference catalog. Private libraries remain unavailable, the catalog is not a host-installed inventory, and its entries use a matching saved Steam host shortcut for launch; account ownership alone supplies no playable route. A server without `STEAM_WEB_API_KEY` still supports identity linking but cannot import the catalog. Steam also exposes a retained `SteamStreamView` to the app-owned Multiview overlay; the workspace session owns transport and decoder independently of replaceable presentation views, and assigns audio and gamepad input. Full-screen Steam playback uses the same view.

The shared Steam core now supports mono/stereo/quad/5.1 Opus and up to four independent controller seats. Linux adds a dedicated GStreamer receiver with a retained SDR CPU texture and OS-keyring trust. Apple targets add VideoToolbox/Core Audio receivers, Keychain trust and a direct Metal Pyrowave path for compatible Apple7-family GPUs. Metal accepts host-selected SDR 4:2:0/4:4:4, with no production pixel readback. Windows adds Media Foundation SDR textures, XAudio2 surround, Credential Manager trust and a Winsock/thread backend. Windows cross-compilation succeeds, while MSVC and Apple SDK builds and hardware behavior remain unverified; Android/Wayland Vulkan HDR10 and paired internet traversal/relay are now implemented, with hardware/network qualification pending. Windows Vulkan and Apple native Metal HDR10 presentation are now source-integrated; SDK and physical output qualification remain gates. See [CONNECTED_EXPERIENCE.md](CONNECTED_EXPERIENCE.md) for exact implementation boundaries and [VALIDATION.md](VALIDATION.md) for evidence and release gates.

## User flow

1. Open Games from navigation. If you hid it for this profile, show it again in Services settings.
2. Open Games. Run one bounded local scan, without preventing manual entry.
3. Choose a computer. An already authorized computer loads its games. Otherwise show a fresh four-digit PIN and the host-approval instructions.
4. For Sunshine, optionally scan the QR on another device to open its PIN page. The code contains the host URL only. The user approves the connection on the host. Host credentials and PIN are not included in a QR or the profile library.
5. GameStream saves the approved certificate and loads the real app list. Steam saves its negotiated device secret and displays a Steam Library card plus user-added shortcuts. A linked Steam account can import visible owned-game names and IDs for reference; the paired host's authenticated library remains the playable list.
6. Full-screen streams use a physical controller or the native multi-touch controller. On Android, GameStream/Moonlight and Steam sessions can also use Plezy's in-app workspace surface; Steam also supports retained surfaces on Windows, Linux and Apple. Focus selects the controller owner and the workspace audio control selects the audible session. Disconnect leaves the host game running; quitting the host game is a separate explicit engine action.

A failed handshake never marks the host as paired. A missing native engine produces an explanation, not an external-app launch. Discovery is not evidence that streaming, HDR, a codec, or authentication is supported.

```mermaid
flowchart TD
  Games["Profile Games library"] --> Discovery["Bounded LAN discovery"]
  Discovery --> Choice["Select computer"]
  Choice --> Capability{"Embedded engine available?"}
  Capability -->|No| Pending["Save computer; explain limitation"]
  Capability -->|Yes| Trust{"Authorized library request"}
  Trust -->|Approval needed| Pair["PIN and host approval"]
  Pair --> Trust
  Trust -->|Success| Library["Games and favorites"]
  Library --> Stream["In-app native session"]
  Stream --> Library
```

## Native boundary

`GameStreamingClient` exposes capabilities, pairing, application listing, opening a game and cancellation. Its `com.plezy/games` method-channel implementation passes structured arguments, including a separate `embeddedSurface` capability. Native in-app GameStream/Moonlight and Steam receivers are integrated on Android, Windows, Linux, Apple, webOS, Tizen and HarmonyOS NEXT. The returned presentation surface is platform-specific: retained views/textures on Android and desktop/Apple, and native video planes or Flutter textures on the TV targets. Browser, Vega and Roku use their authenticated gateway routes rather than advertising a native receiver. The desktop Games screen offers an explicit handoff when an installed Moonlight Qt receiver is detected.

Android's `GamesChannel` owns a serial worker, pending result, cancellation generation and bounded multicast-lock lifetime. The optional `:moonlight` library exposes the pairing/list adapter and `MoonlightStreamView`; the source recipe makes upstream activities/services private, removes launcher intent filters and provider exports, and retains PlezyNG's application identity, backup rules and network policy. GameStream playback uses `MoonlightStreamView` and a session-scoped PlatformView channel in both layouts. Steam also uses the retained `SteamStreamView` in both layouts. Both Android receivers still need device qualification for frame latency, clipping, focus and z-order.

The adapter persists only the host certificate after successful PIN verification. The engine's identity key and certificate stay app-private and are excluded from cloud backup/device transfer. Device pairing is shared across PlezyNG profiles; library visibility is profile-specific. Hiding/deleting a profile is not a host-side revocation. The UI says so. A future profile-specific native trust store would require isolating the upstream engine's identity and preferences as well as the library. The workspace stream view closes its native handle and releases held input when the native view is disposed; hiding a pane for another pane's fullscreen presentation may recreate the view and reconnect to the selected host game.

Retiring a profile, disabling the category or disposing its controller cancels unfinished operations. The Dart controller rejects late results and serializes persistence; repository tombstones prevent writes from resurrecting deleted profiles. Native cancellation interrupts the pending HTTP dispatcher without silently unpairing the host. PIN requests also have a deadline. Native error text is not sent to Dart or logged with connection credentials.

## Platform matrix

“Implemented” below means code is present. It does not mean hardware qualification has passed.

| Platform | In-app Moonlight | In-app Steam | Highest implemented video path | Main platform-specific boundary |
|---|---|---|---|---|
| Android phones/tablets | Native receiver, pairing, host list and retained/full-screen playback | Native receiver, pairing, host list and retained/full-screen playback | Vulkan Pyrowave 4:2:0/4:4:4; capability-gated HDR10; conventional H.264/HEVC fallback | Real host, codec, surface, power, audio and input behavior need device qualification |
| Android TV / Fire TV | Same native receiver with TV input defaults | Same native receiver and controller workspace | Same Vulkan path where the decoder and output surface qualify | D-pad/focus, 4K, refresh rate and thermals need TV qualification |
| Windows | Native receiver | Native receiver | Vulkan Pyrowave and HDR10; Media Foundation conventional codecs; XAudio2 surround | MSVC x64/ARM64 builds and physical codec/output behavior remain unverified |
| Linux / SteamOS | Native receiver | Native receiver | Wayland Vulkan Pyrowave and HDR10; GStreamer conventional codecs and surround | X11 uses the compatible path; package, GPU, HDR and host behavior need qualification |
| macOS | Native receiver | Native receiver | Metal Pyrowave on supported Apple GPUs, with conventional VideoToolbox fallback | Apple SDK builds and live host/GPU behavior need qualification |
| iOS / iPadOS | Native receiver | Native receiver | Shared Apple receiver and Metal path when supported; conventional fallback | Apple SDK builds, touch, background, audio and HDR need qualification |
| tvOS | Native receiver | Native receiver | Shared Apple receiver and Metal path when supported; conventional fallback | Apple SDK build, remote/focus, HDMI mode and audio need qualification |
| webOS | Native GameStream receiver; MoonlightWeb guest player is also available | Native Steam receiver | Steam HEVC Main10 HDR through LG DirectMedia; Pyrowave SDR texture path is capped at 720p30 | Pyrowave lands in an 8-bit BGRA Flutter texture, so HDR is refused and falls back; native Moonlight and Steam launch paths are implemented |
| Tizen | Native receiver | Native receiver | Wayland/Vulkan Pyrowave HDR10 and HEVC Main10 HDR, with SDR fallback | TV package, HDR output, decoder, microphone and host behavior need qualification |
| HarmonyOS NEXT | Native receiver | Native receiver | Vulkan Pyrowave HDR10 with conventional-codec fallback | HarmonyOS SDK/package, GPU, host and output behavior need qualification |
| Browser | Authenticated Moonlight WebRTC gateway | Authenticated Steam WebRTC gateway | Offered H.264/HEVC/AV1, 5.1 where negotiated, and HEVC HDR10 when the browser offers a matching decoder and HDR output | No browser-native Pyrowave decoder; unsupported codecs use the gateway's compatible retry |
| Vega OS preview | Moonlight WebRTC gateway embedded in the app | Steam WebRTC gateway embedded in the app | Browser/WebRTC codecs offered by the installed Vega runtime; HDR is capability-dependent | No direct native Steam/Moonlight receiver or Pyrowave decoder in this Vega app yet; game WebView now forwards system key events for controller/remote input |
| Roku | Authenticated gateway using bounded JPEG frames | Authenticated gateway using bounded JPEG frames | SDR JPEG up to the receiver's conservative frame limits; PCM audio; D-pad plus optional browser gamepad companion | No HDR receiver or raw interactive GameStream API; Roku live HLS/DASH imposes a 30-second minimum distance from live edge |

All rows describe code paths, not hardware qualification. Browser and Vega codec support is selected from the receiver's actual WebRTC offer; it is not inferred from the operating system name. Roku intentionally stays on its low-latency frame gateway rather than moving game video into the platform's live segmented-video player. Roku's published media specification requires live HLS/DASH playback to remain at least 30 seconds behind the live edge, which is incompatible with interactive game control. See the [Roku media specification](https://developer.roku.com/dev/docs/media).

Steam account linking and owned-game metadata use the shared server-mediated UI and do not provide streaming authorization. Browser/Vega gateway invitations are separate from native host pairing. Unsupported codec/output combinations retain an in-app compatible path instead of advertising Pyrowave or HDR capability they cannot present.

Sunshine, Apollo, Wolf and legacy NVIDIA GameStream use the same broad protocol family, but variant-specific display, input, multi-user and application behavior must be tested independently. We do not label every variant supported solely because discovery succeeds. Legacy hosts get H.264/Stereo/ordinary controller fallback where the native engine actually negotiates it. Legacy GFE's retirement does not itself remove the protocol from Moonlight.

## Steam: legacy, current and beta

The official Steam Link SDK is for applications running **on Steam Link hardware**. Steamworks `ISteamRemotePlay` is a game-side session API. Neither is a general-purpose embeddable Steam Link client. A UI webview or `steam://` command does not satisfy in-app streaming.

The experimental adapter now builds **ihslib** at `04688d19951c68bedc4370234cc1752043632cb3`. That source includes current PIN-masked X25519 and legacy authorization paths, transaction/source validation, game-ID launch, HID state and tracked video frames. Its exact dependency revisions and build recipe are committed. The older standalone game-ID patch and separately imported PS5 patch set are no longer required. The PS5 client remains an attributed controller implementation reference.

The POSIX transport has a portable C++ lifecycle wrapper and Android JNI frontend. It uses 85-second pairing and 30-second launch/session deadlines, cancellation that wakes waiters, bounded frames/audio and retained frame tickets completed at decoder output. The Android presentation callback means submission to the display surface, not measured screen scanout. Input and renderer callbacks arriving after teardown are ignored safely. Android Keystore encrypts the host secret; backups exclude it. Device trust is shared across app profiles; removing a profile's computer does not revoke the host's authorization.

The adapter supports local device PIN pairing and an independent browser-based Steam OpenID account link. The account flow does not create a Steam streaming session or internet rendezvous. A paired device gets an actual embedded Big Picture route even when catalog import is unavailable. User-added Steam AppID shortcuts send the selected game ID to the host. UI capability checks distinguish playback from account metadata and host inventory.

Conventional streaming is experimental until current stable, beta and representative older hosts are tested. Source compatibility and local regression tests cannot establish every host's handshake, launch or codec behavior. No host settings, firewall or account security controls are changed automatically.

## Pyrowave is a codec, not a replacement discovery protocol

Valve announced Pyrowave in September 2026. The current announcement describes desktop beta availability and Apple/Android Steam Link betas, with SteamRT3 required on Linux. The codec prioritizes latency over bandwidth. Treat its high bandwidth as a reason for runtime qualification and user opt-in, not a reason to force maximum bitrate.

The reference implementation is MIT-licensed. Its Vulkan C API is explicitly unstable. A Metal implementation is also present at the researched revision; upstream labels it a minimally maintained convenience port that may be replaced. Both need an internal wrapper so upstream ABI changes do not leak through the Flutter/native contract.

The current observed protocol definitions contain:

| Field | Meaning |
|---|---|
| `EStreamVideoCodec = 9` | Pyrowave codec identifier |
| `CStreamingClientConfig.enable_video_pyrowave` field 35 | Client enablement |
| `pyrowave_quality_modifier` field 38 | Quality preference |
| `pyrowave_yuv444` field 39 | 4:4:4 option |
| `pyrowave_bitrate_kbps` field 40 | Current bitrate field; default -1 |
| fields 36 and 37 | Obsolete custom-bitrate fields; do not build new settings on these |
| `CNegotiatedConfig.selected_video_codec` | Negotiated codec, unlike a saved user preference |

The pinned decoder accepts concatenated codec packets in a single `push_packet` call. The v1 bitstream document is frozen at 2026-10-03; source remains authoritative. Aurora/Solarflare provide a separate GameStream integration, which does not establish compatibility with Steam's framing or codec fork.

These definitions establish identifiers, not Steam interoperability. The Android adapter advertises codec 9 only when the profile-scoped opt-in is enabled and a local Vulkan decoder probe succeeds; it prefers Pyrowave only when the host offers it. It appends bounded codec blocks without H.264/HEVC start-code rewriting and validates bitstream lengths, dimensions, chroma and negotiated color metadata before decode. The preference defaults off, following Valve's default-off guidance for a codec that can use 5–10 times the bandwidth of other streaming codecs. Negotiation has a protocol regression fixture. If initialization, frame validation, decode or presentation fails after negotiation, the client cancels that session and reconnects with H.264/HEVC.

Android, Wayland, Win32 and HarmonyOS direct paths sample decoded R16 planes into native Vulkan swapchains. They accept BT.709 SDR and, only after capability-gated negotiation, BT.2020/PQ HDR10 on a 10-bit ST2084 surface. 4:2:0 and 4:4:4 limits depend on the receiver path. Tizen uses its Wayland surface path for Pyrowave and conventional HEVC Main10. Apple Metal decodes and presents through native Metal/IOSurface output; HDR uses a separate half-float IOSurface and 10-bit BT.2020/PQ plane, gated by OS version, GPU and display headroom. webOS's current Pyrowave adapter reads back to an 8-bit BGRA Flutter texture and therefore does not advertise Pyrowave HDR; its conventional HEVC Main10 route uses the LG DirectMedia plane. Browser/Vega do not advertise Valve's proprietary codec because their WebRTC decoders accept only codecs present in the browser offer. All paths retain conventional-codec fallback. Source integration and capability probes do not establish a successful real host/GPU session or an Apple SDK build.

## Internet transport and Cloud authority

[STEAM_INTERNET.md](STEAM_INTERNET.md) documents the opt-in relay deployment and
client flow. Same-account catalog admission and existing Companion pairing
establish an encrypted packet tunnel. The selected computer's Steam ID and
native pairing remain authoritative. Native adapters accept six validated,
ephemeral loopback ports, so the receiver keeps its existing launch, decoder,
workspace, input and recovery paths. Authenticated public-IPv4 hole punching
upgrades the route automatically; a short lease falls back to WSS when UDP is
lost. Internet sessions currently use H.264/HEVC SDR. All four adapter families
advertise the optional capability; older adapters retain their direct LAN flow.

[STEAM_CLOUD.md](STEAM_CLOUD.md) documents separate, temporary OAuth authority for
AppID-scoped Cloud files. Catalog identity admits a request but does not grant
save access. The app reviews replacement/deletion, checks stale-file fingerprints
and requires a refresh after ambiguous outcomes. Server configuration, Valve
approval and live response/storage qualification remain prerequisites.
[STEAM_FAMILIES.md](STEAM_FAMILIES.md) documents separately authorized family
membership/invitation changes and preferred game copies, with temporary QR
authority, single-use reviews and live permission checks. This optional Steam
client-service adapter is disabled by default pending live service qualification.
Global Cloud settings have no implemented mutation contract; confirmed Steam
account destinations remain available.

## Mobile controls and session quality

The GameStream Android module reuses Moonlight's actual controller implementation rather than drawing buttons that never send input. It supports simultaneous touches, sticks/buttons/triggers, configurable layout/opacity, touchpad input and physical controllers. The PlezyNG profile setting controls whether that overlay is shown. TV devices default to physical input. The native controller owns neutralization and input teardown.

Steam offers one to four physical controller seats. Embedded Android and Windows/Apple/Linux share a themed Flutter overlay (standalone legacy Android callers retain native controls) with dual sticks, D-pad, face/shoulder/trigger buttons, labeled 48-pixel targets and resizing guidance. Touch assistance shares player one without reserving a physical seat. The texture receiver forwards full physical USB-HID keyboard usages, normalized pointer input and wheel directions. Shift+Escape returns input to workspace controls. Input releases on menu/background/disconnect, lease transfer, device removal and late touch cancellation. Per-game button/axis layouts and deadzones are configurable in-app, with host Steam Input configuration available separately. Profile-scoped touch opacity and side swapping preserve labels/actions and minimum hit targets. The Steam controls dialog accepts committed local IME text through bounded UTF-8; it does not mirror remote pre-edit state. Per-session microphone forwarding uses native permission and capture gates, and mutes on ownership loss. tvOS supports Continuity input on compatible hardware, and the webOS and Tizen receivers use the firmware’s ALSA capture route where available. See [STEAM_MICROPHONE.md](STEAM_MICROPHONE.md). Controller rumble/trigger feedback, opt-in gyro/accelerometer forwarding and per-game touch positioning are integrated; see [STEAM_CONTROLLERS.md](STEAM_CONTROLLERS.md).

For subsequent ports, keep pointer IDs stable, release every button/axis on cancellation/focus loss, support simultaneous stick + button + trigger input, safe areas, handedness, scalable controls, and physical-controller hot-plug. Do not expose a generic overlay until its input backend actually works. Rumble and gyro are gated by actual device capability, explicit input ownership and the motion preference; microphone, committed IME text and controller seats have independent ownership checks and regression coverage.

Session statistics should report actual codec, hardware/software decode, resolution, FPS, bitrate, loss, RTT and frame timings from the engine. Do not fabricate them from a preset. Start from conservative H.264 1080p60/stereo and let measured capabilities unlock HEVC, AV1, HDR, higher refresh rates or Pyrowave. Never change the user's host DPI, desktop layout, audio sink, UPnP or firewall settings as an incidental connection step.

## Delivery sequence

1. Review and qualify this Android embedded vertical slice; retain a build switch for constrained distributions.
2. Extract reusable native session interfaces and bring up desktop GameStream adapters, preserving the existing UI and state model.
3. Bring up Apple GameStream and webOS native adapters with platform-specific decoder/input tests.
4. Qualify and harden the implemented ihslib adapter against legacy/current local Steam pairing and conventional-codec sessions.
5. Compile and qualify the Apple Metal and Android/Wayland Vulkan paths, qualify Windows/Apple HDR, measure power/latency and validate Steam framing against real hosts before widening codec defaults.
6. Qualify the Windows embedded receiver and deploy/test the implemented paired internet relay/traversal, including restrictive NAT, load, revocation and platform-specific decoder/input qualification. Extend host artwork and integrated session diagnostics across engines.

No platform is marked ready simply because its library compiles. There is no external-app fallback hidden behind these stages.

## Steam library and research evidence

See [STEAM_LIBRARY.md](STEAM_LIBRARY.md) for host inventory versus cloud ownership, authenticated direct game-ID launch, and the compiled native Steam adapter. See [SOURCES.md](SOURCES.md) for the primary-source trail.

## Session and host controls — 2026-10-29

[CODE_COMPLETION.md](CODE_COMPLETION.md) records the current follow-through.
Receiver creation, transport, audio and route ownership survive presentation
unmount/remount. Detachment neutralizes input and hides the native plane.
Android replaces only its video output when a Surface changes. Explicit session
close/profile retirement, including a late native-create result, still releases
all owned resources.

Receiver layouts apply to physical and touch controllers before Steam Input.
Custom mappings must acknowledge before input is enabled and replay after codec
fallback. Persistence is per PlezyNG profile and Steam AppID across computers.
Held controls are released before changes; failure rolls back or pauses input.
The existing toolbar offers explicit Shift+Tab and F12 shortcuts, with host
requirements explained. These acknowledge submission only. Install confirmation
shows other installed snapshots as potential LAN donors without claiming LAN
proximity, online status or Steam's choice of source.

Quality requests now include optional 4K60/80 Mbps and 1080p120/50 Mbps ceilings.
The default remains 1080p60/30 Mbps. Native decoders reject dimensions outside the
requested size and cap encoded access units at 8 MiB. Linux/Windows texture
buffers are allocated to the request ceiling before registration and stay stable
until unregister. No preset establishes actual resolution, frame rate or HDR.

## Upstream sources

The retained Android GameStream adapter uses the pinned Moonlight Android receiver
at [upstream commit b48494cb](https://github.com/moonlight-stream/moonlight-android/commit/b48494cb96bff23d8886c4775cc4f39a1075495d), authored by [@cgutman](https://github.com/cgutman). Pleazyng independently adapted its decoder, connection, audio and controller lifecycle for a workspace-owned native surface. See [UPSTREAM_ATTRIBUTION.md](../../UPSTREAM_ATTRIBUTION.md) for the source record.

## Retained streaming and recovery

Android uses the same retained Moonlight session for Play and Multiview. The
MediaCodec presentation callback unlocks input and records a recent game, and
a bounded compatibility attempt can select H.264, SDR and stereo. Stream
settings for Moonlight are profile-scoped. Native view reattachment retains the
receiver, and changing audio ownership updates the receiver over its channel.
On a foldable, the video and stream tools can occupy different usable regions.

On Windows, Linux and macOS, Pleazyng can hand a default-port Sunshine shortcut
to an installed Moonlight Qt client. On Linux that includes an installed
Moonlight Flatpak. Select **Pair in Moonlight** in the computer menu and use the
host’s exact published game name for a shortcut. The external client owns its
pairing, video, controls and session lifetime.

Steam negotiates conventional hardware decoders where available on Linux and
Windows, with a software fallback. It can retry HDR Pyrowave as SDR Pyrowave
before removing the experimental codec entirely. An opted-in, configured Steam
relay can be selected explicitly after a direct setup failure. The app only
attempts that switch automatically on a known unsent launch request. A previously
associated Companion computer can also carry the Steam PIN request when LAN
discovery fails. Host-side PIN approval still applies.

**Forget** closes this profile’s streams and removes the computer from this
profile. **Unpair this device** clears the device’s saved pairing and preserves
the computer in the library. The host’s authorized-device list is managed
separately in Steam or Sunshine.

## MoonlightWeb invitations

In Games, select **MoonlightWeb** and enter a player invitation minted by your
MoonlightWeb server. The guest player runs inside Pleazyng and asks for the
invitation's player PIN. It supports direct HTTPS invites and MoonlightWeb
rendezvous invites. The host controls access, expiry and controller/keyboard
permissions. The player and transport are supplied by [linckosz's MoonlightWeb
project](https://github.com/linckosz/moonlight-web), whose
[invitation contract at `acdd96fa`](https://github.com/linckosz/moonlight-web/blob/acdd96fa61707d89afdd17111b331a9d113bbe11/docs/wiki/08-REST-API.md#83b-session-sharing-shareroutescpp)
this flow follows. The service can stream a Sunshine/Apollo host and manages its
own relay. Pleazyng accepts a trusted HTTPS certificate through the OS web
engine and confines navigation to the invitation's origin. It does not store
the invite in the Games library. Linux and HarmonyOS create temporary web
profiles.

| Client | Moonlight in-app paths | Steam conventional video |
| --- | --- | --- |
| Android, including compatible Android TV builds | Native GameStream and MoonlightWeb with a provider WebView | SDR H.264/HEVC, hardware AV1, and HEVC Main10 HDR10 on a compatible Surface |
| Windows | Native GameStream and MoonlightWeb with WebView2 | SDR H.264/HEVC and AV1 with a registered Media Foundation decoder, and HEVC HDR10 with P010 output and a native PQ swapchain |
| Linux/SteamOS | Native GameStream and MoonlightWeb in builds with WebKitGTK | SDR H.264/HEVC and AV1 when the GStreamer parser and decoder are installed, and HEVC HDR10 on a capable Wayland/Vulkan output |
| macOS and iOS/iPadOS | Native GameStream and MoonlightWeb with WKWebView | SDR H.264/HEVC, hardware AV1, and HEVC HDR10 on a native Metal plane |
| tvOS | Native GameStream | SDR H.264/HEVC, hardware AV1, and HEVC HDR10 on a native Metal plane |
| HarmonyOS NEXT | Native GameStream and MoonlightWeb through ArkWeb | Native Steam with AVCodec and OHAudio, H.264, hardware HEVC/AV1, HEVC Main10 HDR10 on supported displays, and optional Vulkan Pyrowave (SDR/HDR10), or Steam web player through ArkWeb |
| Tizen | Native GameStream and MoonlightWeb through Samsung's embedded TV WebView | Native Steam through mpv, up to 1080p60 with H.264 or HEVC and up to 5.1 audio. HEVC Main10 and Pyrowave can use 10-bit HDR10 on a compatible Wayland/Vulkan compositor, or Pyrowave SDR up to 720p30 through mpv. Steam web player through Samsung's embedded TV WebView |
| webOS | Native GameStream | Native Steam through LG DirectMedia and ALSA, H.264/HEVC/AV1 up to 4K60 or 1080p120 with firmware support, and up to 5.1 audio. HEVC HDR10 negotiation when the firmware reports a compatible display. Opt-in Vulkan Pyrowave SDR up to 720p30 on supported GPUs |
| Browser | MoonlightWeb guest player or Pleazyng WebRTC gateway | Pleazyng WebRTC gateway with H.264, HEVC Main/Main10 or AV1 and stereo Opus or 5.1 multiopus, subject to the browser offer |
| Vega OS | MoonlightWeb or Pleazyng gateway invitation in the Vega WebView | Steam gateway invitation in the Vega WebView, with codecs offered by that WebView |
| Roku | Experimental GameStream gateway | Experimental Steam gateway |

Android Automotive keeps Games outside the driving UI. Tizen, webOS and tvOS use the
Games workspace for pairing, input-only sessions, controller layouts, and the
opt-in paired internet tunnel. HarmonyOS NEXT supports native LAN pairing,
launch by App ID or Steam Library, and an on-screen controller with optional
input-only mode. These four TV receivers still require package and device
qualification, including stream recovery, controls, and audio on live hosts.
Tizen renders HEVC Main10 and HDR10 Pyrowave on a native Wayland subsurface
when the compositor exposes a 10-bit ST2084 format. Pyrowave also needs a
compatible Vulkan decoder. Flutter
controls and pointer input stay on the parent window, and the existing mpv
session plays a separate PCM track. A failed probe keeps the bounded SDR
readback path or H.264/HEVC available. Conventional HDR decodes on a bounded
worker using the HEVC decoder in the packaged TV mpv library. The receiver
validates BT.2020 PQ and keeps the ten-bit samples through native presentation. On webOS, the Pyrowave path is SDR and LG DirectMedia
receives HEVC HDR metadata in-band when the system
reports HDR10 display support. The SDK provides no HEVC HDR output-state query,
so the receiver leaves HDR output diagnostics unset until there is TV evidence.

Roku uses an experimental gateway that decodes Steam or Moonlight H.264 to bounded JPEG
frames and delivers them through authenticated HTTPS requests. The Roku app
displays the latest frame in a SceneGraph Poster. A separate input request
carries ordered button press and release updates even while video is waiting.
The gateway publishes a complete JPEG without waiting for the following frame
and keeps the FFmpeg pipe off the Steam input loop. This mode supports one
player, up to 640×360 at about 20 fps. A browser companion can take over the
seat with an analog gamepad. The Roku remote can still end the session. Clients request
stereo sound through a separate authenticated route. The native worker returns
PCM, the gateway frames it as 100 ms WAV clips, and two SceneGraph
`SoundEffect` nodes alternate playing and prefetching. The server releases a
clip after Roku acknowledges a JPEG at or after the clip started on the
worker's monotonic receive clock. It discards stale clips. The clock measures
receiver ingress. Audio continuity, A/V alignment at the TV and physical latency
still need device measurements. Roku's game gateway outputs SDR JPEG.

The invitation players require WebRTC or WebCodecs support in the local web
engine. Tizen uses the [Samsung WebView plugin](https://pub.dev/packages/webview_flutter_tizen)
for those players.

### Deploying the MoonlightWeb player relay

Build with `go build ./cmd/moonlight-relay` from `server/`. One relay serves
one trusted MoonlightWeb backend. Set `MOONLIGHT_RELAY_PUBLIC_ORIGIN` to a
dedicated HTTPS origin and `MOONLIGHT_RELAY_UPSTREAM` to the backend's HTTPS
origin or loopback HTTP listener. The relay binds to `127.0.0.1:8098` by
default. Set `MOONLIGHT_RELAY_UPSTREAM_CA` to a PEM CA file for a private
certificate. Route the dedicated HTTPS origin to that listener through a TLS
reverse proxy with WebSocket forwarding and preserve the public Host header.
Keep access logs for player URLs disabled or redact them at the TLS proxy.

The upstream must be reachable from the relay, for example on the same host
or through a private network. The relay serves guest pages, guest API calls,
and the invited players' WebSocket routes. PIN validation, session expiry,
permissions and media encoding stay with the upstream. A host can replace
the hostname on a direct `/p/<token>` invitation with this relay's origin or
share the code with browser users of the relay's entry page. The host must
enable MoonlightWeb's compatible WebSocket transport for viewers without a
direct media route. The relay does not provision a public service or a host
mesh VPN. The main Flutter app remains a native application.

### Conventional Steam HDR and AV1

Steam offers AV1 after a local decoder probe and can reconnect in HEVC or H.264
if AV1 fails. On Apple, the VideoToolbox receiver reads Main-profile SDR
sequence headers from the stream and uses them to initialize hardware decoding.
The format is limited to one operating point.

HDR10 requires a display and output surface that can present PQ. Android checks
MediaCodec color metadata, Apple verifies the VideoToolbox format, and the
Windows and Linux decoders verify BT.2020/PQ metadata before handing P010
planes to Vulkan. The native Vulkan plane keeps the 10-bit video signal and
accounts for horizontal chroma siting. A conventional HDR failure can reconnect
in HEVC SDR. The Linux native plane requires Wayland. Live Steam and physical
HDR output qualification remain separate from the offline decoder fixtures.


## Steam and Moonlight player gateway

The gateway pairs directly with a Steam Remote Play or Moonlight host and
presents one authorized player. The Unix worker requests up to 720p30. In
browsers, H.264 and stereo Opus are the compatibility path. Steam can select
HEVC Main, HEVC Main10 HDR10, AV1 Main, or 5.1 multiopus based on the peer
offer. HDR10 also requires the browser to report an HDR-capable display. A
failed advanced negotiation before the first picture retries with H.264 and
stereo Opus. The gamepad and supported keyboard keys are routed while the
video has focus. Pyrowave requires a native receiver.

Build the worker and gateway from the same checkout.

```sh
python3 scripts/games/prepare_steam.py
cmake -S native/games/steam -B build/steam-player \
  -DPLEZY_STEAM_BROWSER_WORKER=ON -DPLEZY_STEAM_PYROWAVE=OFF -DCMAKE_BUILD_TYPE=Release
cmake --build build/steam-player --target plezy-steam-worker
cd server
go build ./cmd/steam-player
```

Run `plezy-steam-worker discover` on the Steam host's LAN to find its IPv4
address, port, and numeric Steam Remote Play host ID. Then run
`plezy-steam-worker pair IPv4 PORT HOST_ID /absolute/private/pairing-file`
and enter the displayed PIN in Steam's **Pair Steam Link** flow. The worker
writes a private pairing file under the account running the gateway.

For Moonlight, also prepare Moonlight Common C with
`python3 scripts/games/prepare_moonlight_common.py` and add
`-DPLEZY_STEAM_MOONLIGHT=ON` to the CMake configuration. Create a private
directory accessible to the gateway account, run `plezy-steam-worker
moonlight-pair IPV4 PORT /absolute/private/directory` from a local terminal
and authorize the displayed PIN in Sunshine or Apollo. Use `moonlight-list`
with the same arguments to find the paired host and application IDs.

Restart the gateway with a replacement player key to revoke old player links.

| Environment variable | Value |
| --- | --- |
| `STEAM_PLAYER_PUBLIC_ORIGIN` | Dedicated HTTPS origin with no path, for example `https://steam.example.net` |
| `STEAM_PLAYER_KEY` | 64 hex characters from 32 random bytes |
| `STEAM_PLAYER_WORKER` and `STEAM_PLAYER_TRUST` | Absolute paths to the worker and private pairing file |
| `STEAM_PLAYER_HOST`, `STEAM_PLAYER_HOST_ID`, `STEAM_PLAYER_HOST_PORT` | Private IPv4 address and numeric ID from discovery, port defaults to 27036 |
| `STEAM_PLAYER_APP_ID` | Steam game ID, defaults to 0 for Big Picture |
| `STEAM_PLAYER_ICE_IPV4` | Optional gateway interface IPv4 address the player can reach directly |
| `STEAM_PLAYER_UDP_FIRST` | Optional first port of a 16-port UDP range for media |
| `STEAM_PLAYER_ROKU_FFMPEG` | Optional absolute FFmpeg executable path to enable the Roku JPEG gateway |
| `MOONLIGHT_PLAYER_HOST`, `MOONLIGHT_PLAYER_HOST_PORT` | Optional private Moonlight host IPv4 and port, defaults to 47989 |
| `MOONLIGHT_PLAYER_TRUST_DIRECTORY`, `MOONLIGHT_PLAYER_HOST_ID`, `MOONLIGHT_PLAYER_APP_ID` | Absolute pairing directory plus the paired host and app IDs from `moonlight-list` |
| `STEAM_PLAYER_LISTEN` | Loopback address for the TLS reverse proxy, defaults to `127.0.0.1:8099` |

Forward HTTPS and WebSockets to the loopback listener with the public Host
header preserved. The browser and embedded player need direct UDP reachability
to the gateway through the LAN or a private network. The gateway does not
provision a public TURN service. Keep the listener, pairing file, and gateway
environment private. Steam uses `https://steam.example.net/#PLAYER_KEY`.
Moonlight browsers and app WebViews use
`https://steam.example.net/moonlight#PLAYER_KEY`. In Roku, choose the relevant
game source and enter its invitation. Forward the `/roku/` paths with
Authorization preserved and caching disabled. To control the running Roku session from a gamepad attached
to a second device, open the gateway in a browser and choose **Control a Roku
game** with the same gateway key. The gateway accepts only one companion.
The browser keeps the invitation key in the URL fragment and sends a fresh,
short-lived one-use HMAC proof in the WebSocket upgrade protocol header. The
gateway verifies that proof before reserving a connection slot; it does not
send the raw key in the WebSocket URL or message body. Redact
`Sec-WebSocket-Protocol` from any reverse-proxy access logs that capture request
headers.
Deployment with an older Steam worker falls back to the codecs it advertises.

The loopback tests exercise H.264 and HEVC WebRTC transport, the FFmpeg
JPEG route, ordered input, and the stereo audio clock gate. Live hosts and TV
engines still require device qualification.
