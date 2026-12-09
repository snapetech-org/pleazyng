# Dolby Vision platform buildout and testing handoff

Linux Dolby Vision playback and automatic compatibility recovery stay in the
embedded player. Native Dolby Vision HDMI transport within Pleazyng remains
unimplemented and unqualified; see the
[Linux embedded playback and HDMI status](linux-native-dolby-vision.md).

The 2026-11-09 owner directive enables automatic Dolby Vision/Profile 7 FEL
routing by default in ordinary compatible builds, with compatibility fallback
and persisted explicit Off/manual-conversion overrides. This supersedes the
2026-11-05 default-off behavior. Qualification does not gate inclusion. [Normal-build integration](dv-native-ports.md) records
the rebased Android/Linux/Windows producer, bundled Apple runtime and offline
tools. The dated standalone experiments below retain their historical evidence;
references to unchanged production pins describe those earlier runs.

Updated 2026-11-30. This is the implementation and testing entry point. Read the
[Linux evidence](dv-engine-luna-handoff.md) and [platform research](../plezyng/dolby-vision-platform-research.md)
alongside it. Automatic DV/FEL routing uses the bundled implementation; no system
driver, EDID, kernel module or TV firmware is replaced automatically.

Headless retest on 2026-11-30 used the exact published Linux libmpv artifact
(SHA-256 `6f76a80a3a019f858deca03a8abc859b2e0e8f35db7c2b031cfcadbc61b0ef54`)
on `kspld0` with the RX 9070 XT, surfaceless EGL and 1280x720 RGBA8 readback.
The local Kodi-index P7 FEL sample (SHA-256
`4d8f55cecff8805de8adb375effe46111fbf4f63f90cea86b196ce8d4ce4f440`) rendered
through `opengl-next` with software and VA-API-copy decode. Both logs identify
Profile 7, paired BL/EL frames and `sh_dovi_compose_nlq`. The explicit
`dv-base-layer-only` compatibility retry also rendered in software and
VA-API-copy, and its readback differs from the paired FEL output. The engine
reported multiple Dolby Vision RPUs in some access units and skipped the
previous RPU; this run confirms rendered engine output but does not qualify
frame-accurate RPU association. Do not infer reference-correct FEL pixels from
these captures.

Synthetic Profile 8.1 (PQ, compatibility ID 1) and properly signaled Profile
8.4 (HLG, compatibility ID 4) RPU/control pairs rendered through the same
engine in software. The RPU and no-RPU/control captures differ. This confirms
the local RPU paths are active, not reference accuracy. The B3 synthetic
frame-marker fixture did not produce a captured frame in the headless smoke
harness; its log ended with `Video: no video`, so no new frame-by-frame
marker claim is made. Current Flutter compatibility/playback/routing,
decoder-capability, native-bridge, settings and stats tests passed (178 tests);
the Dolby experiment suite passed 121 tests and the standalone Linux render API
selection/fallback-gate test passed.

No Android emulator or Apple simulator was available on `kspld0`. A Tizen
emulator was active under another task and was left untouched. Cross-platform
Flutter contract tests ran, but no platform emulator playback is claimed.
These offscreen captures do not exercise the Pleazyng Wayland window, physical
HDR signaling/display output, continuous app playback, reference pixels or
zero-copy decode. Full run logs and captures are retained under
`/mnt/disks/scratch/task-scratch/pleazyng-dv-profile-playback-20261130/`;
the local sample itself must not be committed or published.

The entries below separate current normal-build routing from run-specific
qualification evidence. Current runner selection follows root `AGENTS.md`:
public GitHub-hosted runners handle all compatible CI. Device qualification is
manual. Private JIT is limited to requested Apple signing and the documented
webOS storage overflow.

## What is implemented

Every versioned Flutter client uses the shared playback resolver for Dolby
Vision compatibility recovery. When the selected source needs a server
rendition, the resolver requests HDR first and accepts it only when the HLS
master declares PQ or HLG and has no Dolby Vision codec signaling. A refused
or unverified HDR rendition is stopped and retried as SDR. Platform-specific
decoder and renderer gates decide whether the app first attempts native Dolby
Vision, a bundled FEL route, or a compatible base layer; unrelated audio,
network and generic startup errors do not trigger this video recovery.

| Platform/path | Implementation in this repository | Qualification boundary |
| --- | --- | --- |
| Linux app | Normal Linux packages include the locked FEL-capable libmpv and offline HDR10/SDR export tools. The default-on Playback preference requests `opengl-next`; if render-context creation fails and compatibility fallback is enabled, the app retries `opengl` once and reports the renderer actually selected. The locked engine auto-pairs P7 BL/EL; P8.1, P8.2 and P8.4 retain compatible HDR10, SDR and HLG base-layer playback when HEVC decode is available. The locked renderer also consumes P8.1 and properly signaled P8.4 RPUs locally. | Synthetic P7 MEL and FEL pairing, P8.1 RPU, and P8.4 RPU effects are confirmed through the exact published Linux engine; independent reference accuracy and live Pleazyng Wayland/HDR presentation remain open. P8.2 RPU reshaping and zero-copy remain unqualified. Selected synthetic P7 B-frame captures match their B=0 controls in software and VA-API-copy, but hardware RPU/frame association through continuous playback and seeking remains unqualified. |
| macOS, iOS, tvOS | Normal Apple packages include the bundled PlezyNGDVRuntime.framework. Profile 7 negotiation requires the native probe to confirm the framework and supported OS floor before keeping the original stream; otherwise it requests HDR first and SDR only if HDR cannot be produced. The default-on preference tries the runtime on macOS 15 and iOS/tvOS 18; a load or initialization failure retains ordinary MPV playback. The optional AVPlayer backend keeps eligible single-layer DV titles in Apple's decoder and renderer. tvOS requests the asset's display mode when Match Content is enabled. | The Apple mode/profile report and successful engine initialization do not certify displayed pixels. Physical output and FEL image accuracy remain unqualified. |
| Offline companion | Pinned FelBaker builder patches its VapourSynth output key and builds a tested RGB48 pipeline. A 48-frame generated P7 sample changed all 2,073,600 designed residual-patch pixels; both HDR10/PQ HEVC and SDR/BT.709 H.264 outputs encoded and passed `ffprobe` frame/color-tag checks. | These lossy files are derived compatibility versions, not native DV. FelBaker is a comparison implementation, not an independent Dolby reference; real-clip and playback-device checks remain open. |
| Android | The checksum-pinned normal AAR contains `plezyng-dv-fel-v1`, paired FFmpeg headers, and all four declared ABIs. Android MPV attempts P7 FEL by default only when that engine identity is present and the enhancement-layer filter is accepted. Otherwise it retains the native decoder or compatible base-layer route. A typed video-chain initialization failure or explicit fatal P7 pairing error tries a compatible HDR base layer or verified HDR rendition before SDR, including after the first frame; generic audio and network errors cannot. ExoPlayer remains on its platform decoder path. | The MediaCodec profile list is not a per-source pixel test. The API 36 x86_64 emulator comparison uses synthetic media and does not qualify real-device playback, reference pixels or physical Dolby Vision output. CoreELEC S5 remains a separate vendor/kernel project. |
| webOS | Default-on experimental Profile 7 playback sends the original HEVC access units through LG's native NDL video plane, without using the webOS set-level DV Boolean or absent profile telemetry as a profile gate. If NDL cannot start or rejects the stream, Pleazyng requests a verified server HDR rendition, then server SDR as the final recovery tier. The regular LG player has no per-open control to strip a P7 enhancement layer, so reopening the original stream is not counted as HDR fallback. | Tests verify Profile 7 route eligibility without profile telemetry, require a compatibility rendition when an enhancement layer is present or its state is unknown, and keep explicit HDR attempts from silently downgrading. NDL's playing event confirms pipeline state only; it does not prove a displayed Dolby Vision frame or FEL residual composition, which require device playback. |
| Windows | Ordinary app builds use the locked Windows libmpv from the rebased producer. The default-on per-file hook requires the loaded `plezyng-dv-fel-v1` engine identity before requesting software decoding and the FEL filter for P7; without that identity, or if the hook, decoder override, or filter is unavailable, it preserves the existing route and logs the fallback. | FEL filter acceptance is not proof of EL pixels. The Media Foundation backend has no verified source Dolby Vision metadata path through Windows' certified display mode. D3D11 rendering, independent pixels and device output remain unqualified. |
| Samsung Tizen | The normal TV build uses Samsung's media plane and package-specific codec profile. It has no app-side FEL engine or confirmed Dolby Vision output contract; profile 7 stays on a verified compatible base layer only when the source and Samsung decoder profile allow it. | Otherwise the shared resolver requests server HDR and validates its HLS range before trying SDR. Device-specific HDR and Dolby Vision output remain unqualified. |

