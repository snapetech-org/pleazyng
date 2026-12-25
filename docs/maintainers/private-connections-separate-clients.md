# Private Connections: separate-client status

This status supplements [Private Connections implementation and release checks](private-connections.md). The Flutter integration does not automatically cover native PS5, Roku, Vega OS or HarmonyOS clients. Tizen shares the Flutter client and route, but its embedder, native library and package path need their own checks. The repository's browser capability is a web streaming gateway, not a standalone Pleazyng media client, so it has no Private Connections UI or route adapter.

## Current scope

| Client | Current path | Private route status | Remaining work |
| --- | --- | --- | --- |
| Samsung Tizen | Flutter client and Samsung Flutter embedder; separately built Tizen native library and TPK | Shared Flutter Private Connections screen and route. ARM tester package run `51527895589` built source `2d916889654949455056440f01cd11c417c2ec28`; inspection verified package identity, ARM architecture, bundled `lib/libpleazyng_network.so` and matching TPK checksum. No Tizen workflow, network or package inputs changed after that build. | The package is development-signed and explicitly marked not hardware-qualified. Samsung TV retail signing, install, protected profile restore, route and playback need device validation. |
| Vega OS | React Native screen with a local WebView | WireGuard, Tailscale/Headscale and Tailcat use the shared Go engine through a loopback-only fixed-origin proxy. The user can paste/import WireGuard, pair Tailcat from a phone QR, open HTTPS Tailscale approval, and save a profile encrypted with a nonexportable key from Vega's app-private keystore. Tailscale state is included in that encrypted profile. Current source `e7c4e63088732e201aa5c8e21c8f4ea9527b7d3d` produced aarch64, armv7 and x86_64 VPKGs in candidate run `51523523384`; all checksums and GitHub SLSA attestations verified. | Qualify the keystore and restored authentication on retail hardware; cover all media request types and device behavior. The headless virtual device boots, but its system image lacks the required WebView module and rejects app installation before launch. |
| HarmonyOS | ArkTS `http` requests and native AVPlayer, with a separate N-API module linked to the shared Go engine | Implemented for media-server connections. WireGuard paste and QR import, Tailscale/Headscale approval, and Tailcat one-time phone pairing start the Go route. NetworkKit API calls use an app-local proxy restricted to the configured HTTP or HTTPS origin; AVPlayer receives a loopback-only media URL that preserves range requests. Profiles and tailnet state are sealed with a nonexportable AES-GCM key from HUKS; account passwords remain session-only. | Build with the Harmony SDK and qualify HUKS, profile restore, HTTP/CONNECT routing, all media request types, reconnect and native playback on supported hardware. No Harmony SDK is installed in the current build environment. |
| PS5 | [`evo_net.c`](../../ps5/integrate.py), the Pleazyng controller UI and MPV's shared request path | Implemented as a paired phone route. Scan the PS5 QR from Private Connections on a phone, compare the short code on both screens, and select an active WireGuard, Tailscale/Headscale or Tailcat route. The console encrypts the exact-server gateway profile with AES-GCM in title-private data. The shared HTTP/media hook applies the paired CA and bearer, rejects redirects, and blocks a damaged saved profile. PS5 SDK package run `51626207706` succeeded at source `094777f8b0f9e6eaa82e2cdc9d05a0942caa437b`; its `ps5-native` artifact was produced successfully. | The shared Go tunnel cannot link under the pinned PS5 TLS ABI, so the phone remains the tunnel endpoint. Physical-console pairing and playback remain open. The phone must stay online with Pleazyng and the private route active. |
| Roku | BrightScript `roUrlTransfer`, SceneGraph `Video`, and a one-use `PrivatePairTask` listener | Implemented as a paired phone route. The Roku shows a QR and short confirmation code; scan it in Private Connections, compare the code, and select a saved active route. Roku stores the gateway record with device-scoped `roDeviceCrypto`. API requests and native video map the exact saved server origin to the authenticated HTTPS gateway, including its CA file. The package-content test is in `scripts/ci_guard_checks.sh`; BrighterScript 0.73.10 parsed, validated and transpiled all 16 source/component files, and `roku.tests.test_private_connection_package` passed. | Store-channel and physical Roku playback and route-loss qualification remain open. The phone must stay online with Pleazyng and that private route active. |
| Web browser | No standalone Pleazyng media client exists in this repository. The product catalog's browser entry refers to the web streaming gateway. | No Private Connections UI or route adapter is claimed. The gateway is not a web client and does not inherit the Flutter or phone-paired integrations. |

## Verified separate-client boundaries

These findings distinguish the implemented companion route from a device-wide
VPN. PS5 and Roku do not run WireGuard or tailnet protocols themselves;
Pleazyng on the phone keeps the selected tunnel active and exposes one
authenticated media-server origin to the paired client.

### PlayStation 5

