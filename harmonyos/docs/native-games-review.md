# Harmony native game streaming: implementation and qualification

Review date: 2026-12-10. Confidence in the source and host-test findings: high.
Physical output, sustained performance and end-to-end latency: unknown.

## Reviewed behavior

The Harmony Moonlight page now sends stream options to the shared native
GameStream control plane instead of fixing every launch to H.264, 1080p60,
stereo and one controller. The UI offers 1080p60, 1080p120 and 4K60, with 30 Mbps
or 60 Mbps video targets. The underlying validated request accepts the shared
transport's wider limits, but the UI does not promise a mode the decoder can
never open: native startup queries the requested size/rate and codec against
the OS hardware decoder capability.

| Path | Implementation and remaining boundary |
| --- | --- |
| H.264, HEVC, AV1 | Host capability and hardware decoder checks determine negotiation. AV1 currently carries SDR. Startup failure of an advanced video path retries H.264 SDR at 1080p60 once. |
| HDR10 | Requires a compatible display and HEVC Main10 HDR10 decoder. The control plane intersects the request with authenticated host Main10 capability; an SDR-only host no longer leaves the sink waiting for nonexistent PQ/BT.2020 metadata. The native decoder verifies PQ/BT.2020 before accepting HDR output buffers. Actual panel output still needs device measurement. |
| Stereo, quad, 5.1, 7.1 | Native audio selects an explicit speaker layout and verifies the renderer's reported channel count, layout, rate and PCM sample format. Audio remains frame-aligned in the bounded queue. A failed surround session retries stereo once with a visible notice. These are client PCM guarantees, not a claim that every endpoint emits discrete surround. Steam's UI remains limited to stereo/quad/5.1. |
| Four controllers | SDK21 monitors map physical device IDs to separate seats. Button and axis input is rejected while the session is closed or not playing. Disconnect releases the affected seat. Queued events whose action timestamps precede the new monitor registration are rejected, including after a replacement session starts. |
| Physical feedback/motion | Not implemented by this Harmony adapter. The shared transport exposes the protocol operations, but SDK21 GameControllerKit input monitors do not provide an output rumble or sensor bridge. The settings disclose this limitation. |
| Diagnostics | The native transport publishes actual negotiated size, rate, codec, audio channels and presentation/drop counters. The UI displays those values while playing. It does not label the bitrate target as measured throughput, or infer physical HDR/surround fidelity from a successful request. |

## Recovery and lifecycle corrections

The reviewed recovery source had three integration defects that were fixed
before acceptance. Its controller callbacks could reach a replacement session;
the registration timestamp boundary now rejects queued input from the old
session. Its audio renderer was assumed to honor the requested layout; the
new audio boundary checks that contract and closes partially created resources
on every failure. Its HDR sink expected HDR whenever the client requested it,
even when the host supported only SDR; the final launch now carries the
intersection of the host and client capabilities.

The audio setup failure state is distinct from video failure. Retrying surround
as stereo preserves the selected video mode, and retrying an unsupported video
startup preserves audio selection. Both retries are bounded to one per session.
Navigation/background teardown stops monitors before retiring transport input,
and a retired monitor owner cannot unregister a replacement owner's monitors.

## Validation completed

The following were rebuilt from the reviewed working tree with GCC 14.2.0 and
run successfully; no preexisting executable was used as evidence:

- `gamepads_test.cpp`: physical seat capacity, finite axes, disconnect/reuse,
  stopped and replaced monitor callbacks, registration failure and replacement
  ownership.
- `audio_renderer_test.cpp`: all four layouts, rejected channel/rate requests,
  fast-to-normal latency fallback, actual-format mismatch, failed creation,
  failed generation, failed start and partial-resource release.
- Shared Moonlight `negotiation_test.cpp`: codecs, HDR preference, surround
  layout validation and controller protocol feedback/motion behavior. The
  protocol tests do not imply Harmony physical rumble/motion support.
- Shared Moonlight `callback_test.cpp`: real transport callbacks with fake
  networking and system Opus decoding, including negotiated 4K120/Main10,
  eight-channel audio and multi-controller transport. This is transport
  evidence, not a claim that Harmony's UI or a tested device delivered 4K120.

`harmony_sink.cpp`, `moonlight_addon.cpp` and the shared `control.cpp` also
compiled as host C++ objects against the official SDK header snapshot and
pinned dependency headers. The new controller and audio boundary tests compile
with `-Wall -Wextra -Werror`. Existing third-party IHS headers emit GCC warnings
for Clang/IDE diagnostic pragmas in the broader object checks.

A complete DevEco/ArkTS compiler, Harmony SDK linker, signing identity and
physical HarmonyOS device were unavailable in this environment. Consequently
there is no new HAP, signed-device acceptance result, measured HDR fidelity,
physical surround result, controller device matrix or sustained frame/latency
measurement in this record. The standalone CMake host-test entry point is
provided for SDK-equipped environments; this review ran its two source pairs
directly with `g++` because CMake was unavailable on the review host.

## Source recovery

[The snapshot receipt](native-games-source-snapshot.json) records the exact
eleven recovered files, their SHA-256 hashes, base revision hashes and captured
diff hashes. The source files were read before and after capture and were
unchanged. The source checkout and its index were left untouched. The receipt
describes the recovered input, not the final reviewed implementation; the
corrections above are visible in this commit. No unrelated paused work or
native Tizen/Vulkan changes were included.

## API references

- Huawei [gamepad input monitoring](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/game-controller-monitor-pad/)
  defines the device/button/axis monitor sequence and ownership of returned
  device IDs.
- Huawei [gamepad events](https://developer.huawei.com/consumer/en/doc/harmonyos-references/capi-game-pad-event-h/)
  defines API21 button and axis action times as Unix milliseconds.
- The API21 `native_audiorenderer.h` and `native_audiostreambuilder.h` headers
  define renderer client-format queries and explicit channel layouts. Client
  format queries cannot establish the speaker layout at a physical endpoint.
