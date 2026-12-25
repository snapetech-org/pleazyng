# Pleazyng for HarmonyOS NEXT

Open this directory as a Stage project in DevEco Studio. Select the default product, register the test device and enable automatic debug signing for the entry module. Run EntryAbility on a phone or tablet with HarmonyOS 6.0.1 (API 21) or newer.

The native launcher plays a selected local file, an HTTP(S) media URL, or a direct-play file from Plex, Jellyfin or Emby. Choose **Libraries**, enter the server address and use a Plex token or Jellyfin/Emby credentials. The browser keeps credentials in memory and sends the playback headers to AVPlayer. The current server must expose a directly playable media part. This client does not yet provide the Flutter catalog's downloads, transcoding negotiation, DRM or Watch Together.

## Private connections

In **Libraries**, choose **WireGuard**, **Tailscale or Headscale**, or **Tailcat** before connecting. Paste a WireGuard client configuration or import its QR image. Tailnet connections can use the public Tailscale control plane or an HTTPS Headscale URL; open the device-approval page, approve the device and return to Pleazyng. Tailcat can be entered directly or received from Pleazyng on a phone through a short-lived pairing QR.

The native private-network module runs the shared Go engine. Harmony NetworkKit requests use a local HTTP CONNECT proxy that accepts only the configured server origin, keeping TLS between NetworkKit and that server. AVPlayer receives a loopback-only media URL so direct-play files and byte-range requests use the same route. A failed private route does not retry against the server's public address. The **Remember connection securely** control stores only a HUKS AES-GCM sealed profile, including WireGuard configuration or Tailscale state; the media-server password or Plex token remains in memory for the sign-in session.

The source integration is implemented. It has not been built with the HarmonyOS SDK or qualified on an emulator or device yet. The required build and device evidence is tracked in [the separate-client status](../docs/maintainers/private-connections-separate-clients.md).

Choose **Podcasts** and enter a public HTTPS RSS feed to browse up to 100 audio episodes. The episode opens in the native AVPlayer using the player’s playback and seek controls. Feed URLs and episode lists stay in memory.

The player keeps its XComponent and AVPlayer when the window resizes. On a separating crease it places the picture and transport on different panes. On a continuous display it keeps the controls below the video. Picture in picture uses the system video template when available. Network playback requests the HDR variant when the active display advertises a compatible format. Actual HDR output also depends on the source, decoder and panel.

Choose **Moonlight** to connect directly to a Sunshine or GameStream host. Enter the host address, enter the displayed PIN on the host, then select a game. Before launching, choose 1080p60, 1080p120 or 4K60; automatic, H.264, HEVC or AV1 video; stereo, quadraphonic, 5.1 or 7.1 audio; and up to four physical controllers. Automatic advanced video requires a compatible hardware decoder and host. HDR10 also requires a compatible display, hardware HEVC Main10 HDR10 decoding and the authenticated host's Main10 capability. AV1 is SDR. A failed advanced video startup retries H.264 SDR at 1080p60 once. Unavailable surround retries stereo once and shows the change. Stop returns to the game list and leaves the game running on the host for resume.

The playing screen reports the negotiated size, frame rate, codec, audio channels and dropped-frame count from the native transport. These values describe the received stream, not measured end-to-end latency or physical speaker/display output. A surround renderer must confirm its PCM layout before receiving samples, but the OS or connected endpoint can still downmix. API21 GameControllerKit supplies physical buttons and axes with separate seats and disconnect cleanup. This client does not drive physical controller rumble or motion sensors. An on-screen gamepad remains available. The expanded native Moonlight path has host-side contract tests and SDK-header compile checks; a signed HAP and physical-device qualification remain pending. See [the implementation and qualification record](docs/native-games-review.md).