The pinned PS5 build environment uses EVO-PLAYER-PS5 revision
`3d7804bf9cd7b08857f9b75057950193ef70df48` and its PS5 SDK v0.42 toolchain.
The existing app's `evo_net_request_async` is source-patched and its native MPV
path is source-controlled, so those request and playback points can be adapted.
The missing part is a PS5-compatible userspace WireGuard and tailnet engine.

A minimal Go C-archive probe using the repository's Go 1.27.5 and the pinned
PS5 toolchain compiled into an archive. The archive's `go.o` has a `.tbss`
section marked with the TLS flag, but linking the archive into a minimal PS5
program failed in `ld.lld` with `go.o has an STT_TLS symbol but doesn't have an
SHF_TLS section`. The same error occurred with linker section garbage
collection disabled. This confirms a Go/PS5 TLS ABI link problem under the
tested toolchain, so the shared Go engine is not a drop-in PS5 archive today.
It does not prove that a separately written native engine is impossible. The
PS5 adapter now uses the source-patched shared `execute_http` path for connector
requests, artwork, byte ranges and native MPV requests. Pairing is one-use,
uses the phone gateway's authenticated encrypted envelope, and stores only the
gateway profile. This does not provide an independent console VPN. Host tests
cover pairing, encrypted persistence, exact-origin mapping and fail-closed
damaged profiles. PS5 package run `51626207706` completed successfully at source
`094777f8b0f9e6eaa82e2cdc9d05a0942caa437b`. This qualifies the pinned SDK
build and staged package only. Actual console pairing and playback remain open.

### Samsung Tizen

Tizen uses the Flutter Private Connections UI and shared Go tunnel through a
separately cross-built `libpleazyng_network.so`. The package lane has its own
Samsung embedder, toolchain, native staging and TPK inspection. Public runner
run `51527895589` completed the ARM tester build from source
`2d916889654949455056440f01cd11c417c2ec28`. The downloaded TPK checksum
matched its manifest, and `package.py inspect` confirmed the app identity,
ARM architecture and bundled network library. The Tizen workflow, networking
source and package adapter are unchanged through this docs head. This is a
development-signed, non-hardware-qualified package; Samsung retail signing,
installation, secure profile restoration and private playback on a TV remain
to be tested.

### Roku

Roku's public interfaces provide Task-scoped TCP sockets, device-scoped crypto,
and SceneGraph fields for request headers and certificate files. The
implementation uses those documented pieces for a short-lived pairing listener
and routes exact-origin API and video requests through the phone gateway. Raw
sockets do not implement WireGuard or Tailscale on Roku. BrighterScript 0.73.10
parsed, validated and transpiled all 16 files; the package-content unit test is
wired into the repository guard suite and passed. Roku store behavior, native
playback and physical route-loss behavior remain unqualified.

Vega saves only the selected server, provider config and Tailscale state as an authenticated encrypted record. AsyncStorage receives only ciphertext; account passwords and media-server tokens remain session-only. Selecting a media provider loads the saved private profile into the sign-in form. The SDK's virtual device cannot install this WebView app, so the current host run does not exercise the UI, keystore or playback route.

## Required common behavior

1. Make the private route visible in the separate client. Clients with a compatible tunnel engine can manage their own route; Roku and PS5 pair one media-server origin to an active phone route. Ordinary servers keep their existing transport.
2. Import a standard WireGuard configuration by paste, file or QR where the platform supports an embedded engine. Roku and PS5 scan their one-time receiver QR in the phone app and never copy the phone's VPN private key. Treat all pairing QR contents as secrets.
3. Support Tailscale and self-hosted Headscale through the compatible client engine. Support Tailcat only through its explicit pairing and approval flow; never request an administrator credential or accept a reusable invitation.
4. Store tunnel keys and tailnet state using each OS's secure storage. Roku stores only the paired gateway record using device-scoped crypto. PS5 stores only an AES-GCM encrypted gateway record and a per-install key in title-private data; this is app-data encryption, not a hardware keystore claim.
5. Bind every route to the configured peer/server. Reject off-origin redirects and requests to any other host. Never retry a failed private request over the public connection.
6. Stop active tunnel/gateway listeners on removal or app shutdown. Roku and PS5 retain the encrypted pairing record, but the phone gateway disappears when the phone app or route stops; the client then fails closed. Preserve ordinary server behavior and keep other sessions independent.
7. Qualify API, image, HLS/DASH manifest, subtitle, range, WebSocket where used, and native-player requests. A working login alone is not acceptance.
8. Qualify the packaged app on each target architecture and supported device class. Keep host unit tests, native builds, emulator runs and physical-device results clearly distinguished.

## Current headless verification

On Pleazyng source `947e867f3e30a9377e589afbf5d5550d2939efa4` (2026-12-25),
the shared route and the independent clients passed these headless checks:

