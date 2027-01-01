# Client-side Dolby Vision compatibility playback

## Implemented behavior

The TV need not understand Dolby Vision when the client reconstructs/reshapes
the source and renders ordinary HDR or SDR. Output color conversion is separate
from FEL reconstruction. No downloaded LUT or precomputed per-movie map is
required. HDR-to-SDR still requires tone and gamut mapping.

| Input | Compatible base | Client processing |
| --- | --- | --- |
| P5 | None | Preserve RPU, reshape and convert color representation before HDR/SDR rendering. Never treat bare P5 HEVC as HDR10. |
| P7 MEL/FEL | HDR10 | Base-layer playback is valid compatibility output. Full FEL requires synchronized BL/EL decoding and composition before output mapping. |
| P8.1 | HDR10 | Native compatible base, or DV reshaping where available; map to the output. |
| P8 with compatibility ID 2 | SDR | Preserve the inspected SDR base semantics. |
| P8.4 | HLG | Native HLG or color conversion to PQ/SDR; do not relabel HLG as PQ. |

### Selection and recovery

A Dolby sample entry or positive enhancement-layer or RPU flag can identify
Dolby material even when the server omits the profile. Keep these tracks
out of ordinary HDR and SDR retry slots. A tag alone cannot establish a
compatible base or qualify native output. Xbox and Switch 2 check the
compressed sample entry before treating unconfigured PQ as ordinary HDR.
PS5 split-track pairing accepts a missing compatibility ID or Blu-ray ID 6
on each Profile 7 track. A truncated record or any other explicit ID leaves
the original base untouched.

The player keeps three facts separate for each open. The source carries the
Dolby profile and the base compatibility ID. The server decision describes
whether it copied or encoded the video. For encodes, the HLS master describes
the delivered transfer. The playback overlay reports a selected route. Physical display output
requires independent capture.

- A copied video track can still use local recovery after audio transcoding.
  A forced compatible encode rejects a copied track. Plex can immediately
  satisfy the HDR-first request with a declared SDR rendition. Jellyfin and
  Emby HLG recovery request SDR. The master check rejects conflicting ranges,
  explicit audio-only codecs and remaining Dolby Vision variants. Missing
  VIDEO-RANGE on an otherwise acceptable master is interpreted as SDR. Master
  tags cannot detect a mislabeled elementary stream.
- An eligible failure retries the local HDR base, compatible server HDR,
  local SDR base and server SDR as applicable. The retry belongs to the
  original source and keeps the requested audio track, subtitle preference
  and playback position. HTTP and audio failures have separate handling.
  Unrelated watch-history servers cannot supply the conversion.
- The local probe limits metadata to 1 MiB. It skips MP4 media payloads and
  large sample tables. For Matroska it follows up to 128 element headers,
  skips known-size padding and attachments, and requires complete Tracks.
  Open-ended Segments work at all eight EBML size widths. Unknown-size
  intervening elements defer to the demuxer.
- Plex, Jellyfin and Emby give priority to explicit track fields. In a
  codec string such as `dvh1.08.04/db1p`, 04 is the decoder level. The
  registered brand after the slash identifies a PQ base. For Profile 8,
  `db4g` and `db4h` indicate HLG and legacy `db2g` indicates SDR. Conflicting
  profiles, levels or known brands suppress inference from the suffix.
  A demuxed P8 track without a
  compatibility ID needs original transfer and primaries. A mapped Dolby
  picture cannot establish the base colour space. Live retry stays within
  the current tune generation.
- The embedded players retain the explicit Disable Dolby Vision and HDR-to-SDR
  preferences. P5 still needs a renderer that understands its RPU and colour
  representation.

### Android, Fire OS and HDR10+

Android mpv resets the decoder and FEL filter on a forced compatible-layer
open. It renegotiates EGL output when the decoded transfer changes, including
on the next item. Surface changes save the previous options for rollback.

Media3 makes its automatic decision from the current sample description.
The decoder must advertise the requested profile and level together. The check
includes size and cadence when available. Native P8 is independent of the P7 converter.
The P7 to 8.1 path rewrites RPU and removes EL. HEVC fallback removes RPU
and EL. Protected formats bypass this extractor conversion.

A decoder rejection or startup watchdog on a clear on-demand source can
advance from native P7 to P8.1 when supported, then to the HDR10 base.
Native P8 can retry its own PQ, HLG or SDR base. Media3 exposes a
profile and level string, which does not identify the base. The Matroska
track entry and HEVC descriptions in MP4 or fragmented MP4 can supply a
separate Dolby record. Media3 does not expose the active description index.
If a track has multiple descriptions, every entry must be HEVC with a valid
record declaring the same compatible transfer. The MP4 reader observes atoms
already read by Media3 and matches the track header ID to the format ID.
A Profile 8 record must declare a base and RPU without an enhancement layer.
IDs 1, 2 and 4 select PQ, SDR and HLG respectively. A missing transfer is
filled only on the compatible HEVC output. Conflicting signals and unknown
bases bypass the strip retry. Each rejection applies to its source profile for this open.
Manual routes skip automatic rewrites. Reloads retain playback position,
play/pause intent and track selections.