Choose **Steam Remote Play** to connect directly to a Steam computer. Enable Remote Play on the computer, enter its address, then enter the displayed PIN in Steam's **Pair Steam Link** screen. Select **Steam Library** or enter a Steam App ID. **Use as controller** sends only controller input to the computer. The Steam web player is also available from the launcher for HTTPS gateway invitations. Choose a video quality before launching. The player uses hardware HEVC or AV1 where the decoder supports the requested mode and retries failed video startup with H.264 at 1080p60. HDR10 is offered when the display exposes HDR10 and the hardware decoder can accept HEVC Main10 HDR10. Pyrowave is experimental and off by default. It uses the XComponent's native Vulkan surface when the device supports the required GPU features. The microphone is muted by default and only sends voice after you select **Share microphone** and grant permission. The native Steam playback, microphone and input paths still need a signed HAP and live device qualification.

**Read PDF** opens the native reader. Pick a local PDF under 128 MB. Open the same file again to resume from the last saved page. The reader stages a temporary copy and removes it when closed.

To use your owned games, open **Steam account** and enter your HTTPS Pleazyng
relay origin. Sign in with Steam in the system browser, return to Pleazyng, and
select **Finish sign-in**. The account view can search and refresh the library
and launch a selected game once a computer is paired. The account grant lives
in memory for this screen session. **Disconnect Steam account** asks the relay to
revoke it.

Open **Cloud and Families** after connecting a Steam account. Cloud authorization
is scoped to the selected App ID. You can list and download saves, and separately
authorize replacement and deletion on relays that allow writes. Families uses a
separate Steam approval session. The panel displays household state and invitations
and lets you review a change before submitting it. Steam Guard can require another
confirmation. Cloud and Families require those features to be enabled on the relay.

## Build and install

With the DevEco command-line tools, Node, Java, Python 3 and the HarmonyOS SDK
configured, run from this directory:

```sh
python3 build.py /path/to/new/output-directory
```

The wrapper prepares the native dependencies, installs the project's OHPM
dependencies, cleans the entry module's old build outputs and builds a release
HAP with `debuggable=false`. It validates each final HAP against the shared
package policy before creating the output directory. `package-size.json` records
archive bytes, uncompressed payload bytes and the enforced 256 MiB initial
archive ceiling; `SHA256SUMS` covers the HAPs. The ceiling is a regression guard,
not a measured or promised package size. Reports are outside the installed HAP.
The [Hvigor build-mode documentation](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/ide-hvigor-compilation-options-customizing-guide)
describes release and debug settings. Use `--mode debug` for a deliberate debug
build or `--hvigor /path/to/hvigorw` when the configured wrapper is not on `PATH`.

The unsigned artifact is `entry-default-unsigned.hap` in the new output
directory. The build also retains `entry-default-signed.hap` if the developer's
DevEco signing configuration produces it. Signing and physical-device
qualification remain separate from the size gate. To install that signed
output and launch it:

```sh
hdc install -r /path/to/new/output-directory/entry-default-signed.hap
hdc shell aa start -a EntryAbility -b org.snapetech.pleazyng
```

Test a local SDR clip, an authenticated library item and an HDR network source on both panels. Fold during playback and pause, drag the window across a crease, enter PiP, toggle playback from the system window, and return. Record the SDK, device, source format, physical output and playback position in the qualification matrix.

## Native audio and controller contract tests

These host tests use the official HarmonyOS API21 C headers and replace OS calls
with deterministic fakes. Point `HARMONY_HEADERS` at the SDK's native include
directory containing `GameControllerKit` and `ohaudio`:

```sh
cmake -S entry/src/main/cpp/tests -B /tmp/pleazyng-harmony-tests \
  -DHARMONY_HEADERS="$HARMONY_HEADERS"
cmake --build /tmp/pleazyng-harmony-tests
ctest --test-dir /tmp/pleazyng-harmony-tests --output-on-failure
```

They validate controller ownership/late callbacks, seat limits/disconnects,
surround layout selection, renderer format mismatch, normal-latency fallback,
startup errors and resource cleanup. They do not replace the signed-device
tests above.
