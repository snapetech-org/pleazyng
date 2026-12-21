# Pleazyng for Vega OS

This experimental Fire TV client opens an HTTPS media URL. A direct-play link from a media server works when the server permits byte-range requests and cross-origin access. The preview has its own package ID. Select **Connect to Jellyfin** or **Connect to Emby** and enter the HTTPS server URL, username and optional password. **Connect to a Plex server** uses a server URL and Plex access token. Select a title in **Videos** and press **Play video**. The client lists videos in pages and plays the original media directly. Server APIs must allow cross-origin requests from the WebView. Transcoding, DRM and NPU inference are outside this preview.

For public sample media choose **Connect to Jellyfin** → **Use public demo** → **Sign in** → **Play video**. This fills the server and username and clears the password. Sign out when finished. The WebView keeps the session in memory and supplies the access token in the direct stream URL. Avoid logging playback URLs.

Choose **Listen to audio** to open a native Vega screen for an HTTPS MP3, M4A, M4B or AAC link. The Vega audio player offers pause, 15-second rewind, 30-second skip and an in-memory listening position for the current app session.

The video element owns audio and playback time. For clear on-demand video, a second decoder supplies frame pairs to a WebGL 2 temporal mixer. When WebGL fails the player tries a CPU pixel mixer. Decoder availability, color transfer and read access are checked for each stream. An unavailable or stalled mixer returns presentation to the original video. Performance and Quality change the blend weights during playback.

Smoothing releases its decoder, input canvases and CPU/GPU buffers when playback pauses, the page hides or freezes, or the native video enters picture-in-picture. The original video and audio remain under the platform's playback control. Returning to visible playback recreates smoothing at the current position and keeps the selected strength. The optional decoder uses an 8 MiB source cache and a two-canvas pool. Run its resource-lifetime and mixer tests with `npm test --prefix vega`.

Open **Play a game** and select **Steam Remote Play** or **Moonlight**. Enter an HTTPS invitation from the Pleazyng Steam gateway or from MoonlightWeb. Back closes the embedded player and returns to Pleazyng. The player needs WebRTC or WebCodecs availability and a reachable host or relay. Controller input and playback on physical Vega devices still need qualification. [Steam gateway setup](../docs/games/ARCHITECTURE.md#steam-web-player-gateway)

With the Vega 2 SDK active, Node 20 or later and npm available, run the following from the repository root.

```sh
vega/build.sh /path/to/new/output-directory
```

The build generates the WebView shell using Amazon's SDK and packages local assets for armv7, aarch64 and x86_64. For an Apple Silicon virtual device, choose the package matching its architecture. On Linux x86_64 the official virtual device rejects the required WebView module at install. Our Android WebView engine test played a 320×180 H.264 clip through both mixers and restored the original video while playback advanced. Physical Vega rendering and throughput remain unverified. [Amazon WebView device requirements](https://developer.amazon.com/docs/vega/2.0/develop-your-app-with-webview)

Before publishing that output directory, the build applies the shared package
size policy to all three actual `.vpkg` files. Each has a 512 MiB initial archive
ceiling until a qualified device build supplies a tighter measured baseline.
This is a regression guard, not a predicted package size. `package-size.json`
records archive bytes and inspected payload bytes when the SDK container is
readable as a ZIP; otherwise payload size remains unknown. The report stays
beside the packages and `SHA256SUMS`, outside the installed application.

## GitHub releases and Amazon submission

The normal release build runs the Vega SDK on Ubuntu and publishes the three
preview VPKGs with their SHA-256 checksums, size report, and build attestations.
The **Build Amazon Vega OS packages** workflow can also build and test Vega on
its own. The x86_64 package is for virtual-device testing.

Fire OS updates automatically submit through the Amazon App Submission API.
That API documents Android APK uploads. Amazon documents VPKG submission through
the Developer Console's separate Vega OS release track. To use the existing
Pleazyng listing, Amazon requires the package name `org.snapetech.pleazyng`
and integration with Vega's IAP libraries. The GitHub preview uses its preview package ID.

Dispatch **Build Amazon Vega OS packages** with **appstore_candidate** enabled,
or run `vega/build.sh --appstore-candidate /path/to/new/output-directory`.
This produces `pleazyng-amazon-vega-*.vpkg` with the production package ID and
the Vega IAP library. The candidate lets a tester check whether the current
Amazon account has a valid lifetime receipt. It does not initiate payments,
grant app features, or link receipts to a Pleazyng account. Use the retail
architecture for Live App Testing, including a purchase already owned on Fire
OS and an account without the entitlement. The same server and direct-URL playback controls ship in both variants.

Use the [Vega OS testing instructions](../docs/maintainers/store-review-access.md#vega-os-vpkg)
for the VPKG. The Fire OS APK's Jellyfin login steps do not apply here.

[Amazon App Submission API](https://developer.amazon.com/docs/app-submission-api/overview)
and [Vega submission requirements](https://developer.amazon.com/docs/vega/2.0/app-submission).