On Android, the Media3 wrappers for MKV, MP4, fragmented MP4 and TS can
generate ST 2094-40 for a recognized Dolby track taking the HEVC fallback.
This includes dual-format displays where Dolby decoding fails for that
profile or level. A display must advertise HDR10+. Untagged HEVC and other
extractors bypass this generator. The analyzer handles Annex B and four-byte
length prefixes. It updates the Media3 main sample size when present and
preserves any trailing supplemental bytes. For clear PQ fallback on an
HDR10+ display the player ranks hardware HEVC decoders advertising the
Main 10 HDR10+ profile first. It retains the other decoder candidates and
respects explicit software decoding.

The auxiliary HEVC decoder measures limited-range 10-bit BT.2020 PQ base
pictures. On Android 13 and later it first checks for a second, low-priority
hardware decoder that can expose P010 images. The decoder output must confirm
all three colour fields even when the source container omits them. An even
crop origin and padded strides are supported within the visible plane limits.
P010 accepts a single interleaved CbCr view or separate Cb and Cr views.
The player tries eligible hardware codecs until one starts. If the decoder
cannot expose an Image, the byte-buffer route requires explicit P010 output,
a zero offset, even aligned dimensions and a complete direct buffer. The
declared byte stride and slice height must account for the exact Y and CbCr
allocation. An ambiguous slice height, private format or inconsistent crop
rejects this route. An invalid Image never falls through to a guessed layout.
The provider label `MediaCodec P010 buffer` identifies a successful raw read.
`dvSelectedDecoderAdvertisesFormat` checks the selected component against
the advertised Dolby profile, level, resolution and rate where available. It forwards only
confirmed container colour tags. If an input slot is busy, the same eight
millisecond wait is split across two attempts, draining available output
before each one. The diagnostics field `hdr10PlusAnalysisProvider` identifies
which decoder actually opened.
The analyzer computes MaxSCL, average MaxRGB, nine distribution fields and
bright pixel fraction for one window. It measures one picture at a time.
In version 1 the 5 and 10 labels carry the 99.99th percentile of linear
BT.2020 luminance and the percentage of pixels at or below 100 nits.
The last label carries the 99.98th percentile of MaxRGB. A bounded heap
retains the exact upper tail of the measured luminance samples across
workers. No artistic Dolby trims are translated.
A frame serial matches reordered pictures to the original access units.
The analyzer accepts multiple slices for one base picture. Ambiguous samples
containing multiple pictures, a non-base layer or orphan continuation slices
pass through untouched and end generation for that format.
The inserted prefix SEI leaves the compressed image and its timestamps
intact. Authored HDR10+ takes precedence. Unusable inputs, a missing decoder,
backpressure or sustained missed deadlines fall back to ordinary HEVC.
The compressed queue holds at most 16 samples and 16 MiB. Decoder reference
pictures use additional memory. Seeking discards pending measurements.
If the P010 codec fails before the first emission, release it and try one
other eligible hardware decoder, replaying the intact prefix. If no other
codec works and nothing was emitted, replay through FFmpeg. This includes
codecs that fail only when drained at end of stream. After emission or
when a stalled codec fills the
queue, pass waiting pictures through in decode order. Resume analysis
with FFmpeg at the next random access point. An authored HDR10+ message
during this interval cancels the restart. A seek can try hardware again.
The FFmpeg route uses three decoder threads, or five on 64-bit systems
reporting at least eight cores and 6 GiB of RAM. Both decoders can split 1080p
and larger images between the caller and persistent helpers. Software
decode uses up to two helpers. Hardware P010 uses up to four on machines
reporting at least eight cores.
On x86-64 the meter checks for AVX2 at runtime. When available it
processes eight pixels per row at once, including the PQ lookups and
the linear luminance threshold. Both full-width and cropped P010 views
are supported. Other CPUs retain the NEON, SSE2 or scalar path. Workers
merge exact channel maxima and all 4096 bins before calculating global
percentiles. Runs of identical samples, including letterbox bars, share a
single histogram update after checking both luma rows and every chroma pair.
The analyzer waits for all workers reading a borrowed picture before
returning it. Workers still asleep after the last strip was claimed skip
the picture and contribute no statistics.
Both routes budget 85% of the frame period adjusted for playback speed.
The track's declared rate wins. If absent, use the per-open server rate,
then the rate measured from presentation timestamps once available. Invalid
observations leave the last usable rate intact. Without any usable rate,
start at 30 fps. A hint never rewrites the presentation track.
Processing ahead earns a reserve bounded by half of buffered playback
time and three seconds. Before the first buffer reading the ceiling is
850 ms. Buffer observations never grant credit. The ceiling decays while
waiting for input between observations. Each fresh buffer reading already
reflects elapsed playback, so pacing cannot charge that time twice.
A blocked hardware input gets one retry after draining available output,
including at end of stream.

