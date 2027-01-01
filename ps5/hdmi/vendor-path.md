# Tracing the PS5 Dolby vendor packet

## Reusable bridge and VideoOut work

The PS5 Bazzite
[`ps5-hdmi-bridge` branch and PR #315](https://github.com/VivaLaVent/ps5-bazzite-deck/pull/315)
are useful transport evidence: the Linux DRM-bridge change recorded the same
HDMI-controller program sequence before and after on an original CFI-1002A
with FLAVA3 through mode changes, a replug, and sleep/wake. It does not test
Dolby signaling from a Sony OS app. The earlier
[PR #241](https://github.com/VivaLaVent/ps5-bazzite-deck/pull/241) decodes
the GameOS program format and register names from a 13.60 capture; its own
report says its 42 KUnit tests passed and that it was not run on a console.
Pleazyng independently names and validates those wire fields in
[`sony_hdmi_protocol.hpp`](../native/sony_hdmi_protocol.hpp) and
[`sony_hdmi.cpp`](../tests/sony_hdmi.cpp). It does not copy the
GPL-2.0-only kernel header.

For Sony OS app-side evidence, [@enricobuehler's `client-ps5` capability
check](https://github.com/punktfunk/client-ps5/commit/2ebd13213a4bcd545244e2a6b2849d7298eb58d9)
reads the VideoOut capability word, and [@KrisEnigma's HDR10
scanout](https://github.com/punktfunk/client-ps5/commit/2a5663084f6ecb909b55237b8e3e392eb396ceed)
registers and flips PQ buffers. Both commits are in the
[`test/console-1225` branch](https://github.com/punktfunk/client-ps5/tree/test/console-1225).
Pleazyng's existing [`videoout_link.h`](../native/videoout_link.h) uses the
measured VideoOut capability query as output evidence. The `0x80` bit
identifies BT.2020 PQ capability; it does not send Dolby VSIF or expose ICC
command 0. HDR10 buffer registration also depends on the package declaring
`param.json.attribute & 0x20000000`; the pinned source has the bit and both
title preparation and release verification now enforce it. The
`plz_dv_owner` callback remains the app's boundary to an independently
provided display owner.

## What worked on another PS5

On October 24, 2026, Bryan Hoban published the
[FLAVA3 transport](https://github.com/dangerouslaser/linux-ps5/commit/b67d95f52056e8102728534c6cad96c31e5b75e5)
and a [PS5 Pro test report](https://github.com/dangerouslaser/linux-ps5/blob/6f8475536ac7002bc72f8ab77d925ed19a7d391c/README.ps5.md).
The report describes CB1 Kodi, PS5 Linux 7.3, an LG B4, Profile 7 FEL,
3840 × 2160 at 23.976 Hz, TV-led Dolby Vision and TrueHD Atmos. The author
checked pixel integrity at the DP sink and TV. That is independent hardware
evidence for this converter. Pleazyng has only been tested in software here.

The PS5 GPU feeds a DisplayPort stream to a separate HDMI transmitter. The
working Linux implementation inserts the vendor packet at the transmitter
after video setup. Its function named `sceHdmiSetDolbyVsif` was added in
that Linux commit. Finding the name there establishes no Sony OS export.

| Path | Observed or proposed packet layout | Confidence |
| --- | --- | --- |
| FLAVA3 under the tested PS5 Linux port | One contiguous 31-byte transfer at 0x72c0, including header and checksum. The Dolby carrier uses bit 2 and AVI uses bit 6 for resend. | High for the source and slot selection. Independent hardware report for PS5 Pro. |
| GameOS HDMI bridge program format | ICC service 0x10, command 0, followed by typed bridge program operations. GameOS names 0x72c0 as the Forum VSIF bank and its enable bit as bit 7; the Dolby carrier's bit 2 use is a separate Linux-tested path. | High for the decoded GameOS capture and Linux tests. The 13.60 helper transport below now uses this program sequence for app-side Dolby carrier writes. |
| FLAVA3 HDMI Forum ALLM | Header and payload split around the checksum byte. Slot enable and resend use bit 7. | High for the [pinned Linux driver](https://github.com/ps5-linux/ps5-linux-patches/blob/309a293991c1c619513d827a2cb5ac4dd685c2c0/linux.patch). |
| VERDE | The reported Sony OS ALLM sequence contains eight bytes starting at the version field. The experimental implementation needs 30 bytes there. | Unknown whether the additional 22 bytes are usable or the Dolby packet survives. |
| GPU packet translation | BC-250 patch 0048 places Dolby in GSP3 and AVI in GSP6. | High for the layout in that source. Unknown whether either PS5 converter forwards it. |
| Sony OS VideoOut | No documented app call for this packet found. | Unknown for undocumented entries. |

The wire prefix for the tested Standard format is `81 01 1b 4b 46 d0 00 02`
followed by 23 zeros. The 27-byte count excludes the three header bytes and
checksum. The low byte of the sum of all 31 bytes must be zero. A correct
OUI alone is insufficient. The picture must also be the corresponding
byte-preserved RGB8 tunnel with embedded metadata. Never apply this packet to
the playable fallback picture.

The previous Pleazyng Linux code followed the ALLM branch and synthesized the
missing checksum in the test sink. The updated emulator captures the vendor
bytes on the actual slot pulse. It also tests conflicting ALLM and static HDR
state, exact transfer length and rollback. The AVI checksum remains modeled.
See [driver tests and build](README.md).

## Which Linux interface the player selects

On a connected amdgpu DisplayPort link the runner recognizes either the
dedicated `PS5_HDMI_DV_STANDARD` property or the PS5 Pro kernel's pair of
`DVBRIDGE_DV_STANDARD_LAB` and `DVBRIDGE_HDR10_DEEP_COLOR`. The latter
requires GPU ID 0x13da and DP-1. The
[driver's connector check](https://github.com/dangerouslaser/linux-ps5/blob/6f8475536ac7002bc72f8ab77d925ed19a7d391c/drivers/gpu/drm/amd/display/amdgpu_dm/amdgpu_dm_dv.c)
also requires HDMI HDR support, which its
[controller implementation](https://github.com/dangerouslaser/linux-ps5/blob/6f8475536ac7002bc72f8ab77d925ed19a7d391c/drivers/ps5/hdmi.c)
limits to FLAVA3. No general-purpose DP adapter is enabled. A connector
offered by the compositor, a granted lease, validated EDID, full RGB and
a successful atomic test are still required. The bridge property reports
requested KMS state. It cannot attest to downstream TV reception.

## Quick check on the console

1. Connect the PS5 directly to the TV. Select fixed 4K SDR, full RGB and
   disable VRR. Stop playback and any running diagnostics.
2. Open **Playback → Advanced → Playback diagnostics → Onboard HDMI → Check display and save**.
   Leave the menu open for three seconds. No movie or external controller
   is required. Circle cancels the check.
3. Read the path shown on screen. The app writes `pleazyng-hdmi-check.json`
   in its data directory, separately from `pleazyng-playback.json`. Copy
   the file before repeating the check. The next check replaces it.

The check reads the live display and timing and keeps normal video visible.
It prepares tiled 4K bars and exercises controller setup, reveal and cleanup
in simulation. A pass requires at least two retired flips, five matching
replies, successful restoration and the same display and timing at the end.
A blocked check records the reason without reusing results from earlier bars.
If the display changes, reopen Onboard HDMI after the picture settles.

`controller: no-transport` means this build has no registered display owner.
A successful rehearsal is possible in that state. It sends no Dolby vendor
packet. The separate **Onboard test bars** action appears only with a
matching exclusive offer. Start the external capture before confirming that
action. The app saves its result to `pleazyng-hdmi-onboard.json`, including
the driver result and acknowledgement counts. Even a successful submission
leaves `hardwareVerified` false until independently checked against the capture.

## Direct Sony OS experiment

The public PS5 [device list](https://www.psdevwiki.com/ps5/Devices)
includes `hdmi`. The independent 14.22
[HDMI command inventory](https://github.com/ZigZagBoi1/V14.00-v14.23-Research/blob/e19f11a96b68455773ddaad1f6eb6a9827a22cee/details/kernel-decomp/decomp_ioctl/ioctl__hdmi.c)
shows a two-byte off/on selector (`0xc0028d29`) labelled ALLM. The
[label is inferred](https://github.com/mja00/ps5-research-shit/blob/8ebe495a9ee98db9d8a68c8f7860747177eac467/14.22/quality3/names_q2.json).
Its actual effect and application access are unknown. A separate
[ICC HDMI handler](https://github.com/ZigZagBoi1/V14.00-v14.23-Research/blob/e19f11a96b68455773ddaad1f6eb6a9827a22cee/details/kernel-decomp/decomp_ioctl/ioctl__icc_hdmi.c)
exposes requests for HDMI service 0x10 types 0x100 and 0x101. The first
returns one byte of unknown meaning. The second takes a one-byte selector
and returns a block. Neither accepts a type-zero command list. The
[PS4 display experiments](https://github.com/unemu-org/openprospero/blob/d9379efe301580c8dd6f4ac3735847a2b6bcdfcc/docs/research/t2-av-devices.md)
use a different video configuration size. No PS4 layouts, unnamed pointer
commands, arbitrary request numbers or raw register writes are tried here.

1. Use a direct connection, a Standard DV and ALLM capable sink, fixed
   4K60 SDR and full RGB. Set ALLM and VRR off in system settings first.
   Stop playback and other tests. Keep the system version unmodified.
2. In **Playback diagnostics → Onboard HDMI**, check the reported version
   and access. This opens the two character devices read-only and closes
   them. Only 14.22 allows the separate single-byte ICC query. On 13.60
   the ICC access check stops after opening the device. Save the measurements
   if either device denies access.
3. On 13.60 and 14.22, **Test game mode for six seconds** requests ALLM off,
   on, then off in two-second windows. The app opens the HDMI node under its
   normal permissions. Circle cancels. No previous setting can be read back.
   If cleanup fails or the app exits abruptly, reselect ALLM off in system
   settings. Use **Save measurements** before reopening the experiment.
4. For a synchronized capture use the three-record format below. Add
   `elapsedMs` to each row relative to the first off request. Sample near
   1000, 3000 and 5000 ms. The checker requires samples at least 250 ms
   inside each window. A TV preset change alone is inconclusive.

```sh
python3 -B ps5/hdmi/vendor_path.py sony-control measurements.json --windows windows.json
```

`driverAcknowledged` records the return codes. `allmObserved` requires the
Forum bit to follow the off/on/off pattern in the supplied samples.
Neither flag establishes Dolby Vision or validates the source of a capture.

## Onboard Dolby controller

[The command encoder](../native/dv_onboard.hpp) and the
[ICC transport](../native/dv_icc.hpp) are separate. The encoder creates
only the HDMI enable, clear and FLAVA3 video mute commands. The transport
constructs the complete service 0x10 type-zero envelope, including its
transaction ID, little-endian length, zero padding and 16-bit byte sum. The
four unsent command lists in `dvSequence` remain **pre-framing** references.

[The display arbiter](../native/dv_display_port.hpp) matches the current
normalized EDID, VIC and hotplug generation. It requires an exclusive fixed
TMDS link with unmodified full-range 8-bit RGB, SDR scanout, no overlays,
colour transform, dithering, VRR or scaling. VERDE remains bench-only.

The display owner must outlive the session. Calls run under the player lock,
so the owner must never call back into the player. A rejected enable or
unmute, a changed EDID or timing, or loss of the lease blocks every
subsequent reveal until the lease has been released and reacquired.


| Stage | Action | Failure behaviour |
| --- | --- | --- |
| First selected frame | Reserve the display, mute, program the packet banks | Suppress the packed frame and return the display for recovery |
| Matching VideoOut retirement | Reveal only after that exact marker | Attempt mute and clear or request a new modeset |
| Later frames | Verify the generation and continue embedding per-frame metadata | Lose the lease on output change |
| Stop | Mute and clear the vendor slot | Request a fresh modeset on failure |
| Handback | Restore ordinary output on a normal surface | Require a new display generation before reuse |

The five commands are synchronous. Each has a 100 ms deadline, including
intervening messages. This is a player limit pending physical timing data.
The implementation polls for a missed interrupt, forwards notifications,
rejects malformed replies and excludes stale transaction IDs. A timeout or
ambiguous mailbox state blocks further use until the controller owner has
drained or reset the channel. A well-formed negative status can still allow
a clean rollback.

### Display driver query

The display owner can retain all mailbox resources and handle each
controller request itself. Construct `icc::DisplayArbiter(submit, context,
restore)` for this route. It has no mailbox, doorbell mapping, interrupt
handler or sequence counter in the player. The sender and the return
callback must remain alive until shutdown. The owner must check the
generation under its display lock, serialize with all other senders and
handle system events. A transport fault retires that display generation.
The player never automatically resends via a different transport.

The `icc::Query` adapter takes the context, generation, separate aligned
2,032-byte request and reply buffers and the time budget in milliseconds.
The request contains one of Pleazyng's fixed commands. A successful return
of zero means the host has applied framing, validated the reply checksum
and consumed that checksum as in the public Linux `icc_query` interface.
The adapter must leave the submitted bytes, including their checksum and
ID, in the request buffer. Pleazyng verifies the request, length, ID,
service, type and remote status before proceeding. Mute, packet setup and
reveal can have identical success replies except for their IDs. Reusing
an ID within that sequence or its rollback invalidates the channel. A
successful reveal starts a fresh ID window for shutdown because the
shared counter can wrap during a movie. The host must enforce
the budget including lock acquisition. The caller can reject a late
return but cannot interrupt a blocking driver. The reference Linux
timeout is 12 seconds, so a port must provide a bounded implementation.

`dvIccManaged` identifies this path. On a managed movie run,
`dvIccDriverCalls` counts attempts and `dvIccDriverResult` records the
last callback return code. `dvIccRequests` counts only calls that returned
success within budget with the complete expected request envelope.
`dvIccReplies` counts correlated replies, including firmware refusals.
A timeout leaves the hardware outcome unknown. Never retry based on the
request count. A complete movie run needs five attempts, five validated
requests, five accepted replies and a clean handback. Compare the
independent capture before reporting a signal. Older measurement files
omit both driver fields.

Only the mailbox path reports
interrupt polling and notifications. The Linux reference test compiles
the original query, transfer, send and checksum routines with a 100 ms
test budget and simulated locks. The FLAVA3 model reads the bytes that
the reference sender actually wrote to its mailbox. It checks mute,
packet latch, reveal and clear before returning success. The test sends
a valid setup without first muting and requires the receiver to reject it.

```sh
python3 -B ps5/hdmi/emulate.py /path/to/pinned/linux.patch
```

This also exercises the application owner binding through the reference
query implementation without a movie. It substitutes the reference driver
and simulated receiver for the missing Sony OS submission route. Passing
`PS5_LINUX_PATCH` and a real clip to `videoout_wire.sh` also connects that
test object to the decoder. No part of the Linux test object ships in
the PS5 application.

### Earlier HDMI receivers

The FLAVA3 controller and its in-app rehearsal select the HDMI 1.4b
packet for version 0, long version 1 or short version 1 with a zero
low-latency field. This follows the
[LibreELEC-Hades signaling description](https://github.com/hadesdevls/LibreELEC-Hades/blob/main/docs/how-it-works.md#dolby-vision-with-the-hdmi-14b-signaling).
Full RGB selection, an advertised timing and the 2160p60 bit at 60 Hz
are required. The unmodified 4K picture and embedded metadata are the
same when the display management versions agree. Keep external injectors
configured for the Dolby OUI off this path.

The EDID separately identifies the display management version. A version 0
Dolby block carries the major version in the high nibble of byte 16 after
the OUI. Versions 1 and 2 encode it as two plus bits 4..2 of the first byte
after the OUI. The player records it as `dvBridgeDmVersion` and follows
[Hades metadata selection](https://github.com/hadesdevls/LibreELEC-Hades/blob/main/docs/how-it-works.md#what-is-sent-as-metadata).
On DM2/3 sinks it retains L1, L2, L4 and L5 and omits the CM4 extensions.
DM4 and later retain the supported CM4 extensions. Validation still covers
all source blocks. Compute the metadata identifier and CRC from the selected
payload. Only compare complete RGB rasters between runs using the same
metadata selection.

At 4K24 the 24-byte HDMI VSIF payload carries HDMI VIC 3 and the AVI VIC
is zero. At 4K60 the AVI VIC is 97 and the HDMI VIC fields are zero.
The slot is zero-filled past the declared length. The analyzer must
observe the exact extended packet for `dvHdmi14b=true`. An ordinary
five-byte HDMI 4K announcement is insufficient. Verify the signal and
the recovered picture on a physical receiver. For a continuous recording,
use the [HDMI trace checker](../../docs/maintainers/hdmi-capture.md) with
`--mode standard-dv-hdmi14b`. It resolves HDMI VICs from the VSIF,
checks every refresh against the timing, and accepts the same RGB24
metadata prefixes and picture references as the Dolby OUI mode.

### VideoOut ownership in the native player

The renderer accepts a platform owner through
[`dv_owner.h`](../native/dv_owner.h). A linked driver calls
`pleazyng_dv_bind_videoout` once with its process-lifetime operations.
The [Sony OS driver](../native/dv_sony_driver.hpp) registers this interface
on eligible firmware. Binding and a live display grant are separate checks.
The linked driver must own the display policy and the managed ICC service. It must return
zero from `claim` only after atomically reserving the same live generation
for this application. The inspect callback receives the existing VideoOut
handle. It must report the controller's actual properties and normalized
EDID. A receiver's advertised capabilities alone cannot establish those
properties.

The renderer independently checks VideoOut timing, SDR status and the
entire live EDID before publishing the offer. It samples the mode on both
sides of the EDID read. A change during inspection, a mismatched EDID
or an invalid driver snapshot retires even a generation the player has
never published. Temporary read failures still use bounded retries.
The status screen reports a submission only while that generation is
held and matches the live display and timing. The first selected picture claims
the generation before mute. A denial sends zero commands. After the first
packet setup the renderer rechecks the link before it copies or selects
a packed surface. It checks again before reveal. Movies and test bars
compare every EDID byte with the validated copy from startup without
allocating memory per refresh. HDR and
refresh changes withdraw an unclaimed offer and defer while the controller
is held. Closing the port stops the session before closing VideoOut. The
restore callback queues the ordinary surface and display policy. A dirty
handback requires a fresh modeset before the next offer.

On disconnect, call `pleazyng_dv_invalidate_videoout(generation)` immediately.
Once a new mode has settled, call `pleazyng_dv_refresh_videoout()` to request
a new sample on the render thread. Increment the generation even when the
same TV reconnects. Calls from controller callbacks must never wait on
the player.

VideoOut applies the disconnect and mode change checks to the registered
controller on both transports. A mode change withdraws an unused offer.
An active lease blocks that change until handback, even after unplug.
The direct mailbox owner publishes the next generation itself. Only the
managed owner receives a request to inspect the display again.

When the owner supplied a VideoOut sample, the manual movie and test bars
controls compare it with the live refresh token, colour fields, dynamic range
and flags before arming. A change between 23.976 and 24 Hz fails this check
even though both use VIC 93. The player also rechecks the selected mode at
submission and retirement.

Repeated inspections of an unused generation temporarily block claims.
The same generation can resume only with identical EDID and active timing.
A different link, a modeset, a denied reservation, a hotplug or a handback
requires a fresh generation. The renderer retries an unsettled timing, a
temporary EDID read failure or an inspect result of `-EAGAIN` or `-EBUSY`
after 1, 2, 4, 8, 16 and 32 flips. A driver refresh supersedes the delay.
No timer retries an ICC command.

### Test the controller without a movie

Use **Playback diagnostics → Onboard HDMI → Rehearse test bars** on a
supported display. This runs a three-second simulation on real menu flips.
The menu stays visible. Check the saved report for `dvBarsRoute=rehearsal`,
five controller replies and a successful reveal and restoration. A rehearsal
cannot provide evidence of HDMI output.

With a live controller offer, **Onboard test bars** starts a separate
30-second test. The player claims the generation, mutes and programs the
packet banks before replacing the first frame. Only a matching retirement
can unmute. Circle, losing the port or a failed flip stops the session.
The player requests display restoration on release. The separate external
test continues to send RGB only. No mode silently changes routes.

Use fixed 3840 × 2160 SDR and full RGB. VideoOut supports measured refresh
tokens for 23.976, 24, 29.97, 50 and 59.94 Hz in this test. The EDID must
advertise the exact timing and UHD high-rate support for 50 or 59.94 Hz.
The packet generator supports 25 Hz, but VideoOut has no verified token for
that timing. Capture the first and steady RGB24 frames plus the full AVI
and VSIF including checksums. For HDMI 1.4b, supply the 28-byte VSIF without
the extra three bytes of transmitter bank padding.

```sh
python3 scripts/ps5_hdmi_capture.py --capture bars.rgb --report pleazyng-playback.json \
    --avi "$AVI_HEX" --vsif "$VSIF_HEX"
```

The check requires an onboard report to have a completed timer, five
acknowledged commands, matching packet type and timing, and matching RGB
checksums. Sampled packets do not establish continuous signal integrity.
Use a separate receiver or trace to confirm continuous output.

The host tests exercise this interface with the generated VideoOut runtime,
a simulated port and a separately compiled reference query. They cover the
Dolby OUI and HDMI 1.4b packets. These tests do not grant hardware access.

### Platform integration boundary

The normal Sony OS build samples VideoOut timing on both sides of the
live EDID read. It requires a matching offer from an independent display
owner before it can arm the transmitter. A read-only probe never registers
as an owner or asserts a converter type. The standalone ALLM control stays
behind its explicit test action.

```sh
python3 -B ps5/hdmi/vendor_path.py readiness pleazyng-playback.json
```

The status describes the instant of export. A retired session has separate
transaction counters and an independently captured signal.

| Measurement | Meaning |
| --- | --- |
| `dvControllerVic`, `dvControllerEdidBytes` | Live timing code and size of the normalized display data |
| `dvControllerBound` | A display driver registered with the player |
| `dvControllerReady` | The driver currently offers this exact display and mode |
| `dvControllerStatus` | Reason for unavailability, or ready, armed or submitted |
| `dvBridgeConsoleVsif` | The onboard movie path accepted a vendor packet and revealed a frame |

On a stock installation expect `no-transport`. With a driver present,
`changed` means the link changed during inspection. Refresh once settled.
An active session holds its lease, so it cannot make another ready offer.
A submission still needs an independent HDMI capture.

The following interfaces belong to Pleazyng. A driver that cannot submit
a command should return `-ENOTSUP` before any device change. The player
records a local refusal and requests restoration. The ICC request type
is zero. Type `0x4000` belongs to the reply. The earlier adapter generated
status `0x8037` locally. It was never an observed firmware response.

1. Use the driver query above when the owner can provide it. For the
   direct mailbox route the owner supplies two lifetime-pinned resources,
   a 4 KiB ICC page and the corresponding doorbell register window. The
   player does not locate or map them. Every sender and the interrupt
   consumer must share one `icc::Arbiter`, including the transaction ID
   sequence. The normal handler must defer service while a transaction owns
   the channel. A separate lock in an application cannot serialize against
   an unrelated system driver.
2. For direct access construct an `icc::DisplayArbiter` with the shared bus
   and nonblocking callbacks to copy notifications to the host queue and
   schedule normal display restoration. For either route register one
   process-lifetime owner with `icc::install`.
   No callback can reenter the player. From the display thread, use
   `publish(link, sink, &active)` with the measured Link, Sink and active
   VideoOut sample for one generation. Publishing without a mode only
   permits the manual experiment. Call `withdraw` before reconfiguration
   and wait for handback if busy. Call `invalidate` immediately on unplug,
   including reconnects with identical EDID.
3. **Playback → Advanced → Dolby Vision → Auto** lets either foreground decoder
   request the published output on a supported 3840-wide picture. Off,
   preview panes and already bound presenters skip automatic selection.
   Decoding may start before the display grant or tile map arrives.
   Playback continues on the compatible path until both are ready.
   A failed or stopped attempt stays off until a seek or a new title.
   Off uses the original compatible base transfer for P7 and P8. P5
   still needs the IPT conversion because it has no such base. Manual
   probes and rehearsals take precedence. **Onboard HDMI → Onboard Dolby
   Vision** remains available for an explicit test. Both paths pin the
   grant generation and check the live display again before sending a
   command. A failed claim leaves ordinary playback available.
4. `dvBridgeAutomatic` records how the session started. Check `dvIccRequests`, `dvIccReplies`, `dvIccRemoteStatus`,
   `dvIccError`, the notification, stale and polled counts, and the
   independent video capture. Acknowledgement alone cannot establish the
   packet on the wire or reception by a TV.

### Sony OS ICC helper transport

The packaged app carries two embedded helper payloads and, when the hub starts,
registers a process-lifetime `plz_dv_owner` with `pleazyng_dv_bind_videoout`.
The owner offers a live 4K SDR Standard DV link through the measured VideoOut
queries and proxies each validated service-0x10, type-0 controller request to
the helper over loopback TCP 19124. The app's worker selects the payload from
`kern.sdk_version` and launches it through the console's loopback ELF loader
(TCP 9021); the game process itself does not import payload-CRT kernel
helpers. Only framed HDMI commands reach the mailbox: the helper rejects
another service or type and verifies the request checksum before touching the
device.

The 13.60 helper is built with payload SDK v0.42 and was validated on the
console; it reads the kernel ICC state pointer at link offset `0x3bef3c0` and
the doorbell offset global at `0x3bef3c8`. The 14.xx helper is built with SDK
v0.50, whose CRT accepts 14.00, 14.10, 14.20 and 14.22; it uses link offsets
`0x3c1f440` and `0x3c1f448`, derived from the 14.22 kernel globals
`0xffffffff83e2f440` and `0xffffffff83e2f448` at text base
`0xffffffff80210000`. The SDK maps 14.00/14.10/14.20/14.22 to the same kernel
layout. Both series use the driver's mapped ICC page and doorbell window
(doorbell offset observed as `0x108000` on the 13.60 test console), write the
request in 32-byte chunks with the `0x3600` status read, set SOW, ring the send
doorbell, and poll mailbox `+0x800` for a reply with the same service,
type|`0x4000` and transaction ID. The kernel interrupt handler performs the
completion acknowledgement.

Each submission first quiesces the normal kernel ICC entry points. The helper
requires the driver's availability byte to be 1 and power flags `0x1081`,
`0x1082` and `0x1084` to be 0, clears only the availability byte to 0, and
waits for the kernel ICC mutex
(`state+0x70`), busy byte, SOW and SOR to stay idle for fifteen 100-us
samples. The 13.60 dispatch path at `0xffffffff8b3ff490` uses the same flags
and locks `state+0x70`; the 14.22 dispatcher routes callers that
observe `0x1082`, `0x1081` or `0x1084` to `icc_query_wait_response`, which
does not treat `0x1082` as a gate and still submits to the mailbox. Leaving
it unchanged keeps racing callers in the locked dispatcher path while the
availability check blocks new callers with status 6. The helper then reserves
the query buffer with SOR=0, performs the transaction, and restores the
availability byte in the same exit path. A process-lifetime `flock` on
`/tmp/pleazyng-icc-helper.lock` prevents two Pleazyng helpers from owning the
mailbox at once. No blocking client I/O occurs while the flags are altered;
each transaction window is bounded by a short reply timeout for the one
retry. Kernel slow-path callers and shutdown/suspend senders that have already
passed the availability check can still overlap this window; the quiet
mutex/busy check narrows that race but true in-kernel arbitration would need
the kernel dispatcher itself (no caller-reachable service-0x10 type-0 ioctl).
The helper still does not share the kernel's transaction-ID sequence; it relies
on the kernel rejecting or retrying around the quiesced window. The app-side
driver logs state transitions (`dv owner:` lines for bind, helper connection,
inspect reason, offer, claim, query id/length/status and release) to the
normal Evo log so a later captured run can show why an offer did or did not
form.

Observed on the 13.60 test console (FW build `0x13600007`, LG C6 on HDMI 3):

- The FLAVA3 controller accepted framed mute-on/mute-off and VIC 97 Standard
  Dolby Vision enable/disable programs with zero status. A 20-second enable
  window with no tunneled picture made the operator see the TV's Dolby Vision
  badge and a black picture; disable restored the picture.
- The kernel's own fan service (service 0x0a) polls the same mailbox. The
  quiesce gate excludes normal dispatcher clients during each helper attempt;
  a caller that arrives then receives status 6 and retries normally.
- The app driver bound (`dvControllerBound:true`) and the helper started from
  the app. A jailed start reported `dvControllerStatus:"no-live-edid"`:
  VideoOut query module loading failed before the app's promotion and was
  cached. `videoout_link.h` now retries that load after promotion and caches
  only the module handle. On a clean ShadowMount launch with `/data` mapped,
  the app's self-elevation completed (`uid=0`, `captures=ok`) and its helper
  listened. After promotion, the operator reported seeing the synthetic
  Profile 7 FEL test pattern while the TV was in Dolby Vision when the app
  played `/av_contents/video/dv-test.mp4`. The last captured telemetry
  before that report still showed HDR10 scanout and no helper query rows, and
  a fresh run was not captured, so the in-app automatic route still needs one
  captured `dvControllerReady:true` with matching helper queries (`dv owner:`
  and `query id=...` log lines) and TV confirmation before it is called
  formally qualified.

The 14.xx helper layout is static evidence from the 14.22 kernel analysis. No
14.xx console was used for this change, so 14.00/14.10/14.20/14.22 display
ownership and packet acceptance remain hardware-qualification items; the
normal compatibility path stays active if the helper or capture does not
qualify.

### Evidence and provenance

This is an independent implementation informed by the published
[PS5 Linux driver](https://github.com/ps5-linux/ps5-linux-patches/blob/309a293991c1c619513d827a2cb5ac4dd685c2c0/linux.patch).
The protocol research and implementation were performed together. There
was no formal separation of research and implementation teams. The host
test compiles the pinned Linux HDMI serializer and ICC sender as a separate
reference executable. It compares 50 pre-framing command lists and 52
complete mailbox messages, including both padded FLAVA3 mute states.
The app does not link the Linux driver.

`ps5/tests/icc.cpp` injects errors into memory-backed registers using the
production access widths. The Linux host VideoOut test additionally forks
a separate receiver on shared memory. It checks the five requests, including
ID wrap, and replies without interrupts. The player exercises the registered
port, both framebuffer paths and handback. Neither test maps a device.

On a Linux host, supplying the decoder fixtures to
[videoout_wire.sh](../tests/videoout_wire.sh) also runs the two-process
test against actual decoded pictures. With `PS5_FEL_CLIP` and
`PS5_DV_KIT`, each 24-picture run must match the independent analyzer
raster checksums. With `PS5_FEL_LONG_CLIP`, the 2,880-picture run holds
the same display generation throughout. The controller must acknowledge the
same three startup commands once for the entire clip, followed by two
shutdown exchanges and one clean handback. Only the short tests read
back every pixel.

The short P7 test also exercises the three-slot playback queue. Enable
`PS5_DV_PACED=1` for the long paced run with a separate controller.
See [the timing measurements](#check-frame-deadlines-with-real-decoding).

## Check an automatic onboard session against an HDMI analyzer

Use this procedure to match an automatic session to the physical HDMI signal.
The bundled Sony OS driver registers the owner. Confirm a live controller
offer and matching generation for this session. An exported or synthetic
controller result alone cannot prove a Sony HDMI packet.

When a bound display grant is available, this check rejects rehearsals,
external controllers and captures with an unconfirmed stop or restoration.
Leave **Dolby Vision** on **Auto**, play one uninterrupted fixture, stop the
movie and save the measurements before starting another test.

Record three settled HDMI observations in order, before playback,
during the movie and after normal output returns. Use a JSON array of
three objects. Each needs the complete AVI packet in `avi` and a list
of all vendor packets in `vsifs`, as hexadecimal strings including the
headers and checksums. For the middle observation also include `bits`
as the measured bit depth and `drm` as the static HDR packet or an
explicit JSON null when the analyzer confirms its absence. Keep the
same VIC for all observations. Use the same capture clock to align
each observation with the session.

```sh
python3 ps5/hdmi/vendor_path.py onboard measurements.json --windows windows.json \
  --require-automatic --require-realtime p7-120s
```

Use `p7-10s` or `p8-10s` for the shorter fixtures. Omit
`--require-automatic` to allow the manual onboard test. The check
requires five successful controller replies, consistent presentation
counters, and a single Standard Dolby packet on a full-range RGB8
carrier during playback. It rejects a lingering Dolby packet after
shutdown. A successful packet transition still needs a separate RGB
capture to check pixel integrity and a physical receiver check.
Neither the packet transition nor a controller reply sets
`hardwareVerified`.

### Check the full movie signal

Export the [per-refresh analyzer trace and RGB prefixes](../../docs/maintainers/hdmi-capture.md)
from the same playback, starting at the first displayed picture. End the
capture at the end of the last picture's duration. Include every repeated
refresh. Use raw AVI and vendor data islands or TERC4 symbols. Include an
explicit null for the absent static HDR packet. Supply the actual link
rate. For example, a 59.94 Hz link with the long FEL clip uses this check.

```sh
python3 ps5/hdmi/vendor_path.py onboard measurements.json --windows windows.json \
  --require-automatic --require-realtime p7-120s --refresh 60000/1001 \
  --trace analyzer.jsonl --carrier-prefixes prefixes.rgb
```

The report requires 2,880 pictures and 7,200 refreshes for this pairing.
Every refresh must match the active window's AVI and vendor packets.
Each retired picture contributes its one-byte metadata ID, two-byte
big-endian payload length and payload to the running CRC-32/ISO-HDLC
in `dvBridgeMetadataCrc32`. Held refreshes repeat the captured prefix
and contribute no extra record. The checker also compares the number of
payload changes. A match establishes consistency between the supplied
records. It cannot authenticate the capture, check pixels outside the
prefix or prove that the TV displayed the intended image.

## Rehearse the controller with normal video

1. Connect a Standard Dolby Vision TV. Use fixed 3840 × 2160 SDR at 24 or
   60 Hz. Open **Playback diagnostics → Onboard HDMI**. Only the separate
   game mode experiment requires ALLM and firmware 13.60 or 14.22.
2. Select **Rehearse onboard Dolby Vision** and play a supported 4K source
   within 60 seconds. Use an uninterrupted 2,880-picture segment. The player
   continues showing the normal picture. To finish early, stop playback or
   select **Stop**. The first retired picture releases the simulated mute.
   The model checks the transmitted bytes at both resend pulses and checks
   the clear operation on shutdown. All controller transactions stay in memory.
3. Use **Save measurements**. Repeat with **Rehearse with direct buffers**.
   This second run also requests a new SDR VideoOut buffer set. It writes
   packed pixels into available slots while continuing to submit the ordinary
   video frames. Neither run tests the colour path of the packed signal.
4. Check each saved file from the repository root.

```sh
python3 -B ps5/hdmi/vendor_path.py rehearsal pleazyng-playback.json
```

The checker accepts a clean manual stop after at least two pictures or
automatic completion after 2,880. It rejects a failed reset, an impossible
registration result and any assertion of console Dolby transmission.
`directPacked` counts retired pictures prepared in the extra allocation.
A registration error or a busy pool falls back to heap storage.
`elapsedMinusSourceUs` compares elapsed time between the first and last new
picture with the change in source PTS. `intervalsOverSource` counts individual
gaps longer than their source interval. Include cadence, pauses and scheduling
jitter when interpreting this count. It is not a dropped-frame counter.
Check `skipped` and `held` separately. Rehearsal cannot prove TV reception.
A full rehearsal also returns `mailboxExercised=true`. It must record five
requests, five replies and one polled completion across an ID wrap. Older
exports remain readable with `mailboxExercised=false`.

### Check timing on the console

Run the matching clip from the beginning at normal speed without seeking,
pausing, or changing refresh rate. For the long Profile 7 clip, run

```sh
python3 -B ps5/hdmi/vendor_path.py rehearsal pleazyng-playback.json --require-realtime p7-120s
```

Add `--require-fel` to `rehearsal`, `session` or `onboard` for FEL fixtures.
It checks that every unique picture retired from the current session used FEL
reconstruction. Held refreshes and skipped pictures do not increment
`dvBridgeFelShown`. The checker reports this count as `felPictures` or null
for older exports. A Profile 7 label alone cannot distinguish MEL from FEL.
The app-wide `felReconstructed` and `felBase` counters include other playback.
A rehearsal measures processing only and cannot verify HDMI reception.

Use `p7-10s` for the ten-second FEL and MEL clips and `p8-10s` for the
Profile 8 clips. The check requires the matching profile, picture count,
source cadence, complete mailbox measurements and zero skipped pictures.
It compares every new flip retirement with source PTS relative to the
first one. Even a recovered stall fails if the peak lead or lag reaches a
picture period. Repeated refreshes of the same picture do not reset the
clock. `missedNextPts` compares each previous retirement with the next
observed source timestamp, so it excludes the final picture. The peak
measurements include that picture. Older exports lack this timing evidence
and only work without the flag. The test measures application retirement
timing. A display capture is still needed to check the HDMI signal.

### Direct buffer presentation

With an analyzer or the inline transmitter connected, **External Dolby
Vision → Try direct video buffers** also submits those packed surfaces.
VideoOut tries six 32 MiB slots, then four if registration or allocation
fails. If both fail, it retains the copy path. The saved report records
the accepted count in `dvBridgeSurfaces`. One slot protects the front. The decoder packs groups of
four rows into complete 64-byte cache lines. Each worker drains streaming
stores before the renderer embeds metadata, flushes the modified prefix and
requests a flip. If registration follows the first decode during preroll,
the render thread copies the queued raster into an unused registered slot
before the first timed flip. A seek can cancel the transfer. The renderer
checks the session and picture token again before accepting it. Metadata
still follows final frame selection. A late registration or lack of a free
slot keeps the original copy path. The previous front and submitted slots remain
pinned through a timeout. Only a matching 64-bit flip marker or closing
VideoOut releases the display's hold. This choice does not add a vendor
packet to Sony OS.

## Sony OS public symbol inventory

Reproduce the public symbol inventory without opening a device. From the
repository root, with the catalogue checked out beside it, run

```sh
git clone https://github.com/xdCloudy/PS5-13.60-Function-Stub-Library.git ../ps5-names
git -C ../ps5-names checkout --detach b2e8967e8d267f614fc89f330176c47a8b04dc32
python3 -B ps5/hdmi/vendor_path.py catalogue ../ps5-names
```

The global name map has 36,917 rows. The search finds no explicit VSIF,
InfoFrame, Dolby Vision, vendor-specific or HDMI packet name. None of 55
named sceKernelIcc entries mentions HDMI, display, video, monitor or I²C.
The narrower 13.60 inventory covers 24 VideoOut and AvSetting libraries,
486 records and 460 distinct identifiers. Of these, 334 have names and
126 are unresolved. All signatures in that subset are marked unknown.
This measures public coverage. Names cannot exclude an overloaded operation.

The [PS5 system module table](https://www.psdevwiki.com/ps5/Libraries)
lists `libSceDolbyVision` under ID `0x80000067`. That entry by itself
does not establish availability. The
[PS4 5.05 module inventory](https://github.com/ShawnTSH1229/pset4/blob/a0107f0e4ee8f3368b0fb7705988e3debfd21d8b/tools/SceModuleGenerator/ps4libdoc-5.05/system/common/lib/libSceDolbyVision.sprx.json)
has one unnamed export, `90q+kTvx-NE`. Its only VideoOut import reads
raw EDID. The corresponding
[AnyPS5 implementation](https://github.com/boykopovar/AnyPS5/blob/5e3c41539844675422c41f48fd23524d6c6972c4/core/libs/prx/libSceDolbyVision/Export.cpp)
is a placeholder. No function signature or packet writer follows from it.

The `inventory` result checks that identifier across every library, including
unnamed exports, and looks for Dolby Vision libraries and explicit packet
function names. On the revision above, neither the 302,338 confirmed export
records in 757 files for 13.60 nor the 11,700 historical 3.20-only records
in 99 files produced a candidate. The historical records are forwarders,
not evidence that a module is installed. New matches require separate
verification of their calling convention and effect. The app does not
load the candidate module or call the unnamed function.

* The named HDR and gamut metadata setters have no demonstrated contract
  for a type 0x81 vendor packet. The [AnyPS5 model](https://github.com/boykopovar/AnyPS5/blob/d4f5734a1c79b588a0b0a5b7f9fe2edc2ba21376/core/libs/prx/libSceVideoOut/InventoryExports.cpp)
  leaves those VideoOut setters unimplemented. It models content type and
  dynamic range as single fields at offsets 2 and 4 of a 64-byte options
  record. The model accepts types 0–4 and ranges 0–1. That is emulator
  evidence only.
* [EVO's firmware 13.60 test](https://github.com/sainsaji/EVO-PLAYER-PS5/blob/3d7804bf9cd7b08857f9b75057950193ef70df48/docs/hardware/hdr-sdr-switching.md)
  reports 0x80290016 for ConfigureOutputEx in a game. Acceptance of a media
  mode request did not establish a Dolby packet. Pleazyng's
  [identity step](../prepare.py) retains the [game category and intent](https://github.com/sainsaji/EVO-PLAYER-PS5/blob/3d7804bf9cd7b08857f9b75057950193ef70df48/projects/evoplayer/sce_sys/param.json).
* [Sony's ALLM instructions](https://www.playstation.com/en-us/support/hardware/ps5-4k-resolution-guide/)
  distinguish games from media apps. Use an ALLM-capable sink with fixed
  60 Hz and VRR off. Record the active mode, firmware, app, sink and time.
  Capture Off, Automatic and Off in Pleazyng, a game and a media app
  separately. Repeat each run with the same HDMI chain. Record the Forum
  packet separately from AVI content type. Either can change the TV's
  picture preset. Only the first demonstrates vendor packet handling.

## Measured kernel HDMI interface

Run the offline inventory against the
[public display sources](https://github.com/ZigZagBoi1/V14.00-v14.23-Research/tree/e19f11a96b68455773ddaad1f6eb6a9827a22cee/details/kernel-decomp/decomp_ioctl).

```sh
python3 -B ps5/hdmi/vendor_path.py kernel ../V14.00-v14.23-Research
```

To compare the application's generated ICC requests with the two driver
queries, run the following from the repository root.

```sh
tmp=$(mktemp -d)
c++ -std=c++17 ps5/hdmi/reference.cpp -o "$tmp/reference"
"$tmp/reference" --mailbox > "$tmp/requests.hex"
python3 -B ps5/hdmi/vendor_path.py kernel ../V14.00-v14.23-Research --mailbox "$tmp/requests.hex"
```

The comparison only reads local files. It checks the reviewed dispatcher
source digest after newline normalization. A different revision needs a
new review. The `mailbox` result checks frame lengths, padding and checksums
and compares service and command fields. Even an exact header match cannot
prove ownership, submission or receiver behaviour.

| 14.22 ICC HDMI operation | Service | Command | App input copied | Output copied to app |
| --- | --- | --- | --- | --- |
| Single byte | 0x10 | 0x0100 | 0 bytes | 1 byte |
| Block query | 0x10 | 0x0101 | 1 selector byte | 1,024 bytes |

Both operations initialize a private 32-byte request. All 52 generated
mailbox records use service 0x10 and command 0x0000, including mute and
restore. Their program lengths range from 12 to 112 bytes before padding.
Neither query can carry these programs. A higher-level operation that
constructs a vendor packet internally would need separate evidence.

The pinned files identify themselves as PS5 kernel 14.22. They contain
119 unique HDMI, 103 AV-control and two ICC HDMI literal cases or equality
tests. These counts include no-argument cases and exclude range bounds.
A case can return an error. The inventory gives no guarantee of application
access or exhaustive coverage. It reports missing files, the source versions
and whether a name map was present. `dispatchTargets` covers first
statements only. The separate `avControlIndirect` list adds six 24-byte
selectors from a bitmask and one 12-byte selector reached by fallthrough.
The six share one target labelled `gpu_ioctl_dispatch`. The seventh reaches
a target labelled `av_control_ioctl_otg_crc`. Names in this map are inferred.
The published call sites do not establish a way to provide a vendor packet.

The separate 13.60 analysis reported a resident FLAVA3/VERDE program builder
based on display initialization strings. The inventory does not inspect
that binary. It cannot reproduce the builder address or establish whether
Sony OS allows an app to submit a custom vendor packet. Absence of a Dolby
name or literal OUI cannot establish runtime support either.

The base ioctl surface is present in both firmware lines. The 13.60 text
report describes four cases shared with 14.22: `0xc0088d0b` (hdmi_data at
0x8b517c54), `0xc01e8d02` (timing at 0x8b517e56) with the same gate
structure as 14.22 (secmem flag at 0x8b56ed60, then two state checks,
before the shared 30-byte handler at 0x8ae773c0), `0xc0028d29` (ALLM at
0x8b517ec8) and `0xc0028d32` (content type). Only the unused link-config
case `0xc0108d2a` is 14.22-only. Presence in text does not establish that
an app open is accepted or that a record has a packet meaning.

The 14.22 HDMI dispatcher reads an eight-byte argument for the `hdmi_data`
case. The string labels a sleep channel. The function that receives the
argument is labelled `sceKernelCopyout`, but the listing only shows one
argument. The direction of any indirect copy remains unknown. A reported
940-byte internal record does not establish an inline
packet layout. A 30-byte timing record and a 30-byte vendor payload also
have different purposes. None of these ioctl records establishes an inline
ICC program transport. The separate 13.60 helper transport above reaches the
kernel ICC driver's mailbox directly; the player never substitutes HDMI
timing or game-mode records for a Dolby command. Keep HDMI timing, game mode
and vendor packet observations separate.

## Offline capture comparison

Export Pleazyng's PS5 measurements immediately after a completed probe.
The reference command checks the live EDID result, tiled carrier, active and
bracketing timings and the app's packet bytes, including supplied BCH and
TERC4 representations. It prints the FLAVA3 wire bytes, candidate VERDE bytes
and alternative DP envelopes. A saved EDID alone cannot supply the reference.

```sh
python3 -B ps5/hdmi/vendor_path.py reference measurements.json
python3 -B ps5/hdmi/vendor_path.py compare windows.json
python3 -B -m unittest ps5.tests.test_vendor_path
```

For each run select one settled refresh in each of the three windows in
time order. Supply every observed vendor packet for that refresh, including
coexisting OUIs. This synthetic control uses a constant AVI and toggles ALLM.

```json
[
  {"avi":"82020de600200861000000000000000000","vsifs":[]},
  {"avi":"82020de600200861000000000000000000","vsifs":["8101057dd85dc40102"]},
  {"avi":"82020de600200861000000000000000000","vsifs":[]}
]
```

Use hexadecimal wire bytes with checksum. Optional simultaneous observations
are `bridge` (the unpadded vendor packet at the converter latch, in HDMI
wire order), `gsp3` and `gsp6` (36-byte DP packets including padding).
Omit unavailable observations. Use null only for measured absence. Never
copy the generated reference into an observation. If only HDMI was measured,
origin remains inconclusive. The path labels refer to this specific pair of
DP slots and the observed converter bank. The three samples cannot rule
out other producers or detect intermittent drops.

For sustained tests, use the [continuous trace verifier](../../docs/maintainers/hdmi-capture.md)
with an independent matched raster, carrier prefixes and data islands.
Compare PCM, TrueHD, AC3 and E-AC3 over at least 30 seconds per track.
Hoban reports a metadata CRC error near nine seconds with AC3 passthrough.
Also check a repeated EDID notification, actual unplug, seek, SDR and HDR10
transitions. Keep hardware qualification separate from these offline tools.

## Upstream sources

* [@dangerouslaser](https://github.com/dangerouslaser) implemented
  [FLAVA3 signalling](https://github.com/dangerouslaser/linux-ps5/commit/b67d95f52056e8102728534c6cad96c31e5b75e5).
* [@Slip-Up](https://github.com/Slip-Up) contributed the PS5 Linux
  [FLAVA3](https://github.com/ps5-linux/ps5-linux-patches/pull/63) and
  [VERDE](https://github.com/ps5-linux/ps5-linux-patches/pull/81) controller work.
* [@humdrum725](https://github.com/humdrum725) published the
  [BC-250 DP transport](https://github.com/MastaG/linux-cachyos-bc250/commit/5fe2e00ba90ada4f924f464606a598d1cec520ff).
  [@van-i0](https://github.com/van-i0) supplied the earlier
  [HDR10+ slot work](https://github.com/MastaG/linux-cachyos-bc250/blob/248164d4695a8fb058e81851ab35df3fb5b8aa41/patches/linux-cachyos/0041-bc250-hdr10plus-vsif.patch).
* [@xdCloudy](https://github.com/xdCloudy) published the
  [catalogue](https://github.com/xdCloudy/PS5-13.60-Function-Stub-Library/tree/0b164967603b541b1c7f7d9679bc35f58659a407).
  [@ZigZagBoi1](https://github.com/ZigZagBoi1) published the
  [V14.00-v14.23 research](https://github.com/ZigZagBoi1/V14.00-v14.23-Research)
  with the 13.60 kernel text dump, the 14.22 name map and the
  `ioctl__hdmi.c` / `ioctl__icc_hdmi.c` / `ioctl__av_control.c` decodes
  that anchor the measured kernel interface section above.
  The AnyPS5 and EVO links above document the limits of the named interfaces.
  See [Pleazyng attribution](../../UPSTREAM_ATTRIBUTION.md).

## Run the sequence inside the native PS5 app

In **Settings → Playback → Advanced → Playback diagnostics**, choose **Simulate Dolby
Vision HDMI** and play a Profile 5, 7 or 8 video. This optional test samples
24 pictures. It can slow playback. Reopen diagnostics to see the result or
stop early. **Save measurements** writes the result to `pleazyng-playback.json`.

The decoder builds a 12-bit carrier for each selected picture. The simulator
checks the three metadata copies, models the FLAVA3 and VERDE vendor packet
images and checks the GSP3/GSP6 round trip. Only a matching retired VideoOut
flip advances the sample history. The test checks the connected display's
EDID again after each sampled flip. A missing Standard DV sink selects a
virtual TV. Saved EDIDs never authorize output. A forced test rate changes
only the simulation. Timing matches count live VideoOut observations.

After copying the JSON to a development machine, check the packet layouts,
presentation timestamps, flip markers and metadata ID progression with

```sh
python3 ps5/hdmi/vendor_path.py sequence pleazyng-playback.json
```

The prefix CRC covers the RGB bytes of the 3,072 pixels per metadata packet.
The export contains no frames or raw EDID. Samples can skip source pictures.
They do not measure sustained frame rate. The ordinary HDR or SDR picture
stays on the TV. Sony OS vendor packet submission remains unverified.

## Test a single carrier on Sony OS

Use this test to find out whether the PS5 preserves packed RGB bytes between
the application and the HDMI connector. It can show a distorted image until
the next flip. It sends **no Dolby vendor packet**. Skip this test without
a lossless analyzer. The simulator above works without one.

1. Connect an analyzer that passes the TV's actual EDID. Use a Standard DV
   display with full-range RGB support, select SDR and a fixed 1080p or 4K
   mode, and disable refresh matching for this run. Choose a clip matching
   the active resolution. Confirm the timing in **Playback diagnostics**.
2. Start recording the active picture in full-range RGB8. Choose **HDMI
   analyzer frame → Send one test frame**. Cancel is selected by default.
   Within 60 seconds play a supported Profile 5, 7 or 8 clip. Let playback
   continue for a few seconds. Do not pause on the test picture.
3. Reopen diagnostics. Look for **Frame retired**, then **Save measurements**
   before starting another test. A rejected flip, changed mode, different
   EDID, or missed picture is inconclusive. Check SDR and the timing before
   retrying. A saved or virtual display cannot arm this test.
4. Export one or more contiguous frames as headerless RGB24, top row first,
   without alpha, blanking, padding, scaling, compression or colour conversion.
   Each 3840 × 2160 frame occupies 24,883,200 bytes. A 1920 × 1080 frame
   occupies 6,220,800 bytes. Run from the checkout using Python 3.10 or later.

```sh
python3 ps5/hdmi/vendor_path.py scanout pleazyng-playback.json --rgb capture.rgb
```

The checker locates matching refreshes by full active-picture CRC-32 and
decodes the repeated metadata and packet checksums. Frame numbers start at
zero. A match gives evidence for the pixel path only. Check AVI, VSIF and
the absence of conflicting HDR separately with the [trace reader](../../docs/maintainers/hdmi-capture.md).
The app exports no picture or raw EDID. Keep the analyzer's recording local.

To repeat the host test with real HEVC decoding, generate the
[24-picture marked clip](../../tools/dv-engine/README.md) with three B-frames,
set `PS5_FEL_CLIP` to its absolute path and run `ps5/tests/dv_pinned.sh`
with the prepared player and locked FFmpeg source archive. The optional
MP4 check needs host FFmpeg development libraries with libavutil 59 or later.
It checks one analyzer flip and 23 ordinary flips on the modeled port,
then reopens the clip and checks all 24 analyzer flips.

For the full receiver kit set `PS5_DV_KIT` to the absolute path of the
extracted second edition directory containing `synthetic-p7-fel.mp4`.
Run the same pinned test. The loop also decodes the marked P7 MEL clip and
the first 24 pictures of 8.1, legacy 8.2 and both 8.4 files. It checks
the expected profile and compatibility ID, compares each complete 4K RGB
checksum from the analyzer against both staged and direct VideoOut, and
checks the two HLG encodings against each other. The controller rehearsal
leaves normal video visible and requires restoration on stop. Full
readback adds substantial work to every frame. Add `PS5_DV_TIMED=1` to
measure each complete single-layer clip separately, including
`Profile-7-MEL-10s.mp4`. Use `PS5_FEL_LONG_CLIP` below for the 120-cycle
FEL measurement. All these host checks use simulated ports and provide
no evidence of physical HDMI signalling.

### Check frame deadlines with real decoding

Set `PS5_DV_PACED=1` with `PS5_DV_KIT` for all six ten-second inputs or
with both `PS5_FEL_CLIP` and `PS5_FEL_LONG_CLIP` for the continuous 2,880-picture test. This
adds a separate run. The producer decodes and packs each picture into
the bridge. A display thread starts after five pictures with the large pool or
three with the small or late pool. It consumes
the matching tokens on a monotonic clock at the stream's exact PTS.
The producer waits for a slot when all slots are occupied. A render
tick after the first picture offers the direct buffers during queue fill.
The direct count includes a first picture copied into a registered slot
during that tick. Startup time includes that transfer. The default paced
test checks direct presentation from picture one and the scanout test
compares the first picture to a full-raster reference.
Set `PS5_LATE_OFFER=1` to reproduce a delayed render thread, where the
first flip registers the pool and three rasters use staging. The short
test exercises both timings.

The console decoder can now prepare up to four additional planar pictures
or one borrowed Main10 picture before entering the existing clock wait.
It drains when the next picture is due, the carrier queue fills, input
runs out, or the output path changes. Seek discards the queue. Only
packed pictures participate. Preview panes keep their own buffers.
The native decoder keeps displayed and queued Main10 surfaces out of
the target set for both Decode and Flush. Reconstructed FEL frames use
a separate, lazily allocated display ring. The Main10 hardware decoder still uses eight slots. The host timing test measures decode through simulated flip
with the reported `prerollPictures` depth. It omits the console's audio clock and GPU upload.

- `firstFlipUs` includes the initial queue fill, surface registration and
  startup commands. The final deadline excludes controller teardown.
- `notReadyAtPts` counts pictures the producer supplied after their PTS.
- `maxStarvationUs` measures the worst such delay.
- `missedNextPts` counts flips that finished after the next picture was due,
  including time spent waiting for the host scheduler.
- `producerMisses`, `wakeMisses` and `flipMisses` split those misses by
  the first stage to cross the deadline. A late picture is counted once.
- `maxWakeUs` measures from the later of readiness and PTS until the
  presenter can run. `maxFlipUs` covers presentation through retirement.

The clock never restarts to hide a stall. Late frames still go through the
same marker and metadata checks in order. The test does not emulate a TV's
refresh cadence or drop late frames. A zero process exit certifies the
picture sequence only. Count deadline misses separately from raw decoder
throughput and gaps between adjacent flips.

## Capture 24 decoded pictures on Sony OS

Use the same lossless RGB setup as the single-picture check. Choose fixed
3840 × 2160 SDR at 23.976, 24, 29.97, 50 or 59.94 Hz, full RGB and a live Standard DV display.
**Keep external packet overrides off.** The app samples one picture at a
time. Ordinary playback may appear between samples. This is a pixel test
and the console sends no Dolby vendor packet.

1. Start recording before arming the test. To avoid storing the full video,
   pipe the analyzer's raw RGB24 output into the first command below. Stop
   the producer on a complete frame and let the reader reach end of file.
   Use a new file name for each run. The index retains only checksums, packet
   counts and metadata identifiers. Keep the analyzer's HDMI packet log
   separately.
2. In **Playback diagnostics → HDMI analyzer frame**, choose **Send 24
   test frames**. Start the marked 120-second Profile 7 clip. The 60-second
   timeout includes starting playback. Avoid seeking, pausing or switching
   displays. Select the same menu item again to cancel.
3. Check for **24 / 24 samples** and **Complete**. Use **Save measurements**
   before starting another test. Compare the report with the index, or use
   the raw capture directly with the last command.

```sh
python3 ps5/hdmi/vendor_path.py record samples.jsonl --rgb -
python3 ps5/hdmi/vendor_path.py burst pleazyng-playback.json --index samples.jsonl
python3 ps5/hdmi/vendor_path.py burst pleazyng-playback.json --rgb capture.rgb
```

The checker matches distinct full-picture and metadata-region CRCs, packet
counts and metadata identifiers in order. It accepts adjacent refreshes of
one held sample and reports their zero-based frame intervals. A repeated
source picture with identical metadata is ambiguous. Use the marked clip.
This check cannot certify HDMI signalling, display processing or frame rate.

## Run the fixed 4K signal on Sony OS

The **4K HDMI test bars** option in **Settings → Playback → Playback
diagnostics** works without a clip or a server. Use it with a lossless
analyzer or an inline HDMI test instrument. Start with inline overrides
off, fixed 2160p at a supported refresh rate, SDR and full-range RGB8. The live EDID
must advertise Standard Dolby Vision and the selected timing. The port
bytes for encoding and depth are checked for stability. Their numeric
meaning is unverified, so measure RGB and bit depth independently.

Select **Show for 30 seconds**. Circle cancels. Two pre-tiled frames
contain the same neutral steps as the Linux diagnostic. The first
resets scene metadata. The steady picture starts only after its exact
predecessor retires. A timing change, missing EDID or refused submission
ends the test. The normal menu is then redrawn. The console sends no
vendor packet. Without a downstream packet inserter expect a packed,
potentially discoloured image. Disable any manual overrides before
returning to a regular picture.

Save measurements after the run. Check `dvBarsStatus`, `dvBarsRetired`,
`dvBarsVic`, `dvBarsInitialCrc32` and `dvBarsSteadyCrc32`. The two
checksums cover RGB24 pixels before tiling. `dvBarsConsoleVsif` remains
false even when a downstream instrument transmits a vendor packet.
Do not infer packet presence, display mode or playback performance
from the flip counter. The first and steady raw raster SHA-256 values
are pinned in `ps5/tests/videoout_wire.sh`.

## Send a movie through an inline transmitter on Sony OS

**External Dolby Vision** is an opt-in bench mode. The console supplies
continuous packed RGB8. A separate instrument inserts the Standard Dolby
Vision vendor InfoFrame. A TV alone will see distorted colours. This mode
does not send a vendor packet from Sony OS, implement low-latency DV or
replace display management on the television.

1. Start with the fixed bars above. Use a TV that advertises Standard
   Dolby Vision in the live EDID. Set fixed 2160p at a supported refresh rate, SDR,
   full RGB8, no refresh matching and no VRR. Measure the actual input
   AVI, pixel depth and absence of static HDR. Keep scaling, colour
   conversion, overlays and other packet overrides disabled throughout.
2. Connect a lossless capture tap **upstream** of a supported inline unit.
   Send the unit's output to the TV. On a POSIX host with Python 3.10+
   connect the original [Vertex](https://www.hdfury.com/docs/HDfuryVertex.pdf#page=48)
   or [Integral 2](https://www.hdfury.com/docs/HDfuryIntegral2.pdf#page=51)
   serial port. Inspect its settings. Unknown replies or active overrides
   prevent startup. Use the same device and working directory throughout.
3. Set `AVI` to the measured full input packet in hex including checksum.
   Feed an unbuffered, live, frame-aligned RGB24 pipe at the input refresh
   rate. Include every active pixel in raster order without padding or
   alpha. Alternatively use `--sample-rows` with exactly rows 0, 1, 2, 3
   and 1080 from each refresh in that order. That is 57,600 bytes per
   refresh, including all metadata packets and one picture witness.
   This reduced feed cannot verify the other pixels. Never use a recorded
   feed to control the instrument. A FIFO alone cannot establish freshness.

```sh
python3 -B scripts/ps5_hdmi_capture.py --inspect --port /dev/ttyUSB0
python3 -B scripts/ps5_hdmi_capture.py --run-video --port /dev/ttyUSB0 --avi "$AVI" < /tmp/ps5-live.rgb
```

4. Wait for the host prompt. On the console choose **Settings → Playback
   → Playback diagnostics → External Dolby Vision → Arm for next movie**.
   Play the 120-second marked Profile 7 clip within 60 seconds. The
   controller waits up to 75 seconds for an initial reset and three
   distinct valid samples. It checks the three metadata copies, packet
   CRCs and metadata ID progression while operating the serial port.
   Identical repeated frames are allowed. Inspect the downstream VSIF,
   AVI, frame integrity, TV mode and audio sync independently. The
   controller does not measure downstream output.
5. **Press Ctrl+C on the host before stopping playback**, seeking,
   switching inputs or opening menus. Wait for restoration. Stop normal
   playback with the controller and save measurements. The packed
   surface hides UI and subtitles. Unscheduled signal loss triggers
   restoration, but serial control cannot switch atomically with a flip.
   An ordinary frame may briefly coincide with a stale packet. On loss
   of the serial link, crash or unconfirmed restoration, disable Custom
   VSI on the instrument. Keep the recovery file and run this after
   reconnecting the same unit.

```sh
python3 -B scripts/ps5_hdmi_capture.py --recover --port /dev/ttyUSB0
```

Check `dvBridgeStatus`, `dvBridgeProfile`, `dvBridgeVic`, `dvBridgeQueued`,
`dvBridgeShown`, `dvBridgeSkipped`, `dvBridgeHeld`, `dvBridgeMetadataChanges`,
`dvBridgeMarker` and `dvBridgePtsUs`. The player accepts authored 3840-wide
pictures, including short rasters centred with black bars. It retains
three decoded candidates and the last displayed surface. Only confirmed
VideoOut flips advance metadata history. Omitted pictures can hold the
previous carrier for up to 250 ms of media time. The first selection of
an omitted picture must match its token and timestamp. After that selection,
a redraw can repeat the same timestamp without a token. The hold increases
`dvBridgeHeld` without advancing metadata, the picture timestamp or the FEL
count. The 250 ms window stays anchored to the last displayed picture.
At 60 fps the player retains all 15 eligible skipped timestamps and their
tokens through that window. Decoding farther ahead of the latest packed
picture cannot evict them with skips that already exceed the limit.
A mismatched token, an older omitted timestamp, a rejected flip, a changed
link or a missing display ends the run.
`dvBridgeConsoleVsif` remains false. A downstream capture is necessary to
establish wire behaviour.

Run `python3 -B scripts/test_ps5_hdmi_capture.py` for serial emulation.
The prepared-player test `ps5/tests/videoout_wire.sh` compares complete
4K readbacks with the analyzer and checks both capture formats. Supply
`PS5_FEL_CLIP` and optionally `PS5_FEL_LONG_CLIP` as absolute paths to the
24-picture and 120-cycle marked clips for real FFmpeg decode, composition
and continuous flip timing on the host. The timed run omits readback.

The marked-clip check also extracts the five monitoring rows from 24
retired continuous frames. It starts the production controller on a new
private pseudo-terminal, feeds those rows through a pipe, checks the exact
vendor slot and enable commands, then replaces the carrier with a blank
picture and verifies restoration. To repeat this from the test kit on
Linux or macOS without a console, serial adapter or HDMI equipment, run

```sh
python3 -B scripts/emulate_ps5_hdmi_video.py PS5-P7-FEL-4K-24frames.rows
```

The emulator cannot open a user-supplied serial device. Its input file
contains sampled rows from a host readback. No TV response is simulated.

## Pinned movie regression tests

The PS5 package job runs `ps5/tests/dv_movies.sh` as part of the pinned
FFmpeg tests. It checks all six short inputs in `ps5/tests/fixtures`.
The fixture MP4 files stay on the build host. The test links the patched
HEVC decoder, MOV demuxer and metadata reader from one source tree.
Both planar and padded Main10 consumers use simulated VideoOut and a
separate controller process. The single-layer cases compare the embedded
metadata rows and a middle scanline across the two consumers. The longer
external kit tests also compare full-raster CRCs.

Set `PS5_FEL_SOAK=1` locally or include `[fel-soak]` on a main push that
runs the PS5 package job to add two continuous 2,880-picture paced FEL
trials. The first uses planar FFmpeg surfaces. The second repacks each
decoded base picture into a padded Main10 slot before composition, so
its timings include a host copy that a hardware decoder would not need.
When the pinned Linux patch is available, a third trial runs padded
Main10 through the managed query simulator. It pauses the producer after
each group of 24 pictures except the last, cycling through 8, 24, 48
and 72 ms. The display keeps running. The report must confirm 119 pauses
and the managed transport. These controlled delays measure queue tolerance
on the host. They do not qualify Sony OS or the physical display.
All trials use the same remuxed clip without transcoding and check both
layers' picture markers at every timestamp. Sequence and layout failures
stop the build. The summary reports late pictures separately per layout.
A deadline warning means real-time playback did not pass for that host.

## Upstream sources

- [@hexadecimal-2048's PR #241](https://github.com/VivaLaVent/ps5-bazzite-deck/pull/241) documents
  GameOS HDMI program operations; its KUnit suite passed, but it was not
  run on a console.
- [@hexadecimal-2048's PR #315](https://github.com/VivaLaVent/ps5-bazzite-deck/pull/315) refactors the
  Linux HDMI path as a DRM bridge and records matching FLAVA3 command
  sequences on an original PS5. It is Linux kernel work.
- [@enricobuehler's VideoOut capability check](https://github.com/punktfunk/client-ps5/commit/2ebd13213a4bcd545244e2a6b2849d7298eb58d9)
  and [@KrisEnigma's HDR10 scanout probe](https://github.com/punktfunk/client-ps5/commit/2a5663084f6ecb909b55237b8e3e392eb396ceed)
  provide HDR10 capability and scanout evidence only.
- [@Portablelle's OpenNOW-PS5 VideoOut static-metadata research](https://github.com/OpenCloudGaming/OpenNOW-PS5/commit/c8707174eaf5c30b6abd54fc552d92c0d4b3e52c) documents the lack of a known app-callable signature for forwarding HDR10 metadata. It informs the Sony OS investigation only and does not establish a Dolby packet API.
- Source authors and Pleazyng's independent adaptations are recorded in
  [UPSTREAM_ATTRIBUTION.md](../../UPSTREAM_ATTRIBUTION.md).
