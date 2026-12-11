# Linux embedded Dolby Vision and HDMI status

**Current status as of December 11, 2026.** Dolby Vision playback, FEL reconstruction and
automatic compatibility recovery stay inside Pleazyng's embedded player. The
external CB1/Kodi handoff and its packaged addon, Unix-socket bridge and systemd
integration have been removed. Existing third-party installations are not
modified by this source change.

The internal **Standard Dolby Vision (TV-led) HDMI path** is implemented in
source for a paired Linux engine and a compatible Wayland DRM lease. Linux
x86-64 and ARM64 builds pin [published engines containing the frame ABI](https://github.com/snapetech-org/mpv-build/commit/1a1ea518a5f9348c2950449af5afad62f5431e79).
Both archives match the locked SHA-256 checksums. Testing those binaries on a
decoded CM 2.9 clip showed that the adapter read the libplacebo reshaping
buffer instead of the original decoder metadata. The [engine source fix](https://github.com/snapetech-org/mpv-build/commit/9bac1b8972d1989f238f76b427a7b33d0357e704)
uses the authored side data retained with the decoded picture. Refreshed
engine archives and physical HDMI qualification remain pending.

The [paired engine source revision](https://github.com/snapetech-org/mpv-build/commit/87cd82a922e6a00de8850f1d6de3d47396a04105)
adds the Linux libmpv frame ABI and libplacebo reconstruction entry point.
Its host tests verify authored metadata, exact 12-bit framebuffer readback,
letterbox placement and a synthetic FEL residual. The missing-FEL fixture
checks that the transport rejects an uncomposed base layer.
The [CM 4.0 engine changes](https://github.com/snapetech-org/mpv-build/commit/6bfeb7bbf25279cba1a8f49ec7d1969077d92a23)
also passed a software-EGL test on a local x86-64 build. It decoded and packed
synthetic Profile 8.1 in both CM 2.9 and CM 4.0, and Profile 7 FEL at 3840×2160
with the composition flag set. An HDR10 base-layer control recovered ordinary
rendering after the Standard DV record was rejected. The
[decoded-frame smoke test](../../tools/dv-engine/README.md#test-the-linux-standard-dolby-vision-carrier)
checks the renderer and packed pixels without a DRM device.

## Standard Dolby Vision on a leased HDMI output

The embedded `opengl-next` backend sends a versioned frame record and its
reconstructed 12-bit opponent-domain pixels from the same libmpv picture.
libplacebo applies reshaping and required FEL before the display conversion
stage. The adapter rejects a missing enhancement layer, malformed offsets,
unsupported metadata extensions or a mismatched picture. It preserves authored
L1, L2 and L5 blocks for the Standard carrier. The v2 interface also carries
L3, L4, L8, L9, L10, L11 and L254, including the optional fields in variable
length trims. Unsupported blocks use the embedded compatibility route.

Fullscreen playback may use the sole compatible compositor-offered HDMI
connector, or an exact offer named by `PLEAZYNG_STANDARD_DV_CONNECTOR` when
multiple outputs are available. The driver must expose Standard-DV signaling
and admit the selected progressive cadence and unscaled RGB8 scanout. The
leased display carries video while Flutter controls stay on the compositor
display. Full-width cinemascope source frames are centered in the scanout
raster with native opponent-domain black and adjusted active-area metadata.
Selected subtitles, unsupported geometry and incompatible modes use the
existing Wayland playback path.

The render worker packs the matching picture and metadata into a linear XRGB8
framebuffer. The GTK thread submits the atomic transaction and advances
metadata state only after the matching pageflip. The libmpv clock receives
confirmed swap events and the leased mode's refresh rate. Timeout, seek, subtitle
selection, fullscreen exit, revocation and teardown release the lease. The
embedded player resumes ordinary HDR/SDR rendering from its own clock.
Diagnostics report `standard-kernel-confirmed` only after the pageflip and
connector property readback. Physical VSIF, bytes at the sink and real-time
performance require a device test.

## Embedded playback

Normal Linux builds retain the locked FEL-capable libmpv engine. The app may
report its local DV render route available only when the loaded engine reports
`plezyng-dv-fel-v1` and the active render API is `opengl-next`; P7 FEL uses that
same pair. With the pair active, the renderer can process Dolby Vision source
data. The Wayland plane may carry its result as HDR10/PQ, which does not itself
signal native Dolby Vision over HDMI.

Without that pair, Pleazyng opens an identified compatible base layer when one
exists. When an eligible DV video route fails, the embedded playback resolver
prefers a compatible HDR10/HLG base layer or a verified server HDR rendition and
uses SDR only when no HDR route succeeds. Keep the actual renderer, layer use
and physical output mode separate in diagnostics. These routes retain the
existing player, controls, subtitles and progress ownership.

Automatic DV/FEL routing remains enabled by default, with the existing explicit
Off and compatibility settings. The bundled offline export tools remain a
separate, explicit file-export feature; automatic playback does not prepare a
file and hand it to another player. See the [platform buildout](dv-platform-buildout.md)
and [Linux engine evidence](dv-engine-luna-handoff.md) for implementation and
qualification boundaries.

## KDE Wayland HDR output detection

KDE Wayland can use an SDR virtual output as the desktop source while mirroring
it to an HDR physical output. In that layout, per-surface color feedback may
describe the SDR source rather than the active HDR sink. The packaged Linux
launcher checks KScreen for a connected, enabled HDR mirror and sets the
existing HDR output policy for that launch when no explicit
`PLEAZYNG_HDR_OUTPUT` value was supplied. An explicit `hdr`, `sdr`, or `auto`
value remains authoritative. This changes output detection only; it does not
enable a display's HDR mode or bypass the independent source, renderer, and
user-setting checks.

## Remaining internal HDMI work

The leased Standard path still needs physical testing for playback cadence,
audio synchronization and driver/sink interoperability. Player-led LLDV,
additional authored metadata variants and compositing subtitles and UI into
the leased carrier remain separate implementation work.

Qualify TV-led and player-led output separately against the actual GPU, driver,
port, link mode, AVR and sink. On the RX 9070 XT, test the direct HDMI connection
to the LG C6 at film cadence before repeating through the AVR. Capture evidence
for source-frame/RPU alignment, reconstructed pixels, output signaling, seek
recovery and A/V synchronization. Until that internal implementation and its
device evidence exist, report native DV HDMI output as unavailable.

## Exact implementation boundary — 2026-12-10

**Confidence: high for the missing application interfaces; unknown for physical
output on the current GPU/driver/display chain.** This is remaining engineering,
not just an unrecorded hardware qualification. The December 10 native-depth
motion filter and Tizen HDR10 output do not supply these Linux interfaces.

### What the current output API can express

The Linux runner in `linux/runner/mpv/mpv_plugin.cc` renders into an EGL/Wayland
surface owned by `wayland_video_surface.cc`. The checked-in
`linux/runner/wayland/color-management-v1.xml` describes surface color using
primaries, transfer and luminance metadata. The runner coordinates that
description with the MPV HDR state and compositor feedback. It does not submit
a DV carrier, frame-associated DV metadata or a DV connector transaction.

The [Wayland color-management design](https://wayland.freedesktop.org/docs/book/Color.html)
assigns display color handling to the compositor. Its
[display architecture](https://wayland.freedesktop.org/docs/book/Architecture.html)
places connector modesetting in the compositor's DRM/KMS owner. Therefore a
Pleazyng Wayland client cannot treat an EGL swap or accepted PQ description as
authority to change the HDMI vendor packet. This conclusion applies to the
protocol and runner implemented here; it is not a claim that no future
compositor protocol can support such transport.

The kernel's documented
[`HDR_OUTPUT_METADATA` connector property](https://www.kernel.org/doc/html/latest/gpu/drm-kms.html)
accepts static HDR metadata for a Dynamic Range and Mastering InfoFrame. It
does not, by that property alone, implement a DV carrier and its corresponding
vendor signaling. `max bpc`, BT.2020 and PQ are similarly insufficient evidence.
The new Tizen Vulkan path uses the explicitly HDR10
[`VK_COLOR_SPACE_HDR10_ST2084_EXT` color space](https://docs.vulkan.org/refpages/latest/refpages/source/VkColorSpaceKHR.html);
that path must not be relabelled DV.

### Compositor ownership implementation — recovered-thread continuation

Playback statistics read the optional `plezyng-dv-output-owner` native property
and record it as `native_dv_output_owner` in HDR configuration diagnostics.
Ownership remains separate from the decoder/renderer route and from actual HDMI
presentation. Older native clients that lack this property retain their ordinary
statistics with an unknown ownership value.

`linux/runner/mpv/wayland_drm_lease.{h,cc}` now implements the real
`wp_drm_lease_v1` client protocol. Ordinary Linux video creation starts **discovery
only** on a private connection to the same compositor. A GTK fd source processes
events without periodic polling or reentrant GTK dispatch. It observes the
compositor's actual offers; it never opens a guessed card node, acquires DRM
master, or requests ownership merely because an EDID says Dolby Vision.

Each offer is identified by the compositor device global, the DRM descriptor's
device identity, the connector object ID and a live offer serial. This prevents
same-named connectors on different GPUs and withdrawn/recreated offers from being
interchanged. The in-process request path rechecks driver information before
requesting the exact offered connector, validates the returned descriptor's GPU
identity and `DRM_IOCTL_MODE_GET_LEASE` membership, and closes it on cancellation,
refusal, revocation, device removal or compositor loss. Offer withdrawal alone
does **not** revoke a lease: the protocol permits withdrawal during a successful
grant. Pending requests can be canceled with `Release()` by the consuming
playback transition's existing deadline.

`drm_dv_connector.{h,cc}` reads the real kernel UAPI and requires a connected HDMI
connector, atomic client support and the reviewed mutable Boolean
`DVBRIDGE_DV_STANDARD_LAB` property. Query retries and allocation bounds account
for hotplug changes. The probe supplies a mode buffer to avoid an implicit forced
connector/EDID probe, and performs no modeset or output-property write. Standard
HDR metadata, a similarly named immutable/blob property, and an unrelated leased
connector do not pass this admission check. Player-led LLDV admission is not yet
implemented by this component.

The native `getProperty("plezyng-dv-output-owner")` diagnostic reports discovery,
offer and driver-candidate counts, lease state and completed flips. A verified
lease proceeds through CRTC/plane selection, carrier preparation and atomic
submission. Until an accepted Standard flip, diagnostics report
`native-dv=unavailable` and `carrier=inactive`.

### Atomic presentation ownership

`drm_atomic_presenter.{h,cc}` owns the validated lease descriptor. It validates
connector, CRTC and primary-plane membership and checks the requested HDMI mode
and atomic properties. It tests the transaction before issuing a nonblocking
commit, then holds the queued framebuffer until a flip event matches its CRTC
and commit cookie. The previously displayed framebuffer is retired at that
point. On teardown it attempts a blocking disable and reports whether held
storage can safely be reused. A GTK watch for the DRM descriptor processes
presentation events independently of compositor traffic and releases a failed
lease even before the first committed frame.

The atomic tests exercise 30 ownership, mode selection, commit, event,
signaling and teardown scenarios.
The Wayland socket-pair test also exercises a presentation descriptor failure
while the lease is idle. The atomic and connector readback tests use modeled
driver responses. Physical HDMI qualification remains open.

The Standard Dolby Vision transaction requests full-range RGB8, enables the
reviewed Boolean connector property, clears conflicting HDR and CRTC color
processing, and uses the same atomic test and commit for the carrier
framebuffer. It checks connector state after the first matching pageflip.
Teardown clears the enable property and restores the initial link preferences
while disabling scanout. A refused disable or failed connector readback marks
the output state uncertain and discards held buffers. These checks verify
kernel acceptance. Physical HDMI signaling requires a supported driver and
a display test.

`standard_dv_carrier.{h,cc}` serializes frame-owned L1, L2 and L5 display
metadata into checksummed Standard-DV packets and embeds their repeated parity
bits in the 12-bit 4:2:2 image words. It packs those words into the RGB8 carrier
using the ETSI CCM transport layout. The packing test independently recovers
each embedded bit and checks exact pixel words and the packet checksum. This
module accepts reconstructed opponent-domain pixels with the matching source
matrix and active area through the paired libmpv ABI.

**Validation:** the connector probe's 16 focused scenarios pass, including wrong
lease membership, disconnected/non-HDMI outputs, missing or incompatible driver
properties, allocation bounds and changing property counts. A separate test
uses the actual Wayland client and server libraries over a socket pair to cover
multiple GPU identities, stale offers, grants, refusal, cancellation, withdrawal
before grant, revocation, hot-unplug and connection loss. Its DRM responses are
explicit test fixtures, not a GPU or physical-output qualification. Both native
components compile with `-Wall -Wextra -Werror` against real kernel/Wayland
headers. Both suites also pass AddressSanitizer and UndefinedBehaviorSanitizer.
LeakSanitizer cannot run under this executor's ptrace; an explicit descriptor
inventory verifies that repeated connection teardown, including pending
ancillary-fd messages, returns to the initial open-fd count. A full Flutter/GTK
runner build and physical display acceptance remain unrun. The test targets are
included in `PLEZY_BUILD_MPV_RELIABILITY_TESTS`.

The vendored protocol XML is unmodified from wayland-protocols 1.49, commit
`ee78491a237eaff9389a0ccf8680521d074407d3`, and its C client/server headers and
private protocol source were generated with wayland-scanner 1.23.1. To regenerate:

```sh
wayland-scanner client-header linux/runner/wayland/drm-lease-v1.xml linux/runner/wayland/drm-lease-v1-client-protocol.h
wayland-scanner server-header linux/runner/wayland/drm-lease-v1.xml linux/runner/wayland/drm-lease-v1-server-protocol.h
wayland-scanner private-code linux/runner/wayland/drm-lease-v1.xml linux/runner/wayland/drm-lease-v1-protocol.c
```

### Original implementation boundary

| Boundary | Present implementation | Required internal addition |
| --- | --- | --- |
| Decoded picture → native DV renderer | Embedded MPV/FFmpeg supplies DV/FEL processing to its paired renderer. The application-facing libmpv render call exposes the rendered target, not a frame-owned DV transport object. | A matched MPV/libplacebo adapter with source and enhancement-layer references, RPU/output metadata, source identity, PTS, color representation and render-context lifetime. It must import the decoded data before ordinary output color conversion destroys the source representation needed by the selected circuit. |
| Reconstructed image → DV carrier | Current Linux output is an ordinary rendered color surface. | In-process final DV packing and output-metadata preparation for the selected TV-led or player-led circuit. Keep the picture, crop, subtitle/UI composition and metadata together; source RPU cannot simply be copied onto differently reconstructed/generated pixels. |
| Carrier → connector | Playback uses Wayland/EGL color management. The DRM lease path includes descriptor admission and an atomic presenter for ordinary scanout frames. | Match the playback output to an offer, select leased CRTC/plane resources, and submit the carrier format, DV signaling and mode in one accepted output transaction. |
| Prepared frame → accepted presentation | EGL swap feedback informs MPV timing. The DRM presenter tracks frame ownership through matching pageflip events. | Bind metadata and carrier to the same output identity and fence. Advance the DV producer only after the corresponding native transaction is accepted. Canceled, failed, stale and seek-discarded candidates must not advance or reuse metadata state. Preserve MPV audio/clock ownership. |
| Stop, seek, hotplug or failure → recovery | Embedded HDR/base-layer/server/SDR recovery already exists. | Explicitly withdraw DV connector state, retire in-flight GPU/decoder resources, restore the ordinary output contract, then use existing internal recovery. A failed clear must be reported as uncertain output state, not success. |

This table records the initial design contract. The versioned Standard path
above implements its source and output interfaces for admitted inputs.

### Available source and what remains possible

There is public implementation material for a genuine in-process port. The
reviewed [CB1 source revision
`b52e599683636b1ae3771ebc01be413660df4fbb`](https://github.com/CroqueMr/libreelec-CB1/tree/b52e599683636b1ae3771ebc01be413660df4fbb)
contains a static C engine. Its
[native API documentation](https://github.com/CroqueMr/libreelec-CB1/blob/b52e599683636b1ae3771ebc01be413660df4fbb/CB1/docs/API.md)
requires a player adapter and matched FFmpeg/libplacebo revisions. It explicitly
leaves connector control to the consuming player. Linking that library alone
would not implement the missing output owner.

The reviewed
[`dvbridge_core.h`](https://github.com/CroqueMr/libreelec-CB1/blob/b52e599683636b1ae3771ebc01be413660df4fbb/CB1/src/dvbridge_core.h)
separates preparation from presentation commit. The
[`dvbridge_render.h`](https://github.com/CroqueMr/libreelec-CB1/blob/b52e599683636b1ae3771ebc01be413660df4fbb/CB1/src/dvbridge_render.h)
distinguishes a PQ intermediate from a packed transport target and retains
source/GPU lifetimes. These are useful native integration boundaries; neither
is a stable binary plugin that can be loaded against an arbitrary libmpv build.

The project's
[driver coverage record](https://github.com/CroqueMr/libreelec-CB1/blob/b52e599683636b1ae3771ebc01be413660df4fbb/docs/cb1/DRIVER-COVERAGE.md)
describes matched, patched transport owners with explicit driver/topology
admission. It identifies the AMD DCN4 path as implemented while physical RX9000
output remains unqualified. That record is evidence about that integration,
not Pleazyng's packaged driver or current monitor connection.

An internal port is consequently feasible as further engine and native-output
work; it is not blocked merely by an unavailable proprietary header. It would
require integrating and building the matching engine/driver contracts and
providing a legitimate connector owner for the actual Linux session. The
current standard Wayland client API offers no complete route to those commits.
The accessible host has no DRM device or connected output on which to establish
an admitted transaction. None of the source tests run for the December 10
motion work verifies a Linux DV packet writer or a physical DV frame.

### Acceptance record required before availability changes

Use one immutable app, engine and driver revision. Record the connector,
link mode/depth, EDID, actual accepted signaling and output transaction identity
for a direct GPU→TV connection before repeating through the AVR. Keep TV-led
and player-led cases separate. Confirm source/EL/RPU alignment, reconstructed
reference pixels and carrier bytes before relying on a TV badge.

Exercise source changes, still/pause, seeks in both directions, subtitle/UI
appearance, fill/zoom, dropped or canceled frames, hotplug, driver refusal and
stop/restart. Record A/V sync and sustained frame pacing. Prove that metadata
never advances independently of the presented picture, and that failure
returns to the best supported embedded HDR route before any SDR recovery.
For motion-generated DV output, add a defined common image domain and correctly
derived output metadata; the current YUV motion estimator deliberately refuses
the unsupported per-frame RPU case.

The Linux package can activate Standard HDMI output when its embedded renderer
reports the frame ABI and the compositor and driver admit the transaction.
The pinned engines retain embedded DV/FEL rendering and ordinary HDR/SDR
output as the compatibility route. A physical device test is required to
qualify HDMI output.

## Upstream sources

- [Wayland's drm-lease-v1 protocol](https://gitlab.freedesktop.org/wayland/wayland-protocols/-/blob/1.49/staging/drm-lease/drm-lease-v1.xml),
  copyrighted by NXP, Status Research & Development GmbH and Xaver Hugl, supplies
  the vendored protocol under its included MIT license. Pleazyng independently
  implements the client lifecycle and verifies it with real protocol marshalling.
- [@CroqueMr's AMD connector property implementation](https://github.com/CroqueMr/libreelec-CB1/blob/b52e599683636b1ae3771ebc01be413660df4fbb/projects/Generic/patches/linux/linux-9920-amd-dcn-native-dv.patch)
  defines the exact experimental `DVBRIDGE_DV_STANDARD_LAB` Boolean interface
  inspected by the read-only probe and used by Pleazyng's atomic presenter.
  The driver is supplied by the host system. See [upstream attribution](../../UPSTREAM_ATTRIBUTION.md).
- [@CroqueMr's CM 4.0 wire mapping](https://github.com/CroqueMr/libreelec-CB1/blob/b52e599683636b1ae3771ebc01be413660df4fbb/CB1/src/mpv_dvbridge_cm4.h)
  informed Pleazyng's independent frame and carrier extension for authored
  CM 4.0 metadata. See [upstream attribution](../../UPSTREAM_ATTRIBUTION.md).
- [ETSI GS CCM 001 V1.1.1](https://www.etsi.org/deliver/etsi_gs/CCM/001_099/001/01.01.01_60/gs_ccm001v010101p.pdf)
  describes the metadata packet, parity and pixel-word layout. [@CroqueMr's CB1 carrier shader](https://github.com/CroqueMr/libreelec-CB1/blob/b52e599683636b1ae3771ebc01be413660df4fbb/CB1/src/cb1_transport_glsl.h)
  supplied an implementation reference for Pleazyng's independent packing code.

- [@CroqueMr](https://github.com/CroqueMr), [CB1](https://github.com/CroqueMr/CB1)
  and the [LibreELEC integration](https://github.com/CroqueMr/libreelec-CB1)
  informed the former external integration and remain research references for
  renderer, TV-led carrier and connector behavior. They do not establish an
  implemented internal Pleazyng transport.
- The December 10 boundary review also examined @CroqueMr's static native
  engine, frame-owned API and driver coverage at the pinned revision linked
  above. Pleazyng independently documented the missing internal adapter and
  output-owner contracts. This is planned/not-yet-shipped port research;
  no external player, CB1 service or kernel transport is added by this review.
- [@snrgarb](https://github.com/snrgarb),
  [kodi-standalone-dv-patch](https://github.com/snrgarb/kodi-standalone-dv-patch/tree/2f3f564)
  provided the CachyOS packaging, system service and RX 9070 XT playback report
  used by that former integration. The Pleazyng drop-in and bridge are removed.
- [Kodi](https://kodi.tv) supplied the player and Python service APIs used by the
  removed addon. These are historical credits, not current runtime dependencies.
  See [upstream attribution](../../UPSTREAM_ATTRIBUTION.md) for the disposition.