On the first on-demand open or a retry before the first rendered picture,
the selected extractor may use Media3's initial playback buffer, capped at
one media second. Startup work including decoder setup is charged against
85% of that window at the observed speed. It ends on a playing observation,
when the batch fills or its time expires. It never renews on a seek, format
change or budget recovery. Live streams do not receive the batch window.

Outside that window, when a decoder initially returns no picture, the first seven inputs have a
declining startup allowance capped at 250 ms. All startup time remains
charged. Unused submission time can offset the wait for that first batch
of parallel work. It expires during idle time and cannot be banked as
buffered video. By input eight the standard threshold applies.
Four periods of excess time after exhausting the reserve flush pending
samples unchanged. For timing failures, after two seconds of input,
the next IDR, BLA or CRA may start a fresh analysis session. The delay doubles on
repeated overload up to 32 seconds. After four seconds of passthrough the
next random access picture can retry early if the player is actively playing
and both the earned processing credit and the current buffered reserve exceed
or equal 500 ms. The 85% budget and four-period threshold still apply.
While forwarding unmodified samples,
the analyzer charges elapsed work and repays the overrun before earning
any reserve. Restarting the decoder retains this earned headroom only
while the corresponding video remains buffered. A healthy run resets the delay. The
Android diagnostics field `hdr10PlusBudgetTrips` counts these transitions.
After a seek or fresh start at a CRA, leading RASL pictures can depend on
unavailable references. They retain their original compressed bytes and order.
The auxiliary decoder skips only those leading RASLs. It measures RADLs and
the next uninterrupted GOP normally. An authored message during cooldown
cancels generation. A decoder may
retain previous frame side data. Count inserted messages in the stream
separately from inspecting decoder output.

The ST 2094-40 counter counts inserted samples. Only receiver-side verification
can establish dynamic metadata delivery. Android Media3 inserts HEVC SEI. The embedded TV
path below uses decoded-frame side data. Neither counter proves a display
mode change.

### Experimental engine: real-time output targets

The existing isolated Linux engine now packages `output_target.py` alongside
`run.py`. Rebuild/repackage an older artifact before using the new launcher.

```sh
python3 tools/dv-engine/run.py --engine /path/to/engine --target auto -- /media/movie.mkv
python3 tools/dv-engine/run.py --engine /path/to/engine --target sdr -- /media/movie.mkv
python3 tools/dv-engine/run.py --engine /path/to/engine --target hdr10 --peak-nits 600 -- /media/movie.mkv
```

This is playback rendering, not the offline companion encoder. `auto` negotiates
through mpv's graphics context. SDR requests BT.709/sRGB with an explicit 100-nit
target (overridable), setting both `target-peak` and `sdr-peak`. HDR10 requests
BT.2020/PQ; only request it on an output already known to support HDR. Without a
peak override, the sink owns HDR display mapping. GPU peak detection supplies
dynamic brightness analysis where supported.

Managed targets do not load user mpv configuration, filters, profiles or LUTs
that could silently override the conversion. Ordinary launcher mode remains
available for custom experiments. Media arguments are passed directly to
`execve`; they are never shell-expanded. `--target` is rejected with `--app`:
the embedded app's surface negotiation owns those properties, and setting only
the renderer half could pair PQ pixels with an SDR surface.

Original DV RPU and the existing FEL engine graph are preserved. This change
does not add a profile rewrite, discard EL, or claim a new FEL reconstruction
algorithm. A missing/failed FEL layer remains subject to the engine's existing
failure handling.

### Portable route contract

`route_policy.py` accepts `display_outputs` in the report and `--target
auto|hdr10|sdr`. Adapter output must match both the current display and any
explicit target. Old reports without display constraints retain their existing
contract; production callers must provide current output capabilities.

The new `tone-map` adapter requires an inspected compatible base and explicit
`color_conversion` evidence. `reshape` requires P5/P7/P8 plus RPU presence. P5
is rejected as a base even if a caller incorrectly labels it HDR10. P8
compatibility IDs are cross-checked. P7 base/reshape/tone-map paths report
discarded enhancement; only the existing independent FEL evidence contract can
claim reconstruction. A qualified FEL adapter may output SDR without claiming
physical DV signaling. Failed/stale adapters remain ineligible.

### LG webOS and Samsung Tizen layer processing

