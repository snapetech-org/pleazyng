# Tizen internal HDR motion output

**Source status as of December 11, 2026.** Implementation and host-level
regression coverage are available. Device qualification is pending.
Confidence is high for the tested pixel, source-admission and lifecycle
contracts. Sustained TV frame rate, visible output and HDMI/panel fidelity are
unknown until the rebuilt package is exercised on a physical device.

## What the path does

The TV MPV build includes the `pleazyng-hdr` video output. MPV retains decoding,
audio, the playback clock, seeking, tracks and subtitle selection. After the
ordinary filter chain, the output passes planar 10-bit frames to an app-owned
Vulkan presenter on MPV's video-output thread. It does not start another player.

The presenter uploads the original 10-bit samples to R16 planes, converts
limited-range BT.2020 non-constant-luminance YCbCr into PQ RGB, and presents a
10-bit `VK_COLOR_SPACE_HDR10_ST2084_EXT` swapchain on a Wayland child surface.
Video pixels do not enter the SDR Flutter texture. Valid mastering primaries,
minimum/maximum luminance, MaxCLL and MaxFALL are forwarded when the driver
exposes `VK_EXT_hdr_metadata`. A driver without that extension can still admit
the PQ color space; no claim is made that it accepted static metadata.

ASS and embedded bitmap subtitles are drawn into a separate transparent Flutter
texture above the native picture. Fit, fill and zoom update the native viewport
and matching subtitle geometry, with clipping at the video aperture. MPV's
renderer options request redraws for framing changes while paused. Hide/resume
changes the native plane position and dimensions without changing playback
ownership. Teardown stops MPV's output thread before releasing its callback
owner, Vulkan resources and Wayland surface.

Flutter sends the native plane's geometry during preparation, before MPV can
report a first frame. A replacement surface receives the initial rectangle
again even when the media session and rectangle are unchanged. When Vulkan
temporarily cannot present a paused frame, MPV requests a redraw on a 16 ms
retry deadline through its interruptible event wait. A valid driver-selected
extent can differ from the requested size. The presenter keeps that swapchain
until the requested size or output mode changes or Vulkan reports it out of
date. Mastering metadata is applied after acquisition to the owning swapchain.

The motion filter can feed this output at source resolution. Its OpenCL engine
estimates bidirectional motion and warps the native YUV planes. If synthesis
is unavailable, the filter reports its actual blending provider. If the filter
prevents preroll, the app retries once without the filter while retaining the
same native HDR output requirement. It never retries that request through an
8-bit texture. Failure of the remaining HDR output surfaces as
`native-hdr-output-unavailable`.

## Admission and limits

| Layer | Contract |
| --- | --- |
| App source selection | Direct, progressive on-demand sources around 24/30 fps; HDR requires a positive native output probe. Live/transcoded sessions do not inherit the HDR motion request. |
| Decoded image | Even dimensions, 2×2 through 3840×2160; square pixels; no rotation; planar 10-bit 4:2:0; PQ transfer, BT.2020 primaries/matrix and limited range. |
| Chroma and crop | Left/center chroma locations, with unknown using the established left convention; valid even crop bounds preserve chroma alignment. |
| Runtime output | Real Wayland surface and non-CPU Vulkan device, Vulkan 1.1/SPIR-V 1.3, usable plane sampling and HDR10 10-bit swapchain format. Pyrowave game decoding retains its separate Vulkan 1.3 requirement. |
| Metadata | DV images/RPU, Dolby Vision representation, HLG, full-range or rotated/anamorphic images are refused by this output. The app's server metadata has only an HDR boolean; final decoded-frame admission remains authoritative. |
| Neural | This is GPU motion-vector synthesis. It does not add UHD/HDR Neural models. |
| webOS | Unchanged native encoded-video NDL output. The NDL adapter accepts compressed access units, not these filtered raw frames. No webOS raw HDR output is claimed. |

`hdrMotionAvailable` verifies the MPV callback ABI and creates a real Vulkan
device/surface probe. It is an availability probe, not a successful frame or
display qualification. The native output reports a frame only after successful
swapchain presentation. Diagnostics identify `tizen-vulkan-hdr10`, actual output
dimensions and `HDR10 PQ 10-bit` separately from the motion algorithm and its
working dimensions. Those facts still do not measure the panel or HDMI receiver.

## Packaging and validation

`scripts/tv_mpv/install_hdr_video.py` installs the output into the pinned MPV
0.42.0 source. The normal Tizen recipe invokes it; this is not a separate build
option. `native/games/moonlight/embedded/CMakeLists.txt` includes the presenter
in the existing native runtime. TV engine cache reuse requires `hdrVideoAbi: 1`
and the exact source digest, so an older checksum-valid library cannot make
this feature appear available.

Validation performed for this change:

- Deterministic C++ transfer tests check all pixels in a cropped UHD 10-bit
  gradient, padded strides, chroma order, metadata bounds and invalid samples.
  The same executable checks fit/fill/zoom geometry.
- The actual MPV output is included in a C ownership/admission test covering
  exclusive ownership, stale-owner release, crop alignment, incompatible color
  formats, failure state, paced first-frame retries and single teardown.
- The Vulkan lifecycle regression exercises fixed and clamped extents, resize,
  temporarily hidden output, a bounded retry after out-of-date acquisition,
  metadata ownership, backpressure and device loss.
- The output compiles against MPV 0.42.0. The complete Tizen plugin and Vulkan
  presenter pass syntax checks against real Flutter-Tizen, Vulkan and pinned
  Pyrowave headers.
- Dart tests exercise native probing, keeping HDR on the unfiltered retry,
  rejecting an older plugin's SDR texture, clearing requests between sources,
  framing controls and the source envelope. The HDR surface regressions also
  cover layout before readiness, cancellation and rectangle replay after
  surface replacement. Python tests reject old native cache entries. The
  recipe patch applies to its exact pinned revision.

These checks do not produce a signed Tizen package. The release must rebuild
both native components, record their receipts, install the package, and test
HDR gradients, pans/cuts, subtitles, pause/seek, fit/zoom, hide/resume, A/V sync
and sustained thermals/drops. Capture both actual processing resolution and
actual output resolution. A 60 fps filter setting alone is insufficient.

## Primary API references

- [Vulkan color spaces](https://docs.vulkan.org/refpages/latest/refpages/source/VkColorSpaceKHR.html)
  defines HDR10 ST2084 as PQ with BT.2020 primaries.
- [Vulkan HDR metadata](https://docs.vulkan.org/refpages/latest/refpages/source/VkHdrMetadataEXT.html)
  defines the static mastering/light-level fields; display use is outside
  Vulkan's guarantees.
- [Vulkan 1.1](https://docs.vulkan.org/refpages/latest/refpages/source/VK_VERSION_1_1.html)
  supports SPIR-V 1.3 used by the existing presentation shaders.
- [Wayland color management](https://wayland.freedesktop.org/docs/book/Color.html)
  describes the compositor's responsibility for client picture color.

An HDR10 swapchain does not implement Dolby Vision HDMI transport. The separate
[internal Linux DV boundary](linux-native-dolby-vision.md) remains authoritative.
