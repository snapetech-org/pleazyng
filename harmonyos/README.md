# Pleazyng for HarmonyOS NEXT

Open this directory as a Stage project in DevEco Studio. Select the default product, register the test device and enable automatic debug signing for the entry module. Run EntryAbility on a phone or tablet with HarmonyOS 6.0.1 (API 21) or newer.

The native launcher plays a selected local file, an HTTP(S) media URL, or a direct-play file from Plex, Jellyfin or Emby. Choose **Libraries**, enter the server address and use a Plex token or Jellyfin/Emby credentials. The browser keeps credentials in memory and sends the playback headers to AVPlayer. The current server must expose a directly playable media part. This client does not yet provide the Flutter catalog's downloads, transcoding negotiation, DRM or Watch Together.

Choose **Podcasts** and enter a public HTTPS RSS feed to browse up to 100 audio episodes. The episode opens in the native AVPlayer using the player’s playback and seek controls. Feed URLs and episode lists stay in memory.

The player keeps its XComponent and AVPlayer when the window resizes. On a separating crease it places the picture and transport on different panes. On a continuous display it keeps the controls below the video. Picture in picture uses the system video template when available. Network playback requests the HDR variant when the active display advertises a compatible format. Actual HDR output also depends on the source, decoder and panel.

Choose **Moonlight** to connect directly to a Sunshine or GameStream host. Enter the host address, enter the displayed PIN on the host, then select a game. The app plays H.264 SDR with stereo audio and offers an on-screen gamepad. Stop returns to the game list and leaves the game running on the host for resume.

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

With the DevEco command-line tools, Node, Java and the HarmonyOS SDK configured:

```sh
python3 ../scripts/games/prepare_steam.py
python3 ../scripts/games/prepare_moonlight_common.py
ohpm install
hvigorw --no-daemon assembleHap -p product=default -p buildMode=debug
```

The unsigned artifact is `entry/build/default/outputs/default/entry-default-unsigned.hap`. DevEco Studio can build a device-signed HAP using the developer's local signing configuration. To install that signed output and launch it:

```sh
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
hdc shell aa start -a EntryAbility -b org.snapetech.pleazyng
```

Test a local SDR clip, an authenticated library item and an HDR network source on both panels. Fold during playback and pause, drag the window across a crease, enter PiP, toggle playback from the system window, and return. Record the SDK, device, source format, physical output and playback position in the qualification matrix.