The webOS NDL path still has first choice for eligible native playback.
A failed NDL startup can retry internal software decoding with composition.
The Tizen PQ plane and both TV textures receive the same composed frame.
Base-only playback and explicit Off bypass enhancement decoding. The TV builds
check for the new composition ABI and invalidate older cached engines.

The decoder pairs timestamped images and reads FFmpeg metadata from the
base or matched enhancement image. The compositor implements polynomial and
MMR reshaping, inverse linear dead-zone quantization, full or half-size EL,
authored colour transforms and PQ packing. These are client-rendered
HDR/SDR images. The compositor
does not drive native HDMI signalling or reproduce display-specific trims.
Missing metadata, unsupported formats and missing FEL pairs preserve the base.
The GPU path loads OpenCL dynamically, checks the transfer of each plane
and reruns the complete picture on CPU on failure. Both implementations read
planar 10-bit and P010 base and enhancement images, including mixed layouts.
The native PQ plane repacks P010 without changing its sample values or
mastering metadata. HLG gets a separate conversion to PQ. The SDR texture
can read either layout. Reconstruction and measurement reuse the playback
chain's worker pool. Output converters own separate pools and release them
with their renderers. Repeated deadline misses
switch the video chain to its compatible base. Inspect the player stats
`dvFelFrames`, `dvReshapedFrames`, `dvBaseFrames`, `dvGpuFrames`
and `dvCompositionDegraded`. Counts refer to prepared pictures.

The embedded Tizen and webOS mpv builds measure the final limited-range
BT.2020 NCL PQ image after base selection, reshaping or FEL reconstruction.
They retain authored HDR10+ when the base pixels are unchanged. When pixels
change, they discard stale dynamic metadata and compute new ST 2094-40
side data with the same meter as Android. `hdr10PlusGeneratedFrames` counts
these attachments. HLG, SDR and opaque video planes bypass the meter.
Reconstruction takes priority. Three consecutive measurement overruns pause
analysis for five seconds. The software SDR renderer uses measured MaxSCL to
roll off highlights above 1000 nits. The Vulkan plane still signals static PQ.
The software renderer and the NDL route cannot confirm a TV HDR10+ mode.

