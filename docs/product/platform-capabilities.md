# Platform and distribution capabilities

Catalog revision: `2026-12-10.2`.

This catalog drives the installed app's edition screen, setup gates and diagnostics. The website renders the same catalog. Included means the source path is present; runtime availability, physical qualification and a published artifact are separate facts.

## Distribution

Apple App Store builds exclude Games, embedded game streaming, local IPTV recording and the related recording schedule. A lifetime purchase unlocks the installed edition; it does not add another channel's excluded capabilities.

| Platform | Distribution channels |
|---|---|
| android | googlePlay, direct |
| androidTv | googlePlay, direct |
| fireTv | amazon, direct |
| ios | appleStore, direct |
| tvos | appleStore, direct |
| macos | appleStore, direct |
| windows | microsoft, direct |
| linux | direct |
| webos | lgStore, direct |
| tizen | samsungStore, direct |
| harmonyos | harmonyStore, direct |
| roku | rokuStore |
| browser | web |
| vega | amazon, direct |

## Features

| Feature | Source status | Platforms | Backend / requirements | Limits and behavior |
|---|---|---|---|---|
| [Independent files, books and music](../../lib/navigation/navigation_tabs.dart) | included | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen | source-controller / source | Independent sources remain browsable when media servers are unreachable. Each source still needs its own network or file access. |
| [Offline downloads](../../lib/providers/download_provider.dart) | included | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen | download-manager / storage | Requires a writable download location and a downloadable source. Device suspension and OS background limits remain platform dependent. |
| [Games library](../../lib/screens/settings/services_settings_screen.dart) | included | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen, harmonyos | games / source | Enabled per profile from Games on the welcome screen or the searchable Games connector. Browsing and connecting a game library do not establish receiver or emulator availability. |
| ↳ Games library on harmonyos | limited | harmonyos | harmony-native / source | Separate client with a native Steam account view. Its account grant is session scoped; Flutter catalog, downloads and emulator coverage do not carry over. |
| [Sunshine / Moonlight streaming](../../lib/games/gamestream/stream_request.dart) | included | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen, harmonyos | native-gamestream / receiver | Native decoder and display probes constrain the codec offer. Requests up to 4K120, HEVC/H.264/AV1 SDR, HEVC HDR10, surround and four controllers are implemented; the host's negotiated result and device performance must be inspected separately. AV1 HDR and 4:4:4 are not advertised. |
| ↳ Sunshine / Moonlight streaming on android | included | android | android-moonlight / receiver | Uses the separately embedded Android Moonlight client. Codec, display and controller capabilities come from that Android client. |
| ↳ Sunshine / Moonlight streaming on androidTv | included | androidTv | android-moonlight / receiver | Uses the separately embedded Android Moonlight client. TV hardware and HDMI output determine available modes. |
| ↳ Sunshine / Moonlight streaming on fireTv | included | fireTv | android-moonlight / receiver | Uses the separately embedded Android Moonlight client. Fire TV hardware and HDMI output determine available modes. |
| ↳ Sunshine / Moonlight streaming on harmonyos | limited | harmonyos | harmony-native-gamestream / receiver | Separate native receiver offers 1080p60/120 or 4K60, H.264/HEVC/AV1 SDR and conditional HEVC Main10 HDR10, verified 2/4/6/8-channel client PCM, four physical controller seats and negotiated-stream diagnostics. Video startup can recover once to 1080p60 H.264 SDR; surround setup can recover once to stereo. Physical rumble and gyro are not implemented. Signed HAP and actual output/performance qualification remain required. |
| [Steam Remote Play](../../lib/games/game_streaming_client.dart) | included | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen, harmonyos, roku, browser | native-steam / receiver | Steam has its own receiver, codec and input negotiation. Moonlight capabilities do not imply Steam parity. Native runtime availability and active stream diagnostics determine actual output. |
| ↳ Steam Remote Play on webos | limited | webos | webos-steam / receiver | The Steam quality selector currently exposes up to 1080p60 on webOS. Moonlight uses separate settings and negotiation. |
| ↳ Steam Remote Play on harmonyos | limited | harmonyos | harmony-native-steam / receiver | Native receiver with runtime HEVC/AV1 and HDR probes. Requires a signed device build and live account/network/device qualification. |
| ↳ Steam Remote Play on roku | limited | roku | jpeg-wav-gateway / gateway | Experimental gateway uses SDR JPEG frames and short WAV audio clips. This is not a native low-latency video receiver and is not equivalent to desktop or Android streaming. |
| ↳ Steam Remote Play on browser | limited | browser | web-gateway / gateway | Uses the configured web streaming gateway. Browser codec, controller and latency constraints apply. |
| [Local IPTV recording and time shifting](../../lib/iptv/iptv_recording_scheduler.dart) | limited | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen | local-recorder / awakeDevice | A local schedule belongs to this running app. Keep the app open and device awake. Local scheduling is not a guarantee of recording while the app is closed or the device is suspended. |
| [Unattended IPTV recording](../../lib/iptv/iptv_source_repository.dart) | included | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen | dispatcharr / recordingServer | Requires a configured reachable Dispatcharr server and a server-confirmed schedule. That server owns recording and storage while the client is closed. |
| [Podcast background automation](../../lib/sources/podcast_background_refresh.dart) | limited | android, androidTv, fireTv, ios, macos, windows, linux | podcast-worker / profileAuthorization | Explicit consent for the last active profile and exact feed rules authorizes refreshing, bounded downloads, notifications and retention in supported OS workers. Includes consenting PIN-protected and Plex Home profiles. Shared leases protect manual files and cancellation; OS policy determines execution timing. tvOS/webOS/Tizen have foreground automation only. |
| [Apple Music](../../lib/services/music/apple_music_kit_client.dart) | included | ios | music-kit / subscription | Requires Apple Music authorization and a compatible subscription. Uses a shared playback owner and common mini player; Apple owns the underlying playback engine. |
| [Library borrowing](../../lib/screens/lending/overdrive_library_screen.dart) | limited | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen | overdrive-patron / libraryPartner | Participating libraries configured on an approved relay provide hosted patron sign-in, paged catalog search, borrowing, loans, holds, returns and provider fulfillment. Arbitrary-library discovery and DRM readers are not implied; raw partner-token tools are a separate advanced integration. |
| [Native Dolby Vision HDMI output](../../docs/plezyng/dolby-vision-platform-research.md) | limited | androidTv, fireTv, tvos, webos, tizen, linux | platform-video-output / display | Requires a supported decoder, profile and actual DV output chain. Embedded FEL processing or HDR10 recovery alone does not prove native Dolby Vision HDMI signaling. |
| ↳ Native Dolby Vision HDMI output on linux | unavailable | linux | embedded-mpv / display | The internal native DV HDMI transport is unfinished. Embedded DV/FEL processing and HDR/SDR recovery remain available. No external-player handoff is used. |
| ↳ Native Dolby Vision HDMI output on tizen | unavailable | tizen | tizen-native / display | The Samsung native output path does not expose Dolby Vision. Use the compatible HDR/SDR route. |
| [Motion smoothing](../../lib/services/motion_processing_service.dart) | limited | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen, harmonyos, vega | selected-motion-provider / motionProvider | Frame blending, motion-vector synthesis and neural inference are different algorithms. Actual processing dimensions and generated-frame evidence must come from the active backend. 4K HDR/DV neural performance is not established by a mode setting. |
| ↳ Motion smoothing on linux | limited | linux | mpv-opencl / motionProvider | Native-size bidirectional OpenCL vectors support progressive 24/30 fps SDR/HDR through the matching native-depth engine ABI, preserving transfer/primaries/metadata. Requires rebuilt verified mpv-build binaries and a usable accelerator; older pins retain renderer blending. DV/RPU synthesis is refused. Neural is SDR with even 256x144 through 1920x1088 source fitting and separate model dimensions. Actual generated frames and device throughput remain runtime facts. |
| ↳ Motion smoothing on windows | limited | windows | mpv-opencl / motionProvider | Native-size bidirectional OpenCL vectors support progressive 24/30 fps SDR/HDR through the matching native-depth engine ABI, preserving transfer/primaries/metadata. Requires rebuilt verified mpv-build binaries and a usable accelerator; older pins retain renderer blending. DV/RPU synthesis is refused. Neural is SDR with even 256x144 through 1920x1088 source fitting and separate model dimensions. Actual generated frames and device throughput remain runtime facts. |
| ↳ Motion smoothing on webos | limited | webos | tvmpv-opencl-sdr / motionProvider | Native-size GPU motion vectors or reported blend fallback for progressive 24/30 fps SDR. The RGBA output budget retains ordinary UHD; the hidden Mali-G510 360p reduction is removed. LG NDL accepts encoded video and does not present these filtered raw HDR frames. Full-resolution C6 throughput is unmeasured. |
| ↳ Motion smoothing on tizen | limited | tizen | tvmpv-native-hdr10 / motionProvider | Native-size SDR vectors plus internal native PQ/BT.2020 limited-range 10-bit 4:2:0 HDR10 output for compatible direct progressive 24/30 fps VOD. Requires the rebuilt MPV output ABI, real Wayland surface and non-CPU Vulkan 1.1+ HDR10 swapchain. Static metadata is forwarded where supported. DV/RPU, HLG, rotated/anamorphic and full-range input are refused; no silent SDR texture retry. Actual frames establish output, and device performance remains unmeasured. |
| ↳ Motion smoothing on harmonyos | unavailable | harmonyos | harmony-avplayer / motionProvider | This separate AVPlayer/XComponent client has HDR source/display negotiation but no integrated app motion-synthesis or filtered-frame output. Flutter motion paths do not carry over. |
| [Watch Together](../../lib/watch_together/services/watch_party_relays.dart) | included | android, androidTv, fireTv, ios, tvos, macos, windows, linux, webos, tizen | watch-together / source | Requires compatible media available to the participants and the selected connection/relay. The separate HarmonyOS and Roku clients do not inherit this Flutter feature. |

## Evidence boundaries

Effective output dimensions, active codec, frame generation, HDR/Dolby Vision signaling, audio layout and input latency must come from the active receiver or playback session. An unqueried receiver is unknown. A failed receiver probe is unavailable. Neither is a platform-wide promise or a reason to remove its setup route.
