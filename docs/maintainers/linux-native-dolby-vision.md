# Linux embedded Dolby Vision and HDMI status

**Current status — 2026-12-09:** Dolby Vision playback, FEL reconstruction and
automatic compatibility recovery stay inside Pleazyng's embedded player. The
external CB1/Kodi handoff and its packaged addon, Unix-socket bridge and systemd
integration have been removed. Existing third-party installations are not
modified by this source change.

Native Dolby Vision HDMI transport within Pleazyng remains **unimplemented and
unqualified**. Removing the external route does not add that capability. A
successful local reconstruction, HDR picture or display badge alone does not
establish native DV signaling or reference-correct output.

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

## Internal native HDMI work still required

A future native DV transport must own carrier packing, per-frame metadata,
connector signaling and presentation inside Pleazyng. It must integrate UI and
subtitles in the correct image domain, preserve audio synchronization and
seeking, and recover from hotplug or a refused output mode through the embedded
HDR/SDR routes. It must not start another media player or switch to an external
playback session.

Qualify TV-led and player-led output separately against the actual GPU, driver,
port, link mode, AVR and sink. On the RX 9070 XT, test the direct HDMI connection
to the LG C6 at film cadence before repeating through the AVR. Capture evidence
for source-frame/RPU alignment, reconstructed pixels, output signaling, seek
recovery and A/V synchronization. Until that internal implementation and its
device evidence exist, report native DV HDMI output as unavailable.

## Upstream sources

- [@CroqueMr](https://github.com/CroqueMr), [CB1](https://github.com/CroqueMr/CB1)
  and the [LibreELEC integration](https://github.com/CroqueMr/libreelec-CB1)
  informed the former external integration and remain research references for
  renderer, TV-led carrier and connector behavior. They do not establish an
  implemented internal Pleazyng transport.
- [@snrgarb](https://github.com/snrgarb),
  [kodi-standalone-dv-patch](https://github.com/snrgarb/kodi-standalone-dv-patch/tree/2f3f564)
  provided the CachyOS packaging, system service and RX 9070 XT playback report
  used by that former integration. The Pleazyng drop-in and bridge are removed.
- [Kodi](https://kodi.tv) supplied the player and Python service APIs used by the
  removed addon. These are historical credits, not current runtime dependencies.
  See [upstream attribution](../../UPSTREAM_ATTRIBUTION.md) for the disposition.