| Coverage | Result | What it exercises |
| --- | --- | --- |
| Shared Go engine | `go vet -tags=ts_omit_logtail ./...` and `go test -count=1 -tags=ts_omit_logtail ./...` passed | WireGuard parsing and routing, Tailcat pairing, tailnet state, proxy origin policy, paired-client gateways, storage and lifecycle tests. |
| Real private playback | `PLEAZYNG_TEST_PRIVATE_PLAYBACK=1 go test -count=1 -timeout=150s -tags=ts_omit_logtail -run TestFlutterPrivatePlayback .` passed | Two in-process WireGuard peers, an HTTP server reachable only through the peer, authenticated server discovery, HLS rewriting and an authenticated byte-range segment request. |
| Flutter clients | 92 tests passed across `test/private_network_test.dart`, `test/utils/happy_eyeballs_test.dart`, `test/utils/failover_http_client_test.dart`, `test/utils/media_server_http_client_redirects_test.dart` and `test/mpv/webos_media_proxy_test.dart` | Encrypted profile restore, fail-closed route selection, redirects, transport cancellation, failover behavior and native-player playlist/range handling. |
| Vega OS client | `npm test --prefix vega`: 31 tests passed | Private profile validation, encrypted-profile restore and API/library/playback requests without direct fallback. |
| Roku client | `roku/tests/test_private_connection_package.py`: 1 test passed | Required pairing adapter, QR generator, crypto support and notices are present in the built package. |
| PS5 host suite | `bash ps5/test.sh`: passed, including 14 Python tests and C++ host fixtures | Controller, package contracts, reader path, and host rendering fixtures. Console pairing and playback remain unqualified. |

These checks ran on Linux x64. They do not replace the per-platform package,
architecture, emulator or physical-device evidence in the table above. The
HarmonyOS SDK is absent from the current build environment, so its app and
native adapter could not be compiled here. Physical Roku and PS5 pairing,
retail Tizen and Vega storage/playback, and Apple package qualification remain
separate checks; their current limits are recorded in the client rows.

## Platform references

- HarmonyOS documents the VPN vNIC and route model, user authorization prompt, and `trustedApplications` package allowlist in the [VPN Extension guide](https://developer.huawei.com/consumer/en/doc/harmonyos-guides/net-vpnextension/). It requires Pleazyng to implement the tunnel protocol and internal connection itself.
- Roku documents [`roUrlTransfer`](https://developer.roku.com/dev/docs/ifurltransfer), [`roStreamSocket`](https://developer.roku.com/dev/docs/rostreamsocket), and [SceneGraph restrictions](https://developer.roku.com/dev/docs/brightscript-support). `roStreamSocket` accepts the short-lived pairing connection in the Task node; the app routes HTTP and native playback through the phone gateway.
- Roku documents [device-scoped crypto](https://developer.roku.com/dev/docs/ifdevicecrypto), [SceneGraph content metadata](https://developer.roku.com/dev/docs/content-metadata) including `HttpHeaders` and `HttpCertificatesFile`, [UDP datagram sockets](https://developer.roku.com/dev/docs/rodatagramsocket), and [AES-GCM support in `roEVPCipher`](https://developer.roku.com/dev/docs/roevpcipher). The adapter uses crypto and content metadata for paired gateway storage and playback; it does not claim the socket or cipher APIs provide WireGuard or tailnet tunnels.
- The pinned PS5 build route is recorded in [`ps5/lock.json`](../../ps5/lock.json). The C-archive link probe was run with the built `pleazyng-ps5` toolchain image; it is a toolchain result, not a PS5 device qualification.
- Vega native module setup follows the SDK's [TurboModule guide](https://developer.amazon.com/docs/vega/2.0/create-turbo-module) and local WebView behavior follows its [WebView overview](https://www.developer.amazon.com/docs/vega/2.0/overview-of-webview).

## Upstream sources

The shared Private Connections design was requested in [Pleazyng issue 376](https://github.com/snapetech-org/pleazyng/issues/376), which belongs to this downstream repository. The PS5 adapter uses the source-patched networking surface from upstream [EVO Player v0.14.5](https://github.com/sainsaji/EVO-PLAYER-PS5/commit/3d7804bf9cd7b08857f9b75057950193ef70df48), authored by [@enigmaticrex](https://github.com/enigmaticrex); Pleazyng independently adapted its gateway route. Roku's QR component comes from [Paramount Engineering](https://github.com/paramount-engineering/QR-Code-generator-brightscript) and derives from [Project Nayuki](https://github.com/nayuki/QR-Code-generator); Pleazyng independently removed logging and uses it for one-use pairing. See [the user setup guide](../plezyng/private-connections.md), [Roku third-party notices](../../roku/THIRD_PARTY_NOTICES.md) and [UPSTREAM_ATTRIBUTION.md](../../UPSTREAM_ATTRIBUTION.md). No one is claimed to have contributed directly to or endorsed Pleazyng.
