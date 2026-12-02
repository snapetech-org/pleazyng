# Linux native Dolby Vision over HDMI

Pleazyng can hand an original-quality movie or episode to a CB1/Kodi GBM
session. The existing CB1 player owns decoding, its paired enhancement layer,
image reconstruction, frame packing, HDMI signaling, audio and controls.
Pleazyng owns the source, a private local connection, progress on return and
recovery to its embedded player. The normal Linux bundle contains the Kodi addon,
a systemd startup check and the drop-in for the CB1 service.

The bridge currently accepts Profiles 5, 7, 8.1, 8.2, 8.4 and recognized
Profile 10 variants. It verifies the connector property used by CB1's patched
AMD/Intel TV-led route and the separate player-led format property where
provided by the installed CB1 driver. Profile 9, Profile 20 and other legacy
profiles have no native route through this bridge. This feature needs
physical testing on each supported display chain.

This direct-display bridge is the Linux path that can claim native Dolby
Vision HDMI output, and only after the addon reports an accepted connector
mode. Desktop mpv has a separate local DV rendering path: the app may claim
the local DV render route is available only when the loaded engine reports
`plezyng-dv-fel-v1` and the active render API is `opengl-next`; P7 FEL uses
that same pair. With the pair active, the renderer can process Dolby Vision
source data. The Wayland plane may carry its result as HDR10/PQ, which does not
itself signal native Dolby Vision over HDMI. Without the pair, Pleazyng
explicitly opens an identified compatible base layer when one exists. Keep the
DV render route and physical DV signaling as separate diagnostics. If the DV
route fails, prefer a compatible HDR10/HLG base layer or verified server HDR
rendition, then use SDR only when no HDR route succeeds.

KDE Wayland can use an SDR virtual output as the desktop source while mirroring
it to an HDR physical output. In that layout, per-surface color feedback may
describe the SDR source rather than the active HDR sink. The packaged Linux
launcher checks KScreen for a connected, enabled HDR mirror and sets the
existing HDR output policy for that launch when no explicit
`PLEAZYNG_HDR_OUTPUT` value was supplied. An explicit `hdr`, `sdr`, or `auto`
value remains authoritative. This changes output detection only; it does not
enable a display's HDR mode or bypass the independent source, renderer, and
user-setting checks.

## Enable the direct-display session

1. Use a CB1-compatible patched Linux kernel, a native HDMI output and a
   direct-display CB1/Kodi install that includes snrgarb's
   `kodi-cb1@.service` and `/opt/cb1/bin/kodi-cb1-launch`. Verify TV-led DV
   playback in that session first. Leave your regular desktop kernel available
   as a boot option.
2. Install and enable `tools/dv/service.pleazyng.nativehdmi.zip` in the CB1
   Kodi profile. Use the default Kodi profile location under `~/.kodi`.
   Set CB1's Dolby Vision playback circuit to a TV-led Reference mode. The
   bridge can also observe an accepted player-led LLDV mode on drivers that
   expose `CB1_LLDV_FORMAT`.
3. Install `tools/dv/pleazyng-native-hdmi.conf` in
   `/etc/systemd/system/kodi-cb1@.service.d/` and reload systemd. For portable
   installs, change the `ExecStartPost` path to the packaged
   `tools/dv/wait-cb1-hdmi-session` executable before installing the drop-in.
   The startup check rejects an unresponsive bridge so the host service can
   restore the desktop VT.
4. Leave **Experimental Dolby Vision** enabled in Pleazyng and open an
   original-quality title. Native eligibility requires identifiable Dolby
   Vision source metadata. A verified native session ends on stop or EOF and
   syncs its position. If the transport drops, the embedded player resumes
   at the last reported position.

The local Unix socket uses the login user's private runtime directory.
Remote media uses Pleazyng's opaque loopback proxy, which keeps server
credentials out of Kodi's playlist, command line and journal. The app
leaves Watch Together, capped-quality streams and explicit external-player
choices on their existing routes.

The addon confirms an accepted CB1 Dolby Vision connector state after video
starts. If video disappears or the same HDMI connector remains unavailable
for two seconds, the embedded player can resume at the last verified
playhead. The connector's Linux DRM link status is checked when present.
A TV badge, on-screen picture and a frame-matched metadata response still
need device verification. On the RX 9070 XT, qualify a direct HDMI
connection to the LG C6 at film cadence before repeating through the AVR.

## Upstream sources

- [@CroqueMr](https://github.com/CroqueMr), [CB1](https://github.com/CroqueMr/CB1)
  and the [LibreELEC integration](https://github.com/CroqueMr/libreelec-CB1)
  provide the renderer, TV-led carrier and patched connector API used by the
  session. The Pleazyng addon independently implements the local IPC and
  observes the existing connector API.
- [@snrgarb](https://github.com/snrgarb),
  [kodi-standalone-dv-patch](https://github.com/snrgarb/kodi-standalone-dv-patch/tree/2f3f564)
  provides the CachyOS packaging, system service and RX 9070 XT playback
  report. The Pleazyng drop-in adds bridge readiness to that session.
- [Kodi](https://kodi.tv) provides its player and Python service APIs. See
  [upstream attribution](../../UPSTREAM_ATTRIBUTION.md) for the project record.