The TV and PS5 compositors use the layer placement in the
[pinned libplacebo renderer](https://github.com/haasn/libplacebo/blob/275f7dea27924cdd34ab2e6c20e448b6bc4fab65/src/renderer.c)
for half-size EL. Luma aligns horizontally at the left sample and vertically
between rows. Chroma also accounts for the position declared by each layer,
using left when absent. The bilinear filter extends edges and rounds once.
This assumption about the relative layer grid needs verification against
reference pictures. The PS5 test covers all 49 chroma location pairs against
a floating-point reference, including the vectorized loop and scalar tail.

The PS5 software composer and carrier use the
[pinned reshape domain](https://github.com/haasn/libplacebo/blob/275f7dea27924cdd34ab2e6c20e448b6bc4fab65/src/shaders/colorspace.c).
Mapping divides each 10-bit code by 1024 and bounds each input to its own
pivot interval. The compatibility picture and carrier quantize independently
after adding the residual. Under an identity transform, 512 stays 512 in
10 bits and becomes 2048 in 12 bits. The test checks all 1024 input codes.

When FFmpeg still owns a reference to the decoded picture, the PS5
composer takes a separate surface from an AVBufferPool. Workers copy their
own rows and apply the mapping before releasing the original planes.
The test keeps a decoder reference and a presented picture across buffer
reuse, a resolution change and a seek. Both full and half-size enhancement
layers must match the writable-frame result at 10 and 12 bits. For HDMI
readback across the six fixtures see the
[simulated VideoOut checks](../../ps5/hdmi/vendor-path.md#test-a-single-carrier-on-sony-os).

`scripts/tv_mpv/test_dv_frame.c` uses the installed mpv tree and libavutil.
Run it with an extra argument for UHD and set `REQUIRE_OPENCL=1` to require
kernel execution. It compares the kernel against CPU output, including
nonuniform half-resolution residuals, mixed P010 layers and cubic MMR.
The meter also compares parallel and serial statistics for padded images.
The UHD invocation times 120 alternating planar and P010 measurements.
This timer excludes the cost of decoding and composition.

## Windows experimental TV-led output

The [paired Windows build](https://github.com/snapetech-org/mpv-build/commit/cee85c398ef39ac18836f41067587d907a21e16b) offers
one reconstructed frame with its matching display metadata to the primary
embedded player. Older engines continue through GPU-next. A separate
exclusive BGRA8 surface carries the TV-led picture. The normal swapchain
remains available for recovery and never receives packed samples.

The NVIDIA driver must report a compatible Standard display through
[the public NVAPI header](https://github.com/NVIDIA/nvapi/blob/main/nvapi.h)
and accept the experimental NV_HDR_MODE_DOLBY_VISION setting. The presenter
checks the current HDMI path, adapter, full-range RGB8 driver readback,
exclusive output and raster before presenting. It does not change resolution
or refresh rate. Use a single unscaled 1080p or UHD HDMI output at 23–60 Hz,
a matching full-width video and fullscreen playback with no input for five
seconds. Vertical letterboxing is permitted. A blend, subtitle overlay,
pause, HDR Off, DV Off, focus loss, disconnect or stale picture releases the
route. The worker clears the private surface and attempts to restore the
previous driver state on exit. Restore checks include mastering metadata,
format, range and bit depth. The presenter leaves an external mode change
alone. While waiting for a flip, the newest picture replaces an older
unsubmitted picture. Duplicate redraws do not count toward the three
consecutive replacements that release the display. `replaced-pictures`
reports replacements and the next unique picture refreshes the metadata
after any gap in submitted frame IDs.

Inspect `plezyng-dv-output-owner`. The value `nvapi-mode7-presented`
requires both a successful DXGI present and mode readback. The counters
describe unique pictures within that active session. Confirm the display
with an [HDMI capture](hdmi-capture.md) including an HDR10 or SDR return.
Repeat with a subtitle, seek, keyboard interaction, focus loss and hotplug.
This experimental output requires hardware verification. NVIDIA labels
mode 7 experimental. No arbitrary VSIF or HDR10 flag substitutes for it.

## Media3 and mpv recovery

An automatic, lossy Media3 P7 conversion on the selected clear on-demand
track can reopen the original source in the embedded paired player. The
handoff carries position and play state. Manual conversions, live sessions,
protected formats, retry routes, companion slots and disabled experiments
bypass this preference. Native playback and P8 do not trigger this P7 rule.

On Windows and Linux, explicit base recovery stops dependent-stream pairing
when the engine exposes `dv-base-layer-only`. The format filter then disables
EL inheritance and Dolby processing. An older engine keeps the original
format-only fallback. Android binds the equivalent named filter when its
decoder policy chooses a compatible base, then removes it on route change.

The [mpv-build decoded-picture meter](https://github.com/snapetech-org/mpv-build/blob/9d65acc8f0a8554b844b2b9b5049669aff664dc3/docs/dv-hdr10plus.md)
requires a rebuilt and verified engine. It measures compatible software PQ
pictures and may approximate a CM 2.9 Level 2 luminance curve. Existing
HDR10+ wins. Hardware frames stay on their existing path and Adreno
suppression is preserved. Generated metadata is renderer input. Receiver
signaling must be checked independently.

## Platform boundaries

| Path | Implemented recovery and remaining evidence |
| --- | --- |
| Windows | The bundled paired engine tries FEL. A rejected engine or filter selects a named compatible-layer filter and records the reason. Check D3D11 output on hardware. |
| Linux | Leased HDMI prefers TV-led or player-led DV. An HDR10+ sink and driver with the Hades vendor property can instead receive measured 10-bit PQ. The base-layer override excludes all three routes. Per-lease counters distinguish acknowledged pictures from pictures carrying a producer FEL flag. See [Linux output evidence](linux-native-dolby-vision.md). |
| Apple | The embedded runtime accepts per-open base-only requests. An ordinary HEVC decoder advertisement cannot qualify a Dolby profile. Verify native presentation and fallback on iOS, macOS and tvOS. |
| LG and Samsung | LG can request NDL on a P7 reload. Tizen can use the PQ plane for compatible HDR and convert an HLG picture to PQ. A plane failure can reopen the same source on the software texture, which maps ordinary PQ and HLG to SDR. Both embedded TV builds can compose P7 locally and reshape P8 before PQ or SDR output. Verify the selected display mode, layer counters and sustained timing on hardware. |
| PS5 | The two decoder paths can apply single-layer reshaping and handle the three P8 bases. Strict P7 MEL detection keeps residual-bearing input on the dual-layer path. The 12-bit carrier accepts matching P5 IPT, P7 FEL, MEL and P8 picture metadata in both decoders. Missing P5 metadata uses a nominal IPT transform for compatibility playback. The Sony OS package still needs a transmitter interface. PS5 Linux has a separate [experimental driver](../../ps5/hdmi/README.md). See [console qualification](../../ps5/QUALIFICATION.md). |
| Roku | Rank direct copies by decoder, display and bitrate. A P7 compatible base needs HDR10 and supporting metadata. P8 compatibility IDs distinguish PQ, SDR and HLG. A playback failure advances through lower ranked copies, then an H.264/AAC encode on Plex, Jellyfin or Emby when available. |
| Vega and HarmonyOS | Try the original first. An eligible decoder rejection can retry a separate HDR10+, HDR10, HLG or SDR MP4 copy. Vega uses the video HDR media query. HarmonyOS checks PQ and HLG independently. Plex, Jellyfin and Emby can supply a final H.264/AAC HLS encode. |
| Cast | A receiver rejection during queue preparation can retry a verified SDR conversion for the same owned part and timeline. Check receiver support and multipart transitions on physical devices. |

The Plex fallback requests an HLS video encode with stream copying disabled
for the original single-part movie or episode. It uses the library rating
key, media index zero and part index zero. A stacked original or an invalid
key disables this conversion. The Jellyfin and Emby paths keep the selected
source ID for the final retry when the server supplies one. The server
must support conversion and [HDR tone mapping](https://support.plex.tv/articles/hdr-to-sdr-tone-mapping/).
An accepted request alone does not establish correct SDR output.

Roku, Vega and HarmonyOS use the device decoder for these paths. They do
not reconstruct FEL or generate HDR10+ locally. Alternate library copies
must be on the same server and item, with a known duration within one second
of the reference. Duration is a heuristic and cannot identify different cuts
of equal length. An HDR10+ source on a PQ display can play as HDR10.
All three clients reject conflicting PQ, HLG and SDR declarations before
ranking a copy. Vega and HarmonyOS exclude partially tagged Dolby tracks
from their plain HEVC retries. Roku also checks the base, enhancement and
RPU flags from Plex and Jellyfin before ranking a Dolby source.

## Validation

### Android decoder and display trials

Use a debug build and its matching instrumentation APK. With the normal
Android build inputs installed and a connected device selected, run
`flutter pub get` and then `(cd android && ./gradlew :app:installDebug :app:installDebugAndroidTest)`.
If a signed release occupies the same package, use a separate test device
or a matching side-by-side FEL debug build and pass `--dvfel` to the
runner. Preserve the installed release and its data.

Generate silent 24 fps clips with FFmpeg, ffprobe and
[quietvoid's dovi_tool](https://github.com/quietvoid/dovi_tool/blob/main/docs/generator.md)
(tested with 2.3.5). Each clip repeats one independently decodable RPU
from the generator. The test pattern exercises routing and timing. It is
unsuitable for assessing artistic grades or proprietary display management.
The tool checks each picture for an RPU and parsed Dolby metadata, B-frame
reordering, frame count and the exact presentation timeline. To reproduce
the small Android test assets, use `--resolution test --seconds 1` and
profiles 8.1, 8.2, 8.4 and 8.4 with `--dvb` respectively. Profiles 8.1
and 8.4 have a fixed CM 2.9 Level 1 test shot so the output path can
transport its brightness fields. These values are synthetic.

[Dolby's public table](https://ott.dolby.com/OnDelKits/Dolby_Vision_Online_Delivery_Kit/v1/Documentation/Specs/Visio_Profiles/help_files/topics/c_dovi_profiles_public.html)
lists cross-compatibility IDs 1 and 4 for Profile 8. The 8.2 fixture exercises
legacy ID 2 readers. It uses a limited BT.709 gray scale, 100 nit reference
white and an independently generated polynomial mapping of the neutral
levels from BT.1886 into PQ. Do not apply its RPU to other pictures.
For 8.4 the regular fixture uses HLG VUI. The DVB variant carries VUI
transfer 14 and an alternative transfer SEI specifying HLG. Inspect the
decoded pictures as well as the stream header. Both must recover to HLG.

Android requires consistent profile, flags, compatibility, transfer,
range and primaries before rewriting a described track. A P7 track
identified only by codec still implies PQ. A conflicting configuration
blocks stripping, retries to 8.1 and HDR10+ generation, while preserving
the original format for the decoder. Native and protected formats pass
through unchanged.

```sh
python3 tools/dv-engine/generate_synthetic_p8.py --profile 8.1 --seconds 120 pq.mp4
python3 tools/dv-engine/generate_synthetic_p8.py --profile 8.4 --seconds 10 hlg.mp4
python3 tools/dv-engine/generate_synthetic_p8.py --profile 8.4 --dvb --seconds 10 dvb.mp4
python3 tools/dv-engine/generate_synthetic_p8.py --profile 8.2 --seconds 10 bars.mp4
python3 scripts/test_android_hdr_device.py bars.mp4 --route base
python3 scripts/test_android_hdr_device.py dvb.mp4 --route base
python3 scripts/test_android_hdr_device.py pq.mp4 --route native
python3 scripts/test_android_hdr_device.py pq.mp4 --route plus
python3 scripts/test_android_hdr_device.py pq.mp4 --route base
python3 scripts/test_android_hdr_device.py hlg.mp4 --route base
python3 tools/dv-engine/generate_synthetic_p7.py --portable --el-type FEL --out-dir fel \
  --frames 24 --frame-markers --bframes 3
python3 tools/dv-engine/generate_synthetic_p7.py --portable --el-type MEL --out-dir mel \
  --frames 24 --frame-markers --bframes 0
python3 scripts/test_android_hdr_device.py fel/synthetic-p7-fel.mp4 --route dv81
python3 scripts/test_android_hdr_device.py mel/synthetic-p7-mel.mp4 --route base
```

The short P7 clips check pairing and reordering. Copy both MP4s into the
same directory and set `PLEAZYNG_P7_FIXTURES` to its absolute path to include
them in `:app:testDebugUnitTest`. For a longer receiver lock trial use 240
frames and omit `--frame-markers`. See the [PS5 FEL test](../../tools/dv-engine/README.md#feed-a-marked-mp4-through-the-native-ps5-fel-code)
for a host check of the marked FEL clip.

Use a local, clear, single-video-track MP4 or MKV with a Dolby record.
For P7, use an interleaved BL, EL and RPU sample. The same native, plus and
base trials apply. For P8 with compatibility ID 2, use the base trial on SDR.
Use a PQ source without authored HDR10+ for the generation trial. The test
forces each requested extractor path to isolate failures. It disables audio
and text. It does not test mpv FEL reconstruction or automatic backend changes.
The host checks the decoded transfer and parsed metadata of every picture
before transfer. The generation trial rejects authored HDR10+.
Use `--inspect` for the local stream check, `--serial` to select the device
and `--timeout` in seconds to allow longer clips. ADB copies only the clip
to a random filename in the debug app cache and removes it after the run.

The runner prints JSON. A nonzero exit indicates missing evidence, an
incompatible route, incomplete conversion or missed presentation. Compare
the named decoder and its advertised profile with the input. For a full
HDR10+ trial require every picture, no budget trips, no drops or stalls,
and both decoder and display capability. A successful base retry during an
overload is still a failed generation trial. Record the display mode at the
receiver alongside this report. A codec advertisement alone leaves
`physicalSignal` unverified.

### Receiver controls

A forced conversion can fail even though the receiver accepts a correctly
tagged fallback. Play these controls directly in Pleazyng on the same input
and record the receiver mode for each. Run this command after generating the
marked FEL and HLG fixtures above. Use Python 3.10+, gzip, C and C++17 compilers and
FFmpeg with x264 and the dovi_rpu bitstream filter.

```sh
python3 tools/dv-engine/generate_display_controls.py fel hlg.mp4 controls --repeat 10
```

The HDR10 and HDR10Plus controls have the same compressed 4K base pictures.
The latter uses the production meter on decoded limited-range PQ, reorders
the results by presentation timestamp and checks the prefix SEI on each
sample. SDR uses the embedded TV tone mapper followed by conversion from
sRGB to limited BT.709 and AVC.
HLG retains the P8.4 base and its original duration. Repeats apply only to
the three P7 base controls. No control exercises FEL composition. The
generator is test tooling and never runs as a playback backend.

### Host regression tests

Run the Vega and HarmonyOS selection tests using Node 24. The HarmonyOS
tests load the production library logic with simulated device and network
services. The Roku tests use the off-device BrightScript interpreter
(`brs` 0.45.0) with explicit display combinations and a simulated decoder.

```sh
node --test vega/test/*.test.mjs harmonyos/tests/video-fallback.test.mjs
brs -r roku/tests roku/components/PleazyngScene.brs roku/tests/video_fallback.brs
python3 -m unittest discover -s roku/tests
```

The regression cases in `test/media` cover structured metadata, malformed
headers, track changes, copied video and HLS signaling. The Android tests
exercise multiple sample descriptions, codec limits, DRM guards and hybrid
SEI handling. The host fixtures under `test/native/video` check PQ
statistics, SEI escaping, colour transforms and a decoded HEVC round trip.
For a repeatable 4K host benchmark, select `hdr_soak` in the
[Native patch stacks workflow](../../.github/workflows/native-patches.yml)
or include `[hdr-soak]` in an eligible main push. Separate runners test ten
cold starts each for all-intra and B-picture streams, then two minutes of
paced playback with B pictures. Each runner
checks one reference stream with a relaxed deadline before its timed trials. Read the
strict pass count, generated picture count, budget trips and minimum
simulated buffer in the job summary. The first 24 pictures are decoded
and hashed. Later cycles check packet bytes and timestamps in place.
The script exits 75 on timing misses after checking output integrity.
The two benchmark jobs report those misses as warnings. Other errors
including buffer underruns fail the jobs. A successful job alone does
not establish real-time performance or physical display output.

The native patch workflow runs the small HEVC fixture and
`bash test/native/video/check_hdr_output.sh`. The latter requires Linux
DRM and Wayland development headers, a C++17 compiler, pkg-config and
Python 3. It exercises the presentation contracts without a display.
Run `bash test/native/video/check_hdr10plus.sh 320x180 3840x2160`
with a JDK, Kotlin, Python 3, FFmpeg with libx265, the FFmpeg development
libraries and a C++17 compiler. The generated clips and decoded hashes are
temporary and stay on the test machine. The small fixture checks open-GOP
recovery after a forced deadline miss and a seek. Set `HDR10PLUS_STRICT=1`
and `HDR10PLUS_TRIALS=10` for ten separate cold starts. Each must generate
metadata on every picture, stay under the 85% budget including startup and
draining, pass the FFprobe metadata check and preserve all decoded hashes.
The packet check also requires an actual prefix SEI for every first slice
and compares all compressed slices with the input. Decoder side data alone
can persist across pictures once the generator has stopped.
The script compares the decoded hashes even after a failed timing assertion,
finishes the remaining trials and exits unsuccessfully if any trial failed.
Missing output, a corrupt stream or a pixel mismatch stops the run immediately.
Set `HDR10PLUS_CYCLES=120` to check
2880 pictures at 24 fps with a strict aggregate 85% budget, zero deadline
trips, byte-identical generated packets across repeats and bounded test memory.
Set `HDR10PLUS_B_FRAMES=1` to use a higher-memory 4K fixture with reordered
pictures. In repeated runs the buffer estimate comes from already emitted
frames and elapsed wall time. For five minutes of simulated 24 fps playout use
`HDR10PLUS_PACED=1 HDR10PLUS_B_FRAMES=1 HDR10PLUS_CYCLES=300 bash test/native/video/check_hdr10plus.sh 3840x2160`.
The playback clock starts at one second of queued video. The harness limits
read-ahead to two seconds, samples buffer depth every 250 ms and fails on
an underrun. Only intentional pacing waits are excluded from work time.
Use `HDR10PLUS_P010_FRAMES=2880` to measure
the P010 JNI path separately with changing synthetic UHD inputs. That test
includes insertion but omits allocating and operating a real MediaCodec.
These are repeated synthetic groups. The host test excludes
compositing, real-time audio, hardware display and thermal throttling on a TV.

For manual JNI testing, generate a short Annex B Main 10 clip with B pictures,
BT.2020 non-constant-luminance matrix and PQ transfer. Use FFprobe packet
sizes and positions for `clip.csv`. Compile `Hdr10PlusRoundtrip.kt` and
`Hdr10PlusInputs.kt` with the analyzer and `DvBitstreamSanitizer.kt`. Run `Hdr10PlusRoundtripKt` with
the host JNI library, then compare the two FFmpeg framemd5 outputs
and inspect ST 2094-40 frame side data. Replaying the result must insert
zero additional messages. With no arguments the harness uses a relaxed
deadline and asserts full coverage, seek handling, hybrid preservation,
P010 bounds, supplemental framing and a failed hardware decoder replay.
Pass the frame rate as the sole argument to exercise the production timing
budget from a cold start. Compare decoded hashes even when the analyzer
reports partial coverage. The timing test measures extraction and analysis
on the host, excluding real presentation, network and display costs.

Device qualification should cover P5/P7 MEL/P7 FEL/P8.1/P8.4 on DV, HDR10-only,
HLG, and SDR outputs; repeated seek and pause; preference changes while playing;
P5-to-SDR-to-P5 playlists; ExoPlayer handoff; missing RPU; renderer refusal;
FEL residual controls; subtitles; audio sync; and long-run thermal behavior.
Use independent output captures and a residual-bearing FEL control to establish
image correctness. A source profile, requested option, or TV DV badge alone is
not that evidence.

Primary references: [libplacebo](https://github.com/haasn/libplacebo),
[mpv output and tone-mapping options](https://mpv.io/manual/stable/), and
[Dolby profile compatibility](https://ott.dolby.com/OnDelKits/Dolby_Vision_Online_Delivery_Kit/v1/Documentation/Specs/Visio_Profiles/help_files/topics/c_dovi_profiles_public.html).

## HDR10+ measurement sources

[@hadesdevls](https://github.com/hadesdevls) implemented the [kernel connector property](https://github.com/hadesdevls/LibreELEC-Hades/commit/a62e1de519dbd1c9524428f6413e69947413f653)
and [per-picture InfoFrame packing](https://github.com/hadesdevls/LibreELEC-Hades/commit/71c4f1bb79db8e1549029b549f130c9e9480243d) in LibreELEC-Hades.
[@cinema-ONE](https://github.com/cinema-ONE) reported the [version 1 distribution mismatch](https://github.com/hadesdevls/LibreELEC-Hades/issues/10).
The investigation includes [quietvoid’s explanation](https://discourse.coreelec.org/t/dynamic-conversion-of-hdr10-sei-to-dv-p8-nal/51770/374)
of the two luminance fields. Pleazyng independently implements the measurement,
scanout and readback paths. Hardware verification is pending.
See [upstream attribution](../../UPSTREAM_ATTRIBUTION.md).