### Native output and fallback by platform

| Platform | Evidence used to select native Dolby Vision | Compatibility route |
| --- | --- | --- |
| Linux embedded player | No internal native Dolby Vision HDMI transport is implemented or qualified. The former external CB1/Kodi session is removed. Local DV/FEL rendering and HDMI signaling remain separate capabilities. | Embedded rendering can reshape eligible inputs into HDR or SDR. Failed eligible routes use a known compatible base layer or verified server HDR rendition, then SDR, within the existing player. |
| Android and Android TV | Media3 consults the advertised MediaCodec profile for P4, P5, P7, P8, P9 and P10. The active display mode guides P7 conversion, and the log records the selected track format and decoder. | Each open gets a fresh P7 decision. For HDR conversion, the selected source's PQ, HLG or DV format is compared with the current display's advertised formats. P5 hardware decoding can still deliver compatible color on PQ-capable displays. |
| macOS, iOS and tvOS | AVPlayer can try P5, P8.1 and P8.4 in supported containers under the applicable platform probe. The tvOS mpv route can request a display format matching its P5 or P8 output. | tvOS uses the decoded transfer for SDR and HDR matching. BT.2020 gamut alone cannot select HDR10. P7 recovery can use a compatible base or the bundled reconstruction path. |
| LG webOS | Identified Profile 7 selects LG NDL with the original HEVC access units, regardless of the coarse DV capability flag. | For online playback, an NDL startup/open failure requests verified server HDR, then server SDR. The regular LG player cannot force a layered or unknown-layer P7 source to HDR10. Offline playback fails if no compatible local route is available. NDL acceptance is not a report of panel DV/FEL composition. |
| Windows and Samsung Tizen | Windows MPV packages include the paired FEL engine and can attempt Profile 7 reconstruction. Windows Media Foundation and Samsung/Tizen system paths have no confirmed native DV output contract. | A typed MPV video-route failure enters shared recovery. Known HDR10, HLG or SDR base layers can stay local; otherwise the server route verifies HDR first and SDR is the final fallback. Tizen uses known compatible base layers or the same verified server HDR/SDR path. |
| HarmonyOS NEXT | The native AVPlayer requests an HDR rendition when the active panel reports a suitable format. The current client has no exact Dolby Vision profile probe. | Adaptive HLS can retry with HDR preference off after a startup format refusal. The stand-alone client currently uses direct server playback. |

HarmonyOS NEXT is a separate Stage client rather than a versioned Flutter
release artifact, so it does not inherit the Flutter resolver described above.
Its current library route is direct-play-only; the adaptive HLS preference
retry does not provide server-side HDR compatibility negotiation for a direct
Dolby Vision file. Roku source in this repository is also a candidate client,
not a versioned or advertised Pleazyng target. Neither client is claimed to
have the shared Profile 7/FEL recovery contract until it has its own
format-aware negotiation and validation.

