# Private Connections implementation and release checks

Read the [setup guide](../plezyng/private-connections.md) for the user flow, sample client file, Tailcat listener, access revocation and troubleshooting. The design comes from [Pleazyng issue 376](https://github.com/snapetech-org/pleazyng/issues/376).

## Contract and limits

The opt-in unit is one server hostname or IP on one device. The table is shared across local profiles. Pausing a saved host must not switch requests using the routed transport to the device network. Forgetting a host explicitly removes that policy. Ordinary hosts retain their usual transport. This code does not claim to isolate every process, every URL alias or all device traffic.

- One configuration owns each host. The private connection enforces the configured port and HTTP or HTTPS scheme. Multiple distinct hosts may be active simultaneously. Saving two distinct WireGuard configurations with the same client key can cause peer roaming. Provision individual keys.
- The principal entry points are the shared sign-in screen, the settings add-connection screen and the Ng TV connection list. The sign-in result includes the chosen backend and saved URL. Existing database recovery and authentication flows retain control of accounts and credentials.
- The server test is a GET without user credentials or redirect following. It checks reachability and TLS validation where applicable. A response below 500 is sufficient, including a login challenge. Only save after a successful test. An unavailable server should leave an earlier working configuration intact.
- Route selection does not depend on SSIDs. Automatic LAN bypass, device-wide traffic routing, all-app default routing, arbitrary remote subnet access and receiving a reusable administrator credential are outside this implementation.
- The transport applies to requests through the shared platform HTTP client and Happy Eyeballs connection factory, including WebSocket clients using that factory. The media server failover client suppresses endpoint failover for configured hosts. Cross-origin hops from a private HTTP request are rejected. Explicitly supplied clients, standalone native libraries, other isolates that do not restore the registry, Cast receivers, external apps, independent plugins and alternate server addresses need separate audits. Avoid promising private coverage for these paths.
- A private route is active while its app process is alive. The OS can suspend it. A later process restores the route before normal server startup. A live socket or in-progress download is not guaranteed to survive sleep, IP changes or app termination. There is no new player-level resume policy.

## Architecture

| Source | Responsibility |
| --- | --- |
| `lib/private_network/screen.dart` | Pre-login and settings UI, consent, file import, Tailcat pairing, browser approval, test, pause and removal |
| `lib/private_network/scan.dart` | Optional camera preview and sampled in-memory frame decoding on Android and iOS phones and tablets |
| `lib/private_network/network.dart` | FFI dispatch outside the UI isolate, route ownership, credential vault, TLS upgrade and socket cancellation |
| `native/private_network/main.go` | Session registry, authenticated loopback sockets, tsnet, bounded QR decoding and native allocation ownership |
| `native/private_network/wireguard.go` | Restricted client configuration reader, WireGuard device, UDP endpoint and userspace TCP/IP stack |
| `native/private_network/vault.go` | tsnet state snapshots with copy-on-read and copy-on-write |
| `native/private_network/pairing.go` | Tailcat listener, one-use setup payload, timeout and Tailcat media client |
| `lib/utils/platform_http_client_io.dart` | Per-request choice of ordinary or private pool, including for preexisting Windows clients |
| `lib/mpv/player/platform/webos_media_proxy.dart` | Per-player loopback resources, origin checks, HLS and DASH rewriting, authentication and ranges |

A routed request opens a local TCP connection to an ephemeral IPv4 loopback port. The first bytes are a random per-session capability passed in memory. The native bridge validates it before opening the fixed remote target. The requester cannot supply a new destination. HTTPS upgrades the tunnel socket using the original host and the app's trust context. The application-level player bridge is separate. It gives the native player opaque local resource URLs and sends the original headers upstream. The registered resource origin constrains redirects and playlist children.

Platform HTTP clients that use the local HTTP proxy must attach the per-session `Proxy-Authorization` capability to both absolute-form HTTP requests and HTTPS `CONNECT`. The proxy rejects missing or incorrect capabilities before dialing the fixed configured origin.

The native code uses [wireguard-go](https://git.zx2c4.com/wireguard-go/), [tsnet](https://tailscale.com/docs/features/tsnet), [Tailcat](https://github.com/tailscale/tailcat/tree/v0.8.0) and [gozxing](https://github.com/makiuchi-d/gozxing). Versions and module integrity records live in `native/private_network/go.mod` and `go.sum`. Shipping builds use `ts_omit_logtail` to omit Tailscale's log upload feature. Review dependency licenses and redistribute required notices with packages.

## Data handling

The credential vault encrypts the serialized route list under `private_connections_v1`. The preference is marked sensitive and excluded by the existing settings exporter. Never put real fixtures, auth URLs, WireGuard material, node state, receiver QR codes or Tailcat addresses in logs or support attachments. Vault failure on a present record locks the registry instead of interpreting it as an empty list. Recover the key store before attempting login.

The Tailscale control URL is optional and requires HTTPS in the UI. Membership is checked against the peer list before dialing. The initial successful probe captures node state. A one-minute checkpoint saves changes while a node is running. Termination before a checkpoint can lose a recent rotation. Login and coordination services see the data needed to enroll and connect. The application does not configure an operating-system VPN or install a default route.

Tailcat pairing uses an ephemeral address with a pre-shared key. The receiver accepts one WireGuard proposal on its virtual port 3760, for up to three minutes. Pairing never serves arbitrary TCP ports. The proposal contains the new device's configuration, media address and display name. The recipient reviews it before testing and saving. Physical access to the QR grants the ability to submit a proposal. An attacker replacing a QR could direct a sender to the wrong receiver. Confirm the display before sending. Pairing is independent of Tailcat streaming, which dials the specific port on a separately provisioned Tailcat listener.

## Building

Install the repository Flutter SDK, Go 1.27.5 or compatible newer toolchain, and a C compiler for the target ABI. Fetch Go dependencies before offline builds. The normal Flutter native asset hook requires Go even during host Flutter tests. Apple mobile builds also require Python 3 and Xcode. The asset ID is `package:plezy/private_network`. Its two exported functions are `PleazyngNetwork` and `PleazyngFree`. Missing symbols or the wrong architecture are packaging defects.

```sh
flutter pub get --enforce-lockfile --no-example
(cd native/private_network && go mod download && go mod verify)
(cd native/private_network && go vet -tags=ts_omit_logtail ./...)
(cd native/private_network && go test -tags=ts_omit_logtail ./...)
(cd native/private_network && PLEAZYNG_TEST_PRIVATE_PLAYBACK=1 go test -count=1 -timeout=150s -tags=ts_omit_logtail -run TestFlutterPrivatePlayback .)
flutter test --no-pub test/private_network_test.dart test/utils/happy_eyeballs_test.dart test/utils/failover_http_client_test.dart test/utils/media_server_http_client_redirects_test.dart test/mpv/webos_media_proxy_test.dart
```

The optional integration test creates two temporary userspace WireGuard peers. Its HTTP fixture lives inside one peer only. The test starts the Flutter transport against that fixture, reads server metadata, fetches an HLS playlist and checks an authenticated segment range. The fixture is generated for the run. Do not substitute production keys. Run this test separately from widget tests because Flutter's widget binding intercepts HTTP.

## Platform evidence

The table records development checks through December 25, 2026. None of the entries certify store delivery or playback on hardware. Flutter targets use the shared native route. Vega, HarmonyOS, Roku and PS5 have separate client adapters; Tizen uses the Flutter client with a distinct native build and package route.

| Target | Build route | Evidence and remaining work |
| --- | --- | --- |
| Linux x64 | Dart native asset hook and host C compiler | Go vet and native tests passed; the two-peer transport/playback test passed; the focused Flutter suite passed (92 tests). Real player and network-change testing remain. |
| Linux ARM64 | Native ARM64 compiler or matching cross compiler | Library cross-built with Zig targeting aarch64-linux-gnu. Verify distribution ABI and installed package. |
| Android, Android TV, Fire OS | Flutter hook and NDK Clang | ARMv7, ARM64 and x86-64 libraries cross-built with NDK 29 and API 25. A debug APK was built, inspected for all three libraries and exported symbols, installed in an isolated Android 36 x86-64 emulator, and launched. The pre-login Private connections, provider choice and WireGuard form were inspected headlessly. Physical camera, store, TV remote and playback qualification remain. |
| Windows x64 and ARM64 | MinGW-compatible compiler for the selected architecture | DLLs cross-built using MinGW x64 and Zig ARM64. Verify actual Windows build host tools, bundling and loading. |
| macOS | Hook invokes Xcode Clang per architecture | Build and inspect both slices and the signed universal bundle on a Mac. |
| iOS | Go c-archive linked with the selected iPhone SDK by `apple.py` | Requires Apple build, plugin resolution, Keychain, camera and playback validation. |
| tvOS | `tvos/scripts/stage_native_assets.py` rebuilds the Apple archive against the TV SDK | The staging test suite passed. Actual Go runtime support, tvOS SDK compilation, symbols, signing and pairing remain unverified. An iOS binary cannot substitute. |
| Samsung Tizen | Flutter client with Samsung's Flutter embedder; CMake cross-builds the shared Go network library for each Tizen ABI. | Public-runner ARM tester package run `51527895589` built a TPK from source `2d916889654949455056440f01cd11c417c2ec28`. `package.py inspect` verified the package identity, ARM architecture and inclusion of `lib/libpleazyng_network.so`; the TPK SHA-256 matched its manifest. No Tizen workflow, network or package inputs changed after that build. The package is development-signed and marked not hardware-qualified; retail signing, install, route restore and playback on a Samsung TV remain open. |
| LG webOS | `tools/webos/build_ipk.sh` builds the ARM library with the LG NDK before the Flutter hook | Cross-linked with the pinned LG 11.2.0 NDK. Cortex-A9 QEMU decoded pairing and WireGuard QR images and rejected malformed input. IPK verification requires the ARM library. Physical TV validation remains open. |
| PlayStation 5 | Separate native C++ client using the source-patched `evo_net.c` request API and native MPV | Implemented with a one-use QR pairing to the active phone gateway. Exact-origin API, artwork, range and MPV requests use the gateway bearer and pinned certificate; redirects and damaged profiles fail closed. The console stores only an AES-GCM encrypted gateway profile and app-private per-install key, not VPN or tailnet state. Host pairing and persistence tests are in `ps5/tests/private_gateway.cpp`. The shared Go tunnel still fails the pinned PS5 TLS ABI link probe, so it runs on the phone. PS5 SDK package run `51626207706` succeeded at source `094777f8b0f9e6eaa82e2cdc9d05a0942caa437b`; its `ps5-native` artifact was produced successfully. Physical-console pairing and playback remain unqualified. |
| Vega OS | Separate React Native and WebView client | WireGuard, Tailscale/Headscale and Tailcat routes use the shared Go engine behind a native TurboModule and random loopback-only fixed-origin proxy. Vega supports WireGuard paste/QR image import, Tailcat phone pairing QR, HTTPS Tailscale approval and saved profiles encrypted by a nonexportable key in the app-private Vega keystore. Tailscale state is included. The production-identity Amazon Live App Testing candidate (run `51523523384`, source `e7c4e63088732e201aa5c8e21c8f4ea9527b7d3d`) built aarch64, armv7 and x86_64 VPKGs; SHA-256 and GitHub SLSA provenance verified for all three. These are headless package checks. Retail keystore, restored authentication, all media request paths and playback remain unqualified. |
| Roku | Separate BrightScript SceneGraph client using `roUrlTransfer`, Task-scoped `roStreamSocket`, and SceneGraph `Video` | Implemented with a one-use QR pairing to the active phone gateway. Exact-origin API and native-video requests use the paired gateway token and certificate file; the profile is encrypted with device-scoped `roDeviceCrypto`. Roku does not run WireGuard or tailnet itself. The package-content test is wired into `scripts/ci_guard_checks.sh`; BrighterScript 0.73.10 compiled and validated all 16 source/component files headlessly, and the package test passed. Store delivery, physical playback and route-loss behavior remain unqualified. |
| HarmonyOS NEXT | Separate ArkTS client and native N-API module | Integrated for fixed media-server origins through the shared Go WireGuard/Tailscale/Tailcat engine. NetworkKit uses an origin-restricted local CONNECT proxy; AVPlayer uses a loopback capability URL for media and byte ranges. WireGuard paste/QR, Tailscale/Headscale approval, Tailcat phone pairing and HUKS AES-GCM encrypted profile storage are implemented. Harmony SDK packaging, HUKS restore and device playback are not yet qualified. |
| Web browser | No standalone Pleazyng media client is built or shipped from this repository. The browser entry in the product capability catalog refers to a web streaming gateway. | Private Connections is not available in a browser. The gateway does not provide the Pleazyng sign-in, media, or private-route client. Revisit this only with a browser client and a browser-compatible, app-scoped route that meets the same secure-storage, origin-binding, and playback-request contract. |

The four independently implemented client adapters above have their own setup and storage. Tizen uses the Flutter app and shared route, but has an independent native packaging path that must be tested. Vega and HarmonyOS start their own route for the selected server. Roku and PS5 pair a local gateway profile to an active phone route and never receive the phone's VPN key. Importing a file in one client never implies that another client can use it. A browser streaming gateway is not a media client and does not inherit this feature.

### Native-client integration contract

Any independent client integration must preserve these behaviors before it can be called complete:

1. Clients with a compatible engine import WireGuard or enroll Tailscale/Headscale or Tailcat. Roku and PS5 instead pair one server to the phone's active route. Keep secrets out of logs and exports.
2. Keep setup available before media sign-in, persist it in platform-appropriate protected app-owned storage, restore it before server discovery/authentication, and provide clear test, pause, resume, replace and forget actions.
3. Bind each allowed media host and port to the configured private transport. Never fall through to direct networking when a saved route is paused or fails. Do not install a system-wide/default route. If an OS requires its VPN service slot, route only Pleazyng traffic and explain that another active system VPN prevents connection.
4. Cover every media request path used by that client, including API/auth, images, WebSockets where used, HLS/DASH manifests and segments, subtitles, ranges, and native HTML/video playback. Enforce TLS identity and same-origin rules. Roku and PS5 depend on the phone gateway for these paths and must fail closed when it stops.
5. Qualify the actual SDK artifact with a two-peer isolated network fixture where possible, then block direct endpoint access and verify the client cannot escape the tunnel. Emulator/build success alone is not network-path proof.

Current documented platform extension evidence (reviewed December 23, 2026):

- Amazon Vega documents a WebView messaging bridge and native C++ TurboModules; the current Vega implementation uses both to route requests through a local capability proxy. See [Vega WebView overview](https://www.developer.amazon.com/docs/vega/2.0/overview-of-webview) and [Turbo Modules](https://developer.amazon.com/docs/vega/2.0/create-turbo-module).
- Huawei documents a VPN vNIC, routes, the user authorization prompt, a `trustedApplications` package allowlist and one active VPN service in the [VPN Extension guide](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/net-vpnextension/). It requires Pleazyng to implement the tunnel protocol and data path itself.
- Roku's [`roStreamSocket`](https://developer.roku.com/dev/docs/rostreamsocket) accepts the one-use pairing socket; [`roDeviceCrypto`](https://developer.roku.com/dev/docs/ifdevicecrypto) protects its stored gateway record. SceneGraph [`content metadata`](https://developer.roku.com/dev/docs/content-metadata) defines `HttpHeaders` and `HttpCertificatesFile` for native playback.
- The PS5 source-patched `evo_net.c` and native MPV request adapter route exact-origin requests through the paired phone gateway. Its host contract tests are not PS5 SDK build or physical-console qualification.

## Before declaring a platform ready

1. Inspect the installed application's native library architecture and both exports. Verify startup without a saved route and with inaccessible storage. Check default public playback remains unchanged.
2. On an isolated test network, use a dedicated peer and block direct access to the media endpoint. Test sign-in, artwork, WebSockets, Direct Play, transcode, HLS, DASH, seeks, external subtitles and downloads. Verify which paths reach the private interface. Include TLS host validation, IPv6, DNS and a server with alternate endpoints.
3. Drop the tunnel mid-stream and check the server and device logs for direct connections. Pause and resume. Change networks, sleep and wake, expire a tailnet identity, rotate a peer, restart the app and remove the route. Inspect exported settings for sensitive data.
4. Exercise Tailscale and an independently administered Headscale deployment. Test a real Tailcat listener on direct and relayed paths with throughput appropriate for the stream. Verify a TV invitation is single-use, expires, cannot transfer existing media credentials and requires review.
5. Check phone camera denial, QR rotation and glare, import size limits, TV remote focus, screen-reader prompts, small screens, cancellation and multiple simultaneous players. Capture only redacted results. Track unsupported paths explicitly.
