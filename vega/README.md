# Pleazyng for Vega OS

This experimental Fire TV client opens an HTTPS media URL. A direct-play link from a media server works when the server permits byte-range requests and cross-origin access. The preview has its own package ID. Plex and Jellyfin account browsing, DRM, and NPU inference are outside this preview.

Choose **Listen to audio** to open a native Vega screen for an HTTPS MP3, M4A, M4B or AAC link. The Vega audio player offers pause, 15-second rewind, 30-second skip and an in-memory listening position for the current app session.

The video element owns audio and playback time. For clear on-demand video, a second decoder supplies frame pairs to a WebGL 2 temporal mixer. When WebGL fails the player tries a CPU pixel mixer. Decoder availability, color transfer and read access are checked for each stream. An unavailable or stalled mixer returns presentation to the original video. Performance and Quality change the blend weights during playback.

Smoothing releases its decoder, input canvases and CPU/GPU buffers when playback pauses, the page hides or freezes, or the native video enters picture-in-picture. The original video and audio remain under the platform's playback control. Returning to visible playback recreates smoothing at the current position and keeps the selected strength. The optional decoder uses an 8 MiB source cache and a two-canvas pool. Run its resource-lifetime and mixer tests with `npm test --prefix vega`.

Open **Play a game** and select **Steam Remote Play** or **Moonlight**. Enter an HTTPS invitation from the Pleazyng Steam gateway or from MoonlightWeb. Back closes the embedded player and returns to Pleazyng. The player needs WebRTC or WebCodecs availability and a reachable host or relay. Controller input and playback on physical Vega devices still need qualification. [Steam gateway setup](../docs/games/ARCHITECTURE.md#steam-web-player-gateway)

With the Vega 2 SDK active, Node 20 or later and npm available, run the following from the repository root.

```sh
vega/build.sh /path/to/new/output-directory
```

The build generates the WebView shell using Amazon's SDK and packages local assets for armv7, aarch64 and x86_64. For an Apple Silicon virtual device, choose the package matching its architecture. On Linux x86_64 the official virtual device rejects the required WebView module at install. Our Android WebView engine test played a 320×180 H.264 clip through both mixers and restored the original video while playback advanced. Physical Vega rendering and throughput remain unverified. [Amazon WebView device requirements](https://developer.amazon.com/docs/vega/2.0/develop-your-app-with-webview)