Dolby's [profile and compatibility table](https://ott.dolby.com/OnDelKits/Dolby_Vision_Online_Delivery_Kit/v1/Documentation/Specs/Visio_Profiles/help_files/topics/c_dovi_profiles.html)
defines P9 SDR, P10.1 HDR10 and P10.4 HLG as different codec families, and
P20.4 has an HLG-compatible HEVC base. P20 can also contain spatial MV-HEVC.
The base-layer route is a local compatibility attempt for an onboard decoder
that accepts the HEVC source. Native spatial playback requires its own
platform path, as in [Apple's visionOS HLS specification](https://developer.apple.com/streaming/hls-authoring-specification-for-apple-devices.html).
The profile table gives P10 IDs 0, 1 and 4. An ID of 2 on P10 provides no
fallback evidence. Legacy P8 ID 2 behavior remains available for existing media.

DRM connector states, Android display capabilities and
[Apple display criteria](https://developer.apple.com/documentation/avfoundation/avdisplaycriteria)
record different stages of output selection. TV mode, HDMI packets and
reference pixels need device measurements.

The 2026-11-30 headless retest used the checksum-pinned Linux x86_64 libmpv
asset `libmpv-linux-8bc10aff8484-x86_64.tar.zst` with Mesa llvmpipe and
`opengl-next`. It rendered authored HEVC Main 10 inputs with PQ, HLG and
BT.2020 SDR transfers. An authored Profile 8.1 MP4 with a valid Dolby
configuration record and an MIT-licensed `dovi_tool` test RPU also rendered.
Its 1280×720 RGB8 readback changed when the RPU was active. With the
base-layer option and metadata filter enabled, that readback matched the
same authored HEVC base without the RPU byte for byte.

### Linux local Profile 7 and Profile 8 render tests

| Source | Local route on desktop Linux | Qualification |
| --- | --- | --- |
| P7 MEL/FEL, compatibility ID 6 | Direct HEVC decode; the locked libmpv detects the dependent EL and automatically installs its paired-frame graph in the default-on `opengl-next` path. Required pairing is fail-closed if the EL or metadata cannot be paired. On a typed local video failure, Pleazyng retries through the identified HDR10 base layer, then verified server HDR, before any SDR route. | MEL and FEL paired routes both rendered on the exact published engine. FEL residual pixels and selected B-frame identity checks are confirmed. MEL qualification currently covers a synthetic 24-frame neutral-EL fixture and successful paired software/VA-API-copy and BL-only retry renders, not frame-by-frame MEL reference accuracy, authored sources, continuous playback, seeks or display output. |
| P8.1, ID 1 | Direct HDR10-compatible HEVC base-layer decode; the locked renderer also consumes the RPU locally. | Properly signaled synthetic Profile 8, ID 1 RPU effect is confirmed on the exact published engine using software and VA-API-copy. Reference accuracy and final HDR output remain unqualified. |
| Legacy P8.2, ID 2 | Direct SDR-compatible HEVC base-layer decode. | Compatibility behavior only: SDR base playback stays local; RPU reshaping is not claimed or qualified. Dolby’s current public table lists Profile 8 with IDs 1 and 4, and assigns SDR ID 2 to Profile 9. |
| P8.4, ID 4 | Direct HLG-compatible HEVC base-layer decode; the locked renderer consumes the RPU locally when present. | A properly signaled synthetic P8.4 RPU changes exact published-engine output with software and VA-API-copy decode. This confirms the local RPU path, not correct reshaping or Dolby-reference accuracy. |
| P5, P9, P10, P20, unknown or inconsistent profile/compatibility data | No generic direct route inferred by this matrix. Use an explicitly supported local native route, a backend's verified SDR encode path, or stop with an unsupported-source error. | No additional local transform is claimed. |

The P8 base-layer decision is a codec/container capability gate; for P8.1 and
P8.4, the locked renderer also consumes RPUs locally. No server video conversion is requested for
known compatible P8.1/8.4 base layers, or legacy P8.2 ID 2 SDR base playback, when active HEVC decoding is
available. The current [Dolby Vision public profile table](https://ott.dolby.com/OnDelKits/Dolby_Vision_Online_Delivery_Kit/v1/Documentation/Specs/Visio_Profiles/help_files/topics/c_dovi_profiles_public.html) lists Profile 8 compatibility IDs 1 and 4; ID 2 is specified as SDR under Profile 9. We retain the P8.2 route solely as legacy compatibility behavior for existing media, and do not claim Profile 8 ID 2 RPU reshaping. P7's paired engine is independent of an application-injected filter
hook. Linux playback remains in the embedded `opengl-next` renderer and its
compatibility routes. The removed external CB1/Kodi handoff does not establish
native HDMI support inside Pleazyng; that transport remains unimplemented and
unqualified.

The P7 compatibility retry needs two coordinated steps. A generic
`format=dolbyvision=no` filter by itself runs before the fail-closed pairer; the
pairer then reports that matched BL/EL frames lack usable DV metadata and emits
no frame. The native `dv-base-layer-only` option first omits the EL stream from
the output graph, then the named format filter restores the BL's original
HDR10-compatible color signaling and static mastering/content-light metadata.
Profile 7 RPU metadata is intentionally not applied on this compatibility
retry. The exact normal Linux engine artifact must expose the native option;
unknown-option errors leave the typed server fallback in control.

The supplied Pleazyng log for *For All Mankind* S5E10 shows Plex returned a
transcode decision allowing conversion, then Pleazyng rejected the rendition
because its HLS output was not verified as SDR. The captured excerpt does not
include the complete manifest or source compatibility ID, so it cannot
establish whether Plex produced HDR, SDR or Dolby Vision signaling. The client
now tries a declared, non-Dolby HDR rendition first and only then requests SDR.

### Linux Profile 7 automatic FEL graph evidence (2026-11-29)

The exact x86_64 libmpv binary selected by `mpv-build.lock.json`
(`953e62e3649155cd7d66f17c53b18d1a654fafbaf38c549842eac8323ff33f6c`)
was exercised through embedded `MPV_RENDER_API_TYPE_OPENGL_NEXT` with the
repository's synthetic P7 FEL clip and an AMD Radeon RX 9070 XT. The
unmodified `real_clip_smoke.c` harness did not inject a video filter or request
EL pairing from the app. The engine detected the P7 splitter, installed
`[el_pair]`, and ran `sh_dovi_compose_nlq` automatically.

The designed neutral and residual sections were captured at 0.667333 s and
1.418083 s into a 1280×720 RGBA8 readback. The center 640×360 region changed
all 230,400 pixels (mean absolute channel delta 16.1628); outside-region mean
delta was 0.00511. Both captures had zero pending-RPU replacement warnings,
and the explicit FEL-on harness produced identical residual output. This is
synthetic EL-dependent pixel-path evidence, not Dolby-reference accuracy.

No mastered source, frame-identity proof through reordering/seeking, live
Pleazyng Wayland video plane, 10-bit HDR signaling or physical output has been
qualified. Evidence is retained at
`/home/keith/Documents/qa/pleazyng-dv-linux-20261129/p7-auto-verify/`.

### Linux Profile 7 MEL and published Profile 8 retest (2026-11-30)

The exact published Linux x86_64 libmpv artifact was retested, not a locally
rebuilt substitute: producer manifest revision
`262231e0de8a9f9570ee2a825ae6f3fb44e71f04`, asset
`libmpv-linux-8bc10aff8484-x86_64.tar.zst`, archive SHA-256
`2df4351e0f41753d80a56c7e4ea798c73e7f1ff2f2cf434af9d8dbb1ddab0ff8`, and
embedded libmpv SHA-256
`6f76a80a3a019f858deca03a8abc859b2e0e8f35db7c2b031cfcadbc61b0ef54`. The
renderer was the embedded `MPV_RENDER_API_TYPE_OPENGL_NEXT` path on an AMD
Radeon RX 9070 XT, with SDR RGBA8 offscreen readback.

A new 24-frame P7 MEL fixture was generated from authored lossless BL and
neutral EL video plus the pinned MIT `dovi_tool` test RPU converted to MEL.
`dovi_tool info` classified the RPU as Profile 7 MEL; the MP4 DOVI record
declares RPU, EL and BL present. Independent decode of all 24 EL frames found
the center luma code exactly 512 throughout. The published engine opened both
the 3840x2160 BL and 1920x1080 EL, installed `[el_pair]`, and produced captures
with software and AMD VA-API-copy decode. The same fixture also rendered with
`dv-base-layer-only=yes` and the named `format=dolbyvision=no` compatibility
filter, with no EL pairer. This establishes the MEL route and local base-layer
retry at the render-path level; the fixture has no per-frame visual IDs, so it
does not qualify MEL frame identity or picture accuracy.

A second 48-frame P7 MEL fixture enabled six-bit BL-only frame markers and
three B-frames. On the exact package, the paired route rendered markers 0–47 in
presentation order under software and VA-API-copy decode, with the `[el_pair]`
graph active. The native BL-only compatibility route also rendered markers
0–47 in order under both decode modes. The MEL EL stayed neutral by design, so
these checks prove BL frame order through each graph, not pixel-accurate MEL
composition or independent EL/RPU association. The hardware mode was
VA-API-copy, not zero-copy. Marker verification reports and all four frame
sets remain beside the fixture in the retained task scratch directory.

P8.1 was retested with a correctly signaled `dvh1` Profile 8, compatibility
ID 1 sample entry and an otherwise identical RPU-stripped control. The earlier
2026-11-29 P8.1 files lacked a Dolby Vision configuration record; their
captures remain historical exploratory evidence and are superseded for
profile-qualified P8.1 claims by these fixtures. On the exact published
engine, RPU-on versus control differed by mean absolute 23.3669 RGB codes
(maximum 55; all 2,764,800 RGB channels changed). P8.1 software and
VA-API-copy captures were byte-identical for both RPU and control inputs.

The correctly signaled P8.4 pair was also rerun on this exact artifact: RPU-on
versus HLG-only control differed by mean absolute 3.5246 RGB codes (maximum 24;
2,559,814 of 2,764,800 channels changed), and software and VA-API-copy output
matched byte-for-byte. These comparisons show that the RPU path affects local
rendered pixels; they do not establish correct Dolby-reference reconstruction.
VA-API-copy is hardware decode followed by system-memory transfer, not
zero-copy. Neither profile has qualified a real mastered source, sustained
playback/seeking, Pleazyng's live Wayland video plane, 10-bit HDR output
signaling or physical HDR display output.

Fixtures, exact-package logs, PPM captures, and hashes are retained under
`/mnt/disks/scratch/task-scratch/pleazyng-dv-linux-frame-step-20261130/`.
The proper P8.1 fixtures are `p8-published-retest/synthetic-p81-profile8-id1.mp4`
and `synthetic-p81-profile8-id1-no-rpu.mp4`; the P7 MEL fixture is
`synthetic-p7-mel-24/synthetic-p7-mel-mp4box.mp4`.

### Linux Profile 7 local base-layer retry (2026-11-29)

The fail-closed engine rejected an application `format=dolbyvision=no` base
layer filter because it strips metadata before the P7 pairer. The pinned
`libmpv` emitted `Matched BL/EL frames lack usable Dolby Vision metadata` and
no frame when that filter was applied. A source-built native option now
switches the P7 output graph to BL-only before pairing while preserving the
Dolby Vision base-frame metadata.

The source-built engine selected the P7 splitter for the marked 48-frame B=3
fixture. With `dv-base-layer-only=yes`, the render log had no `[el_pair]`, and
the six authored BL marker bits decoded in presentation order as IDs 0 through
47. The default paired control installed `[el_pair]`; at 1.5015 s, the paired
and BL-only RGBA8 readbacks differed by mean absolute 4.027 RGB codes, with
694,186 of 2,764,800 channel values changed (maximum 19). That source-built
test rendered the base frame through its RPU path; production libplacebo
intentionally refuses a FEL RPU without an EL. The compatibility retry strips
RPU mapping after disabling EL pairing and renders the direct 3840×2160
10-bit HEVC base layer as HDR10-compatible BT.2020/PQ with static metadata.

This route was verified against the published Linux x86_64 package in
`mpv-build.lock.json`: producer manifest revision
`262231e0de8a9f9570ee2a825ae6f3fb44e71f04`, asset
`libmpv-linux-8bc10aff8484-x86_64.tar.zst`, SHA-256
`2df4351e0f41753d80a56c7e4ea798c73e7f1ff2f2cf434af9d8dbb1ddab0ff8`. The
embedded render helper set the native option and named metadata filter before
opening the fixture. All 48 authored BL markers rendered in presentation
order as IDs 0 through 47 with both software decode and AMD VA-API-copy decode;
neither route paired an EL. A one-frame readback also succeeded through the
same HDR10-compatible path. This verifies the exact published engine package
and the app's pre-open configuration pattern; it does not qualify app UI
presentation, mastered-source color accuracy, zero-copy HDR signaling or
physical display output.

This is a test build of the pinned mpv source plus the FEL patch series, linked
to host FFmpeg 63.24.100 and libplacebo 7.387.0 to keep build/runtime ABI
consistent. The published-package captures and logs are in the task scratch
directory
`/mnt/disks/scratch/task-scratch/pleazyng-dv-linux-frame-step-20261130/`.

**Upstream test data:** The synthetic RPU vector is the MIT-licensed
[`dovi_tool` `fel_orig.bin` test vector](https://github.com/quietvoid/dovi_tool/blob/ef85991cfc31e26bc3ffed76364965f29f9fd281/assets/tests/fel_orig.bin).
It provides test metadata only; this task adapts no upstream playback code or
proposal. See [`UPSTREAM_ATTRIBUTION.md`](../../UPSTREAM_ATTRIBUTION.md).

### Linux Profile 8.1 RPU evidence (2026-11-29)

The same locked Linux libmpv and libplacebo 7.387.0 rendered a synthetic P8.1
stream and a control with only its HEVC type-62 RPU NALs removed. On the RX
9070 XT, the RPU-present and stripped output differed by mean absolute 23.3669
RGB codes (maximum 55); every channel differed. Software decoding and VA-API
`vaapi-copy` produced byte-identical captures for both inputs, with no pending
RPU replacement warning. This confirms local RPU flow and effect, not accurate
Dolby color reconstruction. The test-vector provenance and raw captures are
recorded in the QA directory above.

### Linux Profile 8.4 local RPU evidence (2026-11-29)

A deterministic 48-frame synthetic HLG base was paired with an RPU generated
as Profile 8.4 using quietvoid `dovi_tool` 2.3.2. The MP4 sample entry is
`dvhe`; `ffprobe` reads a Dolby Vision configuration record with profile 8,
level 6, RPU present, EL absent, BL present, and compatibility ID 4. The RPU
metadata identifies Profile 8, CM v4.0. The base-only and RPU-injected HEVC
decode to 48 frames with identical per-frame decoded hashes, so injection did
not change the base picture.

The exact locked Linux x86_64 libmpv
(`953e62e3649155cd7d66f17c53b18d1a654fafbaf38c549842eac8323ff33f6c`)
rendered the sample through embedded `MPV_RENDER_API_TYPE_OPENGL_NEXT`. With
software decode and VA-API `vaapi-copy`, mpv classified the RPU stream as
`dolbyvision/bt.2020/pq` and the HLG-only control as `bt.2020/hlg`. RPU-on
versus HLG-only SDR captures differed by mean absolute 3.5237 RGB codes
(maximum 24; 2,559,401 of 2,764,800 channel samples changed). Software and
VA-API captures were byte-identical for each input. No pending-RPU replacement
warning appeared.

This confirms that a correctly signaled synthetic P8.4 RPU reaches and affects
the locked renderer locally, with matching output for these two decode modes.
It does not establish reference accuracy, intended CM4.0 reshaping, authored
source correctness, B-frame RPU/frame association, zero-copy operation,
10-bit/HDR output signaling, live Pleazyng Wayland presentation or physical
display behavior. The test uses a no-B-frame synthetic pattern and SDR RGBA8
readback. P8.4 remains eligible for direct local playback without server
conversion when the HEVC base and active engine are available; final Dolby
Vision picture accuracy/output is still unqualified.

Full fixture provenance, hashes, `ffprobe` data, frame hashes, renderer logs
and captures are retained in
`/home/keith/Documents/qa/pleazyng-dv-linux-20261129/p84-valid-signaled/`.
An earlier B-frame fixture with incorrect raw-stream timestamp conversion
decoded only 44 of 48 frames and was discarded as invalid test data; its
construction logs remain labeled in `p84-timestamp-failure/`. The initial
untagged exploratory fixture is retained separately in `p84-exploratory/` and
is superseded by this correctly signaled sample.

### Linux Profile 7 B-frame render spot checks (2026-11-29)

A second valid synthetic P7 FEL fixture was generated with three HEVC
B-frames, 48 unique presentation timestamps, monotonic decode timestamps and
one RPU in each access unit and video packet. Its authored residual pattern
changes at frame 24. The MP4 SHA-256 is
`5e2a394b2c6a48bddb7cc36b1f23fe5179c9be94d2f41e9284b53830dfae7c11`.

At 0.667333 s and 1.418083 s, the locked renderer produced pixel-identical
captures for the B=3 fixture and the B=0 control using software decode. At
those same selected timestamps, VA-API-copy output matched software output.
The residual patch affected all 230,400 center-region pixels (mean absolute
channel delta 16.1628); the outside-region mean delta was 0.00511. These are
useful reordering and EL-effect spot checks on an AMD Radeon RX 9070 XT, not a
continuous playback or presentation-order qualification.

The surfaceless capture helper is not refresh-synchronized: it misses startup
frames and can skip or mislabel frames during VA-API playback. Its full-frame
sweeps therefore do not establish frame identity and are excluded as
qualification. A separate midstream single-frame VA-API probe emitted three
pending-RPU replacement warnings. Continuous playback from frame zero did
not emit those warnings in its log, but neither result establishes correct
hardware RPU association through arbitrary seeks or the live Pleazyng Wayland
surface. These routes remain open for a presentation-synchronized test.
Evidence, including the fixture, selected captures, manifests and logs, is
retained at
`/home/keith/Documents/qa/pleazyng-dv-linux-20261129/p7-bframes3-spot-check/`.

The synthetic generator now has an opt-in `--frame-markers` mode that writes
the same six-bit frame index into separate BL and EL luma patches. A new
readback verifier checks marker identity in every captured frame. A 48-frame
Profile 7 FEL fixture with three B-frames rendered through the software GLES
`opengl-next` path and the AMD VA-API-copy/GPU path with both markers in
presentation order (frames 0 through 47); the B3 VA-API-copy log used both
layers and reported no RPU replacement warnings. A zero-B-frame fixture also
passed all 48 marker checks through software GLES after the capture helper was
made to wait for a new PRESENT frame. These authored markers establish
synthetic BL/EL association through those specific render paths, not film
correctness or Dolby-reference pixels.

The earlier B0 VA-API and B0 software captures are invalid for identity checks:
they duplicated frame 0 (the VA-API set also skipped frame 2). The corrected
software B0 run passes. A corrected B3 software rerun failed before capture
because the surfaceless EGL context could not be created, so that control is
still pending. This capture harness issue does not establish a playback defect.
The test and capture helper are checked in; retained detailed evidence is
archived at `/home/keith/Documents/qa/pleazyng-dv-linux-20261130-frame-identity/`.

### Linux Profile 7 B-frame playback retest (2026-11-30)

The exact published Linux engine was retested against the retained 48-frame
B=3 marker fixture. The helper initially reported zero captures because its
requested per-run output directory had not been created; it requires that
directory to exist before startup. After creating it, paused frame stepping
captured all 48 frames under software decode and AMD VA-API-copy decode. Both
marker reports identify BL and EL frames 0–47 in presentation order with
matching layer IDs, and both logs show `[el_pair]` with zero pending-RPU
replacement warnings. This supersedes the earlier pending software control for
this exact path while retaining the older warnings as separate seek and
reordered-decode observations.

A continuous-capture diagnostic was also attempted, but the helper received
EOF after only 45 of 48 frames even with frame dropping disabled. That mode is
not a valid full-file identity check and is excluded. It does not invalidate
the paused frame-step results, and it does not explain the warnings recorded
by earlier midstream probes. The pinned FFmpeg warning means an RPU buffer was
still pending when another packet's RPU was read; these tests do not trace the
RPU through decoder packet, decoded frame and displayed frame, so the warning's
effect on RPU/frame association remains unresolved.

Reports, complete logs, and helper diagnostics are retained under
`/mnt/disks/scratch/task-scratch/pleazyng-dv-rpu-marker-20261130/`.

### Apple AVPlayer qualification

Under **Settings → Playback → Player**, select **AVPlayer**. The app checks
HDR playback eligibility and the relevant codec before negotiating each source.
The native route accepts single-layer P5, P8.1 and P8.4 in MP4, M4V and
MOV, subject to device and OS support. P8.1 is enabled on tvOS and the
27 generation of iOS/iPadOS and macOS. The AVPlayer route does not request
Matroska remuxing or Profile 7 enhancement-layer processing. Apple's
[HLS update](https://developer.apple.com/streaming/Whats-new-HLS.pdf)
documents the P8.1 availability and [TN3145](https://developer.apple.com/documentation/technotes/tn3145-hdr-video-metadata)
documents P8.4 packaging.

When VideoToolbox explicitly rejects the video decoder or format during
playback, the app can request its bounded server compatibility retry.

The playback settings expose **Disable Dolby Vision** for AVPlayer and the LG
native player as well as mpv and ExoPlayer. Where the native player cannot
suppress DV for an original, the app requests a compatible server rendition.
An LG device that explicitly reports no DV support can keep its eligible
base layer.

On Apple TV 4K, test with 4K SDR as the home-screen format and **Match Dynamic
Range** enabled. Play known P5/P8.1/P8.4 and SDR controls in succession and
check the TV's detected mode on start, episode change and exit. A Dolby Vision
badge while the home screen already runs in Dolby Vision does not establish
source-triggered switching. Repeat with HDR10-only output to check the
compatible base-layer and server paths. On iPhone, iPad and Mac, use appropriate
HDR hardware and compare against the same file played with Apple's player.

Online VOD playback uses a profile-aware compatibility policy before a local
decoder sees the source. Android MPV, Windows, Linux and supported Apple OS
versions attempt their bundled P7 implementation by default; native platform
routes remain available where that implementation is absent or unsuitable.
Identified profiles without a compatible local path request a server HDR
rendition when the backend has a known route, then verified SDR if HDR is
refused or unavailable; unknown or incompatible profiles fail before the
original DV stream opens. A downloaded DV source with no
matching local profile also yields to the server; offline-only playback fails
clearly when no compatible local route is reported. Live TV is unchanged. A
typed video-chain initialization failure or one of the paired FEL filter's
explicit fatal pairing errors gets one bounded server retry. Generic open
timeouts, audio errors, HTTP failures and permission errors do not trigger this
retry.

The server route is profile- and backend-specific. Jellyfin's documented
Dolby Vision to SDR path accepts Profiles 5 and 8; Profile 7 is accepted only
with its HDR10-compatible base layer. Plex HDR tone mapping accepts
HDR10-compatible P7/P8.1. Emby uses the same known HDR10 base-layer routes,
while Profile 5 is refused because stable P5 conversion remains unverified and
users have reported green/magenta transcodes.
An identified SDR-compatible base layer, such as legacy P8.2 or P9,
can be re-encoded to SDR by any of the three backends using the SDR picture
directly. Unknown profiles and incompatible layers
still fail before the original stream opens if no eligible local path exists.

Android's Media3 player can attempt original Profiles 4, 9 and 10 when the
device reports the matching Dolby Vision decoder profile. These additional
capabilities are scoped to ExoPlayer. The mpv route keeps its own decoder
coverage and base-layer policy. Device output for these additional profiles
still needs qualification.

The Linux embedded player uses local Profile 5 reshaping when its initialized
render API reports `opengl-next`. A missing renderer report or a fallback to
legacy OpenGL leaves server negotiation in control. Disabling native Dolby
Vision can keep `opengl-next` available for reshaping, while compatible sources
are opened in base-layer mode. This is a software rendering route with no
requirement for a Dolby Vision display.

Jellyfin/Emby receive a `VideoRangeType=HDR10|HLG` output constraint before
SDR. Plex is forced to encode video; its current decision request carries no
range constraint, so Pleazy verifies what Plex actually returns. Before
opening a forced DV rendition, Pleazy reads the HLS master and requires every
variant to declare the requested PQ, HLG or SDR range (an entirely untagged
master is accepted as SDR only). It checks normal and I-frame variants,
requires a playable variant URI and rejects mixed, malformed, unknown-range
or Dolby Vision codec signaling. This combines source/backend support, a
forced video encode and output signaling, but it still cannot inspect the server's
configured GPU/driver or prove the decoded pixels are correct. Real server
transcodes, source-reference pixels, platform playback and visible output
remain qualification gates.

`tools/dv-engine/route_policy.py` is a tested adapter contract and standalone
selector, **not yet the app-wide playback arbiter**. It accepts an inspected source
and exact device/driver/display/engine capabilities, rejects stale and failed
adapters, never stalls on an unfinished companion, and distinguishes `reconstructed`,
`derived`, `discarded`, `experimental_unverified` and `unknown`. Five independent
evidence flags are required for qualified FEL; physical DV output is separate.
`strict-fel` refuses unqualified fallback. P5 cannot use plain base-layer or P7→8.1
conversion. Reports are bounded to 1 MiB and adapter counts to 64.

## Android experimental AAR Surface comparison

The experimental AAR was built from exact mpv
`99b4c12cccb4d8d3f72b41944cb6c640e2156650`, FFmpeg
`246d0da2c1b1f1924c9ba3b585a1ff3582d0e3f1`, and libplacebo
`275f7dea27924cdd34ab2e6c20e448b6bc4fab65` pins. All four Android ABIs built.
The AAR SHA-256 is
`01c1b7ca0828ae45ad76069df41550a422883d5dec5ae38e26db0aa4c59893f1`.

`MpvPlayerDeviceTest.profile7FelFilterChangesResidualPatchPixelsThroughGpuNext`
ran on the API 36 x86_64 emulator against the generated synthetic clip
(`c25ea18f2933bd7d381b0830bbe68cde3d887ffac27256fa960d59660d9c9af9`). It
read the rendered Android `Surface` with PixelCopy and compared the same clip
with `format=enhancement-layer=yes` against an explicit
`format=enhancement-layer=no` control. At 1280×720, center-patch mean absolute
RGB delta was 16.4226; the outside control delta was 0.06665; all 57,600 pixels
in the authored center patch changed by more than two RGB codes. The complete
instrumentation class passed 4/4 tests. The Gradle log is
`/tmp/plezy-dv-platforms-build-20261026/evidence/android-p7-pixel-test-explicit-control.log`.

This proves that authored EL data affects pixels through this experimental
Android mpv graph and Surface on one emulator. The EL was deliberately
synthetic, not derived from a mastered source, so the comparison is not a
Dolby-reference accuracy check. The test ran in the mpv Android library, not in
the Plezy UI; it does not qualify a physical Android device, hardware decoder,
display output, or Dolby Vision signaling. This is evidence from the 2026-10-26
experimental checkpoint, before the normal producer artifact was rebased.

On 2026-10-26, the complete Plezy debug APK also built against this AAR through
the local Gradle override below. The APK SHA-256 is
`73e41f76a58e1d2316f1639f34284ca80bda8ee6c7f9849903fe83e7a9c25125`; its
arm64-v8a and x86_64 `libmpv.so` hashes match the input AAR. The Flutter
Dart-side settings/route suite passed 41 tests, and Android's targeted
`GpuVoPolicyTest` and `MpvPlayerPluginTest` JVM classes passed. No Android device
or emulator was connected, so this is app packaging evidence, not Plezy UI
playback evidence. The APK and logs remain in
`/tmp/plezy-dv-platforms-build-20261026/` on the build host.

The local override below predates normal-build integration and remains useful
for development-only engine experiments. Ordinary releases select the
checksum-pinned Android artifact from `mpv-build.lock.json`; its current AAR
declares `plezyng-dv-fel-v1`, paired FFmpeg headers, and all four Android ABIs.
The normal artifact proves that the engine is packaged, not that device output
or FEL pixels are qualified.

To validate the complete Plezy Android app against a separately built AAR for
development, pass a local path and its SHA-256 to Gradle. The override is
build-local; it does not edit `mpv-build.lock.json` or the normal release input:

```bash
cd android
./gradlew --no-daemon :app:assembleDebug \
  -PplezyExperimentalMpvAar=/absolute/path/to/mpv-android-experimental.aar \
  -PplezyExperimentalMpvAarSha256=<64-character-sha256>
adb install -r ../build/app/outputs/flutter-apk/app-debug.apk
```

Both Gradle properties are required together. The app then uses the normal
Playback setting to explicitly disable or restore automatic FEL selection. Keep the AAR and APK out of source
control; the override is for local integration testing, not a release path.

See [native FEL ports](dv-native-ports.md) for the Windows engine build, Apple device-SDK build matrix and production patch audit. Android MPV includes the paired FEL path in ordinary builds; ExoPlayer and webOS retain their platform or server compatibility paths without a local BL/EL composer.

## App settings and diagnostics

The playback order is source-aware on every platform: try the platform's
Dolby Vision decoder/renderer first; if that route fails, use a compatible
HDR10 or HLG base layer or a server rendition whose HLS master declares
non-Dolby HDR; only then request an SDR base layer or verified SDR rendition.
The HDR and SDR checks reject Dolby Vision codec signaling in a compatibility
rendition. A display's HDR state is never evidence that the DV route succeeded.
On Linux, P7 FEL is eligible only when both `plezyng-dv-fel-v1` and the active
`opengl-next` render API are reported for that player.

Use **Settings → Playback → Video and display** (the existing settings tiles):

1. **Experimental Dolby Vision** defaults on and requests the best available
   implemented path automatically. Explicit Off remains a persisted override.
   Linux selects `opengl-next` for the next playback initialization and can
   retry `opengl` once if render-context creation fails. Android MPV checks the
   loaded paired-FEL engine identity and accepted filter before forcing P7
   software decoding; without both, it keeps the normal native/base-layer
   route. Windows does the same per-file hook and preserves its current route
   when setup fails. ExoPlayer and native TV backends keep their available
   platform or server compatibility paths. Apple tries the bundled runtime on
   supported OS versions and retains the ordinary player if runtime
   initialization fails.
2. **Compatibility fallback** defaults on and appears when the Linux experiment
   is enabled. It retries `opengl` once if experimental render-context creation
   fails. Separately, fatal P7 pairing errors from the paired `el_pair` filter
   can trigger one server-compatible retry after playback starts. Non-terminal
   unmatched-pair warnings and shader errors without a typed video failure do
   not trigger that retry; none of these routes makes FEL qualified.
3. **Video experiment logging** defaults off and uses the existing player log
   flow for the next playback. It is disabled on webOS. Review exported logs for
   private filenames/URLs before sharing.

The preferences are device-local and excluded from settings export/import; reset
clears them. Changing a renderer preference requires a new playback session.
English plus 33 translated catalogs were updated; four regional catalogs inherit
their parent strings. These new translations are drafts pending native-speaker
review, with generated Dart committed through the normal Slang workflow.

The existing performance overlay adds P7 `BL / EL?` when residual use is unknown
and `BL / EL−` for known Android EL-discarding routes. Windows reports
`Experimental P7 FEL graph (unqualified)` only when the loaded paired-engine
identity, software decode and enhancement-layer filter are all active; an
engine mismatch keeps the route unclaimed and logs the fallback. The overlay
also carries server-reported BL, EL and RPU presence flags from every backend;
these are source flags, separate from the renderer's layer-use verdict. When the
experimental Android P7 FEL filter is active, the route reads “Experimental P7
FEL graph (unqualified)”. Linux queries the synthetic `plezyng-dv-renderer`
property to report the actual selected API/fallback. Neither `reshaped`,
`opengl-next`, an HEVC decoder name nor the source DV profile means FEL is
qualified. No new “full FEL” badge is inferred from those properties.

Automatic server fallback requires a typed video failure on an identified DV
source, an online item, a supported server conversion route and an unused
retry. It tries an HDR10/HLG HLS rendition first, verifies the declared range,
and retries with required SDR output only after the HDR route is refused or
fails validation. It recognizes exact video-chain, video-output, and terminal video decoder
initialization errors plus the three fatal messages emitted by the paired P7
`el_pair` filter. The paired filter signal can recover a session after its
first frame and resumes from the current playback position. Open timeouts,
audio errors, HTTP failures, permissions, recoverable video conversion probes,
unmatched-pair warnings and untyped shader/runtime errors do not trigger the
transcode. Physical output and image accuracy remain unqualified.

At startup, a confirmed Dolby Vision compatibility refusal can retry the same
selection through another player once. This covers an incompatible
offline copy, a server without a known color-safe route, or a server response
that explicitly refuses the encode or returns unsuitable HLS output. The
mpv candidate needs an eligible base layer or a Profile 5 reshaping route.
Android can also retry through ExoPlayer when the device advertises the exact
profile and native Dolby Vision is enabled. Apple and LG can return to their
native player when the display probe and source format admit that route.
Negotiation runs again under the new player's capabilities and retains the
requested version, resume point, track preferences and quality. The saved
player preference still applies to the next playback. Transport failures
retain their original error handling.

Decoder failures during an in-place open use the replacement source's Dolby
Vision flags, including when the backend rejects the open before it can commit
the new session. Recovery carries the replacement version and its requested
position. An already-playing source resumes from its current playhead. The
retry checks the actual engine in use and the connected server's profile
support. A forced video conversion keeps its server route on later same-source
reloads, so the original download cannot intercept the recovery. Forced video
encodes caused by a decoder or dimension limit use the same SDR verification
as other Dolby Vision compatibility encodes. On Linux, a stock mpv core can
use the metadata-stripping filter for a compatible base layer. The packaged
engine also disables its enhancement-layer pairer when that option is present.

## Linux run and evidence

Build/extract the [isolated engine](../../tools/dv-engine/README.md), launch an app
that contains the new selector, enable the switch and start a local test file:

```bash
python3 /path/to/plezyng-dv-experimental/run.py --app /path/to/app/plezy
# Strict qualification override, independent of the stored settings:
python3 /path/to/plezyng-dv-experimental/run.py --app /path/to/app/plezy --render-api opengl-next
```

The launcher no longer forces `opengl-next` in ordinary `--app` mode. An explicit
`--render-api` or `PLEZYNG_EXPERIMENTAL_RENDER_API` override remains strict, even if
the compatibility switch is on. Stop any other app instance first. The bundled
library selection applies only to the launched process. Normal app launch returns
to the production engine. New engine builds also package `bin/plezyng-dv-real-clip`
and its source; old artifacts require compiling the helper as documented.

Luna's checkpoint `552af300eee0754698fb123b5e193428528f1c7f` is carried forward here:
1,454 RPU frames parsed as FEL; `[el_pair]` and `sh_dovi_compose_nlq` executed;
the sample's FEL mark survived embedded rendering and disappeared in a BL-only
control. AMD `vaapi-copy` used both layers and differed from software by at most
one 8-bit output code. Two pending-RPU replacement warnings appeared in the
real-clip hardware log; hardware RPU/frame association remains unqualified.

The evidence archive remains on the tester's machine at
`/home/keith/Documents/plezyng-dv-fel-evidence-20261026/`; `OUTPUTS.md` indexes it
and `SHA256SUMS` verifies it. It was not copied into this repository or independently
rechecked during this buildout. The Kodi sample index does not supply a file-specific
redistribution license: keep that clip local; do not commit it or fetch it in CI.

## Apple experiment

Requirements: Mac with Xcode 27, Python 3.11+, Git and network access for the pinned
sources and their upstream dependencies. Run from the repository root:

```bash
python3 tools/dv-engine/build_adapters.py --component apple --work-dir build/dv-apple --build --test
build/dv-apple/host/.build/debug/PlezyNGDVExperiment
```

Use a **new empty** work directory. The builder verifies upstream Swift dependency
revisions before compiling and rejects resolution drift. It records source pins,
toolchain versions, build status and untested pixel/output claims in
`adapter-report.json`. Upstream tests can skip GPU/media cases; retain the log and
inspect skips. A successful source build does not qualify any device.

Enter a local `file:///...` or HTTPS media URL without embedded credentials.
The standalone research host's **Reconstruct FEL (experimental)** control starts
Off to provide a compatibility control; this does not describe the normal app's
automatic-on default. Enable it before Load, then compare the same clip with it Off. Active route/decoder labels come
from the engine. Test load cancellation, repeated seeks, stop/reload and background
transitions as well as steady playback.

For iOS/tvOS, install XcodeGen, run `xcodegen generate` in `build/dv-apple/host`,
open the generated project, set your development team, and build the iOS or tvOS
target on a real supported device. The checked-in `project.yml` does not contain
signing credentials or ATS exceptions. Simulator compilation is useful but cannot
qualify the device decoder, Metal compositor, EDR or HDMI output.

Aether's dual VideoToolbox/Metal path and undocumented metadata attachments are
upstream experimental code, pinned in `adapters.lock.json`; PlezyNG supplies this
host and build integration. Preserve upstream LGPL notices/source obligations
when redistributing. Review the actual resolved dependency licenses for a release.
Production integration still needs a `MpvPlayerCore` adapter with track/subtitle,
audio, lifecycle, seek and diagnostics parity. Do not swap the release Apple backend
until those contracts pass.

## Offline FEL-derived companion

Build the pinned plugin (Meson, Ninja, Rust and cargo-c required; the workflow
records its selected build-tool versions):

```bash
python3 tools/dv-engine/build_adapters.py --component felbaker --work-dir build/dv-felbaker --build
```

Install a compatible VapourSynth runtime, FFMS2 plugin that preserves Dolby RPU
frame properties, and FFmpeg/ffprobe with zscale, x264 and x265. Supply synchronized
BL and EL elementary HEVC files, retaining original RPU. Use dovi_tool's demux
operation for a single-track interleaved source; a dual-track source needs the
correct two tracks extracted. Verify frame counts and original rational frame
rate. Do **not** use a P7→8.1 converter or strip RPU as preparation.

For a generated single-track P7 fixture, run `generate_synthetic_p7.py` first,
then validate the actual FFMS2/FelBaker graph before encoding:

```bash
python3 tools/dv-engine/generate_synthetic_p7.py --out-dir build/dv-synthetic-p7
python3 tools/dv-engine/verify_felbaker_synthetic.py \
  --ffms-plugin /plugins/libffms2.so \
  --felbaker-plugin build/dv-felbaker/build/libfelbaker.so \
  --bl build/dv-synthetic-p7/demuxed-base.hevc \
  --el build/dv-synthetic-p7/demuxed-enhancement.hevc \
  --report build/dv-synthetic-p7/felbaker-report.json
```

This verifier reads complete RGB48 planes with their row strides and compares
neutral frame 8 with residual frame 40. The 2026-10-26 run showed a 2392.4089
code mean absolute delta across the authored patch; all 2,073,600 patch pixels
changed by more than two codes, while the outside control mean was 0.000289.
The pinned plugin builder corrects its VapourSynth v4 return map key and records
the patched source hash in `adapter-report.json`.

```bash
python3 tools/dv-engine/companion.py \
  --bl /media/BL.hevc --el /media/EL.hevc \
  --ffms-plugin /plugins/libffms2.so --felbaker-plugin /plugins/libfelbaker.so \
  --vspipe /tools/vspipe --ffmpeg /tools/ffmpeg --ffprobe /tools/ffprobe \
  --fps 24000/1001 --frames 120 --target hdr10 --output /output/trial.mkv
# Repeat the same command with --execute to encode the trial.
```

Without `--execute`, the tool validates inputs and reports hashes; it still runs
ffprobe, but does not run FelBaker or create media. Start with 120 frames. Omit the
frame limit for the whole source. `--target sdr --peak-nits 1000` uses an explicit
peak assumption for Mobius tone mapping. `--audio /media/original.mkv` optionally
transcodes the first audio stream to AAC; it must share the video start time.
Short audio is padded, long audio stops at video EOF. Check sync before using a
whole-feature output; multiple tracks, chapters and subtitles are not copied.

The pipeline checks layer dimensions, codec/pixel format, equal decoded frame
counts, RGB48 output, subprocess exit status and final color tags. It hashes
inputs/tools/plugins, uses argument arrays and generated data rather than shell
interpolation, reaps children after errors/timeouts, writes in a private temporary
directory, refuses an existing output/report, and publishes the result atomically.
It creates no network service and downloads no executable code. A timeout is not
a CPU/memory/disk sandbox: run native media tools under an OS/container resource
limit for untrusted inputs and long encodes. At least 1 GiB free space is checked,
but it is not a maximum-output-size guarantee.

The sidecar always starts with `fel_qualified: false`. A completed encode means
the pipeline ran, not that it matched an independent oracle. The HDR target is
BT.2020/PQ 10-bit HEVC, without preserved DV metadata or fabricated mastering
metadata; the SDR target is BT.709 AVC. Both are lossy. Publish only a personally
validated output as an ordinary optimized/alternate version in Plex/Jellyfin/Emby
or a file source, using the app's existing version-selection flow. There is no
automatic server upload or on-demand companion-file service in this change. The
webOS adapter separately uses each media server's existing playback transcoder
when the selected source is identified as Dolby Vision; that route still needs
color-range and visible-pixel qualification on each server family.

## Validation and Luna's next tasks

Checkpoint for source commit `9c0fb9693ad7b705e737a1829d10bfd70c6ce17e`
([PR #24](https://github.com/snapetech-org/pleazyng/pull/24)):

- [Platform workflow run 40289796275](https://github.com/snapetech-org/pleazyng/actions/runs/40289796275)
  finished **failed**. The 111 targeted Flutter tests, native renderer-selection
  tests, Slang/format freshness, and Linux/Windows/macOS contract jobs passed.
  The workflow was not green.
- Two source jobs failed. FelBaker enabled optional Meson tests that require
  FFMS2, which the job had not installed; the branch now builds with the optional
  upstream tests disabled and tests the generated graph separately. The Apple pin
  check required every optional package even though SwiftPM resolved only the
  selected ffmpegbuild, libdovi, and smbclient dependencies; the branch now
  accepts a valid subset while requiring the core pins and rejecting drift.
- These two corrections had not been rerun when this October 26 snapshot was
  written. The earlier hosted run is historical evidence only and does not
  prove that the overall workflow passed. Run updated CI on public
  GitHub-hosted runners and qualify hardware manually.

## Historical private-JIT route and blockers (checked 2026-10-26)

The following snapshot is historical and no longer describes current workflow
routing. The current Dolby workflows use public GitHub-hosted runners for
compatible checks; do not provision private JIT for these lanes.

A read-only organization API check found these exact routes:

| Lane | Live route | Blocker |
| --- | --- | --- |
| Trusted Linux jobs | PlezyNG is selected in `ng-shared-main-jit` (group 10). The live allowlist contains only `build.yml@refs/heads/main`. | `dv-platforms.yml` and `dv-experimental.yml` are not in the group or broker allowlists. The workflow jobs now declare the existing per-job JIT label shape, but cannot run until the owner adds those exact workflow refs and job IDs. |
| Apple source and contract jobs | `private-apple-builds` (group 8) has an online `kspld0-private-apple` runner. | PlezyNG is not selected. The current runner is static, so Dolby jobs require an ephemeral JIT runner with the dedicated `private-apple-jit` label plus group and broker authorization. The workflow deliberately cannot match the static runner. |
| Windows contract job | `packer-windows` (group 11) exists and selects only `snapetech-org/packer/.github/workflows/ci.yml@refs/heads/main`. It selects only the Packer repository and currently has zero registered runners; no organization runner named `packer` is registered. | The broker still has no Windows group binding, and the group has no PlezyNG or Dolby workflow authorization. Packer owner-validation runs [40330520703](https://github.com/snapetech-org/packer/actions/runs/40330520703) and [40332285276](https://github.com/snapetech-org/packer/actions/runs/40332285276) remain queued. Preserve the owner's C0/slot and drain gates; do not dispatch a canary or use the trusted Linux pool. |
| Fork and untrusted PR checks | `gvisor-sandbox` (group 6) is a disposable, restricted-egress JIT sandbox. | Its live allowlist contains only smoke workflows for other repositories. `dv-fork-validation.yml` is isolated on this group, but PlezyNG and the workflow are not authorized in the group or broker. `public-fork-jit` also has no PlezyNG workflow; `private-pr-jit` (group 9) has none selected. |

The old snapshot reported main-only jobs with JIT groups and proposed broker
allowlist, Apple runner, Windows capacity, and fork-sandbox changes. Those were
historical proposals, not current instructions. Current workflow source routes
compatible jobs to public GitHub-hosted runners; untrusted fork validation is
read-only and secret-free.

The app repository's CI and fork-validation workflows use public
GitHub-hosted runners for compatible jobs with read-only permissions and no
secrets for untrusted code. The historical snapshot changed no shared groups,
broker allowlists, runner services or other worktrees.

This is only the Dolby workflow route. The org-wide inventory tracked in
[Packer PR #9](https://github.com/snapetech-org/packer/pull/9) counts 407
workflow files and 779 jobs across 60 repositories; 667 job definitions still
contain hosted runner labels. Plezy's [shared-JIT PR #26](https://github.com/snapetech-org/pleazyng/pull/26)
covers three trusted release jobs, not the remaining Plezy or org-wide routes.
Use public GitHub-hosted runners for compatible checks. Qualify hardware on
target devices. Private JIT is limited to requested Apple signing and the
documented webOS storage overflow.

Validation checks (run on the compatible route selected under root `AGENTS.md`):

```bash
python3 scripts/test_dv_experiments.py
g++ -std=c++17 -Wall -Wextra -Werror linux/runner/mpv/experimental_render_api_test.cc -o /tmp/dv-render-api
/tmp/dv-render-api
flutter test test/media/dolby_vision_playback_test.dart test/mpv/player_native_bridge_test.dart test/screens/settings/playback_settings_screen_test.dart test/widgets/performance_stats_service_test.dart
```

Run compatible CI checks on public GitHub-hosted runners under root `AGENTS.md`;
qualify GPU/device behavior on target hardware. The dedicated
`dv-platforms.yml` workflow builds the Apple host and FelBaker source, runs
contract checks on Linux/Windows/macOS, and checks app tests and codegen. It
uses read-only repository permissions and no signing secrets. It does not fetch
test media. Its current runner definitions are GitHub-hosted, which is allowed
for compatible jobs. Retain build diagnostics; never turn a missing
tool/media/GPU skip into a playback qualification.

Priority testing handoff:

1. **Linux app:** run the exact app/engine revisions through the Wayland plane;
   test automatic-on defaults, persisted Off/on, fallback on/off, strict env override, repeated sessions,
   resizing/fullscreen, seeking, pause/resume, subtitles and A/V sync. Confirm both
   `[el_pair]` and the composer, then the visible FEL control pattern.
2. **Linux decode:** trace the two pending-RPU replacement warnings on the local
   Kodi sample and the three on the synthetic hardware residual capture. The
   synthetic file has one RPU NAL per access unit; correlate NAL, packet,
   decoded-frame and presented-frame identity. Compare
   software, `vaapi-copy`, then zero-copy independently. Capture BL/EL/RPU frame
   identities around seeks, reordering and EOF. Use the generator's
   `--frame-markers` mode and `verify_p7_frame_markers.py` to identify the BL and
   EL frame IDs in each rendered readback; verify an unavailable/mismatched EL
   fails closed in the experiment. Do not permit stale EL from an old playback
   epoch. Existing synthetic no-seek evidence covers B0 software and B3
   software/VA-API-copy, with the individual exceptions recorded above.
3. **Apple:** build the isolated host on Mac, iPhone/iPad and Apple TV. Record source
   profile/FEL classification, both decoders, compositor route, output format,
   device/OS/display/engine fingerprint, performance and thermal behavior. Compare
   residual-only and metadata-only controls, not only the display's DV badge.
4. **Companion:** the generated 48-frame BL/EL/RPU path previously passed FFMS2
   plus FelBaker and both HDR10 and SDR encodes passed frame/color-tag probes.
   The verifier has since gained explicit rate, dimensions, frame-count, sampled
   BL/RPU identity and authored EL-code gates; the old report predates those
   assertions and must be regenerated on a public GitHub-hosted runner. Then
   compare pre-encode RGB48 against a trusted source, and test missing RPU,
   unequal frame counts, broken EL, cancellation, disk exhaustion and audio sync.
   FelBaker is a comparison implementation, not an independent Dolby oracle.
5. **Independent pixels:** `tools/dv-engine/ccm_reference.py` implements
   normalized integer BL polynomial/MMR mapping, EL NLQ, and residual
   reconstruction from [ETSI GS CCM 001 clause 5](https://www.etsi.org/deliver/etsi_gs/CCM/001_099/001/01.01.01_60/gs_ccm001v010101p.pdf).
   Hand-calculated unit vectors are added, but their suite has not run on an
   public GitHub-hosted runner. The module does not parse an RPU or establish
   Profile 7 equivalence. First map P7 RPU syntax and profile-specific rules,
   including CM 2.9/4.0 behavior, onto its composing metadata. Dolby's
   [UHD Blu-ray authoring guide](https://professional.dolby.com/siteassets/pdfs/dolby_vision_uhd_bluray_authoring_workflow.pdf)
   confirms the Profile 7 EL residual role; the P7-to-CCM mapping still needs
   independent validation. Research
   found HDR-Analyze's published account that it removed its earlier FEL
   compositor after real-disc comparisons exposed large chroma and luma errors.
   Its plan calls for specification-derived vectors and pinned cross-composer
   versions. Therefore FelBaker and libplacebo are comparison targets, not the
   oracle.
   ETSI TS 103 572 covers ST 2094-10 metadata carriage. Implement an independent
   test broader bit depths, chroma siting, NLQ, pivots, nonlinear mapping,
   clipping, filter edges and precision, then set `reference_pixels` only after
   defining the error budget and validating the P7-to-spec mapping.
6. **Remaining adapters:** continue D3D11/Vulkan builds on public hosted
   Windows; Android vendor/native capability qualification and
   an optional portable compositor; webOS compatible native/companion versions;
   Linux internal HDMI transport research, informed by CB1, only on exact supported
   DRM/driver/HDMI paths and without launching an external player. Native DV signaling and reference display mapping each
   require their own measurements. Do not root a TV or install kernel patches as
   part of app startup.

For every trial record app/source pins, build report and binary hashes, OS/GPU/
decoder/display fingerprint, clip hash and permissions, settings, logs, frame
times, reference/control captures, dropped frames and result/limitations. Keep
private media and credentials outside the repository. Prefer a small licensed or
original synthetic corpus for eventual public CI.

